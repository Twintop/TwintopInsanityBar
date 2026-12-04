local _, TRB = ...
if TRB.Data.character.classId ~= 6 then --Only do this if we're on an Death Knight!
	return
end

local L = TRB.Localization
TRB.Functions.Class = TRB.Functions.Class or {}
local lookupChanged = TRB.Functions.BarText.LookupChanged
local Threshold = TRB.Functions.Threshold
local Bar = TRB.Functions.Bar
local nodeKeys = Bar.nodeKeys
local RUNE_TIME_KEYS = { "$rune1Time", "$rune2Time", "$rune3Time", "$rune4Time", "$rune5Time", "$rune6Time" }
local RUNE_READY_KEYS = { "$rune1Ready", "$rune2Ready", "$rune3Ready", "$rune4Ready", "$rune5Ready", "$rune6Ready" }
local Color = TRB.Functions.Color
local Character = TRB.Functions.Character
-- Inside the 20Hz tick these reuse player/pet curve results until the next power or health event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent

local targetsTimerFrame = TRB.Frames.targetsTimerFrame

local spellEventFrame = CreateFrame("Frame")

local talents --[[@as TRB.Classes.Talents]]

local thresholdBar = TRB.Classes.ThresholdBar:New()
local thresholdState = TRB.Classes.ThresholdState:New()
local thresholdData = TRB.Classes.ThresholdData:New()

-- Built-in indicators by the talent they can't be met without, for every specialization.
local indicatorGates = {
	vampiricStrike = "vampiricStrike",
}

-- Per-tick scratch tables, reused so the color resolution path allocates nothing.
local scratch = {
	gateState1 = Color:NewIndicatorGateState(),
	-- Consumed within the call that fills it.
	barGradients1 = {},
	runicPowerBarColors1 = {},
	barColorMap1 = {},
	runeBarColors1 = {},
	runeBarColors2 = {},
	runeGradientResults1 = {},
	runeGradientResults2 = {},
	coagulatingBloodColors1 = {},
	boneShieldIndicated1 = {},
	conditionMap1 = {},
	runicPowerBarCurves1 = {},
	runeReadyCurves1 = {},
	runeRegenCurves1 = {},
	coagulatingBloodCurves1 = {},
	boneShieldCurves1 = {},
	boneShieldColors1 = {},
}

-- Bone Shield's default colors, fetched once since the defaults never change.
local boneShieldDefaultColors = nil

-- Max currently applied to the Coagulating Blood node. Its min/max can be tainted by the secret stack
-- count, so the applied scale is tracked here instead of read back off the frame.
local coagulatingBloodAppliedMax = nil

-- 12.2 refuses a bar the secret stack count of Bone Shield and of Coagulating Blood, so both bars are hidden there. The
-- reads and the drawing stay for a later build that allows the count.
local secretCountBarsHidden = TRB.Classes.BarNode.refusesSecretCounts

Global_TwintopResourceBar = {}

---@type table<string, TRB.Classes.SpecCache>
local specCache = {
	deathknight_blood = TRB.Classes.SpecCache:New(),
	deathknight_frost = TRB.Classes.SpecCache:New(),
	deathknight_unholy = TRB.Classes.SpecCache:New()
}
TRB.Data.specCache = specCache

local function CalculateRunicPowerGain(runicPower)
	local modifier = 1.0
	return runicPower * modifier
end

local function CreateRune()
	local rune = {
		startTime = 0,
		duration = 0,
		ready = false,
		remaining = 0,
		percentage = 1
	}
	return rune
end

---@return boolean read # False when a refresh had to bail out on a secret
local function UpdateRune(runeIndex, refresh)
	local rune = TRB.Data.character.runes[runeIndex]

	if refresh == true then
		local startTime, duration, ready = GetRuneCooldown(runeIndex)

		-- Sometimes these values come back as secrets when they shouldn't be -- bail out and try again next frame to prevent Lua errors
		if issecretvalue(startTime) or issecretvalue(duration) or issecretvalue(ready) then
			return false
		end

		rune.startTime = startTime or 0
		rune.duration = duration or 0
		rune.ready = ready or rune.startTime == 0

		if rune.ready then
			rune.remaining = 0
			rune.percentage = 1
		else
			local currentTime = GetTime()
			rune.remaining = (rune.startTime + rune.duration) - currentTime
			rune.percentage = 1 - (rune.remaining / rune.duration)
		end
	else
		if not rune.ready then
			local currentTime = GetTime()
			rune.remaining = (rune.startTime + rune.duration) - currentTime
			if rune.remaining <= 0 then
				rune.remaining = 0
				rune.ready = true
				rune.percentage = 1
			else
				rune.percentage = 1 - (rune.remaining / rune.duration)
			end
		end
	end
	return true
end

-- A spent or recharged rune fires RUNE_POWER_UPDATE, so with every rune ready and no event since, the reads would match.
local runesDirty = true
local runeEventFrame = CreateFrame("Frame")
runeEventFrame:RegisterEvent("RUNE_POWER_UPDATE")
runeEventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
runeEventFrame:SetScript("OnEvent", function()
	runesDirty = true
end)

local function FillSpecializationCache()
	-- Blood
	specCache.deathknight_blood.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		},
	}

	specCache.deathknight_blood.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 1,
		maxResource = 100,
		runes = {
			[1] = CreateRune(),
			[2] = CreateRune(),
			[3] = CreateRune(),
			[4] = CreateRune(),
			[5] = CreateRune(),
			[6] = CreateRune(),
		}
	}
	
	---@type TRB.Classes.Mainline.DeathKnight.BloodSpells
	specCache.deathknight_blood.spellsData.spells = TRB.Classes.Mainline.DeathKnight.BloodSpells:New()
	local bloodSpells = specCache.deathknight_blood.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	---@type TRB.Classes.Snapshot
	specCache.deathknight_blood.snapshotData.snapshots[bloodSpells.raiseAlly.id] = TRB.Classes.Snapshot:New(bloodSpells.raiseAlly)

	specCache.deathknight_blood.barTextVariables = {
		icons = {},
		values = {}
	}

	-- Frost
	specCache.deathknight_frost.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		}
	}

	specCache.deathknight_frost.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 2,
		maxResource = 100,
		runes = {
			[1] = CreateRune(),
			[2] = CreateRune(),
			[3] = CreateRune(),
			[4] = CreateRune(),
			[5] = CreateRune(),
			[6] = CreateRune(),
		}
	}
	
	---@type TRB.Classes.Mainline.DeathKnight.FrostSpells
	specCache.deathknight_frost.spellsData.spells = TRB.Classes.Mainline.DeathKnight.FrostSpells:New()
	local spells = specCache.deathknight_frost.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.FrostSpells]]
	---@type TRB.Classes.Snapshot
	specCache.deathknight_frost.snapshotData.snapshots[spells.breathOfSindragosa.id] = TRB.Classes.Snapshot:New(spells.breathOfSindragosa)


	specCache.deathknight_frost.barTextVariables = {
		icons = {},
		values = {}
	}

	-- Unholy
	specCache.deathknight_unholy.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		},
	}

	specCache.deathknight_unholy.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 3,
		maxResource = 100,
		runes = {
			[1] = CreateRune(),
			[2] = CreateRune(),
			[3] = CreateRune(),
			[4] = CreateRune(),
			[5] = CreateRune(),
			[6] = CreateRune(),
		}
	}
	
	---@type TRB.Classes.Mainline.DeathKnight.UnholySpells
	specCache.deathknight_unholy.spellsData.spells = TRB.Classes.Mainline.DeathKnight.UnholySpells:New()

	local unholySpells = specCache.deathknight_unholy.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.UnholySpells]]
	---@type TRB.Classes.Snapshot
	specCache.deathknight_unholy.snapshotData.snapshots[unholySpells.runicCorruption.id] = TRB.Classes.Snapshot:New(unholySpells.runicCorruption)
	---@type TRB.Classes.Snapshot
	specCache.deathknight_unholy.snapshotData.snapshots[unholySpells.raiseAlly.id] = TRB.Classes.Snapshot:New(unholySpells.raiseAlly)
	---@type TRB.Classes.Snapshot
	specCache.deathknight_unholy.snapshotData.snapshots[unholySpells.zombify.id] = TRB.Classes.Snapshot:New(unholySpells.zombify)

	specCache.deathknight_unholy.barTextVariables = {
		icons = {},
		values = {}
	}
end

spellEventFrame:SetScript("OnEvent", function(self, event, spellId)
	if event == "SPELL_UPDATE_USES" and TRB.Data.character.specId == 1 then
		local spellsData = TRB.Data.spellsData
		if spellsData and spellsData.spells then
			local spells = spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
			if spells.marrowrend and spellId == spells.marrowrend.id then
				local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
				snapshotData.attributes.boneShieldStacks = C_Spell.GetSpellCastCount(spells.marrowrend.id) or 0
				-- The count can be secret, so it can't be compared to the last one.
				TRB.Data.lookupDirty = true
			end
		end
	elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
		if issecretvalue(spellId) then return end
		local spellsData = TRB.Data.spellsData
		if spellsData and spellsData.spells then
			local spells = spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells|TRB.Classes.Mainline.DeathKnight.UnholySpells]]
			if spells.vampiricStrike and spellId == spells.vampiricStrike.id then
				-- A plain attribute, not a snapshot: the proc has no aura, and RefreshAllBuffs would
				-- clear a custom buff that has no endTime on the next UNIT_AURA.
				local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
				snapshotData.attributes.vampiricStrikeActive = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
				TRB.Data.lookupDirty = true
			end
		end
	end
end)

local function Setup_Blood()
	Character:FillSpecializationCacheSettings("deathknight", "blood")
	
	-- Only destroy and recreate bar groups when switching to this spec
	-- (guards against redundant delayed SwitchSpec calls that would orphan initialized bars)
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "deathknight_blood" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.DeathKnight.BarGroupsFactory:CreateForSpec(1, UIParent)
	end
end

local function FillSpellData_Blood()
	Setup_Blood()
	specCache.deathknight_blood.spellsData:FillSpellData()
	local spells = specCache.deathknight_blood.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]

	TRB.Classes.Mainline.DeathKnight.BloodSpells.FillBarTextVariables(specCache.deathknight_blood)
end

local function Setup_Frost()
	Character:FillSpecializationCacheSettings("deathknight", "frost")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "deathknight_frost" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.DeathKnight.BarGroupsFactory:CreateForSpec(2, UIParent)
	end
end

local function FillSpellData_Frost()
	Setup_Frost()
	specCache.deathknight_frost.spellsData:FillSpellData()
	local spells = specCache.deathknight_frost.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.FrostSpells]]

	TRB.Classes.Mainline.DeathKnight.FrostSpells.FillBarTextVariables(specCache.deathknight_frost)
end

local function Setup_Unholy()
	Character:FillSpecializationCacheSettings("deathknight", "unholy")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "deathknight_unholy" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.DeathKnight.BarGroupsFactory:CreateForSpec(3, UIParent)
	end
end

local function FillSpellData_Unholy()
	Setup_Unholy()
	specCache.deathknight_unholy.spellsData:FillSpellData()
	local spells = specCache.deathknight_unholy.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.UnholySpells]]

	TRB.Classes.Mainline.DeathKnight.UnholySpells.FillBarTextVariables(specCache.deathknight_unholy)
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
	
	if TRB.Data.character.specId == 1 then -- Blood
		targetData:UpdateTrackedSpells(currentTime)
	elseif TRB.Data.character.specId == 2 then -- Frost
		targetData:UpdateTrackedSpells(currentTime)
	elseif TRB.Data.character.specId == 3 then -- Unholy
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

	-- Construct thresholds on the BarNode (new system)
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

	-- Death Knight always uses the secondary bar for runes (always 6)
	-- Set up structure, but let HideResourceBar() determine visibility
	if barGroups and barGroups.secondary then
		local maxRunes = TRB.Data.character.maxResource2 or 6
		barGroups.secondary:SetNodeCount(maxRunes)
		for x = 1, maxRunes do
			local runeNode = barGroups.secondary:GetNode(x)
			if runeNode then
				runeNode:SetMinMax(0, 1)
			end
		end
	end

	-- Bone Shield bar (Blood only) - uses stepped min/max via BarTypeRegistry
	if barGroups and barGroups.boneShield and TRB.Data.character.specId == 1 then
		local maxBoneShield = TRB.Data.character.maxBoneShield or 10
		barGroups.boneShield:SetNodeCount(maxBoneShield)
	end

	-- Coagulating Blood bar (Blood only). The node is freshly built, so drop the applied scale and
	-- let the next update reapply it.
	if barGroups and barGroups.coagulatingBlood and TRB.Data.character.specId == 1 then
		coagulatingBloodAppliedMax = nil
	end

	TRB.Functions.Class:CheckCharacter()
	-- Make sure bar visibility and bar text are updated immediately.
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

local function RefreshLookupData_Blood()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local specSettings = TRB.Data.settings.deathknight.blood
	local sharedSettings = TRB.Data.specCache["deathknight_blood"].settings

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core runic power ($runicPower, $resource, $runicPowerMax, $resourceMax)
	if not activeVars or activeVars["$runicPower"] or activeVars["$resource"]
		or activeVars["$runicPowerMax"] or activeVars["$resourceMax"] then
		local normalizedRunicPower = snapshotData.attributes.resourceModified
		local currentRunicPowerColor = Color:GetResolvedTextColor("current", TRB.Data.settings.deathknight.blood.colors.text.current.color)

		lookupLogic["$runicPower"] = normalizedRunicPower
		lookupLogic["$resource"] = normalizedRunicPower
		lookupLogic["$runicPowerMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource

		local resourceAbbrevFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$runicPower", resourceAbbrevFormatted, currentRunicPowerColor) then
			local rp
			if sharedSettings.colors.text.overcap and sharedSettings.colors.text.overcap.enabled and TRB.Data.character.inCombat then
				local overcapTextCurve = Color:BuildOvercapTextCurve(specSettings, currentRunicPowerColor, "overcap", sharedSettings.colors.text.overcap.color)
				local textColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapTextCurve)
				rp = textColorResult:WrapTextInColorCode(resourceAbbrevFormatted)
			else
				rp = Color:WrapText(currentRunicPowerColor, resourceAbbrevFormatted)
			end
			lookup["$runicPower"] = rp
			lookup["$resource"] = rp
		end
		if lookupChanged(prevState, "$runicPowerMax", TRB.Data.character.maxResource, currentRunicPowerColor) then
			local rpMax = Color:WrapText(currentRunicPowerColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResource))
			lookup["$runicPowerMax"] = rpMax
			lookup["$resourceMax"] = rpMax
		end
	end

	-- Block B: Runes ($rune1Time-$rune6Time, $rune1Ready-$rune6Ready, $runesReadyCount)
	if not activeVars or activeVars["$rune1Time"] or activeVars["$rune2Time"] or activeVars["$rune3Time"]
		or activeVars["$rune4Time"] or activeVars["$rune5Time"] or activeVars["$rune6Time"]
		or activeVars["$rune1Ready"] or activeVars["$rune2Ready"] or activeVars["$rune3Ready"]
		or activeVars["$rune4Ready"] or activeVars["$rune5Ready"] or activeVars["$rune6Ready"]
		or activeVars["$runesReadyCount"] then
		local runes = TRB.Data.character.runes
		for i = 1, 6 do
			local rawTime = runes[i].remaining
			local timeKey = RUNE_TIME_KEYS[i]
			lookupLogic[timeKey] = rawTime
			if lookupChanged(prevState, timeKey, rawTime) then
				lookup[timeKey] = TRB.Functions.BarText:TimerPrecision(rawTime)
			end
			local readyKey = RUNE_READY_KEYS[i]
			lookupLogic[readyKey] = runes[i].ready
			lookup[readyKey] = ""
		end
		local _runesReadyCount = (runes[1].ready and 1 or 0) + (runes[2].ready and 1 or 0) + (runes[3].ready and 1 or 0) + (runes[4].ready and 1 or 0) + (runes[5].ready and 1 or 0) + (runes[6].ready and 1 or 0)
		lookupLogic["$runesReadyCount"] = _runesReadyCount
		if lookupChanged(prevState, "$runesReadyCount", _runesReadyCount) then
			lookup["$runesReadyCount"] = tostring(_runesReadyCount)
		end
	end

	-- Block C: Bone Shield ($boneShieldStacks, $boneShieldStacksMax)
	if not activeVars or activeVars["$boneShieldStacks"] or activeVars["$boneShieldStacksMax"] then
		local boneShieldStacks = snapshotData.attributes.boneShieldStacks or 0
		local maxBoneShield = TRB.Data.character.maxBoneShield or 10
		lookupLogic["$boneShieldStacks"] = boneShieldStacks
		lookupLogic["$boneShieldStacksMax"] = maxBoneShield
		if lookupChanged(prevState, "$boneShieldStacks", boneShieldStacks, nil, true) then
			lookup["$boneShieldStacks"] = string.format("%s", boneShieldStacks)
		end
		if lookupChanged(prevState, "$boneShieldStacksMax", maxBoneShield) then
			lookup["$boneShieldStacksMax"] = tostring(maxBoneShield)
		end
	end

	-- Block D: Coagulating Blood ($coagulatingBloodStacks, $coagulatingBloodStacksMax)
	if not activeVars or activeVars["$coagulatingBloodStacks"] or activeVars["$coagulatingBloodStacksMax"] then
		local attributes = snapshotData.attributes
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
		local _coagulatingBloodStacksMax = Bar:GetCustomBarMaxValue(specSettings.bars and specSettings.bars.coagulatingBlood, spells.coagulatingBlood.maxStacks)

		lookupLogic["$coagulatingBloodStacksMax"] = _coagulatingBloodStacksMax

		-- A buff that is down is a known zero; one nothing in the Cooldown Manager holds is unknown.
		-- Memoized on the rendered string, since both are nil underneath.
		local stacksDisplay
		if not attributes.coagulatingBloodTracked then
			stacksDisplay = TRB.Functions.BarText:UnknownValue("0")
		elseif attributes.coagulatingBloodStacks ~= nil then
			stacksDisplay = string.format("%s", attributes.coagulatingBloodStacks)
		else
			stacksDisplay = "0"
		end

		if lookupChanged(prevState, "$coagulatingBloodStacks", stacksDisplay) then
			lookup["$coagulatingBloodStacks"] = stacksDisplay
		end
		if lookupChanged(prevState, "$coagulatingBloodStacksMax", _coagulatingBloodStacksMax) then
			lookup["$coagulatingBloodStacksMax"] = tostring(_coagulatingBloodStacksMax)
		end
	end

	-- Block E: Bone Shield time ($boneShieldTime)
	if not activeVars or activeVars["$boneShieldTime"] then
		local attributes = snapshotData.attributes
		local _boneShieldActive = attributes.boneShieldActive == true
		local _boneShieldTime = attributes.boneShieldRemaining
		local _boneShieldTimeText = attributes.boneShieldRemainingText

		lookupLogic["$boneShieldTime"] = _boneShieldActive and (_boneShieldTime ~= nil or _boneShieldTimeText ~= nil)

		local timeDisplay
		if not attributes.boneShieldTracked then
			timeDisplay = TRB.Functions.BarText:UnknownTimerValue()
		elseif not _boneShieldActive then
			timeDisplay = TRB.Functions.BarText:ZeroTimerText()
		elseif _boneShieldTime ~= nil then
			timeDisplay = TRB.Functions.BarText:TimerPrecision(_boneShieldTime)
		elseif _boneShieldTimeText ~= nil then
			timeDisplay = _boneShieldTimeText
		else
			timeDisplay = TRB.Functions.BarText:UnknownTimerValue()
		end

		if lookupChanged(prevState, "$boneShieldTime", timeDisplay) then
			lookup["$boneShieldTime"] = timeDisplay
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Frost()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local specSettings = TRB.Data.settings.deathknight.frost
	local sharedSettings = TRB.Data.specCache["deathknight_frost"].settings

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core runic power ($runicPower, $resource, $runicPowerMax, $resourceMax)
	if not activeVars or activeVars["$runicPower"] or activeVars["$resource"]
		or activeVars["$runicPowerMax"] or activeVars["$resourceMax"] then
		local normalizedRunicPower = snapshotData.attributes.resourceModified
		local currentRunicPowerColor = Color:GetResolvedTextColor("current", TRB.Data.settings.deathknight.frost.colors.text.current.color)

		lookupLogic["$runicPower"] = normalizedRunicPower
		lookupLogic["$resource"] = normalizedRunicPower
		lookupLogic["$runicPowerMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource

		local resourceAbbrevFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$runicPower", resourceAbbrevFormatted, currentRunicPowerColor) then
			local rp
			if sharedSettings.colors.text.overcap and sharedSettings.colors.text.overcap.enabled and TRB.Data.character.inCombat then
				local overcapTextCurve = Color:BuildOvercapTextCurve(specSettings, currentRunicPowerColor, "overcap", sharedSettings.colors.text.overcap.color)
				local textColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapTextCurve)
				rp = textColorResult:WrapTextInColorCode(resourceAbbrevFormatted)
			else
				rp = Color:WrapText(currentRunicPowerColor, resourceAbbrevFormatted)
			end
			lookup["$runicPower"] = rp
			lookup["$resource"] = rp
		end
		if lookupChanged(prevState, "$runicPowerMax", TRB.Data.character.maxResource, currentRunicPowerColor) then
			local rpMax = Color:WrapText(currentRunicPowerColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResource))
			lookup["$runicPowerMax"] = rpMax
			lookup["$resourceMax"] = rpMax
		end
	end

	-- Block B: Runes ($rune1Time-$rune6Time, $rune1Ready-$rune6Ready, $runesReadyCount)
	if not activeVars or activeVars["$rune1Time"] or activeVars["$rune2Time"] or activeVars["$rune3Time"]
		or activeVars["$rune4Time"] or activeVars["$rune5Time"] or activeVars["$rune6Time"]
		or activeVars["$rune1Ready"] or activeVars["$rune2Ready"] or activeVars["$rune3Ready"]
		or activeVars["$rune4Ready"] or activeVars["$rune5Ready"] or activeVars["$rune6Ready"]
		or activeVars["$runesReadyCount"] then
		local runes = TRB.Data.character.runes
		for i = 1, 6 do
			local rawTime = runes[i].remaining
			local timeKey = RUNE_TIME_KEYS[i]
			lookupLogic[timeKey] = rawTime
			if lookupChanged(prevState, timeKey, rawTime) then
				lookup[timeKey] = TRB.Functions.BarText:TimerPrecision(rawTime)
			end
			local readyKey = RUNE_READY_KEYS[i]
			lookupLogic[readyKey] = runes[i].ready
			lookup[readyKey] = ""
		end
		local _runesReadyCount = (runes[1].ready and 1 or 0) + (runes[2].ready and 1 or 0) + (runes[3].ready and 1 or 0) + (runes[4].ready and 1 or 0) + (runes[5].ready and 1 or 0) + (runes[6].ready and 1 or 0)
		lookupLogic["$runesReadyCount"] = _runesReadyCount
		if lookupChanged(prevState, "$runesReadyCount", _runesReadyCount) then
			lookup["$runesReadyCount"] = tostring(_runesReadyCount)
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Unholy()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local specSettings = TRB.Data.settings.deathknight.unholy
	local sharedSettings = TRB.Data.specCache["deathknight_unholy"].settings

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core runic power ($runicPower, $resource, $runicPowerMax, $resourceMax)
	if not activeVars or activeVars["$runicPower"] or activeVars["$resource"]
		or activeVars["$runicPowerMax"] or activeVars["$resourceMax"] then
		local normalizedRunicPower = snapshotData.attributes.resourceModified
		local currentRunicPowerColor = Color:GetResolvedTextColor("current", TRB.Data.settings.deathknight.unholy.colors.text.current.color)

		lookupLogic["$runicPower"] = normalizedRunicPower
		lookupLogic["$resource"] = normalizedRunicPower
		lookupLogic["$runicPowerMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource

		local resourceAbbrevFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$runicPower", resourceAbbrevFormatted, currentRunicPowerColor) then
			local rp
			if sharedSettings.colors.text.overcap and sharedSettings.colors.text.overcap.enabled and TRB.Data.character.inCombat then
				local overcapTextCurve = Color:BuildOvercapTextCurve(specSettings, currentRunicPowerColor, "overcap", sharedSettings.colors.text.overcap.color)
				local textColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapTextCurve)
				rp = textColorResult:WrapTextInColorCode(resourceAbbrevFormatted)
			else
				rp = Color:WrapText(currentRunicPowerColor, resourceAbbrevFormatted)
			end
			lookup["$runicPower"] = rp
			lookup["$resource"] = rp
		end
		if lookupChanged(prevState, "$runicPowerMax", TRB.Data.character.maxResource, currentRunicPowerColor) then
			local rpMax = Color:WrapText(currentRunicPowerColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResource))
			lookup["$runicPowerMax"] = rpMax
			lookup["$resourceMax"] = rpMax
		end
	end

	-- Block B: Runes ($rune1Time-$rune6Time, $rune1Ready-$rune6Ready, $runesReadyCount)
	if not activeVars or activeVars["$rune1Time"] or activeVars["$rune2Time"] or activeVars["$rune3Time"]
		or activeVars["$rune4Time"] or activeVars["$rune5Time"] or activeVars["$rune6Time"]
		or activeVars["$rune1Ready"] or activeVars["$rune2Ready"] or activeVars["$rune3Ready"]
		or activeVars["$rune4Ready"] or activeVars["$rune5Ready"] or activeVars["$rune6Ready"]
		or activeVars["$runesReadyCount"] then
		local runes = TRB.Data.character.runes
		for i = 1, 6 do
			local rawTime = runes[i].remaining
			local timeKey = RUNE_TIME_KEYS[i]
			lookupLogic[timeKey] = rawTime
			if lookupChanged(prevState, timeKey, rawTime) then
				lookup[timeKey] = TRB.Functions.BarText:TimerPrecision(rawTime)
			end
			local readyKey = RUNE_READY_KEYS[i]
			lookupLogic[readyKey] = runes[i].ready
			lookup[readyKey] = ""
		end
		local _runesReadyCount = (runes[1].ready and 1 or 0) + (runes[2].ready and 1 or 0) + (runes[3].ready and 1 or 0) + (runes[4].ready and 1 or 0) + (runes[5].ready and 1 or 0) + (runes[6].ready and 1 or 0)
		lookupLogic["$runesReadyCount"] = _runesReadyCount
		if lookupChanged(prevState, "$runesReadyCount", _runesReadyCount) then
			lookup["$runesReadyCount"] = tostring(_runesReadyCount)
		end
	end

	-- Block C: Runic Corruption ($runicCorruptionTime)
	if not activeVars or activeVars["$runicCorruptionTime"] then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.UnholySpells]]
		local snapshot = snapshotData.snapshots[spells.runicCorruption.id]
		local buff = snapshot and snapshot.buff
		local properties = buff and buff.customProperties
		local _runicCorruptionActive = buff ~= nil and buff.isActive == true
		local _runicCorruptionTime = properties and properties.remaining
		local _runicCorruptionTimeText = properties and properties.remainingText

		-- Secret when the Cooldown Manager has it and missing entirely when it does not, so logic
		-- never learns more than whether there is a value at all.
		lookupLogic["$runicCorruptionTime"] = _runicCorruptionActive and (_runicCorruptionTime ~= nil or _runicCorruptionTimeText ~= nil)

		local timeDisplay
		if not snapshotData.attributes.runicCorruptionTracked then
			timeDisplay = TRB.Functions.BarText:UnknownTimerValue()
		elseif not _runicCorruptionActive then
			timeDisplay = TRB.Functions.BarText:ZeroTimerText()
		elseif _runicCorruptionTime ~= nil then
			timeDisplay = TRB.Functions.BarText:TimerPrecision(_runicCorruptionTime)
		elseif _runicCorruptionTimeText ~= nil then
			-- Already formatted for us, and to the viewer's precision rather than ours.
			timeDisplay = _runicCorruptionTimeText
		else
			timeDisplay = TRB.Functions.BarText:UnknownTimerValue()
		end

		if lookupChanged(prevState, "$runicCorruptionTime", timeDisplay) then
			lookup["$runicCorruptionTime"] = timeDisplay
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function FillSnapshotDataCasting(spell)
	local currentTime = GetTime()
	TRB.Data.snapshotData.casting.startTime = currentTime
	TRB.Data.snapshotData.casting.resourceRaw = spell.runicPower
	TRB.Data.snapshotData.casting.resourceFinal = CalculateAbilityResourceValue(spell.runicPower)
	TRB.Data.snapshotData.casting.spellId = spell.id
	TRB.Data.snapshotData.casting.icon = spell.icon
end

local function UpdateCastingResourceFinal()
	TRB.Data.snapshotData.casting.resourceFinal = CalculateAbilityResourceValue(TRB.Data.snapshotData.casting.resourceRaw)
end

--TODO: Remove?
local function UpdateCastingResourceFinal_Blood()
	-- Do nothing for now
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	snapshotData.casting.resourceFinal = snapshotData.casting.resourceRaw
end

---Handles UNIT_SPELLCAST_ events for the class
---@param event trbSpellCastType
---@param spellId integer
function TRB.Functions.Class:SpellCast(event, spellId)
	if TRB.Data.character.specId == 1 then
	elseif TRB.Data.character.specId == 2 then
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" then
		elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
		end
	elseif TRB.Data.character.specId == 3 then
	end
end

---Orders ready runes first, then by fill, high to low.
local function RuneSortComparator(a, b)
	if a.ready ~= b.ready then
		return a.ready
	end
	return a.percentage > b.percentage
end

local function UpdateSnapshot()
	Character:UpdateSnapshot()
	--local currentTime = GetTime()

	local runes = TRB.Data.character.runes
	local maxRunes = TRB.Data.character.maxResource2
	local pollRunes = runesDirty
	if not pollRunes then
		for x = 1, maxRunes do
			if not runes[x].ready then
				pollRunes = true
				break
			end
		end
	end
	if pollRunes then
		-- A read that bails out on a secret leaves the runes dirty, so the next tick tries again.
		local allRead = true
		for x = 1, maxRunes do
			if not UpdateRune(x, true) then
				allRead = false
			end
		end
		runesDirty = not allRead

		local specSettings = TRB.Data.settings.deathknight[TRB.Data.character.specName]
		if specSettings.colors.comboPoints.sortRunes == true then
			table.sort(runes, RuneSortComparator)
		end
	end

	-- Plain count of complete (ready) runes ($runesReadyCount) for Runes custom thresholds.
	local readyCount = 0
	for x = 1, TRB.Data.character.maxResource2 or 0 do
		if runes[x] and runes[x].ready then
			readyCount = readyCount + 1
		end
	end
	TRB.Data.snapshotData.attributes.runesReadyCount = readyCount
end

---Refreshes the Coagulating Blood stack count from the Cooldown Manager. `coagulatingBloodTracked`
---separates a buff that is down (known zero) from one the Cooldown Manager lacks (renders "??").
local function RefreshCoagulatingBlood()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	local attributes = snapshotData.attributes
	local wasTracked = attributes.coagulatingBloodTracked == true
	local wasActive = attributes.coagulatingBloodActive == true

	attributes.coagulatingBloodStacks = nil
	attributes.coagulatingBloodTracked = false
	attributes.coagulatingBloodActive = false

	if spells ~= nil and spells.coagulatingBlood ~= nil then
		-- Pinned to the buff viewers: it is a self-buff, and a cooldown viewer would describe the
		-- cast instead. applications is nil while the buff is down and secret while it is up.
		local cdm = TRB.Functions.CooldownManager
		local trackedId = cdm:ResolveTrackedSpellId(cdm.SourceGroup.BUFF, spells.coagulatingBlood.id)
		if trackedId ~= nil then
			attributes.coagulatingBloodTracked = true
			local stacksOk, stacks = cdm:Read(trackedId, cdm.Signal.APPLICATIONS, cdm.SourceGroup.BUFF)
			if stacksOk then
				attributes.coagulatingBloodStacks = stacks
				attributes.coagulatingBloodActive = true
			end
		end
	end

	if wasTracked ~= attributes.coagulatingBloodTracked or wasActive ~= attributes.coagulatingBloodActive then
		TRB.Data.lookupDirty = true
	end
end

---Refreshes Bone Shield's time left from the Cooldown Manager. `boneShieldTracked` separates a buff
---that is down (known zero) from one the Cooldown Manager lacks (renders "??").
local function RefreshBoneShield()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	local attributes = snapshotData.attributes
	local wasTracked = attributes.boneShieldTracked == true
	local wasActive = attributes.boneShieldActive == true

	attributes.boneShieldRemaining = nil
	attributes.boneShieldRemainingText = nil
	attributes.boneShieldTracked = false
	attributes.boneShieldActive = false

	if spells ~= nil and spells.boneShield ~= nil then
		-- Pinned to the buff viewers: it is a self-buff, and a cooldown viewer would describe the cast.
		local cdm = TRB.Functions.CooldownManager
		local trackedId = cdm:ResolveTrackedSpellId(cdm.SourceGroup.BUFF, spells.boneShield.id)
		if trackedId ~= nil then
			attributes.boneShieldTracked = true
			if cdm:IsLive(trackedId, cdm.SourceGroup.BUFF) then
				attributes.boneShieldActive = true
				local remainingOk, remaining = cdm:Read(trackedId, cdm.Signal.REMAINING, cdm.SourceKind.BUFF_BAR)
				if remainingOk then
					attributes.boneShieldRemaining = remaining
				else
					local textOk, remainingText = cdm:Read(trackedId, cdm.Signal.REMAINING_TEXT, cdm.SourceGroup.BUFF)
					if textOk and remainingText ~= nil and (issecretvalue(remainingText) or remainingText ~= "") then
						attributes.boneShieldRemainingText = remainingText
					end
				end
			end
		end
	end

	if wasTracked ~= attributes.boneShieldTracked or wasActive ~= attributes.boneShieldActive then
		TRB.Data.lookupDirty = true
	end
end

local function UpdateSnapshot_Blood()
	UpdateSnapshot()
	RefreshCoagulatingBlood()
	RefreshBoneShield()
end

local function UpdateSnapshot_Frost()
	UpdateSnapshot()
end

---Refreshes Runic Corruption from the Cooldown Manager, its only source: the rune regeneration rate
---it changes is unobservable whenever no rune is recharging, and refreshes never move it at all.
---@param spells TRB.Classes.Mainline.DeathKnight.UnholySpells
local function UpdateRunicCorruption(spells)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local attributes = snapshotData.attributes
	local snapshot = snapshotData.snapshots[spells.runicCorruption.id]
	if snapshot == nil then
		return
	end

	local buff = snapshot.buff
	local properties = buff.customProperties
	properties.remaining = nil
	properties.remainingText = nil

	local wasTracked = attributes.runicCorruptionTracked == true
	local wasActive = buff.isActive

	-- Pinned to the buff viewers: it is a self-buff, and a cooldown viewer would describe the cast.
	local cdm = TRB.Functions.CooldownManager
	local trackedId = cdm:ResolveTrackedSpellId(cdm.SourceGroup.BUFF, spells.runicCorruption.id)
	attributes.runicCorruptionTracked = trackedId ~= nil

	if trackedId ~= nil and cdm:IsLive(trackedId, cdm.SourceGroup.BUFF) then
		buff:InitializeCustomSimple(false)

		-- The bar viewer is the only one where Blizzard subtracts expiry from now. Elsewhere the best
		-- on offer is the countdown it already formatted.
		local remainingOk, remaining = cdm:Read(trackedId, cdm.Signal.REMAINING, cdm.SourceKind.BUFF_BAR)
		if remainingOk then
			properties.remaining = remaining
		else
			local textOk, remainingText = cdm:Read(trackedId, cdm.Signal.REMAINING_TEXT, cdm.SourceGroup.BUFF)
			if textOk and remainingText ~= nil and (issecretvalue(remainingText) or remainingText ~= "") then
				properties.remainingText = remainingText
			end
		end
	else
		buff:Reset()
	end

	-- Plain (non-secret) up/down flag for the indicator condition map.
	attributes.runicCorruptionActive = buff.isActive == true

	if wasTracked ~= attributes.runicCorruptionTracked or wasActive ~= buff.isActive then
		TRB.Data.lookupDirty = true
	end
end

local function UpdateSnapshot_Unholy()
	UpdateSnapshot()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.UnholySpells]]
	UpdateRunicCorruption(spells)
end

local function CountRunesOnCooldown()
	local runes = TRB.Data.character.runes
	local runesOnCooldown = 0
	for i = 1, TRB.Data.character.maxResource2 or 0 do
		if runes[i] and not runes[i].ready then
			runesOnCooldown = runesOnCooldown + 1
		end
	end
	return runesOnCooldown
end

local function GetDeathKnightIndicatorState(specSettings)
	local sharedColors = specSettings.colors.shared
	local runesOnCooldown = CountRunesOnCooldown()
	-- Talent-gated as well as glow-gated, so an untalented swap cannot strand a stale glow flag.
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
	local vampiricStrikeTalented = spells ~= nil and spells.vampiricStrike ~= nil
		and talents ~= nil and talents:IsTalentActive(spells.vampiricStrike)
	-- Wiped per call, matching a fresh table: ApplyIndicatorColors writes custom indicator conditions into it.
	local conditionMap = scratch.conditionMap1
	wipe(conditionMap)
	-- Overcap's combat gate is its Only In Combat modifier.
	conditionMap.borderOvercap = true
	conditionMap.runeRegenOvercap = runesOnCooldown < 3
	conditionMap.runicCorruption = TRB.Data.character.specId == 3 and TRB.Data.snapshotData.attributes.runicCorruptionActive == true
	conditionMap.vampiricStrike = vampiricStrikeTalented and TRB.Data.snapshotData.attributes.vampiricStrikeActive == true

	local unavailable = Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates, spells, talents)
	-- Runic Corruption is read from the Cooldown Manager, so it is unavailable while it isn't tracked there.
	Color:MarkIndicatorUnavailable(scratch.gateState1, "runicCorruption", TRB.Data.character.specId == 3 and TRB.Data.snapshotData.attributes.runicCorruptionTracked ~= true)

	return conditionMap, sharedColors, unavailable
end

---Fills a caller's scratch table with each gradient-targeted element's curve for one bar.
---@param curves table # Scratch table, wiped first
local function BuildGradientCurves(specSettings, sharedColors, conditionMap, barKey, currentColors, curves)
	wipe(curves)
	local gradients = Color:ResolveGradientTargets(sharedColors, conditionMap, barKey, scratch.barGradients1)
	if gradients.border then
		curves.border = Color:BuildResourceThresholdCurve(specSettings, currentColors.border, gradients.border.color)
	end
	if gradients.bar then
		curves.bar = Color:BuildResourceThresholdCurve(specSettings, currentColors.bar, gradients.bar.color)
	end
	if gradients.background then
		curves.background = Color:BuildResourceThresholdCurve(specSettings, currentColors.background, gradients.background.color)
	end
	return curves
end

local function EvaluateGradientResults(curves, results)
	wipe(results)
	if curves.border then
		results.border = UnitPowerPercent("player", TRB.Data.resource, true, curves.border)
	end
	if curves.bar then
		results.bar = UnitPowerPercent("player", TRB.Data.resource, true, curves.bar)
	end
	if curves.background then
		results.background = UnitPowerPercent("player", TRB.Data.resource, true, curves.background)
	end
	return results
end

---Resolves the Color Indicators for every Death Knight bar in one pass. Each bar's scratch color table starts
---with its unindicated colors, and the render helpers read what the indicators left in it.
---@param specSettings table
---@param bloodBars boolean # Also resolve Bone Shield and Coagulating Blood
---@return table<string, boolean> conditionMap
---@return table sharedColors
local function ResolveIndicatorColors(specSettings, bloodBars)
	local conditionMap, sharedColors, unavailable = GetDeathKnightIndicatorState(specSettings)
	local colors = specSettings.colors
	local barColorMap = scratch.barColorMap1
	wipe(barColorMap)

	local runicPowerBarColors = scratch.runicPowerBarColors1
	wipe(runicPowerBarColors)
	runicPowerBarColors.bar = colors.bar.base
	runicPowerBarColors.border = colors.bar.border.color
	runicPowerBarColors.background = colors.bar.background.color
	barColorMap.runicPowerBar = runicPowerBarColors

	-- "Rune (Off Cooldown)" and "Rune (Regenerating)" partition the runes, so each resolves its own colors and gradient.
	local runeColors = colors.comboPoints
	local runeReadyColors = scratch.runeBarColors1
	wipe(runeReadyColors)
	runeReadyColors.bar = runeColors.base
	runeReadyColors.border = runeColors.border.color
	runeReadyColors.background = runeColors.background.color
	barColorMap.runesBar = runeReadyColors
	local runeRegenColors = scratch.runeBarColors2
	wipe(runeRegenColors)
	runeRegenColors.bar = runeColors.base
	runeRegenColors.border = runeColors.border.color
	runeRegenColors.background = runeColors.background.color
	barColorMap.runesBarRegenerating = runeRegenColors

	if bloodBars then
		-- Seeded empty, so an element holds a color only when an indicator claimed it.
		local boneShieldIndicated = scratch.boneShieldIndicated1
		wipe(boneShieldIndicated)
		barColorMap.boneShield = boneShieldIndicated

		local coagulatingBlood = colors.bars and colors.bars.coagulatingBlood
		if coagulatingBlood ~= nil then
			local coagulatingBloodColors = scratch.coagulatingBloodColors1
			wipe(coagulatingBloodColors)
			coagulatingBloodColors.bar = coagulatingBlood.bar
			coagulatingBloodColors.border = coagulatingBlood.border.color
			coagulatingBloodColors.background = coagulatingBlood.background.color
			barColorMap.coagulatingBlood = coagulatingBloodColors
		end
	end

	Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, nil, unavailable)

	return conditionMap, sharedColors
end

local function ApplyPrimaryRunicPowerColors(specSettings, primaryNode, conditionMap, sharedColors)
	local runicPowerBarColors = scratch.runicPowerBarColors1
	local overcapCurves = BuildGradientCurves(specSettings, sharedColors, conditionMap, "runicPowerBar", runicPowerBarColors, scratch.runicPowerBarCurves1)

	if overcapCurves.border then
		local borderColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.border)
		primaryNode:SetBorderColorCurve(borderColorResult, Color:EvaluateEndCapCurve(primaryNode, overcapCurves.border))
	else
		primaryNode:SetBorderColor(runicPowerBarColors.border)
	end

	if overcapCurves.bar then
		local barColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.bar)
		primaryNode:SetColorCurve(barColorResult)
	else
		TRB.Functions.Color:ApplyFillColor(primaryNode, runicPowerBarColors.bar)
	end

	if overcapCurves.background then
		local backgroundColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.background)
		primaryNode:SetBackgroundColorCurve(backgroundColorResult)
	else
		primaryNode:SetBackgroundColorFromString(runicPowerBarColors.background)
	end
end

---Updates the rune display
---@param specSettings table
---@param specCacheSettings TRB.Classes.Settings.SpecializationSettingsBase
---@param conditionMap table<string, boolean>
---@param sharedColors table
local function UpdateRunes(specSettings, specCacheSettings, conditionMap, sharedColors)
	local cpBackgroundColor = specSettings.colors.comboPoints.background.color
	local cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha = Color:GetRGBAFromString(cpBackgroundColor, true)
	local cpBaseColor = specSettings.colors.comboPoints.base
	local cpCooldownColor = specSettings.colors.comboPoints.cooldown
	local cpCooldownEnabled = specSettings.colors.comboPoints.cooldownEnabled

	local runes = TRB.Data.character.runes
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
	local runeReadyColors = scratch.runeBarColors1
	local runeRegenColors = scratch.runeBarColors2

	-- An indicator claiming the regenerating fill outranks the per-rune cooldown color.
	local regenBarIndicated = runeRegenColors.bar ~= cpBaseColor

	local readyGradientCurves = BuildGradientCurves(specSettings, sharedColors, conditionMap, "runesBar", runeReadyColors, scratch.runeReadyCurves1)
	local regenGradientCurves = BuildGradientCurves(specSettings, sharedColors, conditionMap, "runesBarRegenerating", runeRegenColors, scratch.runeRegenCurves1)
	local readyGradientResults = EvaluateGradientResults(readyGradientCurves, scratch.runeGradientResults1)
	local regenGradientResults = EvaluateGradientResults(regenGradientCurves, scratch.runeGradientResults2)

	for x = 1, TRB.Data.character.maxResource2 do
		local rune = runes[x]
		local isReady = rune.ready
		local runeColors = isReady and runeReadyColors or runeRegenColors
		local runeGradientCurves = isReady and readyGradientCurves or regenGradientCurves
		local runeGradientResults = isReady and readyGradientResults or regenGradientResults
		local runeBarKey = isReady and "runesBar" or "runesBarRegenerating"

		local runeBorderColor = runeColors.border
		local runeColor = runeColors.bar
		local runeBackgroundColor = runeColors.background

		if cpCooldownEnabled and not isReady and not regenBarIndicated then
			runeColor = cpCooldownColor
		end

		-- When cooldown display is off, runes are binary: full when ready, empty otherwise
		local runeValue = cpCooldownEnabled and rune.percentage or (isReady and 1 or 0)

		if barGroups and barGroups.secondary then
			local runeNode = barGroups.secondary:GetNode(x)
			if runeNode then
				Bar:SetBarNodeValue(specCacheSettings, nodeKeys.rune[x], runeNode, runeValue, 1)
				if runeGradientResults.border then
					runeNode:SetBorderColorCurve(runeGradientResults.border, Color:EvaluateEndCapCurve(runeNode, runeGradientCurves.border))
				else
					runeNode:SetBorderColor(runeBorderColor)
				end
				if runeGradientResults.bar then
					runeNode:SetColorCurve(runeGradientResults.bar)
				else
					TRB.Functions.Color:ApplyFillColor(runeNode, runeColor)
				end
				if runeGradientResults.background then
					runeNode:SetBackgroundColorCurve(runeGradientResults.background)
				elseif runeBackgroundColor == cpBackgroundColor then
					runeNode:SetBackgroundColor(cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha)
				else
					runeNode:SetBackgroundColorFromString(runeBackgroundColor)
				end
				Bar:ApplyNodeIndicators(runeNode, runeBarKey)
			end
		end
	end
end

---Updates the Bone Shield bar display (Blood only).
---Follows the same pattern as VDH Soul Fragments: secret value from GetSpellCastCount
---is passed to SetBarNodeValue (stepped min/max handles fill), and Ossuary uses
---positional coloring (node index >= threshold) since the stack count is a secret value
---that cannot be compared directly.
---@param specSettings table
---@param specCacheSettings TRB.Classes.Settings.SpecializationSettingsBase
---@param conditionMap table<string, boolean>
---@param sharedColors table
local function UpdateBoneShield(specSettings, specCacheSettings, conditionMap, sharedColors)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	local boneShieldStacks = snapshotData.attributes.boneShieldStacks or 0
	local maxBoneShield = TRB.Data.character.maxBoneShield or 10
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	if not (barGroups and barGroups.boneShield) then
		return
	end

	if boneShieldDefaultColors == nil then
		boneShieldDefaultColors = TRB.Functions.Settings:DefaultBoneShieldBarColors()
	end
	local defaultBoneShieldColors = boneShieldDefaultColors
	local storedBoneShieldColors = specSettings.colors and specSettings.colors.bars and specSettings.colors.bars.boneShield or defaultBoneShieldColors
	local boneShieldColors = scratch.boneShieldColors1
	boneShieldColors.bar = storedBoneShieldColors.bar or defaultBoneShieldColors.bar
	boneShieldColors.border = storedBoneShieldColors.border or defaultBoneShieldColors.border
	boneShieldColors.background = storedBoneShieldColors.background or defaultBoneShieldColors.background
	boneShieldColors.ossuary = storedBoneShieldColors.ossuary or defaultBoneShieldColors.ossuary
	boneShieldColors.ossuaryThreshold = storedBoneShieldColors.ossuaryThreshold or defaultBoneShieldColors.ossuaryThreshold

	local cpBackgroundColor = boneShieldColors.background.color
	local cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha = Color:GetRGBAFromString(cpBackgroundColor, true)
	local cpBorderColor = boneShieldColors.border.color

	-- Ossuary positional coloring: stack count is a secret value and cannot be compared
	-- directly — positional coloring is the only approach (same as VDH penultimate/final).
	-- ossuaryBuildingEnabled: nodes 1 through (threshold-1) get the ossuary building range color
	-- ossuaryThresholdEnabled: the node at exactly the threshold gets the ossuary threshold color
	local ossuaryStackThreshold = nil
	local ossuaryBuildingEnabled = false
	local ossuaryThresholdEnabled = false
	if talents and talents:IsTalentActive(spells.ossuary) then
		ossuaryStackThreshold = spells.ossuary.attributes and spells.ossuary.attributes.stackThreshold or 5
		ossuaryBuildingEnabled = boneShieldColors.ossuary and boneShieldColors.ossuary.enabled or false
		ossuaryThresholdEnabled = boneShieldColors.ossuaryThreshold and boneShieldColors.ossuaryThreshold.enabled or false
	end

	-- Flat indicator overrides for bone shield elements (nil = use default)
	local boneShieldIndicated = scratch.boneShieldIndicated1
	local bsBarOverride = boneShieldIndicated.bar
	local bsBorderOverride = boneShieldIndicated.border
	local bsBackgroundOverride = boneShieldIndicated.background

	-- Build gradient curves for bone shield targets (border/background, uses runic power scale)
	local bsOvercapCurves = scratch.boneShieldCurves1
	wipe(bsOvercapCurves)
	local bsGradients = Color:ResolveGradientTargets(sharedColors, conditionMap, "boneShield", scratch.barGradients1)
	if bsGradients.border then
		bsOvercapCurves.border = Color:BuildResourceThresholdCurve(specSettings, bsBorderOverride or cpBorderColor, bsGradients.border.color)
	end
	if bsGradients.background then
		bsOvercapCurves.background = Color:BuildResourceThresholdCurve(specSettings, bsBackgroundOverride or cpBackgroundColor, bsGradients.background.color)
	end

	-- Update all Bone Shield nodes with positional coloring + indicator overrides
	for x = 1, maxBoneShield do
		local boneShieldNode = barGroups.boneShield:GetNode(x)
		if boneShieldNode then
			-- All nodes get the same raw secret value; each node's stepped
			-- SetMinMax(x-1, x) handles fill via StatusBar clamping
			Bar:SetBarNodeValue(specCacheSettings, nodeKeys.boneShield[x], boneShieldNode, boneShieldStacks)

			-- Positional coloring:
			-- Nodes 1 through threshold: ossuary color (if enabled)
			-- Node at exact threshold: ossuaryThreshold color overrides ossuary (if enabled)
			-- Nodes above threshold: base color
			local boneShieldColor = boneShieldColors.bar
			if ossuaryStackThreshold then
				if ossuaryBuildingEnabled and x <= ossuaryStackThreshold then
					boneShieldColor = boneShieldColors.ossuary
				end
				if ossuaryThresholdEnabled and x == ossuaryStackThreshold then
					boneShieldColor = boneShieldColors.ossuaryThreshold
				end
			end

			-- Flat indicator override (overrides positional coloring)
			if bsBarOverride then
				boneShieldColor = bsBarOverride
			end
			TRB.Functions.Color:ApplyFillColor(boneShieldNode, boneShieldColor)

			-- Border: gradient > flat indicator > default
			if bsOvercapCurves.border then
				local borderResult = UnitPowerPercent("player", TRB.Data.resource, true, bsOvercapCurves.border)
				boneShieldNode:SetBorderColorCurve(borderResult, Color:EvaluateEndCapCurve(boneShieldNode, bsOvercapCurves.border))
			else
				boneShieldNode:SetBorderColor(bsBorderOverride or cpBorderColor)
			end

			-- Background: gradient > flat indicator > default
			if bsOvercapCurves.background then
				local bgResult = UnitPowerPercent("player", TRB.Data.resource, true, bsOvercapCurves.background)
				boneShieldNode:SetBackgroundColorCurve(bgResult)
			else
				if bsBackgroundOverride then
					boneShieldNode:SetBackgroundColorFromString(bsBackgroundOverride)
				else
					boneShieldNode:SetBackgroundColor(cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha)
				end
			end

			Bar:ApplyNodeIndicators(boneShieldNode, "boneShield")
		end
	end
end

---Updates the Coagulating Blood bar (Blood only). One application is one percent, so the node runs
---0-100 and takes the raw secret count straight from the Cooldown Manager; the StatusBar scales it.
---@param specSettings table
---@param specCacheSettings TRB.Classes.Settings.SpecializationSettingsBase
---@param conditionMap table<string, boolean>
---@param sharedColors table
local function UpdateCoagulatingBlood(specSettings, specCacheSettings, conditionMap, sharedColors)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	if not (barGroups and barGroups.coagulatingBlood) then
		return
	end

	local node = barGroups.coagulatingBlood:GetNode(1)
	if node == nil then
		return
	end

	local colors = specSettings.colors and specSettings.colors.bars and specSettings.colors.bars.coagulatingBlood
	if colors == nil then
		return
	end

	-- The stack count is secret, so SetBarNodeValue passes it through unscaled and the node's own
	-- range does the filling. That makes SetMinMax the only place the max override can take effect.
	local maxStacks = Bar:GetCustomBarMaxValue(specSettings.bars and specSettings.bars.coagulatingBlood, spells.coagulatingBlood.maxStacks)
	if coagulatingBloodAppliedMax ~= maxStacks then
		node:SetMinMax(0, maxStacks)
		coagulatingBloodAppliedMax = maxStacks
	end

	local stacks = snapshotData.attributes.coagulatingBloodStacks or 0
	Bar:SetBarNodeValue(specCacheSettings, "coagulatingBlood", node, stacks, maxStacks)

	-- Same color resolution as the primary bar. Unlike Bone Shield the fill has no positional scheme
	-- of its own, so the gradient can target it too.
	local coagulatingBloodColors = scratch.coagulatingBloodColors1
	local overcapCurves = BuildGradientCurves(specSettings, sharedColors, conditionMap, "coagulatingBlood", coagulatingBloodColors, scratch.coagulatingBloodCurves1)

	if overcapCurves.border then
		local borderColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.border)
		node:SetBorderColorCurve(borderColorResult, Color:EvaluateEndCapCurve(node, overcapCurves.border))
	else
		node:SetBorderColor(coagulatingBloodColors.border)
	end

	if overcapCurves.bar then
		local barColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.bar)
		node:SetColorCurve(barColorResult)
	else
		Color:ApplyFillColor(node, coagulatingBloodColors.bar)
	end

	if overcapCurves.background then
		local backgroundColorResult = UnitPowerPercent("player", TRB.Data.resource, true, overcapCurves.background)
		node:SetBackgroundColorCurve(backgroundColorResult)
	else
		node:SetBackgroundColorFromString(coagulatingBloodColors.background)
	end

	Bar:ApplyNodeIndicators(node, "coagulatingBlood")
end

local function UpdateResourceBar()
	local refreshText = false
	local classSettings = TRB.Data.settings.deathknight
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

	if snapshotData.attributes == nil or snapshotData.attributes.resource == nil or snapshotData.attributes.resource2 == nil then
		return
	end

	if TRB.Data.character.specId == 1 then
		local specSettings = classSettings.blood
		local specCacheSettings = TRB.Data.specCache.deathknight_blood.settings
		UpdateSnapshot_Blood()
		if snapshotData.attributes.isTracking then
			local conditionMap, sharedColors = ResolveIndicatorColors(specSettings, true)
			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				local currentResource = snapshotData.attributes.resource
				ApplyPrimaryRunicPowerColors(specSettings, primaryNode, conditionMap, sharedColors)

				local maxPrimaryBarResourceUnnormalized = TRB.Data.character.maxResourceUnmodified
				if specCacheSettings.maxResource ~= nil and specCacheSettings.maxResource.enabled == true and specCacheSettings.maxResource.value > 0 then
					maxPrimaryBarResourceUnnormalized = math.min(specCacheSettings.maxResource.value, maxPrimaryBarResourceUnnormalized)
				end

				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "runicPowerBar")
				Bar:ClearPrimaryPulse(barGroups)

				thresholdBar:Set(primaryNode, maxPrimaryBarResourceUnnormalized)
				thresholdState:Refresh(specCacheSettings)
				thresholdData:Refresh(talents)
				Threshold:UpdateSpellThresholds(thresholdBar, thresholdState, thresholdData)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			if not specSettings.displayBar.secondary.neverShow then
				refreshText = true
				UpdateRunes(specSettings, specCacheSettings, conditionMap, sharedColors)
			end

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText

			if specSettings.displayBar.boneShield and not specSettings.displayBar.boneShield.neverShow and not secretCountBarsHidden then
				refreshText = true
				UpdateBoneShield(specSettings, specCacheSettings, conditionMap, sharedColors)
			end

			if specSettings.displayBar.coagulatingBlood and not specSettings.displayBar.coagulatingBlood.neverShow and not secretCountBarsHidden then
				refreshText = true
				UpdateCoagulatingBlood(specSettings, specCacheSettings, conditionMap, sharedColors)
			end
		end

		-- Threshold line sounds (independent of bar visibility)
		Threshold:UpdateSpellThresholdAudio(specCacheSettings, snapshotData)

		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 2 then
		local specSettings = classSettings.frost
		local specCacheSettings = TRB.Data.specCache.deathknight_frost.settings
		UpdateSnapshot_Frost()
		if snapshotData.attributes.isTracking then
			local conditionMap, sharedColors = ResolveIndicatorColors(specSettings, false)
			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				local currentResource = snapshotData.attributes.resource
				ApplyPrimaryRunicPowerColors(specSettings, primaryNode, conditionMap, sharedColors)

				local maxPrimaryBarResourceUnnormalized = TRB.Data.character.maxResourceUnmodified
				if specCacheSettings.maxResource ~= nil and specCacheSettings.maxResource.enabled == true and specCacheSettings.maxResource.value > 0 then
					maxPrimaryBarResourceUnnormalized = math.min(specCacheSettings.maxResource.value, maxPrimaryBarResourceUnnormalized)
				end

				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "runicPowerBar")
				Bar:ClearPrimaryPulse(barGroups)

				thresholdBar:Set(primaryNode, maxPrimaryBarResourceUnnormalized)
				thresholdState:Refresh(specCacheSettings)
				thresholdData:Refresh(talents)
				Threshold:UpdateSpellThresholds(thresholdBar, thresholdState, thresholdData)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			if not specSettings.displayBar.secondary.neverShow then
				refreshText = true
				UpdateRunes(specSettings, specCacheSettings, conditionMap, sharedColors)
			end

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
		end

		-- Threshold line sounds (independent of bar visibility)
		Threshold:UpdateSpellThresholdAudio(specCacheSettings, snapshotData)

		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 3 then
		local specSettings = classSettings.unholy
		local specCacheSettings = TRB.Data.specCache.deathknight_unholy.settings
		UpdateSnapshot_Unholy()
		if snapshotData.attributes.isTracking then
			local conditionMap, sharedColors = ResolveIndicatorColors(specSettings, false)
			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				local currentResource = snapshotData.attributes.resource
				ApplyPrimaryRunicPowerColors(specSettings, primaryNode, conditionMap, sharedColors)

				local maxPrimaryBarResourceUnnormalized = TRB.Data.character.maxResourceUnmodified
				if specCacheSettings.maxResource ~= nil and specCacheSettings.maxResource.enabled == true and specCacheSettings.maxResource.value > 0 then
					maxPrimaryBarResourceUnnormalized = math.min(specCacheSettings.maxResource.value, maxPrimaryBarResourceUnnormalized)
				end

				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "runicPowerBar")
				Bar:ClearPrimaryPulse(barGroups)

				thresholdBar:Set(primaryNode, maxPrimaryBarResourceUnnormalized)
				thresholdState:Refresh(specCacheSettings)
				thresholdData:Refresh(talents)
				Threshold:UpdateSpellThresholds(thresholdBar, thresholdState, thresholdData)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			if not specSettings.displayBar.secondary.neverShow then
				refreshText = true
				UpdateRunes(specSettings, specCacheSettings, conditionMap, sharedColors)
			end

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
			refreshText = Bar:UpdatePetBars(barGroups, snapshotData, specCacheSettings) or refreshText
		end

		-- Threshold line sounds (independent of bar visibility)
		Threshold:UpdateSpellThresholdAudio(specCacheSettings, snapshotData)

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
	-- Each spec keeps its own rune table, last read whenever that spec was last active.
	runesDirty = true

	-- Unregister spec-specific events before switching
	spellEventFrame:UnregisterEvent("SPELL_UPDATE_USES")
	spellEventFrame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
	spellEventFrame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
	
	if TRB.Data.character.specId == 1 then
		specCache.deathknight_blood.talents:GetTalents()
		FillSpellData_Blood()
		Character:LoadFromSpecializationCache(specCache.deathknight_blood)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Blood
		Bar:UpdateSanityCheckValues(specCache.deathknight_blood.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#boneShield"] = spells.boneShield.icon
		lookup["#coagulatingBlood"] = spells.coagulatingBlood.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		if TRB.Data.barConstructedForSpec ~= "deathknight_blood" then
			talents = specCache.deathknight_blood.talents
			TRB.Data.barConstructedForSpec = "deathknight_blood"
			ConstructResourceBar(specCache.deathknight_blood.settings)
		end

		-- Register Bone Shield tracking via SPELL_UPDATE_USES
		spellEventFrame:RegisterEvent("SPELL_UPDATE_USES")
		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
		-- Initialize current bone shield stacks
		TRB.Data.snapshotData.attributes.boneShieldStacks = C_Spell.GetSpellCastCount(spells.marrowrend.id) or 0
	elseif TRB.Data.character.specId == 2 then
		specCache.deathknight_frost.talents:GetTalents()
		FillSpellData_Frost()
		Character:LoadFromSpecializationCache(specCache.deathknight_frost)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.FrostSpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Frost
		Bar:UpdateSanityCheckValues(specCache.deathknight_frost.settings)

		local lookup = TRB.Data.lookup or {}
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		if TRB.Data.barConstructedForSpec ~= "deathknight_frost" then
			talents = specCache.deathknight_frost.talents
			TRB.Data.barConstructedForSpec = "deathknight_frost"
			ConstructResourceBar(specCache.deathknight_frost.settings)
		end
	elseif TRB.Data.character.specId == 3 then
		specCache.deathknight_unholy.talents:GetTalents()
		FillSpellData_Unholy()
		Character:LoadFromSpecializationCache(specCache.deathknight_unholy)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.UnholySpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Unholy
		Bar:UpdateSanityCheckValues(specCache.deathknight_unholy.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#runicCorruption"] = spells.runicCorruption.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		if TRB.Data.barConstructedForSpec ~= "deathknight_unholy" then
			talents = specCache.deathknight_unholy.talents
			TRB.Data.barConstructedForSpec = "deathknight_unholy"
			ConstructResourceBar(specCache.deathknight_unholy.settings)
		end

		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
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
	classId = 6,
	specCache = specCache,
	FillSpecializationCache = FillSpecializationCache,
	SwitchSpec = SwitchSpec,
	ConstructResourceBar = ConstructResourceBar,
	fillSpellData = { FillSpellData_Blood, FillSpellData_Frost, FillSpellData_Unholy },
})

function TRB.Functions.Class:CheckCharacter()
	local specId = TRB.Flavor.GetSpecializationIndex()
	if specId ~= TRB.Data.character.specId then
		SwitchSpec()
	end
	Character:CheckCharacter()
	TRB.Data.character.className = "deathknight"
	TRB.Data.character.maxResource = UnitPowerMax("player", Enum.PowerType.RunicPower, true)
	TRB.Data.character.maxResourceUnmodified = UnitPowerMax("player", Enum.PowerType.RunicPower, false)
	TRB.Data.character.maxResource2 = 6 -- Death Knights always have 6 runes
	local sharedSettings = nil
	if TRB.Data.character.specId == 1 then
		TRB.Data.character.specName = "blood"
		TRB.Data.character.compositeKey = "deathknight_blood"
		sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings

		-- Determine max Bone Shield stacks based on Improved Bone Shield talent
		local spellsData = TRB.Data.spellsData
		if spellsData and spellsData.spells then
			local spells = spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
			if spells.boneShield and spells.improvedBoneShield then
				local maxBoneShield = spells.boneShield.maxStacks or 10
				if talents and talents:IsTalentActive(spells.improvedBoneShield) then
					maxBoneShield = maxBoneShield + (spells.improvedBoneShield.attributes.maxStacksMod or 2)
				end
				TRB.Data.character.maxBoneShield = maxBoneShield
			end
		end
	elseif TRB.Data.character.specId == 2 then
		TRB.Data.character.specName = "frost"
		TRB.Data.character.compositeKey = "deathknight_frost"
		sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
	elseif TRB.Data.character.specId == 3 then
		TRB.Data.character.specName = "unholy"
		TRB.Data.character.compositeKey = "deathknight_unholy"
		sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
	end

	if sharedSettings ~= nil then
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
		if barGroups and barGroups.secondary then
			barGroups.secondary:ShowNodes(TRB.Data.character.maxResource2)
		end
	end
end

function TRB.Functions.Class:EventRegistration()
	if TRB.Data.character.specId == 1 and TRB.Data.settings.core.enabled.deathknight.blood then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.RunicPower
		TRB.Data.resourceFactor = 10
		TRB.Data.resource2 = Enum.PowerType.Runes
		TRB.Data.resource2Factor = 1
	elseif TRB.Data.character.specId == 2 and TRB.Data.settings.core.enabled.deathknight.frost then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.RunicPower
		TRB.Data.resourceFactor = 10
		TRB.Data.resource2 = Enum.PowerType.Runes
		TRB.Data.resource2Factor = 1
	elseif TRB.Data.character.specId == 3 and TRB.Data.settings.core.enabled.deathknight.unholy then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.RunicPower
		TRB.Data.resourceFactor = 10
		TRB.Data.resource2 = Enum.PowerType.Runes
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
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.boneShield, sharedSettings and sharedSettings.displayBar.boneShield, TRB.Data.character.specId == 1 and not secretCountBarsHidden, TRB.Data.character.maxBoneShield, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.coagulatingBlood, sharedSettings and sharedSettings.displayBar.coagulatingBlood, TRB.Data.character.specId == 1 and not secretCountBarsHidden, 1, nil)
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

local specValidVars
do
	local shared = {
		["$resource"] = false, ["$runicPower"] = false,
		["$resourceMax"] = true, ["$runicPowerMax"] = true,
		["$rune1Time"] = function() return TRB.Data.character.runes[1].remaining > 0 end,
		["$rune2Time"] = function() return TRB.Data.character.runes[2].remaining > 0 end,
		["$rune3Time"] = function() return TRB.Data.character.runes[3].remaining > 0 end,
		["$rune4Time"] = function() return TRB.Data.character.runes[4].remaining > 0 end,
		["$rune5Time"] = function() return TRB.Data.character.runes[5].remaining > 0 end,
		["$rune6Time"] = function() return TRB.Data.character.runes[6].remaining > 0 end,
		["$rune1Ready"] = function() return TRB.Data.character.runes[1].ready end,
		["$rune2Ready"] = function() return TRB.Data.character.runes[2].ready end,
		["$rune3Ready"] = function() return TRB.Data.character.runes[3].ready end,
		["$rune4Ready"] = function() return TRB.Data.character.runes[4].ready end,
		["$rune5Ready"] = function() return TRB.Data.character.runes[5].ready end,
		["$rune6Ready"] = function() return TRB.Data.character.runes[6].ready end,
		["$runesReadyCount"] = function()
			for x = 1, TRB.Data.character.maxResource2 do
				if TRB.Data.character.runes[x].ready then return true end
			end
			return false
		end,
		["$health"] = true, ["$healthMax"] = true, ["$healthPercent"] = true,
		["$absorb"] = true, ["$incomingHeal"] = true, ["$healAbsorb"] = true,
	}
	local blood = {}
	for k, v in pairs(shared) do blood[k] = v end
	blood["$boneShieldStacks"] = false
	blood["$boneShieldStacksMax"] = true
	-- Goes false when the count is unknown, matching the "??" the text renders.
	blood["$coagulatingBloodStacks"] = function()
		return TRB.Data.snapshotData.attributes.coagulatingBloodTracked == true
	end
	blood["$coagulatingBloodStacksMax"] = true
	blood["$boneShieldTime"] = function()
		return TRB.Data.snapshotData.attributes.boneShieldTracked == true
	end
	local unholy = {}
	for k, v in pairs(shared) do unholy[k] = v end
	-- Goes false when the Cooldown Manager lacks it, matching the "??" the text renders.
	unholy["$runicCorruptionTime"] = function()
		return TRB.Data.snapshotData.attributes.runicCorruptionTracked == true
	end
	specValidVars = { [1] = blood, [2] = shared, [3] = unholy }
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
	if relativeToFrame ~= nil then
		relativeToFrame = TRB.Functions.BarText:NormalizeAnchorKey(relativeToFrame)
	end
	if relativeToFrame == "ResourceBar" or relativeToFrame == "Resource" then
		if barGroups and barGroups.primary then
			local primaryNode = barGroups.primary:GetNode(1)
			if primaryNode then
				local isVisible = barGroups.primary.isVisible and primaryNode.isVisible
				return primaryNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	elseif relativeToFrame == "HealthBar" then
		if barGroups and barGroups.health then
			local healthNode = barGroups.health:GetNode(1)
			if healthNode then
				local isVisible = barGroups.health.isVisible and healthNode.isVisible
				return healthNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	elseif relativeToFrame == "CoagulatingBloodBar" then
		if barGroups and barGroups.coagulatingBlood then
			local coagulatingBloodNode = barGroups.coagulatingBlood:GetNode(1)
			if coagulatingBloodNode then
				local isVisible = barGroups.coagulatingBlood.isVisible and coagulatingBloodNode.isVisible
				return coagulatingBloodNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	elseif relativeToFrame ~= nil then
		local comboPointIndex = TRB.Functions.BarText:MatchAnchorKey(relativeToFrame, "^ComboPoint(%d+)$")
		if comboPointIndex ~= nil then
			local index = tonumber(comboPointIndex)
			if index ~= nil and barGroups and barGroups.secondary then
				local runeNode = barGroups.secondary:GetNode(index)
				if runeNode then
					local isVisible = barGroups.secondary.isVisible and runeNode.isVisible
					return runeNode:GetFrame(), true, isVisible
				end
			end
		end
		local boneShieldIndex = TRB.Functions.BarText:MatchAnchorKey(relativeToFrame, "^BoneShield(%d+)$")
		if boneShieldIndex ~= nil then
			local index = tonumber(boneShieldIndex)
			if index ~= nil and barGroups and barGroups.boneShield then
				local boneShieldNode = barGroups.boneShield:GetNode(index)
				if boneShieldNode then
					local isVisible = barGroups.boneShield.isVisible and boneShieldNode.isVisible
					return boneShieldNode:GetFrame(), true, isVisible
				end
			end
		end
		return nil, true, false
	end
	return nil, true, false
end

---Returns true when a rune is on cooldown or a timed buff is up.
---All specs: $runeXTime; Blood: $boneShieldTime; Unholy: $runicCorruptionTime.
---@return boolean
function TRB.Functions.Class:HasActiveTimers()
	local runes = TRB.Data.character.runes
	if runes then
		for i = 1, 6 do
			if runes[i] and runes[i].ready == false then
				return true
			end
		end
	end

	local attributes = TRB.Data.snapshotData and TRB.Data.snapshotData.attributes
	if attributes == nil then
		return false
	end

	local specId = TRB.Data.character.specId
	if specId == 1 then
		return attributes.boneShieldActive == true
	elseif specId == 3 then
		return attributes.runicCorruptionActive == true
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
