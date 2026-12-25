local _, TRB = ...

-- Class template, part 2 of 3 (the Runtime stage): what a class module gets from Install, from the class's DefineClass
-- definition. A class with abilities of its own to track fills hooks on the runtime Install returns.

TRB.Templates.Runtime = {}

local lookupChanged = TRB.Functions.BarText.LookupChanged
local Bar = TRB.Functions.Bar
local nodeKeys = Bar.nodeKeys
local Color = TRB.Functions.Color
local Character = TRB.Functions.Character
-- Inside the 20Hz tick these reuse player/pet curve results until the next power or health event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent
local Threshold = TRB.Functions.Threshold
-- With secret values, curves decide what overcaps; without them the resource is compared as a plain number.
local secretValues = TRB.Flavor.secretValues

---What Install builds for the player's class, with the hooks its class module may fill.
---@class TRB.Templates.ClassRuntime
---@field public classDef TRB.Templates.ClassDefinition
---@field public specCache table<string, TRB.Classes.SpecCache>
---@field public talents TRB.Classes.Talents?
---@field public stance string? # stance the class module last read, matched against a threshold's `stances` set
---@field public SwitchSpec fun()
---@field public ConstructResourceBar fun(settings: table)
---@field public FillSpellData table<string, fun()> # keyed by specName
---@field public CheckClassCharacter fun(spells: TRB.Classes.SpecializationSpellsBase)? # end of CheckCharacter: re-read character values the class module keeps
---@field public UpdateClassSnapshot fun(currentTime: number)? # every bar update: advance the class's own timers
---@field public OnSpellCastSucceeded fun(spellId: integer?, castGuid: string?)? # the player's UNIT_SPELLCAST_SUCCEEDED
---@field public RefreshClassLookupData fun(lookup: table, lookupLogic: table, prevState: table, activeVars: table?)? # the class's own bar text values
---@field public IsValidClassVariable fun(var: string): boolean? # bare checks of the class's own bar text values
---@field public HasClassTimers fun(): boolean? # whether a class timer is counting down

---Installs the runtime for one class and registers it with the bootstrap. Call only from the module of
---the player's class (the class file returns early otherwise).
---@param className string
---@return TRB.Templates.ClassRuntime
function TRB.Templates.Runtime:Install(className)
	local classDef = TRB.Templates.ClassDefinitions[className]
	assert(classDef ~= nil, "TwintopInsanityBar: runtime install for undefined class '" .. tostring(className) .. "'")
	TRB.Functions.Class = TRB.Functions.Class or {}

	---@class TRB.Templates.ClassRuntime
	local runtime = { classDef = classDef, specCache = {}, talents = nil, FillSpellData = {} }
	local specCache = runtime.specCache
	for _, spec in ipairs(classDef.specOrder) do
		specCache[spec.entry.compositeKey] = TRB.Classes.SpecCache:New()
	end
	TRB.Data.specCache = specCache

	Global_TwintopResourceBar = {}

	---The active spec's template definition, or nil while the character has no spec yet.
	---@return TRB.Templates.SpecDefinition?
	local function ActiveSpec()
		return classDef.specsById[TRB.Data.character.specId]
	end

	local function FillSpecializationCache()
		Global_TwintopResourceBar = { resource = { resource = 0, casting = 0 } }
		for _, spec in ipairs(classDef.specOrder) do
			local cache = specCache[spec.entry.compositeKey]
			cache.character = {
				guid = UnitGUID("player"),
				raceId = TRB.Data.character.raceId,
				classId = TRB.Data.character.classId,
				specId = spec.entry.specId,
				maxResource = spec.archetype.defaultMax,
				effects = {},
				items = {},
			}
			cache.spellsData.spells = spec.spellsClass:New()
			-- A cooldown ability's threshold line and icon swipe read its snapshot.
			local snapshots = cache.snapshotData.snapshots
			for _, spell in pairs(cache.spellsData.spells) do
				if spell.hasCooldown then
					snapshots[spell.id] = TRB.Classes.Snapshot:New(spell)
				end
			end
			for _, key in ipairs(spec.buffs or {}) do
				local spell = cache.spellsData.spells[key]
				-- A buff with no duration names its simple mode, or the first aura refresh would end it.
				snapshots[spell.id] = TRB.Classes.Snapshot:New(spell, nil, spell.attributes.simpleBuff)
			end
			cache.barTextVariables = { icons = {}, values = {} }
		end
	end

	---@param spec TRB.Templates.SpecDefinition
	local function Setup(spec)
		Character:FillSpecializationCacheSettings(className, spec.entry.specName)
		-- Only destroy and recreate bar groups when switching to this spec
		if TRB.Frames.barGroups == nil or TRB.Data.barConstructedForSpec ~= spec.entry.compositeKey then
			Bar:DestroyBarGroups()
			TRB.Frames.barGroups = TRB.Flavor.GetClassModule(classDef.classModuleName).BarGroupsFactory:CreateForSpec(spec.entry.specId)
		end
	end

	for _, spec in ipairs(classDef.specOrder) do
		runtime.FillSpellData[spec.entry.specName] = function()
			Setup(spec)
			local cache = specCache[spec.entry.compositeKey]
			cache.spellsData:FillSpellData()
			spec.spellsClass.FillBarTextVariables(cache)
		end
	end

	---The secondary bar's filled node count: its buff's stacks, or its power.
	---@param spec TRB.Templates.SpecDefinition
	---@param snapshotData TRB.Classes.SnapshotData
	---@return integer
	local function GetSecondaryCount(spec, snapshotData)
		local buffKey = spec.secondary.buff
		if buffKey == nil then
			return snapshotData.attributes.resource2 or 0
		end
		local buff = snapshotData.snapshots[TRB.Data.spellsData.spells[buffKey].id].buff
		return buff.isActive and buff.applications or 0
	end

	-- The secondary bar's talent gate the current layout was built with; nil until the bar is first built.
	local secondaryGateHidden = nil

	---Whether the secondary bar's talent gate hides it: the built layout's gate, which RefreshSecondaryGate keeps current.
	---@return boolean
	local function IsSecondaryGateHidden()
		if secondaryGateHidden ~= nil then
			return secondaryGateHidden
		end
		return Bar:IsBarTalentGatedHidden("secondary")
	end

	---Lays the bars out again when a buff secondary's talent gate opens or closes.
	---@param spec TRB.Templates.SpecDefinition
	local function RefreshSecondaryGate(spec)
		local hidden = Bar:IsBarTalentGatedHidden("secondary")
		if hidden == secondaryGateHidden then
			return
		end
		secondaryGateHidden = hidden
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
		local sharedSettings = specCache[spec.entry.compositeKey].settings
		if barGroups ~= nil and sharedSettings ~= nil then
			Bar:ApplyBarGroupsLayout(sharedSettings, barGroups)
		end
		TRB.Functions.BarVisibility:MarkDirty()
	end

	local function ConstructResourceBar(settings)
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
		if not TRB.Data.specSupported then
			return
		end
		local spec = ActiveSpec()
		if spec == nil then
			return
		end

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

		if barGroups and barGroups.secondary then
			if spec.secondary ~= nil then
				local maxNodes = TRB.Data.character.maxResource2 or spec.secondary.maxNodes
				barGroups.secondary:RebuildNodes(maxNodes, settings)
			else
				barGroups.secondary:Hide()
			end
		end
		secondaryGateHidden = Bar:IsBarTalentGatedHidden("secondary")

		TRB.Functions.Class:CheckCharacter()
		-- Make sure bar visibility and bar text are updated immediately.
		TRB.Functions.Class:TriggerResourceBarUpdates()
	end
	runtime.ConstructResourceBar = ConstructResourceBar

	---Whether the resource is at or above the spec's overcap threshold, where it can be compared.
	---@param spec TRB.Templates.SpecDefinition
	---@param specSettings table # The raw settings: the spec cache's composed copy carries no overcap threshold
	---@return boolean
	local function IsOvercapped(spec, specSettings)
		local maxResource = TRB.Data.character.maxResourceUnmodified
		return spec.archetype.overcap ~= nil and maxResource ~= nil and maxResource > 0
			and TRB.Data.snapshotData.attributes.resource >= Color:GetOvercapThreshold(specSettings.overcap, maxResource)
	end

	---Whether any enabled threshold ability can be cast right now, for the over-threshold text color.
	---@param specCacheSettings table
	---@return boolean
	local function AnyThresholdUsable(specCacheSettings)
		local dictionary = specCacheSettings.thresholds.thresholdDictionary
		for _, spell in ipairs(TRB.Data.cache.thresholdSpells--[=[@as TRB.Classes.SpellThreshold[]]=]) do
			local dictEntry = dictionary[spell.settingKey]
			if (dictEntry == nil or dictEntry.enabled == true) and spell:IsKnown()
				and (not spell.isTalent or runtime.talents:IsTalentActive(spell)) and spell:IsUsable() then
				return true
			end
		end
		return false
	end

	---Refreshes lookup/lookupLogic for the archetype's variables: $resource and its named alias, the
	---max and percent forms, $casting, and the secondary resource when the spec has one.
	local function RefreshLookupData()
		local spec = ActiveSpec()
		if spec == nil then
			return
		end
		local sharedSettings = specCache[spec.entry.compositeKey].settings
		local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		local archetype = spec.archetype
		local variable = "$" .. archetype.variable

		local prevState = TRB.Data.prevLookupState or {}
		local lookup = TRB.Data.lookup or {}
		local lookupLogic = TRB.Data.lookupLogic or {}
		local activeVars = TRB.Data.activeVariables

		if not activeVars or activeVars[variable] or activeVars["$resource"] or activeVars["$casting"]
			or activeVars[variable .. "Max"] or activeVars["$resourceMax"]
			or activeVars[variable .. "Percent"] or activeVars["$resourcePercent"] then
			local normalizedResource = snapshotData.attributes.resourceModified
			local textColors = sharedSettings.colors.text
			local currentColor = Color:GetResolvedTextColor("current", textColors.current.color)
			local castingColor = Color:GetResolvedTextColor("casting", textColors.casting.color)
			local castingResource = snapshotData.casting.resourceFinal
			local resourcePercent = UnitPowerPercent("player", archetype.powerType)

			-- The live value's text takes the overcap color, when one applies, in place of currentColor.
			local overcapColor, curveColor = nil, nil
			if archetype.overcap ~= nil and TRB.Data.character.inCombat then
				if textColors.overThreshold.enabled and AnyThresholdUsable(sharedSettings) then
					currentColor = Color:GetResolvedTextColor("overThreshold", textColors.overThreshold.color, "current")
				end
				if textColors.overcap.enabled and not (spec.stealth and TRB.Data.character.isStealthed == true) then
					-- The raw settings: the spec cache's composed copy carries no overcap threshold.
					local specSettings = TRB.Data.settings[className][spec.entry.specName]
					if secretValues then
						local overcapCurve = Color:BuildOvercapTextCurve(specSettings, currentColor, "overcap", textColors.overcap.color)
						if overcapCurve ~= nil then
							curveColor = UnitPowerPercent("player", archetype.powerType, true, overcapCurve)
						end
					elseif IsOvercapped(spec, specSettings) then
						overcapColor = Color:GetResolvedTextColor("overcap", textColors.overcap.color)
					end
				end
			end
			local valueColor = overcapColor or currentColor

			lookupLogic["$resource"] = normalizedResource
			lookupLogic[variable] = normalizedResource
			lookupLogic["$resourceMax"] = TRB.Data.character.maxResourceUnmodified
			lookupLogic[variable .. "Max"] = TRB.Data.character.maxResourceUnmodified
			lookupLogic["$resourcePercent"] = resourcePercent
			lookupLogic[variable .. "Percent"] = resourcePercent
			lookupLogic["$casting"] = castingResource

			local resourceFormatted = snapshotData.formatted.resourceAbbrev or ""
			if lookupChanged(prevState, variable, resourceFormatted, valueColor, curveColor ~= nil) then
				local formatted = curveColor ~= nil and curveColor:WrapTextInColorCode(resourceFormatted) or Color:WrapText(valueColor, resourceFormatted)
				lookup[variable] = formatted
				lookup["$resource"] = formatted
			end
			if lookupChanged(prevState, variable .. "Max", TRB.Data.character.maxResourceUnmodified, currentColor) then
				local formatted = Color:WrapText(currentColor, TRB.Functions.String:ConvertToAbbreviatedNumber(TRB.Data.character.maxResourceUnmodified))
				lookup[variable .. "Max"] = formatted
				lookup["$resourceMax"] = formatted
			end
			local percentFormatted = snapshotData.formatted.resourcePercent or ""
			if lookupChanged(prevState, variable .. "Percent", percentFormatted, valueColor, curveColor ~= nil) then
				local formatted = curveColor ~= nil and curveColor:WrapTextInColorCode(percentFormatted) or Color:WrapText(valueColor, percentFormatted)
				lookup[variable .. "Percent"] = formatted
				lookup["$resourcePercent"] = formatted
			end
			if lookupChanged(prevState, "$casting", castingResource, castingColor) then
				lookup["$casting"] = Color:WrapText(castingColor, TRB.Functions.String:ConvertToAbbreviatedNumber(castingResource))
			end
		end

		local secondary = spec.secondary
		if secondary ~= nil and secondary.variable ~= nil then
			local secondaryVariable = "$" .. secondary.variable
			if not activeVars or activeVars[secondaryVariable] or activeVars[secondaryVariable .. "Max"] then
				local current = snapshotData.attributes.resource2 or 0
				local max = TRB.Data.character.maxResource2 or secondary.maxNodes
				lookupLogic[secondaryVariable] = current
				lookupLogic[secondaryVariable .. "Max"] = max
				if lookupChanged(prevState, secondaryVariable, current) then
					lookup[secondaryVariable] = tostring(current)
				end
				if lookupChanged(prevState, secondaryVariable .. "Max", max) then
					lookup[secondaryVariable .. "Max"] = tostring(max)
				end
			end
		end

		if spec.stealth and (not activeVars or activeVars["$inStealth"]) then
			lookup["$inStealth"] = ""
			lookupLogic["$inStealth"] = TRB.Data.character.isStealthed == true
		end

		if runtime.RefreshClassLookupData ~= nil then
			runtime.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
		end

		TRB.Data.lookup = lookup
		TRB.Data.lookupLogic = lookupLogic
	end

	local function UpdateSnapshot()
		if runtime.UpdateClassSnapshot ~= nil then
			runtime.UpdateClassSnapshot(GetTime())
		end
	end

	-- Reused per-tick scratch tables so UpdateResourceBar allocates nothing.
	local scratch = {
		conditionMap = {}, barColors = {}, barColorMap = {}, comboPointColors = {}, comboPointNodeColors = {},
		claimed = { comboPointsBar = {} },
	}

	-- Each spec's built-in indicators by the buff they follow, which they can't be met without.
	local indicatorGates = {}
	for _, spec in ipairs(classDef.specOrder) do
		if spec.indicators ~= nil then
			local gates = {}
			for _, indicator in ipairs(spec.indicators) do
				gates[indicator.key] = indicator.buff
			end
			indicatorGates[spec] = gates
		end
	end
	local indicatorGateState = Color:NewIndicatorGateState()

	local thresholdBar = TRB.Classes.ThresholdBar:New()
	local thresholdState = TRB.Classes.ThresholdState:New()
	local thresholdData = TRB.Classes.ThresholdData:New()

	---How many seconds before a buff ends its ending indicator turns on.
	---@param endOfSettings table
	---@return number
	local function GetEndOfWindow(endOfSettings)
		if endOfSettings.mode == "gcd" then
			return Character:GetCurrentGCDTime() * endOfSettings.gcdsMax
		elseif endOfSettings.mode == "time" then
			return endOfSettings.timeMax
		end
		return 0
	end

	local function UpdateResourceBar()
		local refreshText = false
		local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]

		-- Always call HideResourceBar first to ensure visibility is correctly determined
		-- even if we return early due to missing data
		Bar:HideResourceBar()

		if not (barGroups and barGroups.primary) then
			return
		end
		local primaryNode = barGroups.primary:GetNode(1)
		if primaryNode == nil or TRB.Data.character.maxResource == nil then
			return
		end
		if snapshotData.attributes == nil or snapshotData.attributes.resource == nil then
			return
		end
		local spec = ActiveSpec()
		if spec == nil then
			return
		end

		local specSettings = TRB.Data.settings[className][spec.entry.specName]
		local specCacheSettings = specCache[spec.entry.compositeKey].settings
		UpdateSnapshot()
		-- A secondary its gate hides draws nothing and feeds no audio cue.
		local secondaryShown = spec.secondary ~= nil and not IsSecondaryGateHidden()
		local secondaryCount = secondaryShown and GetSecondaryCount(spec, snapshotData) or 0

		if snapshotData.attributes.isTracking then
			-- Indicators resolve ahead of the primary bar's visibility guard: the health bar and cast bar
			-- have their own visibility, so they still need coloring when the resource bar is set to Never Show.
			local sharedColors = specSettings.colors.shared
			local powerType = spec.archetype.powerType
			local isStealthed = spec.stealth == true and TRB.Data.character.isStealthed == true
			local conditionMap = scratch.conditionMap
			wipe(conditionMap)
			conditionMap.borderStealth = isStealthed
			-- Overcap's combat gate is its Only In Combat modifier.
			conditionMap.borderOvercap = not isStealthed and (secretValues or IsOvercapped(spec, specSettings))
			local unavailable = nil
			if spec.indicators ~= nil then
				local spells = TRB.Data.spellsData.spells
				unavailable = Color:GetUnavailableIndicators(indicatorGateState, indicatorGates[spec], spells, runtime.talents)
				for i = 1, #spec.indicators do
					local indicator = spec.indicators[i]
					local snapshot = snapshotData.snapshots[spells[indicator.buff].id]
					local isMet = snapshot ~= nil and snapshot.buff.isActive
					if isMet and indicator.endOf ~= nil then
						isMet = snapshot.buff.remaining <= GetEndOfWindow(specSettings.endOf[indicator.endOf.key])
					end
					conditionMap[indicator.key] = isMet
				end
			end
			local barColors = scratch.barColors
			local barColorMap = scratch.barColorMap
			local comboPointColors = scratch.comboPointColors
			local claimed = scratch.claimed
			if not Color:IsIndicatorPassCurrent(sharedColors, conditionMap, barColorMap, claimed, unavailable) then
				wipe(barColors)
				barColors.bar = specSettings.colors.bar.base
				barColors.border = specSettings.colors.bar.border.color
				barColors.background = specSettings.colors.bar.background.color
				wipe(barColorMap)
				barColorMap.resourceBar = barColors
				wipe(comboPointColors)
				if spec.secondary ~= nil then
					comboPointColors.bar = specSettings.colors.comboPoints.base
					comboPointColors.border = specSettings.colors.comboPoints.border.color
					comboPointColors.background = specSettings.colors.comboPoints.background.color
					barColorMap.comboPointsBar = comboPointColors
				end
				wipe(claimed.comboPointsBar)
				Color:ResolveIndicatorPass(sharedColors, barColorMap, claimed)
			end

			if not specSettings.displayBar.primary.neverShow then
				refreshText = true
				-- The bar's range is raw units (maxResource); threshold costs are in displayed units.
				Bar:SetBarNodePrimaryValue(specCacheSettings, "resource", primaryNode, snapshotData.attributes.resource)
				Color:ApplyNodeGradientColors(primaryNode, "resourceBar", barColors, Color:GetResolvedGradients("resourceBar"), powerType, specSettings.overcap)
				Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, specCacheSettings)
				local thresholdMax = TRB.Data.character.maxResourceUnmodified
				-- A secret maximum leaves nothing to place the lines against.
				if not issecretvalue(thresholdMax) then
					if specCacheSettings.maxResource ~= nil and specCacheSettings.maxResource.enabled == true and specCacheSettings.maxResource.value > 0 then
						thresholdMax = math.min(specCacheSettings.maxResource.value, thresholdMax)
					end
					thresholdBar:Set(primaryNode, thresholdMax)
					thresholdState:Refresh(specCacheSettings)
					thresholdState.stance = runtime.stance
					thresholdData:Refresh(runtime.talents)
					Threshold:UpdateSpellThresholds(thresholdBar, thresholdState, thresholdData, spec.spellsClass.thresholdSnowflakes)
				end
			end

			if secondaryShown and barGroups.secondary and not specSettings.displayBar.secondary.neverShow then
				refreshText = true
				local comboPointsColors = specSettings.colors.comboPoints
				local current = secondaryCount
				local max = TRB.Data.character.maxResource2 or spec.secondary.maxNodes
				local chargedColor = spec.secondary.chargedColor
				local charged = chargedColor ~= nil and TRB.Functions.Castbar:GetChargedPoints() or nil
				if not Bar:IsGroupHeld(barGroups.secondary, max, current, charged) then
					-- An element an indicator owns keeps the indicator's color over the per-point colors.
					local gradientTargets = Color:GetResolvedGradients("comboPointsBar")
					local fillClaimed = claimed.comboPointsBar.bar or (gradientTargets ~= nil and gradientTargets.bar)
					local borderClaimed = claimed.comboPointsBar.border or (gradientTargets ~= nil and gradientTargets.border)
					local backgroundClaimed = claimed.comboPointsBar.background or (gradientTargets ~= nil and gradientTargets.background)
					local nodeColors = scratch.comboPointNodeColors
					for x = 1, max do
						local node = barGroups.secondary:GetNode(x)
						if node then
							nodeColors.bar = comboPointColors.bar
							nodeColors.border = comboPointColors.border
							nodeColors.background = comboPointColors.background
							if current >= x then
								Bar:SetBarNodeValue(specCacheSettings, nodeKeys.comboPoint[x], node, 1, 1)
								if not fillClaimed then
									local penultimateActive = (specSettings.comboPoints.sameColor and current == max - 1) or (not specSettings.comboPoints.sameColor and x == max - 1)
									local finalActive = (specSettings.comboPoints.sameColor and current == max) or x == max
									if penultimateActive then
										nodeColors.bar = comboPointsColors.penultimate
									elseif finalActive then
										nodeColors.bar = comboPointsColors.final
									end
								end
							else
								Bar:SetBarNodeValue(specCacheSettings, nodeKeys.comboPoint[x], node, 0, 1)
							end
							if chargedColor ~= nil and charged ~= nil then
								for _, chargedIndex in ipairs(charged) do
									if chargedIndex == x then
										local chargedColors = comboPointsColors[chargedColor.key]
										if not fillClaimed then
											nodeColors.bar = chargedColors
										end
										if not borderClaimed then
											nodeColors.border = chargedColors.color
										end
										if not backgroundClaimed then
											-- The charged color's hue at the background's own opacity.
											nodeColors.background = string.sub(comboPointColors.background, 1, 2) .. string.sub(chargedColors.color, 3)
										end
										break
									end
								end
							end
							Color:ApplyNodeGradientColors(node, "comboPointsBar", nodeColors, gradientTargets, powerType, specSettings.overcap)
						end
					end
					Bar:HoldGroup(barGroups.secondary, max, current, charged)
				end
			end

			if not specSettings.displayBar.health.neverShow then
				refreshText = true
				Bar:UpdateHealthBar(barGroups, snapshotData, specCacheSettings)
			end
			refreshText = Bar:UpdatePetBars(barGroups, snapshotData, specCacheSettings) or refreshText
			refreshText = Bar:UpdateTotemBars(barGroups, snapshotData, specCacheSettings) or refreshText
		end

		-- Threshold line sounds (independent of bar visibility)
		Threshold:UpdateSpellThresholdAudio(specCacheSettings, snapshotData)

		if secondaryShown then
			TRB.Functions.AudioCues:UpdateCounter(specSettings, snapshotData, spec.secondaryCounterId, secondaryCount)
		end

		TRB.Functions.BarText:UpdateResourceBarText(specCacheSettings, refreshText)
	end

	local function SwitchSpec()
		TRB.Data.prevLookupState = {}
		TRB.Data.lookupDirty = true
		Bar:QueueRenderTransition("switchSpec", 0.8)
		Character:DisableSpellRangeCheckUpdate()
		TRB.Data.character.specId = TRB.Flavor.GetSpecializationIndex()

		local spec = ActiveSpec()
		if spec ~= nil then
			local cache = specCache[spec.entry.compositeKey]
			cache.talents:GetTalents()
			runtime.FillSpellData[spec.entry.specName]()
			Character:LoadFromSpecializationCache(cache)

			---@type TRB.Classes.TargetData
			TRB.Data.snapshotData.targetData = TRB.Classes.TargetData:New()

			TRB.Functions.RefreshLookupData = RefreshLookupData
			Bar:UpdateSanityCheckValues(cache.settings)
			local lookup = TRB.Data.lookup or {}
			for _, icon in ipairs(spec.icons) do
				for _, name in ipairs(icon.names) do
					lookup["#" .. name] = cache.spellsData.spells[icon.spell].icon
				end
			end
			TRB.Data.lookup = lookup
			TRB.Data.lookupLogic = {}

			-- CRITICAL: EventRegistration MUST be called BEFORE ConstructResourceBar.
			TRB.Functions.Class:EventRegistration()

			if TRB.Data.barConstructedForSpec ~= spec.entry.compositeKey then
				runtime.talents = cache.talents
				TRB.Data.barConstructedForSpec = spec.entry.compositeKey
				ConstructResourceBar(cache.settings)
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
	runtime.SwitchSpec = SwitchSpec

	function TRB.Functions.Class:CheckCharacter()
		local specId = TRB.Flavor.GetSpecializationIndex()
		if specId ~= TRB.Data.character.specId then
			SwitchSpec()
		end
		Character:CheckCharacter()
		TRB.Data.character.className = className

		local spec = ActiveSpec()
		if spec == nil then
			return
		end
		TRB.Data.character.specName = spec.entry.specName
		TRB.Data.character.compositeKey = spec.entry.compositeKey
		TRB.Data.character.maxResource = UnitPowerMax("player", spec.archetype.powerType, true)
		TRB.Data.character.maxResourceUnmodified = UnitPowerMax("player", spec.archetype.powerType, false)

		local secondary = spec.secondary
		if secondary ~= nil then
			local maxSecondary = secondary.powerType ~= nil and UnitPowerMax("player", secondary.powerType) or nil
			if maxSecondary == nil or maxSecondary == 0 then
				maxSecondary = secondary.maxNodes
			end
			local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
			local sharedSettings = specCache[spec.entry.compositeKey].settings
			if maxSecondary ~= TRB.Data.character.maxResource2 then
				TRB.Data.character.maxResource2 = maxSecondary
				if barGroups and barGroups.secondary and sharedSettings then
					barGroups.secondary:SetMaxNodes(maxSecondary)
					barGroups.secondary:Show()
					Bar:ApplyBarGroupsLayout(sharedSettings, barGroups)
					Bar:ApplyBarGroupsAppearance(sharedSettings, barGroups)
				end
			end
			if secondary.buff ~= nil then
				RefreshSecondaryGate(spec)
			end
		end

		if runtime.CheckClassCharacter ~= nil then
			runtime.CheckClassCharacter(specCache[spec.entry.compositeKey].spellsData.spells)
		end
	end

	function TRB.Functions.Class:EventRegistration()
		local spec = ActiveSpec()
		if spec ~= nil and TRB.Data.settings.core.enabled[className][spec.entry.specName] == true then
			TRB.Data.specSupported = true
			TRB.Data.resource = spec.archetype.powerType
			TRB.Data.resourceFactor = spec.archetype.resourceFactor or 1
			if spec.secondary ~= nil then
				-- "SPELL" leaves a buff secondary's count to its snapshot instead of UnitPower.
				TRB.Data.resource2 = spec.secondary.powerType or "SPELL"
				TRB.Data.resource2Factor = 1
			else
				TRB.Data.resource2 = nil
				TRB.Data.resource2Id = nil
			end
			TRB.Data.additionalPowerTokens = nil
		else
			TRB.Data.specSupported = false
			TRB.Data.additionalPowerTokens = nil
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
		local spec = ActiveSpec()

		if spec ~= nil then
			local sharedSettings
			if specCache[spec.entry.compositeKey] ~= nil then
				sharedSettings = specCache[spec.entry.compositeKey].settings
			end
			local hasSecondary = spec.secondary ~= nil and not IsSecondaryGateHidden()
			local secondaryNodes = spec.secondary ~= nil and (TRB.Data.character.maxResource2 or spec.secondary.maxNodes) or nil
			local entries = TRB.Functions.BarVisibility:BeginEntries()
			TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.primary, sharedSettings and sharedSettings.displayBar.primary, true, 1, nil)
			TRB.Functions.BarVisibility:AddEntry(entries, barGroups and barGroups.secondary, sharedSettings and sharedSettings.displayBar.secondary, hasSecondary, secondaryNodes, nil)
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

	---A resource that casts spend snapshots the cast's cost, for the casting overlay and $casting.
	---@param event string
	---@param spellId integer?
	---@param castGuid string?
	function TRB.Functions.Class:SpellCast(event, spellId, castGuid)
		local spec = ActiveSpec()
		if spec == nil then
			return
		end
		local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" then
			if spec.archetype.castsSpend then
				snapshotData.casting:SnapshotManaSpell()
				snapshotData.casting.resourceFinal = snapshotData.casting.resourceRaw
			end
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" and runtime.OnSpellCastSucceeded ~= nil then
			runtime.OnSpellCastSucceeded(spellId, castGuid)
		end
	end

	-- Logic validity: the max and the secondary count always, $casting while a cast is tracked, and the resource and its
	-- percent while above zero, unless they can be secret.
	local castingFn = function()
		local casting = TRB.Data.snapshotData.casting
		return casting.resourceRaw ~= nil and casting.resourceRaw ~= 0
	end
	function TRB.Functions.Class:IsValidVariableForSpec(var)
		local valid = TRB.Functions.BarText:IsValidVariableBase(var)
		if valid then return valid end
		local spec = ActiveSpec()
		if spec == nil then return false end
		local variable = "$" .. spec.archetype.variable
		if var == "$resourceMax" or var == variable .. "Max" then
			return true
		end
		if not secretValues and (var == "$resource" or var == variable or var == "$resourcePercent" or var == variable .. "Percent") then
			local value = TRB.Data.lookupLogic[var]
			return type(value) == "number" and value > 0
		end
		if var == "$casting" then
			return castingFn() or false
		end
		if spec.stealth and var == "$inStealth" then
			return TRB.Data.character.isStealthed == true
		end
		if spec.secondary ~= nil and spec.secondary.variable ~= nil then
			local secondaryVariable = "$" .. spec.secondary.variable
			if var == secondaryVariable or var == secondaryVariable .. "Max" then
				return true
			end
		end
		if runtime.IsValidClassVariable ~= nil then
			return runtime.IsValidClassVariable(var)
		end
		return false
	end

	---Gets the Frame for the requested bar text anchor, if the frame is currently enabled and visible.
	---@param relativeToFrame string
	---@return Frame?, boolean, boolean
	function TRB.Functions.Class:GetBarTextFrame(relativeToFrame)
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
		if not (barGroups and barGroups.primary) then
			return nil, true, false
		end
		local normalized = TRB.Functions.BarText:NormalizeAnchorKey(relativeToFrame or "")
		if normalized == "Resource" or normalized == "ResourceBar" then
			local node = barGroups.primary:GetNode(1)
			if node then
				return node:GetFrame(), true, barGroups.primary.isVisible and node.isVisible
			end
			return nil, true, false
		end
		local comboPointPrefix = "ComboPoint"
		if string.sub(normalized, 1, string.len(comboPointPrefix)) == comboPointPrefix then
			local index = tonumber(string.sub(normalized, string.len(comboPointPrefix) + 1))
			if index and barGroups.secondary then
				local node = barGroups.secondary:GetNode(index)
				if node then
					return node:GetFrame(), true, barGroups.secondary.isVisible and node.isVisible
				end
			end
			return nil, true, false
		end
		if normalized == "HealthBar" or normalized == "Health" then
			if barGroups.health then
				local node = barGroups.health:GetNode(1)
				if node then
					return node:GetFrame(), true, barGroups.health.isVisible and node.isVisible
				end
			end
			return nil, true, false
		end
		return nil, true, false
	end

	function TRB.Functions.Class:HasActiveTimers()
		if runtime.HasClassTimers ~= nil then
			return runtime.HasClassTimers()
		end
		return false
	end

	function TRB.Functions.Class:TriggerResourceBarUpdates()
		if Bar:IsRenderTransitionActive() then
			Bar:HideResourceBar(true)
			return
		end
		if not TRB.Data.specSupported or runtime.talents == nil then
			return
		end
		if ActiveSpec() == nil then
			Bar:HideResourceBar(true)
			return
		end
		UpdateResourceBar()
	end

	-- Learning a spell can open a buff secondary's gate.
	for _, spec in ipairs(classDef.specOrder) do
		if spec.secondary ~= nil and spec.secondary.buff ~= nil then
			local function RefreshActiveSecondaryGate()
				local active = ActiveSpec()
				if active ~= nil and active.secondary ~= nil and active.secondary.buff ~= nil and TRB.Data.barConstructedForSpec ~= nil then
					RefreshSecondaryGate(active)
				end
			end
			local spellsChangedFrame = CreateFrame("Frame")
			spellsChangedFrame:RegisterEvent("SPELLS_CHANGED")
			spellsChangedFrame:SetScript("OnEvent", function()
				-- A frame later, so the flavor has resolved the new ranks first.
				C_Timer.After(0, RefreshActiveSecondaryGate)
			end)
			break
		end
	end

	local fillSpellData = {}
	for _, spec in ipairs(classDef.specOrder) do
		fillSpellData[#fillSpellData + 1] = runtime.FillSpellData[spec.entry.specName]
	end

	TRB.Functions.Bootstrap:RegisterClassModule({
		classId = classDef.classId,
		specCache = specCache,
		FillSpecializationCache = FillSpecializationCache,
		SwitchSpec = SwitchSpec,
		ConstructResourceBar = ConstructResourceBar,
		fillSpellData = fillSpellData,
	})

	TRB.Templates.Runtime.installed = runtime
	return runtime
end
