local _, TRB = ...
if TRB.Data.character.classId ~= 12 then --Only do this if we're on a Demon Hunter!
	return
end

local Bar = TRB.Functions.Bar
local BarText = TRB.Functions.BarText
local Color = TRB.Functions.Color
local Threshold = TRB.Functions.Threshold
local nodeKeys = Bar.nodeKeys
local frameLevels = TRB.Data.constants.frameLevels

-- Demon Hunter runtime. The runtime template builds the bars, bar text, and spec switching declared in
-- Classes\DemonHunterClasses.lua; Metamorphosis, Blind Fury, Soul Fragments, Collapsing Star, and Star Remnant are
-- tracked here.
local runtime = TRB.Templates.Runtime:Install("demonhunter")
local havoc, vengeance, devourer = runtime.specs.havoc, runtime.specs.vengeance, runtime.specs.devourer


-- What the specializations share

---Metamorphosis, which is Void Metamorphosis for Devourer.
---@return TRB.Classes.SnapshotBuff
local function GetMetamorphosis()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.HavocSpells|TRB.Classes.Mainline.DemonHunter.VengeanceSpells|TRB.Classes.Mainline.DemonHunter.DevourerSpells]]
	return TRB.Data.snapshotData.snapshots[spells.metamorphosis.id].buff
end

---Ends a Metamorphosis that ran out, before anything drawn asks whether it is up.
---@param currentTime number
local function UpdateMetamorphosis(currentTime)
	local metamorphosis = GetMetamorphosis()
	metamorphosis:GetRemainingTime(currentTime)
	runtime.stance = metamorphosis.isActive and "metamorphosis" or "normal"
end
runtime.UpdateClassSnapshot = UpdateMetamorphosis

---Snapshots a channel that has just begun.
---@param spell TRB.Classes.SpellBase
local function SnapshotChannel(spell)
	local casting = TRB.Data.snapshotData.casting
	local _, _, _, startTime, endTime = UnitChannelInfo("player")
	casting.spellId, casting.icon = spell.id, spell.icon
	casting.startTime, casting.endTime = startTime / 1000, endTime / 1000
end

---Forgets the state that only events tell.
function TRB.Functions.Class:ResetProcsOnDeath()
	local attributes = TRB.Data.snapshotData.attributes
	attributes.untetheredRageActive = false
	attributes.eyeBeamOverride = false
	attributes.shatteredDestinyFury = 0
end


-- Havoc

-- The abilities that cost Fury, by spell id.
---@type table<integer, TRB.Classes.SpellThreshold>
local furySpenders = {}

---@param _ TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.DemonHunter.HavocSpells
function havoc.InitializeCache(_, spells)
	for _, spell in pairs(spells) do
		if spell.primaryResourceType ~= nil then
			furySpenders[spell.id] = spell
		end
	end
end

---Reads whether Abyssal Gaze is in Eye Beam's place, which a loading screen doesn't announce again.
---@param spells TRB.Classes.Mainline.DemonHunter.HavocSpells
function havoc.OnSpecLoaded(spells)
	TRB.Data.snapshotData.attributes.eyeBeamOverride = C_Spell.GetOverrideSpell(spells.eyeBeam.id) == spells.abyssalGaze.id
end

havoc.events = { "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }

---@param _ string
---@param spellId integer
---@param overrideSpellId integer?
function havoc.OnEvent(_, spellId, overrideSpellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.HavocSpells]]
	if spellId == spells.eyeBeam.id then
		TRB.Data.snapshotData.attributes.eyeBeamOverride = overrideSpellId == spells.abyssalGaze.id
	end
end

---Sets the Fury that Blind Fury generates over the rest of a channel.
---@param spells TRB.Classes.Mainline.DemonHunter.HavocSpells
---@param currentTime number
local function UpdateBlindFury(spells, currentTime)
	local casting, blindFury = TRB.Data.snapshotData.casting, spells.blindFury
	local ticks = TRB.Functions.Number:RoundTo((casting.endTime - currentTime) / blindFury:GetTickRate(), 0, "ceil", true)
	local fury = math.max(ticks * blindFury.resource * runtime.talents.talents[blindFury.id].currentRank, 0)
	if casting.resourceRaw ~= fury then
		casting.resourceRaw, casting.resourceFinal = fury, fury
		-- The count drops with time, not on an event.
		TRB.Data.lookupDirty = true
	end
end

---@param currentTime number
function havoc.UpdateClassSnapshot(currentTime)
	UpdateMetamorphosis(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.HavocSpells]]
	local castId = TRB.Data.snapshotData.casting.spellId
	if (castId == spells.eyeBeam.id or castId == spells.abyssalGaze.id) and runtime.talents:IsTalentActive(spells.blindFury) then
		UpdateBlindFury(spells, currentTime)
	end
end

---Eye Beam and Abyssal Gaze generate Fury with Blind Fury, and start or extend Metamorphosis with Demonic.
---@param event trbSpellCastType
---@param spellId integer
function havoc.OnSpellCast(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.HavocSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local isAbyssalGaze, casting = spellId == spells.abyssalGaze.id, snapshotData.casting
	if event ~= "UNIT_SPELLCAST_CHANNEL_START" or not (isAbyssalGaze or spellId == spells.eyeBeam.id) or casting.spellId == spellId then
		return
	end
	local currentTime = GetTime()
	if runtime.talents:IsTalentActive(spells.blindFury) then
		SnapshotChannel(isAbyssalGaze and spells.abyssalGaze or spells.eyeBeam)
		UpdateBlindFury(spells, currentTime)
	end
	if runtime.talents:IsTalentActive(spells.demonic) then
		local metamorphosis = GetMetamorphosis()
		if not metamorphosis.isActive then
			snapshotData.attributes.shatteredDestinyFury = 0
		end
		local channelTime = (casting.endTime or 0) - (casting.startTime or 0)
		metamorphosis:AddTimeOrInitializeCustom(spells.demonic.duration + channelTime, currentTime)
	end
end

---Extends Metamorphosis by the Fury spent during it.
---@param spells TRB.Classes.Mainline.DemonHunter.HavocSpells
---@param spender TRB.Classes.SpellThreshold
local function UpdateShatteredDestiny(spells, spender)
	local attributes, shatteredDestiny = TRB.Data.snapshotData.attributes, spells.shatteredDestiny.attributes
	local fury = (attributes.shatteredDestinyFury or 0) + spender:GetPrimaryResourceCost(true)
	local extensions = math.floor(fury / shatteredDestiny.resourceRequired)
	if extensions > 0 then
		GetMetamorphosis():AddTimeOrInitializeCustom(extensions * shatteredDestiny.durationMod, GetTime())
	end
	attributes.shatteredDestinyFury = fury % shatteredDestiny.resourceRequired
end

---@param spellId integer
function havoc.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.HavocSpells]]
	local metamorphosis = GetMetamorphosis()
	if spellId == spells.metamorphosis.castId then
		if not metamorphosis.isActive then
			TRB.Data.snapshotData.attributes.shatteredDestinyFury = 0
		end
		metamorphosis:AddTimeOrInitializeCustom(spells.metamorphosis.duration, GetTime())
	end
	local spender = furySpenders[spellId]
	if spender ~= nil and metamorphosis.isActive and runtime.talents:IsTalentActive(spells.shatteredDestiny) then
		UpdateShatteredDestiny(spells, spender)
	end
end


-- Vengeance

vengeance.events = {
	"SPELL_UPDATE_USES",
	"SPELL_UPDATE_COOLDOWN",
	"SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",
	"SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",
}

---Reads the Soul Fragments, which Spirit Bomb counts. Secret in combat.
---@param spells TRB.Classes.Mainline.DemonHunter.VengeanceSpells
local function ReadSoulFragments(spells)
	TRB.Data.snapshotData.attributes.resource2 = C_Spell.GetSpellCastCount(spells.spiritBomb.id) or 0
	-- A secret count can't be compared to the last one.
	TRB.Data.lookupDirty = true
end
-- Their event is only heard while the specialization is turned on, so they may have changed since.
vengeance.CheckClassCharacter = ReadSoulFragments

---Starts Metamorphosis over at its full duration.
---@param spells TRB.Classes.Mainline.DemonHunter.VengeanceSpells
local function StartMetamorphosis(spells)
	local duration = spells.metamorphosis.duration
	if runtime.talents:IsTalentActive(spells.vengefulBeast) then
		duration = duration + spells.vengefulBeast.duration
	end
	GetMetamorphosis():InitializeCustom(duration, GetTime())
end

---@param event string
---@param spellId integer
function vengeance.OnEvent(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.VengeanceSpells]]
	if event == "SPELL_UPDATE_USES" then
		if spellId == spells.spiritBomb.id then
			ReadSoulFragments(spells)
		end
	elseif event == "SPELL_UPDATE_COOLDOWN" then
		-- Last Resort sets off Uncontained Fel, and starts Metamorphosis with it.
		if spellId == spells.uncontainedFel.id then
			StartMetamorphosis(spells)
		end
	elseif spellId == spells.metamorphosis.id and (event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" or runtime.talents:IsTalentActive(spells.untetheredRage)) then
		TRB.Data.snapshotData.attributes.untetheredRageActive = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
	end
end

---@param spellId integer
function vengeance.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.VengeanceSpells]]
	if spellId ~= spells.metamorphosis.castId then
		return
	elseif TRB.Data.snapshotData.attributes.untetheredRageActive then
		GetMetamorphosis():AddTimeOrInitializeCustom(spells.untetheredRage.duration, GetTime())
	else
		StartMetamorphosis(spells)
	end
end

-- The count can be secret, so there is no telling whether it is above zero.
vengeance.validVariables["$soulFragments"], vengeance.validVariables["$comboPoints"] = false, false

---Draws the Soul Fragments, where the count can be secret: each node gets all of it, and its own range fills it.
---@param pass TRB.Templates.BarPass
---@param soulFragments integer
function vengeance.PaintSecondary(pass, soulFragments)
	local group, max = pass.barGroups.secondary, TRB.Data.character.maxResource2
	if Bar:RefreshHeldCount(group, max, soulFragments) then
		return
	end
	local colors, ownColors = pass.colors.soulFragmentsBar, pass.specSettings.colors.comboPoints
	local isFillClaimed = pass.claimed.soulFragmentsBar.bar
	-- The fill goes by the node's place, so a gradient only colors the border and background.
	local _, borderCurve, backgroundCurve = Color:GetGradientCurves(Color:GetResolvedGradients("soulFragmentsBar"), colors, pass.specSettings.overcap)
	for x = 1, max do
		local node = group:GetNode(x)
		local fill = not isFillClaimed and Bar:GetPlaceFill(ownColors, x, max) or colors.bar
		-- Its place as the maximum, as a plain count is scaled to the node's range.
		Bar:SetBarNodeValue(pass.settings, nodeKeys.soulFragment[x], node, soulFragments, x)
		Bar:PaintCurvedNode(node, "soulFragmentsBar", fill, colors.border, colors.background, nil, borderCurve, backgroundCurve, TRB.Data.resource)
	end
	Bar:HoldCount(group, max, soulFragments)
end


-- Devourer

-- How long the bar keeps its last count while the client trades one buff for the other, in seconds.
local COUNT_HOLD = 0.2
local COUNT_HOLD_FULL_UPDATE = 0.6
local lastCount, lastCountAt = 0, 0

-- The bar text variables that each show the same thing.
local COUNT_VARIABLES = { "$soulFragments", "$comboPoints", "$collapsingStar", "$collapsingStars" }
local MAX_VARIABLES = { "$soulFragmentsMax", "$comboPointsMax", "$collapsingStarMax", "$collapsingStarsMax" }
local META_TIME_VARIABLES = { "$metaTime", "$metamorphosisTime", "$voidMetaTime", "$voidMetamorphosisTime" }
local STAR_USABLE_VARIABLES = { "$collapsingStarUsable", "$collapsingStarsUsable" }

---@return TRB.Classes.Mainline.DemonHunter.DevourerSpells
local function GetDevourerSpells()
	return TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.DevourerSpells]]
end

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.DemonHunter.DevourerSpells
function devourer.InitializeCache(cache, spells)
	local max = spells.soulFragments.attributes.maxResource
	-- The character's is the range Core gives the bar's node until the bar is first drawn.
	cache.snapshotData.attributes.maxResource2, cache.character.maxResource2Value = max, max
end

---@param spells TRB.Classes.Mainline.DemonHunter.DevourerSpells
function devourer.OnSpecLoaded(spells)
	local soulFragments = TRB.Data.snapshotData.snapshots[spells.soulFragments.id].buff
	soulFragments:Refresh()
	-- The aura can take a moment to come back after a loading screen.
	C_Timer.After(0, function()
		C_Timer.After(0.05, function()
			soulFragments:Refresh()
		end)
	end)

	-- Void Metamorphosis has no time left to show, and what can be cast is for logic only.
	local lookup, lookupLogic = TRB.Data.lookup, TRB.Data.lookupLogic
	for _, variable in ipairs(META_TIME_VARIABLES) do
		lookup[variable], lookupLogic[variable] = "", 0
	end
	for _, variable in ipairs(STAR_USABLE_VARIABLES) do
		lookup[variable] = ""
	end
	lookup["$voidRayUsable"] = ""
end

---How many Soul Fragments start Void Metamorphosis.
---@param spells TRB.Classes.Mainline.DemonHunter.DevourerSpells
---@return integer
local function GetMaxSoulFragments(spells)
	local max, talents = spells.soulFragments.attributes.maxResource, runtime.talents
	if talents:IsTalentActive(spells.soulGlutton) then
		max = max + spells.soulGlutton.attributes.maxResourceMod
	end
	if talents:IsTalentActive(spells.surrenderToTheVoid) then
		max = max + spells.surrenderToTheVoid.attributes.maxResourceMod
	end
	return max
end

---How many Soul Fragments a Collapsing Star needs; the Midnight Season 3 2pc lowers it.
---@param spells TRB.Classes.Mainline.DemonHunter.DevourerSpells
---@return integer
local function GetCollapsingStarCost(spells)
	local cost = spells.collapsingStarThreshold.resource
	if TRB.Functions.Item:HasSetBonus(spells.midnightSeason3SetKey, 2) then
		cost = cost + spells.midnightSeason3SetBonus.attributes.twoPieceResourceMod
	end
	return cost
end

---The stacks of Star Remnant, which are counted by hand: the aura is secret in combat.
---@return TRB.Classes.SnapshotBuff
local function GetStarRemnant()
	return TRB.Data.snapshotData.snapshots[GetDevourerSpells().starRemnant.id].buff
end

---Corrects the count from the aura, which reads plain only while auras are unrestricted.
local function SyncStarRemnant()
	if InCombatLockdown() or (C_Secrets ~= nil and C_Secrets.ShouldAurasBeSecret ~= nil and C_Secrets.ShouldAurasBeSecret() == true) then
		return
	end
	local starRemnant = GetStarRemnant()
	-- A hand count skips the aura read, so drop the mark for this one read.
	starRemnant.isCustom = false
	starRemnant:Refresh()
	TRB.Data.lookupDirty = true
end

devourer.events = { "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "CHALLENGE_MODE_START", "TRAIT_CONFIG_UPDATED" }

---The game removes Star Remnant when a raid encounter or a Mythic+ run starts, and on a talent change.
---@param event string
function devourer.OnEvent(event)
	if event == "PLAYER_REGEN_ENABLED" then
		SyncStarRemnant()
	elseif event ~= "ENCOUNTER_START" or select(2, IsInInstance()) == "raid" then
		local starRemnant = GetStarRemnant()
		if starRemnant.isActive then
			starRemnant:Reset(nil, true)
			TRB.Data.lookupDirty = true
		end
	end
end

---@param spellId integer?
function devourer.OnSpellCastSucceeded(spellId)
	local spells, starRemnant = GetDevourerSpells(), GetStarRemnant()
	if spellId == spells.collapsingStarThreshold.id then
		if TRB.Functions.Item:HasSetBonus(spells.midnightSeason3SetKey, 4) then
			if starRemnant.isActive then
				starRemnant:AddStack()
			else
				starRemnant:InitializeCustomSimple(true)
			end
			TRB.Data.lookupDirty = true
		end
	-- Each Consume once Void Metamorphosis is over calls down one Star Remnant.
	elseif spellId == spells.consume.id and starRemnant.isActive and not GetMetamorphosis().isActive then
		starRemnant:RemoveStack()
		TRB.Data.lookupDirty = true
	end
end

---Reads what the Soul Fragments bar shows: Collapsing Star's stacks while that is up, else the Soul Fragments.
---@param currentTime number
function devourer.UpdateClassSnapshot(currentTime)
	UpdateMetamorphosis(currentTime)
	local spells, snapshotData = GetDevourerSpells(), TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots, attributes = snapshotData.snapshots, snapshotData.attributes
	-- A Star Remnant count the aura layer read is kept by hand from there: a read in combat finds nothing and would clear it.
	local starRemnant = GetStarRemnant()
	if starRemnant.isActive then
		starRemnant.isCustom = true
	end

	local collapsingStar, soulFragments = snapshots[spells.collapsingStar.id].buff, snapshots[spells.soulFragments.id].buff
	local isCollapsingStar = collapsingStar.isActive
	local count = isCollapsingStar and collapsingStar.applications or soulFragments.applications
	if isCollapsingStar or soulFragments.isActive then
		lastCount, lastCountAt = count, currentTime
	elseif lastCount > 0 and (currentTime - lastCountAt <= COUNT_HOLD
		or (count == 0 and currentTime - (attributes.devourerTransitionAt or 0) <= COUNT_HOLD_FULL_UPDATE)) then
		count = lastCount
	end

	-- Custom thresholds follow one of the two by this.
	attributes.devourerCollapsingStarActive = isCollapsingStar
	attributes.maxResource2 = isCollapsingStar and spells.collapsingStar.attributes.maxResource or GetMaxSoulFragments(spells)
	if attributes.resource2 ~= count then
		attributes.resource2 = count
		-- The holds end with time, not on an event.
		TRB.Data.lookupDirty = true
	end
end

---Void Ray shows its channel, and Consume the Fury it generates.
---@param event trbSpellCastType
---@param spellId integer
function devourer.OnSpellCast(event, spellId)
	local spells, casting = GetDevourerSpells(), TRB.Data.snapshotData.casting
	if event == "UNIT_SPELLCAST_CHANNEL_START" and spellId == spells.voidRay.id and casting.spellId ~= spellId then
		SnapshotChannel(spells.voidRay)
	elseif event == "UNIT_SPELLCAST_START" and spellId == spells.consume.id then
		local fury = spells.consume.resource
		if runtime.talents:IsTalentActive(spells.celestialEcoes) then
			fury = fury + spells.celestialEcoes.attributes.resourceMod
		end
		casting.startTime = GetTime()
		casting.spellId, casting.icon = spells.consume.id, spells.consume.icon
		casting.resourceRaw, casting.resourceFinal = fury, fury
	end
end

---@return boolean
local function IsVoidRayUsable()
	return not GetMetamorphosis().isActive and GetDevourerSpells().voidRay:IsUsable()
end

---Whether there are enough stacks to cast Collapsing Star.
---@return boolean
local function IsCollapsingStarUsable()
	local spells = GetDevourerSpells()
	return TRB.Data.snapshotData.snapshots[spells.collapsingStar.id].buff.applications >= GetCollapsingStarCost(spells)
end

---Whether the character is in a Void Metamorphosis that brings Collapsing Star.
---@return boolean
local function CanBuildCollapsingStar()
	return GetMetamorphosis().isActive and runtime.talents:IsTalentActive(GetDevourerSpells().collapsingStar)
end

---@param pass TRB.Templates.BarPass
function devourer.UpdateClassConditions(pass)
	local conditions, spells = pass.conditions, pass.spells --[[@as TRB.Classes.Mainline.DemonHunter.DevourerSpells]]
	conditions.voidMetamorphosisReady = pass.snapshots[spells.soulFragments.id].buff.applications >= pass.snapshotData.attributes.maxResource2
	conditions.collapsingStarReady = IsCollapsingStarUsable()
	conditions.voidRayReady = IsVoidRayUsable()
end

---Draws the Collapsing Star line, which goes by the buff's stacks rather than by the spell's cost.
---@param pass TRB.Templates.BarPass
---@param node TRB.Classes.BarNode
---@param max integer
local function PaintCollapsingStarLine(pass, node, max)
	local spells, settings = pass.spells --[[@as TRB.Classes.Mainline.DemonHunter.DevourerSpells]], pass.settings
	local spell = spells.collapsingStarThreshold
	local line, dictEntry = node:GetThresholds()[1], settings.thresholds.thresholdDictionary[spell.settingKey]
	if not dictEntry.enabled or not CanBuildCollapsingStar() then
		Threshold:Hide(spell.settingKey, line)
		return
	elseif line == nil then
		line = CreateFrame("Frame", nil, node:GetFrame()) --[[@as TRB.Classes.ThresholdFrame]]
		Threshold:ResetThresholdLineComboPoint(line, settings)
		node:RegisterThreshold(line)
	end

	local isUsable = pass.conditions.collapsingStarReady
	local colorKey = isUsable and "over" or "under"
	local isShown, isStatic, staticColor = Threshold:PrepareClassLine(spell, settings)
	local colorMode = isStatic and "shared" or Threshold:GetColorMode(dictEntry.colors[colorKey])
	if not isShown or colorMode == "hidden" then
		Threshold:Hide(spell.settingKey, line)
		return
	end
	local colors = colorMode == "override" and dictEntry.colors or settings.colors.threshold
	line:SetFrameLevel(isUsable and frameLevels.thresholdOver or frameLevels.thresholdUnder)
	Threshold:Show(spell.settingKey, line)
	Color:SetThresholdColor(line, staticColor or colors[colorKey].color, true)
	Threshold:RepositionThreshold(settings, spell.settingKey, line, true, node:GetFrame(), GetCollapsingStarCost(spells), max)
end

---Draws the Soul Fragments bar: one node, up to what the buff it shows can hold.
---@param pass TRB.Templates.BarPass
---@param count integer
function devourer.PaintSecondary(pass, count)
	local group, max, stance = pass.barGroups.secondary, pass.snapshotData.attributes.maxResource2, runtime.stance
	local node = group:GetNode(1) --[[@as TRB.Classes.BarNode]]
	if not Bar:IsGroupHeld(group, 1, count, max, stance) then
		if node.rangeMax ~= max then
			node:SetMinMax(0, max)
		end
		node:SetValue(math.min(count, max), false)

		local colors = pass.colors.soulFragmentsBar
		local fill = colors.bar
		if stance == "metamorphosis" and not pass.claimed.soulFragmentsBar.bar then
			fill = pass.specSettings.colors.comboPoints.collapsingStar
		end
		local _, borderCurve, backgroundCurve = Color:GetGradientCurves(Color:GetResolvedGradients("soulFragmentsBar"), colors, pass.specSettings.overcap)
		Bar:PaintCurvedNode(node, "soulFragmentsBar", fill, colors.border, colors.background, nil, borderCurve, backgroundCurve, TRB.Data.resource)
		Bar:HoldGroup(group, 1, count, max, stance)
	end
	PaintCollapsingStarLine(pass, node, max)
end

-- Collapsing Star's line sounds by its stacks, below.
devourer.thresholdAudioTarget = "primary"

---@param pass TRB.Templates.BarPass
function devourer.UpdateClassAudio(pass)
	local settingKey = GetDevourerSpells().collapsingStarThreshold.settingKey
	local audio = pass.settings.thresholds.thresholdDictionary[settingKey].audio
	if audio.enabled and audio.sound then
		Threshold:LatchThresholdCue(pass.snapshotData, settingKey, audio, CanBuildCollapsingStar() and IsCollapsingStarUsable())
	end
end

---Whether the bar shows Collapsing Star's stacks.
---@return boolean
local function IsShowingCollapsingStar()
	local spells = GetDevourerSpells()
	return TRB.Data.snapshotData.snapshots[spells.collapsingStar.id].buff.isActive and runtime.talents:IsTalentActive(spells.collapsingStar)
end

---Whether Rolling Torment adds Fury for each stack.
---@return boolean
local function IsRollingTormentActive()
	return GetMetamorphosis().isActive and runtime.talents:IsTalentActive(GetDevourerSpells().rollingTorment)
end

for _, variable in ipairs(META_TIME_VARIABLES) do
	devourer.validVariables[variable] = function() return GetMetamorphosis().isActive end
end
for _, variable in ipairs({ "$soulFragments", "$soulFragmentsMax", "$comboPoints", "$comboPointsMax" }) do
	devourer.validVariables[variable] = true
end
for _, variable in ipairs({ "$collapsingStar", "$collapsingStarMax", "$collapsingStars", "$collapsingStarsMax" }) do
	devourer.validVariables[variable] = IsShowingCollapsingStar
end
for _, variable in ipairs(STAR_USABLE_VARIABLES) do
	devourer.validVariables[variable] = IsCollapsingStarUsable
end
devourer.validVariables["$voidRayUsable"] = IsVoidRayUsable
devourer.validVariables["$rollingTormentFury"] = IsRollingTormentActive
devourer.validVariables["$starRemnantStacks"] = function() return GetStarRemnant().isActive end
devourer.validVariables["$starRemnantMaxStacks"] = true

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function devourer.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells, attributes = GetDevourerSpells(), TRB.Data.snapshotData.attributes
	local count, max = attributes.resource2, attributes.maxResource2
	-- Without Collapsing Star, nothing builds up during Void Metamorphosis.
	if GetMetamorphosis().isActive and not runtime.talents:IsTalentActive(spells.collapsingStar) then
		count, max = 0, 0
	end
	for i = 1, #COUNT_VARIABLES do
		BarText:RefreshNumber(COUNT_VARIABLES[i], count, lookup, lookupLogic, prevState, activeVars)
		BarText:RefreshNumber(MAX_VARIABLES[i], max, lookup, lookupLogic, prevState, activeVars)
	end
	local fury = IsRollingTormentActive() and count * spells.rollingTorment.attributes.resourceMod or 0
	BarText:RefreshNumber("$rollingTormentFury", fury, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshNumber("$starRemnantStacks", GetStarRemnant().applications or 0, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshNumber("$starRemnantMaxStacks", spells.starRemnant.maxStacks, lookup, lookupLogic, prevState, activeVars)

	if not activeVars or activeVars["$voidRayUsable"] then
		lookupLogic["$voidRayUsable"] = IsVoidRayUsable()
	end
	local isUsable = IsCollapsingStarUsable()
	for i = 1, #STAR_USABLE_VARIABLES do
		lookupLogic[STAR_USABLE_VARIABLES[i]] = isUsable
	end
end
