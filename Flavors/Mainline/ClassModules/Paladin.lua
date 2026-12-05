local _, TRB = ...
if TRB.Data.character.classId ~= 2 then --Only do this if we're on an Paladin!
	return
end

local L = TRB.Localization
TRB.Functions.Class = TRB.Functions.Class or {}
local lookupChanged = TRB.Functions.BarText.LookupChanged
local Threshold = TRB.Functions.Threshold
local Bar = TRB.Functions.Bar
local nodeKeys = Bar.nodeKeys
local Color = TRB.Functions.Color
local Character = TRB.Functions.Character
-- Inside the 20Hz tick these reuse player/pet curve results until the next power or health event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent
local frameLevels = TRB.Data.constants.frameLevels

local targetsTimerFrame = TRB.Frames.targetsTimerFrame


local talents --[[@as TRB.Classes.Talents]]

Global_TwintopResourceBar = {}

---@type table<string, TRB.Classes.SpecCache>
local specCache = {
	paladin_holy = TRB.Classes.SpecCache:New(),
	paladin_protection = TRB.Classes.SpecCache:New(),
	paladin_retribution = TRB.Classes.SpecCache:New()
}
TRB.Data.specCache = specCache

local function FillSpecializationCache()
	-- Holy
	specCache.paladin_holy.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		},
	}

	specCache.paladin_holy.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 1,
		maxResource = 100,
		effects = {
		},
		items = {
		}
	}
	
	---@type TRB.Classes.Mainline.Paladin.HolySpells
	specCache.paladin_holy.spellsData.spells = TRB.Classes.Mainline.Paladin.HolySpells:New()
	local spells = specCache.paladin_holy.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]

	specCache.paladin_holy.snapshotData.attributes.manaRegen = 0
	---@type TRB.Classes.Snapshot
	specCache.paladin_holy.snapshotData.snapshots[spells.divinePurpose.id] = TRB.Classes.Snapshot:New(spells.divinePurpose)

	specCache.paladin_holy.barTextVariables = {
		icons = {},
		values = {}
	}

	-- Protection
	specCache.paladin_protection.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		},
	}

	specCache.paladin_protection.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 2,
		maxResource = 100,
		effects = {
		},
	}
	
	---@type TRB.Classes.Mainline.Paladin.ProtectionSpells
	specCache.paladin_protection.spellsData.spells = TRB.Classes.Mainline.Paladin.ProtectionSpells:New()
	local spells = specCache.paladin_protection.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.ProtectionSpells]]

	specCache.paladin_protection.snapshotData.attributes.manaRegen = 0
	---@type TRB.Classes.Snapshot
	specCache.paladin_protection.snapshotData.snapshots[spells.divinePurpose.id] = TRB.Classes.Snapshot:New(spells.divinePurpose)

	specCache.paladin_protection.barTextVariables = {
		icons = {},
		values = {}
	}

	-- Retribution
	specCache.paladin_retribution.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		},
	}

	specCache.paladin_retribution.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 3,
		maxResource = 100,
		effects = {
		},
	}
	
	---@type TRB.Classes.Mainline.Paladin.RetributionSpells
	specCache.paladin_retribution.spellsData.spells = TRB.Classes.Mainline.Paladin.RetributionSpells:New()
	local spells = specCache.paladin_retribution.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]

	specCache.paladin_retribution.snapshotData.attributes.manaRegen = 0
	specCache.paladin_retribution.snapshotData.attributes.holyPowerAtLastUpdate = 0
	---@type TRB.Classes.Snapshot
	specCache.paladin_retribution.snapshotData.snapshots[spells.divinePurpose.id] = TRB.Classes.Snapshot:New(spells.divinePurpose)
	---@type TRB.Classes.Snapshot
	specCache.paladin_retribution.snapshotData.snapshots[spells.executionSentence.id] = TRB.Classes.Snapshot:New(spells.executionSentence)
	---@type TRB.Classes.Snapshot
	specCache.paladin_retribution.snapshotData.snapshots[spells.judgeJuryAndExecutioner.id] = TRB.Classes.Snapshot:New(spells.judgeJuryAndExecutioner)
	---@type TRB.Classes.Snapshot
	specCache.paladin_retribution.snapshotData.snapshots[spells.avengingWrath.id] = TRB.Classes.Snapshot:New(spells.avengingWrath)
	specCache.paladin_retribution.snapshotData.attributes.avengingWrathSource = "cast"

	specCache.paladin_retribution.barTextVariables = {
		icons = {},
		values = {}
	}
end

local function Setup_Holy()
	Character:FillSpecializationCacheSettings("paladin", "holy")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "paladin_holy" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Paladin.BarGroupsFactory:CreateForSpec(1, UIParent)
	end
end

local function FillSpellData_Holy()
	Setup_Holy()
	specCache.paladin_holy.spellsData:FillSpellData()
	local spells = specCache.paladin_holy.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]

	TRB.Classes.Mainline.Paladin.HolySpells.FillBarTextVariables(specCache.paladin_holy)
end

local function Setup_Protection()
	Character:FillSpecializationCacheSettings("paladin", "protection")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "paladin_protection" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Paladin.BarGroupsFactory:CreateForSpec(2, UIParent)
	end
end

local function FillSpellData_Protection()
	Setup_Protection()
	specCache.paladin_protection.spellsData:FillSpellData()
	local spells = specCache.paladin_protection.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.ProtectionSpells]]

	TRB.Classes.Mainline.Paladin.ProtectionSpells.FillBarTextVariables(specCache.paladin_protection)
end

local function Setup_Retribution()
	Character:FillSpecializationCacheSettings("paladin", "retribution")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "paladin_retribution" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Paladin.BarGroupsFactory:CreateForSpec(3, UIParent)
	end
end

local function FillSpellData_Retribution()
	Setup_Retribution()
	specCache.paladin_retribution.spellsData:FillSpellData()
	local spells = specCache.paladin_retribution.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]

	TRB.Classes.Mainline.Paladin.RetributionSpells.FillBarTextVariables(specCache.paladin_retribution)
end

local function CalculateAbilityResourceValue(resource, threshold)
	local modifier = 1.0

	return resource * modifier
end

local function RefreshTargetTracking()
	local currentTime = GetTime()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]

	---@type TRB.Classes.TargetData
	local targetData = snapshotData.targetData
	
	if TRB.Data.character.specId == 1 then -- Holy
		targetData:UpdateTrackedSpells(currentTime)
	elseif TRB.Data.character.specId == 2 then -- Protection
		targetData:UpdateTrackedSpells(currentTime)
	elseif TRB.Data.character.specId == 3 then -- Retribution
		targetData:UpdateTrackedSpells(currentTime)
	end
end

local function TargetsCleanup(clearAll)
	---@type TRB.Classes.TargetData
	local targetData = TRB.Data.snapshotData.targetData
	targetData:Cleanup(clearAll)
	if clearAll == true then
		if TRB.Data.character.specId == 1 then
		elseif TRB.Data.character.specId == 2 then
		elseif TRB.Data.character.specId == 3 then
		end
	end
end

local function ConstructResourceBar(settings)
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	-- Don't construct bars for disabled specs
	if not TRB.Data.specSupported then
		return
	end

	-- All Paladin specs use Holy Power (secondary bar). maxResource2 must already be populated
	-- by the snapshot pipeline (EventRegistration -> UpdateResourceValues) before this runs.
	-- If it's still nil/0, use the factory's maxNodes as a fallback.
	if barGroups and barGroups.secondary then
		local maxHolyPower = TRB.Data.character.maxResource2
		if maxHolyPower == nil or maxHolyPower == 0 then
			maxHolyPower = barGroups.secondary.maxNodes or 5
		end
		TRB.Data.character.maxResource2 = maxHolyPower
	end

	-- Create thresholds on the BarNode (new system)
	if barGroups and barGroups.primary then
		local primaryNode = barGroups.primary:GetNode(1)
		if primaryNode then
			primaryNode:ClearThresholds()
			for _ = 1, #TRB.Data.cache.thresholdSpells do
				local thresholdFrame = CreateFrame("Frame", nil, primaryNode:GetFrame())
				Threshold:ResetThresholdLine(thresholdFrame, settings, true)
				primaryNode:RegisterThreshold(thresholdFrame)
			end
		end

		Bar:ConstructBarGroups(settings, barGroups)
	end

	-- All Paladin specs use Holy Power secondary bar
	if barGroups and barGroups.secondary then
		local maxHolyPower = TRB.Data.character.maxResource2 or 5
		
		-- Ensure secondary group knows the correct node count
		Bar:ApplySecondaryBarGroupLayout(settings, barGroups, maxHolyPower)
		barGroups.secondary:Show()
		
		-- Explicitly set textures and colors for each Holy Power node
		for i = 1, maxHolyPower do
			local node = barGroups.secondary:GetNode(i)
			if node then
				node:SetTextures(
					settings.textures.comboPointsBar,
					settings.textures.comboPointsBorder,
					settings.textures.comboPointsBackground
				)
				node:SetMinMax(0, 1)
				node:SetBorderColor(settings.colors.comboPoints.border.color)
				node:SetBackgroundColorFromString(settings.colors.comboPoints.background.color)
				TRB.Functions.Color:ApplyFillColor(node, settings.colors.comboPoints.base)
				node:SetFrameLevel(TRB.Functions.Bar:GetBarFrameLevel("secondary"))
			end
		end
	end

	TRB.Functions.Class:CheckCharacter()
	-- Make sure bar visibility and bar text are updated immediately.
	-- Bar:HideResourceBar()
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---@param spells TRB.Classes.Mainline.Paladin.HolySpells?
---@return number
local function GetHolyCastingHolyPower(spells)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData?]]
	if snapshotData == nil or snapshotData.casting == nil or spells == nil then
		return 0
	end

	if spells.flashOfLight ~= nil and snapshotData.casting.spellId == spells.flashOfLight.id then
		return spells.flashOfLight.resource or 0
	elseif spells.holyLight ~= nil and snapshotData.casting.spellId == spells.holyLight.id then
		return spells.holyLight.resource or 0
	end

	return 0
end

local function RefreshLookupData_Holy()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]
	local sharedSettings = TRB.Data.specCache["paladin_holy"].settings
	local castingHolyPower = GetHolyCastingHolyPower(spells)

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core mana ($mana, $resource, $casting, $manaMax, $resourceMax, $manaPercent, $resourcePercent)
	if not activeVars or activeVars["$mana"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$manaMax"] or activeVars["$resourceMax"]
		or activeVars["$manaPercent"] or activeVars["$resourcePercent"] then

		local normalizedMana = snapshotData.attributes.resourceModified
		local currentManaColor = Color:GetResolvedTextColor("current", TRB.Data.settings.paladin.holy.colors.text.current.color)
		local castingManaColor = Color:GetResolvedTextColor("casting", TRB.Data.settings.paladin.holy.colors.text.casting.color)
		local _castingMana = snapshotData.casting.resourceFinal
		local _manaPercent = UnitPowerPercent("player", Enum.PowerType.Mana)

		lookupLogic["$mana"] = normalizedMana
		lookupLogic["$resource"] = normalizedMana
		lookupLogic["$casting"] = _castingMana
		lookupLogic["$manaMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$manaPercent"] = _manaPercent
		lookupLogic["$resourcePercent"] = _manaPercent

		local manaFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$mana", manaFormatted, currentManaColor) then
			local f = Color:WrapText(currentManaColor, manaFormatted)
			lookup["$mana"] = f
			lookup["$resource"] = f
		end
		if lookupChanged(prevState, "$casting", _castingMana, castingManaColor) then
			lookup["$casting"] = Color:WrapText(castingManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(_castingMana))
		end
		if lookupChanged(prevState, "$manaMax", TRB.Data.character.maxResource, currentManaColor) then
			local f = Color:WrapText(currentManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResource))
			lookup["$manaMax"] = f
			lookup["$resourceMax"] = f
		end
		local manaPercentFormatted = snapshotData.formatted.resourcePercent or ""
		if lookupChanged(prevState, "$manaPercent", manaPercentFormatted, currentManaColor) then
			local f = Color:WrapText(currentManaColor, manaPercentFormatted)
			lookup["$manaPercent"] = f
			lookup["$resourcePercent"] = f
		end
	end

	-- Block B: Holy Power ($holyPower, $comboPoints, $holyPowerMax, $comboPointsMax)
	if not activeVars or activeVars["$holyPower"] or activeVars["$comboPoints"]
		or activeVars["$holyPowerMax"] or activeVars["$comboPointsMax"] then
		lookupLogic["$holyPower"] = snapshotData.attributes.resource2
		lookupLogic["$comboPoints"] = snapshotData.attributes.resource2
		lookupLogic["$holyPowerMax"] = TRB.Data.character.maxResource2
		lookupLogic["$comboPointsMax"] = TRB.Data.character.maxResource2

		lookup["$holyPower"] = snapshotData.formatted.resource2 or ""
		lookup["$comboPoints"] = snapshotData.formatted.resource2 or ""
		lookup["$holyPowerMax"] = TRB.Data.character.maxResource2
		lookup["$comboPointsMax"] = TRB.Data.character.maxResource2
	end

	-- Block C: Casting Holy Power ($castingHolyPower)
	if not activeVars or activeVars["$castingHolyPower"] then
		local castingHolyPowerColor = Color:GetResolvedTextColor("casting", sharedSettings.colors.text.casting.color)

		lookupLogic["$castingHolyPower"] = castingHolyPower

		if lookupChanged(prevState, "$castingHolyPower", castingHolyPower, castingHolyPowerColor) then
			lookup["$castingHolyPower"] = Color:WrapText(castingHolyPowerColor, string.format("%.0f", castingHolyPower))
		end
	end

	-- Block D: Buff state ($divinePurposeTime)
	if not activeVars or activeVars["$divinePurposeTime"] then
		local currentTime = GetTime()
		local divinePurposeBuff = snapshotData.snapshots[spells.divinePurpose.id]
		local _divinePurposeTime = (divinePurposeBuff ~= nil and divinePurposeBuff.buff:GetRemainingTime(currentTime)) or 0
		lookupLogic["$divinePurposeTime"] = _divinePurposeTime
		if lookupChanged(prevState, "$divinePurposeTime", _divinePurposeTime) then
			lookup["$divinePurposeTime"] = TRB.Functions.BarText:TimerPrecision(_divinePurposeTime)
		end
	end

	-- Block E: Holy Power Plus Casting ($holyPowerPlusCasting, $comboPointsPlusCasting)
	if not activeVars or activeVars["$holyPowerPlusCasting"] or activeVars["$comboPointsPlusCasting"] then
		local holyPowerPlusCastingColor = Color:GetResolvedTextColor("casting", sharedSettings.colors.text.casting.color)
		local holyPowerPlusCasting = snapshotData.attributes.resource2 + castingHolyPower

		lookupLogic["$holyPowerPlusCasting"] = holyPowerPlusCasting
		lookupLogic["$comboPointsPlusCasting"] = holyPowerPlusCasting

		if lookupChanged(prevState, "$holyPowerPlusCasting", holyPowerPlusCasting, holyPowerPlusCastingColor) then
			local f = Color:WrapText(holyPowerPlusCastingColor, string.format("%.0f", holyPowerPlusCasting))
			lookup["$holyPowerPlusCasting"] = f
			lookup["$comboPointsPlusCasting"] = f
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Protection()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.ProtectionSpells]]
	local sharedSettings = TRB.Data.specCache["paladin_protection"].settings

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core mana ($mana, $resource, $casting, $manaMax, $resourceMax, $manaPercent, $resourcePercent)
	if not activeVars or activeVars["$mana"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$manaMax"] or activeVars["$resourceMax"]
		or activeVars["$manaPercent"] or activeVars["$resourcePercent"] then

		local normalizedMana = snapshotData.attributes.resourceModified
		local currentManaColor = Color:GetResolvedTextColor("current", TRB.Data.settings.paladin.protection.colors.text.current.color)
		local castingManaColor = Color:GetResolvedTextColor("casting", TRB.Data.settings.paladin.protection.colors.text.casting.color)
		local _castingMana = snapshotData.casting.resourceFinal
		local _manaPercent = UnitPowerPercent("player", Enum.PowerType.Mana)

		lookupLogic["$mana"] = normalizedMana
		lookupLogic["$resource"] = normalizedMana
		lookupLogic["$casting"] = _castingMana
		lookupLogic["$manaMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$manaPercent"] = _manaPercent
		lookupLogic["$resourcePercent"] = _manaPercent

		local manaFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$mana", manaFormatted, currentManaColor) then
			local f = Color:WrapText(currentManaColor, manaFormatted)
			lookup["$mana"] = f
			lookup["$resource"] = f
		end
		if lookupChanged(prevState, "$casting", _castingMana, castingManaColor) then
			lookup["$casting"] = Color:WrapText(castingManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(_castingMana))
		end
		if lookupChanged(prevState, "$manaMax", TRB.Data.character.maxResource, currentManaColor) then
			local f = Color:WrapText(currentManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResource))
			lookup["$manaMax"] = f
			lookup["$resourceMax"] = f
		end
		local manaPercentFormatted = snapshotData.formatted.resourcePercent or ""
		if lookupChanged(prevState, "$manaPercent", manaPercentFormatted, currentManaColor) then
			local f = Color:WrapText(currentManaColor, manaPercentFormatted)
			lookup["$manaPercent"] = f
			lookup["$resourcePercent"] = f
		end
	end

	-- Block B: Holy Power ($holyPower, $comboPoints, $holyPowerMax, $comboPointsMax)
	if not activeVars or activeVars["$holyPower"] or activeVars["$comboPoints"]
		or activeVars["$holyPowerMax"] or activeVars["$comboPointsMax"] then
		lookupLogic["$holyPower"] = snapshotData.attributes.resource2
		lookupLogic["$comboPoints"] = snapshotData.attributes.resource2
		lookupLogic["$holyPowerMax"] = TRB.Data.character.maxResource2
		lookupLogic["$comboPointsMax"] = TRB.Data.character.maxResource2

		lookup["$holyPower"] = snapshotData.formatted.resource2 or ""
		lookup["$comboPoints"] = snapshotData.formatted.resource2 or ""
		lookup["$holyPowerMax"] = TRB.Data.character.maxResource2
		lookup["$comboPointsMax"] = TRB.Data.character.maxResource2
	end

	-- Block C: Buff state ($divinePurposeTime)
	if not activeVars or activeVars["$divinePurposeTime"] then
		local currentTime = GetTime()
		local divinePurposeBuff = snapshotData.snapshots[spells.divinePurpose.id]
		local _divinePurposeTime = (divinePurposeBuff ~= nil and divinePurposeBuff.buff:GetRemainingTime(currentTime)) or 0
		lookupLogic["$divinePurposeTime"] = _divinePurposeTime
		if lookupChanged(prevState, "$divinePurposeTime", _divinePurposeTime) then
			lookup["$divinePurposeTime"] = TRB.Functions.BarText:TimerPrecision(_divinePurposeTime)
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Retribution()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
	local sharedSettings = TRB.Data.specCache["paladin_retribution"].settings

	local currentTime = GetTime()
	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core mana ($mana, $resource, $casting, $manaMax, $resourceMax, $manaPercent, $resourcePercent)
	if not activeVars or activeVars["$mana"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$manaMax"] or activeVars["$resourceMax"]
		or activeVars["$manaPercent"] or activeVars["$resourcePercent"] then

		local normalizedMana = snapshotData.attributes.resourceModified
		local currentManaColor = Color:GetResolvedTextColor("current", TRB.Data.settings.paladin.retribution.colors.text.current.color)
		local castingManaColor = Color:GetResolvedTextColor("casting", TRB.Data.settings.paladin.retribution.colors.text.casting.color)
		local _castingMana = snapshotData.casting.resourceFinal
		local _manaPercent = UnitPowerPercent("player", Enum.PowerType.Mana)

		lookupLogic["$mana"] = normalizedMana
		lookupLogic["$resource"] = normalizedMana
		lookupLogic["$casting"] = _castingMana
		lookupLogic["$manaMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$manaPercent"] = _manaPercent
		lookupLogic["$resourcePercent"] = _manaPercent

		local manaFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$mana", manaFormatted, currentManaColor) then
			local f = Color:WrapText(currentManaColor, manaFormatted)
			lookup["$mana"] = f
			lookup["$resource"] = f
		end
		if lookupChanged(prevState, "$casting", _castingMana, castingManaColor) then
			lookup["$casting"] = Color:WrapText(castingManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(_castingMana))
		end
		if lookupChanged(prevState, "$manaMax", TRB.Data.character.maxResource, currentManaColor) then
			local f = Color:WrapText(currentManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResource))
			lookup["$manaMax"] = f
			lookup["$resourceMax"] = f
		end
		local manaPercentFormatted = snapshotData.formatted.resourcePercent or ""
		if lookupChanged(prevState, "$manaPercent", manaPercentFormatted, currentManaColor) then
			local f = Color:WrapText(currentManaColor, manaPercentFormatted)
			lookup["$manaPercent"] = f
			lookup["$resourcePercent"] = f
		end
	end

	-- Block B: Holy Power ($holyPower, $comboPoints, $holyPowerMax, $comboPointsMax)
	if not activeVars or activeVars["$holyPower"] or activeVars["$comboPoints"]
		or activeVars["$holyPowerMax"] or activeVars["$comboPointsMax"] then
		lookupLogic["$holyPower"] = snapshotData.attributes.resource2
		lookupLogic["$comboPoints"] = snapshotData.attributes.resource2
		lookupLogic["$holyPowerMax"] = TRB.Data.character.maxResource2
		lookupLogic["$comboPointsMax"] = TRB.Data.character.maxResource2

		lookup["$holyPower"] = snapshotData.formatted.resource2 or ""
		lookup["$comboPoints"] = snapshotData.formatted.resource2 or ""
		lookup["$holyPowerMax"] = TRB.Data.character.maxResource2
		lookup["$comboPointsMax"] = TRB.Data.character.maxResource2
	end

	-- Block C: Buff state ($divinePurposeTime)
	if not activeVars or activeVars["$divinePurposeTime"] then
		local divinePurposeBuff = snapshotData.snapshots[spells.divinePurpose.id]
		local _divinePurposeTime = (divinePurposeBuff ~= nil and divinePurposeBuff.buff:GetRemainingTime(currentTime)) or 0
		lookupLogic["$divinePurposeTime"] = _divinePurposeTime
		if lookupChanged(prevState, "$divinePurposeTime", _divinePurposeTime) then
			lookup["$divinePurposeTime"] = TRB.Functions.BarText:TimerPrecision(_divinePurposeTime)
		end
	end

	-- Block D: Execution Sentence ($esTime)
	if not activeVars or activeVars["$esTime"] then
		local executionSentence = snapshotData.snapshots[spells.executionSentence.id]
		local _esTime = (executionSentence ~= nil and executionSentence.buff:GetRemainingTime(currentTime)) or 0
		lookupLogic["$esTime"] = _esTime
		if lookupChanged(prevState, "$esTime", _esTime) then
			lookup["$esTime"] = TRB.Functions.BarText:TimerPrecision(_esTime)
		end
	end

	-- Block E: Judge, Jury and Executioner ($jjeTime)
	if not activeVars or activeVars["$jjeTime"] then
		local judgeJuryAndExecutioner = snapshotData.snapshots[spells.judgeJuryAndExecutioner.id]
		local _jjeTime = (judgeJuryAndExecutioner ~= nil and judgeJuryAndExecutioner.buff:GetRemainingTime(currentTime)) or 0
		lookupLogic["$jjeTime"] = _jjeTime
		if lookupChanged(prevState, "$jjeTime", _jjeTime) then
			lookup["$jjeTime"] = TRB.Functions.BarText:TimerPrecision(_jjeTime)
		end
	end

	-- Block F: Avenging Wrath ($awTime)
	if not activeVars or activeVars["$awTime"] then
		local avengingWrath = snapshotData.snapshots[spells.avengingWrath.id]
		local _awTime = (avengingWrath ~= nil and avengingWrath.buff:GetRemainingTime(currentTime)) or 0
		lookupLogic["$awTime"] = _awTime
		if lookupChanged(prevState, "$awTime", _awTime) then
			lookup["$awTime"] = TRB.Functions.BarText:TimerPrecision(_awTime)
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function FillSnapshotDataCasting(spell)
	local currentTime = GetTime()
	TRB.Data.snapshotData.casting.startTime = currentTime
	TRB.Data.snapshotData.casting.resourceRaw = spell.mana
	TRB.Data.snapshotData.casting.resourceFinal = CalculateAbilityResourceValue(spell.mana)
	TRB.Data.snapshotData.casting.spellId = spell.id
	TRB.Data.snapshotData.casting.icon = spell.icon
end

local function UpdateCastingResourceFinal()
	TRB.Data.snapshotData.casting.resourceFinal = CalculateAbilityResourceValue(TRB.Data.snapshotData.casting.resourceRaw)
end

--TODO: Remove?
local function UpdateCastingResourceFinal_Holy()
	-- Do nothing for now
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	-- Do nothing for now
	snapshotData.casting.resourceFinal = snapshotData.casting.resourceRaw
end

---Starts the Avenging Wrath timer, recording which source granted it.
---@param spells TRB.Classes.Mainline.Paladin.RetributionSpells
---@param source string # "cast" or "radiantGlory"
local function StartAvengingWrath(spells, source)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local duration = source == "radiantGlory" and spells.radiantGlory.duration or spells.avengingWrath.duration
	local divineWrath = talents.talents[spells.divineWrath.id]
	if divineWrath ~= nil and divineWrath:IsActive() then
		local durationPerRank = spells.divineWrath.attributes.durationPerRank
		duration = duration + durationPerRank[math.min(divineWrath.currentRank, #durationPerRank)]
	end

	snapshotData.attributes.avengingWrathSource = source
	snapshotData.snapshots[spells.avengingWrath.id].buff:InitializeCustom(duration, GetTime())
	TRB.Functions.BarText:MarkLookupDirty()
end

---Starts the Avenging Wrath, Execution Sentence, and Judge, Jury and Executioner timers, and spends the refund.
---@param spellId integer
local function RetributionSpellCastSucceeded(spellId)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
	local judgeJuryAndExecutioner = snapshotData.snapshots[spells.judgeJuryAndExecutioner.id]

	if spellId == spells.executionSentence.id then
		local currentTime = GetTime()
		snapshotData.snapshots[spells.executionSentence.id].buff:InitializeCustom(spells.executionSentence.duration, currentTime)
		if talents:IsTalentActive(spells.judgeJuryAndExecutioner) then
			judgeJuryAndExecutioner.buff:InitializeCustom(spells.judgeJuryAndExecutioner.duration, currentTime)
		end
		TRB.Functions.BarText:MarkLookupDirty()
	elseif spellId == spells.avengingWrath.id then
		StartAvengingWrath(spells, "cast")
	elseif spellId == spells.wakeOfAshes.id and talents:IsTalentActive(spells.radiantGlory) then
		StartAvengingWrath(spells, "radiantGlory")
	-- The spend lands before the cast event, so a Holy Power drop means this cast paid and used the refund.
	elseif judgeJuryAndExecutioner.buff.isActive and UnitPower("player", Enum.PowerType.HolyPower) < snapshotData.attributes.holyPowerAtLastUpdate then
		judgeJuryAndExecutioner.buff:Reset()
		TRB.Functions.BarText:MarkLookupDirty()
	end
end

---Whether a spell's Holy Power cost is waived right now.
---@param spellId integer
---@return boolean? # nil when the spell has no Holy Power cost, or the cost can't be read
local function IsHolyPowerCostFree(spellId)
	local costs = C_Spell.GetSpellPowerCost(spellId)
	if costs == nil or issecrettable(costs) then
		return nil
	end

	local free = nil
	for i = 1, #costs do
		local cost = costs[i]
		-- A cost tied to a talent the player lacks is never paid.
		if cost.type == Enum.PowerType.HolyPower and (cost.requiredAuraID == 0 or cost.hasRequiredAura) then
			if issecretvalue(cost.cost) then
				return nil
			end
			if cost.cost > 0 then
				return false
			end
			free = true
		end
	end
	return free
end

---Restarts the Divine Purpose timer when a Holy Power spender is cast under it. The cast either used the proc, and
---the aura change that follows ends it, or rolled a new one, which no cost change shows.
---@param spellId integer
local function DivinePurposeSpenderCast(spellId)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells|TRB.Classes.Mainline.Paladin.ProtectionSpells|TRB.Classes.Mainline.Paladin.RetributionSpells]]
	local divinePurposeSnapshot = spells.divinePurpose ~= nil and snapshotData.snapshots[spells.divinePurpose.id] or nil
	if divinePurposeSnapshot == nil or not divinePurposeSnapshot.buff.isActive or IsHolyPowerCostFree(spellId) == nil then
		return
	end

	divinePurposeSnapshot.buff:InitializeCustom(spells.divinePurpose.duration, GetTime())
	TRB.Functions.BarText:MarkLookupDirty()
end

---Handles UNIT_SPELLCAST_ events for the class
---@param event trbSpellCastType
---@param spellId integer
function TRB.Functions.Class:SpellCast(event, spellId)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local casting = snapshotData.casting

	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		DivinePurposeSpenderCast(spellId)
	end

	if TRB.Data.character.specId == 1 then
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" then
			casting:SnapshotManaSpell()
			UpdateCastingResourceFinal_Holy()
		end
	elseif TRB.Data.character.specId == 2 or TRB.Data.character.specId == 3 then
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" then
			casting:SnapshotManaSpell()
			UpdateCastingResourceFinal_Holy()
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" and TRB.Data.character.specId == 3 then
			RetributionSpellCastSucceeded(spellId)
		end
	end
end

local function UpdateSnapshot()
	Character:UpdateSnapshot()
	--local currentTime = GetTime()
end

---Ages the Divine Purpose timer. The color indicator reads isActive directly, so the
---timer has to be aged here rather than in the bar text, which is skipped when no bar text uses it.
---@param spells TRB.Classes.Mainline.Paladin.HolySpells|TRB.Classes.Mainline.Paladin.ProtectionSpells|TRB.Classes.Mainline.Paladin.RetributionSpells
---@param currentTime number
local function UpdateDivinePurpose(spells, currentTime)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local divinePurposeSnapshot = snapshotData.snapshots[spells.divinePurpose.id]
	if divinePurposeSnapshot == nil then
		return
	end

	local wasActive = divinePurposeSnapshot.buff.isActive
	divinePurposeSnapshot.buff:GetRemainingTime(currentTime)
	if wasActive and not divinePurposeSnapshot.buff.isActive then
		-- Expiry can beat the aura change that ends the proc, so rearm the cue here to keep the next proc audible.
		TRB.Functions.AudioCues:ResetLatch(snapshotData, "divinePurpose")
		TRB.Functions.BarText:MarkLookupDirty()
	end
end

local function UpdateSnapshot_Holy()
	local currentTime = GetTime()
	UpdateSnapshot()

	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]
	spells.flashOfLight:GetCastTime()
	UpdateDivinePurpose(spells, currentTime)
end

local function UpdateSnapshot_Protection()
	local currentTime = GetTime()
	UpdateSnapshot()

	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.ProtectionSpells]]
	spells.flashOfLight:GetCastTime()
	UpdateDivinePurpose(spells, currentTime)
end

---Ages a timer that no event ends, refreshing the bar text when it runs out.
---@param snapshot TRB.Classes.Snapshot
---@param currentTime number
local function UpdateCustomTimer(snapshot, currentTime)
	local wasActive = snapshot.buff.isActive
	snapshot.buff:GetRemainingTime(currentTime)
	if wasActive and not snapshot.buff.isActive then
		TRB.Functions.BarText:MarkLookupDirty()
	end
end

local function UpdateSnapshot_Retribution()
	local currentTime = GetTime()
	UpdateSnapshot()

	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
	UpdateDivinePurpose(spells, currentTime)
	UpdateCustomTimer(snapshotData.snapshots[spells.executionSentence.id], currentTime)
	UpdateCustomTimer(snapshotData.snapshots[spells.judgeJuryAndExecutioner.id], currentTime)
	UpdateCustomTimer(snapshotData.snapshots[spells.avengingWrath.id], currentTime)
	snapshotData.attributes.holyPowerAtLastUpdate = snapshotData.attributes.resource2
end

---Processes holy power threshold audio cues for any Paladin spec
---@param specSettings table The spec-specific settings table containing audio thresholds
local function ProcessHolyPowerAudioCues(specSettings)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	TRB.Functions.AudioCues:UpdateCounter(specSettings, snapshotData, "holyPower", snapshotData.attributes.resource2 or 0)
end


-- Each spec's built-in indicators by the talent they can't be met without; any one of a list will do.
local indicatorGates = {
	holy = {
		infusionOfLight = { "infusionOfLight", "layingDownArms" },
		divinePurpose = { "divinePurpose", "divinePurposeAlt", "aurora" },
	},
	protection = {
		divinePurpose = { "divinePurpose", "divinePurposeAlt" },
	},
	retribution = {
		divinePurpose = { "divinePurpose", "divinePurposeAlt", "aurora" },
		executionSentence = "executionSentence",
		avengingWrath = { "avengingWrath", "radiantGlory" },
		avengingWrathEnd = { "avengingWrath", "radiantGlory" },
	},
}

---Starts and ends Divine Purpose from Shield of the Righteous's Holy Power cost, which only the proc waives.
---No event names the proc in combat and it lights no button, so every player aura change re-reads the cost.
local function CheckDivinePurpose()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells|TRB.Classes.Mainline.Paladin.ProtectionSpells|TRB.Classes.Mainline.Paladin.RetributionSpells]]
	-- The spec name lags the spell data for a moment after a specialization change.
	local gates = indicatorGates[TRB.Data.character.specName]
	local divinePurposeSnapshot = spells.divinePurpose ~= nil and snapshotData.snapshots[spells.divinePurpose.id] or nil
	if divinePurposeSnapshot == nil or gates == nil then
		return
	end

	local wasActive = divinePurposeSnapshot.buff.isActive
	if not wasActive then
		-- Without a talent that grants the proc there is nothing to find.
		local talented = false
		for _, key in ipairs(gates.divinePurpose) do
			if spells[key] ~= nil and talents:IsTalentActive(spells[key]) then
				talented = true
				break
			end
		end
		if not talented then
			return
		end
	end

	local free = IsHolyPowerCostFree(spells.shieldOfTheRighteous.id)
	if free == nil or free == wasActive then
		return
	end

	if free then
		local specSettings = TRB.Data.settings.paladin[TRB.Data.character.specName]
		TRB.Functions.AudioCues:FireOnEvent(specSettings, snapshotData, "divinePurpose")
		-- Timed from the spell definition: the aura is secret, and a proc found here is taken as new.
		divinePurposeSnapshot.buff:InitializeCustom(spells.divinePurpose.duration, GetTime())
	else
		divinePurposeSnapshot.buff:Reset()
		TRB.Functions.AudioCues:ResetLatch(snapshotData, "divinePurpose")
	end
	TRB.Functions.BarText:MarkLookupDirty()
end

---Generic player-aura hook invoked by Functions/Aura.lua on every player UNIT_AURA.
---@param info UnitAuraUpdateInfo?
function TRB.Functions.Class:OnPlayerUnitAura(info)
	if TRB.Data.specSupported and talents ~= nil then
		CheckDivinePurpose()
	end
end

-- Reused per-tick scratch tables for UpdateResourceBar (see conditionMap/barColorMap sites).
-- Held in one table so UpdateResourceBar gains a single upvalue rather than one per site.
local scratch = {
	-- Shared by the three specs' indicator calls; only one runs per tick.
	gateState1 = Color:NewIndicatorGateState(),
	overrides1 = {},
	overrideFlags1 = {},
	manaBarColors1 = {},
	holyPowerColors1 = {},
	manaBarColors2 = {},
	holyPowerColors2 = {},
	manaBarColors3 = {},
	holyPowerColors3 = {},
	-- Shared by the three specs' indicator calls; only one runs per tick.
	conditionMap1 = {},
	barColorMap1 = {},
}

-- Kept at module scope so UpdateResourceBar creates no closures each tick.
---Draws the Holy Power nodes, including their casting and refund overlays.
local function UpdateHolyPower(specSettings, specCacheSettings, holyPowerColors, castingHolyPower, refundingHolyPower)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
	local currentHolyPower = snapshotData.attributes.resource2 or 0
	local backgroundColor = holyPowerColors and holyPowerColors.background or specSettings.colors.comboPoints.background.color
	local barOverrideActive = holyPowerColors and holyPowerColors.barOverridden == true
	local castingSettings = specCacheSettings.colors.comboPoints.casting
	local refundingSettings = specCacheSettings.colors.comboPoints.refunding
	local castingTexture = specCacheSettings.textures.comboPointsCastingBar
	local incomingHolyPower = castingHolyPower or 0
	local firstRefundedNode = currentHolyPower - (refundingHolyPower or 0) + 1
	local cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha = Color:GetRGBAFromString(backgroundColor, true)
	for x = 1, TRB.Data.character.maxResource2 do
		local cpBorderColor = holyPowerColors and holyPowerColors.border or specSettings.colors.comboPoints.border.color
		local cpColor = holyPowerColors and holyPowerColors.bar or specSettings.colors.comboPoints.base
		local cpBR = cpBackgroundRed
		local cpBG = cpBackgroundGreen
		local cpBB = cpBackgroundBlue
		local filled = currentHolyPower >= x
		local overlayAmount = 0

		if incomingHolyPower > 0 then
			local nodeStart = x - 1
			local nodeEnd = x
			local predictionEnd = math.min(currentHolyPower + incomingHolyPower, TRB.Data.character.maxResource2)
			overlayAmount = math.max(0, math.min(predictionEnd, nodeEnd) - math.max(currentHolyPower, nodeStart))
		end

		if filled and not barOverrideActive then
			if (specSettings.comboPoints.sameColor and currentHolyPower == (TRB.Data.character.maxResource2 - 3)) or (not specSettings.comboPoints.sameColor and x == (TRB.Data.character.maxResource2 - 3)) then
				cpColor = specSettings.colors.comboPoints.second
			elseif (specSettings.comboPoints.sameColor and currentHolyPower == (TRB.Data.character.maxResource2 - 2)) or (not specSettings.comboPoints.sameColor and x == (TRB.Data.character.maxResource2 - 2)) then
				cpColor = specSettings.colors.comboPoints.third
			elseif (specSettings.comboPoints.sameColor and currentHolyPower == (TRB.Data.character.maxResource2 - 1)) or (not specSettings.comboPoints.sameColor and x == (TRB.Data.character.maxResource2 - 1)) then
				cpColor = specSettings.colors.comboPoints.penultimate
			elseif (specSettings.comboPoints.sameColor and currentHolyPower == (TRB.Data.character.maxResource2)) or x == TRB.Data.character.maxResource2 then
				cpColor = specSettings.colors.comboPoints.final
			end
		end

		local nodeRefundingSettings = nil
		if filled and x >= firstRefundedNode then
			overlayAmount = -1
			nodeRefundingSettings = refundingSettings
		end

		if barGroups and barGroups.secondary then
			local holyPowerNode = barGroups.secondary:GetNode(x)
			if holyPowerNode then
				Bar:SetBarNodeValue(specCacheSettings, nodeKeys.comboPoint[x], holyPowerNode, filled and 1 or 0, 1)
				holyPowerNode:SetBorderColor(cpBorderColor)
				TRB.Functions.Color:ApplyFillColor(holyPowerNode, cpColor)
				holyPowerNode:SetBackgroundColor(cpBR, cpBG, cpBB, cpBackgroundAlpha)
				Bar:ApplyNodeIndicators(holyPowerNode, "holyPowerBar")

				-- No casting gate: Retribution has no casting colors, but its refund overlay still has to clear.
				if overlayAmount ~= 0 or holyPowerNode:GetOverlaySlot("casting") ~= nil then
					Bar:UpdateCastingResourceOverlay(holyPowerNode, snapshotData, specCacheSettings, overlayAmount, 1, castingSettings, nodeRefundingSettings, castingTexture)
				end
			end
		end
	end
end

---Resolves flat indicator colors into a bar color map, marking each bar whose fill an indicator claimed.
local function ApplyFlatIndicatorColors(sharedColors, conditionMap, barColorMap, gates)
	-- barOverridden tells the render below to skip the resource-threshold fill curve: once an indicator
	-- owns the fill, its flat color has to survive rather than being recomputed from the resource.
	-- Inner flag tables are pooled by barKey and wiped: ApplyIndicatorColors only writes true.
	local overrides = scratch.overrides1
	wipe(overrides)
	local overrideFlags = scratch.overrideFlags1
	for barKey in pairs(barColorMap) do
		local flags = overrideFlags[barKey]
		if flags == nil then
			flags = {}
			overrideFlags[barKey] = flags
		else
			wipe(flags)
		end
		overrides[barKey] = flags
	end

	local unavailable = Color:GetUnavailableIndicators(scratch.gateState1, gates, TRB.Data.spellsData.spells, talents)
	TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, overrides, unavailable)

	for barKey, colorEntry in pairs(barColorMap) do
		if overrides[barKey].bar then
			colorEntry.barOverridden = true
		end
	end
end

local function UpdateResourceBar()
	local refreshText = false
	local classSettings = TRB.Data.settings.paladin
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	-- Always call HideResourceBar first to ensure visibility is correctly determined
	-- even if we return early due to missing data
	Bar:HideResourceBar()

	if not (barGroups and barGroups.primary) then
		return
	end

	local primaryNode = barGroups.primary:GetNode(1)
	if primaryNode == nil then
		return
	end

	if TRB.Data.character.maxResource == nil or TRB.Data.character.maxResource2 == nil then
		return
	end

	if snapshotData.attributes == nil or snapshotData.attributes.resourceModified == nil or snapshotData.attributes.resource2 == nil then
		return
	end

	if TRB.Data.character.specId == 1 then
		local specSettings = classSettings.holy
		local specCacheSettings = TRB.Data.specCache.paladin_holy.settings
		UpdateSnapshot_Holy()
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]
		local castingHolyPower = GetHolyCastingHolyPower(spells)
		local infusionOfLightActive = spells.flashOfLight:IsInstant()
		local divinePurposeBuff = snapshotData.snapshots[spells.divinePurpose.id]
		local divinePurposeActive = divinePurposeBuff ~= nil and divinePurposeBuff.buff.isActive
		local manaBarColors = scratch.manaBarColors1
		wipe(manaBarColors)
		manaBarColors.bar = specSettings.colors.bar.base
		manaBarColors.border = specSettings.colors.bar.border.color
		manaBarColors.background = specSettings.colors.bar.background.color
		local holyPowerColors = scratch.holyPowerColors1
		wipe(holyPowerColors)
		holyPowerColors.bar = specSettings.colors.comboPoints.base
		holyPowerColors.border = specSettings.colors.comboPoints.border.color
		holyPowerColors.background = specSettings.colors.comboPoints.background.color
		local conditionMap = scratch.conditionMap1
		wipe(conditionMap)
		conditionMap.infusionOfLight = infusionOfLightActive
		conditionMap.divinePurpose = divinePurposeActive
		local barColorMap = scratch.barColorMap1
		barColorMap.manaBar = manaBarColors
		barColorMap.holyPowerBar = holyPowerColors
		ApplyFlatIndicatorColors(specSettings.colors.shared, conditionMap, barColorMap, indicatorGates.holy)
		TRB.Functions.AudioCues:Fire(specSettings, snapshotData, "infusionOfLight", infusionOfLightActive)
		if snapshotData.attributes.isTracking then
			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				local currentResource = snapshotData.attributes.resourceModified

				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "manaBar")
				primaryNode:SetBorderColor(manaBarColors.border)
				TRB.Functions.Color:ApplyFillColor(primaryNode, manaBarColors.bar)
				primaryNode:SetBackgroundColorFromString(manaBarColors.background)
				Bar:ClearPrimaryPulse(barGroups)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			if not specSettings.displayBar.secondary.neverShow then
				refreshText = true
				UpdateHolyPower(specSettings, specCacheSettings, holyPowerColors, castingHolyPower)
			end

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText

		end

		-- Holy Power threshold audio cues (independent of bar visibility)
		ProcessHolyPowerAudioCues(specSettings)

		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 2 then
		local specSettings = classSettings.protection
		local specCacheSettings = TRB.Data.specCache.paladin_protection.settings
		UpdateSnapshot_Protection()
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.ProtectionSpells]]
		local infusionOfLightActive = spells.flashOfLight:IsInstant()
		local divinePurposeBuff = snapshotData.snapshots[spells.divinePurpose.id]
		local divinePurposeActive = divinePurposeBuff ~= nil and divinePurposeBuff.buff.isActive
		local manaBarColors = scratch.manaBarColors2
		wipe(manaBarColors)
		manaBarColors.bar = specSettings.colors.bar.base
		manaBarColors.border = specSettings.colors.bar.border.color
		manaBarColors.background = specSettings.colors.bar.background.color
		local holyPowerColors = scratch.holyPowerColors2
		wipe(holyPowerColors)
		holyPowerColors.bar = specSettings.colors.comboPoints.base
		holyPowerColors.border = specSettings.colors.comboPoints.border.color
		holyPowerColors.background = specSettings.colors.comboPoints.background.color
		local conditionMap = scratch.conditionMap1
		wipe(conditionMap)
		conditionMap.infusionOfLight = infusionOfLightActive
		conditionMap.divinePurpose = divinePurposeActive
		local barColorMap = scratch.barColorMap1
		barColorMap.manaBar = manaBarColors
		barColorMap.holyPowerBar = holyPowerColors
		ApplyFlatIndicatorColors(specSettings.colors.shared, conditionMap, barColorMap, indicatorGates.protection)
		if snapshotData.attributes.isTracking then
			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				local currentResource = snapshotData.attributes.resourceModified
				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "manaBar")
				primaryNode:SetBorderColor(manaBarColors.border)
				TRB.Functions.Color:ApplyFillColor(primaryNode, manaBarColors.bar)
				primaryNode:SetBackgroundColorFromString(manaBarColors.background)
				Bar:ClearPrimaryPulse(barGroups)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			if not specSettings.displayBar.secondary.neverShow then
				refreshText = true
				UpdateHolyPower(specSettings, specCacheSettings, holyPowerColors)
			end

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText

		end

		-- Holy Power threshold audio cues (independent of bar visibility)
		ProcessHolyPowerAudioCues(specSettings)

		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 3 then
		local specSettings = classSettings.retribution
		local specCacheSettings = TRB.Data.specCache.paladin_retribution.settings
		UpdateSnapshot_Retribution()
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
		local divinePurposeBuff = snapshotData.snapshots[spells.divinePurpose.id]
		local divinePurposeActive = divinePurposeBuff ~= nil and divinePurposeBuff.buff.isActive
		local executionSentenceActive = snapshotData.snapshots[spells.executionSentence.id].buff.isActive
		local avengingWrathBuff = snapshotData.snapshots[spells.avengingWrath.id].buff
		local avengingWrathSource = snapshotData.attributes.avengingWrathSource
		local endOf = specSettings.endOf.avengingWrath
		local avengingWrathActive = avengingWrathBuff.isActive and (endOf.indicatorSource == "both" or endOf.indicatorSource == avengingWrathSource)
		local avengingWrathEnding = false
		if avengingWrathActive and endOf.enabled then
			local timeThreshold = endOf.mode == "gcd" and Character:GetCurrentGCDTime() * endOf.gcdsMax or endOf.timeMax
			avengingWrathEnding = avengingWrathBuff.remaining <= timeThreshold
		end
		local cueSource = specSettings.audio.avengingWrath.configuration.source
		TRB.Functions.AudioCues:Fire(specSettings, snapshotData, "avengingWrath", avengingWrathBuff.isActive,
			cueSource == "both" or cueSource == avengingWrathSource)
		local refundingHolyPower = 0
		local spenderCost = spells.judgeJuryAndExecutioner.attributes.spenderCost
		if snapshotData.snapshots[spells.judgeJuryAndExecutioner.id].buff.isActive and snapshotData.attributes.resource2 >= spenderCost then
			refundingHolyPower = spenderCost
		end
		local manaBarColors = scratch.manaBarColors3
		wipe(manaBarColors)
		manaBarColors.bar = specSettings.colors.bar.base
		manaBarColors.border = specSettings.colors.bar.border.color
		manaBarColors.background = specSettings.colors.bar.background.color
		local holyPowerColors = scratch.holyPowerColors3
		wipe(holyPowerColors)
		holyPowerColors.bar = specSettings.colors.comboPoints.base
		holyPowerColors.border = specSettings.colors.comboPoints.border.color
		holyPowerColors.background = specSettings.colors.comboPoints.background.color
		local conditionMap = scratch.conditionMap1
		wipe(conditionMap)
		conditionMap.divinePurpose = divinePurposeActive
		conditionMap.executionSentence = executionSentenceActive
		conditionMap.avengingWrath = avengingWrathActive
		conditionMap.avengingWrathEnd = avengingWrathEnding
		local barColorMap = scratch.barColorMap1
		barColorMap.manaBar = manaBarColors
		barColorMap.holyPowerBar = holyPowerColors
		ApplyFlatIndicatorColors(specSettings.colors.shared, conditionMap, barColorMap, indicatorGates.retribution)
		if snapshotData.attributes.isTracking then
			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				local currentResource = snapshotData.attributes.resourceModified
				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "manaBar")
				primaryNode:SetBorderColor(manaBarColors.border)
				TRB.Functions.Color:ApplyFillColor(primaryNode, manaBarColors.bar)
				primaryNode:SetBackgroundColorFromString(manaBarColors.background)
				Bar:ClearPrimaryPulse(barGroups)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			if not specSettings.displayBar.secondary.neverShow then
				refreshText = true
				UpdateHolyPower(specSettings, specCacheSettings, holyPowerColors, nil, refundingHolyPower)
			end

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText

		end

		-- Holy Power threshold audio cues (independent of bar visibility)
		ProcessHolyPowerAudioCues(specSettings)

		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	end
end

function targetsTimerFrame:onUpdate(sinceLastUpdate)
	self.sinceLastUpdate = self.sinceLastUpdate + sinceLastUpdate
	if self.sinceLastUpdate >= 1 then -- in seconds
		TargetsCleanup()
		RefreshTargetTracking()
		self.sinceLastUpdate = 0
	end
end

local function SwitchSpec()
	TRB.Data.prevLookupState = {}
	TRB.Data.lookupDirty = true
	Bar:QueueRenderTransition("switchSpec", 0.8)
	Character:DisableSpellRangeCheckUpdate()
	TRB.Data.character.specId = TRB.Flavor.GetSpecializationIndex()
	
	if TRB.Data.character.specId == 1 then
		specCache.paladin_holy.talents:GetTalents()
		FillSpellData_Holy()
		Character:LoadFromSpecializationCache(specCache.paladin_holy)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Holy
		Bar:UpdateSanityCheckValues(specCache.paladin_holy.settings)

		local lookup = TRB.Data.lookup or {}
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		-- Ensure resource snapshots are initialized before bar construction.
		TRB.Functions.Class:EventRegistration()

		if TRB.Data.barConstructedForSpec ~= "paladin_holy" then
			talents = specCache.paladin_holy.talents
			TRB.Data.barConstructedForSpec = "paladin_holy"
			ConstructResourceBar(specCache.paladin_holy.settings)
		end
	elseif TRB.Data.character.specId == 2 then
		specCache.paladin_protection.talents:GetTalents()
		FillSpellData_Protection()
		Character:LoadFromSpecializationCache(specCache.paladin_protection)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.ProtectionSpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Protection
		Bar:UpdateSanityCheckValues(specCache.paladin_protection.settings)

		local lookup = TRB.Data.lookup or {}
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		-- Ensure resource snapshots are initialized before bar construction.
		TRB.Functions.Class:EventRegistration()

		if TRB.Data.barConstructedForSpec ~= "paladin_protection" then
			talents = specCache.paladin_protection.talents
			TRB.Data.barConstructedForSpec = "paladin_protection"
			ConstructResourceBar(specCache.paladin_protection.settings)
		end
	elseif TRB.Data.character.specId == 3 then
		specCache.paladin_retribution.talents:GetTalents()
		FillSpellData_Retribution()
		Character:LoadFromSpecializationCache(specCache.paladin_retribution)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Retribution
		Bar:UpdateSanityCheckValues(specCache.paladin_retribution.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#es"] = spells.executionSentence.icon
		lookup["#executionSentence"] = spells.executionSentence.icon
		lookup["#jje"] = spells.judgeJuryAndExecutioner.icon
		lookup["#judgeJuryAndExecutioner"] = spells.judgeJuryAndExecutioner.icon
		lookup["#aw"] = spells.avengingWrath.icon
		lookup["#avengingWrath"] = spells.avengingWrath.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		-- Ensure resource snapshots are initialized before bar construction.
		TRB.Functions.Class:EventRegistration()

		if TRB.Data.barConstructedForSpec ~= "paladin_retribution" then
			talents = specCache.paladin_retribution.talents
			TRB.Data.barConstructedForSpec = "paladin_retribution"
			ConstructResourceBar(specCache.paladin_retribution.settings)
		end
	else
		TRB.Data.barConstructedForSpec = nil
	end

	if TRB.Data.barConstructedForSpec ~= nil then
		TRB.Functions.Aura:ClearAuraInstanceIds()
	end

	C_Timer.After(0, function()
		C_Timer.After(0.05, function()
			TRB.Functions.Class:CheckCharacter()
			if TRB.Data.barConstructedForSpec ~= nil then
				Character:ResetCaches()
				-- Ensure health values are populated so the health bar displays immediately
				Character:UpdateHealthValues()
				TRB.Functions.Class:TriggerResourceBarUpdates()
			end
		end)
	end)
end

-- Core runs the shared load sequence (settings load/merge/migrate at ADDON_LOADED, saving at logout,
-- media validation, the deferred first-time setup and spec re-switches); this module only supplies
-- the class-specific pieces.
TRB.Functions.Bootstrap:RegisterClassModule({
	classId = 2,
	specCache = specCache,
	FillSpecializationCache = FillSpecializationCache,
	SwitchSpec = SwitchSpec,
	ConstructResourceBar = ConstructResourceBar,
	fillSpellData = { FillSpellData_Holy, FillSpellData_Protection, FillSpellData_Retribution },
})

function TRB.Functions.Class:CheckCharacter()
	local specId = TRB.Flavor.GetSpecializationIndex()
	if specId ~= TRB.Data.character.specId then
		SwitchSpec()
	end
	Character:CheckCharacter()
	TRB.Data.character.className = "paladin"
	TRB.Data.character.maxResource = UnitPowerMax("player", TRB.Data.resource)
	TRB.Data.character.maxResource2 = 1
	local maxComboPoints = UnitPowerMax("player", TRB.Data.resource2)
	local sharedSettings = nil
	if TRB.Data.character.specId == 1 then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]
		TRB.Data.character.specName = "holy"
		TRB.Data.character.compositeKey = "paladin_holy"
		sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
	elseif TRB.Data.character.specId == 2 then
		TRB.Data.character.specName = "protection"
		TRB.Data.character.compositeKey = "paladin_protection"
		sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
	elseif TRB.Data.character.specId == 3 then
		TRB.Data.character.specName = "retribution"
		TRB.Data.character.compositeKey = "paladin_retribution"
		sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
	end

	if sharedSettings ~= nil then
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
		if maxComboPoints ~= TRB.Data.character.maxResource2 then
			TRB.Data.character.maxResource2 = maxComboPoints
			if barGroups and barGroups.primary then
				Bar:SetPosition(sharedSettings, barGroups.primary:GetContainerFrame())
			end
		end
	end
end

function TRB.Functions.Class:EventRegistration()
	if TRB.Data.character.specId == 1 and TRB.Data.settings.core.enabled.paladin.holy then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Mana
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = Enum.PowerType.HolyPower
		TRB.Data.resource2Factor = 1
	elseif TRB.Data.character.specId == 2 and TRB.Data.settings.core.enabled.paladin.protection then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Mana
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = Enum.PowerType.HolyPower
		TRB.Data.resource2Factor = 1
	elseif TRB.Data.character.specId == 3 and TRB.Data.settings.core.enabled.paladin.retribution then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Mana
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = Enum.PowerType.HolyPower
		TRB.Data.resource2Factor = 1
	else -- This should never happen
		TRB.Data.specSupported = false
	end

	Character:EventRegistration()
end

function TRB.Functions.Class:HideResourceBar(force)
	if not TRB.Functions.BarVisibility:NeedsFullPass(force) then
		return
	end

	---@type TRB.Classes.SnapshotData
	local snapshotData = TRB.Data.snapshotData or TRB.Classes.SnapshotData:New()
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	if TRB.Data.character.specId == 1 or TRB.Data.character.specId == 2 or TRB.Data.character.specId == 3 then
		local sharedSettings
		if TRB.Data.specCache[TRB.Data.character.compositeKey] ~= nil then
			sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
		end

		local entries = TRB.Functions.BarVisibility:BeginEntries()
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.primary, sharedSettings and sharedSettings.displayBar.primary, true, 1, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.secondary, sharedSettings and sharedSettings.displayBar.secondary, true, TRB.Data.character.maxResource2, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.health, sharedSettings and sharedSettings.displayBar.health, true, 1, nil)
		TRB.Functions.BarVisibility:AppendTotemEntries(entries, barGroups, sharedSettings)

		if sharedSettings ~= nil then
			local context = TRB.Functions.BarVisibility:GetGameStateContext(force)
			TRB.Functions.BarVisibility:ProcessBars(context, entries, snapshotData, sharedSettings)
		else
			TRB.Functions.BarVisibility:HideAllEntries(entries, snapshotData, nil)
		end
	else
		TRB.Functions.BarVisibility:HideAllBarGroups(snapshotData)
	end
end

function TRB.Functions.Class:ResetProcsOnDeath()
	local snapshotData = TRB.Data.snapshotData
	if snapshotData and snapshotData.snapshots then
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
		if spells then
			for _, key in ipairs({ "divinePurpose", "judgeJuryAndExecutioner", "avengingWrath" }) do
				local snapshot = spells[key] and snapshotData.snapshots[spells[key].id]
				if snapshot ~= nil then
					snapshot.buff:Reset()
				end
			end
		end
	end
end

local specValidVars
do
	---@param spellKey string
	---@return fun(): boolean
	local function IsSnapshotActive(spellKey)
		return function()
			local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
			if spells == nil or spells[spellKey] == nil then
				return false
			end
			local snap = TRB.Data.snapshotData.snapshots[spells[spellKey].id]
			return snap ~= nil and snap.buff.isActive == true
		end
	end

	local shared = {
		["$casting"] = function()
			local c = TRB.Data.snapshotData.casting
			return c.resourceRaw ~= nil and c.resourceRaw ~= 0
		end,
		["$resource"] = false, ["$mana"] = false,
		["$resourcePercent"] = false, ["$manaPercent"] = false,
		["$resourceMax"] = true, ["$manaMax"] = true,
		["$comboPoints"] = true, ["$holyPower"] = true,
		["$comboPointsMax"] = true, ["$holyPowerMax"] = true,
		["$health"] = true, ["$healthMax"] = true, ["$healthPercent"] = true,
		["$absorb"] = true, ["$incomingHeal"] = true, ["$healAbsorb"] = true,
		["$divinePurposeTime"] = IsSnapshotActive("divinePurpose"),
	}
	local holy = {}
	for key, entry in pairs(shared) do
		holy[key] = entry
	end
	holy["$castingHolyPower"] = function()
		local value = TRB.Data.lookupLogic and TRB.Data.lookupLogic["$castingHolyPower"]
		return value ~= nil and not issecretvalue(value) and value ~= 0
	end
	holy["$holyPowerPlusCasting"] = true
	holy["$comboPointsPlusCasting"] = true
	local retribution = {}
	for key, entry in pairs(shared) do
		retribution[key] = entry
	end
	retribution["$esTime"] = IsSnapshotActive("executionSentence")
	retribution["$jjeTime"] = IsSnapshotActive("judgeJuryAndExecutioner")
	retribution["$awTime"] = IsSnapshotActive("avengingWrath")
	specValidVars = { [1] = holy, [2] = shared, [3] = retribution }
end

function TRB.Functions.Class:IsValidVariableForSpec(var)
	local valid = TRB.Functions.BarText:IsValidVariableBase(var)
	if valid then return valid end

	local specVars = specValidVars[TRB.Data.character.specId]
	if not specVars then return false end

	local entry = specVars[var]
	if entry == true then return true end
	if not entry then return false end
	return entry() or false
end

---Gets the Frame for the requested bar text variable, if the frame is currently enabled, and if it is visible.
---@param relativeToFrame string
---@return Frame? # Relative to Frame
---@return boolean # Is Enabled?
---@return boolean # Is Visible?
function TRB.Functions.Class:GetBarTextFrame(relativeToFrame)
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
	if not (barGroups and barGroups.primary) then
		return nil, true, false
	end

	local normalizedRelativeFrame = TRB.Functions.BarText:NormalizeAnchorKey(relativeToFrame or "")
	if normalizedRelativeFrame == "Resource" or normalizedRelativeFrame == "ResourceBar" then
		local primaryNode = barGroups.primary:GetNode(1)
		if primaryNode then
			local isVisible = barGroups.primary.isVisible and primaryNode.isVisible
			return primaryNode:GetFrame(), true, isVisible
		end
		return nil, true, false
	end

	if normalizedRelativeFrame == "HealthBar" then
		if barGroups and barGroups.health then
			local healthNode = barGroups.health:GetNode(1)
			if healthNode then
				local isVisible = barGroups.health.isVisible and healthNode.isVisible
				return healthNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	end

	local comboPointPrefix = "ComboPoint"
	if string.sub(normalizedRelativeFrame, 1, string.len(comboPointPrefix)) == comboPointPrefix then
		local comboPoint = tonumber(string.sub(normalizedRelativeFrame, string.len(comboPointPrefix) + 1))
		if comboPoint and barGroups.secondary then
			local holyPowerNode = barGroups.secondary:GetNode(comboPoint)
			if holyPowerNode then
				local isVisible = barGroups.secondary.isVisible and holyPowerNode.isVisible
				return holyPowerNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	end

	return nil, true, false
end

---Returns true while a timer variable is counting down: $divinePurposeTime on all 3 specs, plus
---$esTime, $jjeTime, and $awTime on Retribution.
---@return boolean
function TRB.Functions.Class:HasActiveTimers()
	local snapshotData = TRB.Data.snapshotData
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
	if not snapshotData or not spells then return false end
	local snapshots = snapshotData.snapshots
	local specId = TRB.Data.character.specId
	if specId == 1 or specId == 2 or specId == 3 then
		if spells.divinePurpose and snapshots[spells.divinePurpose.id] and snapshots[spells.divinePurpose.id].buff and snapshots[spells.divinePurpose.id].buff.isActive then
			return true
		end
	end
	if specId == 3 and spells.executionSentence and spells.judgeJuryAndExecutioner and spells.avengingWrath then
		if snapshots[spells.executionSentence.id].buff.isActive or snapshots[spells.judgeJuryAndExecutioner.id].buff.isActive
			or snapshots[spells.avengingWrath.id].buff.isActive then
			return true
		end
	end
	return false
end

function TRB.Functions.Class:TriggerResourceBarUpdates()
	if Bar:IsRenderTransitionActive() then
		Bar:HideResourceBar(true)
		return
	end

	if not TRB.Data.specSupported or talents == nil then
		return
	end
	if (TRB.Data.character.specId ~= 1 and TRB.Data.character.specId ~= 2 and TRB.Data.character.specId ~= 3) then
		Bar:HideResourceBar(true)
		return
	end

	UpdateResourceBar()
end
