local _, TRB = ...
local L = TRB.Localization
local OptionsUi = TRB.Functions.OptionsUi
local Settings = TRB.Functions.Settings
local Table = TRB.Functions.Table
local oUi = TRB.Data.constants.optionsUi

-- Druid (Mainline) options: what each specialization adds to its declaration.

-- The Cat Form and Bear Form abilities' lines, which every specialization has: whether they start on, names, and tooltips.
local formThresholds = {
	ferociousBiteMaximum = true,
	ferociousBiteMinimum = false,
	frenziedRegeneration = true,
	ironfur = true,
	maim = false,
	rake = false,
	rip = false,
	shred = false,
}
local formLabels = {
	ferociousBiteMaximum = L["DruidFeralThresholdCheckboxFerociousBiteMaximum"],
	ferociousBiteMinimum = L["DruidFeralThresholdCheckboxFerociousBiteMinimum"],
	frenziedRegeneration = L["DruidGuardianThresholdCheckboxFrenziedRegeneration"],
	ironfur = L["DruidGuardianThresholdCheckboxIronfur"],
	maim = L["DruidFeralThresholdCheckboxMaim"],
	rake = L["DruidFeralThresholdCheckboxRake"],
	rip = L["DruidFeralThresholdCheckboxRip"],
	shred = L["DruidFeralThresholdCheckboxShred"],
}
local formTooltips = {
	ferociousBiteMaximum = L["DruidFeralThresholdCheckboxFerociousBiteMaximumTooltip"],
	ferociousBiteMinimum = L["DruidFeralThresholdCheckboxFerociousBiteMinimumTooltip"],
	frenziedRegeneration = L["DruidGuardianThresholdCheckboxFrenziedRegenerationTooltip"],
	ironfur = L["DruidGuardianThresholdCheckboxIronfurTooltip"],
	maim = L["DruidFeralThresholdCheckboxMaimTooltip"],
	rake = L["DruidFeralThresholdCheckboxRakeTooltip"],
	rip = L["DruidFeralThresholdCheckboxRipTooltip"],
	shred = L["DruidFeralThresholdCheckboxShredTooltip"],
}

-- Outside of Feral, whose own border has it, the Energy bar takes the Druid's orange as its border.
local energyBorder = "FFFF7C0A"

---Gives the Energy bar its default border color.
---@param settings table
local function AddEnergyBorder(settings)
	settings.colors.bars.energy.border.color = energyBorder
end

---Whether only the Starsurge lines next in reach show.
---@type TRB.Templates.PanelBuilder
local function BuildStarsurgeOptions(parent, controls, settings, yCoord)
	local properties = settings.thresholds.specProperties
	controls.abilityThresholdSection = OptionsUi.Primitives:BuildSectionHeader(parent, L["DruidBalanceStarsurgeThresholdsHeader"], oUi.xCoord, yCoord)
	yCoord = yCoord - 30
	controls.checkBoxes.ssThresholdOnlyOverShow = OptionsUi.Primitives:BuildCheckboxRow(parent, "TwintopResourceBar_Druid_Balance_Threshold_starsurgeOnlyOver",
		L["DruidBalanceThresholdCheckboxOnlyCurrentNext"], L["DruidBalanceThresholdCheckboxOnlyCurrentNextTooltip"], yCoord,
		function() return properties.starsurgeThresholdOnlyOverShow end,
		function(checked) properties.starsurgeThresholdOnlyOverShow = checked end)
	return yCoord - 30
end

---Whether only Celestial Alignment's end counts as an Eclipse ending.
---@type TRB.Templates.PanelBuilder
local function BuildEclipseEndOptions(parent, controls, settings, yCoord)
	local eclipse = settings.endOf.eclipse
	controls.checkBoxes.endOfEclipseOnly = OptionsUi.Primitives:BuildCheckboxRow(parent, "TwintopResourceBar_Druid_Balance_Checkbox_EOE_CAO",
		L["DruidBalanceCheckboxEndOfEclipseOnlyCelestial"], L["DruidBalanceCheckboxEndOfEclipseOnlyCelestialTooltip"], yCoord - 40,
		function() return eclipse.celestialAlignmentOnly end,
		function(checked) eclipse.celestialAlignmentOnly = checked end)
end

---The color of the lines that mark each Ironfur's end.
---@type TRB.Templates.BarRowBuilder
local function BuildIronfurLineColor(parent, controls, colors, yCoord)
	OptionsUi.ColorPickers:BuildColorRow(parent, controls.colors.bars.ironfur, colors, "stackLine", L["DruidGuardianIronfurStackLineColor"], yCoord, 11, 3)
	return yCoord - 30
end

---Adds the time until Incarnation or Berserk's next Combo Points to the points it fills: the next one or two.
---@param entries TRB.Classes.Settings.DisplayTextEntry[]
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Classes.Settings.DisplayTextEntry[] entries
local function AddNextComboPointText(entries, spec)
	return TRB.Templates.Settings:AddNodeText(entries, spec, "secondary", function(node)
		local isNext = "$incarnationNextCp=($comboPoints+1)&$comboPoints=" .. node - 1
		if node > 1 then
			isNext = "(" .. isNext .. ")||($incarnationNextCp=($comboPoints+2)&$comboPoints=" .. node - 2 .. ")"
		end
		return { name = "CP" .. node, text = "{" .. isNext .. "}[$incarnationTickTime]", justify = "CENTER" }
	end)
end

TRB.Templates.Options:Install("druid", {
	balance = {
		thresholds = Table:DeepMergeCopy(formThresholds, {
			starfall = true,
			starsurge = true,
			starsurge2 = true,
			starsurge3 = true,
		}),
		thresholdLabels = Table:DeepMergeCopy(formLabels, {
			starfall = L["DruidBalanceThresholdCheckboxStarfall"],
			starsurge = L["DruidBalanceThresholdCheckboxStarsurge"],
			starsurge2 = L["DruidBalanceThresholdCheckboxStarsurge2Times"],
			starsurge3 = L["DruidBalanceThresholdCheckboxStarsurge3Times"],
		}),
		thresholdTooltips = Table:DeepMergeCopy(formTooltips, {
			starfall = L["DruidBalanceThresholdCheckboxStarfallTooltip"],
			starsurge = L["DruidBalanceThresholdCheckboxStarsurgeTooltip"],
			starsurge2 = L["DruidBalanceThresholdCheckboxStarsurge2TimesTooltip"],
			starsurge3 = L["DruidBalanceThresholdCheckboxStarsurge3TimesTooltip"],
		}),
		flash = { label = L["DruidBalanceStarsurge"] },
		barText = function(_, classic)
			return {
				Settings:DefaultBarTextEntry({
					text = "{$eclipseTime}[#eclipse $eclipseTime]",
					point = classic and "CENTER" or "RIGHT",
					frame = "AstralPowerBar",
					frameName = L["AstralPowerBar"],
				}),
			}
		end,
		defaults = function(settings)
			AddEnergyBorder(settings)
			settings.thresholds.specProperties = { starsurgeThresholdOnlyOverShow = false }
			settings.endOf.eclipse.celestialAlignmentOnly = false
		end,
		panels = {
			thresholdSettings = BuildStarsurgeOptions,
			indicatorColors = BuildEclipseEndOptions,
		},
	},
	feral = {
		thresholds = Table:DeepMergeCopy(formThresholds, {
			feralFrenzy = true,
			franticFrenzy = true,
			frenziedRegeneration = false,
			moonfire = false,
			primalWrath = true,
			ravageMaximum = true,
			ravageMinimum = false,
			swipe = false,
		}),
		thresholdLabels = Table:DeepMergeCopy(formLabels, {
			feralFrenzy = L["DruidFeralThresholdCheckboxFeralFrenzy"],
			franticFrenzy = L["DruidFeralThresholdCheckboxFranticFrenzy"],
			frenziedRegeneration = L["DruidFeralThresholdCheckboxFrenziedRegeneration"],
			moonfire = L["DruidFeralThresholdCheckboxMoonfire"],
			primalWrath = L["DruidFeralThresholdCheckboxPrimalWrath"],
			ravageMaximum = L["DruidFeralThresholdCheckboxRavageMaximum"],
			ravageMinimum = L["DruidFeralThresholdCheckboxRavageMinimum"],
			swipe = L["DruidFeralThresholdCheckboxSwipe"],
		}),
		thresholdTooltips = Table:DeepMergeCopy(formTooltips, {
			feralFrenzy = L["DruidFeralThresholdCheckboxFeralFrenzyTooltip"],
			franticFrenzy = L["DruidFeralThresholdCheckboxFranticFrenzyTooltip"],
			frenziedRegeneration = L["DruidFeralThresholdCheckboxFrenziedRegenerationTooltip"],
			moonfire = L["DruidFeralThresholdCheckboxMoonfireTooltip"],
			primalWrath = L["DruidFeralThresholdCheckboxPrimalWrathTooltip"],
			ravageMaximum = L["DruidFeralThresholdCheckboxRavageMaximumTooltip"],
			ravageMinimum = L["DruidFeralThresholdCheckboxRavageMinimumTooltip"],
			swipe = L["DruidFeralThresholdCheckboxSwipeTooltip"],
		}),
		barText = function(spec, classic)
			return AddNextComboPointText({ Settings:DefaultBuffTimeBarTextEntry("berserkTime", "berserk", classic, "CENTER", "RIGHT") }, spec)
		end,
		defaults = function(settings)
			settings.colors.bar.border.color = energyBorder
			settings.colors.shared.nodeOrder = { "apexPredator", "ravage", "clearcasting", "borderStealth", "halazzisFury" }
		end,
	},
	guardian = {
		thresholds = Table:DeepMergeCopy(formThresholds, {
			maul = true,
			maulHarnessedRage = true,
			maulKillingBlow = true,
			raze = true,
			razeHarnessedRage = true,
			razeKillingBlow = true,
		}),
		thresholdLabels = Table:DeepMergeCopy(formLabels, {
			maul = L["DruidGuardianThresholdCheckboxMaul"],
			maulHarnessedRage = L["DruidGuardianThresholdCheckboxMaulHarnessedRage"],
			maulKillingBlow = L["DruidGuardianThresholdCheckboxMaulKillingBlow"],
			raze = L["DruidGuardianThresholdCheckboxRaze"],
			razeHarnessedRage = L["DruidGuardianThresholdCheckboxRazeHarnessedRage"],
			razeKillingBlow = L["DruidGuardianThresholdCheckboxRazeKillingBlow"],
		}),
		thresholdTooltips = Table:DeepMergeCopy(formTooltips, {
			maul = L["DruidGuardianThresholdCheckboxMaulTooltip"],
			maulHarnessedRage = L["DruidGuardianThresholdCheckboxMaulHarnessedRageTooltip"],
			maulKillingBlow = L["DruidGuardianThresholdCheckboxMaulKillingBlowTooltip"],
			raze = L["DruidGuardianThresholdCheckboxRazeTooltip"],
			razeHarnessedRage = L["DruidGuardianThresholdCheckboxRazeHarnessedRageTooltip"],
			razeKillingBlow = L["DruidGuardianThresholdCheckboxRazeKillingBlowTooltip"],
		}),
		barText = function(_, classic)
			return {
				Settings:DefaultBuffTimeBarTextEntry("berserkTime", "berserk", classic, "CENTER", "RIGHT"),
				Settings:DefaultBarTextEntry({ text = "{$ironfurStacks}[$ironfurStacks - $ironfurTime]", frame = "IronfurBar", frameName = L["IronfurBar"] }),
			}
		end,
		barTextSeeds = { "ironfurBarTextSeeded" },
		defaults = AddEnergyBorder,
		barRows = { ironfur = BuildIronfurLineColor },
	},
	restoration = {
		thresholds = formThresholds,
		thresholdLabels = formLabels,
		thresholdTooltips = formTooltips,
		barText = function(_, classic)
			return { Settings:DefaultBuffTimeBarTextEntry("incarnationTime", "incarnation", classic, "CENTER", "CENTER") }
		end,
		defaults = AddEnergyBorder,
	},
})
