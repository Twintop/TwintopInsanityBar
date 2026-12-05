local _, TRB = ...
if TRB.Data.character.classId ~= 8 then --Only do this if we're on an Mage!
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

local spellEventFrame = CreateFrame("Frame")

local talents --[[@as TRB.Classes.Talents]]

-- Node min/max is the only place the Arcane Salvo scale can take effect, since the secret count is
-- passed through unscaled. Tracked so it is only re-applied when it actually changes.
local arcaneSalvoAppliedMax = nil

-- 12.2 refuses a bar the secret stack count of Shatter and of Arcane Salvo and the secret charge count of Fire Blast,
-- so all three bars are hidden there. The reads and the drawing stay for a later build that allows the count.
local secretCountBarsHidden = TRB.Classes.BarNode.refusesSecretCounts

-- 12.2 hides the screen-overlay ids in combat, and Heating Up lights no button and is lost to a non-crit with no
-- other sign, so it is not tracked there. Its overlay handler stays for a build that names the ids again.
local heatingUpUntracked = hassecrettag ~= nil

Global_TwintopResourceBar = {}

---@type table<string, TRB.Classes.SpecCache>
local specCache = {
	mage_arcane = TRB.Classes.SpecCache:New(),
	mage_fire = TRB.Classes.SpecCache:New(),
	mage_frost = TRB.Classes.SpecCache:New()
}
TRB.Data.specCache = specCache

local function FillSpecializationCache()
	-- Arcane
	specCache.mage_arcane.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		},
	}

	specCache.mage_arcane.character = {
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
	
	---@type TRB.Classes.Mainline.Mage.ArcaneSpells
	specCache.mage_arcane.spellsData.spells = TRB.Classes.Mainline.Mage.ArcaneSpells:New()
	local spells = specCache.mage_arcane.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]

	specCache.mage_arcane.snapshotData.attributes.manaRegen = 0

	-- Savor the Moment lengthens the buff by however many Spellfire Spheres the cast ate, and that
	-- count is a secret, so the duration is read from the spell description and tracked manually.
	specCache.mage_arcane.snapshotData.snapshots[spells.arcaneSurge.id] = TRB.Classes.Snapshot:New(spells.arcaneSurge)
	-- Overlay-tracked with no endTime, so simple mode keeps RefreshAllBuffs from expiring them between events.
	specCache.mage_arcane.snapshotData.snapshots[spells.clearcasting.id] = TRB.Classes.Snapshot:New(spells.clearcasting, nil, "always")
	specCache.mage_arcane.snapshotData.snapshots[spells.overpoweredMissiles.id] = TRB.Classes.Snapshot:New(spells.overpoweredMissiles, nil, "always")
	specCache.mage_arcane.snapshotData.snapshots[spells.prismaticBolt.id] = TRB.Classes.Snapshot:New(spells.prismaticBolt)

	specCache.mage_arcane.barTextVariables = {
		icons = {},
		values = {}
	}

	-- Fire
	specCache.mage_fire.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		},
	}

	specCache.mage_fire.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 2,
		maxResource = 100,
		effects = {
		},
	}
	
	---@type TRB.Classes.Mainline.Mage.FireSpells
	specCache.mage_fire.spellsData.spells = TRB.Classes.Mainline.Mage.FireSpells:New()
	local fireSpells = specCache.mage_fire.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]

	specCache.mage_fire.snapshotData.attributes.manaRegen = 0

	specCache.mage_fire.snapshotData.snapshots[fireSpells.combustion.id] = TRB.Classes.Snapshot:New(fireSpells.combustion)
	-- Overlay-tracked, so simple mode keeps RefreshAllBuffs off them and their manual end lives in attributes.
	specCache.mage_fire.snapshotData.snapshots[fireSpells.heatingUp.id] = TRB.Classes.Snapshot:New(fireSpells.heatingUp, nil, "always")
	specCache.mage_fire.snapshotData.snapshots[fireSpells.hotStreak.id] = TRB.Classes.Snapshot:New(fireSpells.hotStreak, nil, "always")
	specCache.mage_fire.snapshotData.snapshots[fireSpells.frostfireEmpowerment.id] = TRB.Classes.Snapshot:New(fireSpells.frostfireEmpowerment, nil, "always")

	specCache.mage_fire.barTextVariables = {
		icons = {},
		values = {}
	}

	-- Frost
	specCache.mage_frost.Global_TwintopResourceBar = {
		resource = {
			resource = 0,
			casting = 0,
		},
	}

	specCache.mage_frost.character = {
		guid = UnitGUID("player"),
		raceId = TRB.Data.character.raceId,
		classId = TRB.Data.character.classId,
		specId = 3,
		maxResource = 100,
		maxResource2 = 5,
		effects = {
		},
	}
	
	---@type TRB.Classes.Mainline.Mage.FrostSpells
	specCache.mage_frost.spellsData.spells = TRB.Classes.Mainline.Mage.FrostSpells:New()
	local frostSpells = specCache.mage_frost.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]

	specCache.mage_frost.snapshotData.attributes.manaRegen = 0

	specCache.mage_frost.snapshotData.snapshots[frostSpells.icicles.id] = TRB.Classes.Snapshot:New(frostSpells.icicles, nil, "always")
	specCache.mage_frost.snapshotData.snapshots[frostSpells.fingersOfFrost.id] = TRB.Classes.Snapshot:New(frostSpells.fingersOfFrost)
	-- The charge count is a secret in combat, so it is counted in Lua from SPELL_UPDATE_USES instead.
	specCache.mage_frost.snapshotData.snapshots[frostSpells.fingersOfFrost.id].buff:InitializeProcCharges()
	-- Simple mode, or the UNIT_AURA-driven RefreshAllBuffs would run GetRemainingTime against the nil
	-- endTime a glow-tracked proc has and clear isActive between procs.
	specCache.mage_frost.snapshotData.snapshots[frostSpells.brainFreeze.id] = TRB.Classes.Snapshot:New(frostSpells.brainFreeze, nil, "always")
	specCache.mage_frost.snapshotData.snapshots[frostSpells.frostfireEmpowerment.id] = TRB.Classes.Snapshot:New(frostSpells.frostfireEmpowerment, nil, "always")

	specCache.mage_frost.barTextVariables = {
		icons = {},
		values = {}
	}
end

local function Setup_Arcane()
	Character:FillSpecializationCacheSettings("mage", "arcane")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "mage_arcane" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Mage.BarGroupsFactory:CreateForSpec(1, UIParent)
	end
end

local function FillSpellData_Arcane()
	Setup_Arcane()
	specCache.mage_arcane.spellsData:FillSpellData()
	local spells = specCache.mage_arcane.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]

	TRB.Classes.Mainline.Mage.ArcaneSpells.FillBarTextVariables(specCache.mage_arcane)
end

local function Setup_Fire()
	Character:FillSpecializationCacheSettings("mage", "fire")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "mage_fire" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Mage.BarGroupsFactory:CreateForSpec(2, UIParent)
	end
end

local function FillSpellData_Fire()
	Setup_Fire()
	specCache.mage_fire.spellsData:FillSpellData()
	local spells = specCache.mage_fire.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]

	-- Create snapshot for Fire Blast charge tracking
	specCache.mage_fire.snapshotData.snapshots[spells.fireBlast.id] = TRB.Classes.Snapshot:New(spells.fireBlast)

	TRB.Classes.Mainline.Mage.FireSpells.FillBarTextVariables(specCache.mage_fire)
end

local function Setup_Frost()
	Character:FillSpecializationCacheSettings("mage", "frost")
	
	-- Only destroy and recreate bar groups when switching to this spec
	if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= "mage_frost" then
		Bar:DestroyBarGroups()
		TRB.Frames.barGroups = TRB.Classes.Mainline.Mage.BarGroupsFactory:CreateForSpec(3, UIParent)
	end
end

local function FillSpellData_Frost()
	Setup_Frost()
	specCache.mage_frost.spellsData:FillSpellData()
	local spells = specCache.mage_frost.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]

	TRB.Classes.Mainline.Mage.FrostSpells.FillBarTextVariables(specCache.mage_frost)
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
	
	if TRB.Data.character.specId == 1 then -- Arcane
		targetData:UpdateTrackedSpells(currentTime)
	elseif TRB.Data.character.specId == 2 then -- Fire
		targetData:UpdateTrackedSpells(currentTime)
	elseif TRB.Data.character.specId == 3 then -- Frost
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

local function SyncFireBlastChargeNodes(maxCharges, settings)
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
	if not (barGroups and barGroups.secondary) then
		return
	end

	maxCharges = tonumber(maxCharges) or 0
	if maxCharges < 0 then
		maxCharges = 0
	end

	local previousMaxResource2 = TRB.Data.character.maxResource2
	TRB.Data.character.maxResource2 = maxCharges
	if previousMaxResource2 ~= maxCharges then
		TRB.Functions.BarVisibility:MarkDirty()
	end

	local secondaryGroup = barGroups.secondary
	if maxCharges == 0 then
		secondaryGroup:HideAllNodes()
		return 0
	end

	local targetNodeCount = math.min(maxCharges, secondaryGroup.maxNodes or maxCharges)
	local nodeCountChanged = secondaryGroup.nodeCount ~= targetNodeCount
	secondaryGroup:SetNodeCount(targetNodeCount)

	if settings ~= nil and settings.comboPoints ~= nil and settings.bar ~= nil and nodeCountChanged then
		secondaryGroup:SetLayout(Bar:GetEffectiveSpacing(settings.comboPoints), Bar:GetMatchWidth(settings.comboPoints), "HORIZONTAL")

		local effectiveWidth, cdmForced = Bar:GetEffectiveWidthForBarGroup(barGroups, settings, "secondary")
		if cdmForced then
			secondaryGroup.fullWidth = true
		end

		secondaryGroup:ApplyLayout(
			effectiveWidth,
			settings.comboPoints.width,
			settings.comboPoints.height,
			settings.comboPoints.border
		)
	end

	secondaryGroup:ShowNodes(targetNodeCount)
	return targetNodeCount
end

-- A secret count cannot be compared, so the player's own cast is the only plain signal of a spend.
local fireBlastSpendSmoothWindow = 0.5
local fireBlastSpendSmoothUntil = 0

---@param spells TRB.Classes.Mainline.Mage.FireSpells?
---@param refresh boolean?
---@return TRB.Classes.SnapshotCooldown?
local function GetFireBlastCooldownSnapshot(spells, refresh)
	if not (spells and spells.fireBlast and TRB.Data.snapshotData and TRB.Data.snapshotData.snapshots) then
		return nil
	end

	local snapshot = TRB.Data.snapshotData.snapshots[spells.fireBlast.id]
	if not (snapshot and snapshot.cooldown) then
		return nil
	end

	if refresh then
		snapshot.cooldown:Refresh(true)
	end

	return snapshot.cooldown
end

---@param cooldown TRB.Classes.SnapshotCooldown?
---@return integer
local function GetFireBlastMaxCharges(cooldown)
	local maxCharges = cooldown and cooldown.maxCharges
	if maxCharges ~= nil and not issecretvalue(maxCharges) then
		local numericMaxCharges = tonumber(maxCharges)
		if numericMaxCharges ~= nil then
			return numericMaxCharges
		end
	end

	return TRB.Data.character.maxResource2 or 1
end

-- Held by reference by the bar group, so entries are overwritten in place rather than wiped.
local fireBlastRechargeColors = {}
local fireBlastRechargeColorCount = 0

---Fill colors for the recharging charge, one per node. The dedicated regenerating color, when
---enabled, overrides every charge's own color.
---@param fireBlastColors table?
---@param nodeCount integer
---@return table
local function GetFireBlastRechargeColors(fireBlastColors, nodeCount)
	local regenerating = fireBlastColors and fireBlastColors.regenerating
	local useRegenerating = regenerating ~= nil and regenerating.enabled == true
	local nodeColors = fireBlastColors and fireBlastColors.nodeColors

	for i = 1, nodeCount do
		if useRegenerating then
			fireBlastRechargeColors[i] = regenerating
		else
			fireBlastRechargeColors[i] = nodeColors and nodeColors[nodeKeys.charge[i]]
		end
	end

	for i = nodeCount + 1, fireBlastRechargeColorCount do
		fireBlastRechargeColors[i] = nil
	end

	fireBlastRechargeColorCount = nodeCount
	return fireBlastRechargeColors
end

local function ConstructResourceBar(settings)
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	-- Don't construct bars for disabled specs
	if not TRB.Data.specSupported then
		return
	end

	-- Arcane uses secondary bar (Arcane Charges). maxResource2 must already be populated
	-- by the snapshot pipeline (EventRegistration -> UpdateResourceValues) before this runs.
	-- If it's still nil/0 for Arcane, use the factory's maxNodes as a fallback.
	if barGroups and barGroups.secondary and TRB.Data.character.specId == 1 then
		local maxCharges = TRB.Data.character.maxResource2
		if maxCharges == nil or maxCharges == 0 then
			maxCharges = barGroups.secondary.maxNodes or 4
		end
		TRB.Data.character.maxResource2 = maxCharges
	end

	-- Frost uses secondary bar (Icicles). maxResource2 must already be populated.
	-- If maxResource2 == 0, Icicles is not talented; leave it at 0 to hide the bar.
	if barGroups and barGroups.secondary and TRB.Data.character.specId == 3 then
		local maxIcicles = TRB.Data.character.maxResource2
		if maxIcicles == nil then
			maxIcicles = 0
		end
		TRB.Data.character.maxResource2 = maxIcicles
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

	-- Arcane uses secondary bar (Arcane Charges); Fire uses secondary bar (Fire Blast Charges); Frost uses secondary bar (Icicles).
	if barGroups and barGroups.secondary then
		if TRB.Data.character.specId == 1 then
			local maxCharges = TRB.Data.character.maxResource2 or 4
			
			-- Ensure secondary group knows the correct node count
			Bar:ApplySecondaryBarGroupLayout(settings, barGroups, maxCharges)
			barGroups.secondary:Show()
			
			-- Explicitly set textures and colors for each Arcane Charge node
			for i = 1, maxCharges do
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
		elseif TRB.Data.character.specId == 2 then
			local maxFBCharges = TRB.Data.character.maxResource2 or 2

			if maxFBCharges == 0 then
				barGroups.secondary:Hide()
			else
				local fireBlastNodeCount = SyncFireBlastChargeNodes(maxFBCharges, settings) or 0
				barGroups.secondary:SetNodeCount(fireBlastNodeCount)
				barGroups.secondary:SetLayout(Bar:GetEffectiveSpacing(settings.comboPoints), Bar:GetMatchWidth(settings.comboPoints), "HORIZONTAL")
				-- Ahead of ApplyLayout, which positions the tracker as part of the layout pass.
				barGroups.secondary:EnableChargeTracker()
				barGroups.secondary:Show()

				local effectiveWidth, cdmForced = Bar:GetEffectiveWidthForBarGroup(barGroups, settings, "secondary")
				if cdmForced then
					barGroups.secondary.fullWidth = true
				end

				barGroups.secondary:ApplyLayout(
					effectiveWidth,
					settings.comboPoints.width,
					settings.comboPoints.height,
					settings.comboPoints.border
				)
				barGroups.secondary:ShowNodes(fireBlastNodeCount)

				local fireBlastColors = settings.colors.bars and settings.colors.bars.fireBlastCharges
				-- Style every slot, not just the visible count: charge count lags on spec switch, so higher nodes would render texture-less when shown later.
				local fireBlastMaxNodes = barGroups.secondary.maxNodes or fireBlastNodeCount
				for i = 1, fireBlastMaxNodes do
					local node = barGroups.secondary:GetNode(i)
					if node then
						node:SetTextures(
							settings.textures.comboPointsBar,
							settings.textures.comboPointsBorder,
							settings.textures.comboPointsBackground
						)
						node:SetMinMax(i - 1, i)
						if fireBlastColors then
							node:SetBorderColor(fireBlastColors.border.color)
							node:SetBackgroundColorFromString(fireBlastColors.background.color)
							local chargeKey = nodeKeys.charge[i]
							if fireBlastColors.nodeColors and fireBlastColors.nodeColors[chargeKey] then
								TRB.Functions.Color:ApplyFillColor(node, fireBlastColors.nodeColors[chargeKey])
							end
						end
						node:SetFrameLevel(TRB.Functions.Bar:GetBarFrameLevel("secondary"))
					end
				end

				barGroups.secondary:SetChargeRechargeAppearance(
					settings.textures.comboPointsBar,
					GetFireBlastRechargeColors(fireBlastColors, fireBlastMaxNodes)
				)
			end
		elseif TRB.Data.character.specId == 3 then
			local maxIcicles = TRB.Data.character.maxResource2 or 0

			if maxIcicles == 0 then
				barGroups.secondary:Hide()
			else
				-- Use the standard rebuild path so caches, textures, and colors are handled correctly
				if barGroups.secondary.RebuildNodes then
					barGroups.secondary:RebuildNodes(maxIcicles, settings)
				else
					-- Fallback: preserve visibility if RebuildNodes is unavailable
					Bar:ApplySecondaryBarGroupLayout(settings, barGroups, maxIcicles)
					barGroups.secondary:Show()
				end
			end
		end
	end

	-- A spec switch rebuilds the Arcane Salvo node, so its range must be reapplied on the next update.
	if barGroups and barGroups.arcaneSalvo and TRB.Data.character.specId == 1 then
		arcaneSalvoAppliedMax = nil
	end

	TRB.Functions.Class:CheckCharacter()
	-- Make sure bar visibility and bar text are updated immediately.
	-- Bar:HideResourceBar()
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---True when a glow-tracked proc is up and the Cooldown Manager supplied its time left.
---@param buff TRB.Classes.SnapshotBuff
---@return boolean
local function IsProcTimeKnown(buff)
	local properties = buff.customProperties
	return buff.isActive == true and (properties.remaining ~= nil or properties.remainingText ~= nil)
end

---Renders a glow-tracked proc's Cooldown Manager time. Proc down is a known zero; proc up with
---nothing tracking it is unknown.
---@param buff TRB.Classes.SnapshotBuff
---@return string
local function GetProcTimeDisplay(buff)
	local properties = buff.customProperties
	if buff.isActive ~= true then
		return TRB.Functions.BarText:ZeroTimerText()
	elseif properties.remaining ~= nil then
		return TRB.Functions.BarText:TimerPrecision(properties.remaining)
	elseif properties.remainingText ~= nil then
		-- Already formatted, to the viewer's precision rather than ours.
		return properties.remainingText
	end
	return TRB.Functions.BarText:UnknownTimerValue()
end

---Starts a glow-tracked proc's manual timer. The glow alone decides when the proc ends, so a
---re-show of a proc already up keeps its timer.
---@param snapshot TRB.Classes.Snapshot?
---@param duration number
local function StartProcTimer(snapshot, duration)
	if snapshot == nil or snapshot.buff.isActive then
		return
	end

	-- Never GetRemainingTime this buff: there is no endTime behind it to expire against.
	snapshot.buff:InitializeCustomSimple(false)
	snapshot.buff.attributes.endTime = GetTime() + duration
end

---Time left on a glow-tracked proc's manual timer, held at zero if the glow outlasts it.
---@param buff TRB.Classes.SnapshotBuff
---@param currentTime number
---@return number
local function GetProcTimerRemaining(buff, currentTime)
	local endTime = buff.attributes.endTime
	if buff.isActive ~= true or endTime == nil then
		return 0
	end
	return math.max(0, endTime - currentTime)
end

local function RefreshLookupData_Arcane()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots
	local specSettings = TRB.Data.settings.mage.arcane
	local sharedSettings = TRB.Data.specCache["mage_arcane"].settings

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core mana ($mana, $resource, $casting, $manaMax, $resourceMax, $manaPercent, $resourcePercent)
	if not activeVars or activeVars["$mana"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$manaMax"] or activeVars["$resourceMax"]
		or activeVars["$manaPercent"] or activeVars["$resourcePercent"] then

		local normalizedMana = snapshotData.attributes.resourceModified
		local currentManaColor = Color:GetResolvedTextColor("current", TRB.Data.settings.mage.arcane.colors.text.current.color)
		local castingManaColor = Color:GetResolvedTextColor("casting", TRB.Data.settings.mage.arcane.colors.text.casting.color)
		local _castingMana = snapshotData.casting.resourceFinal
		local _manaPercent = UnitPowerPercent("player", Enum.PowerType.Mana)

		lookupLogic["$mana"] = normalizedMana
		lookupLogic["$resource"] = normalizedMana
		lookupLogic["$manaMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$manaPercent"] = _manaPercent
		lookupLogic["$resourcePercent"] = _manaPercent
		lookupLogic["$casting"] = _castingMana

		local manaFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$mana", manaFormatted, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, manaFormatted)
			lookup["$mana"] = formatted
			lookup["$resource"] = formatted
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
		if lookupChanged(prevState, "$casting", _castingMana, castingManaColor) then
			lookup["$casting"] = Color:WrapText(castingManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(_castingMana))
		end
	end

	-- Block B: Arcane Charges ($arcaneCharges, $comboPoints, $arcaneChargesMax, $comboPointsMax)
	if not activeVars or activeVars["$arcaneCharges"] or activeVars["$comboPoints"]
		or activeVars["$arcaneChargesMax"] or activeVars["$comboPointsMax"] then
		lookupLogic["$arcaneCharges"] = snapshotData.attributes.resource2
		lookupLogic["$comboPoints"] = snapshotData.attributes.resource2
		lookupLogic["$arcaneChargesMax"] = TRB.Data.character.maxResource2
		lookupLogic["$comboPointsMax"] = TRB.Data.character.maxResource2

		lookup["$arcaneCharges"] = snapshotData.formatted.resource2 or ""
		lookup["$comboPoints"] = snapshotData.formatted.resource2 or ""
		lookup["$arcaneChargesMax"] = TRB.Data.character.maxResource2
		lookup["$comboPointsMax"] = TRB.Data.character.maxResource2
	end

	-- Block C: Arcane Surge ($arcaneSurgeTime)
	if not activeVars or activeVars["$arcaneSurgeTime"] then
		local buff = snapshots[spells.arcaneSurge.id].buff
		local _arcaneSurgeTime = buff.isActive and buff.remaining or 0

		lookupLogic["$arcaneSurgeTime"] = _arcaneSurgeTime
		if lookupChanged(prevState, "$arcaneSurgeTime", _arcaneSurgeTime) then
			lookup["$arcaneSurgeTime"] = TRB.Functions.BarText:TimerPrecision(_arcaneSurgeTime)
		end
	end

	-- Block D: Arcane Salvo ($arcaneSalvoStacks, $arcaneSalvoStacksMax)
	if not activeVars or activeVars["$arcaneSalvoStacks"] or activeVars["$arcaneSalvoStacksMax"] then
		local _arcaneSalvoStacksMax = TRB.Data.character.arcaneSalvoMaxStacks or spells.arcaneSalvo.maxStacks

		lookupLogic["$arcaneSalvoStacksMax"] = _arcaneSalvoStacksMax

		-- The count is secret, so it goes straight to string.format and is never inspected.
		local stacksDisplay = string.format("%s", snapshotData.attributes.arcaneSalvoStacks or 0)

		if lookupChanged(prevState, "$arcaneSalvoStacks", stacksDisplay) then
			lookup["$arcaneSalvoStacks"] = stacksDisplay
		end
		if lookupChanged(prevState, "$arcaneSalvoStacksMax", _arcaneSalvoStacksMax) then
			lookup["$arcaneSalvoStacksMax"] = tostring(_arcaneSalvoStacksMax)
		end
	end

	-- Block E: Clearcasting ($clearcastingStacks, $clearcastingStacksMax, $clearcastingTime)
	if not activeVars or activeVars["$clearcastingStacks"] or activeVars["$clearcastingStacksMax"]
		or activeVars["$clearcastingTime"] then
		local buff = snapshots[spells.clearcasting.id].buff
		local _clearcastingStacks = buff.isActive and (buff.applications or 0) or 0
		local _clearcastingStacksMax = TRB.Data.character.clearcastingMaxStacks or spells.clearcasting.maxStacks

		lookupLogic["$clearcastingStacks"] = _clearcastingStacks
		lookupLogic["$clearcastingStacksMax"] = _clearcastingStacksMax
		lookupLogic["$clearcastingTime"] = IsProcTimeKnown(buff)

		lookup["$clearcastingStacks"] = _clearcastingStacks
		lookup["$clearcastingStacksMax"] = _clearcastingStacksMax

		-- Memoized on the rendered string, since both unknown and zero are nil underneath.
		local timeDisplay = GetProcTimeDisplay(buff)
		if lookupChanged(prevState, "$clearcastingTime", timeDisplay) then
			lookup["$clearcastingTime"] = timeDisplay
		end
	end

	-- Block F: Prismatic Bolt ($prismaticBoltTime)
	if not activeVars or activeVars["$prismaticBoltTime"] then
		local buff = snapshots[spells.prismaticBolt.id].buff
		local _prismaticBoltTime = buff.isActive and buff.remaining or 0

		lookupLogic["$prismaticBoltTime"] = _prismaticBoltTime
		if lookupChanged(prevState, "$prismaticBoltTime", _prismaticBoltTime) then
			lookup["$prismaticBoltTime"] = TRB.Functions.BarText:TimerPrecision(_prismaticBoltTime)
		end
	end

	-- Block G: Overpowered Missiles ($overpoweredMissilesTime)
	if not activeVars or activeVars["$overpoweredMissilesTime"] then
		local buff = snapshots[spells.overpoweredMissiles.id].buff

		lookupLogic["$overpoweredMissilesTime"] = IsProcTimeKnown(buff)

		local timeDisplay = GetProcTimeDisplay(buff)
		if lookupChanged(prevState, "$overpoweredMissilesTime", timeDisplay) then
			lookup["$overpoweredMissilesTime"] = timeDisplay
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Fire()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots
	local specSettings = TRB.Data.settings.mage.fire
	local sharedSettings = TRB.Data.specCache["mage_fire"].settings

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core mana ($mana, $resource, $casting, $manaMax, $resourceMax, $manaPercent, $resourcePercent)
	if not activeVars or activeVars["$mana"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$manaMax"] or activeVars["$resourceMax"]
		or activeVars["$manaPercent"] or activeVars["$resourcePercent"] then

		local normalizedMana = snapshotData.attributes.resourceModified
		local currentManaColor = Color:GetResolvedTextColor("current", TRB.Data.settings.mage.fire.colors.text.current.color)
		local castingManaColor = Color:GetResolvedTextColor("casting", TRB.Data.settings.mage.fire.colors.text.casting.color)
		local _castingMana = snapshotData.casting.resourceFinal
		local _manaPercent = UnitPowerPercent("player", Enum.PowerType.Mana)

		lookupLogic["$mana"] = normalizedMana
		lookupLogic["$resource"] = normalizedMana
		lookupLogic["$manaMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$manaPercent"] = _manaPercent
		lookupLogic["$resourcePercent"] = _manaPercent
		lookupLogic["$casting"] = _castingMana

		local manaFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$mana", manaFormatted, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, manaFormatted)
			lookup["$mana"] = formatted
			lookup["$resource"] = formatted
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
		if lookupChanged(prevState, "$casting", _castingMana, castingManaColor) then
			lookup["$casting"] = Color:WrapText(castingManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(_castingMana))
		end
	end

	-- Block B: Fire Blast Charges ($fireBlastCharges, $fbCharges, $fireBlastChargesMax, $fbChargesMax, $fireBlastTime, $fbTime)
	if not activeVars or activeVars["$fireBlastCharges"] or activeVars["$fbCharges"]
		or activeVars["$fireBlastChargesMax"] or activeVars["$fbChargesMax"]
		or activeVars["$fireBlastTime"] or activeVars["$fbTime"] then
		local fireBlastCooldown = GetFireBlastCooldownSnapshot(spells, true)
		local _fbChargesMax = GetFireBlastMaxCharges(fireBlastCooldown)
		local _fbCharges = fireBlastCooldown and fireBlastCooldown.charges or _fbChargesMax
		local isRecharging = fireBlastCooldown and fireBlastCooldown.isActive == true
		local durationObject = nil
		if fireBlastCooldown ~= nil and isRecharging then
			durationObject = fireBlastCooldown:GetDurationObject()
		end
		local _fbTimeText = TRB.Functions.BarText:ZeroTimerText()
		if durationObject ~= nil then
			_fbTimeText = TRB.Functions.BarText:DurationTimerPrecision(durationObject)
		end
		lookupLogic["$fireBlastCharges"] = false
		lookupLogic["$fbCharges"] = false
		lookupLogic["$fireBlastChargesMax"] = _fbChargesMax
		lookupLogic["$fbChargesMax"] = _fbChargesMax
		lookupLogic["$fireBlastTime"] = isRecharging and 1 or 0
		lookupLogic["$fbTime"] = isRecharging and 1 or 0
		lookup["$fireBlastCharges"] = TRB.Functions.Number:RoundTo(_fbCharges, 0)
		lookup["$fbCharges"] = TRB.Functions.Number:RoundTo(_fbCharges, 0)
		lookup["$fireBlastChargesMax"] = TRB.Functions.Number:RoundTo(_fbChargesMax, 0)
		lookup["$fbChargesMax"] = TRB.Functions.Number:RoundTo(_fbChargesMax, 0)
		lookup["$fireBlastTime"] = _fbTimeText
		lookup["$fbTime"] = _fbTimeText
	end

	-- Block C: Combustion ($combustionTime)
	if not activeVars or activeVars["$combustionTime"] then
		local buff = snapshots[spells.combustion.id].buff
		local _combustionTime = buff.isActive and buff.remaining or 0

		lookupLogic["$combustionTime"] = _combustionTime
		if lookupChanged(prevState, "$combustionTime", _combustionTime) then
			lookup["$combustionTime"] = TRB.Functions.BarText:TimerPrecision(_combustionTime)
		end
	end

	-- Block D: Overlay procs ($heatingUpTime, $hotStreakTime, $frostfireEmpowermentTime)
	if not activeVars or activeVars["$heatingUpTime"] or activeVars["$hotStreakTime"]
		or activeVars["$frostfireEmpowermentTime"] then
		local currentTime = GetTime()
		local _heatingUpTime = GetProcTimerRemaining(snapshots[spells.heatingUp.id].buff, currentTime)
		local _hotStreakTime = GetProcTimerRemaining(snapshots[spells.hotStreak.id].buff, currentTime)
		local _frostfireEmpowermentTime = GetProcTimerRemaining(snapshots[spells.frostfireEmpowerment.id].buff, currentTime)

		lookupLogic["$heatingUpTime"] = _heatingUpTime
		lookupLogic["$hotStreakTime"] = _hotStreakTime
		lookupLogic["$frostfireEmpowermentTime"] = _frostfireEmpowermentTime

		if lookupChanged(prevState, "$heatingUpTime", _heatingUpTime) then
			lookup["$heatingUpTime"] = TRB.Functions.BarText:TimerPrecision(_heatingUpTime)
		end
		if lookupChanged(prevState, "$hotStreakTime", _hotStreakTime) then
			lookup["$hotStreakTime"] = TRB.Functions.BarText:TimerPrecision(_hotStreakTime)
		end
		if lookupChanged(prevState, "$frostfireEmpowermentTime", _frostfireEmpowermentTime) then
			lookup["$frostfireEmpowermentTime"] = TRB.Functions.BarText:TimerPrecision(_frostfireEmpowermentTime)
		end
	end

	TRB.Data.lookup = lookup
	TRB.Data.lookupLogic = lookupLogic
end

local function RefreshLookupData_Frost()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots
	local specSettings = TRB.Data.settings.mage.frost
	local sharedSettings = TRB.Data.specCache["mage_frost"].settings

	local lookup = TRB.Data.lookup or {}
	local lookupLogic = TRB.Data.lookupLogic or {}
	local prevState = TRB.Data.prevLookupState or {}
	local activeVars = TRB.Data.activeVariables

	-- Block A: Core mana ($mana, $resource, $casting, $manaMax, $resourceMax, $manaPercent, $resourcePercent)
	if not activeVars or activeVars["$mana"] or activeVars["$resource"] or activeVars["$casting"]
		or activeVars["$manaMax"] or activeVars["$resourceMax"]
		or activeVars["$manaPercent"] or activeVars["$resourcePercent"] then

		local normalizedMana = snapshotData.attributes.resourceModified
		local currentManaColor = Color:GetResolvedTextColor("current", TRB.Data.settings.mage.frost.colors.text.current.color)
		local castingManaColor = Color:GetResolvedTextColor("casting", TRB.Data.settings.mage.frost.colors.text.casting.color)
		local _castingMana = snapshotData.casting.resourceFinal
		local _manaPercent = UnitPowerPercent("player", Enum.PowerType.Mana)

		lookupLogic["$mana"] = normalizedMana
		lookupLogic["$resource"] = normalizedMana
		lookupLogic["$manaMax"] = TRB.Data.character.maxResource
		lookupLogic["$resourceMax"] = TRB.Data.character.maxResource
		lookupLogic["$manaPercent"] = _manaPercent
		lookupLogic["$resourcePercent"] = _manaPercent
		lookupLogic["$casting"] = _castingMana

		local manaFormatted = snapshotData.formatted.resourceAbbrev or ""
		if lookupChanged(prevState, "$mana", manaFormatted, currentManaColor) then
			local formatted = Color:WrapText(currentManaColor, manaFormatted)
			lookup["$mana"] = formatted
			lookup["$resource"] = formatted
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
		if lookupChanged(prevState, "$casting", _castingMana, castingManaColor) then
			lookup["$casting"] = Color:WrapText(castingManaColor, TRB.Functions.String:ConvertToAbbreviatedNumber(_castingMana))
		end
	end

	-- Block B: Icicles ($icicles, $comboPoints, $iciclesMax, $comboPointsMax)
	if not activeVars or activeVars["$icicles"] or activeVars["$comboPoints"]
		or activeVars["$iciclesMax"] or activeVars["$comboPointsMax"] then
		local _icicles = snapshots[spells.icicles.id].buff.applications or 0
		local _iciclesMax = spells.icicles.maxStacks

		lookupLogic["$icicles"] = _icicles
		lookupLogic["$comboPoints"] = _icicles
		lookupLogic["$iciclesMax"] = _iciclesMax
		lookupLogic["$comboPointsMax"] = _iciclesMax

		lookup["$icicles"] = _icicles
		lookup["$comboPoints"] = _icicles
		lookup["$iciclesMax"] = _iciclesMax
		lookup["$comboPointsMax"] = _iciclesMax
	end

	-- Block C: Shatter ($shatterStacks, $shatterStacksMax)
	if not activeVars or activeVars["$shatterStacks"] or activeVars["$shatterStacksMax"] then
		local attributes = snapshotData.attributes
		local _shatterStacksMax = spells.shatter.maxStacks

		lookupLogic["$shatterStacksMax"] = _shatterStacksMax

		-- A debuff that is down is a known zero; one nothing in the Cooldown Manager holds is unknown.
		-- Memoized on the rendered string, since both are nil underneath.
		local stacksDisplay
		if not attributes.shatterTracked then
			stacksDisplay = TRB.Functions.BarText:UnknownValue("0")
		elseif attributes.shatterStacks ~= nil then
			stacksDisplay = string.format("%s", attributes.shatterStacks)
		else
			stacksDisplay = "0"
		end

		if lookupChanged(prevState, "$shatterStacks", stacksDisplay) then
			lookup["$shatterStacks"] = stacksDisplay
		end
		if lookupChanged(prevState, "$shatterStacksMax", _shatterStacksMax) then
			lookup["$shatterStacksMax"] = tostring(_shatterStacksMax)
		end
	end

	-- Block D: Fingers of Frost ($fingersOfFrostStacks, $fingersOfFrostStacksMax, $fingersOfFrostTime)
	if not activeVars or activeVars["$fingersOfFrostStacks"] or activeVars["$fingersOfFrostStacksMax"]
		or activeVars["$fingersOfFrostTime"] then
		local buff = snapshots[spells.fingersOfFrost.id].buff
		local _fingersOfFrostStacks = buff.isActive and (buff.applications or 0) or 0
		local _fingersOfFrostStacksMax = spells.fingersOfFrost.maxStacks
		local _fingersOfFrostTime = buff.isActive and buff.remaining or 0

		lookupLogic["$fingersOfFrostStacks"] = _fingersOfFrostStacks
		lookupLogic["$fingersOfFrostStacksMax"] = _fingersOfFrostStacksMax
		lookupLogic["$fingersOfFrostTime"] = _fingersOfFrostTime

		lookup["$fingersOfFrostStacks"] = _fingersOfFrostStacks
		lookup["$fingersOfFrostStacksMax"] = _fingersOfFrostStacksMax
		if lookupChanged(prevState, "$fingersOfFrostTime", _fingersOfFrostTime) then
			lookup["$fingersOfFrostTime"] = TRB.Functions.BarText:TimerPrecision(_fingersOfFrostTime)
		end
	end

	-- Block E: Brain Freeze ($brainFreezeTime)
	if not activeVars or activeVars["$brainFreezeTime"] then
		local buff = snapshots[spells.brainFreeze.id].buff

		-- Secret when the Cooldown Manager has it, missing when it does not, so logic only learns whether
		-- there is a value at all.
		lookupLogic["$brainFreezeTime"] = IsProcTimeKnown(buff)

		-- Memoized on the rendered string, since both unknown and zero are nil underneath.
		local timeDisplay = GetProcTimeDisplay(buff)
		if lookupChanged(prevState, "$brainFreezeTime", timeDisplay) then
			lookup["$brainFreezeTime"] = timeDisplay
		end
	end

	-- Block F: Frostfire Empowerment ($frostfireEmpowermentTime)
	if not activeVars or activeVars["$frostfireEmpowermentTime"] then
		local _frostfireEmpowermentTime = GetProcTimerRemaining(snapshots[spells.frostfireEmpowerment.id].buff, GetTime())

		lookupLogic["$frostfireEmpowermentTime"] = _frostfireEmpowermentTime
		if lookupChanged(prevState, "$frostfireEmpowermentTime", _frostfireEmpowermentTime) then
			lookup["$frostfireEmpowermentTime"] = TRB.Functions.BarText:TimerPrecision(_frostfireEmpowermentTime)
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

-- The description reflects the Spellfire Spheres banked at the instant it is read, and the cast both
-- spends them and can gain one, so every sample across a cast is kept and the longest one wins.
local arcaneSurgeCasting = false
local arcaneSurgeCastDuration = nil

-- Spell ids whose unreadable description has already been reported this session.
---@type table<integer, boolean>
local descriptionParseWarned = {}

-- DIAGNOSTIC (12.2): /trb chargelog tallies what the proc trackers see and decide.
---@param label string
---@param a any?
---@param b any?
local function LogProc(label, a, b)
	local log = TRB.Data.countedChargeLog
	if log == nil then return end
	local key = label
	if a ~= nil then key = key .. " " .. tostring(a) end
	if b ~= nil then key = key .. " " .. tostring(b) end
	log[key] = (log[key] or 0) + 1
end

-- When Arcane Missiles' glow last counted Clearcasting's first stack, so that proc's own gain event is not counted too.
---@type number?
local clearcastingShownAt = nil

-- When Thermal Void, which lights Ice Lance as Fingers of Frost does, runs out. Nil once an Ice Lance has taken it.
---@type number?
local thermalVoidEndsAt = nil

---Is this spell's button glowing?
---@param spellId integer
---@return boolean
local function IsButtonLit(spellId)
	return C_SpellActivationOverlay.IsSpellOverlayed(spellId) == true
end

---Is this one of the ids the spell's button goes by?
---@param spell TRB.Classes.SpellBase
---@param spellId integer?
---@return boolean
local function IsGlowId(spell, spellId)
	local glowIds = spell.attributes.glowIds
	for i = 1, #glowIds do
		if glowIds[i] == spellId then
			return true
		end
	end
	return false
end

---Is the spell's button glowing under any of its ids, leaving one id out?
---@param spell TRB.Classes.SpellBase
---@param exceptId integer?
---@return boolean
local function IsGlowLit(spell, exceptId)
	local glowIds = spell.attributes.glowIds
	for i = 1, #glowIds do
		if glowIds[i] ~= exceptId and IsButtonLit(glowIds[i]) then
			return true
		end
	end
	return false
end

---A cast of Arcane Missiles, Arcane Explosion, or Arcane Pulse takes one Clearcasting, and Arcane Missiles takes
---Overpowered Missiles with it.
---@param spells TRB.Classes.Mainline.Mage.ArcaneSpells
---@param spellId integer
local function SpendArcaneProcs(spells, spellId)
	local snapshots = TRB.Data.snapshotData.snapshots
	local clearcasting = snapshots[spells.clearcasting.id]
	if clearcasting ~= nil and clearcasting.buff.isActive then
		-- The glow's hide takes the last stack, so a count that ran low never ends the proc early.
		local stacks = clearcasting.buff.applications or 1
		clearcasting.buff.applications = math.max(stacks - 1, 1)
		LogProc("clearcasting spend at", stacks)
		TRB.Data.lookupDirty = true
	end

	local overpoweredMissiles = snapshots[spells.overpoweredMissiles.id]
	if spellId == spells.arcaneMissiles.id and overpoweredMissiles ~= nil and overpoweredMissiles.buff.isActive then
		overpoweredMissiles.buff:Reset()
		LogProc("overpowered missiles spent")
		TRB.Data.lookupDirty = true
	end
end

---Tells the Fingers of Frost count whether Ice Lance's glow says a charge is up.
---@param spells TRB.Classes.Mainline.Mage.FrostSpells
---@param isLit boolean
local function SetFingersOfFrostGlow(spells, isLit)
	local snapshot = TRB.Data.snapshotData.snapshots[spells.fingersOfFrost.id]
	if snapshot == nil then return end

	if thermalVoidEndsAt ~= nil and GetTime() >= thermalVoidEndsAt then
		thermalVoidEndsAt = nil
	end
	-- Thermal Void lights the button too, so while it is up the glow says nothing and the count stands.
	if isLit and thermalVoidEndsAt ~= nil then
		isLit = snapshot.buff.isActive == true
	end
	snapshot.buff:SetProcOverlay(isLit)
end

---Picks up the procs already on the buttons after a loading screen, which resets them and sends no new glow show.
local function SeedProcsFromGlow()
	local specId = TRB.Data.character.specId
	local snapshots = TRB.Data.snapshotData.snapshots
	if specId == 1 then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
		if IsButtonLit(spells.arcaneMissiles.id) then
			-- Never GetRemainingTime this buff: there is no endTime behind it to expire against.
			snapshots[spells.clearcasting.id].buff:InitializeCustomSimple(true)
		end
	elseif specId == 2 then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
		if IsGlowLit(spells.pyroblast) or IsGlowLit(spells.flamestrike) then
			StartProcTimer(snapshots[spells.hotStreak.id], spells.hotStreak.duration)
		end
	elseif specId == 3 then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
		if IsButtonLit(spells.flurry.id) then
			snapshots[spells.brainFreeze.id].buff:InitializeCustomSimple(false)
		end
		-- An unlit button is left alone: a false here would settle a real count to none.
		if IsButtonLit(spells.iceLance.id) then
			SetFingersOfFrostGlow(spells, true)
		end
	end
end

---Reads a spell's advertised duration off its spell description, which carries the Savor the Moment
---extension the secret Spellfire Sphere count cannot be read for. Nil when the description has none.
---@param spell TRB.Classes.SpellBase
---@param warningFormat string # Printed once per session, given the baseline duration, when a readable description has none
---@return number?
local function ReadDescriptionDuration(spell, warningFormat)
	local description = C_Spell.GetSpellDescription(spell.id)
	local duration = TRB.Functions.String:ParseDurationSeconds(description)
	-- No baseline floor: it would reject every real value if the baseline is ever tuned down.
	if duration == nil or duration <= 0 then
		-- A readable description with no duration in it means the template or locale moved, which the
		-- silent fallback to baseline would otherwise never surface.
		if not descriptionParseWarned[spell.id] and description ~= nil and description ~= "" and not issecretvalue(description) then
			descriptionParseWarned[spell.id] = true
			print(string.format(warningFormat, spell.duration))
		end
		return nil
	end
	return duration
end

---Samples Arcane Surge's description duration into the running longest sample for the cast.
local function SampleArcaneSurgeDuration()
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	if spells == nil or spells.arcaneSurge == nil then
		return
	end

	local duration = ReadDescriptionDuration(spells.arcaneSurge, "|cFFFF8800TRB:|r Could not read Arcane Surge's duration from its spell description; using %d sec. Please run /trb arcanesurge and report the output.")
	if duration == nil then
		return
	end

	if arcaneSurgeCastDuration == nil or duration > arcaneSurgeCastDuration then
		arcaneSurgeCastDuration = duration
	end
end

---Handles UNIT_SPELLCAST_ events for the class
---@param event trbSpellCastType
---@param spellId integer
function TRB.Functions.Class:SpellCast(event, spellId)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local casting = snapshotData.casting

	if TRB.Data.character.specId == 1 or TRB.Data.character.specId == 2 or TRB.Data.character.specId == 3 then
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
			casting:SnapshotManaSpell()
			UpdateCastingResourceFinal()
		end
	end

	if TRB.Data.character.specId == 1 then
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
		if spells ~= nil and spells.arcaneSurge ~= nil and spellId == spells.arcaneSurge.id then
			if event == "UNIT_SPELLCAST_START" then
				arcaneSurgeCasting = true
				arcaneSurgeCastDuration = nil
				SampleArcaneSurgeDuration()
			elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
				SampleArcaneSurgeDuration()
				local snapshot = snapshotData.snapshots[spells.arcaneSurge.id]
				if snapshot ~= nil then
					snapshot.buff:InitializeCustom(arcaneSurgeCastDuration or spells.arcaneSurge.duration)
				end
				arcaneSurgeCasting = false
				arcaneSurgeCastDuration = nil
				TRB.Data.lookupDirty = true
			elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" then
				arcaneSurgeCasting = false
				arcaneSurgeCastDuration = nil
			end
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" and spells ~= nil and spells.arcaneMissiles ~= nil
			and (spellId == spells.arcaneMissiles.id or spellId == spells.arcaneExplosion.id or spellId == spells.arcanePulse.id) then
			SpendArcaneProcs(spells, spellId)
		end
	end

	if TRB.Data.character.specId == 2 and event == "UNIT_SPELLCAST_SUCCEEDED" then
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
		if spells ~= nil and spells.fireBlast ~= nil and spellId == spells.fireBlast.id then
			fireBlastSpendSmoothUntil = GetTime() + fireBlastSpendSmoothWindow
		elseif spells ~= nil and spells.combustion ~= nil and spellId == spells.combustion.id then
			local snapshot = snapshotData.snapshots[spells.combustion.id]
			if snapshot ~= nil then
				local duration = ReadDescriptionDuration(spells.combustion, "|cFFFF8800TRB:|r Could not read Combustion's duration from its spell description; using %d sec.")
				snapshot.buff:InitializeCustom(duration or spells.combustion.duration)
			end
			TRB.Data.lookupDirty = true
		end
	end

	if TRB.Data.character.specId == 3 and event == "UNIT_SPELLCAST_SUCCEEDED" then
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
		if spells ~= nil and spells.iceLance ~= nil and spellId == spells.iceLance.id then
			local snapshot = spells.fingersOfFrost and snapshotData.snapshots
				and snapshotData.snapshots[spells.fingersOfFrost.id]
			if snapshot ~= nil then
				snapshot.buff:ArmProcSpend()
			end
			-- The cast takes Thermal Void with it, so the glow speaks for Fingers of Frost again.
			if thermalVoidEndsAt ~= nil then
				thermalVoidEndsAt = nil
				SetFingersOfFrostGlow(spells, IsButtonLit(spells.iceLance.id))
			end
		elseif spells ~= nil and spells.glacialSpike ~= nil and spellId == spells.glacialSpike.id then
			local snapshot = spells.fingersOfFrost and snapshotData.snapshots
				and snapshotData.snapshots[spells.fingersOfFrost.id]
			if snapshot ~= nil and talents:IsTalentActive(spells.flashFreeze) then
				snapshot.buff:ArmProcGain()
			end
		end
	end
end

local function UpdateSnapshot()
	Character:UpdateSnapshot()
	--local currentTime = GetTime()
end

---Generic player-aura hook invoked by Functions/Aura.lua on every player UNIT_AURA. Re-samples
---Arcane Surge mid-cast, so a Spellfire Sphere gained after the cast started still counts.
---@param info UnitAuraUpdateInfo?
function TRB.Functions.Class:OnPlayerUnitAura(info)
	if arcaneSurgeCasting then
		SampleArcaneSurgeDuration()
	end
end

---Refreshes the Arcane Salvo stack count from Arcane Barrage's cast count. The value is secret in
---combat, so it is stored raw and never compared.
local function RefreshArcaneSalvoStacks()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	if not (spells and spells.arcaneSalvo) then
		return
	end

	snapshotData.attributes.arcaneSalvoStacks = C_Spell.GetSpellCastCount(spells.arcaneSalvo.id) or 0
end

---Refreshes a glow-tracked proc's time left from the Cooldown Manager. The button glow owns
---whether the proc is up, so this only ever supplies the number the glow cannot carry.
---@param snapshot TRB.Classes.Snapshot?
---@param spellId integer
local function RefreshProcTimeFromCdm(snapshot, spellId)
	if snapshot == nil then
		return
	end

	local properties = snapshot.buff.customProperties
	properties.remaining = nil
	properties.remainingText = nil

	if not snapshot.buff.isActive then
		return
	end

	-- Pinned to the buff viewers, which describe the aura -- a cooldown viewer would describe the cast.
	local cdm = TRB.Functions.CooldownManager
	local trackedId = cdm:ResolveTrackedSpellId(cdm.SourceGroup.BUFF, spellId)
	if trackedId == nil then
		return
	end

	-- Only the bar viewer leaves a subtracted remaining value; elsewhere take Blizzard's own countdown
	-- text, which is empty when that viewer's timers are off -- a settings answer, not a value.
	local remainingOk, remaining = cdm:Read(trackedId, cdm.Signal.REMAINING, cdm.SourceKind.BUFF_BAR)
	if remainingOk then
		properties.remaining = remaining
	else
		local textOk, remainingText = cdm:Read(trackedId, cdm.Signal.REMAINING_TEXT, cdm.SourceGroup.BUFF)
		if textOk and remainingText ~= nil and (issecretvalue(remainingText) or remainingText ~= "") then
			properties.remainingText = remainingText
		end
	end
end

local function UpdateSnapshot_Arcane()
	local currentTime = GetTime()
	UpdateSnapshot()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots
	local arcaneSurge = snapshots[spells.arcaneSurge.id]
	if arcaneSurge ~= nil then
		arcaneSurge.buff:GetRemainingTime(currentTime)
	end
	local prismaticBolt = snapshots[spells.prismaticBolt.id]
	if prismaticBolt ~= nil then
		prismaticBolt.buff:GetRemainingTime(currentTime)
	end

	-- Nothing announces Overpowered Missiles running out unspent.
	local overpoweredMissiles = snapshots[spells.overpoweredMissiles.id]
	if overpoweredMissiles ~= nil and overpoweredMissiles.buff.isActive
		and currentTime >= (overpoweredMissiles.buff.attributes.endTime or 0) then
		overpoweredMissiles.buff:Reset()
		TRB.Data.lookupDirty = true
	end

	RefreshProcTimeFromCdm(snapshots[spells.clearcasting.id], spells.clearcasting.attributes.cdmSpellId)
	RefreshProcTimeFromCdm(snapshots[spells.overpoweredMissiles.id], spells.overpoweredMissiles.id)
end

local function UpdateSnapshot_Fire()
	local currentTime = GetTime()
	UpdateSnapshot()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots
	if spells and spells.fireBlast and snapshots[spells.fireBlast.id] then
		snapshots[spells.fireBlast.id].cooldown:Refresh(true)
	end
	local combustion = snapshots[spells.combustion.id]
	if combustion ~= nil then
		combustion.buff:GetRemainingTime(currentTime)
	end
end

---Refreshes the Shatter stack count on the current target from the Cooldown Manager.
---`shatterTracked` separates a down debuff (known zero) from an untracked spell (renders "??").
local function RefreshShatterStacks()
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	local attributes = snapshotData.attributes
	local wasTracked = attributes.shatterTracked == true
	local wasActive = attributes.shatterActive == true

	attributes.shatterStacks = nil
	attributes.shatterTracked = false
	attributes.shatterActive = false

	if spells ~= nil and spells.shatter ~= nil then
		-- Unpinned: the debuff is on our target, so a cooldown viewer holds it, not a buff viewer.
		local cdm = TRB.Functions.CooldownManager
		local trackedId = cdm:ResolveTrackedSpellId(cdm.SourceGroup.ANY, spells.shatter.id)
		if trackedId ~= nil then
			attributes.shatterTracked = true
			local stacksOk, stacks = cdm:Read(trackedId, cdm.Signal.APPLICATIONS, cdm.SourceGroup.ANY)
			if stacksOk then
				attributes.shatterStacks = stacks
				attributes.shatterActive = true
			end
		end
	end

	if wasTracked ~= attributes.shatterTracked or wasActive ~= attributes.shatterActive then
		TRB.Data.lookupDirty = true
	end
end

local function UpdateSnapshot_Frost()
	local currentTime = GetTime()
	UpdateSnapshot()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots

	RefreshShatterStacks()
	RefreshProcTimeFromCdm(snapshots[spells.brainFreeze.id], spells.brainFreeze.id)

	local fingersOfFrost = snapshots[spells.fingersOfFrost.id]
	if fingersOfFrost ~= nil and fingersOfFrost.buff:RefreshProcCharges(currentTime) ~= nil then
		TRB.Data.lookupDirty = true
	end
end

---Checks whether a Shatter custom indicator's mode matches the talented hero tree.
---@param mode string? # "disabled", "spellslinger", "frostfire", or "enabled"
---@return boolean
local function ShatterCustomIndicatorActive(mode)
	if mode == "enabled" then
		return true
	elseif mode == "spellslinger" then
		return TRB.Data.character.spellslingerTalented == true
	elseif mode == "frostfire" then
		return TRB.Data.character.frostfireTalented == true
	end
	return false
end

-- Wiped and refilled every pass: stack index -> the custom indicator color that owns that node.
local shatterCustomIndicatorByStack = {}

local SHATTER_CHARGE_SLOT = "shatterCharge"
-- Set while Ice Lance charges may have gated colors up, so the stack view knows to take them down.
local shatterChargeOverlaysShown = false
-- Per-charge scratch: the stack each gated color starts at, and its color, in ascending stack order.
local shatterChargeRangeValues = {}
local shatterChargeRangeColors = {}

---Takes down the Ice Lance charge colors, giving each node its own fill back.
---@param group TRB.Classes.BarGroup
local function HideShatterChargeOverlays(group)
	if not shatterChargeOverlaysShown then
		return
	end
	shatterChargeOverlaysShown = false
	for x = 1, group.maxNodes do
		local node = group:GetNode(x)
		local slot = node and node:GetOverlaySlot(SHATTER_CHARGE_SLOT)
		if slot ~= nil then
			slot:HideRangeOverlays()
			slot:SetParentFillHidden(false)
		end
	end
end

---Paints one Ice Lance charge. Gates recolor its fill once the count reaches a custom indicator's
---stack inside it or, without one, a full Ice Lance's worth.
---@param node TRB.Classes.BarNode
---@param chargeMin number # The stack count where this charge starts
---@param chargeMax number # The stack count that fills it
---@param shatterStacks number # Possibly secret
---@param barColors table
---@param shatterColors table
---@param stackThreshold number
---@param thresholdEnabled boolean
---@param fillIndicated boolean?
---@param rangeTexture string?
local function UpdateShatterChargeColors(node, chargeMin, chargeMax, shatterStacks, barColors, shatterColors, stackThreshold, thresholdEnabled, fillIndicated, rangeTexture)
	local values = shatterChargeRangeValues
	local colors = shatterChargeRangeColors
	wipe(values)
	wipe(colors)
	if not fillIndicated then
		for stack = chargeMin + 1, chargeMax do
			local indicator = shatterCustomIndicatorByStack[stack]
			if indicator ~= nil then
				table.insert(values, stack)
				table.insert(colors, indicator)
			end
		end
		-- Only charges ending on a multiple are a full Ice Lance; 18-20 with Polished Focus is not.
		if #values == 0 and thresholdEnabled and stackThreshold > 0 and chargeMax % stackThreshold == 0 then
			table.insert(values, chargeMax)
			table.insert(colors, shatterColors.threshold)
		end
	end

	local slot = node:GetOverlaySlot(SHATTER_CHARGE_SLOT)
	if #values == 0 then
		if slot ~= nil then
			slot:HideRangeOverlays()
			slot:SetParentFillHidden(false)
		end
		return
	end

	shatterChargeOverlaysShown = true
	slot = node:GetOrCreateOverlaySlot(SHATTER_CHARGE_SLOT)
	slot:CreateRangeOverlays(#values)

	-- The baseline gate takes over painting the bar color so the node's own fill can go transparent.
	local baseline = slot:GetRangeBaselineIndex()
	slot:SetParentFillHidden(true)
	slot:SetRangeOverlayTexture(baseline, rangeTexture)
	Color:ApplyRangeOverlayFillColor(slot, baseline, barColors.bar)
	slot:ShowRangeOverlay(baseline)

	for index = 1, #values do
		slot:SetRangeOverlayThreshold(index, values[index])
		slot:SetRangeOverlayTexture(index, rangeTexture)
		Color:ApplyRangeOverlayFillColor(slot, index, colors[index])
		slot:SetRangeOverlayValue(index, shatterStacks)
		slot:ShowRangeOverlay(index)
	end
	for index = #values + 1, #slot.rangeOverlayFrames do
		slot:HideRangeOverlay(index)
	end
end

---Updates the Shatter bar nodes (Frost only).
---The count is secret, so every node takes the raw value and stepped min/max does the filling.
---@param specSettings table
---@param specCacheSettings TRB.Classes.Settings.SpecializationSettingsBase
---@param barColors table # Indicator-resolved bar/border/background colors for the Shatter bar
---@param fillIndicated boolean? # An indicator owns the fill, overriding the threshold and custom indicator colors
local function UpdateShatter(specSettings, specCacheSettings, barColors, fillIndicated)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	if not (barGroups and barGroups.shatter) then
		return
	end

	local shatterStacks = snapshotData.attributes.shatterStacks or 0
	local maxShatter = spells.shatter.maxStacks

	local shatterColors = specSettings.colors and specSettings.colors.bars and specSettings.colors.bars.shatter
	if shatterColors == nil then
		return
	end

	local backgroundRed, backgroundGreen, backgroundBlue, backgroundAlpha = Color:GetRGBAFromString(barColors.background, true)

	local stackThreshold = TRB.Data.character.shatterStackThreshold or spells.shatter.attributes.stackThreshold
	local thresholdEnabled = shatterColors.threshold ~= nil and shatterColors.threshold.enabled == true

	-- First indicator on a stack wins, so two set to the same stack cannot fight over the node.
	wipe(shatterCustomIndicatorByStack)
	if not fillIndicated and shatterColors.customIndicators ~= nil then
		for index = 1, #shatterColors.customIndicators do
			local indicator = shatterColors.customIndicators[index]
			if indicator.value ~= nil and shatterCustomIndicatorByStack[indicator.value] == nil and ShatterCustomIndicatorActive(indicator.mode) then
				shatterCustomIndicatorByStack[indicator.value] = indicator
			end
		end
	end

	local group = barGroups.shatter
	local bounds = group.nodeBounds
	if bounds ~= nil then
		-- The charge colors replace the bar's fill, so they take its texture, which Lock Bar swaps for the main bar's.
		local textures = specCacheSettings.textures
		local rangeTexture = textures and ((not textures.lockBar and textures.shatterBar) or textures.resourceBar)
		for x = 1, group.nodeCount do
			local shatterNode = group:GetNode(x)
			local chargeMin, chargeMax = bounds[x], bounds[x + 1]
			if shatterNode and chargeMax ~= nil then
				-- At the node's own scale, a plain count fills the same way a secret one does.
				Bar:SetBarNodeValue(specCacheSettings, nodeKeys.shatter[x], shatterNode, shatterStacks, chargeMax)
				Color:ApplyFillColor(shatterNode, barColors.bar)
				Bar:ApplyNodeIndicators(shatterNode, "shatterBar")
				shatterNode:SetBorderColor(barColors.border)
				shatterNode:SetBackgroundColor(backgroundRed, backgroundGreen, backgroundBlue, backgroundAlpha)
				UpdateShatterChargeColors(shatterNode, chargeMin, chargeMax, shatterStacks, barColors, shatterColors, stackThreshold or 0, thresholdEnabled, fillIndicated, rangeTexture)
			end
		end
		return
	end
	HideShatterChargeOverlays(group)

	for x = 1, maxShatter do
		local shatterNode = group:GetNode(x)
		if shatterNode then
			Bar:SetBarNodeValue(specCacheSettings, nodeKeys.shatter[x], shatterNode, shatterStacks)

			local fillColor = barColors.bar
			if shatterCustomIndicatorByStack[x] ~= nil then
				fillColor = shatterCustomIndicatorByStack[x]
			-- Every multiple of the threshold, not just the first: 5, 10, 15, 20, or 6, 12, 18 with Polished Focus.
			elseif not fillIndicated and thresholdEnabled and stackThreshold and stackThreshold > 0 and x % stackThreshold == 0 then
				fillColor = shatterColors.threshold
			end

			Color:ApplyFillColor(shatterNode, fillColor)
			Bar:ApplyNodeIndicators(shatterNode, "shatterBar")
			shatterNode:SetBorderColor(barColors.border)
			shatterNode:SetBackgroundColor(backgroundRed, backgroundGreen, backgroundBlue, backgroundAlpha)
		end
	end
end


-- Enabled range slots for the current tick, rebuilt in place and sorted by start value.
local arcaneSalvoActiveRanges = {}
local function ArcaneSalvoRangeSort(a, b)
	return a.value < b.value
end

---Updates the Arcane Salvo bar (Arcane only). The count is secret, so SetBarNodeValue passes it
---through unscaled and the node's own range does the filling.
---@param specSettings table
---@param specCacheSettings TRB.Classes.Settings.SpecializationSettingsBase
---@param barColors table # Indicator-resolved bar/border/background colors for the Arcane Salvo bar
---@param fillIndicated boolean? # An indicator owns the fill, so the range recolor stands down
local function UpdateArcaneSalvo(specSettings, specCacheSettings, barColors, fillIndicated)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

	if not (barGroups and barGroups.arcaneSalvo) then
		return
	end

	local node = barGroups.arcaneSalvo:GetNode(1)
	if node == nil then
		return
	end

	local colors = specSettings.colors and specSettings.colors.bars and specSettings.colors.bars.arcaneSalvo
	if colors == nil then
		return
	end

	local maxStacks = TRB.Data.character.arcaneSalvoMaxStacks or spells.arcaneSalvo.maxStacks
	if arcaneSalvoAppliedMax ~= maxStacks then
		node:SetMinMax(0, maxStacks)
		arcaneSalvoAppliedMax = maxStacks
	end

	local stacks = snapshotData.attributes.arcaneSalvoStacks or 0
	Bar:SetBarNodeValue(specCacheSettings, "arcaneSalvo", node, stacks, maxStacks)

	node:SetBorderColor(barColors.border)
	Color:ApplyFillColor(node, barColors.bar)
	node:SetBackgroundColorFromString(barColors.background)
	Bar:ApplyNodeIndicators(node, "arcaneSalvo")

	-- Ascending order, so a higher range's gate is levelled above the ones below it.
	wipe(arcaneSalvoActiveRanges)
	if not fillIndicated and colors.ranges ~= nil then
		for _, range in pairs(colors.ranges) do
			if range.enabled == true and type(range.value) == "number" and range.value > 0 and range.value <= maxStacks then
				table.insert(arcaneSalvoActiveRanges, range)
			end
		end
		table.sort(arcaneSalvoActiveRanges, ArcaneSalvoRangeSort)
	end

	local slot = node:GetOverlaySlot("arcaneSalvoRange")
	if #arcaneSalvoActiveRanges == 0 then
		-- Nothing to gate, so don't build the overlay frames just to hide them.
		if slot ~= nil then
			slot:HideRangeOverlays()
			slot:SetParentFillHidden(false)
		end
		return
	end

	slot = node:GetOrCreateOverlaySlot("arcaneSalvoRange")
	slot:CreateRangeOverlays(#arcaneSalvoActiveRanges)

	-- The ranges replace the bar's fill, so they take its texture, which Lock Bar swaps for the main bar's.
	local textures = specCacheSettings.textures
	local rangeTexture = textures and ((not textures.lockBar and textures.arcaneSalvoBar) or textures.resourceBar)

	-- The baseline gate takes over painting the bar color so the node's own fill can go transparent.
	local baseline = slot:GetRangeBaselineIndex()
	slot:SetParentFillHidden(true)
	slot:SetRangeOverlayTexture(baseline, rangeTexture)
	Color:ApplyRangeOverlayFillColor(slot, baseline, barColors.bar)
	slot:ShowRangeOverlay(baseline)

	for index = 1, #arcaneSalvoActiveRanges do
		local range = arcaneSalvoActiveRanges[index]
		slot:SetRangeOverlayThreshold(index, range.value)
		slot:SetRangeOverlayTexture(index, rangeTexture)
		Color:ApplyRangeOverlayFillColor(slot, index, range)
		slot:SetRangeOverlayValue(index, stacks)
		slot:ShowRangeOverlay(index)
	end
	for index = #arcaneSalvoActiveRanges + 1, #slot.rangeOverlayFrames do
		slot:HideRangeOverlay(index)
	end
end


-- Each spec's built-in indicators, by specId, and the talents they can't be met without; any one of a list will do.
local indicatorGates = {
	-- Arcane
	[1] = {
		arcaneSurge = "arcaneSurge",
		arcaneSurgeEnd = "arcaneSurge",
		overpoweredMissiles = "overpoweredMissiles",
		prismaticBolt = { "prismaticBolt", "prismaticBolt2", "prismaticBolt3" },
		clearcasting2 = "improvedClearcasting",
		clearcasting3 = "improvedClearcasting",
	},
	-- Fire
	[2] = {
		combustion = "combustion",
		combustionEnd = "combustion",
		frostfireEmpowerment = "frostfireEmpowerment",
	},
	-- Frost
	[3] = {
		brainFreeze = { "brainFreeze", "wintertide" },
		fingersOfFrost = { "fingersOfFrost", "flashFreeze", "everlastingFrost", "crystallineRefraction" },
		fingersOfFrost2 = { "fingersOfFrost", "flashFreeze", "everlastingFrost", "crystallineRefraction" },
		frostfireEmpowerment = "frostfireEmpowerment",
	},
}
if heatingUpUntracked then
	indicatorGates[2].heatingUp = false
end

-- Reused per-tick scratch tables for UpdateResourceBar (see conditionMap/barColorMap sites).
-- Held in one table so UpdateResourceBar gains a single upvalue rather than one per site.
local scratch = {
	-- Shared by the specs' indicator calls; only one runs per tick.
	gateState1 = Color:NewIndicatorGateState(),
	conditionMap1 = {},
	manaBarColors1 = {},
	iciclesBarColors1 = {},
	shatterBarColors1 = {},
	arcaneChargesBarColors1 = {},
	arcaneSalvoBarColors1 = {},
	fireBlastBarColors1 = {},
	manaBarTargets1 = {},
	iciclesBarTargets1 = {},
	shatterBarTargets1 = {},
	arcaneChargesBarTargets1 = {},
	arcaneSalvoBarTargets1 = {},
	fireBlastBarTargets1 = {},
	indicatorTargets1 = {},
	barColorMap1 = {},
	clearcastingCues = {
		{ id = "clearcasting", threshold = 1 },
		{ id = "clearcasting2", threshold = 2 },
		{ id = "clearcasting3", threshold = 3 },
	},
	fingersOfFrostCues = {
		{ id = "fingersOfFrostCharge1", threshold = 1 },
		{ id = "fingersOfFrostCharge2", threshold = 2 },
	},
}

local function UpdateResourceBar()
	local refreshText = false
	local classSettings = TRB.Data.settings.mage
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

	if TRB.Data.character.maxResource == nil then
		return
	end

	if snapshotData.attributes == nil or snapshotData.attributes.resourceModified == nil then
		return
	end

	if TRB.Data.character.specId == 1 then
		if TRB.Data.character.maxResource2 == nil then
			return
		end
		local specSettings = classSettings.arcane
		local specCacheSettings = TRB.Data.specCache.mage_arcane.settings
		UpdateSnapshot_Arcane()
		if snapshotData.attributes.isTracking then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
			local snapshots = snapshotData.snapshots

			-- Indicators resolve ahead of the bars' visibility guards: the health bar and cast bar have
			-- their own visibility, so they still need coloring when a resource bar is set to Never Show.
			local sharedColors = specSettings.colors.shared
			local arcaneSurgeBuff = snapshots[spells.arcaneSurge.id].buff
			local arcaneSurgeActive = arcaneSurgeBuff.isActive == true
			local arcaneSurgeEndMet = false
			if arcaneSurgeActive then
				local timeThreshold = 0
				if specSettings.endOf.arcaneSurge.mode == "gcd" then
					local gcd = Character:GetCurrentGCDTime()
					timeThreshold = gcd * specSettings.endOf.arcaneSurge.gcdsMax
				elseif specSettings.endOf.arcaneSurge.mode == "time" then
					timeThreshold = specSettings.endOf.arcaneSurge.timeMax
				end
				arcaneSurgeEndMet = arcaneSurgeBuff.remaining <= timeThreshold
			end

			local clearcastingBuff = snapshots[spells.clearcasting.id].buff
			local clearcastingStacks = clearcastingBuff.isActive and (clearcastingBuff.applications or 0) or 0

			local conditionMap = scratch.conditionMap1
			wipe(conditionMap)
			conditionMap.arcaneSurge = arcaneSurgeActive
			conditionMap.arcaneSurgeEnd = arcaneSurgeActive and arcaneSurgeEndMet
			conditionMap.overpoweredMissiles = snapshots[spells.overpoweredMissiles.id].buff.isActive
			conditionMap.prismaticBolt = snapshots[spells.prismaticBolt.id].buff.isActive
			conditionMap.clearcasting = clearcastingStacks >= 1
			conditionMap.clearcasting2 = clearcastingStacks >= 2
			conditionMap.clearcasting3 = clearcastingStacks >= 3

			local manaBarColors = scratch.manaBarColors1
			wipe(manaBarColors)
			manaBarColors.bar = specSettings.colors.bar.base
			manaBarColors.border = specSettings.colors.bar.border.color
			manaBarColors.background = specSettings.colors.bar.background.color
			local arcaneChargesBarColors = scratch.arcaneChargesBarColors1
			wipe(arcaneChargesBarColors)
			arcaneChargesBarColors.bar = specSettings.colors.comboPoints.base
			arcaneChargesBarColors.border = specSettings.colors.comboPoints.border.color
			arcaneChargesBarColors.background = specSettings.colors.comboPoints.background.color
			local arcaneSalvoColors = specSettings.colors.bars and specSettings.colors.bars.arcaneSalvo
			local arcaneSalvoBarColors = scratch.arcaneSalvoBarColors1
			wipe(arcaneSalvoBarColors)
			if arcaneSalvoColors ~= nil then
				arcaneSalvoBarColors.bar = arcaneSalvoColors.bar
				arcaneSalvoBarColors.border = arcaneSalvoColors.border.color
				arcaneSalvoBarColors.background = arcaneSalvoColors.background.color
			end

			-- Wiped rather than reset to false: ApplyIndicatorColors only ever writes true, and every
			-- reader tests truthiness.
			local manaBarTargets = scratch.manaBarTargets1
			wipe(manaBarTargets)
			local arcaneChargesBarTargets = scratch.arcaneChargesBarTargets1
			wipe(arcaneChargesBarTargets)
			local arcaneSalvoBarTargets = scratch.arcaneSalvoBarTargets1
			wipe(arcaneSalvoBarTargets)
			local indicatorTargets = scratch.indicatorTargets1
			wipe(indicatorTargets)
			indicatorTargets.manaBar = manaBarTargets
			indicatorTargets.arcaneChargesBar = arcaneChargesBarTargets
			indicatorTargets.arcaneSalvo = arcaneSalvoBarTargets

			local barColorMap = scratch.barColorMap1
			wipe(barColorMap)
			barColorMap.manaBar = manaBarColors
			barColorMap.arcaneChargesBar = arcaneChargesBarColors
			barColorMap.arcaneSalvo = arcaneSalvoBarColors

			TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, indicatorTargets,
				Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates[TRB.Data.character.specId], spells, talents))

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
				local currentCharges = snapshotData.attributes.resource2 or 0
				local cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha = Color:GetRGBAFromString(arcaneChargesBarColors.background, true)
				for x = 1, TRB.Data.character.maxResource2 do
					local cpColor = specSettings.colors.comboPoints.base
					local filled = currentCharges >= x

					if filled then
						if (specSettings.comboPoints.sameColor and currentCharges == (TRB.Data.character.maxResource2 - 1)) or (not specSettings.comboPoints.sameColor and x == (TRB.Data.character.maxResource2 - 1)) then
							cpColor = specSettings.colors.comboPoints.penultimate
						elseif (specSettings.comboPoints.sameColor and currentCharges == (TRB.Data.character.maxResource2)) or x == TRB.Data.character.maxResource2 then
							cpColor = specSettings.colors.comboPoints.final
						end
					end

					-- An indicator on the fill wins over the per-node base/penultimate/final choice.
					if indicatorTargets.arcaneChargesBar.bar then
						cpColor = arcaneChargesBarColors.bar
					end

					if barGroups and barGroups.secondary then
						local chargeNode = barGroups.secondary:GetNode(x)
						if chargeNode then
							Bar:SetBarNodeValue(specCacheSettings, nodeKeys.comboPoint[x], chargeNode, filled and 1 or 0, 1)
							Bar:ApplyNodeIndicators(chargeNode, "arcaneChargesBar")
							chargeNode:SetBorderColor(arcaneChargesBarColors.border)
							TRB.Functions.Color:ApplyFillColor(chargeNode, cpColor)
							chargeNode:SetBackgroundColor(cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha)
						end
					end
				end
			end

			if specSettings.displayBar.arcaneSalvo ~= nil and not specSettings.displayBar.arcaneSalvo.neverShow then
				refreshText = true
				UpdateArcaneSalvo(specSettings, specCacheSettings, arcaneSalvoBarColors, arcaneSalvoBarTargets.bar)
			end

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
		end

		-- Audio cues (independent of bar visibility)
		do
			local arcaneSpells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
			local arcaneSnapshots = snapshotData.snapshots
			TRB.Functions.AudioCues:UpdateCounter(specSettings, snapshotData, "arcaneCharges", snapshotData.attributes.resource2)

			-- The highest stack crossed wins, and the lower two can also play when a spend drops onto them.
			local clearcasting = arcaneSnapshots[arcaneSpells.clearcasting.id].buff
			local clearcastingStacks = clearcasting.isActive and (clearcasting.applications or 0) or 0
			TRB.Functions.AudioCues:FireValueGroup(specSettings, snapshotData, "clearcastingStacks",
				clearcastingStacks, scratch.clearcastingCues)

			TRB.Functions.AudioCues:Fire(specSettings, snapshotData, "prismaticBolt",
				arcaneSnapshots[arcaneSpells.prismaticBolt.id].buff.isActive == true)
			TRB.Functions.AudioCues:Fire(specSettings, snapshotData, "overpoweredMissiles",
				arcaneSnapshots[arcaneSpells.overpoweredMissiles.id].buff.isActive == true)
		end
		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 2 then
		local specSettings = classSettings.fire
		local specCacheSettings = TRB.Data.specCache.mage_fire.settings
		UpdateSnapshot_Fire()
		if snapshotData.attributes.isTracking then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
			local snapshots = snapshotData.snapshots

			-- Indicators resolve ahead of the bars' visibility guards: the health bar and cast bar have
			-- their own visibility, so they still need coloring when a resource bar is set to Never Show.
			local sharedColors = specSettings.colors.shared
			local combustionBuff = snapshots[spells.combustion.id].buff
			local combustionActive = combustionBuff.isActive == true
			local combustionEndMet = false
			if combustionActive then
				local timeThreshold = 0
				if specSettings.endOf.combustion.mode == "gcd" then
					local gcd = Character:GetCurrentGCDTime()
					timeThreshold = gcd * specSettings.endOf.combustion.gcdsMax
				elseif specSettings.endOf.combustion.mode == "time" then
					timeThreshold = specSettings.endOf.combustion.timeMax
				end
				combustionEndMet = combustionBuff.remaining <= timeThreshold
			end

			local conditionMap = scratch.conditionMap1
			wipe(conditionMap)
			conditionMap.combustion = combustionActive
			conditionMap.combustionEnd = combustionActive and combustionEndMet
			conditionMap.hotStreak = snapshots[spells.hotStreak.id].buff.isActive
			conditionMap.heatingUp = snapshots[spells.heatingUp.id].buff.isActive
			conditionMap.frostfireEmpowerment = snapshots[spells.frostfireEmpowerment.id].buff.isActive

			local manaBarColors = scratch.manaBarColors1
			wipe(manaBarColors)
			manaBarColors.bar = specSettings.colors.bar.base
			manaBarColors.border = specSettings.colors.bar.border.color
			manaBarColors.background = specSettings.colors.bar.background.color
			-- The fill stays unseeded: each charge has its own color unless an indicator claims it.
			local fireBlastColors = specCacheSettings.colors.bars and specCacheSettings.colors.bars.fireBlastCharges
			local fireBlastBarColors = scratch.fireBlastBarColors1
			wipe(fireBlastBarColors)
			if fireBlastColors ~= nil then
				fireBlastBarColors.border = fireBlastColors.border.color
				fireBlastBarColors.background = fireBlastColors.background.color
			end

			-- Wiped rather than reset to false: ApplyIndicatorColors only ever writes true, and every
			-- reader tests truthiness.
			local manaBarTargets = scratch.manaBarTargets1
			wipe(manaBarTargets)
			local fireBlastBarTargets = scratch.fireBlastBarTargets1
			wipe(fireBlastBarTargets)
			local indicatorTargets = scratch.indicatorTargets1
			wipe(indicatorTargets)
			indicatorTargets.manaBar = manaBarTargets
			indicatorTargets.fireBlastChargesBar = fireBlastBarTargets

			local barColorMap = scratch.barColorMap1
			wipe(barColorMap)
			barColorMap.manaBar = manaBarColors
			barColorMap.fireBlastChargesBar = fireBlastBarColors

			TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, indicatorTargets,
				Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates[TRB.Data.character.specId], spells, talents))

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

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText

			-- Fire Blast Charges secondary bar
			if not specSettings.displayBar.secondary.neverShow and not secretCountBarsHidden then
				if spells and spells.fireBlast and barGroups and barGroups.secondary then
					local fireBlastCooldown = GetFireBlastCooldownSnapshot(spells)
					local maxCharges = GetFireBlastMaxCharges(fireBlastCooldown)
					local charges = fireBlastCooldown and fireBlastCooldown.charges or maxCharges
					local isRecharging = fireBlastCooldown and fireBlastCooldown.isActive == true
					local rechargeDurationObject = nil
					if fireBlastCooldown ~= nil and isRecharging then
						rechargeDurationObject = fireBlastCooldown:GetDurationObject()
					end
					local fireBlastNodeCount = SyncFireBlastChargeNodes(maxCharges, specCacheSettings) or 0

					-- The recharging node is charges+1, which a secret count cannot name. The tracker's
					-- fill edge lands on it instead, and the recharge bar rides that edge.
					barGroups.secondary:SetChargeTrackerValue(charges)
					barGroups.secondary:SetChargeRechargeAppearance(
						specCacheSettings.textures.comboPointsBar,
						GetFireBlastRechargeColors(fireBlastColors, fireBlastNodeCount)
					)
					barGroups.secondary:SetChargeRechargeDuration(isRecharging and rechargeDurationObject or nil)

					-- Smoothing a refill fights the recharge overlay handing off to the node, so it is
					-- allowed only while a spend is in flight.
					local smoothCharges = GetTime() < fireBlastSpendSmoothUntil

					refreshText = true
					for x = 1, fireBlastNodeCount do
						local chargeNode = barGroups.secondary:GetNode(x)
						if chargeNode then
							local cpKey = nodeKeys.comboPoint[x]
							chargeNode:ClearTimerDuration()
							chargeNode:SetMinMax(x - 1, x)
							TRB.Data.cache.values.bar[cpKey] = nil
							chargeNode:SetValue(charges, smoothCharges and chargeNode.smooth == true)
							if fireBlastColors then
								-- An indicator on the fill wins over each charge's own color.
								local fillColor = fireBlastBarTargets.bar and fireBlastBarColors.bar
									or (fireBlastColors.nodeColors and fireBlastColors.nodeColors[nodeKeys.charge[x]])
								if fillColor then
									TRB.Functions.Color:ApplyFillColor(chargeNode, fillColor)
								end
								chargeNode:SetBorderColor(fireBlastBarColors.border)
								chargeNode:SetBackgroundColorFromString(fireBlastBarColors.background)
							end
							Bar:ApplyNodeIndicators(chargeNode, "fireBlastChargesBar")
						end
					end
				end
			end
		end

		-- Audio cues (independent of bar visibility)
		do
			local fireSpells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
			local fireSnapshots = snapshotData.snapshots
			TRB.Functions.AudioCues:Fire(specSettings, snapshotData, "hotStreak",
				fireSnapshots[fireSpells.hotStreak.id].buff.isActive == true)
			TRB.Functions.AudioCues:Fire(specSettings, snapshotData, "heatingUp",
				fireSnapshots[fireSpells.heatingUp.id].buff.isActive == true)
			TRB.Functions.AudioCues:Fire(specSettings, snapshotData, "frostfireEmpowerment",
				fireSnapshots[fireSpells.frostfireEmpowerment.id].buff.isActive == true)
		end
		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	elseif TRB.Data.character.specId == 3 then
		local specSettings = classSettings.frost
		local specCacheSettings = TRB.Data.specCache.mage_frost.settings
		UpdateSnapshot_Frost()
		if snapshotData.attributes.isTracking then
			local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
			local snapshots = snapshotData.snapshots

			-- Indicators resolve ahead of the bars' visibility guards: the health bar and cast bar have
			-- their own visibility, so they still need coloring when a resource bar is set to Never Show.
			local sharedColors = specSettings.colors.shared
			local fingersOfFrostBuff = snapshots[spells.fingersOfFrost.id].buff
			local fingersOfFrostCharges = fingersOfFrostBuff.isActive and (fingersOfFrostBuff.applications or 0) or 0
			local conditionMap = scratch.conditionMap1
			wipe(conditionMap)
			conditionMap.fingersOfFrost = fingersOfFrostCharges >= 1
			conditionMap.fingersOfFrost2 = fingersOfFrostCharges >= 2
			conditionMap.brainFreeze = snapshots[spells.brainFreeze.id].buff.isActive
			conditionMap.frostfireEmpowerment = snapshots[spells.frostfireEmpowerment.id].buff.isActive

			local manaBarColors = scratch.manaBarColors1
			wipe(manaBarColors)
			manaBarColors.bar = specSettings.colors.bar.base
			manaBarColors.border = specSettings.colors.bar.border.color
			manaBarColors.background = specSettings.colors.bar.background.color
			local iciclesBarColors = scratch.iciclesBarColors1
			wipe(iciclesBarColors)
			iciclesBarColors.bar = specSettings.colors.comboPoints.base
			iciclesBarColors.border = specSettings.colors.comboPoints.border.color
			iciclesBarColors.background = specSettings.colors.comboPoints.background.color
			local shatterColors = specSettings.colors.bars and specSettings.colors.bars.shatter
			local shatterBarColors = nil
			if shatterColors then
				shatterBarColors = scratch.shatterBarColors1
				wipe(shatterBarColors)
				shatterBarColors.bar = shatterColors.bar
				shatterBarColors.border = shatterColors.border.color
				shatterBarColors.background = shatterColors.background.color
			end
			-- Wiped rather than reset to false: ApplyIndicatorColors only ever writes true, and every
			-- reader tests truthiness.
			local manaBarTargets = scratch.manaBarTargets1
			wipe(manaBarTargets)
			local iciclesBarTargets = scratch.iciclesBarTargets1
			wipe(iciclesBarTargets)
			local shatterBarTargets = scratch.shatterBarTargets1
			wipe(shatterBarTargets)
			local indicatorTargets = scratch.indicatorTargets1
			wipe(indicatorTargets)
			indicatorTargets.manaBar = manaBarTargets
			indicatorTargets.iciclesBar = iciclesBarTargets
			indicatorTargets.shatterBar = shatterBarTargets

			local barColorMap = scratch.barColorMap1
			wipe(barColorMap)
			barColorMap.manaBar = manaBarColors
			barColorMap.iciclesBar = iciclesBarColors
			barColorMap.shatterBar = shatterBarColors

			TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, indicatorTargets,
				Color:GetUnavailableIndicators(scratch.gateState1, indicatorGates[TRB.Data.character.specId], spells, talents))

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

			-- Icicles bar (only when Icicles is talented, i.e. maxResource2 > 0)
			if not specSettings.displayBar.secondary.neverShow and (TRB.Data.character.maxResource2 or 0) > 0 then
				refreshText = true
				local currentIcicles = snapshots[spells.icicles.id].buff.applications or 0
				local maxIcicles = spells.icicles.maxStacks
				local cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha = Color:GetRGBAFromString(iciclesBarColors.background, true)
				for x = 1, maxIcicles do
					local cpColor = specSettings.colors.comboPoints.base
					local filled = currentIcicles >= x

					if filled then
						if (specSettings.colors.comboPoints.sameColor and currentIcicles == (maxIcicles - 1)) or (not specSettings.colors.comboPoints.sameColor and x == (maxIcicles - 1)) then
							cpColor = specSettings.colors.comboPoints.penultimate
						elseif (specSettings.colors.comboPoints.sameColor and currentIcicles == maxIcicles) or x == maxIcicles then
							cpColor = specSettings.colors.comboPoints.final
						end
					end

					-- An indicator on the fill wins over the per-node base/penultimate/final choice.
					if indicatorTargets.iciclesBar.bar then
						cpColor = iciclesBarColors.bar
					end

					if barGroups and barGroups.secondary then
						local icicleNode = barGroups.secondary:GetNode(x)
						if icicleNode then
							Bar:SetBarNodeValue(specCacheSettings, nodeKeys.comboPoint[x], icicleNode, filled and 1 or 0, 1)
							Bar:ApplyNodeIndicators(icicleNode, "iciclesBar")
							icicleNode:SetBorderColor(iciclesBarColors.border)
							TRB.Functions.Color:ApplyFillColor(icicleNode, cpColor)
							icicleNode:SetBackgroundColor(cpBackgroundRed, cpBackgroundGreen, cpBackgroundBlue, cpBackgroundAlpha)
						end
					end
				end
			end

			if specSettings.displayBar.shatter and not specSettings.displayBar.shatter.neverShow then
				refreshText = true
				UpdateShatter(specSettings, specCacheSettings, shatterBarColors, indicatorTargets.shatterBar.bar)
			end

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
			refreshText = Bar:UpdatePetBars(barGroups, snapshotData, specCacheSettings) or refreshText
		end

		-- Audio cues (independent of bar visibility)
		do
			local frostSpells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
			local frostSnapshots = snapshotData.snapshots
			TRB.Functions.AudioCues:UpdateCounter(specSettings, snapshotData, "icicles",
				frostSnapshots[frostSpells.icicles.id].buff.applications or 0)

			-- Charges are Lua-tracked, so the second-charge cue wins when a proc takes you straight to
			-- two, and the first-charge cue can offer a play-on-drop for spending back down to one.
			local fingersOfFrost = frostSnapshots[frostSpells.fingersOfFrost.id].buff
			local fingersOfFrostStacks = fingersOfFrost.isActive and (fingersOfFrost.applications or 0) or 0
			TRB.Functions.AudioCues:FireValueGroup(specSettings, snapshotData, "fingersOfFrostCharges",
				fingersOfFrostStacks, scratch.fingersOfFrostCues)

			TRB.Functions.AudioCues:Fire(specSettings, snapshotData, "brainFreeze",
				frostSnapshots[frostSpells.brainFreeze.id].buff.isActive == true)
			TRB.Functions.AudioCues:Fire(specSettings, snapshotData, "frostfireEmpowerment",
				frostSnapshots[frostSpells.frostfireEmpowerment.id].buff.isActive == true)
		end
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
		specCache.mage_arcane.talents:GetTalents()
		FillSpellData_Arcane()
		Character:LoadFromSpecializationCache(specCache.mage_arcane)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
		local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Arcane
		Bar:UpdateSanityCheckValues(specCache.mage_arcane.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#arcaneSurge"] = spells.arcaneSurge.icon
		lookup["#arcaneSalvo"] = spells.arcaneSalvo.icon
		lookup["#clearcasting"] = spells.clearcasting.icon
		lookup["#prismaticBolt"] = spells.prismaticBolt.icon
		lookup["#overpoweredMissiles"] = spells.overpoweredMissiles.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		-- Manual tracking only runs while Arcane is played, so anything banked is stale by now.
		snapshotData.snapshots[spells.arcaneSurge.id].buff:Reset()
		snapshotData.snapshots[spells.clearcasting.id].buff:Reset()
		clearcastingShownAt = nil
		snapshotData.snapshots[spells.prismaticBolt.id].buff:Reset()
		snapshotData.snapshots[spells.overpoweredMissiles.id].buff:Reset()
		arcaneSurgeCasting = false
		arcaneSurgeCastDuration = nil
		SeedProcsFromGlow()

		-- Ensure resource snapshots are initialized before bar construction.
		TRB.Functions.Class:EventRegistration()

		-- Seed the stack count; from here SPELL_UPDATE_USES on Arcane Barrage owns it.
		RefreshArcaneSalvoStacks()

		if TRB.Data.barConstructedForSpec ~= "mage_arcane" then
			talents = specCache.mage_arcane.talents
			TRB.Data.barConstructedForSpec = "mage_arcane"
			ConstructResourceBar(specCache.mage_arcane.settings)
		end
	elseif TRB.Data.character.specId == 2 then
		specCache.mage_fire.talents:GetTalents()
		FillSpellData_Fire()
		Character:LoadFromSpecializationCache(specCache.mage_fire)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
		local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Fire
		Bar:UpdateSanityCheckValues(specCache.mage_fire.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#combustion"] = spells.combustion.icon
		lookup["#heatingUp"] = spells.heatingUp.icon
		lookup["#hotStreak"] = spells.hotStreak.icon
		lookup["#frostfireEmpowerment"] = spells.frostfireEmpowerment.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		-- Manual tracking only runs while Fire is played, so anything banked is stale by now.
		snapshotData.snapshots[spells.combustion.id].buff:Reset()
		snapshotData.snapshots[spells.heatingUp.id].buff:Reset()
		snapshotData.snapshots[spells.hotStreak.id].buff:Reset()
		snapshotData.snapshots[spells.frostfireEmpowerment.id].buff:Reset()
		SeedProcsFromGlow()

		-- Ensure resource snapshots are initialized before bar construction.
		TRB.Functions.Class:EventRegistration()

		-- Sync Fire Blast node count from the snapshot cooldown after EventRegistration populates spell data.
		do
			local fireSpells = specCache.mage_fire.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
			local fireBlastCooldown = GetFireBlastCooldownSnapshot(fireSpells, true)
			local maxCharges = GetFireBlastMaxCharges(fireBlastCooldown)
			SyncFireBlastChargeNodes(maxCharges, specCache.mage_fire.settings)
		end

		if TRB.Data.barConstructedForSpec ~= "mage_fire" then
			talents = specCache.mage_fire.talents
			TRB.Data.barConstructedForSpec = "mage_fire"
			ConstructResourceBar(specCache.mage_fire.settings)
		end
	elseif TRB.Data.character.specId == 3 then
		specCache.mage_frost.talents:GetTalents()
		FillSpellData_Frost()
		Character:LoadFromSpecializationCache(specCache.mage_frost)

		local spellsData = TRB.Data.spellsData --[[@as TRB.Classes.SpellsData]]
		local spells = spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
		local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		---@type TRB.Classes.TargetData
		TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

		TRB.Functions.RefreshLookupData = RefreshLookupData_Frost
		Bar:UpdateSanityCheckValues(specCache.mage_frost.settings)

		local lookup = TRB.Data.lookup or {}
		lookup["#shatter"] = spells.shatter.icon
		lookup["#fingersOfFrost"] = spells.fingersOfFrost.icon
		lookup["#brainFreeze"] = spells.brainFreeze.icon
		lookup["#frostfireEmpowerment"] = spells.frostfireEmpowerment.icon
		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = {}

		-- Manual tracking only runs while Frost is played, so anything banked is stale by now.
		snapshotData.snapshots[spells.fingersOfFrost.id].buff:Reset()
		snapshotData.snapshots[spells.fingersOfFrost.id].buff:ResetProcCharges()
		snapshotData.snapshots[spells.brainFreeze.id].buff:Reset()
		snapshotData.snapshots[spells.frostfireEmpowerment.id].buff:Reset()
		thermalVoidEndsAt = nil
		SeedProcsFromGlow()

		-- Ensure resource snapshots are initialized before bar construction.
		TRB.Functions.Class:EventRegistration()

		if TRB.Data.barConstructedForSpec ~= "mage_frost" then
			talents = specCache.mage_frost.talents
			TRB.Data.barConstructedForSpec = "mage_frost"
			ConstructResourceBar(specCache.mage_frost.settings)
		end

		C_Timer.After(0, function()
			C_Timer.After(0.05, function()
				snapshotData.snapshots[spells.icicles.id].buff:Refresh()
			end)
		end)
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
	classId = 8,
	specCache = specCache,
	FillSpecializationCache = FillSpecializationCache,
	SwitchSpec = SwitchSpec,
	ConstructResourceBar = ConstructResourceBar,
	fillSpellData = { FillSpellData_Arcane, FillSpellData_Fire, FillSpellData_Frost },
})

-- Fire Blast charge update handler. This event is only a repaint hint; charge state
-- comes from the Fire Blast cooldown snapshot in the update path.
local function HandleFireBlastChargesEvent(spellId)
	if TRB.Data.character.specId ~= 2 then return end

	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	if not (spells and spells.fireBlast) then return end

	-- SPELL_UPDATE_CHARGES passes the spellId of the affected spell. Filter to Fire Blast.
	if spellId ~= nil and spellId ~= spells.fireBlast.id then return end

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

-- Fired Up has no overlay, but each gain fires SPELL_UPDATE_COOLDOWN on its buff's id.
local function HandleFiredUpEvent(spellId)
	if TRB.Data.character.specId ~= 2 then return end

	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	if not (spells and spells.firedUp and spells.combustion) then return end
	if spellId ~= spells.firedUp.buffId then return end
	if not talents:IsTalentActive(spells.firedUp) then return end

	local snapshot = TRB.Data.snapshotData.snapshots[spells.combustion.id]
	if snapshot == nil then return end

	-- Only an active Combustion extends; AddTimeOrInitializeCustom would otherwise start one.
	snapshot.buff:GetRemainingTime()
	if not snapshot.buff.isActive then return end
	snapshot.buff:AddTimeOrInitializeCustom(spells.firedUp.attributes.combustionExtension)

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

-- Arcane Salvo stack changes fire SPELL_UPDATE_USES on Arcane Barrage, whose cast count carries them.
local function HandleArcaneSalvoEvent(spellId)
	if TRB.Data.character.specId ~= 1 then return end

	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	if not (spells and spells.arcaneSalvo) then return end
	if spellId ~= spells.arcaneSalvo.id then return end

	RefreshArcaneSalvoStacks()

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

-- Every Fingers of Frost charge change fires SPELL_UPDATE_USES on Ice Lance, not on the buff itself.
---@param spellId integer?
---@param baseSpellId integer?
local function HandleFingersOfFrostEvent(spellId, baseSpellId)
	if TRB.Data.character.specId ~= 3 then return end

	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	if not (spells and spells.iceLance and spells.fingersOfFrost) then return end
	-- The event names the button by Ice Lance or by what replaced it.
	if spellId ~= spells.iceLance.id and baseSpellId ~= spells.iceLance.id then return end

	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshot = snapshotData and snapshotData.snapshots and snapshotData.snapshots[spells.fingersOfFrost.id]
	if snapshot == nil then return end

	local outcome = snapshot.buff:HandleProcChargeEvent()
	LogProc("fingers of frost counts a", outcome)
	-- While Thermal Void holds the glow, the count is all the tracker has to go on.
	if thermalVoidEndsAt ~= nil then
		SetFingersOfFrostGlow(spells, IsButtonLit(spells.iceLance.id))
	end

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Ice Lance glows while any Fingers of Frost charge is up, which is what separates a full loss from a spend.
---@param spellId integer?
---@param isShow boolean
local function HandleFingersOfFrostGlowEvent(spellId, isShow)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	if not (spells and spells.iceLance and spells.fingersOfFrost) then return end
	if spellId ~= spells.iceLance.id then return end

	-- Flag only: the charge count and the spend arm stay with SPELL_UPDATE_USES, so a misread here can wipe neither.
	SetFingersOfFrostGlow(spells, isShow)
	LogProc("ice lance glow", isShow and "show" or "hide", thermalVoidEndsAt ~= nil and "under thermal void" or nil)
end

---Thermal Void names its buff on SPELL_UPDATE_COOLDOWN when gained, and lights Ice Lance until the next one.
---@param spellId integer
local function HandleThermalVoidGainEvent(spellId)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	if not (spells and spells.thermalVoid and spells.iceLance and spells.fingersOfFrost) then return end
	if spellId ~= spells.thermalVoid.id then return end

	thermalVoidEndsAt = GetTime() + spells.thermalVoid.duration
	SetFingersOfFrostGlow(spells, IsButtonLit(spells.iceLance.id))
	LogProc("thermal void gain")
end

---Brain Freeze shows as Flurry's glow.
---@param spellId integer?
---@param isShow boolean
local function HandleBrainFreezeGlowEvent(spellId, isShow)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
	if not (spells and spells.flurry and spells.brainFreeze) then return end
	if spellId ~= spells.flurry.id then return end

	local snapshots = TRB.Data.snapshotData and TRB.Data.snapshotData.snapshots
	local snapshot = snapshots and snapshots[spells.brainFreeze.id]
	if snapshot == nil then return end

	if isShow then
		-- Never GetRemainingTime this buff: there is no endTime behind it to expire against.
		snapshot.buff:InitializeCustomSimple(false)
	else
		snapshot.buff:Reset()
	end

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Arcane Missiles glows while any Clearcasting is up: a show with none counted is the first stack, and a hide is
---the last one gone.
---@param spellId integer?
---@param isShow boolean
local function HandleClearcastingGlowEvent(spellId, isShow)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	if not (spells and spells.arcaneMissiles and spells.clearcasting) then return end
	if spellId ~= spells.arcaneMissiles.id then return end

	local snapshots = TRB.Data.snapshotData and TRB.Data.snapshotData.snapshots
	local snapshot = snapshots and snapshots[spells.clearcasting.id]
	if snapshot == nil then return end

	if not isShow then
		snapshot.buff:Reset()
	elseif not snapshot.buff.isActive then
		-- Never GetRemainingTime this buff: there is no endTime behind it to expire against.
		snapshot.buff:InitializeCustomSimple(true)
		clearcastingShownAt = GetTime()
	else
		return
	end

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Clearcasting and Overpowered Missiles each name their buff on SPELL_UPDATE_COOLDOWN when gained. For
---Clearcasting that is the only sign of a stack past the first; for Overpowered Missiles, of the proc at all.
---@param spellId integer
local function HandleArcaneProcGainEvent(spellId)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	if not (spells and spells.clearcasting and spells.overpoweredMissiles) then return end

	local snapshots = TRB.Data.snapshotData and TRB.Data.snapshotData.snapshots
	if snapshots == nil then return end

	if spellId == spells.clearcasting.attributes.gainEventId then
		local snapshot = snapshots[spells.clearcasting.id]
		if snapshot == nil then return end

		-- The first stack is the glow's to count, whichever of the two lands first.
		local buff = snapshot.buff
		if not buff.isActive or clearcastingShownAt == GetTime() then
			LogProc("clearcasting gain left to the glow")
			return
		end

		local stacks = buff.applications or 1
		LogProc("clearcasting gain at", stacks)
		if stacks >= (TRB.Data.character.clearcastingMaxStacks or spells.clearcasting.maxStacks) then return end
		buff.applications = stacks + 1
	elseif spellId == spells.overpoweredMissiles.id then
		local snapshot = snapshots[spells.overpoweredMissiles.id]
		if snapshot == nil or not talents:IsTalentActive(spells.overpoweredMissiles) then return end

		-- Never GetRemainingTime this buff: the snapshot update ends it by this clock.
		snapshot.buff:InitializeCustomSimple(false)
		snapshot.buff.attributes.endTime = GetTime() + spells.overpoweredMissiles.duration
		LogProc("overpowered missiles gain")
	else
		return
	end

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Tracks Prismatic Bolt from its action button glow, timed from the spell's duration.
---@param spellId integer
---@param isShow boolean
local function HandlePrismaticBoltGlowEvent(spellId, isShow)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
	if not (spells and spells.prismaticBolt) then return end
	if spellId ~= spells.prismaticBolt.id then return end

	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshot = snapshotData and snapshotData.snapshots and snapshotData.snapshots[spells.prismaticBolt.id]
	if snapshot == nil then return end

	if isShow then
		snapshot.buff:InitializeCustom(spells.prismaticBolt.duration)
	else
		snapshot.buff:Reset()
	end

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Tracks Heating Up from its activation overlay, on a client that names the overlay. It does not refresh while
---up, and its step up to Hot Streak is ended by Hot Streak's own glow.
---@param spellId integer?
---@param isShow boolean
local function HandleHeatingUpOverlayEvent(spellId, isShow)
	if heatingUpUntracked then return end
	-- A hide-all carries no spell id and is always followed by a re-show of whatever is still up.
	if spellId == nil then return end

	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	if not (spells and spells.heatingUp) then return end
	if spellId ~= spells.heatingUp.id then return end

	local snapshots = TRB.Data.snapshotData and TRB.Data.snapshotData.snapshots
	local snapshot = snapshots and snapshots[spellId]
	if snapshot == nil then return end

	if isShow then
		local heatingUp = spells.heatingUp
		StartProcTimer(snapshot, heatingUp.duration * Character:GetCurrentGCDTime() / heatingUp.attributes.baseGcd)
	else
		snapshot.buff:Reset()
	end

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Hot Streak shows as the glow on Pyroblast and Flamestrike. It does not refresh while up.
---@param spellId integer?
---@param isShow boolean
local function HandleHotStreakGlowEvent(spellId, isShow)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	if not (spells and spells.hotStreak and spells.pyroblast and spells.flamestrike) then return end
	if not (IsGlowId(spells.pyroblast, spellId) or IsGlowId(spells.flamestrike, spellId)) then return end

	local snapshots = TRB.Data.snapshotData and TRB.Data.snapshotData.snapshots
	local snapshot = snapshots and snapshots[spells.hotStreak.id]
	if snapshot == nil then return end

	LogProc("hot streak glow", isShow and "show" or "hide", spellId)
	if isShow then
		StartProcTimer(snapshot, spells.hotStreak.duration)
		local heatingUp = snapshots[spells.heatingUp.id]
		if heatingUp ~= nil then
			heatingUp.buff:Reset()
		end
	elseif IsGlowLit(spells.pyroblast, spellId) or IsGlowLit(spells.flamestrike, spellId) then
		-- A hide for one name can leave another lit.
		return
	else
		snapshot.buff:Reset()
	end

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

-- DIAGNOSTIC (12.2): whether Heating Up and Hot Streak name their buff on SPELL_UPDATE_COOLDOWN, and whether a loss
-- does too, to weigh against the Hot Streak glow tallies.
---@param spellId integer
local function LogFireProcCooldownEvent(spellId)
	if TRB.Data.countedChargeLog == nil then return end

	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	if not (spells and spells.heatingUp and spells.hotStreak) then return end

	if spellId == spells.heatingUp.id then
		LogProc("cooldown event names heating up")
	elseif spellId == spells.hotStreak.id then
		local snapshot = TRB.Data.snapshotData.snapshots[spells.hotStreak.id]
		LogProc("cooldown event names hot streak", snapshot ~= nil and snapshot.buff.isActive and "tracked up" or "tracked down")
	end
end

---Tracks Frostfire Empowerment, on Fire or Frost, from the glow on the Frostfire Bolt button.
---@param spellId integer?
---@param isShow boolean
local function HandleFrostfireEmpowermentGlowEvent(spellId, isShow)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
	if not (spells and spells.frostfireBolt and spells.frostfireEmpowerment) then return end
	if spellId ~= spells.frostfireBolt.id then return end

	local snapshots = TRB.Data.snapshotData and TRB.Data.snapshotData.snapshots
	local snapshot = snapshots and snapshots[spells.frostfireEmpowerment.id]
	if snapshot == nil then return end

	if isShow then
		StartProcTimer(snapshot, spells.frostfireEmpowerment.duration)
	else
		snapshot.buff:Reset()
	end

	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Updates data based on spell events
local function HandleSpellEvents(self, event, ...)
	-- First because it fires far more often than the rest.
	if event == "SPELL_UPDATE_COOLDOWN" then
		local spellId = ...
		if issecretvalue(spellId) or spellId == nil then return end
		if TRB.Data.character.specId == 1 then
			HandleArcaneProcGainEvent(spellId)
		elseif TRB.Data.character.specId == 2 then
			HandleFiredUpEvent(spellId)
			LogFireProcCooldownEvent(spellId)
		elseif TRB.Data.character.specId == 3 then
			HandleThermalVoidGainEvent(spellId)
		end
	elseif event == "SPELL_UPDATE_CHARGES" then
		local spellId = ...
		HandleFireBlastChargesEvent(spellId)
	elseif event == "SPELL_UPDATE_USES" then
		local spellId, baseSpellId = ...
		if issecretvalue(spellId) or issecretvalue(baseSpellId) then return end
		if TRB.Data.character.specId == 1 then
			HandleArcaneSalvoEvent(spellId)
		elseif TRB.Data.character.specId == 3 then
			HandleFingersOfFrostEvent(spellId, baseSpellId)
		end
	elseif event == "SPELL_ACTIVATION_OVERLAY_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_HIDE" then
		local spellId = ...
		if issecretvalue(spellId) then return end
		if TRB.Data.character.specId == 2 then
			HandleHeatingUpOverlayEvent(spellId, event == "SPELL_ACTIVATION_OVERLAY_SHOW")
		end
	elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
		local spellId = ...
		if issecretvalue(spellId) then return end
		local isShow = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
		if TRB.Data.character.specId == 1 then
			HandlePrismaticBoltGlowEvent(spellId, isShow)
			HandleClearcastingGlowEvent(spellId, isShow)
		elseif TRB.Data.character.specId == 2 then
			HandleFrostfireEmpowermentGlowEvent(spellId, isShow)
			HandleHotStreakGlowEvent(spellId, isShow)
		elseif TRB.Data.character.specId == 3 then
			HandleFrostfireEmpowermentGlowEvent(spellId, isShow)
			HandleFingersOfFrostGlowEvent(spellId, isShow)
			HandleBrainFreezeGlowEvent(spellId, isShow)
		end
	end
end

spellEventFrame:SetScript("OnEvent", HandleSpellEvents)

function TRB.Functions.Class:CheckCharacter()
	local specId = TRB.Flavor.GetSpecializationIndex()
	if specId ~= TRB.Data.character.specId then
		SwitchSpec()
	end
	Character:CheckCharacter()
	TRB.Data.character.className = "mage"
	TRB.Data.character.maxResource = UnitPowerMax("player", TRB.Data.resource)

	if TRB.Data.character.specId == 1 then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
		TRB.Data.character.specName = "arcane"
		TRB.Data.character.compositeKey = "mage_arcane"
		local sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings

		-- Arcane Charges max is always 4 (fixed game value).
		local maxComboPoints = 4

		local arcaneTalents = TRB.Data.specCache.mage_arcane and TRB.Data.specCache.mage_arcane.talents
		TRB.Data.character.arcaneSalvoTalented = arcaneTalents ~= nil and arcaneTalents:IsTalentActive(spells.arcaneSalvo) == true

		-- Spellfire Salvo raises the stack cap above Arcane Salvo's base.
		local arcaneSalvoMaxStacks = spells.arcaneSalvo.maxStacks or 20
		if arcaneTalents ~= nil and arcaneTalents:IsTalentActive(spells.spellfireSalvo) then
			arcaneSalvoMaxStacks = arcaneSalvoMaxStacks + (spells.spellfireSalvo.attributes.maxStacksMod or 5)
		end
		-- So does the Midnight Season 3 two-piece.
		if TRB.Functions.Item:HasSetBonus(TRB.Classes.Mainline.Mage.ArcaneSpells.midnightSeason3SetKey, 2) then
			arcaneSalvoMaxStacks = arcaneSalvoMaxStacks + (spells.arcaneSalvo.attributes.midnightSeason3MaxStacksMod or 5)
		end
		TRB.Data.character.arcaneSalvoMaxStacks = arcaneSalvoMaxStacks

		local clearcastingMaxStacks = spells.clearcasting.maxStacks
		if arcaneTalents ~= nil and arcaneTalents:IsTalentActive(spells.improvedClearcasting) then
			clearcastingMaxStacks = clearcastingMaxStacks + spells.improvedClearcasting.attributes.maxStacksMod
		end
		TRB.Data.character.clearcastingMaxStacks = clearcastingMaxStacks

		if sharedSettings ~= nil then
			if maxComboPoints ~= TRB.Data.character.maxResource2 then
				TRB.Data.character.maxResource2 = maxComboPoints
				local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
				if barGroups and barGroups.secondary then
					barGroups.secondary:Show()
					Bar:ApplyBarGroupsLayout(sharedSettings, barGroups)
					Bar:ApplyBarGroupsAppearance(sharedSettings, barGroups)
				end
			end
		end
	elseif TRB.Data.character.specId == 2 then
		TRB.Data.character.specName = "fire"
		TRB.Data.character.compositeKey = "mage_fire"
		local fireSpells2 = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
		local fireBlastCooldown = GetFireBlastCooldownSnapshot(fireSpells2, true)
		local maxFBCharges = GetFireBlastMaxCharges(fireBlastCooldown)
		TRB.Data.character.maxResource2 = maxFBCharges
	elseif TRB.Data.character.specId == 3 then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
		TRB.Data.character.specName = "frost"
		TRB.Data.character.compositeKey = "mage_frost"
		local sharedSettings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings

		local frostTalents = TRB.Data.specCache.mage_frost and TRB.Data.specCache.mage_frost.talents
		local maxIcicles = 0
		if frostTalents and frostTalents:IsTalentActive(spells.icicles) then
			maxIcicles = 5
		end

		-- Polished Focus makes Ice Lance consume one more Shatter stack, moving the threshold marks.
		local shatterStackThreshold = spells.shatter.attributes.stackThreshold
		if frostTalents and frostTalents:IsTalentActive(spells.polishedFocus) then
			shatterStackThreshold = shatterStackThreshold + spells.polishedFocus.attributes.stackThresholdMod
		end
		local shatterStackThresholdChanged = shatterStackThreshold ~= TRB.Data.character.shatterStackThreshold
		TRB.Data.character.shatterStackThreshold = shatterStackThreshold

		TRB.Data.character.spellslingerTalented = frostTalents ~= nil and frostTalents:IsTalentActive(spells.splinteringSorcery) == true
		TRB.Data.character.frostfireTalented = frostTalents ~= nil and frostTalents:IsTalentActive(spells.frostfireBolt) == true

		if sharedSettings ~= nil then
			if maxIcicles ~= TRB.Data.character.maxResource2 then
				TRB.Data.character.maxResource2 = maxIcicles
				if TRB.Frames.barGroups and TRB.Frames.barGroups.primary then
					Bar:SetPosition(sharedSettings, TRB.Frames.barGroups.primary:GetContainerFrame())
				end
			end

			-- Ice Lance charges are sized and ranged by the stacks each one takes.
			local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
			if shatterStackThresholdChanged and barGroups and barGroups.shatter
				and sharedSettings.bars.shatter ~= nil and sharedSettings.bars.shatter.chargeView then
				Bar:ApplyBarGroupsLayout(sharedSettings, barGroups)
				Bar:ApplyBarGroupsAppearance(sharedSettings, barGroups)
			end
		end
	end
end

function TRB.Functions.Class:EnableEvents()
	if TRB.Data.character.specId == 1 then
		spellEventFrame:RegisterEvent("SPELL_UPDATE_USES")
		spellEventFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
	elseif TRB.Data.character.specId == 2 then
		spellEventFrame:RegisterEvent("SPELL_UPDATE_CHARGES")
		spellEventFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
		if not heatingUpUntracked then
			spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW")
			spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_HIDE")
		end
		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
	elseif TRB.Data.character.specId == 3 then
		spellEventFrame:RegisterEvent("SPELL_UPDATE_USES")
		spellEventFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
		spellEventFrame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
	end
end

-- Ungated on purpose: EventRegistration calls this once specId has already flipped, so a spec check
-- here would strand the outgoing spec's events.
function TRB.Functions.Class:DisableEvents()
	spellEventFrame:UnregisterEvent("SPELL_UPDATE_CHARGES")
	spellEventFrame:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
	spellEventFrame:UnregisterEvent("SPELL_UPDATE_USES")
	spellEventFrame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW")
	spellEventFrame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_HIDE")
	spellEventFrame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
	spellEventFrame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
end

function TRB.Functions.Class:EventRegistration()
	TRB.Functions.Class:DisableEvents()

	if TRB.Data.character.specId == 1 and TRB.Data.settings.core.enabled.mage.arcane then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Mana
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = Enum.PowerType.ArcaneCharges
		TRB.Data.resource2Factor = 1
		TRB.Functions.Class:EnableEvents()
	elseif TRB.Data.character.specId == 2 and TRB.Data.settings.core.enabled.mage.fire then
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Mana
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = nil
		TRB.Data.resource2Factor = 1
		TRB.Functions.Class:EnableEvents()
	elseif TRB.Data.character.specId == 3 and TRB.Data.settings.core.enabled.mage.frost then
		local spells = TRB.Data.specCache["mage_frost"].spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
		TRB.Data.specSupported = true
		TRB.Data.resource = Enum.PowerType.Mana
		TRB.Data.resourceFactor = 1
		TRB.Data.resource2 = "SPELL"
		TRB.Data.resource2Id = spells.icicles.id
		TRB.Data.resource2Factor = 1
		TRB.Functions.Class:EnableEvents()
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

		-- Arcane (1) always has Arcane Charges; Frost (3) has Icicles only if talented (maxResource2 > 0)
		local hasSecondary = TRB.Data.character.specId == 1 or (TRB.Data.character.specId == 2 and not secretCountBarsHidden) or (TRB.Data.character.specId == 3 and (TRB.Data.character.maxResource2 or 0) > 0)

		local entries = TRB.Functions.BarVisibility:BeginEntries()
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.primary, sharedSettings and sharedSettings.displayBar.primary, true, 1, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.secondary, sharedSettings and sharedSettings.displayBar.secondary, hasSecondary, TRB.Data.character.maxResource2, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.health, sharedSettings and sharedSettings.displayBar.health, true, 1, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.shatter, sharedSettings and sharedSettings.displayBar.shatter, TRB.Data.character.specId == 3 and not secretCountBarsHidden, barGroups and barGroups.shatter and barGroups.shatter.maxNodes, nil)
		TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.arcaneSalvo, sharedSettings and sharedSettings.displayBar.arcaneSalvo, TRB.Data.character.specId == 1 and TRB.Data.character.arcaneSalvoTalented == true and not secretCountBarsHidden, 1, nil)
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
	local castingFn = function()
		local c = TRB.Data.snapshotData.casting
		return c.resourceRaw ~= nil and c.resourceRaw ~= 0
	end
	local common = {
		["$casting"] = castingFn,
		["$resource"] = false, ["$mana"] = false,
		["$resourcePercent"] = false, ["$manaPercent"] = false,
		["$resourceMax"] = true, ["$manaMax"] = true,
		["$health"] = true, ["$healthMax"] = true, ["$healthPercent"] = true,
		["$absorb"] = true, ["$incomingHeal"] = true, ["$healAbsorb"] = true,
	}
	---@param spellKey string
	---@return fun(): boolean
	local function IsSnapshotActive(spellKey)
		return function()
			local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
			local snapshot = spells and spells[spellKey] and TRB.Data.snapshotData.snapshots[spells[spellKey].id]
			return snapshot ~= nil and snapshot.buff.isActive == true
		end
	end
	-- Arcane
	local arcane = {}
	for k, v in pairs(common) do arcane[k] = v end
	arcane["$comboPoints"] = true
	arcane["$arcaneCharges"] = true
	arcane["$comboPointsMax"] = true
	arcane["$arcaneChargesMax"] = true
	arcane["$arcaneSurgeTime"] = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
		local snapshot = spells and spells.arcaneSurge and TRB.Data.snapshotData.snapshots[spells.arcaneSurge.id]
		return snapshot ~= nil and snapshot.buff.isActive == true
	end
	-- Both go false untalented, where there is no Arcane Salvo to count.
	local arcaneSalvoTalentedFn = function()
		return TRB.Data.character.arcaneSalvoTalented == true
	end
	arcane["$arcaneSalvoStacks"] = arcaneSalvoTalentedFn
	arcane["$arcaneSalvoStacksMax"] = arcaneSalvoTalentedFn
	arcane["$clearcastingStacks"] = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
		local snapshot = spells and spells.clearcasting and TRB.Data.snapshotData.snapshots[spells.clearcasting.id]
		return snapshot ~= nil and snapshot.buff.isActive == true
	end
	arcane["$clearcastingStacksMax"] = true
	-- Both go false the moment the time is unknown, matching the "??" the text renders.
	arcane["$clearcastingTime"] = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
		local snapshot = spells and spells.clearcasting and TRB.Data.snapshotData.snapshots[spells.clearcasting.id]
		return snapshot ~= nil and IsProcTimeKnown(snapshot.buff)
	end
	arcane["$overpoweredMissilesTime"] = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
		local snapshot = spells and spells.overpoweredMissiles and TRB.Data.snapshotData.snapshots[spells.overpoweredMissiles.id]
		return snapshot ~= nil and IsProcTimeKnown(snapshot.buff)
	end
	arcane["$prismaticBoltTime"] = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
		local snapshot = spells and spells.prismaticBolt and TRB.Data.snapshotData.snapshots[spells.prismaticBolt.id]
		return snapshot ~= nil and snapshot.buff.isActive == true
	end
	-- Frost
	local frost = {}
	for k, v in pairs(common) do frost[k] = v end
	frost["$comboPoints"] = true
	frost["$icicles"] = true
	frost["$comboPointsMax"] = true
	frost["$iciclesMax"] = true
	-- Goes false when the count is unknown, matching the "??" the text renders.
	frost["$shatterStacks"] = function()
		return TRB.Data.snapshotData.attributes.shatterTracked == true
	end
	frost["$shatterStacksMax"] = true
	local fingersOfFrostActiveFn = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
		local snapshot = spells and spells.fingersOfFrost and TRB.Data.snapshotData.snapshots[spells.fingersOfFrost.id]
		return snapshot ~= nil and snapshot.buff.isActive == true
	end
	frost["$fingersOfFrostStacks"] = fingersOfFrostActiveFn
	frost["$fingersOfFrostStacksMax"] = true
	frost["$fingersOfFrostTime"] = fingersOfFrostActiveFn
	-- Goes false the moment the time is unknown, matching the "??" the text renders.
	frost["$brainFreezeTime"] = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]
		local snapshot = spells and spells.brainFreeze and TRB.Data.snapshotData.snapshots[spells.brainFreeze.id]
		return snapshot ~= nil and IsProcTimeKnown(snapshot.buff)
	end
	frost["$frostfireEmpowermentTime"] = IsSnapshotActive("frostfireEmpowerment")
	-- Fire
	local fireBlastChargesMaxFn = function()
		local maxCharges = TRB.Data.character.maxResource2 or 0
		return maxCharges > 0
	end
	local fireBlastTimeFn = function()
		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
		local fireBlastCooldown = GetFireBlastCooldownSnapshot(spells, true)
		return fireBlastCooldown ~= nil and fireBlastCooldown.isActive == true
	end
	local fire = {}
	for k, v in pairs(common) do fire[k] = v end
	fire["$fireBlastCharges"] = false
	fire["$fbCharges"] = false
	fire["$fireBlastChargesMax"] = fireBlastChargesMaxFn
	fire["$fbChargesMax"] = fireBlastChargesMaxFn
	fire["$fireBlastTime"] = fireBlastTimeFn
	fire["$fbTime"] = fireBlastTimeFn
	fire["$combustionTime"] = IsSnapshotActive("combustion")
	fire["$heatingUpTime"] = IsSnapshotActive("heatingUp")
	fire["$hotStreakTime"] = IsSnapshotActive("hotStreak")
	fire["$frostfireEmpowermentTime"] = IsSnapshotActive("frostfireEmpowerment")

	specValidVars = { [1] = arcane, [2] = fire, [3] = frost }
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

	if normalizedRelativeFrame == "ArcaneSalvoBar" then
		if barGroups.arcaneSalvo then
			local salvoNode = barGroups.arcaneSalvo:GetNode(1)
			if salvoNode then
				local isVisible = barGroups.arcaneSalvo.isVisible and salvoNode.isVisible
				return salvoNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	end

	if normalizedRelativeFrame == "FireBlastChargesBar" or normalizedRelativeFrame == "FireBlastCharges" then
		if barGroups.secondary then
			return barGroups.secondary:GetContainerFrame(), true, barGroups.secondary.isVisible
		end
		return nil, true, false
	end

	local shatterIndex = TRB.Functions.BarText:MatchAnchorKey(normalizedRelativeFrame, "^Shatter(%d+)$")
	if shatterIndex ~= nil then
		local index = tonumber(shatterIndex)
		if index and barGroups.shatter then
			local shatterNode = barGroups.shatter:GetNode(index)
			if shatterNode then
				local isVisible = barGroups.shatter.isVisible and shatterNode.isVisible
				return shatterNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	end

	if normalizedRelativeFrame == "FireBlastChargeRecharging" then
		if barGroups.secondary then
			local rechargeFrame = barGroups.secondary:GetChargeRechargeFrame()
			if rechargeFrame then
				-- Shown only while a charge is actually refilling, which is what hides the text.
				local isVisible = barGroups.secondary.isVisible and rechargeFrame:IsShown()
				return rechargeFrame, true, isVisible
			end
		end
		return nil, true, false
	end

	local fireBlastChargeIndex = TRB.Functions.BarText:MatchAnchorKey(normalizedRelativeFrame, "^FireBlastCharge(%d+)$")
	if fireBlastChargeIndex ~= nil then
		local chargeIndex = tonumber(fireBlastChargeIndex)
		if chargeIndex and barGroups.secondary then
			local chargeNode = barGroups.secondary:GetNode(chargeIndex)
			if chargeNode then
				local isVisible = barGroups.secondary.isVisible and chargeNode.isVisible
				return chargeNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	end

	local comboPointPrefix = "ComboPoint"
	if string.sub(normalizedRelativeFrame, 1, string.len(comboPointPrefix)) == comboPointPrefix then
		local comboPoint = tonumber(string.sub(normalizedRelativeFrame, string.len(comboPointPrefix) + 1))
		if comboPoint and barGroups.secondary then
			local chargeNode = barGroups.secondary:GetNode(comboPoint)
			if chargeNode then
				local isVisible = barGroups.secondary.isVisible and chargeNode.isVisible
				return chargeNode:GetFrame(), true, isVisible
			end
		end
		return nil, true, false
	end

	return nil, true, false
end

-- Arcane timer variables, keyed to the spell whose buff drives each one.
local arcaneTimerSpells = {
	["$arcaneSurgeTime"] = "arcaneSurge",
	["$clearcastingTime"] = "clearcasting",
	["$prismaticBoltTime"] = "prismaticBolt",
	["$overpoweredMissilesTime"] = "overpoweredMissiles",
}

-- Fire timer variables, keyed the same way. Fire Blast's recharge is checked on its own.
local fireTimerSpells = {
	["$combustionTime"] = "combustion",
	["$heatingUpTime"] = "heatingUp",
	["$hotStreakTime"] = "hotStreak",
	["$frostfireEmpowermentTime"] = "frostfireEmpowerment",
}

-- Frost timer variables, keyed the same way.
local frostTimerSpells = {
	["$fingersOfFrostTime"] = "fingersOfFrost",
	["$brainFreezeTime"] = "brainFreeze",
	["$frostfireEmpowermentTime"] = "frostfireEmpowerment",
}

---True while the buff behind any timer variable the bar text uses is up.
---@param timerSpells table<string, string>
---@return boolean
local function IsTimerBuffActive(timerSpells)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
	if spells == nil then
		return false
	end

	local activeVars = TRB.Data.activeVariables
	local snapshots = TRB.Data.snapshotData.snapshots
	for variable, spellKey in pairs(timerSpells) do
		if activeVars == nil or activeVars[variable] then
			local snapshot = spells[spellKey] and snapshots[spells[spellKey].id]
			if snapshot ~= nil and snapshot.buff.isActive == true then
				return true
			end
		end
	end
	return false
end

function TRB.Functions.Class:HasActiveTimers()
	if TRB.Data.character.specId == 1 then
		return IsTimerBuffActive(arcaneTimerSpells)
	elseif TRB.Data.character.specId == 2 then
		if IsTimerBuffActive(fireTimerSpells) then
			return true
		end

		local activeVars = TRB.Data.activeVariables
		if activeVars ~= nil and not activeVars["$fireBlastTime"] and not activeVars["$fbTime"] then
			return false
		end

		local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
		local fireBlastCooldown = GetFireBlastCooldownSnapshot(spells, true)
		return fireBlastCooldown ~= nil and fireBlastCooldown.isActive == true
	elseif TRB.Data.character.specId == 3 then
		-- Shatter's stack count is secret, so its changes can't mark the lookup dirty.
		local activeVars = TRB.Data.activeVariables
		if TRB.Data.snapshotData.attributes.shatterActive and (activeVars == nil or activeVars["$shatterStacks"]) then
			return true
		end
		return IsTimerBuffActive(frostTimerSpells)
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
