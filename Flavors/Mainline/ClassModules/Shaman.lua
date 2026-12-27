local _, TRB = ...
if TRB.Data.character.classId ~= 7 then --Only do this if we're on a Shaman!
	return
end

local AudioCues = TRB.Functions.AudioCues
local AuraEngine = TRB.Functions.AuraEngine
local Bar = TRB.Functions.Bar
local BarText = TRB.Functions.BarText
local lookupChanged = BarText.LookupChanged
local Color = TRB.Functions.Color
local CooldownManager = TRB.Functions.CooldownManager
local nodeKeys = Bar.nodeKeys
local Signal = CooldownManager.Signal
-- The viewers that describe an aura. A cooldown viewer describes the cast, and reports every spell it holds as active.
local buffViewers = CooldownManager.SourceGroup.BUFF

-- Shaman runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\ShamanClasses.lua;
-- Ascendance, Tempest, Stormkeeper, the Elemental Blast buffs, and Maelstrom Weapon's stacks are tracked here.
local runtime = TRB.Templates.Runtime:Install("shaman")
local elemental, enhancement, restoration = runtime.specs.elemental, runtime.specs.enhancement, runtime.specs.restoration


-- Ascendance

-- The active specialization's.
---@type TRB.Classes.SnapshotBuff
local ascendance

---@param spells TRB.Classes.Mainline.Shaman.ElementalSpells|TRB.Classes.Mainline.Shaman.EnhancementSpells|TRB.Classes.Mainline.Shaman.RestorationSpells
function runtime.OnSpecLoaded(spells)
	ascendance = TRB.Data.snapshotData.snapshots[spells.ascendance.id].buff
end

---@param currentTime number
function restoration.UpdateClassSnapshot(currentTime)
	ascendance:GetRemainingTime(currentTime)
end

---Starts Ascendance when it is cast. Elemental's and Restoration's lasts longer with Preeminence.
---@param spellId integer?
local function StartLongAscendance(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells|TRB.Classes.Mainline.Shaman.RestorationSpells]]
	if spellId ~= spells.ascendance.castId then
		return
	end
	local duration = spells.ascendance.duration
	if runtime.talents:IsTalentActive(spells.preeminence) then
		duration = duration + spells.preeminence.duration
	end
	ascendance:InitializeCustom(duration, GetTime())
end
restoration.OnSpellCastSucceeded = StartLongAscendance


-- Tempest, which only Elemental and Enhancement have

---What is known about Tempest: its override of Lightning Bolt says it is up, and the Cooldown Manager the rest.
---@class TRB.Classes.Mainline.Shaman.TempestState
---@field public isActive boolean
---@field public lossTime number? # when its override went away
---@field public isTracked boolean
---@field public stacks integer? # nil while it is up and nothing tracks it
---@field public remaining number? # secret in combat
---@field public remainingText string? # secret in combat
local tempest = { isActive = false, isTracked = false, stacks = 0 }

---Forgets Tempest, and lets its cues play again.
local function ResetTempest()
	tempest.isActive, tempest.lossTime = false, nil
	tempest.stacks, tempest.remaining, tempest.remainingText = 0, nil, nil
	AudioCues:ResetLatch(TRB.Data.snapshotData, "tempest")
	AudioCues:ResetLatch(TRB.Data.snapshotData, "tempest2")
end
TRB.Functions.Class.ResetProcsOnDeath = ResetTempest

---@param _ string
---@param spellId integer
---@param overrideSpellId integer?
local function OnOverrideUpdated(_, spellId, overrideSpellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells|TRB.Classes.Mainline.Shaman.EnhancementSpells]]
	if spellId ~= spells.lightningBolt.id then
		return
	end
	if overrideSpellId == spells.tempest.id then
		tempest.isActive, tempest.lossTime = true, nil
	else
		tempest.lossTime = GetTime()
	end
	TRB.Data.lookupDirty = true
end

---Refreshes Tempest's charges and time left.
---@param spells TRB.Classes.Mainline.Shaman.ElementalSpells|TRB.Classes.Mainline.Shaman.EnhancementSpells
---@param currentTime number
local function UpdateTempest(spells, currentTime)
	-- A spend or new charge drops and re-applies the override in one frame, so a loss only counts once that frame ends.
	if tempest.lossTime ~= nil and currentTime > tempest.lossTime then
		tempest.isActive, tempest.lossTime = false, nil
	end

	local trackedId = CooldownManager:ResolveTrackedSpellId(buffViewers, spells.tempest.attributes.cdmSpellId)
	tempest.isTracked = trackedId ~= nil
	if not tempest.isActive and tempest.stacks == 0 then
		return
	end

	---@type integer?, number?, string?
	local stacks, remaining, remainingText = 0, nil, nil
	if tempest.isActive then
		if trackedId == nil then
			stacks = nil
		else
			-- The stack text is blank below two. Secret in combat, it still reads as present.
			local isRead, text, isSecret = CooldownManager:Read(trackedId, Signal.STACKS, buffViewers)
			stacks = isRead and text ~= nil and (isSecret or text ~= "") and spells.tempest.maxStacks or 1
			remaining, remainingText = CooldownManager:ReadRemaining(trackedId)
		end
	end
	if tempest.stacks ~= stacks then
		TRB.Data.lookupDirty = true
	end
	tempest.stacks, tempest.remaining, tempest.remainingText = stacks, remaining, remainingText
end

---@param pass TRB.Templates.BarPass
local function UpdateTempestConditions(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells|TRB.Classes.Mainline.Shaman.EnhancementSpells]]
	pass.conditions.tempest = tempest.isActive
	pass.conditions.tempest2 = tempest.stacks == spells.tempest.maxStacks
	Color:MarkIndicatorUnavailable(pass.gateState, "tempest2", not tempest.isTracked)
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
local function RefreshTempestLookupData(lookup, lookupLogic, prevState, activeVars)
	if not activeVars or activeVars["$tempestStacks"] then
		local text = BarText:TrackedStacksText(tempest.isActive, tempest.stacks)
		lookupLogic["$tempestStacks"] = tempest.stacks or 0
		if lookupChanged(prevState, "$tempestStacks", text) then
			lookup["$tempestStacks"] = text
		end
	end
	if not activeVars or activeVars["$tempestStacksMax"] then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells|TRB.Classes.Mainline.Shaman.EnhancementSpells]]
		BarText:RefreshNumber("$tempestStacksMax", spells.tempest.maxStacks, lookup, lookupLogic, prevState, activeVars)
	end
	if not activeVars or activeVars["$tempestTime"] then
		local remaining, remainingText = tempest.remaining, tempest.remainingText
		local text = BarText:TrackedTimerText(tempest.isActive, remaining, remainingText)
		-- Secret in combat, so logic only learns whether there is a value.
		lookupLogic["$tempestTime"] = tempest.isActive and (remaining ~= nil or remainingText ~= nil)
		if lookupChanged(prevState, "$tempestTime", text) then
			lookup["$tempestTime"] = text
		end
	end
end

local tempestCues = {
	{ id = "tempest", threshold = 1 },
	{ id = "tempest2", threshold = 2 },
}

---@param pass TRB.Templates.BarPass
local function FireTempestCues(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells|TRB.Classes.Mainline.Shaman.EnhancementSpells]]
	tempestCues[2].threshold = spells.tempest.maxStacks
	-- Charges nothing tracks still count as one.
	AudioCues:FireValueGroup(pass.specSettings, pass.snapshotData, "tempestStacks", tempest.stacks or 1, tempestCues)
end

local TEMPEST_TIME_VARIABLES = { "$tempestTime" }

---Whether Tempest's time left is known.
---@return boolean
local function HasTempestTime()
	return tempest.isActive and (tempest.remaining ~= nil or tempest.remainingText ~= nil)
end

for _, spec in ipairs({ elemental, enhancement }) do
	spec.events = { "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }
	spec.OnEvent = OnOverrideUpdated
	spec.HasClassTimers = function() return HasTempestTime() and BarText:IsAnyInUse(TRB.Data.activeVariables, TEMPEST_TIME_VARIABLES) end
	spec.validVariables["$tempestStacks"] = function() return (tempest.stacks or 0) > 0 end
	spec.validVariables["$tempestStacksMax"] = true
	spec.validVariables["$tempestTime"] = HasTempestTime
end


-- Stormkeeper, whose aura can't be read in combat, so its charges follow casts

---@type TRB.Classes.SnapshotBuff
local stormkeeper

---@param spells TRB.Classes.Mainline.Shaman.ElementalSpells
---@return boolean
local function HasStormkeeperSetBonus(spells)
	return TRB.Functions.Item:HasSetBonus(spells.midnightSeason1SetKey, 4)
end

---@param spells TRB.Classes.Mainline.Shaman.ElementalSpells
---@return integer
local function GetMaxStormkeeperStacks(spells)
	return spells.stormkeeper.maxStacks + (HasStormkeeperSetBonus(spells) and spells.midnightSeason1SetBonus.attributes.fourPieceMaxStacks or 0)
end

---@param spells TRB.Classes.Mainline.Shaman.ElementalSpells
---@param stacks integer
local function AddStormkeeperStacks(spells, stacks)
	-- InitializeCustom, not AddStack, so the snapshot stays isCustom and aura refreshes leave it alone.
	stormkeeper:InitializeCustom(spells.stormkeeper.duration, GetTime(), true, math.min(stormkeeper.applications + stacks, GetMaxStormkeeperStacks(spells)))
end


-- Earth Shock and Earthquake

-- What stands for each with the current talents: Elemental Blast replaces Earth Shock, and Earthquake has a targeted version.
---@type TRB.Classes.SpellThreshold[], TRB.Classes.SpellThreshold[]
local earthShocks, earthquakes = {}, {}

-- Read once per bar update, for the flash, its Color Indicator, and its cue.
local isEarthShockUsable = false

---@param spells TRB.Classes.Mainline.Shaman.ElementalSpells
function elemental.OnSpecLoaded(spells)
	runtime.OnSpecLoaded(spells)
	local talents = runtime.talents --[[@as TRB.Classes.Talents]]
	wipe(earthShocks)
	wipe(earthquakes)
	if talents:IsTalentActive(spells.elementalBlast) then
		earthShocks[1] = spells.elementalBlast
	elseif talents:IsTalentActive(spells.earthShock) then
		earthShocks[1] = spells.earthShock
	end
	for _, earthquake in ipairs({ spells.earthquake, spells.earthquakeTargeted }) do
		if talents:IsTalentActive(earthquake) then
			earthquakes[#earthquakes + 1] = earthquake
		end
	end
	ResetTempest()
end

---@param spells TRB.Classes.SpellThreshold[]
---@param countsFree boolean? # whether a free cast counts even while the client calls it unusable
---@return boolean
local function IsAnyUsable(spells, countsFree)
	for i = 1, #spells do
		if spells[i]:IsUsable() or (countsFree and spells[i]:IsFree()) then
			return true
		end
	end
	return false
end

---@return boolean
function elemental.IsOverThreshold()
	return IsAnyUsable(earthShocks, true)
end

---@return boolean
function elemental.IsFlashing()
	return isEarthShockUsable
end

elemental.validVariables["$earthShockUsable"] = elemental.IsOverThreshold
elemental.validVariables["$elementalBlastUsable"] = elemental.IsOverThreshold
elemental.validVariables["$earthquakeUsable"] = function() return IsAnyUsable(earthquakes, true) end


-- Elemental Blast's buffs, which only the Cooldown Manager sees

---@class TRB.Classes.Mainline.Shaman.BlastBuff
---@field public spellKey string
---@field public target string # what Color Indicators call its node
---@field public anchor string # its bar text anchor
---@field public spellId integer
---@field public buff TRB.Classes.SnapshotBuff
---@field public node integer? # nil while it is turned off

---@type table<string, TRB.Classes.Mainline.Shaman.BlastBuff>
local blastBuffs = {}

for key, name in pairs({ criticalStrike = "CriticalStrike", haste = "Haste", mastery = "Mastery" }) do
	local blast = { spellKey = "elementalBlast" .. name, target = "elementalBlast" .. name .. "Bar", anchor = "ElementalBlast" .. name }
	blastBuffs[key] = blast
	elemental.anchorNodes[blast.anchor] = false
end

-- 12.2 hides each buff's remaining time from bar text in combat, so the engine draws the default timers there.
for key, variable in pairs({ criticalStrike = "$ebCritTime", haste = "$ebHasteTime", mastery = "$ebMasteryTime" }) do
	BarText:RegisterEngineTimer(blastBuffs[key].anchor, "{" .. variable .. "}[" .. variable .. "]")
end

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.Shaman.ElementalSpells
function elemental.InitializeCache(cache, spells)
	for _, blast in pairs(blastBuffs) do
		blast.spellId = spells[blast.spellKey].id
		blast.buff = cache.snapshotData.snapshots[blast.spellId].buff
	end
	stormkeeper = cache.snapshotData.snapshots[spells.stormkeeper.id].buff
end

local blastBuffsBarType = TRB.Classes.BarTypeRegistry:GetInstance():Get("elementalBlastBuffs")

---Gives each buff that is turned on its node, in the user's order.
---@param settings table
---@return boolean isChanged
local function MapBlastBuffs(settings)
	local colorSettings, nodeCount, isChanged = settings.colors.bars.elementalBlastBuffs, 0, false
	for _, key in ipairs(blastBuffsBarType:GetOrderedNodeKeys(colorSettings)) do
		local blast, node = blastBuffs[key], nil
		if colorSettings.nodeColors[key].enabled then
			nodeCount = nodeCount + 1
			node = nodeCount
		end
		if blast.node ~= node then
			blast.node = node
			elemental.anchorNodes[blast.anchor] = node ~= nil and { bar = "elementalBlastBuffs", node = node } or false
			isChanged = true
		end
	end
	return isChanged
end

---Bar text is anchored to the buffs' nodes before the first bar update.
---@param settings table
function elemental.OnBarsBuilding(settings)
	MapBlastBuffs(settings)
end

---@param barKey string
---@param settings table
---@return integer?
function elemental.GetBarNodeCount(barKey, settings)
	return barKey == "elementalBlastBuffs" and blastBuffsBarType:GetEnabledNodeCount(settings.colors.bars.elementalBlastBuffs) or nil
end

---@param pass TRB.Templates.BarPass
function elemental.SeedClassColors(pass)
	local ownColors = pass.specSettings.colors.bars.elementalBlastBuffs
	for key, blast in pairs(blastBuffs) do
		local colors = wipe(pass.colors[blast.target])
		colors.bar, colors.border, colors.background = ownColors.nodeColors[key], ownColors.border.color, ownColors.background.color
	end
end

---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function elemental.barPainters.elementalBlastBuffs(pass, group)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells]]
	-- Without the talent the bar stays hidden.
	if earthShocks[1] ~= spells.elementalBlast then
		return
	end
	local isChanged, allColors, overcap, resource = MapBlastBuffs(pass.specSettings), pass.colors, pass.specSettings.overcap, TRB.Data.resource
	for _, blast in pairs(blastBuffs) do
		local node, target = group:GetNode(blast.node), blast.target
		if node then
			local colors = allColors[target]
			local _, borderCurve, backgroundCurve = Color:GetGradientCurves(Color:GetResolvedGradients(target), colors, overcap)
			Bar:PaintCurvedNode(node, target, colors.bar, colors.border, colors.background, nil, borderCurve, backgroundCurve, resource)
			AuraEngine:SetText(node, BarText:GetEngineTimerStyle(pass.settings.displayText, blast.anchor))
			CooldownManager:DrawBuffTime(node, blast.buff, blast.spellId, blast.spellId)
		end
	end
	if isChanged then
		BarText:CreateBarTextFrames()
	end
end


-- Elemental

-- The Mana bar's text shows at any amount.
elemental.validVariables["$mana"], elemental.validVariables["$manaPercent"] = true, true
elemental.anchorNodes.Mana = { bar = "mana", node = 1 }

elemental.validVariables["$casting"] = function()
	local casting = TRB.Data.snapshotData.casting
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells]]
	return casting.resourceRaw ~= nil and (casting.resourceRaw > 0 or casting.spellId == spells.chainLightning.id)
end
elemental.validVariables["$stormkeeperStacksMax"] = true

---Snapshots what a cast that has just begun will generate or cost.
---@param event trbSpellCastType
---@param spellId integer?
function elemental.OnSpellCast(event, spellId)
	if event ~= "UNIT_SPELLCAST_START" then
		return
	end
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells]]
	local casting, talents = TRB.Data.snapshotData.casting, runtime.talents --[[@as TRB.Classes.Talents]]
	stormkeeper:GetRemainingTime(GetTime())
	for _, spell in ipairs({ spells.lightningBolt, spells.lavaBurst, spells.icefury, spells.chainLightning }) do
		if spellId == spell.id then
			casting:SnapshotKnownSpell(spell, spell.resource)
			return
		end
	end
	if spellId == spells.elementalBlast.id then
		casting:SnapshotKnownSpell(spells.elementalBlast, casting:ReadCastCost(spells.elementalBlast, true))
	elseif spellId == spells.hex.id then
		if talents:IsTalentActive(spells.inundate) and TRB.Data.character.inCombat then
			casting:SnapshotKnownSpell(spells.hex, spells.hex.resource)
		end
	elseif talents:IsTalentActive(spells.stormwell) then
		if spellId == spells.stormkeeper.id then
			casting:SnapshotKnownSpell(spells.stormkeeper, spells.stormwell.resource)
		elseif spellId == spells.tempest.castId and talents:IsTalentActive(spells.arcDischarge) and not stormkeeper.isActive then
			-- SimC-modeled bug: Arc Discharge granting a fresh Stormkeeper charge triggers Stormwell's gain.
			casting:SnapshotKnownSpell(spells.tempest, spells.stormwell.resource)
		end
	end
end

---@param spellId integer?
function elemental.OnSpellCastSucceeded(spellId)
	StartLongAscendance(spellId)
	stormkeeper:GetRemainingTime(GetTime())
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells]]
	if spellId == spells.stormkeeper.id then
		AddStormkeeperStacks(spells, spells.stormkeeper.attributes.stacks + (HasStormkeeperSetBonus(spells) and spells.midnightSeason1SetBonus.attributes.fourPieceStacks or 0))
	elseif spellId == spells.tempest.castId and runtime.talents:IsTalentActive(spells.arcDischarge) then
		AddStormkeeperStacks(spells, spells.arcDischarge.attributes.stormkeeperStacks)
	elseif spellId == spells.lightningBolt.id or spellId == spells.chainLightning.id then
		stormkeeper:RemoveStack()
	end
end

---@param currentTime number
function elemental.UpdateClassSnapshot(currentTime)
	ascendance:GetRemainingTime(currentTime)
	stormkeeper:GetRemainingTime(currentTime)
	for _, blast in pairs(blastBuffs) do
		local isUp = CooldownManager:HasSignal(blast.spellId, Signal.APPLICATIONS, buffViewers)
		CooldownManager:RefreshTrackedBuff(blast.buff, blast.spellId, isUp)
	end
	UpdateTempest(TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells]], currentTime)
	isEarthShockUsable = IsAnyUsable(earthShocks)
end

---@param pass TRB.Templates.BarPass
function elemental.UpdateClassConditions(pass)
	UpdateTempestConditions(pass)
	pass.conditions.earthShock = isEarthShockUsable
	pass.conditions.earthquake = IsAnyUsable(earthquakes)
end

---@param pass TRB.Templates.BarPass
function elemental.UpdateClassAudio(pass)
	AudioCues:Fire(pass.specSettings, pass.snapshotData, "esReady", isEarthShockUsable)
	FireTempestCues(pass)
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function elemental.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	if not activeVars or activeVars["$earthShockUsable"] or activeVars["$elementalBlastUsable"] or activeVars["$earthquakeUsable"] then
		local isUsable = IsAnyUsable(earthShocks, true)
		lookupLogic["$earthShockUsable"], lookupLogic["$elementalBlastUsable"] = isUsable, isUsable
		lookupLogic["$earthquakeUsable"] = IsAnyUsable(earthquakes, true)
		lookup["$earthShockUsable"], lookup["$elementalBlastUsable"], lookup["$earthquakeUsable"] = "", "", ""
	end
	if not activeVars or activeVars["$stormkeeperStacksMax"] then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.ElementalSpells]]
		BarText:RefreshNumber("$stormkeeperStacksMax", GetMaxStormkeeperStacks(spells), lookup, lookupLogic, prevState, activeVars)
	end
	RefreshTempestLookupData(lookup, lookupLogic, prevState, activeVars)
end


-- Enhancement

enhancement.UpdateClassConditions = UpdateTempestConditions
enhancement.UpdateClassAudio = FireTempestCues
enhancement.RefreshClassLookupData = RefreshTempestLookupData

enhancement.validVariables["$casting"] = function()
	local casting = TRB.Data.snapshotData.casting
	return casting.resourceRaw ~= nil and casting.resourceRaw ~= 0
end

---@type TRB.Classes.SnapshotBuff
local maelstromWeapon

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.Shaman.EnhancementSpells
function enhancement.InitializeCache(cache, spells)
	cache.character.maxResource2 = spells.maelstromWeapon.maxStacks
	maelstromWeapon = cache.snapshotData.snapshots[spells.maelstromWeapon.id].buff
end

---@param spells TRB.Classes.Mainline.Shaman.EnhancementSpells
function enhancement.OnSpecLoaded(spells)
	runtime.OnSpecLoaded(spells)
	ResetTempest()
end

---@return integer
function enhancement.GetSecondaryCount()
	return maelstromWeapon.applications
end

---The Compressed View shows two stacks per node.
---@param barKey string
---@param settings table
---@return integer?
function enhancement.GetBarNodeCount(barKey, settings)
	local maxStacks = TRB.Data.character.maxResource2
	return barKey == "secondary" and settings.colors.comboPoints.compressedView and math.ceil(maxStacks / 2) or nil
end

---Starts Ascendance, which Doom Winds brings along for a shorter time.
---@param spellId integer?
function enhancement.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.EnhancementSpells]]
	local cast = spellId == spells.ascendance.castId and spells.ascendance or spellId == spells.doomWinds.castId and spells.doomWinds or nil
	if cast ~= nil then
		ascendance:InitializeCustom(cast.duration, GetTime())
	end
end

---@param currentTime number
function enhancement.UpdateClassSnapshot(currentTime)
	ascendance:GetRemainingTime(currentTime)
	maelstromWeapon:GetRemainingTime(currentTime)
	-- Custom threshold lines on the Compressed View compare against all of the stacks, and no event says that they ran out.
	local attributes, stacks = TRB.Data.snapshotData.attributes, maelstromWeapon.applications
	if attributes.maelstromWeaponStacks ~= stacks then
		attributes.maelstromWeaponStacks = stacks
		TRB.Data.lookupDirty = true
	end
	UpdateTempest(TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Shaman.EnhancementSpells]], currentTime)
end

---The color of a filled Maelstrom Weapon node by the stack it stands for.
---@param ownColors table
---@param place integer
---@param maxStacks integer
---@param half integer
---@return table
local function GetStackFill(ownColors, place, maxStacks, half)
	if place == maxStacks then
		return ownColors.final
	elseif place == maxStacks - 1 then
		return ownColors.penultimate
	elseif place > half then
		return ownColors.overflowBase
	elseif place == half then
		return ownColors.fiveStack
	end
	return ownColors.base
end

---Draws Maelstrom Weapon with a node per stack, or with the upper half of its stacks over the lower half.
---@param pass TRB.Templates.BarPass
---@param stacks integer
function enhancement.PaintSecondary(pass, stacks)
	local group, maxStacks = pass.barGroups.secondary, TRB.Data.character.maxResource2
	local ownColors = pass.specSettings.colors.comboPoints
	local isCompressed = ownColors.compressedView
	local nodeCount = isCompressed and math.ceil(maxStacks / 2) or maxStacks
	if Bar:IsGroupHeld(group, nodeCount, stacks, maxStacks) then
		return
	end

	local colors, isFillClaimed = pass.colors.maelstromWeaponBar, pass.claimed.maelstromWeaponBar.bar
	local half, sameColor = math.ceil(maxStacks / 2), pass.specSettings.comboPoints.sameColor
	for x = 1, nodeCount do
		local isFilled, place = stacks >= x, x
		if isCompressed and stacks > half then
			-- A node without a second stack yet is as full as its half gets.
			place = stacks < x + half and half or sameColor and stacks or x + half
		elseif sameColor and not isCompressed then
			place = stacks
		end
		local fill = colors.bar
		if isFilled and not isFillClaimed then
			fill = GetStackFill(ownColors, place, maxStacks, half)
		end
		local node = group:GetNode(x)
		if node then
			Bar:SetBarNodeValue(pass.settings, nodeKeys.comboPoint[x], node, isFilled and 1 or 0, 1)
			Bar:PaintNode(node, "maelstromWeaponBar", fill, colors.border, colors.background)
		end
	end
	Bar:HoldGroup(group, nodeCount, stacks, maxStacks)
end
