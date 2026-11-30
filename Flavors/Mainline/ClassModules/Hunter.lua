local _, TRB = ...
if TRB.Data.character.classId ~= 3 then --Only do this if we're on a Hunter!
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

local targetsTimerFrame = TRB.Frames.targetsTimerFrame


---@type TRB.Classes.Talents
local talents

local thresholdBar = TRB.Classes.ThresholdBar:New()
local thresholdState = TRB.Classes.ThresholdState:New()
local thresholdData = TRB.Classes.ThresholdData:New()

Global_TwintopResourceBar = {}

---@type table<string, TRB.Classes.SpecCache>
local specCache = {
	hunter_beastMastery = TRB.Classes.SpecCache:New(),
	hunter_marksmanship = TRB.Classes.SpecCache:New(),
	hunter_survival = TRB.Classes.SpecCache:New()
}
TRB.Data.specCache = specCache

local function FillSpecializationCache()
	-- Beast Mastery
	specCache.hunter_beastMastery.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0
		}
	}

	specCache.hunter_beastMastery.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 1,
		petGuid = UnitGUID("pet"),
		maxResource = 100
	}
	
	---@type TRB.Classes.Mainline.Hunter.BeastMasterySpells
	specCache.hunter_beastMastery.spellsData.spells = TRB.Classes.Mainline.Hunter.BeastMasterySpells:New()
	local spells = specCache.hunter_beastMastery.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]

	specCache.hunter_beastMastery.snapshotData.attributes.resourceRegen = 0
	---@type TRB.Classes.Snapshot
	specCache.hunter_beastMastery.snapshotData.snapshots[spells.killCommand.id] = TRB.Classes.Snapshot:New(spells.killCommand)
	---@type TRB.Classes.Snapshot
	specCache.hunter_beastMastery.snapshotData.snapshots[spells.bestialWrath.id] = TRB.Classes.Snapshot:New(spells.bestialWrath)
	---@type TRB.Classes.Snapshot
	specCache.hunter_beastMastery.snapshotData.snapshots[spells.wailingArrow.id] = TRB.Classes.Snapshot:New(spells.wailingArrow)
	---@type TRB.Classes.Snapshot
	specCache.hunter_beastMastery.snapshotData.snapshots[spells.beastCleave.id] = TRB.Classes.Snapshot:New(spells.beastCleave)
	---@type TRB.Classes.Snapshot
	specCache.hunter_beastMastery.snapshotData.snapshots[spells.blackArrow.id] = TRB.Classes.Snapshot:New(spells.blackArrow)
	---@type TRB.Classes.Snapshot
	specCache.hunter_beastMastery.snapshotData.snapshots[spells.direBeastHawk.id] = TRB.Classes.Snapshot:New(spells.direBeastHawk)
	---@type TRB.Classes.Snapshot
	specCache.hunter_beastMastery.snapshotData.snapshots[spells.wildThrash.id] = TRB.Classes.Snapshot:New(spells.wildThrash)

	specCache.hunter_beastMastery.barTextVariables = {
		icons = {},
		values = {}
	}


	-- Marksmanship

	specCache.hunter_marksmanship.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
			regen = 0
		}
	}

	specCache.hunter_marksmanship.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 2,
		maxResource = 100
	}
	
	---@type TRB.Classes.Mainline.Hunter.MarksmanshipSpells
	specCache.hunter_marksmanship.spellsData.spells = TRB.Classes.Mainline.Hunter.MarksmanshipSpells:New()
	local spells = specCache.hunter_marksmanship.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]

	specCache.hunter_marksmanship.snapshotData.attributes.resourceRegen = 0
	---@type TRB.Classes.Snapshot
	specCache.hunter_marksmanship.snapshotData.snapshots[spells.trueshot.id] = TRB.Classes.Snapshot:New(spells.trueshot)
	---@type TRB.Classes.Snapshot
	specCache.hunter_marksmanship.snapshotData.snapshots[spells.doubleTap.id] = TRB.Classes.Snapshot:New(spells.doubleTap)
	---@type TRB.Classes.Snapshot
	specCache.hunter_marksmanship.snapshotData.snapshots[spells.aimedShot.id] = TRB.Classes.Snapshot:New(spells.aimedShot)
	---@type TRB.Classes.Snapshot
	specCache.hunter_marksmanship.snapshotData.snapshots[spells.killShot.id] = TRB.Classes.Snapshot:New(spells.killShot)
	---@type TRB.Classes.Snapshot
	specCache.hunter_marksmanship.snapshotData.snapshots[spells.blackArrow.id] = TRB.Classes.Snapshot:New(spells.blackArrow)
	---@type TRB.Classes.Snapshot
	specCache.hunter_marksmanship.snapshotData.snapshots[spells.wailingArrow.id] = TRB.Classes.Snapshot:New(spells.wailingArrow)
	---@type TRB.Classes.Snapshot
	specCache.hunter_marksmanship.snapshotData.snapshots[spells.explosiveShot.id] = TRB.Classes.Snapshot:New(spells.explosiveShot)

	specCache.hunter_marksmanship.barTextVariables = {
		icons = {},
		values = {}
	}

	-- Survival
	specCache.hunter_survival.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0
		}
	}

	specCache.hunter_survival.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 3,
		maxResource = 100,
		maxResource2 = 3
	}
	
	---@type TRB.Classes.Mainline.Hunter.SurvivalSpells
	specCache.hunter_survival.spellsData.spells = TRB.Classes.Mainline.Hunter.SurvivalSpells:New()
	local spells = specCache.hunter_survival.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]

	specCache.hunter_survival.snapshotData.attributes.resourceRegen = 0
	---@type TRB.Classes.Snapshot
	specCache.hunter_survival.snapshotData.snapshots[spells.killCommand.id] = TRB.Classes.Snapshot:New(spells.killCommand)
	---@type TRB.Classes.Snapshot
	specCache.hunter_survival.snapshotData.snapshots[spells.wildfireBomb.id] = TRB.Classes.Snapshot:New(spells.wildfireBomb)
	---@type TRB.Classes.Snapshot
	specCache.hunter_survival.snapshotData.snapshots[spells.boomstick.id] = TRB.Classes.Snapshot:New(spells.boomstick)
	---@type TRB.Classes.Snapshot
	specCache.hunter_survival.snapshotData.snapshots[spells.takedown.id] = TRB.Classes.Snapshot:New(spells.takedown)
	---@type TRB.Classes.Snapshot
	specCache.hunter_survival.snapshotData.snapshots[spells.tipOfTheSpear.id] = TRB.Classes.Snapshot:New(spells.tipOfTheSpear)
	

	specCache.hunter_survival.barTextVariables = {
		icons = {},
		values = {}
	}
end

local function Setup_BeastMastery()
	Character:FillSpecializationCacheSettings("hunter", "beastMastery")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "hunter_beastMastery" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Hunter.BarGroupsFactory:CreateForSpec(1, UIParent)
	end
end

local function FillSpellData_BeastMastery()
	Setup_BeastMastery()
	specCache.hunter_beastMastery.spellsData:FillSpellData()
	local spells = specCache.hunter_beastMastery.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]

	TRB.Classes.Mainline.Hunter.BeastMasterySpells.FillBarTextVariables(specCache.hunter_beastMastery)
end

local function Setup_Marksmanship()
	Character:FillSpecializationCacheSettings("hunter", "marksmanship")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "hunter_marksmanship" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Hunter.BarGroupsFactory:CreateForSpec(2, UIParent)
	end
end

local function FillSpellData_Marksmanship()
	Setup_Marksmanship()
	specCache.hunter_marksmanship.spellsData:FillSpellData()
	local spells = specCache.hunter_marksmanship.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]

	TRB.Classes.Mainline.Hunter.MarksmanshipSpells.FillBarTextVariables(specCache.hunter_marksmanship)
end

local function Setup_Survival()
	Character:FillSpecializationCacheSettings("hunter", "survival")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "hunter_survival" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Hunter.BarGroupsFactory:CreateForSpec(3, UIParent)
	end
end

local function FillSpellData_Survival()
	Setup_Survival()
	specCache.hunter_survival.spellsData:FillSpellData()
	local spells = specCache.hunter_survival.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]

	TRB.Classes.Mainline.Hunter.SurvivalSpells.FillBarTextVariables(specCache.hunter_survival)
end

local function GetSurvivalTipOfTheSpearMaxStacks()
	local spellsData = TRB.Data.spellsData
	if spellsData == nil or spellsData.spells == nil or talents == nil then
		return 0
	end

	local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
	if talents:IsTalentActive(spells.tipOfTheSpear) then
		return spells.tipOfTheSpear.maxStacks or 0
	end

	return 0
end

local function CalculateAbilityResourceValue(resource, threshold)
	local modifier = 1.0
	if TRB.Data.character.specId == 2 then
		if resource > 0 then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
			local trueshot = TRB.Data.snapshotData.snapshots[spells.trueshot.id] --[[@as TRB.Classes.Snapshot]]
			if trueshot.buff.isActive and not threshold then
				modifier = modifier * trueshot.spell.attributes.resourcePercent
			end
		end
	end

	return resource * modifier
end

local function UpdateCastingResourceFinal()
	TRB.Data.snapshotData.casting.resourceFinal = TRB.Data.snapshotData.casting.resourceRaw
end

local function RefreshTargetTracking()
	local currentTime = GetTime()
	local targetData = TRB.Data.snapshotData.targetData --[[@as TRB.Classes.TargetData]]
	targetData:UpdateTrackedSpells(currentTime)
end

local function TargetsCleanup(clearAll)
	local targetData = TRB.Data.snapshotData.targetData --[[@as TRB.Classes.TargetData]]
	targetData:Cleanup(clearAll)
end

local function ConstructResourceBar(settings)
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	-- Don't construct bars for disabled specs
	if not TRB.Data.specSupported then
		return
	end

	-- Survival uses secondary bar (Tip of the Spear). Seed the talent-gated node count
	-- before layout so match-width calculations use the real rendered node count.
	if barGroups and barGroups.secondary and TRB.Data.character.specId == 3 then
		local maxStacks = GetSurvivalTipOfTheSpearMaxStacks()
		TRB.Data.character.maxResource2 = maxStacks
		barGroups.secondary.lastRebuildNodeCount = maxStacks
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

	-- Survival uses secondary bar (Tip of the Spear); BM/MM do not.
	if barGroups and barGroups.secondary then
		if TRB.Data.character.specId == 3 then
			local maxStacks = TRB.Data.character.maxResource2 or 0
			if maxStacks > 0 then
				barGroups.secondary:RebuildNodes(maxStacks, settings)
			else
				barGroups.secondary:Hide()
			end
		else
			barGroups.secondary:Hide()
		end
	end

	TRB.Functions.Class:CheckCharacter()
	-- Make sure bar visibility and bar text are updated immediately.
	-- Bar:HideResourceBar()
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

local function RefreshLookupData_BeastMastery()
	local specSettings = TRB.Data.settings.hunter.beastMastery
	local sharedSettings = TRB.Data.specCache["hunter_beastMastery"].settings
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots

	local currentTime = GetTime()
	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core focus ($focus, $resource, $casting, $focusMax, $resourceMax)
	if not activeVars or activeVars["$focus"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$focusMax"] or activeVars["$resourceMax"] then

		local _currentFocus = snapshotData.attributes.resource
		local _castingFocus = snapshotData.casting.resourceFinal
		local currentFocusColor = Color:GetResolvedTextColor("current", sharedSettings.colors.text.current.color)
		local castingFocusColor = Color:GetResolvedTextColor("casting", sharedSettings.colors.text.casting.color)

		if TRB.Data.character.inCombat then
			if sharedSettings.colors.text.overThreshold.enabled then
				local _overThreshold = false
				for _, spell --[[@as TRB.Classes.SpellThreshold]] in ipairs(TRB.Data.cache.thresholdSpells) do
					if spell ~= nil and spell.primaryResourceType and spell.settingKey and sharedSettings.thresholds.thresholdDictionary[spell.settingKey] and sharedSettings.thresholds.thresholdDictionary[spell.settingKey].enabled and (spell.baseline or (talents.talents[spell.id] ~= nil and talents.talents[spell.id]:IsActive())) and spell:IsUsable() then
						_overThreshold = true
						break
					end
				end

				if _overThreshold then
					currentFocusColor = Color:GetResolvedTextColor("overThreshold", sharedSettings.colors.text.overThreshold.color, "current")
				end
			end
		end

		if _castingFocus < 0 then
			castingFocusColor = Color:GetResolvedTextColor("spending", sharedSettings.colors.text.spending.color)
		end

		lookupLogic["$resource"] = _currentFocus
		lookupLogic["$focus"] = _currentFocus
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$focusMax"] = TRB.Data.character.maxResource
		lookupLogic["$casting"] = _castingFocus

		local resourceFormatted = snapshotData.formatted.resource or ""
		local resourceChanged = lookupChanged(prevState, "$focus", resourceFormatted, currentFocusColor)
		local castingChanged = lookupChanged(prevState, "$casting", _castingFocus, castingFocusColor)
		if resourceChanged or castingChanged then
			local currentFocus
			local castingFocus
			if sharedSettings.colors.text.overcap and sharedSettings.colors.text.overcap.enabled and TRB.Data.character.inCombat then
				local overcapTextCurve = Color:BuildOvercapTextCurve(specSettings, currentFocusColor, "overcap", sharedSettings.colors.text.overcap.color)
				local textColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapTextCurve)
				currentFocus = textColorResult:WrapTextInColorCode(resourceFormatted)
				castingFocus = UnitPowerPercent("player", TRB.Data.resource, true, Color:BuildOvercapTextCurve(specSettings, castingFocusColor, "overcap", sharedSettings.colors.text.overcap.color)):WrapTextInColorCode(string.format("%.0f", _castingFocus))
			else
				currentFocus = Color:WrapText(currentFocusColor, resourceFormatted)
				castingFocus = Color:WrapText(castingFocusColor, string.format("%.0f", _castingFocus))
			end
			lookup["$resource"] = currentFocus
			lookup["$focus"] = currentFocus
			lookup["$casting"] = castingFocus
		end
		lookup["$resourceMax"] = TRB.Data.character.maxResource
		lookup["$focusMax"] = TRB.Data.character.maxResource
	end

	-- Block B: Beast Cleave ($beastCleaveTime)
	if not activeVars or activeVars["$beastCleaveTime"] then
		local _beastCleaveTime = snapshots[spells.beastCleave.id].buff:GetRemainingTime(currentTime)

		lookupLogic["$beastCleaveTime"] = _beastCleaveTime

		if lookupChanged(prevState, "$beastCleaveTime", _beastCleaveTime) then
			lookup["$beastCleaveTime"] = TRB.Functions.BarText:TimerPrecision(_beastCleaveTime)
		end
	end

	-- Block C: Bestial Wrath ($bestialWrathTime)
	if not activeVars or activeVars["$bestialWrathTime"] then
		local _bestialWrathTime = snapshots[spells.bestialWrath.id].buff:GetRemainingTime(currentTime)

		lookupLogic["$bestialWrathTime"] = _bestialWrathTime

		if lookupChanged(prevState, "$bestialWrathTime", _bestialWrathTime) then
			lookup["$bestialWrathTime"] = TRB.Functions.BarText:TimerPrecision(_bestialWrathTime)
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Marksmanship()
	local specSettings = TRB.Data.settings.hunter.marksmanship
	local sharedSettings = TRB.Data.specCache["hunter_marksmanship"].settings
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots

	local currentTime = GetTime()
	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core focus ($focus, $resource, $casting, $focusMax, $resourceMax)
	if not activeVars or activeVars["$focus"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$focusMax"] or activeVars["$resourceMax"] then

		local _currentFocus = snapshotData.attributes.resource
		local _castingFocus = snapshotData.casting.resourceFinal
		local currentFocusColor = Color:GetResolvedTextColor("current", sharedSettings.colors.text.current.color)
		local castingFocusColor = Color:GetResolvedTextColor("casting", sharedSettings.colors.text.casting.color)

		if TRB.Data.character.inCombat then
			if sharedSettings.colors.text.overThreshold.enabled then
				local _overThreshold = false
				for _, spell --[[@as TRB.Classes.SpellThreshold]] in ipairs(TRB.Data.cache.thresholdSpells) do
					if spell ~= nil and spell.primaryResourceType and spell.settingKey and sharedSettings.thresholds.thresholdDictionary[spell.settingKey] and sharedSettings.thresholds.thresholdDictionary[spell.settingKey].enabled and (spell.baseline or (talents.talents[spell.id] ~= nil and talents.talents[spell.id]:IsActive())) and spell:IsUsable() then
						_overThreshold = true
						break
					end
				end

				if _overThreshold then
					currentFocusColor = Color:GetResolvedTextColor("overThreshold", sharedSettings.colors.text.overThreshold.color, "current")
					castingFocusColor = Color:GetResolvedTextColor("overThreshold", sharedSettings.colors.text.overThreshold.color, "current")
				end
			end
		end

		if _castingFocus < 0 then
			castingFocusColor = Color:GetResolvedTextColor("spending", sharedSettings.colors.text.spending.color)
		end

		lookupLogic["$resource"] = _currentFocus
		lookupLogic["$focus"] = _currentFocus
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$focusMax"] = TRB.Data.character.maxResource
		lookupLogic["$casting"] = _castingFocus

		local resourceFormatted = snapshotData.formatted.resource or ""
		local resourceChanged = lookupChanged(prevState, "$focus", resourceFormatted, currentFocusColor)
		local castingChanged = lookupChanged(prevState, "$casting", _castingFocus, castingFocusColor)
		if resourceChanged or castingChanged then
			local currentFocus
			local castingFocus
			if sharedSettings.colors.text.overcap and sharedSettings.colors.text.overcap.enabled and TRB.Data.character.inCombat then
				local overcapTextCurve = Color:BuildOvercapTextCurve(specSettings, currentFocusColor, "overcap", sharedSettings.colors.text.overcap.color)
				local textColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapTextCurve)
				currentFocus = textColorResult:WrapTextInColorCode(resourceFormatted)
				castingFocus = UnitPowerPercent("player", TRB.Data.resource, true, Color:BuildOvercapTextCurve(specSettings, castingFocusColor, "overcap", sharedSettings.colors.text.overcap.color)):WrapTextInColorCode(string.format("%.0f", _castingFocus))
			else
				currentFocus = Color:WrapText(currentFocusColor, resourceFormatted)
				castingFocus = Color:WrapText(castingFocusColor, string.format("%.0f", _castingFocus))
			end
			lookup["$resource"] = currentFocus
			lookup["$focus"] = currentFocus
			lookup["$casting"] = castingFocus
		end
		lookup["$resourceMax"] = TRB.Data.character.maxResource
		lookup["$focusMax"] = TRB.Data.character.maxResource
	end

	-- Block B: Trueshot ($trueshotTime)
	if not activeVars or activeVars["$trueshotTime"] then
		local _trueshotTime = snapshots[spells.trueshot.id].buff:GetRemainingTime(currentTime)

		lookupLogic["$trueshotTime"] = _trueshotTime

		if lookupChanged(prevState, "$trueshotTime", _trueshotTime) then
			lookup["$trueshotTime"] = TRB.Functions.BarText:TimerPrecision(_trueshotTime)
		end
	end

	-- Block C: Double Tap ($doubleTapTime)
	if not activeVars or activeVars["$doubleTapTime"] then
		local _doubleTapTime = snapshots[spells.doubleTap.id].buff:GetRemainingTime(currentTime)

		lookupLogic["$doubleTapTime"] = _doubleTapTime

		if lookupChanged(prevState, "$doubleTapTime", _doubleTapTime) then
			lookup["$doubleTapTime"] = TRB.Functions.BarText:TimerPrecision(_doubleTapTime)
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Survival()
	local specSettings = TRB.Data.settings.hunter.survival
	local sharedSettings = TRB.Data.specCache["hunter_survival"].settings
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots

	local currentTime = GetTime()
	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core focus ($focus, $resource, $casting, $focusMax, $resourceMax)
	if not activeVars or activeVars["$focus"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$focusMax"] or activeVars["$resourceMax"] then

		local _currentFocus = snapshotData.attributes.resource
		local _castingFocus = snapshotData.casting.resourceFinal
		local currentFocusColor = Color:GetResolvedTextColor("current", sharedSettings.colors.text.current.color)
		local castingFocusColor = Color:GetResolvedTextColor("casting", sharedSettings.colors.text.casting.color)

		if TRB.Data.character.inCombat then
			if sharedSettings.colors.text.overThreshold.enabled then
				local _overThreshold = false
				for _, spell --[[@as TRB.Classes.SpellThreshold]] in ipairs(TRB.Data.cache.thresholdSpells) do
					if spell ~= nil and spell.primaryResourceType and spell.settingKey and sharedSettings.thresholds.thresholdDictionary[spell.settingKey] and sharedSettings.thresholds.thresholdDictionary[spell.settingKey].enabled and (spell.baseline or (talents.talents[spell.id] ~= nil and talents.talents[spell.id]:IsActive())) and spell:IsUsable() then
						_overThreshold = true
						break
					end
				end

				if _overThreshold then
					currentFocusColor = Color:GetResolvedTextColor("overThreshold", sharedSettings.colors.text.overThreshold.color, "current")
					castingFocusColor = Color:GetResolvedTextColor("overThreshold", sharedSettings.colors.text.overThreshold.color, "current")
				end
			end
		end

		if _castingFocus < 0 then
			castingFocusColor = Color:GetResolvedTextColor("spending", sharedSettings.colors.text.spending.color)
		end

		lookupLogic["$resource"] = _currentFocus
		lookupLogic["$focus"] = _currentFocus
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$focusMax"] = TRB.Data.character.maxResource
		lookupLogic["$casting"] = _castingFocus

		local resourceFormatted = snapshotData.formatted.resource or ""
		local resourceChanged = lookupChanged(prevState, "$focus", resourceFormatted, currentFocusColor)
		local castingChanged = lookupChanged(prevState, "$casting", _castingFocus, castingFocusColor)
		if resourceChanged or castingChanged then
			local currentFocus
			local castingFocus
			if sharedSettings.colors.text.overcap and sharedSettings.colors.text.overcap.enabled and TRB.Data.character.inCombat then
				local overcapTextCurve = Color:BuildOvercapTextCurve(specSettings, currentFocusColor, "overcap", sharedSettings.colors.text.overcap.color)
				local textColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapTextCurve)
				currentFocus = textColorResult:WrapTextInColorCode(resourceFormatted)
				castingFocus = UnitPowerPercent("player", TRB.Data.resource, true, Color:BuildOvercapTextCurve(specSettings, castingFocusColor, "overcap", sharedSettings.colors.text.overcap.color)):WrapTextInColorCode(string.format("%.0f", _castingFocus))
			else
				currentFocus = Color:WrapText(currentFocusColor, resourceFormatted)
				castingFocus = Color:WrapText(castingFocusColor, string.format("%.0f", _castingFocus))
			end
			lookup["$resource"] = currentFocus
			lookup["$focus"] = currentFocus
			lookup["$casting"] = castingFocus
		end
		lookup["$resourceMax"] = TRB.Data.character.maxResource
		lookup["$focusMax"] = TRB.Data.character.maxResource
	end

	-- Block B: Tip of the Spear ($tipOfTheSpear, $comboPoints, $tipOfTheSpearMax, $comboPointsMax, $totsTime)
	if not activeVars or activeVars["$tipOfTheSpear"] or activeVars["$comboPoints"]
		or activeVars["$tipOfTheSpearMax"] or activeVars["$comboPointsMax"]
		or activeVars["$totsTime"] then
		local _tipOfTheSpear = snapshots[spells.tipOfTheSpear.id].buff.applications or 0
		local _tipOfTheSpearMax = spells.tipOfTheSpear.maxStacks
		local _totsTime = snapshots[spells.tipOfTheSpear.id].buff:GetRemainingTime(currentTime)

		lookupLogic["$totsTime"] = _totsTime
		lookupLogic["$tipOfTheSpear"] = _tipOfTheSpear
		lookupLogic["$comboPoints"] = _tipOfTheSpear
		lookupLogic["$tipOfTheSpearMax"] = _tipOfTheSpearMax
		lookupLogic["$comboPointsMax"] = _tipOfTheSpearMax

		if lookupChanged(prevState, "$totsTime", _totsTime) then
			lookup["$totsTime"] = TRB.Functions.BarText:TimerPrecision(_totsTime)
		end

		lookup["$tipOfTheSpear"] = _tipOfTheSpear
		lookup["$comboPoints"] = _tipOfTheSpear
		lookup["$tipOfTheSpearMax"] = _tipOfTheSpearMax
		lookup["$comboPointsMax"] = _tipOfTheSpearMax
	end

	-- Block C: Takedown ($takedownTime)
	if not activeVars or activeVars["$takedownTime"] then
		local _takedownTime = snapshots[spells.takedown.id].buff:GetRemainingTime(currentTime)

		lookupLogic["$takedownTime"] = _takedownTime

		if lookupChanged(prevState, "$takedownTime", _takedownTime) then
			lookup["$takedownTime"] = TRB.Functions.BarText:TimerPrecision(_takedownTime)
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

---comment
---@param spell TRB.Classes.SpellBase
local function FillSnapshotDataCasting(spell, mod)
	mod = mod or 0
	local currentTime = GetTime()
	local casting = TRB.Data.snapshotData.casting --[[@as TRB.Classes.SnapshotCasting]]
	casting.startTime = currentTime
	if spell.resource ~= nil and spell.resource + mod > 0 then
		casting.resourceRaw = spell.resource + mod
		casting.resourceFinal = CalculateAbilityResourceValue(spell.resource + mod)
	else
		casting.resourceRaw = casting:ReadCastCost(spell)
		casting.resourceFinal = casting.resourceRaw
	end
	casting.spellId = spell.id
	casting.icon = spell.icon
end

---Handles UNIT_SPELLCAST_ events for the class
---@param event trbSpellCastType
---@param spellId integer
function TRB.Functions.Class:SpellCast(event, spellId)
	local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local casting = snapshotData.casting
	local currentTime = GetTime()

	if TRB.Data.character.specId == 1 then
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]
		if event == "UNIT_SPELLCAST_START" then
			if spellId == spells.scareBeast.id then
				FillSnapshotDataCasting(spells.scareBeast)
			elseif spellId == spells.revivePet.id then
				FillSnapshotDataCasting(spells.revivePet)
			end
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			if spellId == spells.bestialWrath.castId then
				snapshotData.snapshots[spells.bestialWrath.id].buff:InitializeCustom(spells.bestialWrath.duration, currentTime)
			elseif spellId == spells.wildThrash.castId then
				snapshotData.snapshots[spells.beastCleave.id].buff:InitializeCustom(spells.beastCleave.duration, currentTime)
			end
		end
	elseif TRB.Data.character.specId == 2 then
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
		if event == "UNIT_SPELLCAST_START" then
			if spellId == spells.aimedShot.id then
				FillSnapshotDataCasting(spells.aimedShot)
			elseif spellId == spells.steadyShot.id then
				if talents:IsTalentActive(spells.invigoratingPulse) then
					FillSnapshotDataCasting(spells.steadyShot, spells.invigoratingPulse.attributes.resourceMod)
				else
					FillSnapshotDataCasting(spells.steadyShot)
				end
			elseif spellId == spells.scareBeast.id then
				FillSnapshotDataCasting(spells.scareBeast)
			elseif spellId == spells.revivePet.id then
				FillSnapshotDataCasting(spells.revivePet)
			end
			UpdateCastingResourceFinal()
		elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
			if spellId == spells.rapidFire.id then
				local _, _, _, currentChannelStartTime, currentChannelEndTime, _, _, _ = UnitChannelInfo("player")
				casting.spellId = spells.rapidFire.id
				casting.icon = spells.rapidFire.icon
				casting.startTime = currentChannelStartTime / 1000
				casting.endTime = currentChannelEndTime / 1000
				local duration = casting.endTime - casting.startTime
				local remainingTime = casting.endTime - currentTime
				local ticksRemaining = math.ceil(remainingTime / (duration / (spells.rapidFire.attributes.shots - 1)))
				casting.resourceRaw = math.max(ticksRemaining * spells.rapidFire.resource, 0)
				casting.resourceFinal = CalculateAbilityResourceValue(casting.resourceRaw)
			end
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			if spellId == spells.trueshot.castId then
				local duration = spells.trueshot.duration
				if talents:IsTalentActive(spells.cantMissWontMiss) then
					duration = duration + spells.cantMissWontMiss.duration
				end
				snapshotData.snapshots[spells.trueshot.id].buff:InitializeCustom(duration, currentTime)

				if talents:IsTalentActive(spells.doubleTap) then
					snapshotData.snapshots[spells.doubleTap.id].buff:InitializeCustom(spells.doubleTap.duration, currentTime)
				end
			elseif spellId == spells.volley.id then
				if talents:IsTalentActive(spells.doubleTap) then
					snapshotData.snapshots[spells.doubleTap.id].buff:InitializeCustom(spells.doubleTap.duration, currentTime)
				end
			elseif spellId == spells.rapidFire.id or spellId == spells.aimedShot.id then
				-- Both spend Double Tap. The castbar has already read the buff by now: its channel-start
				-- bridge runs ahead of this handler (see Functions/SpellCast.lua).
				snapshotData.snapshots[spells.doubleTap.id].buff:Reset()
			end
		end
	elseif TRB.Data.character.specId == 3 then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
		if event == "UNIT_SPELLCAST_START" then
			if spellId == spells.scareBeast.id then
				FillSnapshotDataCasting(spells.scareBeast)
			elseif spellId == spells.revivePet.id then
				FillSnapshotDataCasting(spells.revivePet)
			end
			UpdateCastingResourceFinal()
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			if spellId == spells.takedown.id then
				local duration = spells.takedown.duration
				if talents:IsTalentActive(spells.cantMissWontMiss) then
					duration = duration + spells.cantMissWontMiss.duration
				end
				snapshotData.snapshots[spells.takedown.id].buff:InitializeCustom(duration, currentTime)
			end
		end
	end
end


local function HunterEvent(self, event, ...)
	if event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
		local spellId, rSpellId = ...
		local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		if TRB.Data.character.specId == 3 then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
			if spellId == spells.raptorStrike.id then
				if rSpellId == nil or rSpellId ~= spells.raptorSwipe.id then
					snapshotData.attributes.raptorStrikeOverride = false
				else
					snapshotData.attributes.raptorStrikeOverride = true
				end
			end
		end
	end
end
local spellEventFrame = CreateFrame("Frame")
spellEventFrame:SetScript("OnEvent", HunterEvent)

local function UpdateSnapshot()
	Character:UpdateSnapshot()

	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.HunterBaseSpells]]
	---@type table<integer, TRB.Classes.Snapshot>
	local snapshots = TRB.Data.snapshotData.snapshots
end

local function UpdateDarkRanger()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells|TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
	---@type table<integer, TRB.Classes.Snapshot>
	local snapshots = TRB.Data.snapshotData.snapshots
end

local function UpdateSnapshot_BeastMastery()
	UpdateSnapshot()
	UpdateDarkRanger()
	
	local currentTime = GetTime()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]
	---@type table<integer, TRB.Classes.Snapshot>
	local snapshots = TRB.Data.snapshotData.snapshots
	
	snapshots[spells.beastCleave.id].buff:GetRemainingTime(currentTime)
end

local function UpdateSnapshot_Marksmanship()
	UpdateSnapshot()
	UpdateDarkRanger()

	local currentTime = GetTime()
	
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
	---@type TRB.Classes.SnapshotData
	local snapshotData = TRB.Data.snapshotData
	local snapshots = snapshotData.snapshots

	snapshots[spells.doubleTap.id].buff:GetRemainingTime(currentTime)

	if snapshotData.casting.spellId == spells.rapidFire.id then
		local casting = snapshotData.casting
		local duration = casting.endTime - casting.startTime
		local remainingTime = casting.endTime - currentTime
		local ticksRemaining = math.ceil(remainingTime / (duration / (spells.rapidFire.attributes.shots - 1)))
		local previousFinal = casting.resourceFinal
		casting.resourceRaw = math.max(ticksRemaining * spells.rapidFire.resource, 0)
		casting.resourceFinal = CalculateAbilityResourceValue(casting.resourceRaw)
		-- The count drops with time, not on an event.
		if casting.resourceFinal ~= previousFinal then
			TRB.Data.lookupDirty = true
		end
	end
end

local function UpdateSnapshot_Survival()
	UpdateSnapshot()

	local currentTime = GetTime()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
	---@type table<integer, TRB.Classes.Snapshot>
	local snapshots = TRB.Data.snapshotData.snapshots

	snapshots[spells.tipOfTheSpear.id].buff:GetRemainingTime(currentTime)
end


-- Each spec's built-in indicators by the talent they can't be met without.
local indicatorGates = {
	beastMastery = {
		bestialWrath = "bestialWrath",
		bestialWrathEnd = "bestialWrath",
		beastCleave = "beastCleave",
	},
	marksmanship = {
		trueshot = "trueshot",
		trueshotEnd = "trueshot",
	},
	survival = {
		takedown = "takedown",
		takedownEnd = "takedown",
	},
}

-- Reused per-tick scratch tables for UpdateResourceBar (see conditionMap/barColorMap sites).
-- Held in one table so UpdateResourceBar gains a single upvalue rather than one per site.
local scratch = {
	-- Shared by the specs' indicator calls; only one runs per tick.
	gateState1 = Color:NewIndicatorGateState(),
	conditionMap1 = {},
	focusBarColors1 = {},
	barColorMap1 = {},
	overcapCurves1 = {},
	conditionMap2 = {},
	focusBarColors2 = {},
	barColorMap2 = {},
	overcapCurves2 = {},
	conditionMap3 = {},
	focusBarColors3 = {},
	tipOfTheSpearBarColors1 = {},
	tipOfTheSpearOverrides1 = {},
	indicatorTargets1 = {},
	barColorMap3 = {},
	focusOvercapCurves1 = {},
	tipOfTheSpearOvercapCurves1 = {},
	focusGradients1 = {},
	focusGradients2 = {},
	focusGradients3 = {},
	tipOfTheSpearGradients1 = {},
}

local function UpdateResourceBar()
	local currentTime = GetTime()
	local refreshText = false
	local coreSettings = TRB.Data.settings.core
	local classSettings = TRB.Data.settings.hunter
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots
	local target = snapshotData.targetData.targets[snapshotData.targetData.currentTargetGuid]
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

	if TRB.Data.character.maxResource == nil then
		return
	end

	if snapshotData.attributes == nil or snapshotData.attributes.resource == nil then
		return
	end

	if TRB.Data.character.specId == 1 then
		local specSettings = classSettings.beastMastery
		local specCacheSettings = TRB.Data.specCache.hunter_beastMastery.settings
		UpdateSnapshot_BeastMastery()

		if snapshotData.attributes.isTracking then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]

			-- Indicators resolve ahead of the primary bar's visibility guard: the health bar and cast bar have
			-- their own visibility, so they still need coloring when the resource bar is set to Never Show.
			local barColor = specSettings.colors.bar.base
			local barBorderColor = specSettings.colors.bar.border.color
			local barBackgroundColor = specSettings.colors.bar.background.color

			local sharedColors = specSettings.colors.shared
			local conditionMap = scratch.conditionMap1
			wipe(conditionMap)
			local unavailable = Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates.beastMastery, spells, talents)
			conditionMap.bestialWrath = snapshots[spells.bestialWrath.id].buff.isActive
			conditionMap.bestialWrathEnd = snapshots[spells.bestialWrath.id].buff.isActive
					and specSettings.endOf.bestialWrath.enabled
					and (snapshots[spells.bestialWrath.id].buff:GetRemainingTime(currentTime) <=
						(specSettings.endOf.bestialWrath.mode == "gcd"
							and Character:GetCurrentGCDTime() * specSettings.endOf.bestialWrath.gcdsMax
							or specSettings.endOf.bestialWrath.timeMax))
			conditionMap.beastCleave = snapshots[spells.beastCleave.id].buff.isActive
			-- Overcap's combat gate is its Only In Combat modifier.
			conditionMap.borderOvercap = true
			local focusBarColors = scratch.focusBarColors1
			wipe(focusBarColors)
			focusBarColors.bar = barColor
			focusBarColors.border = barBorderColor
			focusBarColors.background = barBackgroundColor
			local barColorMap = scratch.barColorMap1
			wipe(barColorMap)
			barColorMap.focusBar = focusBarColors

			TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, nil, unavailable)

			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				local gcd = Character:GetCurrentGCDTime(true)
				local currentResource = snapshotData.attributes.resource

				local maxPrimaryBarResourceUnnormalized = TRB.Data.character.maxResourceUnmodified
				if specCacheSettings.maxResource ~= nil and specCacheSettings.maxResource.enabled == true and specCacheSettings.maxResource.value > 0 then
					maxPrimaryBarResourceUnnormalized = math.min(specCacheSettings.maxResource.value, maxPrimaryBarResourceUnnormalized)
				end

				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "focusBar")

				thresholdBar:Set(primaryNode, maxPrimaryBarResourceUnnormalized)
				thresholdState:Refresh(specCacheSettings)
				thresholdData:Refresh(talents)
				Threshold:UpdateSpellThresholds(thresholdBar, thresholdState, thresholdData, TRB.Classes.Mainline.Hunter.BeastMasterySpells.thresholdSnowflakes)

				local overcapCurves = scratch.overcapCurves1
				wipe(overcapCurves)
				local focusGradients = Color:ResolveGradientTargets(sharedColors, conditionMap, "focusBar", scratch.focusGradients1)
				if focusGradients.border then
					overcapCurves.border = Color:BuildResourceThresholdCurve(specSettings, focusBarColors.border, focusGradients.border.color)
				end
				if focusGradients.bar then
					overcapCurves.bar = Color:BuildResourceThresholdCurve(specSettings, focusBarColors.bar, focusGradients.bar.color)
				end
				if focusGradients.background then
					overcapCurves.background = Color:BuildResourceThresholdCurve(specSettings, focusBarColors.background, focusGradients.background.color)
				end

				if spells.bestialWrath:IsUsable() then
					if specSettings.colors.bar.flashEnabled and TRB.Data.character.inCombat then
						Bar:PulsePrimaryBar(barGroups, specSettings.colors.bar)
					else
						Bar:ClearPrimaryPulse(barGroups)
					end
				else
					Bar:ClearPrimaryPulse(barGroups)
				end

				if overcapCurves.border then
					local borderColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.border)
					primaryNode:SetBorderColorCurve(borderColorResult, Color:EvaluateEndCapCurve(primaryNode, overcapCurves.border))
				else
					primaryNode:SetBorderColor(focusBarColors.border)
				end
				if overcapCurves.bar then
					local barColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.bar)
					primaryNode:SetColorCurve(barColorResult)
				else
					TRB.Functions.Color:ApplyFillColor(primaryNode, focusBarColors.bar)
				end
				if overcapCurves.background then
					local backgroundColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.background)
					primaryNode:SetBackgroundColorCurve(backgroundColorResult)
				else
					primaryNode:SetBackgroundColorFromString(focusBarColors.background)
				end
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end
		end

		-- Threshold line sounds (independent of bar visibility)
		Threshold:UpdateSpellThresholdAudio(specCacheSettings, snapshotData)

		-- Update health bar
		if not specSettings.displayBar.health.neverShow then
			refreshText = true
			Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
		end
		refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
		refreshText = Bar:UpdatePetBars(barGroups, snapshotData, specCacheSettings) or refreshText
		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 2 then
		local specSettings = classSettings.marksmanship
		local specCacheSettings = TRB.Data.specCache.hunter_marksmanship.settings
		UpdateSnapshot_Marksmanship()

		if snapshotData.attributes.isTracking then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]

			-- Indicators resolve ahead of the primary bar's visibility guard: the health bar and cast bar have
			-- their own visibility, so they still need coloring when the resource bar is set to Never Show.
			local barColor = specSettings.colors.bar.base
			local barBorderColor = specSettings.colors.bar.border.color
			local barBackgroundColor = specSettings.colors.bar.background.color

			local sharedColors = specSettings.colors.shared
			local conditionMap = scratch.conditionMap2
			wipe(conditionMap)
			local unavailable = Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates.marksmanship, spells, talents)
			conditionMap.trueshot = snapshots[spells.trueshot.id].buff.isActive
			conditionMap.trueshotEnd = snapshots[spells.trueshot.id].buff.isActive
					and specSettings.endOf.trueshot.enabled
					and (snapshots[spells.trueshot.id].buff:GetRemainingTime(currentTime) <=
						(specSettings.endOf.trueshot.mode == "gcd"
							and Character:GetCurrentGCDTime() * specSettings.endOf.trueshot.gcdsMax
							or specSettings.endOf.trueshot.timeMax))
			-- Overcap's combat gate is its Only In Combat modifier.
			conditionMap.borderOvercap = true
			local focusBarColors = scratch.focusBarColors2
			wipe(focusBarColors)
			focusBarColors.bar = barColor
			focusBarColors.border = barBorderColor
			focusBarColors.background = barBackgroundColor
			local barColorMap = scratch.barColorMap2
			wipe(barColorMap)
			barColorMap.focusBar = focusBarColors

			TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, nil, unavailable)

			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				local gcd = Character:GetCurrentGCDTime(true)
				local currentResource = snapshotData.attributes.resource

				local maxPrimaryBarResourceUnnormalized = TRB.Data.character.maxResourceUnmodified
				if specCacheSettings.maxResource ~= nil and specCacheSettings.maxResource.enabled == true and specCacheSettings.maxResource.value > 0 then
					maxPrimaryBarResourceUnnormalized = math.min(specCacheSettings.maxResource.value, maxPrimaryBarResourceUnnormalized)
				end

				
				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "focusBar")

				thresholdBar:Set(primaryNode, maxPrimaryBarResourceUnnormalized)
				thresholdState:Refresh(specCacheSettings)
				thresholdData:Refresh(talents)
				Threshold:UpdateSpellThresholds(thresholdBar, thresholdState, thresholdData, TRB.Classes.Mainline.Hunter.MarksmanshipSpells.thresholdSnowflakes)

				local overcapCurves = scratch.overcapCurves2
				wipe(overcapCurves)
				local focusGradients = Color:ResolveGradientTargets(sharedColors, conditionMap, "focusBar", scratch.focusGradients2)
				if focusGradients.border then
					overcapCurves.border = Color:BuildResourceThresholdCurve(specSettings, focusBarColors.border, focusGradients.border.color)
				end
				if focusGradients.bar then
					overcapCurves.bar = Color:BuildResourceThresholdCurve(specSettings, focusBarColors.bar, focusGradients.bar.color)
				end
				if focusGradients.background then
					overcapCurves.background = Color:BuildResourceThresholdCurve(specSettings, focusBarColors.background, focusGradients.background.color)
				end

				Bar:ClearPrimaryPulse(barGroups)
				if overcapCurves.border then
					local borderColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.border)
					primaryNode:SetBorderColorCurve(borderColorResult, Color:EvaluateEndCapCurve(primaryNode, overcapCurves.border))
				else
					primaryNode:SetBorderColor(focusBarColors.border)
				end
				if overcapCurves.bar then
					local barColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.bar)
					primaryNode:SetColorCurve(barColorResult)
				else
					TRB.Functions.Color:ApplyFillColor(primaryNode, focusBarColors.bar)
				end
				if overcapCurves.background then
					local backgroundColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.background)
					primaryNode:SetBackgroundColorCurve(backgroundColorResult)
				else
					primaryNode:SetBackgroundColorFromString(focusBarColors.background)
				end
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end
		end

		-- Threshold line sounds (independent of bar visibility)
		Threshold:UpdateSpellThresholdAudio(specCacheSettings, snapshotData)

		-- Update health bar
		if not specSettings.displayBar.health.neverShow then
			refreshText = true
			Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
		end
		refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
		refreshText = Bar:UpdatePetBars(barGroups, snapshotData, specCacheSettings) or refreshText
		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 3 then
		local specSettings = classSettings.survival
		local specCacheSettings = TRB.Data.specCache.hunter_survival.settings
		UpdateSnapshot_Survival()

		if snapshotData.attributes.isTracking then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
			local sharedColors = specSettings.colors.shared
			local conditionMap = scratch.conditionMap3
			wipe(conditionMap)
			local unavailable = Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates.survival, spells, talents)
			conditionMap.takedown = snapshots[spells.takedown.id].buff.isActive
			conditionMap.takedownEnd = snapshots[spells.takedown.id].buff.isActive
					and specSettings.endOf.takedown.enabled
					and (snapshots[spells.takedown.id].buff:GetRemainingTime(currentTime) <=
						(specSettings.endOf.takedown.mode == "gcd"
							and Character:GetCurrentGCDTime() * specSettings.endOf.takedown.gcdsMax
							or specSettings.endOf.takedown.timeMax))
			-- Overcap's combat gate is its Only In Combat modifier.
			conditionMap.borderOvercap = true
			local focusBarColors = scratch.focusBarColors3
			wipe(focusBarColors)
			focusBarColors.bar = specSettings.colors.bar.base
			focusBarColors.border = specSettings.colors.bar.border.color
			focusBarColors.background = specSettings.colors.bar.background.color
			local tipOfTheSpearBarColors = scratch.tipOfTheSpearBarColors1
			wipe(tipOfTheSpearBarColors)
			tipOfTheSpearBarColors.bar = specSettings.colors.comboPoints.base
			tipOfTheSpearBarColors.border = specSettings.colors.comboPoints.border.color
			tipOfTheSpearBarColors.background = specSettings.colors.comboPoints.background.color
			-- Wiped, not reset to false: ApplyIndicatorColors only writes true and readers test truthiness.
			local tipOfTheSpearOverrides = scratch.tipOfTheSpearOverrides1
			wipe(tipOfTheSpearOverrides)
			local barColorMap = scratch.barColorMap3
			wipe(barColorMap)
			barColorMap.focusBar = focusBarColors
			barColorMap.tipOfTheSpearBar = tipOfTheSpearBarColors

			local indicatorTargets = scratch.indicatorTargets1
			wipe(indicatorTargets)
			indicatorTargets.tipOfTheSpearBar = tipOfTheSpearOverrides
			TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, indicatorTargets, unavailable)

			local focusGradients = Color:ResolveGradientTargets(sharedColors, conditionMap, "focusBar", scratch.focusGradients3)
			local tipOfTheSpearGradients = Color:ResolveGradientTargets(sharedColors, conditionMap, "tipOfTheSpearBar", scratch.tipOfTheSpearGradients1)

			local focusOvercapCurves = scratch.focusOvercapCurves1
			wipe(focusOvercapCurves)
			local tipOfTheSpearOvercapCurves = scratch.tipOfTheSpearOvercapCurves1
			wipe(tipOfTheSpearOvercapCurves)
			if focusGradients.border then
				focusOvercapCurves.border = Color:BuildResourceThresholdCurve(specSettings, focusBarColors.border, focusGradients.border.color)
			end
			if focusGradients.bar then
				focusOvercapCurves.bar = Color:BuildResourceThresholdCurve(specSettings, focusBarColors.bar, focusGradients.bar.color)
			end
			if focusGradients.background then
				focusOvercapCurves.background = Color:BuildResourceThresholdCurve(specSettings, focusBarColors.background, focusGradients.background.color)
			end
			if tipOfTheSpearGradients.border then
				tipOfTheSpearOvercapCurves.border = Color:BuildResourceThresholdCurve(specSettings, tipOfTheSpearBarColors.border, tipOfTheSpearGradients.border.color)
			end
			if tipOfTheSpearGradients.bar then
				tipOfTheSpearOvercapCurves.bar = Color:BuildResourceThresholdCurve(specSettings, tipOfTheSpearBarColors.bar, tipOfTheSpearGradients.bar.color)
			end
			if tipOfTheSpearGradients.background then
				tipOfTheSpearOvercapCurves.background = Color:BuildResourceThresholdCurve(specSettings, tipOfTheSpearBarColors.background, tipOfTheSpearGradients.background.color)
			end

			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				local gcd = Character:GetCurrentGCDTime(true)
				local currentResource = snapshotData.attributes.resource

				local maxPrimaryBarResourceUnnormalized = TRB.Data.character.maxResourceUnmodified
				if specCacheSettings.maxResource ~= nil and specCacheSettings.maxResource.enabled == true and specCacheSettings.maxResource.value > 0 then
					maxPrimaryBarResourceUnnormalized = math.min(specCacheSettings.maxResource.value, maxPrimaryBarResourceUnnormalized)
				end

				local barBorderColor = focusBarColors.border
				
				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "focusBar")

				thresholdBar:Set(primaryNode, maxPrimaryBarResourceUnnormalized)
				thresholdState:Refresh(specCacheSettings)
				thresholdData:Refresh(talents)
				Threshold:UpdateSpellThresholds(thresholdBar, thresholdState, thresholdData, TRB.Classes.Mainline.Hunter.SurvivalSpells.thresholdSnowflakes)

				Bar:ClearPrimaryPulse(barGroups)
				if focusOvercapCurves.border then
					local borderColorResult = UnitPowerPercent("player", TRB.Data.resource, true, focusOvercapCurves.border)
					primaryNode:SetBorderColorCurve(borderColorResult, Color:EvaluateEndCapCurve(primaryNode, focusOvercapCurves.border))
				else
					primaryNode:SetBorderColor(focusBarColors.border)
				end
				if focusOvercapCurves.bar then
					local barColorResult = UnitPowerPercent("player", TRB.Data.resource, true, focusOvercapCurves.bar)
					primaryNode:SetColorCurve(barColorResult)
				else
					TRB.Functions.Color:ApplyFillColor(primaryNode, focusBarColors.bar)
				end
				if focusOvercapCurves.background then
					local backgroundColorResult = UnitPowerPercent("player", TRB.Data.resource, true, focusOvercapCurves.background)
					primaryNode:SetBackgroundColorCurve(backgroundColorResult)
				else
					primaryNode:SetBackgroundColorFromString(focusBarColors.background)
				end
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			-- Secondary resource bar: Tip of the Spear stacks
			local maxResource2 = TRB.Data.character.maxResource2 or 0
			if not specSettings.displayBar.secondary.neverShow and maxResource2 > 0 then
				refreshText = true
				if barGroups.secondary then
					local maxStacks = spells.tipOfTheSpear.maxStacks
					local currentStacks = snapshots[spells.tipOfTheSpear.id].buff.applications or 0

					-- Standard view: 3 nodes, one per stack
					for x = 1, maxStacks do
						local cpColor = tipOfTheSpearBarColors.bar
						local cpBorderColor = tipOfTheSpearBarColors.border
						local cpBackgroundColor = tipOfTheSpearBarColors.background
						local isFilled = currentStacks >= x

						local stackNode = barGroups.secondary:GetNode(x)
						if stackNode then
							if isFilled then
								Bar:SetBarNodeValue(specCacheSettings, nodeKeys.comboPoint[x], stackNode, 1, 1)

								-- Determine color based on position and sameColor setting
								if not tipOfTheSpearOverrides.bar and not tipOfTheSpearOvercapCurves.bar and specSettings.colors.comboPoints.sameColor then
									-- sameColor: all filled nodes share the highest applicable color
									if currentStacks == maxStacks then
										cpColor = specSettings.colors.comboPoints.final
									elseif currentStacks == maxStacks - 1 then
										cpColor = specSettings.colors.comboPoints.penultimate
									else
										cpColor = specSettings.colors.comboPoints.base
									end
								elseif not tipOfTheSpearOverrides.bar and not tipOfTheSpearOvercapCurves.bar then
									-- Per-node coloring
									if x == maxStacks then
										cpColor = specSettings.colors.comboPoints.final
									elseif x == maxStacks - 1 then
										cpColor = specSettings.colors.comboPoints.penultimate
									else
										cpColor = specSettings.colors.comboPoints.base
									end
								end
							else
								Bar:SetBarNodeValue(specCacheSettings, nodeKeys.comboPoint[x], stackNode, 0, 1)
							end

							if tipOfTheSpearOvercapCurves.border then
								local borderColorResult = UnitPowerPercent("player", TRB.Data.resource, true, tipOfTheSpearOvercapCurves.border)
								stackNode:SetBorderColorCurve(borderColorResult, Color:EvaluateEndCapCurve(stackNode, tipOfTheSpearOvercapCurves.border))
							else
								stackNode:SetBorderColor(cpBorderColor)
							end

							if tipOfTheSpearOvercapCurves.bar then
								local barColorResult = UnitPowerPercent("player", TRB.Data.resource, true, tipOfTheSpearOvercapCurves.bar)
								stackNode:SetColorCurve(barColorResult)
							else
								TRB.Functions.Color:ApplyFillColor(stackNode, cpColor)
							end

							if tipOfTheSpearOvercapCurves.background then
								local backgroundColorResult = UnitPowerPercent("player", TRB.Data.resource, true, tipOfTheSpearOvercapCurves.background)
								stackNode:SetBackgroundColorCurve(backgroundColorResult)
							else
								stackNode:SetBackgroundColorFromString(cpBackgroundColor)
							end
							Bar:ApplyNodeIndicators(stackNode, "tipOfTheSpearBar")
						end
					end
				end
			end
		end

		-- Threshold line sounds (independent of bar visibility)
		Threshold:UpdateSpellThresholdAudio(specCacheSettings, snapshotData)

		-- Tip of the Spear threshold audio cues (independent of bar visibility)
		do
			local survivalSpells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
			TRB.Functions.AudioCues:UpdateCounter(specSettings, snapshotData, "tipOfTheSpear",
				snapshots[survivalSpells.tipOfTheSpear.id].buff.applications or 0)
		end

		-- Update health bar
		if not specSettings.displayBar.health.neverShow then
			refreshText = true
			Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
		end
		refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
		refreshText = Bar:UpdatePetBars(barGroups, snapshotData, specCacheSettings) or refreshText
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
	spellEventFrame:UnregisterEvent("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED")

	if TRB.Data.character.specId == 1 then
		specCache.hunter_beastMastery.talents:GetTalents()
		FillSpellData_BeastMastery()
		Character:LoadFromSpecializationCache(specCache.hunter_beastMastery)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()
		local targetData = TRB.Data.snapshotData.targetData

		TRB.Functions.RefreshLookupData = RefreshLookupData_BeastMastery
		Bar:UpdateSanityCheckValues(specCache.hunter_beastMastery.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#beastCleave"] = spells.beastCleave.icon
		lookup["#bestialWrath"] = spells.bestialWrath.icon
		lookup["#cobraShot"] = spells.cobraShot.icon
		lookup["#killCommand"] = spells.killCommand.icon
		lookup["#revivePet"] = spells.revivePet.icon
		lookup["#scareBeast"] = spells.scareBeast.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		-- Ensure resource snapshots are initialized before bar construction.
		TRB.Functions.Class:EventRegistration()

		if TRB.Data.barConstructedForSpec ~= "hunter_beastMastery" then
			talents = specCache.hunter_beastMastery.talents
			TRB.Data.barConstructedForSpec = "hunter_beastMastery"
			ConstructResourceBar(specCache.hunter_beastMastery.settings)
		end
	elseif TRB.Data.character.specId == 2 then
		specCache.hunter_marksmanship.talents:GetTalents()
		FillSpellData_Marksmanship()
		Character:LoadFromSpecializationCache(specCache.hunter_marksmanship)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()
		local targetData = TRB.Data.snapshotData.targetData

		TRB.Functions.RefreshLookupData = RefreshLookupData_Marksmanship
		Bar:UpdateSanityCheckValues(specCache.hunter_marksmanship.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#aimedShot"] = spells.aimedShot.icon
		lookup["#arcaneShot"] = spells.arcaneShot.icon
		lookup["#explosiveShot"] = spells.explosiveShot.icon
		lookup["#killShot"] = spells.killShot.icon
		lookup["#multiShot"] = spells.multiShot.icon
		lookup["#rapidFire"] = spells.rapidFire.icon
		lookup["#revivePet"] = spells.revivePet.icon
		lookup["#scareBeast"] = spells.scareBeast.icon
		lookup["#steadyShot"] = spells.steadyShot.icon
		lookup["#trueshot"] = spells.trueshot.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		-- Ensure resource snapshots are initialized before bar construction.
		TRB.Functions.Class:EventRegistration()

		if TRB.Data.barConstructedForSpec ~= "hunter_marksmanship" then
			talents = specCache.hunter_marksmanship.talents
			TRB.Data.barConstructedForSpec = "hunter_marksmanship"
			ConstructResourceBar(specCache.hunter_marksmanship.settings)
		end
	elseif TRB.Data.character.specId == 3 then
		specCache.hunter_survival.talents:GetTalents()
		FillSpellData_Survival()
		Character:LoadFromSpecializationCache(specCache.hunter_survival)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()
		local targetData = TRB.Data.snapshotData.targetData
		
		TRB.Functions.RefreshLookupData = RefreshLookupData_Survival
		Bar:UpdateSanityCheckValues(specCache.hunter_survival.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#killCommand"] = spells.killCommand.icon
		lookup["#raptorStrike"] = spells.raptorStrike.icon
		lookup["#revivePet"] = spells.revivePet.icon
		lookup["#scareBeast"] = spells.scareBeast.icon
		lookup["#takedown"] = spells.takedown.icon
		lookup["#tipOfTheSpear"] = spells.tipOfTheSpear.icon
		lookup["#wingClip"] = spells.wingClip.icon
		lookup["#wildfireBomb"] = spells.wildfireBomb.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		-- Ensure resource snapshots are initialized before bar construction.
		TRB.Functions.Class:EventRegistration()
		spellEventFrame:RegisterEvent("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED")

		if TRB.Data.barConstructedForSpec ~= "hunter_survival" then
			talents = specCache.hunter_survival.talents
			TRB.Data.barConstructedForSpec = "hunter_survival"
			ConstructResourceBar(specCache.hunter_survival.settings)
		end
	else
		TRB.Data.barConstructedForSpec = nil
	end

	if TRB.Data.barConstructedForSpec ~= nil then
		TRB.Functions.Aura:ClearAuraInstanceIds()
	end
	
	TRB.Functions.Class:EventRegistration()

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
	classId = 3,
	specCache = specCache,
	FillSpecializationCache = FillSpecializationCache,
	SwitchSpec = SwitchSpec,
	ConstructResourceBar = ConstructResourceBar,
	fillSpellData = { FillSpellData_BeastMastery, FillSpellData_Marksmanship, FillSpellData_Survival },
})

function TRB.Functions.Class:CheckCharacter()
	local specId = TRB.Flavor.GetSpecializationIndex()
	if specId ~= TRB.Data.character.specId then
		SwitchSpec()
	end
	Character:CheckCharacter()
	TRB.Data.character.className = "hunter"
	TRB.Data.character.maxResource = UnitPowerMax("player", Enum.PowerType.Focus, true)
	TRB.Data.character.maxResourceUnmodified = UnitPowerMax("player", Enum.PowerType.Focus, false)

	if TRB.Data.character.specId == 1 then
		TRB.Data.character.specName = "beastMastery"
		TRB.Data.character.compositeKey = "hunter_beastMastery"
	elseif TRB.Data.character.specId == 2 then
		TRB.Data.character.specName = "marksmanship"
		TRB.Data.character.compositeKey = "hunter_marksmanship"
	elseif TRB.Data.character.specId == 3 then
		TRB.Data.character.specName = "survival"
		TRB.Data.character.compositeKey = "hunter_survival"

		-- Tip of the Spear: talent-gated secondary resource
		local maxComboPoints = GetSurvivalTipOfTheSpearMaxStacks()
		local barGroups = TRB.Frames.barGroups
		local sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey] and TRB.Data.specCache[TRB.Data.character.compositeKey].settings
		local maxComboPointsChanged = maxComboPoints ~= TRB.Data.character.maxResource2

		if maxComboPointsChanged then
			TRB.Data.character.maxResource2 = maxComboPoints
			TRB.Functions.BarVisibility:MarkDirty()
		end

		if barGroups and barGroups.secondary and sharedSettings then
			barGroups.secondary.lastRebuildNodeCount = maxComboPoints
			if maxComboPoints > 0 then
				barGroups.secondary:SetMaxNodes(maxComboPoints)
				Bar:ApplySecondaryBarGroupLayout(sharedSettings, barGroups, maxComboPoints)
				barGroups.secondary:Show()
				barGroups.secondary:ShowNodes(maxComboPoints)
				if maxComboPointsChanged then
					Bar:ApplyBarGroupsAppearance(sharedSettings, barGroups)
				end
			else
				barGroups.secondary:Hide()
			end
		end
	end
end

function TRB.Functions.Class:EventRegistration()
	if TRB.Data.character.specId == 1 and TRB.Data.settings.core.enabled.hunter.beastMastery == true then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Focus
		TRB.Data.resourceFactor = 1
	elseif TRB.Data.character.specId == 2 and TRB.Data.settings.core.enabled.hunter.marksmanship == true then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Focus
		TRB.Data.resourceFactor = 1
	elseif TRB.Data.character.specId == 3 and TRB.Data.settings.core.enabled.hunter.survival == true then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Focus
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = "SPELL"
		local spellsData = TRB.Data.spellsData
		if spellsData and spellsData.spells then
			local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
			TRB.Data.resource2Id = spells.tipOfTheSpear.id
		end
		TRB.Data.resource2Factor = 1
	else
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

		-- Only Survival (3) uses the secondary (Tip of the Spear) bar, and only if talented
		local hasSecondary = TRB.Data.character.specId == 3 and (TRB.Data.character.maxResource2 or 0) > 0

		local entries = TRB.Functions.BarVisibility:BeginEntries()
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.primary, sharedSettings and sharedSettings.displayBar.primary, true, 1, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.secondary, sharedSettings and sharedSettings.displayBar.secondary, hasSecondary, TRB.Data.character.maxResource2, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.health, sharedSettings and sharedSettings.displayBar.health, true, 1, nil)
		TRB.Functions.BarVisibility:AppendPetEntries(entries, barGroups, sharedSettings)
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
	if snapshotData and snapshotData.attributes then
		snapshotData.attributes.raptorStrikeOverride = false
	end
end

local specValidVars
do
	local castingFn = function()
		local c = TRB.Data.snapshotData.casting
		return c.resourceRaw ~= nil and c.resourceRaw ~= 0
	end
	local common = {
		["$resource"] = false, ["$focus"] = false,
		["$resourceMax"] = true, ["$focusMax"] = true,
		["$casting"] = castingFn,
		["$health"] = true, ["$healthMax"] = true, ["$healthPercent"] = true,
		["$absorb"] = true, ["$incomingHeal"] = true, ["$healAbsorb"] = true,
	}
	-- Beast Mastery
	local bm = {}
	for k, v in pairs(common) do bm[k] = v end
	bm["$beastCleaveTime"] = function()
		local spells = TRB.Data.spellsData.spells
		return TRB.Data.snapshotData.snapshots[spells.beastCleave.id].buff.isActive
	end
	bm["$bestialWrathTime"] = function()
		local spells = TRB.Data.spellsData.spells
		return TRB.Data.snapshotData.snapshots[spells.bestialWrath.id].buff.isActive
	end
	-- Marksmanship
	local mm = {}
	for k, v in pairs(common) do mm[k] = v end
	mm["$trueshotTime"] = function()
		local spells = TRB.Data.spellsData.spells
		return TRB.Data.snapshotData.snapshots[spells.trueshot.id].buff.isActive
	end
	mm["$doubleTapTime"] = function()
		local spells = TRB.Data.spellsData.spells
		return TRB.Data.snapshotData.snapshots[spells.doubleTap.id].buff.isActive
	end
	-- Survival
	local sv = {}
	for k, v in pairs(common) do sv[k] = v end
	sv["$takedownTime"] = function()
		local spells = TRB.Data.spellsData.spells
		return TRB.Data.snapshotData.snapshots[spells.takedown.id].buff.isActive
	end
	sv["$totsTime"] = function()
		local spells = TRB.Data.spellsData.spells
		return TRB.Data.snapshotData.snapshots[spells.tipOfTheSpear.id].buff.isActive
	end
	sv["$tipOfTheSpear"] = true
	sv["$comboPoints"] = true
	sv["$tipOfTheSpearMax"] = true
	sv["$comboPointsMax"] = true

	specValidVars = { [1] = bm, [2] = mm, [3] = sv }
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
	elseif normalizedRelativeFrame == "HealthBar" then
		if barGroups and barGroups.health then
			local healthNode = barGroups.health:GetNode(1)
			if healthNode then
				local isVisible = barGroups.health.isVisible and healthNode.isVisible
				return healthNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	end

	local comboPointIndex = TRB.Functions.BarText:MatchAnchorKey(normalizedRelativeFrame, "^ComboPoint(%d+)$")
	if comboPointIndex ~= nil then
		local index = tonumber(comboPointIndex)
		if index ~= nil and barGroups and barGroups.secondary then
			local secondaryNode = barGroups.secondary:GetNode(index)
			if secondaryNode then
				local isVisible = barGroups.secondary.isVisible and secondaryNode.isVisible
				return secondaryNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	end

	return nil, true, false
end

---Returns true when any spec-specific buff timer is actively counting down.
---BM: Beast Cleave, Bestial Wrath; MM: Trueshot; SV: Takedown, Tip of the Spear.
---@return boolean
function TRB.Functions.Class:HasActiveTimers()
	local snapshotData = TRB.Data.snapshotData
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
	if not snapshotData or not spells then return false end
	local snapshots = snapshotData.snapshots
	local specId = TRB.Data.character.specId
	if specId == 1 then -- Beast Mastery
		if (spells.beastCleave and snapshots[spells.beastCleave.id] and snapshots[spells.beastCleave.id].buff and snapshots[spells.beastCleave.id].buff.isActive)
			or (spells.bestialWrath and snapshots[spells.bestialWrath.id] and snapshots[spells.bestialWrath.id].buff and snapshots[spells.bestialWrath.id].buff.isActive) then
			return true
		end
	elseif specId == 2 then -- Marksmanship
		if (spells.trueshot and snapshots[spells.trueshot.id] and snapshots[spells.trueshot.id].buff and snapshots[spells.trueshot.id].buff.isActive)
			or (spells.doubleTap and snapshots[spells.doubleTap.id] and snapshots[spells.doubleTap.id].buff and snapshots[spells.doubleTap.id].buff.isActive) then
			return true
		end
	elseif specId == 3 then -- Survival
		if (spells.takedown and snapshots[spells.takedown.id] and snapshots[spells.takedown.id].buff and snapshots[spells.takedown.id].buff.isActive)
			or (spells.tipOfTheSpear and snapshots[spells.tipOfTheSpear.id] and snapshots[spells.tipOfTheSpear.id].buff and snapshots[spells.tipOfTheSpear.id].buff.isActive) then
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
	if TRB.Data.character.specId ~= 1 and TRB.Data.character.specId ~= 2 and TRB.Data.character.specId ~= 3 then
		Bar:HideResourceBar(true)
		return
	end

	UpdateResourceBar()
end
