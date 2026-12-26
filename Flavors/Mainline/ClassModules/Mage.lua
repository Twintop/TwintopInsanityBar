local _, TRB = ...
if TRB.Data.character.classId ~= 8 then --Only do this if we're on a Mage!
	return
end

local AudioCues = TRB.Functions.AudioCues
local Bar = TRB.Functions.Bar
local BarText = TRB.Functions.BarText
local lookupChanged = BarText.LookupChanged
local Color = TRB.Functions.Color
local CooldownManager = TRB.Functions.CooldownManager
local nodeKeys = Bar.nodeKeys

-- Mage runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\MageClasses.lua; the
-- procs that overlays and glows show, Arcane Salvo, Fire Blast's charges, and Shatter are tracked here.
local runtime = TRB.Templates.Runtime:Install("mage")
local arcane, fire, frost = runtime.specs.arcane, runtime.specs.fire, runtime.specs.frost

runtime.castCostEvents = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true }


-- Buffs and procs

local GLOW_EVENTS = { SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = true, SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = true }
local SHOW_EVENTS = { SPELL_ACTIVATION_OVERLAY_SHOW = true, SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = true }

-- The played specialization's buffs, by their spells' field names.
---@type table<string, TRB.Classes.SnapshotBuff>
local buffs = {}

---Looks a loaded specialization's buffs up. They are only tracked while it is played, so what they last saw is stale.
---@param keys string[]
local function LoadBuffs(keys)
	for _, key in ipairs(keys) do
		buffs[key] = TRB.Data.snapshotData.snapshots[TRB.Data.spellsData.spells[key].id].buff
		buffs[key]:Reset()
	end
end

---Draws what an event changed at once, instead of on the next update.
local function UpdateNow()
	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Turns a proc on or off as its overlay or glow comes and goes.
---@param key string
---@param isShow boolean?
---@param duration number? # counts its time down; a proc shown again while it is up keeps its timer
local function ShowProc(key, isShow, duration)
	local buff = buffs[key]
	if not isShow then
		buff:Reset()
	elseif duration == nil then
		buff:InitializeCustomSimple(false)
	elseif not buff.isActive then
		buff:InitializeCustomSimple(false)
		buff.attributes.endTime = GetTime() + duration
	end
	UpdateNow()
end

---Tracks Frostfire Empowerment, on Fire or Frost, from the glow on the Frostfire Bolt button.
---@param spellId integer
---@param isShow boolean?
local function OnFrostfireGlow(spellId, isShow)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells|TRB.Classes.Mainline.Mage.FrostSpells]]
	if spellId == spells.frostfireBolt.id then
		ShowProc("frostfireEmpowerment", isShow, spells.frostfireEmpowerment.duration)
	end
end

---Refreshes the time left on a proc that an overlay shows, which only the Cooldown Manager has.
---@param key string
---@param spellId integer
local function RefreshProcTime(key, spellId)
	local buff = buffs[key]
	CooldownManager:RefreshBuffTime(buff, buff.isActive and CooldownManager:ResolveTrackedSpellId(CooldownManager.SourceGroup.BUFF, spellId) or nil)
end

---@param pass TRB.Templates.BarPass
---@param keys string[] # the procs, whose cues go by the same names
local function FireProcCues(pass, keys)
	for i = 1, #keys do
		AudioCues:Fire(pass.specSettings, pass.snapshotData, keys[i], buffs[keys[i]].isActive)
	end
end

---Plays the cue of the highest stack a proc reached; a lower one can also play when a spend drops onto it.
---@param pass TRB.Templates.BarPass
---@param group string
---@param key string
---@param cues { id: string, threshold: integer }[]
local function FireStackCues(pass, group, key, cues)
	local buff = buffs[key]
	AudioCues:FireValueGroup(pass.specSettings, pass.snapshotData, group, buff.isActive and buff.applications or 0, cues)
end


-- Proc timers

-- The procs counted down here, by their bar text variables.
local fireProcTimers = { ["$heatingUpTime"] = "heatingUp", ["$hotStreakTime"] = "hotStreak", ["$frostfireEmpowermentTime"] = "frostfireEmpowerment" }
local frostProcTimers = { ["$frostfireEmpowermentTime"] = "frostfireEmpowerment" }

for spec, timers in pairs({ [fire] = fireProcTimers, [frost] = frostProcTimers }) do
	for variable, key in pairs(timers) do
		spec.validVariables[variable] = function() return buffs[key].isActive end
	end
end

---Whether a proc that the bar text shows is counting down.
---@param timers table<string, string>
---@return boolean
local function HasProcTimers(timers)
	local activeVars = TRB.Data.activeVariables
	for variable, key in pairs(timers) do
		if (not activeVars or activeVars[variable]) and buffs[key].isActive then
			return true
		end
	end
	return false
end

---@param timers table<string, string>
---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
local function RefreshProcTimers(timers, lookup, lookupLogic, prevState, activeVars)
	local currentTime = GetTime()
	for variable, key in pairs(timers) do
		if not activeVars or activeVars[variable] then
			local buff = buffs[key]
			local endTime = buff.attributes.endTime
			-- Only the overlay ends the proc, and it can outlast the duration.
			local remaining = buff.isActive and endTime ~= nil and math.max(endTime - currentTime, 0) or 0
			lookupLogic[variable] = remaining
			if lookupChanged(prevState, variable, remaining) then
				lookup[variable] = BarText:TimerPrecision(remaining)
			end
		end
	end
end


-- Savor the Moment

-- It lengthens Arcane Surge and Combustion by the Spellfire Spheres they use, which are secret; their descriptions have the result.

-- The spells whose description had no duration, by ID; each is only reported once.
---@type table<integer, boolean>
local reportedSpells = {}

---@param spell TRB.Classes.SpellBase
---@param warning string # printed once per session, with the spell's own duration, when a readable description has none
---@return number?
local function ReadDescriptionDuration(spell, warning)
	local description = C_Spell.GetSpellDescription(spell.id)
	local duration = TRB.Functions.String:ParseDurationSeconds(description)
	-- Any duration counts, also one below the spell's own, in case a patch ever shortens it.
	if duration ~= nil and duration > 0 then
		return duration
	end
	if not reportedSpells[spell.id] and description ~= nil and description ~= "" and not issecretvalue(description) then
		reportedSpells[spell.id] = true
		print(string.format(warning, spell.duration))
	end
	return nil
end


-- Colors by stack count

-- What to recolor the next fill with, in ascending order: the stacks each color starts at, and the colors.
local rangeStarts, rangeColors = {}, {}

---@param stacks integer
---@param color table
local function AddRange(stacks, color)
	local place = #rangeStarts + 1
	while place > 1 and rangeStarts[place - 1] > stacks do
		place = place - 1
	end
	table.insert(rangeStarts, place, stacks)
	table.insert(rangeColors, place, color)
end

---Recolors a node's fill with the ranges added. The count is secret, so a gate per range tells whether it is reached.
---@param node TRB.Classes.BarNode
---@param slotKey string
---@param textureKey string # of the bar's own texture
---@param fill table # the color below the first range
---@param textures table
---@param stacks number # possibly secret
local function DrawRanges(node, slotKey, textureKey, fill, textures, stacks)
	local slot, count = node:GetOverlaySlot(slotKey), #rangeStarts
	if count == 0 then
		if slot ~= nil then
			slot:HideRangeOverlays()
			slot:SetParentFillHidden(false)
		end
		return
	end
	slot = slot or node:GetOrCreateOverlaySlot(slotKey)
	slot:CreateRangeOverlays(count)

	-- The ranges replace the bar's fill, so they take its texture, which Lock Bar swaps for the main bar's.
	local texture = not textures.lockBar and textures[textureKey] or textures.resourceBar
	-- The baseline draws the bar's own color, so that the node's fill can go transparent.
	local baseline = slot:GetRangeBaselineIndex()
	slot:SetParentFillHidden(true)
	slot:SetRangeOverlayTexture(baseline, texture)
	Color:ApplyRangeOverlayFillColor(slot, baseline, fill)
	slot:ShowRangeOverlay(baseline)
	for i = 1, count do
		slot:SetRangeOverlayThreshold(i, rangeStarts[i])
		slot:SetRangeOverlayTexture(i, texture)
		Color:ApplyRangeOverlayFillColor(slot, i, rangeColors[i])
		slot:SetRangeOverlayValue(i, stacks)
		slot:ShowRangeOverlay(i)
	end
	for i = count + 1, #slot.rangeOverlayFrames do
		slot:HideRangeOverlay(i)
	end
end

---Gives the ranges of nodes whose colors haven't changed a new count.
---@param group TRB.Classes.BarGroup
---@param slotKey string
---@param stacks number # possibly secret; a plain one is drawn anew when it changes
local function RefreshRanges(group, slotKey, stacks)
	if not issecretvalue(stacks) then
		return
	end
	for x = 1, group.nodeCount do
		local slot = group:GetNode(x):GetOverlaySlot(slotKey)
		if slot ~= nil then
			slot:SetShownRangeOverlayValues(stacks)
		end
	end
end


-- Arcane

local ARCANE_BUFFS = { "arcaneSurge", "clearcasting", "prismaticBolt", "overpoweredMissiles" }
local ARCANE_CUES = { "prismaticBolt", "overpoweredMissiles" }
local CLEARCASTING_CUES = {
	{ id = "clearcasting", threshold = 1 },
	{ id = "clearcasting2", threshold = 2 },
	{ id = "clearcasting3", threshold = 3 },
}
local ARCANE_SURGE_WARNING = "|cFFFF8800TRB:|r Could not read Arcane Surge's duration from its spell description; using %d sec. Please run /trb arcanesurge and report the output."

-- The Clearcasting overlays that are up. A stack change swaps one count's overlay for the next within a frame, in either order.
---@type table<integer, boolean>
local clearcastingOverlays = {}

-- The longest duration read while Arcane Surge is being cast, which spends Spellfire Spheres and can gain one; nil without a cast.
local arcaneSurgeDuration = nil

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.Mage.ArcaneSpells
function arcane.InitializeCache(cache, spells)
	cache.snapshotData.attributes.arcaneSalvoStacks = 0
	cache.character.arcaneSalvoMaxStacks = spells.arcaneSalvo.maxStacks
	cache.character.clearcastingMaxStacks = spells.clearcasting.maxStacks
end

function arcane.OnSpecLoaded()
	LoadBuffs(ARCANE_BUFFS)
	wipe(clearcastingOverlays)
	arcaneSurgeDuration = nil
end

---@return integer
function arcane.GetSecondaryMax()
	return arcane.spec.secondary.maxNodes
end

---Reads the Arcane Salvo stacks, which Arcane Barrage has as its cast count.
---@param spells TRB.Classes.Mainline.Mage.ArcaneSpells
local function ReadArcaneSalvo(spells)
	TRB.Data.snapshotData.attributes.arcaneSalvoStacks = C_Spell.GetSpellCastCount(spells.arcaneSalvo.id) or 0
	TRB.Data.lookupDirty = true
end

---@param spells TRB.Classes.Mainline.Mage.ArcaneSpells
function arcane.CheckClassCharacter(spells)
	local character, talents = TRB.Data.character, runtime.talents --[[@as TRB.Classes.Talents]]
	local arcaneSalvo, clearcasting = spells.arcaneSalvo, spells.clearcasting
	character.arcaneSalvoTalented = talents:IsTalentActive(arcaneSalvo)
	character.arcaneSalvoMaxStacks = arcaneSalvo.maxStacks + (talents:IsTalentActive(spells.spellfireSalvo) and spells.spellfireSalvo.attributes.maxStacksMod or 0)
	character.clearcastingMaxStacks = clearcasting.maxStacks + (talents:IsTalentActive(spells.improvedClearcasting) and spells.improvedClearcasting.attributes.maxStacksMod or 0)
	ReadArcaneSalvo(spells)
end

---@param barKey string
---@return integer?
function arcane.GetBarNodeCount(barKey)
	if barKey == "arcaneSalvo" then
		return TRB.Data.character.arcaneSalvoTalented and 1 or 0
	end
end

local function SampleArcaneSurge()
	local spells = arcane.cache.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	arcaneSurgeDuration = math.max(arcaneSurgeDuration or 0, ReadDescriptionDuration(spells.arcaneSurge, ARCANE_SURGE_WARNING) or 0)
end

---@param event trbSpellCastType
---@param spellId integer?
function arcane.OnSpellCast(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	if spellId ~= spells.arcaneSurge.id then
		return
	end
	if event == "UNIT_SPELLCAST_START" then
		arcaneSurgeDuration = nil
		SampleArcaneSurge()
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		SampleArcaneSurge()
		buffs.arcaneSurge:InitializeCustom(arcaneSurgeDuration > 0 and arcaneSurgeDuration or spells.arcaneSurge.duration)
		arcaneSurgeDuration = nil
	elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" then
		arcaneSurgeDuration = nil
	end
end

---A Spellfire Sphere gained while Arcane Surge is being cast still counts.
function TRB.Functions.Class:OnPlayerUnitAura()
	if arcaneSurgeDuration ~= nil then
		SampleArcaneSurge()
	end
end

---Ends Clearcasting, unless one of its overlays came back within the frame.
local function ConfirmClearcastingLoss()
	if TRB.Data.character.specId ~= arcane.spec.entry.specId or next(clearcastingOverlays) ~= nil then
		return
	end
	local buff = buffs.clearcasting
	if buff.isActive then
		buff:Reset()
		UpdateNow()
	end
end

---Tracks Clearcasting, whose every stack count has an overlay of its own.
---@param overlayStacks table<integer, integer>
---@param spellId integer? # nil hides every overlay; those still up are shown again within the frame
---@param isShow boolean?
local function OnClearcastingOverlay(overlayStacks, spellId, isShow)
	if spellId == nil then
		if next(clearcastingOverlays) == nil then
			return
		end
		wipe(clearcastingOverlays)
	else
		clearcastingOverlays[spellId] = isShow
	end
	local stacks = 0
	for overlayId in pairs(clearcastingOverlays) do
		stacks = math.max(stacks, overlayStacks[overlayId])
	end
	if stacks == 0 then
		-- A spend hides the old count's overlay before it shows the new one's.
		C_Timer.After(0, ConfirmClearcastingLoss)
		return
	end
	local buff = buffs.clearcasting
	buff:InitializeCustomSimple(true)
	buff.applications = stacks
	UpdateNow()
end

runtime.events = {
	"SPELL_UPDATE_USES", "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE",
	"SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",
}

---@param event string
---@param spellId integer?
function arcane.OnEvent(event, spellId)
	local spells, isShow = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]], SHOW_EVENTS[event]
	if event == "SPELL_UPDATE_USES" then
		if spellId == spells.arcaneSalvo.id then
			ReadArcaneSalvo(spells)
			UpdateNow()
		end
	elseif GLOW_EVENTS[event] then
		if spellId == spells.prismaticBolt.id then
			if isShow then
				buffs.prismaticBolt:InitializeCustom(spells.prismaticBolt.duration)
			else
				buffs.prismaticBolt:Reset()
			end
			UpdateNow()
		end
	elseif spellId == nil or spells.clearcasting.attributes.overlayStacks[spellId] ~= nil then
		OnClearcastingOverlay(spells.clearcasting.attributes.overlayStacks, spellId, isShow)
	elseif spellId == spells.overpoweredMissiles.id then
		ShowProc("overpoweredMissiles", isShow)
	end
end

---@param currentTime number
function arcane.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	buffs.arcaneSurge:GetRemainingTime(currentTime)
	buffs.prismaticBolt:GetRemainingTime(currentTime)
	RefreshProcTime("clearcasting", spells.clearcasting.attributes.cdmSpellId)
	RefreshProcTime("overpoweredMissiles", spells.overpoweredMissiles.id)
end

---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function arcane.barPainters.arcaneSalvo(pass, group)
	local node = group:GetNode(1) --[[@as TRB.Classes.BarNode]]
	local stacks, maxStacks = pass.snapshotData.attributes.arcaneSalvoStacks, TRB.Data.character.arcaneSalvoMaxStacks
	if node.rangeMax == maxStacks and Bar:RefreshHeldCount(group, 1, stacks, maxStacks) then
		RefreshRanges(group, "arcaneSalvoRange", stacks)
		return
	end
	local settings, colors = pass.settings, pass.colors.arcaneSalvo
	if node.rangeMax ~= maxStacks then
		-- A secret count can't be scaled, so the node's own range does the filling.
		node:SetMinMax(0, maxStacks)
	end
	Bar:SetBarNodeValue(settings, "arcaneSalvo", node, stacks, maxStacks)
	Bar:PaintNode(node, "arcaneSalvo", colors.bar, colors.border, colors.background)

	wipe(rangeStarts)
	wipe(rangeColors)
	if not pass.claimed.arcaneSalvo.bar then
		for _, range in pairs(pass.specSettings.colors.bars.arcaneSalvo.ranges) do
			if range.enabled == true and type(range.value) == "number" and range.value > 0 and range.value <= maxStacks then
				AddRange(range.value, range)
			end
		end
	end
	DrawRanges(node, "arcaneSalvoRange", "arcaneSalvoBar", colors.bar, settings.textures, stacks)
	Bar:HoldCount(group, 1, stacks, maxStacks)
end

---@param pass TRB.Templates.BarPass
function arcane.UpdateClassAudio(pass)
	FireStackCues(pass, "clearcastingStacks", "clearcasting", CLEARCASTING_CUES)
	FireProcCues(pass, ARCANE_CUES)
end

---@return boolean
local function HasArcaneSalvo()
	return TRB.Data.character.arcaneSalvoTalented == true
end
arcane.validVariables["$arcaneSalvoStacks"] = HasArcaneSalvo
arcane.validVariables["$arcaneSalvoStacksMax"] = HasArcaneSalvo
arcane.validVariables["$clearcastingStacksMax"] = true

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function arcane.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local character = TRB.Data.character
	if not activeVars or activeVars["$arcaneSalvoStacks"] then
		local stacks = TRB.Data.snapshotData.attributes.arcaneSalvoStacks
		if lookupChanged(prevState, "$arcaneSalvoStacks", stacks) then
			lookup["$arcaneSalvoStacks"] = string.format("%s", stacks)
		end
	end
	BarText:RefreshNumber("$arcaneSalvoStacksMax", character.arcaneSalvoMaxStacks, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshNumber("$clearcastingStacksMax", character.clearcastingMaxStacks, lookup, lookupLogic, prevState, activeVars)
end


-- Fire

local FIRE_BUFFS = { "combustion", "heatingUp", "hotStreak", "frostfireEmpowerment" }
local FIRE_CUES = { "hotStreak", "heatingUp", "frostfireEmpowerment" }
local FIRE_BLAST_VARIABLES = { "$fireBlastCharges", "$fbCharges", "$fireBlastChargesMax", "$fbChargesMax", "$fireBlastTime", "$fbTime" }
local FIRE_BLAST_TIME_VARIABLES = { "$fireBlastTime", "$fbTime" }
local COMBUSTION_WARNING = "|cFFFF8800TRB:|r Could not read Combustion's duration from its spell description; using %d sec."

-- Seconds a cast of Fire Blast may ease the bar down. A secret count can't tell a spend from a recharge, which the recharging
-- charge has drawn already.
local SPEND_SMOOTH_WINDOW = 0.5
local spendSmoothUntil = 0

-- Each charge has a color of its own, so the bar's fill is only seeded when an indicator claims it.
fire.secondaryColorsKey = "fireBlastCharges"

---@return TRB.Classes.SnapshotCooldown
local function GetFireBlast()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	return TRB.Data.snapshotData.snapshots[spells.fireBlast.id].cooldown
end

---@return TRB.Classes.SnapshotCooldown
local function RefreshFireBlast()
	local cooldown = GetFireBlast()
	cooldown:Refresh(true)
	return cooldown
end

---How many charges Fire Blast has at most: the last known maximum while the client keeps it secret.
---@param cooldown TRB.Classes.SnapshotCooldown
---@return integer
local function GetMaxCharges(cooldown)
	if issecretvalue(cooldown.maxCharges) then
		return TRB.Data.character.maxResource2 or 1
	end
	return cooldown.maxCharges
end

---@return integer
function fire.GetSecondaryMax()
	return GetMaxCharges(RefreshFireBlast())
end

function fire.OnSpecLoaded()
	LoadBuffs(FIRE_BUFFS)
end

function fire.OnBarsBuilding()
	-- Before the layout, which places it over the charges.
	TRB.Frames.barGroups.secondary:EnableChargeTracker()
end

-- The last charge that was styled: a new maximum makes new nodes.
local styledCharge = nil

---Gives the charges their textures and colors.
---@param settings table
---@param group TRB.Classes.BarGroup
local function StyleCharges(settings, group)
	local textures, colors = settings.textures, settings.colors.bars.fireBlastCharges
	for x = 1, group.maxNodes do
		local node = group:GetNode(x) --[[@as TRB.Classes.BarNode]]
		node:SetTextures(textures.comboPointsBar, textures.comboPointsBorder, textures.comboPointsBackground)
		node:SetBorderColor(colors.border.color)
		node:SetBackgroundColorFromString(colors.background.color)
		Color:ApplyFillColor(node, colors.nodeColors[nodeKeys.charge[x]])
		node:SetFrameLevel(Bar:GetBarFrameLevel("secondary"))
	end
	styledCharge = group:GetNode(TRB.Data.character.maxResource2)
end

---@param settings table
---@param group TRB.Classes.BarGroup
function fire.BuildSecondary(settings, group)
	StyleCharges(settings, group)
	if TRB.Data.character.maxResource2 == 0 then
		group:Hide()
	end
end

function fire.CheckClassCharacter()
	local group = TRB.Frames.barGroups.secondary
	if group:GetNode(TRB.Data.character.maxResource2) ~= styledCharge then
		StyleCharges(fire.cache.settings, group)
	end
end

---@param spellId integer?
function fire.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	if spellId == spells.fireBlast.id then
		spendSmoothUntil = GetTime() + SPEND_SMOOTH_WINDOW
	elseif spellId == spells.combustion.id then
		buffs.combustion:InitializeCustom(ReadDescriptionDuration(spells.combustion, COMBUSTION_WARNING) or spells.combustion.duration)
	end
end

fire.events = {
	"SPELL_UPDATE_CHARGES", "SPELL_UPDATE_COOLDOWN", "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE",
	"SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",
}

---@param event string
---@param spellId integer?
function fire.OnEvent(event, spellId)
	local spells, isShow = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]], SHOW_EVENTS[event]
	if event == "SPELL_UPDATE_CHARGES" then
		if spellId == nil or spellId == spells.fireBlast.id then
			UpdateNow()
		end
	elseif event == "SPELL_UPDATE_COOLDOWN" then
		-- Fired Up has no overlay, but each gain fires this event with its buff's id. It only extends an active Combustion.
		if spellId == spells.firedUp.buffId and runtime.talents:IsTalentActive(spells.firedUp) then
			local buff = buffs.combustion
			buff:GetRemainingTime()
			if buff.isActive then
				buff:AddTimeOrInitializeCustom(spells.firedUp.attributes.combustionExtension)
				UpdateNow()
			end
		end
	elseif GLOW_EVENTS[event] then
		OnFrostfireGlow(spellId, isShow)
	elseif spellId == spells.heatingUp.id then
		ShowProc("heatingUp", isShow, spells.heatingUp.duration * TRB.Functions.Character:GetCurrentGCDTime() / spells.heatingUp.attributes.baseGcd)
	elseif spellId == spells.hotStreak.id then
		ShowProc("hotStreak", isShow, spells.hotStreak.duration)
	end
end

---@param currentTime number
function fire.UpdateClassSnapshot(currentTime)
	-- A new specialization can change the charges before its own event comes, and loading it here would take away the bars being drawn.
	if GetMaxCharges(RefreshFireBlast()) ~= TRB.Data.character.maxResource2
		and TRB.Flavor.GetSpecializationIndex() == TRB.Data.character.specId then
		TRB.Functions.Class:CheckCharacter()
	end
	buffs.combustion:GetRemainingTime(currentTime)
end

-- The recharging charge's color on each node, which the bar group keeps a reference to.
local rechargeColors = {}

---@param pass TRB.Templates.BarPass
function fire.PaintSecondary(pass)
	local group, cooldown, max = pass.barGroups.secondary, GetFireBlast(), TRB.Data.character.maxResource2
	local colors, ownColors = pass.colors.fireBlastChargesBar, pass.specSettings.colors.bars.fireBlastCharges
	local nodeColors, regenerating = ownColors.nodeColors, ownColors.regenerating
	local charges, isSpending = cooldown.charges, pass.currentTime < spendSmoothUntil
	for x = 1, max do
		local node, ownColor = group:GetNode(x) --[[@as TRB.Classes.BarNode]], nodeColors[nodeKeys.charge[x]]
		rechargeColors[x] = regenerating.enabled and regenerating or ownColor
		-- The count is secret, so every node takes it and its range does the filling.
		node:SetValue(charges, isSpending and node.smooth == true)
		Bar:PaintNode(node, "fireBlastChargesBar", colors.bar or ownColor, colors.border, colors.background)
	end
	-- Which charge recharges is secret too: the bar that shows it rides on the edge of a tracker filled with the count.
	group:SetChargeTrackerValue(charges)
	group:SetChargeRechargeAppearance(pass.settings.textures.comboPointsBar, rechargeColors)
	group:SetChargeRechargeDuration(cooldown.isActive and cooldown:GetDurationObject() or nil)
end

---@param pass TRB.Templates.BarPass
function fire.UpdateClassAudio(pass)
	FireProcCues(pass, FIRE_CUES)
end

---@return boolean
local function HasMaxCharges()
	return (TRB.Data.character.maxResource2 or 0) > 0
end

---@return boolean
local function IsFireBlastRecharging()
	return GetFireBlast().isActive
end
fire.validVariables["$fireBlastChargesMax"], fire.validVariables["$fbChargesMax"] = HasMaxCharges, HasMaxCharges
fire.validVariables["$fireBlastTime"], fire.validVariables["$fbTime"] = IsFireBlastRecharging, IsFireBlastRecharging

---@return boolean
function fire.HasClassTimers()
	return HasProcTimers(fireProcTimers) or (BarText:IsAnyInUse(TRB.Data.activeVariables, FIRE_BLAST_TIME_VARIABLES) and IsFireBlastRecharging())
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function fire.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	RefreshProcTimers(fireProcTimers, lookup, lookupLogic, prevState, activeVars)
	if not BarText:IsAnyInUse(activeVars, FIRE_BLAST_VARIABLES) then
		return
	end
	local cooldown = RefreshFireBlast()
	local max, isRecharging = GetMaxCharges(cooldown), cooldown.isActive
	local duration = isRecharging and cooldown:GetDurationObject() or nil
	local chargesText, maxText = TRB.Functions.Number:RoundTo(cooldown.charges, 0), TRB.Functions.Number:RoundTo(max, 0)
	local timeText = duration ~= nil and BarText:DurationTimerPrecision(duration) or BarText:ZeroTimerText()
	-- The charges and the time are secret in combat, so conditions only learn whether one is recharging.
	lookupLogic["$fireBlastCharges"], lookupLogic["$fbCharges"] = false, false
	lookupLogic["$fireBlastChargesMax"], lookupLogic["$fbChargesMax"] = max, max
	lookupLogic["$fireBlastTime"], lookupLogic["$fbTime"] = isRecharging and 1 or 0, isRecharging and 1 or 0
	lookup["$fireBlastCharges"], lookup["$fbCharges"] = chargesText, chargesText
	lookup["$fireBlastChargesMax"], lookup["$fbChargesMax"] = maxText, maxText
	lookup["$fireBlastTime"], lookup["$fbTime"] = timeText, timeText
end

for x = 1, fire.spec.secondary.maxNodes do
	fire.anchorNodes["FireBlastCharge" .. x] = { bar = "secondary", node = x }
end

---@param anchor string
---@return Frame?
---@return boolean?
---@return boolean?
function fire.GetClassTextFrame(anchor)
	local group = TRB.Frames.barGroups.secondary --[[@as TRB.Classes.BarGroup]]
	if anchor == "FireBlastChargesBar" or anchor == "FireBlastCharges" then
		return group:GetContainerFrame(), true, group.isVisible
	elseif anchor == "FireBlastChargeRecharging" then
		local frame = group:GetChargeRechargeFrame()
		-- Shown only while a charge recharges, which is what hides its text.
		return frame, true, frame ~= nil and group.isVisible and frame:IsShown()
	end
end


-- Frost

local FROST_BUFFS = { "fingersOfFrost", "brainFreeze", "frostfireEmpowerment" }
local FROST_CUES = { "brainFreeze", "frostfireEmpowerment" }
local FINGERS_OF_FROST_CUES = {
	{ id = "fingersOfFrostCharge1", threshold = 1 },
	{ id = "fingersOfFrostCharge2", threshold = 2 },
}

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.Mage.FrostSpells
function frost.InitializeCache(cache, spells)
	cache.character.maxResource2 = spells.icicles.maxStacks
	-- The charge count is secret in combat, so its events are counted instead.
	cache.snapshotData.snapshots[spells.fingersOfFrost.id].buff:InitializeProcCharges()
end

function frost.OnSpecLoaded()
	LoadBuffs(FROST_BUFFS)
	buffs.fingersOfFrost:ResetProcCharges()
	C_Timer.After(0, function()
		C_Timer.After(0.05, function()
			frost.secondaryBuff:Refresh()
		end)
	end)
end

---@param spells TRB.Classes.Mainline.Mage.FrostSpells
---@return integer
function frost.GetSecondaryMax(spells)
	return runtime.talents:IsTalentActive(spells.icicles) and spells.icicles.maxStacks or 0
end

---@param spells TRB.Classes.Mainline.Mage.FrostSpells
function frost.CheckClassCharacter(spells)
	local character, talents = TRB.Data.character, runtime.talents --[[@as TRB.Classes.Talents]]
	character.spellslingerTalented = talents:IsTalentActive(spells.splinteringSorcery)
	character.frostfireTalented = talents:IsTalentActive(spells.frostfireBolt)
	-- Polished Focus has Ice Lance use one more stack.
	local stackThreshold = spells.shatter.attributes.stackThreshold + (talents:IsTalentActive(spells.polishedFocus) and spells.polishedFocus.attributes.stackThresholdMod or 0)
	if stackThreshold ~= character.shatterStackThreshold then
		character.shatterStackThreshold = stackThreshold
		if frost.cache.settings.bars.shatter.chargeView then
			-- Each charge is as wide as the stacks it takes.
			runtime.LayOutBars()
		end
	end
end

---@param spellId integer?
function frost.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	if spellId == spells.iceLance.id then
		buffs.fingersOfFrost:ArmProcSpend()
	elseif spellId == spells.glacialSpike.id and runtime.talents:IsTalentActive(spells.flashFreeze) then
		buffs.fingersOfFrost:ArmProcGain()
	end
end

---@param event string
---@param spellId integer?
function frost.OnEvent(event, spellId)
	local spells, isShow = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]], SHOW_EVENTS[event]
	if event == "SPELL_UPDATE_USES" then
		-- Every change of Fingers of Frost's charges names Ice Lance, not the buff.
		if spellId == spells.iceLance.id then
			buffs.fingersOfFrost:HandleProcChargeEvent()
			UpdateNow()
		end
	elseif GLOW_EVENTS[event] then
		OnFrostfireGlow(spellId, isShow)
	elseif spellId == spells.brainFreeze.id then
		ShowProc("brainFreeze", isShow)
	elseif spellId == spells.fingersOfFrost.id then
		-- Only noted: the charges are left to the event above, so that a misread overlay can't drop them.
		buffs.fingersOfFrost:SetProcOverlay(isShow == true)
	end
end

---Reads the Shatter stacks on the target, which only the Cooldown Manager has.
---@param spells TRB.Classes.Mainline.Mage.FrostSpells
local function RefreshShatter(spells)
	local attributes = TRB.Data.snapshotData.attributes
	-- The debuff is on the target, so a cooldown viewer holds it, not a buff viewer.
	local source = CooldownManager.SourceGroup.ANY
	local trackedId, isUp, stacks = CooldownManager:ResolveTrackedSpellId(source, spells.shatter.id), false, nil
	if trackedId ~= nil then
		isUp, stacks = CooldownManager:Read(trackedId, CooldownManager.Signal.APPLICATIONS, source)
	end
	if attributes.shatterTracked ~= (trackedId ~= nil) or attributes.shatterActive ~= isUp then
		TRB.Data.lookupDirty = true
	end
	attributes.shatterTracked, attributes.shatterActive, attributes.shatterStacks = trackedId ~= nil, isUp, stacks
end

---@param currentTime number
function frost.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	RefreshShatter(spells)
	RefreshProcTime("brainFreeze", spells.brainFreeze.id)
	if buffs.fingersOfFrost:RefreshProcCharges(currentTime) ~= nil then
		TRB.Data.lookupDirty = true
	end
end

-- The custom indicator that colors each stack of Shatter; of two on the same stack, the first.
local indicatorByStack = {}

---@param shatterColors table
---@param isSpellslinger boolean
---@param isFrostfire boolean
local function RefreshStackIndicators(shatterColors, isSpellslinger, isFrostfire)
	for _, indicator in ipairs(shatterColors.customIndicators) do
		local mode, stack = indicator.mode, indicator.value
		if stack ~= nil and indicatorByStack[stack] == nil
			and (mode == "enabled" or (mode == "spellslinger" and isSpellslinger) or (mode == "frostfire" and isFrostfire)) then
			indicatorByStack[stack] = indicator
		end
	end
end

---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function frost.barPainters.shatter(pass, group)
	local spells, character = pass.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]], TRB.Data.character
	-- With bounds, each node is an Ice Lance's worth of stacks instead of one.
	local stacks, bounds = pass.snapshotData.attributes.shatterStacks or 0, group.nodeBounds
	local count = bounds ~= nil and group.nodeCount or spells.shatter.maxStacks
	local stackThreshold, isSpellslinger, isFrostfire = character.shatterStackThreshold, character.spellslingerTalented, character.frostfireTalented
	if Bar:RefreshHeldCount(group, count, stacks, bounds, stackThreshold, isSpellslinger, isFrostfire) then
		if bounds ~= nil then
			RefreshRanges(group, "shatterCharge", stacks)
		end
		return
	end
	local settings, colors, ownColors = pass.settings, pass.colors.shatterBar, pass.specSettings.colors.bars.shatter
	local isFillClaimed = pass.claimed.shatterBar.bar
	local thresholdColor = not isFillClaimed and ownColors.threshold.enabled == true and ownColors.threshold or nil
	wipe(indicatorByStack)
	if not isFillClaimed then
		RefreshStackIndicators(ownColors, isSpellslinger, isFrostfire)
	end

	for x = 1, count do
		local node = group:GetNode(x) --[[@as TRB.Classes.BarNode]]
		local last = bounds ~= nil and bounds[x + 1] or x
		-- Every multiple of an Ice Lance's stacks. A last charge with fewer isn't a full one.
		local fullColor = last % stackThreshold == 0 and thresholdColor or nil
		local fill = colors.bar
		wipe(rangeStarts)
		wipe(rangeColors)
		if bounds ~= nil then
			for stack = bounds[x] + 1, last do
				if indicatorByStack[stack] ~= nil then
					AddRange(stack, indicatorByStack[stack])
				end
			end
			if fullColor ~= nil and #rangeStarts == 0 then
				AddRange(last, fullColor)
			end
			-- At the node's own scale, a plain count fills the same way a secret one does.
			Bar:SetBarNodeValue(settings, nodeKeys.shatter[x], node, stacks, last)
		else
			fill = indicatorByStack[x] or fullColor or fill
			Bar:SetBarNodeValue(settings, nodeKeys.shatter[x], node, stacks)
		end
		Bar:PaintNode(node, "shatterBar", fill, colors.border, colors.background)
		DrawRanges(node, "shatterCharge", "shatterBar", fill, settings.textures, stacks)
	end
	Bar:HoldCount(group, count, stacks, bounds, stackThreshold, isSpellslinger, isFrostfire)
end

---@param pass TRB.Templates.BarPass
function frost.UpdateClassAudio(pass)
	FireStackCues(pass, "fingersOfFrostCharges", "fingersOfFrost", FINGERS_OF_FROST_CUES)
	FireProcCues(pass, FROST_CUES)
end

---@return boolean
function frost.HasClassTimers()
	local activeVars = TRB.Data.activeVariables
	-- Nothing says that the stacks changed, since they are secret.
	return (TRB.Data.snapshotData.attributes.shatterActive and (not activeVars or activeVars["$shatterStacks"])) or HasProcTimers(frostProcTimers)
end

frost.validVariables["$shatterStacks"] = function()
	return TRB.Data.snapshotData.attributes.shatterTracked
end
frost.validVariables["$shatterStacksMax"] = true
frost.validVariables["$fingersOfFrostStacksMax"] = true

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function frost.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells, attributes = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]], TRB.Data.snapshotData.attributes
	RefreshProcTimers(frostProcTimers, lookup, lookupLogic, prevState, activeVars)
	if not activeVars or activeVars["$shatterStacks"] then
		local text = "0"
		if not attributes.shatterTracked then
			text = BarText:UnknownValue("0")
		elseif attributes.shatterStacks ~= nil then
			text = string.format("%s", attributes.shatterStacks)
		end
		if lookupChanged(prevState, "$shatterStacks", text) then
			lookup["$shatterStacks"] = text
		end
	end
	BarText:RefreshNumber("$shatterStacksMax", spells.shatter.maxStacks, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshNumber("$fingersOfFrostStacksMax", spells.fingersOfFrost.maxStacks, lookup, lookupLogic, prevState, activeVars)
	if TRB.Data.character.maxResource2 == 0 then
		-- Without the talent the bar has no nodes, but the text still names the maximum.
		local max = spells.icicles.maxStacks
		lookupLogic["$iciclesMax"], lookupLogic["$comboPointsMax"] = max, max
		lookup["$iciclesMax"], lookup["$comboPointsMax"] = max, max
	end
end
