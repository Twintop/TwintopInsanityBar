local _, TRB = ...
local L = TRB.Localization
local OptionsUi = TRB.Functions.OptionsUi
local Settings = TRB.Functions.Settings
local oUi = TRB.Data.constants.optionsUi

-- Monk (Mainline) options: what each specialization adds to its declaration.

-- What Stagger's text can take its color from.
local staggerTextModes = {
	{ value = "bar", label = L["MonkBrewmasterStaggerTextColorModeBar"] },
	{ value = "custom", label = L["MonkBrewmasterStaggerTextColorModeCustom"] },
	{ value = "none", label = L["MonkBrewmasterStaggerTextColorModeNone"] },
}

-- The Stagger levels with a line on the Stagger bar, lowest first.
local staggerLines = {
	{ level = "medium", key = "staggerMedium", label = L["StaggerLevelMediumCheckbox"], tooltip = L["StaggerLevelMediumTooltip"] },
	{ level = "heavy", key = "staggerHeavy", label = L["StaggerLevelHeavyCheckbox"], tooltip = L["StaggerLevelHeavyTooltip"] },
	{ level = "extreme", key = "staggerExtreme", label = L["StaggerLevelExtremeCheckbox"], tooltip = L["StaggerLevelExtremeTooltip"] },
}

---Redraws the bars after an option changed, when Brewmaster is being played.
local function RedrawBars()
	if OptionsUi.GlobalSettings:IsEditingActiveSpec(10, 1) then
		TRB.Data.lookupDirty = true
		TRB.Functions.Class:TriggerResourceBarUpdates()
	end
end

---How much Stagger fills the bar.
---@type TRB.Templates.PanelBuilder
local function BuildStaggerScaleOptions(parent, controls, settings, yCoord)
	local slider = OptionsUi.Primitives:BuildPercentageSlider(parent, L["StaggerBarMaxScaleSlider"], 100, 1000, settings.bars.stagger.maxScale, 1, 0,
		oUi.sliderWidth, oUi.sliderHeight, oUi.xCoord, yCoord - 10)
	controls.staggerMaxScaleSlider = slider
	slider.tooltip = L["StaggerBarMaxScaleTooltip"]
	slider:SetScript("OnValueChanged", function(self, value)
		self.EditBox:SetText(TRB.Functions.Number:RoundTo(value, 0) .. "%")
		settings.bars.stagger.maxScale = value / 100
		RedrawBars()
	end)
end

---Which Stagger levels have a line.
---@type TRB.Templates.PanelBuilder
local function BuildStaggerLevelOptions(parent, controls, settings, yCoord)
	OptionsUi.Primitives:BuildSectionHeader(parent, L["StaggerLevelsHeader"], oUi.xCoord, yCoord)
	yCoord = yCoord - 30
	for _, line in ipairs(staggerLines) do
		local setting = settings.thresholds.stagger[line.level]
		controls.checkBoxes[line.key .. "ThresholdShow"] = OptionsUi.Primitives:BuildCheckboxRow(parent, "TwintopResourceBar_Monk_Brewmaster_Threshold_Option_" .. line.key,
			line.label, line.tooltip, yCoord,
			function() return setting.enabled end,
			function(checked)
				setting.enabled = checked
				RedrawBars()
			end)
		yCoord = yCoord - 20
	end
	return yCoord - 20
end

---The color of Stagger's text, with a picker while it is a color of its own.
---@type TRB.Templates.PanelBuilder
local function BuildStaggerTextOptions(parent, controls, settings, yCoord)
	local textColor = settings.colors.text.stagger
	yCoord = yCoord - 40
	OptionsUi.Primitives:BuildSectionHeader(parent, L["MonkBrewmasterStaggerTextColorsHeader"], oUi.xCoord, yCoord)

	yCoord = yCoord - 30
	local picker = OptionsUi.ColorPickers:BuildColorPicker(parent, L["MonkBrewmasterStaggerTextColorCustom"], textColor.color, oUi.colorPickerTextWidth, oUi.colorPickerFrameSize, oUi.xCoord2, yCoord - 30)
	controls.colors.text.stagger = picker
	picker:SetScript("OnMouseDown", function(_, button)
		OptionsUi.ColorPickers:ColorOnMouseDown(button, settings.colors.text, controls.colors.text, "stagger", nil, nil, 10, 1)
	end)
	picker:SetShown(textColor.mode == "custom")
	controls.dropDown.staggerTextColorMode = OptionsUi.Primitives:BuildDropdown(parent, "TwintopResourceBar_Monk_Brewmaster_StaggerTextColorMode",
		L["MonkBrewmasterStaggerTextColorMode"], staggerTextModes,
		function() return textColor.mode end,
		function(value)
			textColor.mode = value
			picker:SetShown(value == "custom")
			RedrawBars()
		end,
		oUi.xCoord, yCoord)
end

TRB.Templates.Options:Install("monk", {
	brewmaster = {
		thresholds = {
			cracklingJadeLightning = false,
			detox = false,
			disable = false,
			expelHarm = true,
			kegSmash = true,
			paralysis = false,
			soothingMist = false,
			spinningCraneKick = true,
			tigerPalm = true,
			vivify = false,
		},
		barText = function(_, classic)
			local entries = {
				Settings:DefaultBarTextEntry({ text = "$staggerPercent%", point = "LEFT", frame = "ComboPoint_1", frameName = L["Stagger"] }),
				Settings:DefaultBarTextEntry({ text = "$stagger", point = "RIGHT", frame = "ComboPoint_1", frameName = L["Stagger"] }),
				Settings:DefaultBuffTimeBarTextEntry("niuzaoTime", "niuzao", classic, "CENTER", "RIGHT"),
			}
			return TRB.Functions.Table:Append(entries, Settings:LoadDefaultBrewsBarTextSettings())
		end,
		barTextSeeds = { "brewsBarTextSeeded" },
		defaults = function(settings)
			settings.thresholds.stagger = { medium = { enabled = true }, heavy = { enabled = true }, extreme = { enabled = true } }
			settings.colors.text.stagger.mode = "bar"
			-- An existing install is asked about the Brews bar before it shows.
			settings.displayBar.brews = Settings:DefaultBrewsBarVisibility()
		end,
		panels = {
			staggerBar = BuildStaggerScaleOptions,
			thresholdSettings = BuildStaggerLevelOptions,
			fontText = BuildStaggerTextOptions,
		},
	},
	windwalker = {
		thresholds = {
			cracklingJadeLightning = false,
			detox = false,
			disable = false,
			expelHarm = true,
			paralysis = false,
			soothingMist = false,
			tigerPalm = true,
			vivify = false,
		},
	},
})
