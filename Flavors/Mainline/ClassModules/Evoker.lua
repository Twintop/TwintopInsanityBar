local _, TRB = ...
if TRB.Data.character.classId ~= 13 then --Only do this if we're on an Evoker!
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
	evoker_devastation = TRB.Classes.SpecCache:New() --[[@as TRB.Classes.SpecCache]],
	evoker_preservation = TRB.Classes.SpecCache:New() --[[@as TRB.Classes.SpecCache]],
	evoker_augmentation = TRB.Classes.SpecCache:New() --[[@as TRB.Classes.SpecCache]]
}
TRB.Data.specCache = specCache

local function FillSpecializationCache()
	-- Devastation
	specCache.evoker_devastation.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
			regen = 0
		},
		isPvp = false
	}

	specCache.evoker_devastation.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 1,
		maxResource = 10000,
		maxResource2 = 5,
		effects = {
		},
		items = {}
	}
	
	---@type TRB.Classes.Mainline.Evoker.DevastationSpells
	specCache.evoker_devastation.spellsData.spells = TRB.Classes.Mainline.Evoker.DevastationSpells:New()
	local spells = specCache.evoker_devastation.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]

	specCache.evoker_devastation.snapshotData.attributes.manaRegen = 0
	---@type TRB.Classes.Snapshot
	specCache.evoker_devastation.snapshotData.snapshots[spells.dragonrage.id] = TRB.Classes.Snapshot:New(spells.dragonrage)
	---@type TRB.Classes.Snapshot
	-- Always-simple: the aura is secret, so there is no endTime of our own to age. Without this
	-- GetRemainingTime would read the missing endTime as expired and clear the buff a tick later.
	specCache.evoker_devastation.snapshotData.snapshots[spells.essenceBurst.id] = TRB.Classes.Snapshot:New(spells.essenceBurst, nil, "always")

	specCache.evoker_devastation.barTextVariables = {
		icons = {},
		values = {}
	}

	-- Preservation
	specCache.evoker_preservation.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		},
	}

	specCache.evoker_preservation.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 2,
		maxResource = 100,
		maxResource2 = 5,
		effects = {
		},
		items = {
		}
	}
	
	---@type TRB.Classes.Mainline.Evoker.PreservationSpells
	specCache.evoker_preservation.spellsData.spells = TRB.Classes.Mainline.Evoker.PreservationSpells:New()
	local spells = specCache.evoker_preservation.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]

	specCache.evoker_preservation.snapshotData.attributes.manaRegen = 0
	---@type TRB.Classes.Snapshot
	specCache.evoker_preservation.snapshotData.snapshots[spells.essenceBurst.id] = TRB.Classes.Snapshot:New(spells.essenceBurst, nil, "always")

	specCache.evoker_preservation.barTextVariables = {
		icons = {},
		values = {}
	}

	-- Augmentation
	specCache.evoker_augmentation.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
			regen = 0
		},
		isPvp = false
	}

	specCache.evoker_augmentation.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 3,
		maxResource = 10000,
		maxResource2 = 5,
		effects = {
		},
		items = {}
	}
	
	---@type TRB.Classes.Mainline.Evoker.AugmentationSpells
	specCache.evoker_augmentation.spellsData.spells = TRB.Classes.Mainline.Evoker.AugmentationSpells:New()
	local spells = specCache.evoker_augmentation.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.AugmentationSpells]]

	specCache.evoker_augmentation.snapshotData.attributes.manaRegen = 0
	---@type TRB.Classes.Snapshot
	specCache.evoker_augmentation.snapshotData.snapshots[spells.ebonMight.id] = TRB.Classes.Snapshot:New(spells.ebonMight)
	-- 12.2 hides Ebon Might's remaining time from bar text in combat, so the engine draws the default timer there.
	TRB.Functions.BarText:RegisterEngineTimer("EbonMightBar", "{$ebonMightTime}[$ebonMightTime]")
	---@type TRB.Classes.Snapshot
	specCache.evoker_augmentation.snapshotData.snapshots[spells.essenceBurst.id] = TRB.Classes.Snapshot:New(spells.essenceBurst, nil, "always")

	specCache.evoker_augmentation.barTextVariables = {
		icons = {},
		values = {}
	}
end

local function Setup_Devastation()
	Character:FillSpecializationCacheSettings("evoker", "devastation")

	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "evoker_devastation" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Evoker.BarGroupsFactory:CreateForSpec(1)
	end
end

local function FillSpellData_Devastation()
	Setup_Devastation()
	specCache.evoker_devastation.spellsData:FillSpellData()
	TRB.Classes.Mainline.Evoker.DevastationSpells.FillBarTextVariables(specCache.evoker_devastation)
end

local function Setup_Preservation()
	Character:FillSpecializationCacheSettings("evoker", "preservation")

	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "evoker_preservation" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Evoker.BarGroupsFactory:CreateForSpec(2)
	end
end

local function FillSpellData_Preservation()
	Setup_Preservation()
	specCache.evoker_preservation.spellsData:FillSpellData()
	TRB.Classes.Mainline.Evoker.PreservationSpells.FillBarTextVariables(specCache.evoker_preservation)
end

local function Setup_Augmentation()
	Character:FillSpecializationCacheSettings("evoker", "augmentation")

	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "evoker_augmentation" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Evoker.BarGroupsFactory:CreateForSpec(3)
	end
end

local function FillSpellData_Augmentation()
	Setup_Augmentation()
	specCache.evoker_augmentation.spellsData:FillSpellData()
	TRB.Classes.Mainline.Evoker.AugmentationSpells.FillBarTextVariables(specCache.evoker_augmentation)
end

local function CalculateAbilityResourceValue(resource, threshold)
	local modifier = 1.0

	return resource * modifier
end

-- Essence regen tracking.
-- As of 12.0.5, GetPowerRegenForPowerType(Enum.PowerType.Essence) returns a
-- secret value. We approximate the rate ourselves by snapshotting the times at
-- which the integer Essence count last ticked up.
--
-- Snapshots:
--   oneEssenceAgo  : GetTime() when we reached (current - 1) Essence.
--   mostRecent     : GetTime() when we reached the current Essence count.
--   duration       : mostRecent - oneEssenceAgo (seconds per Essence).
--                    Defaults to the unhasted 5s baseline until we have
--                    observed at least one non-capped tick.
--   previousEssence: the Essence count from the previous call. We only
--                    recompute `duration` on a gain when previousEssence was
--                    NOT capped, because sitting at cap inflates the measured
--                    gap on the next tick after a spend.
--   previousPartial: UnitPartialPower reading from the previous call. Used
--                    to recover the pre-tick partial, because Blizzard now
--                    resets partial power to 0 on an Essence level change.
--   partialCarry   : the previousPartial value captured at the moment the
--                    Essence level changed. Added to subsequent raw readings
--                    (capped at 1000) to reconstruct a continuous 0-1000
--                    progress value into the next Essence tick.
local essenceTiming = {
	oneEssenceAgo = nil,
	mostRecent = nil,
	duration = 5.0,
	previousEssence = nil,
	previousPartial = 0,
	partialCarry = 0,
}

local function UpdateEssenceTiming()
	local currentTime = GetTime()
	local resource2 = TRB.Data.snapshotData.attributes.resource2 or 0
	local maxResource2 = TRB.Data.character.maxResource2 or 5
	local rawPartial = UnitPartialPower("player", Enum.PowerType.Essence) or 0

	if essenceTiming.previousEssence == nil then
		-- First observation. We can't seed a learned duration: haste is secret
		-- and GetPowerRegenForPowerType for Essence is secret. Keep the 5s
		-- baseline and wait for a real tick to learn from.
		essenceTiming.previousEssence = resource2
		essenceTiming.mostRecent = currentTime
		essenceTiming.previousPartial = rawPartial
		essenceTiming.partialCarry = 0
		TRB.Data.snapshotData.attributes.essencePartial = rawPartial
		return
	end

	if resource2 ~= essenceTiming.previousEssence then
		-- Blizzard resets partial power to 0 on an Essence level change, so
		-- the "real" partial progress into the next tick right now is actually
		-- the partial we observed on the previous frame (just before the
		-- reset). Capture it as a carry that we add to subsequent readings
		-- until the next level change.
		essenceTiming.partialCarry = essenceTiming.previousPartial

		if resource2 < essenceTiming.previousEssence then
			if essenceTiming.previousEssence == maxResource2 then
				-- Spent some Essence after being capped. This means the most recent
				-- tick was a real gain, so we can learn from it.
				essenceTiming.oneEssenceAgo = nil
				essenceTiming.mostRecent = currentTime
			end
		elseif resource2 == maxResource2 then
			-- Gained to cap. Start tracking from here, but don't update the
			-- duration until we see a real gain after this.
			essenceTiming.oneEssenceAgo = essenceTiming.mostRecent
			essenceTiming.mostRecent = currentTime
			essenceTiming.duration = essenceTiming.mostRecent - essenceTiming.oneEssenceAgo
			essenceTiming.partialCarry = 0
		else
			-- Gained some Essence but not to cap. This is a real gain, so update
			-- the timestamps and duration.
			essenceTiming.oneEssenceAgo = essenceTiming.mostRecent
			essenceTiming.mostRecent = currentTime
			essenceTiming.duration = essenceTiming.mostRecent - essenceTiming.oneEssenceAgo
			essenceTiming.partialCarry = 0
		end
		essenceTiming.previousEssence = resource2
	end

	-- Reconstruct the effective partial by adding the carry, capping at 1000.
	local effectivePartial = rawPartial + essenceTiming.partialCarry
	if effectivePartial > 1000 then
		effectivePartial = 1000
	end
	TRB.Data.snapshotData.attributes.essencePartial = effectivePartial
	essenceTiming.previousPartial = rawPartial
end

local function RefreshTargetTracking()
	local currentTime = GetTime()
	
	if TRB.Data.character.specId == 1 then -- Devastation
	elseif TRB.Data.character.specId == 2 then -- Preservation
	elseif TRB.Data.character.specId == 3 then -- Augmentation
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
			for thresholdId = 1, #TRB.Data.cache.thresholdSpells do
				local thresholdFrame = CreateFrame("Frame", nil, primaryNode:GetFrame())
				Threshold:ResetThresholdLine(thresholdFrame, settings, true)
				primaryNode:RegisterThreshold(thresholdFrame)
			end
		end

		Bar:ConstructBarGroups(settings, barGroups)
	end

	-- Configure secondary bar for Essence (all specs)
	-- Set up structure, but let HideResourceBar() determine visibility
	if barGroups and barGroups.secondary then
		barGroups.secondary:SetNodeCount(TRB.Data.character.maxResource2 or 5)
	end

	TRB.Functions.Class:CheckCharacter()
	-- Make sure bar visibility and bar text are updated immediately.
	-- Bar:HideResourceBar()
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

local function RefreshLookupData_Devastation()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local sharedSettings = TRB.Data.specCache["evoker_devastation"].settings
	UpdateEssenceTiming()

	-- Side-effects: must remain ungated
	snapshotData.attributes.essenceRegen = essenceTiming.duration
	-- essencePartial is set by UpdateEssenceTiming above (with carry-over applied).

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core mana ($mana, $resource, $manaMax, $resourceMax, $manaPercent, $resourcePercent, $casting)
	if not activeVars or activeVars["$mana"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$manaMax"] or activeVars["$resourceMax"]
		or activeVars["$manaPercent"] or activeVars["$resourcePercent"] then
		local currentManaColor = Color:GetResolvedTextColor("current", sharedSettings.colors.text.current.color)
		local castingManaColor = Color:GetResolvedTextColor("casting", sharedSettings.colors.text.casting.color)
		local _castingMana = snapshotData.casting.resourceFinal
		local _manaPercent = UnitPowerPercent("player", Enum.PowerType.Mana)

		lookupLogic["$manaMax"] = TRB.Data.character.maxResource
		lookupLogic["$mana"] = snapshotData.attributes.resource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$resource"] = snapshotData.attributes.resource
		lookupLogic["$manaPercent"] = _manaPercent
		lookupLogic["$resourcePercent"] = _manaPercent
		lookupLogic["$casting"] = _castingMana

		local manaFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$mana", manaFormatted, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, manaFormatted)
			lookup["$mana"] = formatted
			lookup["$resource"] = formatted
		end
		if lookupChanged(prevState, "$casting", _castingMana, castingManaColor) then
			lookup["$casting"] = Color:WrapText(castingManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(_castingMana))
		end
		if lookupChanged(prevState, "$manaMax", TRB.Data.character.maxResource, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResource))
			lookup["$manaMax"] = formatted
			lookup["$resourceMax"] = formatted
		end
		local manaPercentFormatted = snapshotData.formatted.resourcePercent or ""
		if lookupChanged(prevState, "$manaPercent", manaPercentFormatted, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, manaPercentFormatted)
			lookup["$manaPercent"] = formatted
			lookup["$resourcePercent"] = formatted
		end
	end

	-- Block B: Essence ($essence, $comboPoints, $essenceRegenTime, $essenceMax, $comboPointsMax)
	if not activeVars or activeVars["$essence"] or activeVars["$comboPoints"]
		or activeVars["$essenceRegenTime"]
		or activeVars["$essenceMax"] or activeVars["$comboPointsMax"] then
		local _latency = TRB.Data.character.latency or 0
		local _essenceRegenTime = (1 - (snapshotData.attributes.essencePartial / 1000)) * snapshotData.attributes.essenceRegen - _latency
		if _essenceRegenTime < 0 then _essenceRegenTime = 0 end
		if snapshotData.attributes.resource2 == TRB.Data.character.maxResource2 then
			_essenceRegenTime = 0
		end

		lookupLogic["$essence"] = snapshotData.attributes.resource2
		lookupLogic["$comboPoints"] = snapshotData.attributes.resource2
		lookupLogic["$essenceRegenTime"] = _essenceRegenTime
		lookupLogic["$essenceMax"] = TRB.Data.character.maxResource2
		lookupLogic["$comboPointsMax"] = TRB.Data.character.maxResource2

		lookup["$essence"] = snapshotData.formatted.resource2 or ""
		lookup["$comboPoints"] = snapshotData.formatted.resource2 or ""
		if lookupChanged(prevState, "$essenceRegenTime", _essenceRegenTime) then
			lookup["$essenceRegenTime"] = TRB.Functions.BarText:TimerPrecision(_essenceRegenTime)
		end
		lookup["$essenceMax"] = TRB.Data.character.maxResource2
		lookup["$comboPointsMax"] = TRB.Data.character.maxResource2
	end

	-- Block C: Dragonrage ($dragonrageTime)
	if not activeVars or activeVars["$dragonrageTime"] then
		local currentTime = GetTime()
		local _dragonrageTime = snapshotData.snapshots[spells.dragonrage.id].buff:GetRemainingTime(currentTime)

		lookupLogic["$dragonrageTime"] = _dragonrageTime

		if lookupChanged(prevState, "$dragonrageTime", _dragonrageTime) then
			lookup["$dragonrageTime"] = TRB.Functions.BarText:TimerPrecision(_dragonrageTime)
		end
	end

	-- Block D: Essence Burst ($essenceBurstTime, $essenceBurstStacks)
	if not activeVars or activeVars["$essenceBurstTime"] or activeVars["$essenceBurstStacks"] then
		local essenceBurstBuff = snapshotData.snapshots[spells.essenceBurst.id].buff
		local _essenceBurstActive = essenceBurstBuff.isActive == true
		local properties = essenceBurstBuff.customProperties
		local _essenceBurstStacks = properties.stacks
		local _essenceBurstTime = properties.remaining
		local _essenceBurstTimeText = properties.remainingText

		-- Both values are secret when the Cooldown Manager has them and missing entirely when it does
		-- not, so logic never learns more than whether there is a value at all.
		lookupLogic["$essenceBurstStacks"] = _essenceBurstActive and _essenceBurstStacks ~= nil
		lookupLogic["$essenceBurstTime"] = _essenceBurstActive and (_essenceBurstTime ~= nil or _essenceBurstTimeText ~= nil)

		-- A proc that is down is a known zero; one that is up with nothing tracking it is unknown.
		-- Memoized on the rendered string, so those two -- both nil underneath -- still repaint.
		local stacksDisplay
		if not _essenceBurstActive then
			stacksDisplay = "0"
		elseif _essenceBurstStacks ~= nil then
			stacksDisplay = string.format("%.0f", _essenceBurstStacks)
		else
			stacksDisplay = TRB.Functions.BarText:UnknownValue("0")
		end

		local timeDisplay
		if not _essenceBurstActive then
			timeDisplay = TRB.Functions.BarText:ZeroTimerText()
		elseif _essenceBurstTime ~= nil then
			timeDisplay = TRB.Functions.BarText:TimerPrecision(_essenceBurstTime)
		elseif _essenceBurstTimeText ~= nil then
			-- Already formatted for us, and to the viewer's precision rather than ours.
			timeDisplay = _essenceBurstTimeText
		else
			timeDisplay = TRB.Functions.BarText:UnknownTimerValue()
		end

		if lookupChanged(prevState, "$essenceBurstStacks", stacksDisplay) then
			lookup["$essenceBurstStacks"] = stacksDisplay
		end
		if lookupChanged(prevState, "$essenceBurstTime", timeDisplay) then
			lookup["$essenceBurstTime"] = timeDisplay
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Preservation()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local sharedSettings = TRB.Data.specCache["evoker_preservation"].settings
	UpdateEssenceTiming()

	-- Side-effects: must remain ungated
	snapshotData.attributes.essenceRegen = essenceTiming.duration
	-- essencePartial is set by UpdateEssenceTiming above (with carry-over applied).

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core mana ($mana, $resource, $manaMax, $resourceMax, $manaPercent, $resourcePercent, $casting)
	if not activeVars or activeVars["$mana"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$manaMax"] or activeVars["$resourceMax"]
		or activeVars["$manaPercent"] or activeVars["$resourcePercent"] then
		local normalizedMana = snapshotData.attributes.resourceModified
		local currentManaColor = Color:GetResolvedTextColor("current", sharedSettings.colors.text.current.color)
		local castingManaColor = Color:GetResolvedTextColor("casting", sharedSettings.colors.text.casting.color)
		local _castingMana = snapshotData.casting.resourceFinal
		local _manaPercent = UnitPowerPercent("player", Enum.PowerType.Mana)

		lookupLogic["$resource"] = normalizedMana
		lookupLogic["$mana"] = normalizedMana
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$manaMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourcePercent"] = _manaPercent
		lookupLogic["$manaPercent"] = _manaPercent
		lookupLogic["$casting"] = _castingMana

		local manaFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$mana", manaFormatted, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, manaFormatted)
			lookup["$mana"] = formatted
			lookup["$resource"] = formatted
		end
		if lookupChanged(prevState, "$casting", _castingMana, castingManaColor) then
			lookup["$casting"] = Color:WrapText(castingManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(_castingMana))
		end
		if lookupChanged(prevState, "$manaMax", TRB.Data.character.maxResource, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResource))
			lookup["$manaMax"] = formatted
			lookup["$resourceMax"] = formatted
		end
		local manaPercentFormatted = snapshotData.formatted.resourcePercent or ""
		if lookupChanged(prevState, "$manaPercent", manaPercentFormatted, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, manaPercentFormatted)
			lookup["$manaPercent"] = formatted
			lookup["$resourcePercent"] = formatted
		end
	end

	-- Block B: Essence ($essence, $comboPoints, $essenceRegenTime, $essenceMax, $comboPointsMax)
	if not activeVars or activeVars["$essence"] or activeVars["$comboPoints"]
		or activeVars["$essenceRegenTime"]
		or activeVars["$essenceMax"] or activeVars["$comboPointsMax"] then
		local _latency = TRB.Data.character.latency or 0
		local _essenceRegenTime = (1 - (snapshotData.attributes.essencePartial / 1000)) * snapshotData.attributes.essenceRegen - _latency
		if _essenceRegenTime < 0 then _essenceRegenTime = 0 end
		if snapshotData.attributes.resource2 == TRB.Data.character.maxResource2 then
			_essenceRegenTime = 0
		end

		lookupLogic["$essence"] = snapshotData.attributes.resource2
		lookupLogic["$comboPoints"] = snapshotData.attributes.resource2
		lookupLogic["$essenceRegenTime"] = _essenceRegenTime
		lookupLogic["$essenceMax"] = TRB.Data.character.maxResource2
		lookupLogic["$comboPointsMax"] = TRB.Data.character.maxResource2

		lookup["$essence"] = snapshotData.formatted.resource2 or ""
		lookup["$comboPoints"] = snapshotData.formatted.resource2 or ""
		if lookupChanged(prevState, "$essenceRegenTime", _essenceRegenTime) then
			lookup["$essenceRegenTime"] = TRB.Functions.BarText:TimerPrecision(_essenceRegenTime)
		end
		lookup["$essenceMax"] = TRB.Data.character.maxResource2
		lookup["$comboPointsMax"] = TRB.Data.character.maxResource2
	end

	-- Block C: Essence Burst ($essenceBurstTime, $essenceBurstStacks)
	if not activeVars or activeVars["$essenceBurstTime"] or activeVars["$essenceBurstStacks"] then
		local essenceBurstBuff = snapshotData.snapshots[spells.essenceBurst.id].buff
		local _essenceBurstActive = essenceBurstBuff.isActive == true
		local properties = essenceBurstBuff.customProperties
		local _essenceBurstStacks = properties.stacks
		local _essenceBurstTime = properties.remaining
		local _essenceBurstTimeText = properties.remainingText

		-- Both values are secret when the Cooldown Manager has them and missing entirely when it does
		-- not, so logic never learns more than whether there is a value at all.
		lookupLogic["$essenceBurstStacks"] = _essenceBurstActive and _essenceBurstStacks ~= nil
		lookupLogic["$essenceBurstTime"] = _essenceBurstActive and (_essenceBurstTime ~= nil or _essenceBurstTimeText ~= nil)

		-- A proc that is down is a known zero; one that is up with nothing tracking it is unknown.
		-- Memoized on the rendered string, so those two -- both nil underneath -- still repaint.
		local stacksDisplay
		if not _essenceBurstActive then
			stacksDisplay = "0"
		elseif _essenceBurstStacks ~= nil then
			stacksDisplay = string.format("%.0f", _essenceBurstStacks)
		else
			stacksDisplay = TRB.Functions.BarText:UnknownValue("0")
		end

		local timeDisplay
		if not _essenceBurstActive then
			timeDisplay = TRB.Functions.BarText:ZeroTimerText()
		elseif _essenceBurstTime ~= nil then
			timeDisplay = TRB.Functions.BarText:TimerPrecision(_essenceBurstTime)
		elseif _essenceBurstTimeText ~= nil then
			-- Already formatted for us, and to the viewer's precision rather than ours.
			timeDisplay = _essenceBurstTimeText
		else
			timeDisplay = TRB.Functions.BarText:UnknownTimerValue()
		end

		if lookupChanged(prevState, "$essenceBurstStacks", stacksDisplay) then
			lookup["$essenceBurstStacks"] = stacksDisplay
		end
		if lookupChanged(prevState, "$essenceBurstTime", timeDisplay) then
			lookup["$essenceBurstTime"] = timeDisplay
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Augmentation()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.AugmentationSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local sharedSettings = TRB.Data.specCache["evoker_augmentation"].settings
	UpdateEssenceTiming()

	-- Side-effects: must remain ungated
	snapshotData.attributes.essenceRegen = essenceTiming.duration
	-- essencePartial is set by UpdateEssenceTiming above (with carry-over applied).

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core mana ($mana, $resource, $manaMax, $resourceMax, $manaPercent, $resourcePercent, $casting)
	if not activeVars or activeVars["$mana"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$manaMax"] or activeVars["$resourceMax"]
		or activeVars["$manaPercent"] or activeVars["$resourcePercent"] then
		local currentManaColor = Color:GetResolvedTextColor("current", sharedSettings.colors.text.current.color)
		local castingManaColor = Color:GetResolvedTextColor("casting", sharedSettings.colors.text.casting.color)
		local _castingMana = snapshotData.casting.resourceFinal
		local _manaPercent = UnitPowerPercent("player", Enum.PowerType.Mana)

		lookupLogic["$manaMax"] = TRB.Data.character.maxResource
		lookupLogic["$mana"] = snapshotData.attributes.resource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$resource"] = snapshotData.attributes.resource
		lookupLogic["$manaPercent"] = _manaPercent
		lookupLogic["$resourcePercent"] = _manaPercent
		lookupLogic["$casting"] = _castingMana

		local manaFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$mana", manaFormatted, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, manaFormatted)
			lookup["$mana"] = formatted
			lookup["$resource"] = formatted
		end
		if lookupChanged(prevState, "$casting", _castingMana, castingManaColor) then
			lookup["$casting"] = Color:WrapText(castingManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(_castingMana))
		end
		if lookupChanged(prevState, "$manaMax", TRB.Data.character.maxResource, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResource))
			lookup["$manaMax"] = formatted
			lookup["$resourceMax"] = formatted
		end
		local manaPercentFormatted = snapshotData.formatted.resourcePercent or ""
		if lookupChanged(prevState, "$manaPercent", manaPercentFormatted, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, manaPercentFormatted)
			lookup["$manaPercent"] = formatted
			lookup["$resourcePercent"] = formatted
		end
	end

	-- Block B: Essence ($essence, $comboPoints, $essenceRegenTime, $essenceMax, $comboPointsMax)
	if not activeVars or activeVars["$essence"] or activeVars["$comboPoints"]
		or activeVars["$essenceRegenTime"]
		or activeVars["$essenceMax"] or activeVars["$comboPointsMax"] then
		local _latency = TRB.Data.character.latency or 0
		local _essenceRegenTime = (1 - (snapshotData.attributes.essencePartial / 1000)) * snapshotData.attributes.essenceRegen - _latency
		if _essenceRegenTime < 0 then _essenceRegenTime = 0 end
		if snapshotData.attributes.resource2 == TRB.Data.character.maxResource2 then
			_essenceRegenTime = 0
		end

		lookupLogic["$essence"] = snapshotData.attributes.resource2
		lookupLogic["$comboPoints"] = snapshotData.attributes.resource2
		lookupLogic["$essenceRegenTime"] = _essenceRegenTime
		lookupLogic["$essenceMax"] = TRB.Data.character.maxResource2
		lookupLogic["$comboPointsMax"] = TRB.Data.character.maxResource2

		lookup["$essence"] = snapshotData.formatted.resource2 or ""
		lookup["$comboPoints"] = snapshotData.formatted.resource2 or ""
		if lookupChanged(prevState, "$essenceRegenTime", _essenceRegenTime) then
			lookup["$essenceRegenTime"] = TRB.Functions.BarText:TimerPrecision(_essenceRegenTime)
		end
		lookup["$essenceMax"] = TRB.Data.character.maxResource2
		lookup["$comboPointsMax"] = TRB.Data.character.maxResource2
	end

	-- Block C: Ebon Might ($ebonMightTime)
	if not activeVars or activeVars["$ebonMightTime"] then
		local ebonMightBuff = snapshotData.snapshots[spells.ebonMight.id].buff
		local _ebonMightActive = ebonMightBuff.isActive == true
		local properties = ebonMightBuff.customProperties
		local _ebonMightTime = properties.remaining
		local _ebonMightTimeText = properties.remainingText

		-- Secret when the Cooldown Manager has it and missing entirely when it does not, so logic
		-- never learns more than whether there is a value at all.
		lookupLogic["$ebonMightTime"] = _ebonMightActive and (_ebonMightTime ~= nil or _ebonMightTimeText ~= nil)

		local timeDisplay
		if not _ebonMightActive then
			timeDisplay = TRB.Functions.BarText:ZeroTimerText()
		elseif _ebonMightTime ~= nil then
			timeDisplay = TRB.Functions.BarText:TimerPrecision(_ebonMightTime)
		elseif _ebonMightTimeText ~= nil then
			-- Already formatted for us, and to the viewer's precision rather than ours.
			timeDisplay = _ebonMightTimeText
		else
			timeDisplay = TRB.Functions.BarText:UnknownTimerValue()
		end

		if lookupChanged(prevState, "$ebonMightTime", timeDisplay) then
			lookup["$ebonMightTime"] = timeDisplay
		end
	end

	-- Block D: Essence Burst ($essenceBurstTime, $essenceBurstStacks)
	if not activeVars or activeVars["$essenceBurstTime"] or activeVars["$essenceBurstStacks"] then
		local essenceBurstBuff = snapshotData.snapshots[spells.essenceBurst.id].buff
		local _essenceBurstActive = essenceBurstBuff.isActive == true
		local properties = essenceBurstBuff.customProperties
		local _essenceBurstStacks = properties.stacks
		local _essenceBurstTime = properties.remaining
		local _essenceBurstTimeText = properties.remainingText

		-- Both values are secret when the Cooldown Manager has them and missing entirely when it does
		-- not, so logic never learns more than whether there is a value at all.
		lookupLogic["$essenceBurstStacks"] = _essenceBurstActive and _essenceBurstStacks ~= nil
		lookupLogic["$essenceBurstTime"] = _essenceBurstActive and (_essenceBurstTime ~= nil or _essenceBurstTimeText ~= nil)

		-- A proc that is down is a known zero; one that is up with nothing tracking it is unknown.
		-- Memoized on the rendered string, so those two -- both nil underneath -- still repaint.
		local stacksDisplay
		if not _essenceBurstActive then
			stacksDisplay = "0"
		elseif _essenceBurstStacks ~= nil then
			stacksDisplay = string.format("%.0f", _essenceBurstStacks)
		else
			stacksDisplay = TRB.Functions.BarText:UnknownValue("0")
		end

		local timeDisplay
		if not _essenceBurstActive then
			timeDisplay = TRB.Functions.BarText:ZeroTimerText()
		elseif _essenceBurstTime ~= nil then
			timeDisplay = TRB.Functions.BarText:TimerPrecision(_essenceBurstTime)
		elseif _essenceBurstTimeText ~= nil then
			-- Already formatted for us, and to the viewer's precision rather than ours.
			timeDisplay = _essenceBurstTimeText
		else
			timeDisplay = TRB.Functions.BarText:UnknownTimerValue()
		end

		if lookupChanged(prevState, "$essenceBurstStacks", stacksDisplay) then
			lookup["$essenceBurstStacks"] = stacksDisplay
		end
		if lookupChanged(prevState, "$essenceBurstTime", timeDisplay) then
			lookup["$essenceBurstTime"] = timeDisplay
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function UpdateCastingResourceFinal_Devastation()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	snapshotData.casting.resourceFinal = snapshotData.casting.resourceRaw
end

--TODO: Remove?
local function UpdateCastingResourceFinal_Preservation()
	-- Do nothing for now
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	-- Do nothing for now
	snapshotData.casting.resourceFinal = snapshotData.casting.resourceRaw
end

local function UpdateCastingResourceFinal_Augmentation()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	snapshotData.casting.resourceFinal = snapshotData.casting.resourceRaw
end

---Handles UNIT_SPELLCAST_ events for the class
---@param event trbSpellCastType
---@param spellId integer
function TRB.Functions.Class:SpellCast(event, spellId, ...)
	local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local casting = snapshotData.casting
	local currentTime = GetTime()

	if TRB.Data.character.specId == 1 then
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]
		local snapshots = snapshotData.snapshots
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"  then
			casting:SnapshotManaSpell()
			UpdateCastingResourceFinal_Devastation()
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			if spellId == spells.dragonrage.id then
				snapshots[spells.dragonrage.id].buff:InitializeCustom(spells.dragonrage.duration, currentTime)
				snapshots[spells.dragonrage.id].buff.attributes["empoweredCasts"] = 0
				-- Animosity rebases the buff's duration on each extension; the bar scales against the whole buff.
				snapshots[spells.dragonrage.id].buff.attributes["startTime"] = currentTime
			end
		elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
			if snapshots[spells.dragonrage.id].buff.isActive and talents:IsTalentActive(spells.animosity) then
				local success = ...
				if success and (spellId == spells.fireBreath.id or spellId == spells.fireBreath.attributes.id2 or spellId == spells.eternitySurge.id or spellId == spells.eternitySurge.talentId) then
					local mod = spells.animosity.attributes.durationPerCastMod ^ (snapshots[spells.dragonrage.id].buff.attributes["empoweredCasts"] or 0)
					local increasedDuration = mod * spells.animosity.attributes.durationMod
					snapshots[spells.dragonrage.id].buff:AddTimeOrInitializeCustom(increasedDuration, currentTime)
					snapshots[spells.dragonrage.id].buff.attributes["empoweredCasts"] = (snapshots[spells.dragonrage.id].buff.attributes["empoweredCasts"] or 0) + 1
				end
			end
		end
	elseif TRB.Data.character.specId == 2 then
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" or event == "UNIT_SPELLCAST_EMPOWER_START" then
			casting:SnapshotManaSpell()
			UpdateCastingResourceFinal_Preservation()
		elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
		end
	elseif TRB.Data.character.specId == 3 then
		if event == "UNIT_SPELLCAST_EMPOWER_START" or event == "UNIT_SPELLCAST_START" then
			casting:SnapshotManaSpell()
			UpdateCastingResourceFinal_Augmentation()
		else
			casting:Reset()
		end
	end
end

---Is an Essence Burst button glowing, leaving out the one a hide event names?
---@param glowButtons table<integer, boolean>
---@param exceptSpellId integer?
---@return boolean
local function IsEssenceBurstButtonLit(glowButtons, exceptSpellId)
	local IsSpellOverlayed = C_SpellActivationOverlay.IsSpellOverlayed
	for buttonId in pairs(glowButtons) do
		if buttonId ~= exceptSpellId and IsSpellOverlayed(buttonId) then
			return true
		end
	end
	return false
end

---Sets Essence Burst up or down from its buttons' glow, the one plain sign of the proc in combat.
---@param snapshotData TRB.Classes.SnapshotData
---@param essenceBurstBuff TRB.Classes.SnapshotBuff
---@param isGlowing boolean
local function SetEssenceBurstGlow(snapshotData, essenceBurstBuff, isGlowing)
	if isGlowing then
		-- Gated on the sound flag alone rather than on isActive, which the Cooldown Manager
		-- may already have set from the same proc a tick earlier.
		local specSettings = TRB.Data.settings.evoker[TRB.Data.character.specName]
		TRB.Functions.AudioCues:FireOnEvent(specSettings, snapshotData, "essenceBurst")

		-- No stacks or duration knowable from a glow; active until it ends.
		essenceBurstBuff:InitializeCustomSimple(true)
	else
		essenceBurstBuff:Reset()
		TRB.Functions.AudioCues:ResetLatch(snapshotData, "essenceBurst")
	end
	TRB.Data.lookupDirty = true
end

---Reads the glow itself after a loading screen, which can pass with the proc gained or gone and no glow event.
local function SyncEssenceBurstGlow()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells|TRB.Classes.Mainline.Evoker.PreservationSpells|TRB.Classes.Mainline.Evoker.AugmentationSpells]]
	local essenceBurstSnapshot = snapshotData.snapshots[spells.essenceBurst.id]
	if essenceBurstSnapshot == nil then return end

	local isGlowing = IsEssenceBurstButtonLit(spells.essenceBurst.attributes.glowButtons, nil)
	if isGlowing ~= (essenceBurstSnapshot.buff.isActive == true) then
		SetEssenceBurstGlow(snapshotData, essenceBurstSnapshot.buff, isGlowing)
	end
end

---Updates data based on spell events
local function HandleSpellEvents(self, event, ...)
	-- Essence Burst lights the buttons it makes free. The screen overlay's spell id is a secret in combat.
	local spellId = ...
	if issecretvalue(spellId) then return end

	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells|TRB.Classes.Mainline.Evoker.PreservationSpells|TRB.Classes.Mainline.Evoker.AugmentationSpells]]
	local essenceBurstSpell = spells.essenceBurst
	if essenceBurstSpell == nil then return end
	local glowButtons = essenceBurstSpell.attributes.glowButtons
	if not glowButtons[spellId] then return end

	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local essenceBurstSnapshot = snapshotData.snapshots[essenceBurstSpell.id]
	if essenceBurstSnapshot == nil then return end

	if event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
		SetEssenceBurstGlow(snapshotData, essenceBurstSnapshot.buff, true)
	elseif not IsEssenceBurstButtonLit(glowButtons, spellId) then
		-- Each lit button sends its own hide; the proc is over once none is left lit.
		SetEssenceBurstGlow(snapshotData, essenceBurstSnapshot.buff, false)
	end
end


local spellEventFrame = CreateFrame("Frame")
spellEventFrame:SetScript("OnEvent", HandleSpellEvents)

function TRB.Functions.Class:EnableEvents()
	spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
	spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
end

function TRB.Functions.Class:DisableEvents()
	spellEventFrame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
	spellEventFrame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
end

local function UpdateSnapshot()
	Character:UpdateSnapshot()
	local currentTime = GetTime()
end

---Refreshes Essence Burst from the Cooldown Manager. All 3 specs share the proc under their own
---buff id, so the caller supplies its spell data.
---@param spells TRB.Classes.Mainline.Evoker.DevastationSpells|TRB.Classes.Mainline.Evoker.PreservationSpells|TRB.Classes.Mainline.Evoker.AugmentationSpells
local function UpdateEssenceBurst(spells)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local essenceBurstBuff = snapshotData.snapshots[spells.essenceBurst.id].buff
	local properties = essenceBurstBuff.customProperties
	properties.stacks = nil
	properties.remaining = nil
	properties.remainingText = nil

	-- Pinned to the buff viewers, which describe the aura -- a cooldown viewer would describe the cast.
	local cdm = TRB.Functions.CooldownManager
	local trackedId = cdm:ResolveTrackedSpellId(cdm.SourceGroup.BUFF, spells.essenceBurst.id)
	if trackedId == nil then
		-- Nothing tracking it, so the button glow is the only signal left. It carries no
		-- stacks or duration, which is what the bar text renders as "??".
		return
	end

	-- Once the Cooldown Manager holds the buff it is authoritative: its item follows the real aura,
	-- while the glow stays lit unchanged across refreshes and stack changes. The applications
	-- read doubles as the up-signal, since Blizzard drops the cached record the moment the aura ends.
	local wasActive = essenceBurstBuff.isActive
	local stacksOk, stacks = cdm:Read(trackedId, cdm.Signal.APPLICATIONS, cdm.SourceGroup.BUFF)
	if stacksOk then
		properties.stacks = stacks
		essenceBurstBuff:InitializeCustomSimple(true)

		-- The bar viewer is the only one where Blizzard subtracts expiry from now. Elsewhere the best
		-- on offer is the countdown it already formatted, empty while that viewer's timers are off.
		local remainingOk, remaining = cdm:Read(trackedId, cdm.Signal.REMAINING, cdm.SourceKind.BUFF_BAR)
		if remainingOk then
			properties.remaining = remaining
		else
			local textOk, remainingText = cdm:Read(trackedId, cdm.Signal.REMAINING_TEXT, cdm.SourceGroup.BUFF)
			if textOk and remainingText ~= nil and (issecretvalue(remainingText) or remainingText ~= "") then
				properties.remainingText = remainingText
			end
		end
	elseif wasActive then
		essenceBurstBuff:Reset()
		-- The glow arms the sound and its hide event disarms it; rearm here when the Cooldown
		-- Manager is the one that sees the buff end.
		TRB.Functions.AudioCues:ResetLatch(snapshotData, "essenceBurst")
	end

	if wasActive ~= essenceBurstBuff.isActive then
		TRB.Data.lookupDirty = true
	end
end

---Refreshes Ebon Might from the Cooldown Manager. Its duration scales with Mastery and Sands of Time
---extends it per cast, so the live aura is the only place the real timing exists.
---@param spells TRB.Classes.Mainline.Evoker.AugmentationSpells
local function UpdateEbonMight(spells)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local ebonMightBuff = snapshotData.snapshots[spells.ebonMight.id].buff
	local properties = ebonMightBuff.customProperties
	properties.remaining = nil
	properties.remainingText = nil

	local wasActive = ebonMightBuff.isActive

	-- Pinned to the buff viewers, which describe the aura -- a cooldown viewer would describe the
	-- cast. The talent and the buff it applies are separate ids, so offer both.
	local cdm = TRB.Functions.CooldownManager
	local trackedId = cdm:ResolveTrackedSpellId(cdm.SourceGroup.BUFF, spells.ebonMight.id, spells.ebonMight.talentId)
	snapshotData.attributes.ebonMightTrackedId = trackedId

	if trackedId ~= nil and cdm:IsLive(trackedId, cdm.SourceGroup.BUFF) then
		ebonMightBuff:InitializeCustomSimple(false)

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
		ebonMightBuff:Reset()
	end

	-- Plain (non-secret) up/down flag: everything downstream that has to branch on Ebon Might reads
	-- this rather than the secret remaining.
	snapshotData.attributes.ebonMightActive = ebonMightBuff.isActive == true

	if wasActive ~= ebonMightBuff.isActive then
		TRB.Data.lookupDirty = true
	end
end

local function UpdateSnapshot_Devastation()
	UpdateSnapshot()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]

	local currentTime = GetTime()

	UpdateEssenceBurst(spells)
end

local function UpdateSnapshot_Preservation()
	local currentTime = GetTime()
	UpdateSnapshot()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]
	---@type table<integer, TRB.Classes.Snapshot>
	local snapshots = TRB.Data.snapshotData.snapshots

	UpdateEssenceBurst(spells)
end

local function UpdateSnapshot_Augmentation()
	UpdateSnapshot()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.AugmentationSpells]]
	---@type table<integer, TRB.Classes.Snapshot>
	local snapshots = TRB.Data.snapshotData.snapshots

	local currentTime = GetTime()

	UpdateEssenceBurst(spells)

	if spells.ebonMight ~= nil and snapshots[spells.ebonMight.id] ~= nil then
		UpdateEbonMight(spells)
	end
end

---Updates Essence bar nodes with current values and colors
---@param specSettings table # The spec-specific settings
---@param specCacheSettings table # The spec cache settings
---@param essenceOverrides table? # Optional { bar = color?, border = color?, background = color? } from indicator system
local function UpdateEssence(specSettings, specCacheSettings, essenceOverrides)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha = Color:GetRGBAFromString(specSettings.colors.comboPoints.background.color, true)
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	if essenceOverrides and essenceOverrides.background then
		cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha = Color:GetRGBAFromString(essenceOverrides.background, true)
	end

	local barOverrideActive = essenceOverrides and essenceOverrides.bar
	local regeneratingColor = specSettings.colors.comboPoints.regenerating

	for x = 1, TRB.Data.character.maxResource2 do
		local cpBorderColor = (essenceOverrides and essenceOverrides.border) or specSettings.colors.comboPoints.border.color
		local cpColor = (barOverrideActive) or specSettings.colors.comboPoints.base

		local essenceValue = 0
		if snapshotData.attributes.resource2 >= x then
			essenceValue = 1000
			-- Color logic for penultimate/final (only when no indicator bar override)
			if not barOverrideActive then
				if (specSettings.comboPoints.sameColor and snapshotData.attributes.resource2 == (TRB.Data.character.maxResource2 - 1)) or (not specSettings.comboPoints.sameColor and x == (TRB.Data.character.maxResource2 - 1)) then
					cpColor = specSettings.colors.comboPoints.penultimate
				elseif (specSettings.comboPoints.sameColor and snapshotData.attributes.resource2 == TRB.Data.character.maxResource2) or x == TRB.Data.character.maxResource2 then
					cpColor = specSettings.colors.comboPoints.final
				end
			end
		elseif snapshotData.attributes.resource2 + 1 == x then
			essenceValue = snapshotData.attributes.essencePartial or UnitPartialPower("player", Enum.PowerType.Essence)
			if not barOverrideActive and essenceValue > 0 and essenceValue < 1000 then
				if regeneratingColor and regeneratingColor.enabled then
					cpColor = regeneratingColor
				elseif x == (TRB.Data.character.maxResource2 - 1) then
					cpColor = specSettings.colors.comboPoints.penultimate
				elseif x == TRB.Data.character.maxResource2 then
					cpColor = specSettings.colors.comboPoints.final
				end
			end
		end

		if barGroups and barGroups.secondary then
			local essenceNode = barGroups.secondary:GetNode(x)
			if essenceNode then
				Bar:SetBarNodeValue(specCacheSettings, nodeKeys.essence[x], essenceNode, essenceValue, 1000)
				essenceNode:SetBorderColor(cpBorderColor)
				TRB.Functions.Color:ApplyFillColor(essenceNode, cpColor)
				essenceNode:SetBackgroundColor(cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha)
				Bar:ApplyNodeIndicators(essenceNode, "essences")
			end
		end
	end
end


-- Each spec's built-in indicators by the talents they can't be met without (any one will do), or false for never.
local indicatorGates = {
	devastation = {
		dragonrageEnd = "dragonrage",
		dragonrage = "dragonrage",
	},
	preservation = {
		innervate = false,
		essenceBurst = { "essenceBurst", "sparkOfInsight", "essenceWell" },
	},
	augmentation = {
		ebonMight = "ebonMight",
		essenceBurst = { "essenceBurst", "anachronism" },
	},
}

-- Reused per-tick scratch tables for UpdateResourceBar (see conditionMap/barColorMap sites).
-- Held in one table so UpdateResourceBar gains a single upvalue rather than one per site.
local scratch = {
	-- Shared by the specs' indicator calls; only one runs per tick.
	gateState1 = Color:NewIndicatorGateState(),
	conditionMap1 = {},
	manaBarColors1 = {},
	essenceColors1 = {},
	dragonrageColors1 = {},
	barColorMap1 = {},
	conditionMap2 = {},
	manaBarColors2 = {},
	essenceColors2 = {},
	barColorMap2 = {},
	conditionMap3 = {},
	manaBarColors3 = {},
	essenceColors3 = {},
	ebonMightColors1 = {},
	barColorMap3 = {},
}

-- Kept at module scope so UpdateResourceBar creates no closures each tick.
local function UpdateEssenceOuter(specSettings, specCacheSettings, essenceOverrides)
	local refreshTextEssence = false
	
	if not specSettings.displayBar.secondary.neverShow then
		refreshTextEssence = true
		UpdateEssence(specSettings, specCacheSettings, essenceOverrides)
	end

	return refreshTextEssence
end

local function UpdateResourceBar()
	local currentTime = GetTime()
	local refreshText = false
	local coreSettings = TRB.Data.settings.core
	local classSettings = TRB.Data.settings.evoker
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
	local primaryNode = barGroups and barGroups.primary and barGroups.primary:GetNode(1)

	-- Always call HideResourceBar first to ensure visibility is correctly determined
	-- even if we return early due to missing data
	Bar:HideResourceBar()

	if TRB.Data.character.maxResource == nil or TRB.Data.character.maxResource2 == nil then
		return
	end

	if snapshotData.attributes == nil or snapshotData.attributes.resourceModified == nil or snapshotData.attributes.resource2 == nil then
		return
	end

	if TRB.Data.character.specId == 1 then
		local specSettings = classSettings.devastation
		local specCacheSettings = TRB.Data.specCache.evoker_devastation.settings
		UpdateSnapshot_Devastation()

		if snapshotData.attributes.isTracking then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]
			local barColor = specSettings.colors.bar.base
			local barBorderColor = specSettings.colors.bar.border.color
			local barBackgroundColor = specSettings.colors.bar.background.color

			local dragonrageBarColors = specSettings.colors.bars and specSettings.colors.bars.dragonrage

			-- Indicator color system
			local sharedColors = specSettings.colors.shared
			local indicatorColors = sharedColors and sharedColors.indicatorColors

			-- Precompute dragonrage end timing threshold
			local dragonrageBuff = snapshots[spells.dragonrage.id].buff
			local dragonrageActive = dragonrageBuff.isActive
			local dragonrageTimeLeft = 0
			local dragonrageEndMet = false
			if dragonrageActive then
				dragonrageTimeLeft = dragonrageBuff:GetRemainingTime(currentTime)
				local timeThreshold = 0
				if specSettings.endOf.dragonrage.mode == "gcd" then
					local gcd = Character:GetCurrentGCDTime()
					timeThreshold = gcd * specSettings.endOf.dragonrage.gcdsMax
				elseif specSettings.endOf.dragonrage.mode == "time" then
					timeThreshold = specSettings.endOf.dragonrage.timeMax
				end
				dragonrageEndMet = dragonrageTimeLeft <= timeThreshold
			end

			local conditionMap = scratch.conditionMap1
			wipe(conditionMap)
			local unavailable = Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates.devastation, spells, talents)
			conditionMap.dragonrageEnd = dragonrageActive and dragonrageEndMet
			conditionMap.dragonrage = dragonrageActive
			conditionMap.essenceBurst = snapshots[spells.essenceBurst.id].buff.isActive

			-- Color targets: barKey -> elementKey -> current color
			local manaBarColors = scratch.manaBarColors1
			wipe(manaBarColors)
			manaBarColors.bar = barColor
			manaBarColors.border = barBorderColor
			manaBarColors.background = barBackgroundColor
			local essenceColors = scratch.essenceColors1
			wipe(essenceColors)
			local dragonrageColors = scratch.dragonrageColors1
			wipe(dragonrageColors)
			dragonrageColors.bar = dragonrageBarColors and dragonrageBarColors.bar
			dragonrageColors.border = dragonrageBarColors and dragonrageBarColors.border.color
			dragonrageColors.background = dragonrageBarColors and dragonrageBarColors.background.color
			local barColorMap = scratch.barColorMap1
			wipe(barColorMap)
			barColorMap.manaBar = manaBarColors
			barColorMap.essences = essenceColors
			barColorMap.dragonrageBar = dragonrageColors

			-- Apply flat indicator colors (priority order, last writer wins)
			TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, nil, unavailable)

			-- Read final mana bar colors from the color map
			barColor = manaBarColors.bar
			barBorderColor = manaBarColors.border
			barBackgroundColor = manaBarColors.background

			if not specSettings.displayBar.primary.neverShow and primaryNode then
				refreshText = true
				local targetData = snapshotData.targetData
				local target = targetData.targets[targetData.currentTargetGuid]
				local currentResource = snapshotData.attributes.resourceModified

				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "manaBar")
				Bar:ClearPrimaryPulse(barGroups)

				primaryNode:SetBorderColor(barBorderColor)
				TRB.Functions.Color:ApplyFillColor(primaryNode, barColor)
				primaryNode:SetBackgroundColorFromString(barBackgroundColor)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			-- Update Dragonrage bar
			if specSettings.displayBar.dragonrage ~= nil and not specSettings.displayBar.dragonrage.neverShow then
				refreshText = true
				local dragonrageNode = barGroups and barGroups.dragonrage and barGroups.dragonrage:GetNode(1)
				if dragonrageNode then
					if dragonrageBarColors then
						TRB.Functions.Color:ApplyFillColor(dragonrageNode, dragonrageColors.bar)
						dragonrageNode:SetBorderColor(dragonrageColors.border)
						dragonrageNode:SetBackgroundColorFromString(dragonrageColors.background)
						Bar:ApplyNodeIndicators(dragonrageNode, "dragonrageBar")
					end

					-- Read after GetRemainingTime above: an expired buff resets and drops its start time.
					local dragonrageStartTime = dragonrageBuff.attributes["startTime"]
					if dragonrageBuff.isActive and dragonrageStartTime ~= nil then
						dragonrageNode:SetMinMax(0, dragonrageBuff.endTime - dragonrageStartTime)
						dragonrageNode:SetValue(dragonrageTimeLeft)
					else
						dragonrageNode:SetMinMax(0, 1)
						dragonrageNode:SetValue(0)
					end
				end
			end

			refreshText = UpdateEssenceOuter(specSettings, specCacheSettings, essenceColors) or refreshText

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
		end

		-- Essence threshold audio cues (independent of bar visibility)
		TRB.Functions.AudioCues:UpdateCounter(specSettings, snapshotData, "essence", snapshotData.attributes.resource2)

		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 2 then
		local specSettings = classSettings.preservation
		local specCacheSettings = TRB.Data.specCache.evoker_preservation.settings
		UpdateSnapshot_Preservation()

		if snapshotData.attributes.isTracking then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]
			local barColor = specSettings.colors.bar.base
			local barBorderColor = specSettings.colors.bar.border.color
			local barBackgroundColor = specSettings.colors.bar.background.color

			-- Indicator color system
			local sharedColors = specSettings.colors.shared
			local indicatorColors = sharedColors and sharedColors.indicatorColors

			local conditionMap = scratch.conditionMap2
			wipe(conditionMap)
			local unavailable = Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates.preservation, spells, talents)
			conditionMap.innervate = false
			conditionMap.essenceBurst = snapshots[spells.essenceBurst.id].buff.isActive

			-- Color targets: barKey -> elementKey -> current color
			local manaBarColors = scratch.manaBarColors2
			wipe(manaBarColors)
			manaBarColors.bar = barColor
			manaBarColors.border = barBorderColor
			manaBarColors.background = barBackgroundColor
			local essenceColors = scratch.essenceColors2
			wipe(essenceColors)
			local barColorMap = scratch.barColorMap2
			wipe(barColorMap)
			barColorMap.manaBar = manaBarColors
			barColorMap.essences = essenceColors

			-- Apply flat indicator colors (priority order, last writer wins)
			TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, nil, unavailable)

			-- Read final mana bar colors from the color map
			barColor = manaBarColors.bar
			barBorderColor = manaBarColors.border
			barBackgroundColor = manaBarColors.background

			if not specSettings.displayBar.primary.neverShow and primaryNode then
				refreshText = true
				local currentResource = snapshotData.attributes.resourceModified

				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "manaBar")
				primaryNode:SetBorderColor(barBorderColor)
				TRB.Functions.Color:ApplyFillColor(primaryNode, barColor)
				primaryNode:SetBackgroundColorFromString(barBackgroundColor)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			refreshText = UpdateEssenceOuter(specSettings, specCacheSettings, essenceColors) or refreshText

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
		end

		-- Essence threshold audio cues (independent of bar visibility)
		TRB.Functions.AudioCues:UpdateCounter(specSettings, snapshotData, "essence", snapshotData.attributes.resource2)

		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 3 then
		local specSettings = classSettings.augmentation
		local specCacheSettings = TRB.Data.specCache.evoker_augmentation.settings
		UpdateSnapshot_Augmentation()

		if snapshotData.attributes.isTracking then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.AugmentationSpells]]
			local barColor = specSettings.colors.bar.base
			local barBorderColor = specSettings.colors.bar.border.color
			local barBackgroundColor = specSettings.colors.bar.background.color

			local ebonMightBarColors = specSettings.colors.bars and specSettings.colors.bars.ebonMight
			-- The whole entry, not just its string: ApplyFillColor only reaches its gradient branch for a
			-- table, the same way the primary bar's base color is passed.
			local ebonMightBarColor = ebonMightBarColors and ebonMightBarColors.bar
			local ebonMightBorderColor = ebonMightBarColors and ebonMightBarColors.border.color
			local ebonMightBackgroundColor = ebonMightBarColors and ebonMightBarColors.background.color

			-- Indicator color system
			local sharedColors = specSettings.colors.shared

			local cdm = TRB.Functions.CooldownManager
			local ebonMightTrackedId = snapshotData.attributes.ebonMightTrackedId
			local ebonMightActive = snapshotData.attributes.ebonMightActive == true

			local conditionMap = scratch.conditionMap3
			wipe(conditionMap)
			local unavailable = Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates.augmentation, spells, talents)
			-- Ebon Might is read from the Cooldown Manager, so it is unavailable while it isn't tracked there.
			Color:MarkIndicatorUnavailable(scratch.gateState1, "ebonMight", ebonMightTrackedId == nil)
			conditionMap.ebonMight = ebonMightActive
			conditionMap.essenceBurst = snapshots[spells.essenceBurst.id].buff.isActive

			-- Color targets: barKey -> elementKey -> current color
			local manaBarColors = scratch.manaBarColors3
			wipe(manaBarColors)
			manaBarColors.bar = barColor
			manaBarColors.border = barBorderColor
			manaBarColors.background = barBackgroundColor
			local essenceColors = scratch.essenceColors3
			wipe(essenceColors)
			local ebonMightColors = scratch.ebonMightColors1
			wipe(ebonMightColors)
			ebonMightColors.bar = ebonMightBarColor
			ebonMightColors.border = ebonMightBorderColor
			ebonMightColors.background = ebonMightBackgroundColor
			local barColorMap = scratch.barColorMap3
			wipe(barColorMap)
			barColorMap.manaBar = manaBarColors
			barColorMap.essences = essenceColors
			barColorMap.ebonMight = ebonMightColors

			-- Apply flat indicator colors (priority order, last writer wins)
			TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, nil, unavailable)

			-- Read final mana bar colors from the color map
			barColor = manaBarColors.bar
			barBorderColor = manaBarColors.border
			barBackgroundColor = manaBarColors.background

			if not specSettings.displayBar.primary.neverShow and primaryNode then
				refreshText = true
				local targetData = snapshotData.targetData
				local target = targetData.targets[targetData.currentTargetGuid]
				local currentResource = snapshotData.attributes.resourceModified

				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, currentResource)
				Bar:ApplyNodeIndicators(primaryNode, "manaBar")
				Bar:ClearPrimaryPulse(barGroups)

				primaryNode:SetBorderColor(barBorderColor)
				TRB.Functions.Color:ApplyFillColor(primaryNode, barColor)
				primaryNode:SetBackgroundColorFromString(barBackgroundColor)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
			end

			-- Update Ebon Might bar
			if specSettings.displayBar.ebonMight ~= nil and not specSettings.displayBar.ebonMight.neverShow then
				refreshText = true
				local ebonMightNode = barGroups and barGroups.ebonMight and barGroups.ebonMight:GetNode(1)
				if ebonMightNode then
					-- Colors first: the engine fill mirrors this node's art, so it would otherwise trail
					-- a color change by a frame.
					if ebonMightBarColors then
						TRB.Functions.Color:ApplyFillColor(ebonMightNode, ebonMightColors.bar)
						ebonMightNode:SetBorderColor(ebonMightColors.border)
						ebonMightNode:SetBackgroundColorFromString(ebonMightColors.background)
						Bar:ApplyNodeIndicators(ebonMightNode, "ebonMight")
					end

					TRB.Functions.AuraEngine:SetText(ebonMightNode, TRB.Functions.BarText:GetEngineTimerStyle(specCacheSettings.displayText, "EbonMightBar"))

					-- Mastery scales the duration and Sands of Time extends it, so only the live aura
					-- knows the timing. The Cooldown Manager fallback needs a Tracked Bars entry.
					if not TRB.Functions.AuraEngine:Attach(ebonMightNode, "player", "HELPFUL",
						spells.ebonMight.id, spells.ebonMight.talentId) then
						if ebonMightTrackedId == nil or not ebonMightActive
							or not cdm:ApplyToBarNode(ebonMightNode, ebonMightTrackedId) then
							ebonMightNode:SetMinMax(0, 1)
							ebonMightNode:SetValue(0)
						end
					end
				end
			end

			refreshText = UpdateEssenceOuter(specSettings, specCacheSettings, essenceColors) or refreshText

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
		end

		-- Essence threshold audio cues (independent of bar visibility)
		TRB.Functions.AudioCues:UpdateCounter(specSettings, snapshotData, "essence", snapshotData.attributes.resource2)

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
		specCache.evoker_devastation.talents:GetTalents()
		FillSpellData_Devastation()
		Character:LoadFromSpecializationCache(specCache.evoker_devastation)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()
		local targetData = TRB.Data.snapshotData.targetData		

		TRB.Functions.RefreshLookupData = RefreshLookupData_Devastation
		Bar:UpdateSanityCheckValues(specCache.evoker_devastation.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#dragonrage"] = spells.dragonrage.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		if TRB.Data.barConstructedForSpec ~= "evoker_devastation" then
			talents = specCache.evoker_devastation.talents
			TRB.Functions.Class:EventRegistration()
			TRB.Data.barConstructedForSpec = "evoker_devastation"
			ConstructResourceBar(specCache.evoker_devastation.settings)
		end
	elseif TRB.Data.character.specId == 2 then
		specCache.evoker_preservation.talents:GetTalents()
		FillSpellData_Preservation()
		Character:LoadFromSpecializationCache(specCache.evoker_preservation)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]

		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Preservation
		Bar:UpdateSanityCheckValues(specCache.evoker_preservation.settings)

		local lookup = TRB.Data.lookup or {}
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		if TRB.Data.barConstructedForSpec ~= "evoker_preservation" then
			talents = specCache.evoker_preservation.talents
			TRB.Functions.Class:EventRegistration()
			TRB.Data.barConstructedForSpec = "evoker_preservation"
			ConstructResourceBar(specCache.evoker_preservation.settings)
		end
	elseif TRB.Data.character.specId == 3 then
		specCache.evoker_augmentation.talents:GetTalents()
		FillSpellData_Augmentation()
		Character:LoadFromSpecializationCache(specCache.evoker_augmentation)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.AugmentationSpells]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()
		local targetData = TRB.Data.snapshotData.targetData
		
		TRB.Functions.RefreshLookupData = RefreshLookupData_Augmentation
		Bar:UpdateSanityCheckValues(specCache.evoker_augmentation.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#ebonMight"] = spells.ebonMight.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		if TRB.Data.barConstructedForSpec ~= "evoker_augmentation" then
			talents = specCache.evoker_augmentation.talents
			TRB.Functions.Class:EventRegistration()
			TRB.Data.barConstructedForSpec = "evoker_augmentation"
			ConstructResourceBar(specCache.evoker_augmentation.settings)
		end
	else
		TRB.Data.barConstructedForSpec = nil
	end

	if TRB.Data.barConstructedForSpec ~= nil then
		TRB.Functions.Aura:ClearAuraInstanceIds()
	end
	
	TRB.Functions.Class:EventRegistration()

	if TRB.Data.barConstructedForSpec ~= nil then
		SyncEssenceBurstGlow()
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
	classId = 13,
	specCache = specCache,
	FillSpecializationCache = FillSpecializationCache,
	SwitchSpec = SwitchSpec,
	ConstructResourceBar = ConstructResourceBar,
	fillSpellData = { FillSpellData_Devastation, FillSpellData_Preservation, FillSpellData_Augmentation },
})

function TRB.Functions.Class:CheckCharacter()
	local specId = TRB.Flavor.GetSpecializationIndex()
	if specId ~= TRB.Data.character.specId then
		SwitchSpec()
	end
	Character:CheckCharacter()
	TRB.Data.character.className = "evoker"
	TRB.Data.character.maxResource = UnitPowerMax("player", TRB.Data.resource, true)
	TRB.Data.character.maxResourceUnmodified = UnitPowerMax("player", TRB.Data.resource, false)
	TRB.Data.character.maxResource2 = 1
	TRB.Data.resource2 = Enum.PowerType.Essence
	local maxComboPoints = UnitPowerMax("player", TRB.Data.resource2)
	local sharedSettings = nil
	if TRB.Data.character.specId == 1 then
		TRB.Data.character.specName = "devastation"
		TRB.Data.character.compositeKey = "evoker_devastation"
		sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
	elseif TRB.Data.character.specId == 2 then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]
		TRB.Data.character.specName = "preservation"
		TRB.Data.character.compositeKey = "evoker_preservation"
		sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
	elseif TRB.Data.character.specId == 3 then
		TRB.Data.character.specName = "augmentation"
		TRB.Data.character.compositeKey = "evoker_augmentation"
		sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
	end

	if sharedSettings ~= nil then
		--if maxComboPoints ~= TRB.Data.character.maxResource2 then
			TRB.Data.character.maxResource2 = maxComboPoints
			if TRB.Frames.barGroups and TRB.Frames.barGroups.primary then
				Bar:SetPosition(sharedSettings, TRB.Frames.barGroups.primary:GetContainerFrame())
			end
		--end
	end
end

function TRB.Functions.Class:EventRegistration()
	TRB.Functions.Class:EnableEvents()
	if TRB.Data.character.specId == 1 and TRB.Data.settings.core.enabled.evoker.devastation then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Mana
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = Enum.PowerType.Essence
		TRB.Data.resource2Factor = 1
	elseif TRB.Data.character.specId == 2 and TRB.Data.settings.core.enabled.evoker.preservation then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Mana
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = Enum.PowerType.Essence
		TRB.Data.resource2Factor = 1
	elseif TRB.Data.character.specId == 3 and TRB.Data.settings.core.enabled.evoker.augmentation then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Mana
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = Enum.PowerType.Essence
		TRB.Data.resource2Factor = 1
	else -- This should never happen
		TRB.Data.specSupported = false
		TRB.Functions.Class:DisableEvents()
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

		local hasDragonrage = TRB.Data.character.specId == 1
		local hasEbonMight = TRB.Data.character.specId == 3

		local entries = TRB.Functions.BarVisibility:BeginEntries()
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.primary, sharedSettings and sharedSettings.displayBar.primary, true, 1, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.secondary, sharedSettings and sharedSettings.displayBar.secondary, true, TRB.Data.character.maxResource2, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.dragonrage, sharedSettings and sharedSettings.displayBar.dragonrage, hasDragonrage, 1, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.ebonMight, sharedSettings and sharedSettings.displayBar.ebonMight, hasEbonMight, 1, nil)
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
	if snapshotData and snapshotData.attributes then
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
		if spells and spells.essenceBurst and snapshotData.snapshots then
			local essenceBurstSnapshot = snapshotData.snapshots[spells.essenceBurst.id]
			if essenceBurstSnapshot ~= nil then
				essenceBurstSnapshot.buff:Reset()
			end
		end
	end
end

local specValidVars
do
	local castingFn = function()
		local c = TRB.Data.snapshotData.casting
		return c.resourceRaw ~= nil and c.resourceRaw ~= 0
	end
	local essenceRegenFn = function()
		return TRB.Data.snapshotData.attributes.resource2 < TRB.Data.character.maxResource2
	end
	-- Both go false the moment the value is unknown, matching the "??" the text renders: a conditional
	-- must not read as satisfied on the strength of a number we could not obtain.
	local essenceBurstTimeFn = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
		if spells == nil or spells.essenceBurst == nil then
			return false
		end
		local snap = TRB.Data.snapshotData.snapshots[spells.essenceBurst.id]
		if snap == nil or snap.buff.isActive ~= true then
			return false
		end
		return snap.buff.customProperties.remaining ~= nil or snap.buff.customProperties.remainingText ~= nil
	end
	local essenceBurstStacksFn = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
		if spells == nil or spells.essenceBurst == nil then
			return false
		end
		local snap = TRB.Data.snapshotData.snapshots[spells.essenceBurst.id]
		return snap ~= nil and snap.buff.isActive == true and snap.buff.customProperties.stacks ~= nil
	end
	local common = {
		["$casting"] = castingFn,
		["$resource"] = false, ["$mana"] = false,
		["$resourcePercent"] = false, ["$manaPercent"] = false,
		["$resourceMax"] = true, ["$manaMax"] = true,
		["$comboPoints"] = true, ["$essence"] = true,
		["$essenceRegenTime"] = essenceRegenFn,
		["$comboPointsMax"] = true, ["$essenceMax"] = true,
		["$health"] = true, ["$healthMax"] = true, ["$healthPercent"] = true,
		["$absorb"] = true, ["$incomingHeal"] = true, ["$healAbsorb"] = true,
		["$essenceBurstTime"] = essenceBurstTimeFn,
		["$essenceBurstStacks"] = essenceBurstStacksFn,
	}
	-- Devastation
	local devastation = {}
	for k, v in pairs(common) do devastation[k] = v end
	devastation["$dragonrageTime"] = function()
		local spells = TRB.Data.spellsData.spells
		return TRB.Data.snapshotData.snapshots[spells.dragonrage.id].buff.isActive
	end
	-- Augmentation
	local augmentation = {}
	for k, v in pairs(common) do augmentation[k] = v end
	augmentation["$ebonMightTime"] = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
		if spells == nil or spells.ebonMight == nil then
			return false
		end
		local snap = TRB.Data.snapshotData.snapshots[spells.ebonMight.id]
		if snap == nil or snap.buff.isActive ~= true then
			return false
		end
		return snap.buff.customProperties.remaining ~= nil or snap.buff.customProperties.remainingText ~= nil
	end

	specValidVars = { [1] = devastation, [2] = common, [3] = augmentation }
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
	elseif relativeToFrame == "DragonrageBar" then
		if barGroups and barGroups.dragonrage then
			local dragonrageNode = barGroups.dragonrage:GetNode(1)
			if dragonrageNode then
				local isVisible = barGroups.dragonrage.isVisible and dragonrageNode.isVisible
				return dragonrageNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	elseif relativeToFrame == "EbonMightBar" then
		if barGroups and barGroups.ebonMight then
			local ebonMightNode = barGroups.ebonMight:GetNode(1)
			if ebonMightNode then
				local isVisible = barGroups.ebonMight.isVisible and ebonMightNode.isVisible
				return ebonMightNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	elseif relativeToFrame ~= nil then
		local comboPointIndex = TRB.Functions.BarText:MatchAnchorKey(relativeToFrame, "^ComboPoint(%d+)$")
		if comboPointIndex ~= nil then
			local index = tonumber(comboPointIndex)
			if index ~= nil and barGroups and barGroups.secondary then
				local essenceNode = barGroups.secondary:GetNode(index)
				if essenceNode then
					local isVisible = barGroups.secondary.isVisible and essenceNode.isVisible
					return essenceNode:GetFrame(), true, isVisible
				end
			end
		end
		return nil, true, false
	end
	return nil, true, false
end

---Returns true when Essence is regenerating (not at max) or a spec buff is active.
---Devastation: $essenceRegenTime, $dragonrageTime; Preservation: $essenceRegenTime;
---Augmentation: $essenceRegenTime, $ebonMightTime.
---@return boolean
function TRB.Functions.Class:HasActiveTimers()
	local snapshotData = TRB.Data.snapshotData
	if not snapshotData then return false end
	-- All 3 specs: essence regeneration is time-dependent when not at max
	local resource2 = snapshotData.attributes.resource2
	local maxResource2 = TRB.Data.character.maxResource2
	if resource2 ~= nil and maxResource2 ~= nil and resource2 < maxResource2 then
		return true
	end
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
	if not spells then return false end
	local snapshots = snapshotData.snapshots
	local specId = TRB.Data.character.specId
	if specId == 1 then -- Devastation
		if spells.dragonrage and snapshots[spells.dragonrage.id] and snapshots[spells.dragonrage.id].buff and snapshots[spells.dragonrage.id].buff.isActive then
			return true
		end
	elseif specId == 3 then -- Augmentation
		if spells.ebonMight and snapshots[spells.ebonMight.id] and snapshots[spells.ebonMight.id].buff and snapshots[spells.ebonMight.id].buff.isActive then
			return true
		end
	end
	-- All 3 specs: Essence Burst is active
	if spells.essenceBurst and snapshots[spells.essenceBurst.id] and snapshots[spells.essenceBurst.id].buff and snapshots[spells.essenceBurst.id].buff.isActive then
		return true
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
