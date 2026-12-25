local _, TRB = ...
local L = TRB.Localization
local oUi = TRB.Data.constants.optionsUi
-- With secret values, the Overcap indicator is a gradient drawn from a curve; without them it is one more priority row.
local secretValues = TRB.Flavor.secretValues

-- Class template, part 3 of 3: the options of a declared class. Install fills TRB.Options.<Class> with each spec's
-- default settings and bar text and with the options panel. Every class installs, since the panel shows them all.

TRB.Templates.Options = {}

---Default settings for one spec.
---@param classDef TRB.Templates.ClassDefinition
---@param spec TRB.Templates.SpecDefinition
---@param loadDefaultBarText fun(classic: boolean?): table
---@param loadThresholdDictionary (fun(): table)?
---@param includeBarText boolean?
---@param classic boolean?
---@return table
local function LoadDefaultSpecSettings(classDef, spec, loadDefaultBarText, loadThresholdDictionary, includeBarText, classic)
	local archetype = spec.archetype
	local colors = archetype.colors
	local secondary = spec.secondary
	local hasSecondary = secondary ~= nil
	local maxResource = spec.entry.resources[archetype.variable] or archetype.defaultMax

	local settings = {
		precision = {
			health = 1,
			secondary = 2,
			resource = 0,
			mana = 1,
		},
		thresholds = {
			properties = {
				width = 2,
				overlapBorder = true,
			},
			icons = TRB.Functions.Settings:DefaultThresholdIconSettings(),
			behavior = TRB.Functions.Settings:DefaultThresholdBehaviorSettings(),
			thresholdDictionary = loadThresholdDictionary ~= nil and loadThresholdDictionary() or {},
			customThresholds = {},
		},
		displayBar = {
			primary = { neverShow = false, alwaysShow = true, conditions = {}, hideConditions = TRB.Functions.Settings:LoadDefaultBarVisibilityHideConditions(), smooth = true, activeAlpha = 100, inactiveAlpha = 0, fadeDuration = 0, fadeDelay = 0 },
			secondary = { neverShow = false, alwaysShow = true, conditions = {}, hideConditions = TRB.Functions.Settings:LoadDefaultBarVisibilityHideConditions(), smooth = false, activeAlpha = 100, inactiveAlpha = 0, fadeDuration = 0, fadeDelay = 0 },
			health = { neverShow = false, alwaysShow = true, conditions = {}, hideConditions = TRB.Functions.Settings:LoadDefaultBarVisibilityHideConditions(), smooth = true, activeAlpha = 100, inactiveAlpha = 0, fadeDuration = 0, fadeDelay = 0 },
		},
		bar = TRB.Functions.Settings:DefaultBarDimensions(classic),
		healthBar = TRB.Functions.Settings:DefaultHealthDimensions(classic),
		colors = {
			text = {
				current = { color = colors.textCurrent },
				casting = { color = colors.textCasting },
				passive = { color = colors.textPassive },
				overThreshold = { color = "FF00FF00", enabled = false },
				overcap = { color = "FFFF0000", enabled = true },
			},
			bar = {
				border = { color = colors.barBorder },
				borderOvercap = { color = "FFFF0000", enabled = true },
				background = { color = colors.barBackground },
				base = { color = colors.barBase, color2 = colors.barBase, gradientDirection = "disabled" },
				casting = { color = colors.textCasting, color2 = colors.textCasting, gradientDirection = "disabled", enabled = true },
			},
			healthBar = TRB.Functions.Settings:DefaultHealthBarColors(),
			threshold = {
				under = { color = "FFFFFFFF" },
				over = { color = "FF00FF00" },
				unusable = { color = "FFFF0000" },
				special = { color = "FFFF00FF", enabled = true },
				outOfRange = { color = "FF440000", enabled = true, show = true },
			},
			shared = {
				nodeOrder = {},
				gradientOrder = {},
				indicatorColors = {},
			},
		},
		displayText = {
			default = {
				fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
				fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
				fontJustifyHorizontal = "LEFT",
				fontJustifyHorizontalName = L["PositionLeft"],
				fontSize = 14,
				color = { color = "FFFFFFFF" },
				fontOutline = "OUTLINE",
				fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			},
			barText = {},
		},
		audio = {},
		textures = TRB.Functions.Settings:DefaultTextures(hasSecondary),
	}

	if archetype.key ~= "mana" then
		settings.maxResource = { value = maxResource, enabled = false }
		settings.overcap = { mode = "relative", relative = 0, fixed = maxResource }
	end

	local shared = settings.colors.shared
	if spec.stealth then
		shared.nodeOrder[#shared.nodeOrder + 1] = "borderStealth"
		shared.indicatorColors.borderStealth = { color = "FF000000", enabled = true, targets = { resourceBar = { bar = false, border = true, background = false } } }
	end
	for _, indicator in ipairs(spec.indicators or {}) do
		if indicator.startsRemoved then
			shared.removed = shared.removed or {}
			shared.removed[indicator.key] = true
		else
			shared.nodeOrder[#shared.nodeOrder + 1] = indicator.key
		end
		shared.indicatorColors[indicator.key] = { color = indicator.color, enabled = not indicator.startsRemoved, targets = TRB.Functions.Table:DeepCopy(indicator.targets or {}),
			modifiers = TRB.Functions.Table:DeepCopy(indicator.modifiers) }
		for _, copy in ipairs(indicator.copies or {}) do
			shared.nodeOrder[#shared.nodeOrder + 1] = copy.key
			shared.indicatorColors[copy.key] = { copyOf = indicator.key, color = copy.color, enabled = true, targets = TRB.Functions.Table:DeepCopy(copy.targets or {}),
				modifiers = TRB.Functions.Table:DeepCopy(copy.modifiers) }
		end
		local endOf = indicator.endOf
		if endOf ~= nil then
			settings.endOf = settings.endOf or {}
			settings.endOf[endOf.key] = TRB.Functions.Settings:DefaultEndOfSettings(endOf.mode, endOf.gcdsMax, endOf.timeMax)
		end
	end
	if archetype.overcap ~= nil then
		local order = secretValues and shared.gradientOrder or shared.nodeOrder
		order[#order + 1] = "borderOvercap"
		shared.indicatorColors.borderOvercap = { color = archetype.overcap.color, enabled = true, modifiers = { onlyInCombat = true }, isGradient = secretValues or nil, targets = { resourceBar = { bar = false, border = true, background = false } } }
	end

	if secondary ~= nil and secondary.colors ~= nil then
		settings.comboPoints = TRB.Functions.Settings:DefaultComboPointsDimensions(classic)
		settings.colors.comboPoints = TRB.Functions.Table:DeepCopy(secondary.colors)
	elseif secondary ~= nil then
		settings.comboPoints = TRB.Functions.Settings:DefaultComboPointsDimensions(classic)
		settings.colors.comboPoints = {
			border = { color = colors.barBorder },
			background = { color = colors.barBackground },
			base = { color = colors.barBase, color2 = colors.barBase, gradientDirection = "disabled" },
			penultimate = { color = "FFFF9900", color2 = "FFFF9900", gradientDirection = "disabled" },
			final = { color = "FFFF0000", color2 = "FFFF0000", gradientDirection = "disabled" },
			sameColor = false,
		}
		local charged = secondary.chargedColor
		if charged ~= nil then
			settings.colors.comboPoints[charged.key] = { color = charged.color, color2 = charged.color, gradientDirection = "disabled" }
		end
	end

	if includeBarText then
		settings.displayText.barText = loadDefaultBarText(classic)
	end

	return settings
end

---Builds the reset-defaults tab for one spec.
---@param classDef TRB.Templates.ClassDefinition
---@param spec TRB.Templates.SpecDefinition
---@param loadDefaultSettings fun(includeBarText: boolean?, classic: boolean?): table
---@param loadDefaultBarText fun(classic: boolean?): table
---@return fun(parent: Frame)
local function BuildResetDefaultsPanel(classDef, spec, loadDefaultSettings, loadDefaultBarText)
	local className = classDef.className
	local specName = spec.entry.specName
	local compositeKey = spec.entry.compositeKey
	local fullLabel = spec.entry.localizedFullName
	local popupPrefix = "TwintopResourceBar_" .. classDef.classModuleName .. "_" .. spec.specPascal .. "_"

	return function(parent)
		if parent == nil then
			return
		end
		local controls = TRB.Frames.interfaceSettingsFrameContainer.controls[compositeKey]
		local yCoord = 5

		local function resetBarText(classic)
			local settings = TRB.Data.settings[className][specName]
			settings.displayText.barText = loadDefaultBarText(classic)
			TRB.Functions.OptionsUi.Tabs:EnsureTabConstructed(TRB.Frames.interfaceSettingsFrameContainer[specName .. "DisplayPanel"], "barText")
			controls.barTextFields.ResetTableValues(settings.displayText.barText)
		end

		StaticPopupDialogs[popupPrefix .. "Reset"] = {
			text = string.format(L["ResetBarDialog"], fullLabel),
			button1 = L["Yes"],
			button2 = L["No"],
			OnAccept = function()
				TRB.Data.settings[className][specName] = loadDefaultSettings(true)
				C_UI.Reload()
			end,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		StaticPopupDialogs[popupPrefix .. "ResetClassic"] = {
			text = string.format(L["ResetBarClassicDialog"], fullLabel),
			button1 = L["Yes"],
			button2 = L["No"],
			OnAccept = function()
				TRB.Data.settings[className][specName] = loadDefaultSettings(true, true)
				C_UI.Reload()
			end,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		StaticPopupDialogs[popupPrefix .. "ResetBarTextCompact"] = {
			text = string.format(L["ResetBarTextCompactDialog"], fullLabel),
			button1 = L["Yes"],
			button2 = L["No"],
			OnAccept = function() resetBarText(false) end,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		StaticPopupDialogs[popupPrefix .. "ResetBarTextClassic"] = {
			text = string.format(L["ResetBarTextClassicDialog"], fullLabel),
			button1 = L["Yes"],
			button2 = L["No"],
			OnAccept = function() resetBarText(true) end,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}

		controls.textCustomSection = TRB.Functions.OptionsUi.Primitives:BuildSectionHeader(parent, L["ResetResourceBarToDefaultsHeader"], oUi.xCoord, yCoord)

		yCoord = yCoord - 30
		controls.resetButton = TRB.Functions.OptionsUi.Primitives:BuildButton(parent, L["ResetToDefaultsHeader"], oUi.xCoord, yCoord, 250, 30)
		controls.resetButton:SetScript("OnClick", function() StaticPopup_Show(popupPrefix .. "Reset") end)

		yCoord = yCoord - 30
		controls.resetClassicButton = TRB.Functions.OptionsUi.Primitives:BuildButton(parent, L["ResetToClassic"], oUi.xCoord, yCoord, 250, 30)
		controls.resetClassicButton:SetScript("OnClick", function() StaticPopup_Show(popupPrefix .. "ResetClassic") end)

		yCoord = yCoord - 40
		controls.textCustomSection = TRB.Functions.OptionsUi.Primitives:BuildSectionHeader(parent, L["ResetResourceBarTextHeader"], oUi.xCoord, yCoord)

		yCoord = yCoord - 30
		controls.resetBarTextCompactButton = TRB.Functions.OptionsUi.Primitives:BuildButton(parent, L["ResetBarTextCompact"], oUi.xCoord, yCoord, 250, 30)
		controls.resetBarTextCompactButton:SetScript("OnClick", function() StaticPopup_Show(popupPrefix .. "ResetBarTextCompact") end)

		yCoord = yCoord - 30
		controls.resetBarTextClassicButton = TRB.Functions.OptionsUi.Primitives:BuildButton(parent, L["ResetBarTextClassic"], oUi.xCoord, yCoord, 250, 30)
		controls.resetBarTextClassicButton:SetScript("OnClick", function() StaticPopup_Show(popupPrefix .. "ResetBarTextClassic") end)
	end
end

---Builds the combo point tab for a spec with a secondary bar.
---@param classDef TRB.Templates.ClassDefinition
---@param spec TRB.Templates.SpecDefinition
---@return fun(parent: Frame)
local function BuildComboPointsPanel(classDef, spec)
	local classId, specId = classDef.classId, spec.entry.specId
	local compositeKey = spec.entry.compositeKey
	local resourceName = spec.archetype.resourceName
	local secondary = spec.secondary --[[@as TRB.Templates.ArchetypeSecondary]]
	local secondaryName = secondary.name
	local labels = secondary.colorLabels --[[@as TRB.Templates.SecondaryColorLabels]]
	local namePrefix = classDef.classModuleName .. "_" .. spec.specPascal

	return function(parent)
		if parent == nil then
			return
		end
		local specSettings = TRB.Data.settings[classDef.className][spec.entry.specName]
		local controls = TRB.Frames.interfaceSettingsFrameContainer.controls[compositeKey]
		local yCoord = 5

		yCoord = TRB.Functions.OptionsUi.Layout:GenerateComboPointDimensionsOptions(parent, controls, specSettings, classId, specId, yCoord, resourceName, secondaryName)

		yCoord = yCoord - 60
		controls.comboPointColorsSection = TRB.Functions.OptionsUi.Primitives:BuildSectionHeader(parent, labels.header, oUi.xCoord, yCoord)
		controls.colors.comboPoints = {}

		local function gradientPicker(key, label)
			yCoord = yCoord - 30
			local picker = TRB.Functions.OptionsUi.ColorPickers:BuildGradientColorPicker(parent, label, specSettings.colors.comboPoints[key], oUi.colorPickerTextWidth, oUi.gradientColorPickerFrameSize, oUi.xCoord2, yCoord)
			controls.colors.comboPoints[key] = picker
			picker.Swatch1:SetScript("OnMouseDown", function(_, button)
				TRB.Functions.OptionsUi.ColorPickers:ColorOnMouseDown(button, specSettings.colors.comboPoints, controls.colors.comboPoints, key)
			end)
			picker.Swatch2:SetScript("OnMouseDown", function(self, button)
				TRB.Functions.OptionsUi.ColorPickers:GradientColor2OnMouseDown(button, specSettings.colors.comboPoints[key], self)
			end)
		end
		gradientPicker("base", secondaryName)
		gradientPicker("penultimate", labels.penultimate)
		gradientPicker("final", labels.final)

		controls.checkBoxes.sameColorComboPoint = CreateFrame("CheckButton", "TwintopResourceBar_" .. namePrefix .. "_comboPointsSameColor", parent, "ChatConfigCheckButtonTemplate")
		local f = controls.checkBoxes.sameColorComboPoint
		f:SetPoint("TOPLEFT", oUi.xCoord, yCoord)
		getglobal(f:GetName() .. "Text"):SetText(labels.sameColor)
		f.tooltip = labels.sameColorTooltip
		f:SetChecked(specSettings.comboPoints.sameColor)
		f:SetScript("OnClick", function(self)
			specSettings.comboPoints.sameColor = self:GetChecked()
		end)

		local charged = secondary.chargedColor
		if charged ~= nil then
			gradientPicker(charged.key, charged.label)
		end

		yCoord = yCoord - 30
		controls.colors.comboPoints.border = TRB.Functions.OptionsUi.ColorPickers:BuildColorPicker(parent, labels.border, specSettings.colors.comboPoints.border.color, oUi.colorPickerTextWidth, oUi.colorPickerFrameSize, oUi.xCoord2, yCoord)
		controls.colors.comboPoints.border:SetScript("OnMouseDown", function(_, button)
			TRB.Functions.OptionsUi.ColorPickers:ColorOnMouseDown(button, specSettings.colors.comboPoints, controls.colors.comboPoints, "border")
		end)

		yCoord = yCoord - 30
		controls.colors.comboPoints.background = TRB.Functions.OptionsUi.ColorPickers:BuildColorPicker(parent, labels.background, specSettings.colors.comboPoints.background.color, oUi.colorPickerTextWidth, oUi.colorPickerFrameSize, oUi.xCoord2, yCoord)
		controls.colors.comboPoints.background:SetScript("OnMouseDown", function(_, button)
			TRB.Functions.OptionsUi.ColorPickers:ColorOnMouseDown(button, specSettings.colors.comboPoints, controls.colors.comboPoints, "background", "backdrop", TRB.Functions.OptionsUi.ColorPickers:GetSecondaryBackdropFrames())
		end)

		yCoord = TRB.Functions.OptionsUi.ColorPickers:GenerateEndCapOptions(parent, controls, yCoord, specSettings.colors.comboPoints, namePrefix .. "_ComboPoints", "endCapComboPoints", L["EndCap"], classId, specId)
	end
end

---Installs TRB.Options.<Class> for one class.
---@param className string
---@param specThresholds table<string, fun(): table>? # specName -> builder returning that spec's default threshold dictionary
function TRB.Templates.Options:Install(className, specThresholds)
	local classDef = TRB.Templates.ClassDefinitions[className]
	assert(classDef ~= nil, "TwintopInsanityBar: options install for undefined class '" .. tostring(className) .. "'")
	local moduleName = classDef.classModuleName
	local classId = classDef.classId

	local options = TRB.Options[moduleName] or {}
	TRB.Options[moduleName] = options

	local specConstructors = {}

	for _, spec in ipairs(classDef.specOrder) do
		local specName = spec.entry.specName
		local specId = spec.entry.specId
		local compositeKey = spec.entry.compositeKey
		local archetype = spec.archetype
		local resourceName = archetype.resourceName
		-- The text colors' names, shared by the Font & Text pickers and the Color Indicator targets.
		local currentTextLabel = string.format(L["TemplateColorPickerCurrentResource"], resourceName)
		local castingTextLabel = string.format(L["TemplateColorPickerCastingResource"], resourceName)
		local maxResource = spec.entry.resources[archetype.variable] or archetype.defaultMax
		local secondaryName = spec.secondary ~= nil and spec.secondary.name or nil
		local hasSecondary = secondaryName ~= nil
		local fullLabel = spec.entry.localizedFullName
		local namePrefix = moduleName .. "_" .. spec.specPascal
		local loadThresholdDictionary = specThresholds and specThresholds[specName] or nil

		options[spec.specPascal] = {}
		TRB.Frames.interfaceSettingsFrameContainer.controls[compositeKey] = {}

		---Default bar text: the archetype's resource text plus the shared global entries.
		---@param classic boolean?
		---@return TRB.Classes.Settings.DisplayTextEntry[]
		local function loadDefaultBarText(classic)
			local textSettings = {}
			local globalTextSettings = TRB.Functions.Settings:GlobalLoadDefaultBarTextSettings(archetype.defaultText, classic)
			for _, entry in ipairs(globalTextSettings) do
				textSettings[#textSettings + 1] = entry
			end
			-- Totems text is the spec's own unless the global list already has it for every spec.
			if TRB.Classes.BarTypeRegistry:SpecHasTotems(spec.entry.classId, specId) and not TRB.Classes.BarTypeRegistry:HasGlobalTotems() then
				TRB.Functions.Settings:AppendTotemBarText(textSettings)
			end
			return TRB.Functions.Settings:ApplySharedFontDefaultsToBarTextEntries(textSettings)
		end
		options[spec.specPascal .. "LoadDefaultBarTextSettings"] = loadDefaultBarText

		local function loadDefaultSettings(includeBarText, classic)
			return LoadDefaultSpecSettings(classDef, spec, loadDefaultBarText, loadThresholdDictionary, includeBarText, classic)
		end
		options[spec.specPascal .. "LoadDefaultSettings"] = loadDefaultSettings

		local function withSpec(build)
			return function(parent, ...)
				if parent == nil then
					return
				end
				local specSettings = TRB.Data.settings[className][specName]
				local controls = TRB.Frames.interfaceSettingsFrameContainer.controls[compositeKey]
				build(parent, specSettings, controls, ...)
			end
		end

		local resourceBarPanel = withSpec(function(parent, specSettings, controls)
			local yCoord = 5
			yCoord = TRB.Functions.OptionsUi.Layout:GenerateBarDimensionsOptions(parent, controls, specSettings, classId, specId, yCoord)
			yCoord = yCoord - 40
			yCoord = TRB.Functions.OptionsUi.Colors:GenerateBaseColorsOptions(parent, controls, specSettings, classId, specId, yCoord, resourceName)
			if specSettings.maxResource ~= nil then
				yCoord = yCoord - 40
				TRB.Functions.OptionsUi.Colors:GenerateMaxResourceOptions(parent, controls, specSettings, classId, specId, yCoord, resourceName, 1, maxResource)
			end
		end)

		local healthBarPanel = withSpec(function(parent, specSettings, controls)
			local yCoord = 5
			yCoord = TRB.Functions.OptionsUi.Layout:GenerateHealthBarDimensionsOptions(parent, controls, specSettings, classId, specId, yCoord, resourceName)
			yCoord = yCoord - 60
			TRB.Functions.OptionsUi.Colors:GenerateHealthBarColorOptions(parent, controls, specSettings, classId, specId, yCoord)
		end)

		local thresholdSettingsPanel = withSpec(function(parent, specSettings, controls)
			local yCoord = 5
			yCoord = TRB.Functions.OptionsUi.Thresholds:GenerateThresholdLineColorOptions(parent, controls, specSettings, classId, specId, yCoord, resourceName, true, true, true, true, {})
			yCoord = yCoord - 40
			yCoord = TRB.Functions.OptionsUi.Thresholds:GenerateThresholdLineIconsOptions(parent, controls, specSettings, classId, specId, yCoord)

			yCoord = yCoord - 40
			yCoord = TRB.Functions.OptionsUi.Thresholds:GenerateThresholdLineBehaviorOptions(parent, controls, specSettings, classId, specId, yCoord)
		end)

		local thresholdListPanel = loadThresholdDictionary ~= nil and withSpec(function(parent, specSettings, controls)
			TRB.Functions.OptionsUi.ThresholdList:GenerateThresholdListPanel(parent, controls, specSettings, classId, specId, 5, {
				barTargetLabels = { primary = resourceName },
			})
		end) or nil

		local texturesPanel = withSpec(function(parent, specSettings, controls)
			TRB.Functions.OptionsUi.Textures:GenerateBarTexturesOptions(parent, controls, specSettings, classId, specId, 5, hasSecondary, secondaryName)
		end)

		local visibilityPanel = withSpec(function(parent, specSettings, controls)
			TRB.Functions.OptionsUi.Visibility:GenerateBarVisibilityOptions(parent, controls, specSettings, classId, specId, 5, resourceName, "notFull", hasSecondary, secondaryName, true)
		end)

		local fontTextPanel = withSpec(function(parent, specSettings, controls)
			local yCoord = 5
			yCoord = TRB.Functions.OptionsUi.Text:GenerateDefaultFontOptions(parent, controls, specSettings, classId, specId, yCoord)
			yCoord = yCoord - 40
			controls.textDisplaySection = TRB.Functions.OptionsUi.Primitives:BuildSectionHeader(parent, L["TemplateTextColorsHeader"], oUi.xCoord, yCoord)
			yCoord = TRB.Functions.OptionsUi.Text:GenerateUseDefaultTextColors(parent, controls, specSettings, classId, specId, yCoord)

			yCoord = yCoord - 30
			local function textPicker(key, label, x)
				local picker = TRB.Functions.OptionsUi.ColorPickers:BuildColorPicker(parent, label, specSettings.colors.text[key].color, oUi.colorPickerTextWidth, oUi.colorPickerFrameSize, x, yCoord)
				controls.colors.text[key] = picker
				picker:SetScript("OnMouseDown", function(_, button)
					TRB.Functions.OptionsUi.ColorPickers:ColorOnMouseDown(button, specSettings.colors.text, controls.colors.text, key)
				end)
			end
			textPicker("current", currentTextLabel, oUi.xCoord)
			textPicker("casting", castingTextLabel, oUi.xCoord2)

			if archetype.overcap ~= nil then
				yCoord = yCoord - 30
				textPicker("overThreshold", archetype.overcap.textOverThreshold, oUi.xCoord)
				textPicker("overcap", archetype.overcap.textOvercap, oUi.xCoord2)

				yCoord = yCoord - 30
				controls.checkBoxes.overThresholdEnabled = TRB.Functions.OptionsUi.Primitives:BuildEnabledCheckbox(parent, "TwintopResourceBar_" .. namePrefix .. "_OverThresholdTextEnable",
					archetype.overcap.textOverThresholdTooltip, specSettings.colors.text.overThreshold, oUi.xCoord + oUi.xPadding, yCoord)
				controls.checkBoxes.overcapTextEnabled = TRB.Functions.OptionsUi.Primitives:BuildEnabledCheckbox(parent, "TwintopResourceBar_" .. namePrefix .. "_OvercapTextEnable",
					archetype.overcap.textOvercapTooltip, specSettings.colors.text.overcap, oUi.xCoord2 + oUi.xPadding, yCoord)
			end
			TRB.Functions.OptionsUi.Text:GenerateUseDefaultDecimalPrecision(parent, controls, specSettings, classId, specId, yCoord)
		end)

		-- Every archetype gets the tab, for custom indicators. The spec's own built-ins follow Stealth.
		local indicatorColorsPanel = withSpec(function(parent, specSettings, controls)
			local indicatorDefs = {}
			if spec.stealth then
				indicatorDefs[1] = { key = "borderStealth", label = L["TemplateIndicatorStealth"], tooltip = L["TemplateIndicatorStealthTooltip"], colorLabel = L["TemplateIndicatorStealthColor"] }
			end
			local endOfConfigs = {}
			for _, indicator in ipairs(spec.indicators or {}) do
				indicatorDefs[#indicatorDefs + 1] = { key = indicator.key, label = indicator.label, tooltip = indicator.tooltip, colorLabel = indicator.colorLabel }
				local endOf = indicator.endOf
				if endOf ~= nil then
					endOfConfigs[#endOfConfigs + 1] = {
						endOfKey = endOf.key,
						sectionHeader = endOf.sectionHeader,
						gcdRadioLabel = endOf.gcdRadioLabel,
						gcdSliderLabel = endOf.gcdSliderLabel,
						timeRadioLabel = endOf.timeRadioLabel,
						timeSliderLabel = endOf.timeSliderLabel,
					}
				end
			end
			local overcap = archetype.overcap
			local overcapDef = overcap ~= nil and { key = "borderOvercap", label = overcap.indicatorLabel, tooltip = overcap.indicatorTooltip, colorLabel = overcap.indicatorColorLabel } or nil
			if not secretValues then
				indicatorDefs[#indicatorDefs + 1] = overcapDef
			end
			local barTargetDefs = { { key = "resourceBar", label = overcap ~= nil and overcap.barName or resourceName } }
			if hasSecondary then
				barTargetDefs[2] = { key = "comboPointsBar", label = secondaryName }
			end
			local textElements = {
				{ key = "current", label = currentTextLabel },
				{ key = "casting", label = castingTextLabel },
			}
			if overcap ~= nil then
				textElements[3] = { key = "overThreshold", label = overcap.textOverThreshold }
				textElements[4] = { key = "overcap", label = overcap.textOvercap }
			end
			barTargetDefs[#barTargetDefs + 1] = TRB.Functions.OptionsUi.Indicators:BuildTextTargetDef(textElements)
			TRB.Functions.OptionsUi.Indicators:GenerateIndicatorColorsPanel(parent, controls, specSettings, classId, specId, 5, {
				indicatorDefs = indicatorDefs,
				gradientDefs = secretValues and overcapDef ~= nil and { overcapDef } or nil,
				barTargetDefs = barTargetDefs,
				ddNamePrefix = "TwintopResourceBar_" .. namePrefix,
				endOfConfigs = #endOfConfigs > 0 and endOfConfigs or nil,
				overcapConfig = overcap ~= nil and {
					primaryResourceString = resourceName,
					primaryResourceMax = maxResource,
				} or nil,
			})
		end)

		local barTextPanel = function(parent, cache)
			if parent == nil then
				return
			end
			local specSettings = TRB.Data.settings[className][specName]
			local controls = TRB.Frames.interfaceSettingsFrameContainer.controls[compositeKey]
			TRB.Functions.OptionsUi.Primitives:BuildSectionHeader(parent, L["BarDisplayTextCustomizationHeader"], oUi.xCoord, 5)
			TRB.Functions.OptionsUi.BarText:GenerateBarTextEditor(parent, controls, specSettings, classId, specId, -25, cache)
		end

		local resetDefaultsPanel = BuildResetDefaultsPanel(classDef, spec, loadDefaultSettings, loadDefaultBarText)
		local comboPointsPanel = hasSecondary and BuildComboPointsPanel(classDef, spec) or nil

		specConstructors[#specConstructors + 1] = function(cache)
			local interfaceSettingsFrame = TRB.Frames.interfaceSettingsFrameContainer
			local controls = interfaceSettingsFrame.controls[compositeKey] or {}
			controls.colors = { text = {} }
			controls.labels = {}
			controls.textbox = {}
			controls.checkBoxes = {}
			controls.dropDown = {}
			controls.buttons = controls.buttons or {}

			local panel = CreateFrame("Frame", "TwintopResourceBar_Options_" .. moduleName .. "_" .. spec.specPascal)
			interfaceSettingsFrame[specName .. "DisplayPanel"] = panel
			TRB.Options.OptionsFrame:RegisterSpecPanel(className, compositeKey, fullLabel, panel)

			local yCoord = TRB.Functions.OptionsUi.Profiles:BuildSpecTitleRow(panel, controls, fullLabel,
				TRB.Data.settings.core.enabled[className], specName,
				"TwintopResourceBar_" .. moduleName .. "_" .. spec.specPascal .. "_enabled", specName .. moduleName .. "Enabled",
				className, specName)

			local tabDefinitions = {
				{ "resourceBar", resourceName, oUi.tabWidth.small, resourceBarPanel, visibilityKey = "primary" },
			}
			if comboPointsPanel ~= nil then
				tabDefinitions[#tabDefinitions + 1] = { "comboPoints", secondaryName, oUi.tabWidth.medium, comboPointsPanel, visibilityKey = "secondary" }
			end
			tabDefinitions[#tabDefinitions + 1] = { "healthBar", L["TabHealth"], oUi.tabWidth.small, healthBarPanel, visibilityKey = "health" }
			tabDefinitions[#tabDefinitions + 1] = { "indicatorColors", L["TabIndicatorColors"], oUi.tabWidth.large, indicatorColorsPanel }
			tabDefinitions[#tabDefinitions + 1] = { "thresholdSettings", L["TabThresholdSettings"], oUi.tabWidth.large, thresholdSettingsPanel }
			if thresholdListPanel ~= nil then
				tabDefinitions[#tabDefinitions + 1] = { "thresholds", L["TabThresholds"], oUi.tabWidth.large, thresholdListPanel, true }
			end
			tabDefinitions[#tabDefinitions + 1] = TRB.Functions.OptionsUi.CustomThresholds:BuildTabDefinition(className, specName, controls)
			tabDefinitions[#tabDefinitions + 1] = TRB.Functions.OptionsUi.AudioCues:BuildTabDefinition(className, specName, controls)
			tabDefinitions[#tabDefinitions + 1] = { "barTextures", L["TabTextures"], oUi.tabWidth.small, texturesPanel }
			tabDefinitions[#tabDefinitions + 1] = { "barVisibility", L["TabVisibility"], oUi.tabWidth.small, visibilityPanel }
			tabDefinitions[#tabDefinitions + 1] = { "fontText", L["TabFontText"], oUi.tabWidth.medium, fontTextPanel }
			tabDefinitions[#tabDefinitions + 1] = { "barText", L["TabBarText"], oUi.tabWidth.small, function(scrollChild) barTextPanel(scrollChild, cache) end }
			tabDefinitions[#tabDefinitions + 1] = { "resetDefaults", L["TabResetDefaults"], oUi.tabWidth.medium, resetDefaultsPanel }

			interfaceSettingsFrame.controls[compositeKey] = controls
			-- BuildTabGroup recognizes a spec panel by its classToken_specName prefix; that earns it its nav sections and spec-scoped tab headers.
			local tabClassName, tabSpecName = TRB.Functions.Character:GetClassAndSpecializationNames(classId, specId)
			TRB.Functions.OptionsUi.Tabs:BuildTabGroup(panel, tabClassName .. "_" .. tabSpecName, tabDefinitions, yCoord)
		end
	end

	---Loads default settings for the whole class.
	---@param includeBarText boolean?
	---@param classic boolean?
	---@return table
	function options.LoadDefaultSettings(includeBarText, classic)
		local settings = TRB.Functions.Settings:LoadDefaultSettings()
		for _, spec in ipairs(classDef.specOrder) do
			settings[className][spec.entry.specName] = options[spec.specPascal .. "LoadDefaultSettings"](includeBarText, classic)
		end
		return settings
	end

	---Builds every spec panel of the class.
	---@param specCache table<string, TRB.Classes.SpecCache>
	function options.ConstructOptionsPanel(specCache)
		TRB.Options:ConstructOptionsPanel()
		TRB.Options.OptionsFrame:RegisterClassHeader(className, TRB.Data.classRegistry[className].localizedName)
		for i, spec in ipairs(classDef.specOrder) do
			specConstructors[i](specCache[spec.entry.compositeKey])
		end
		TRB.Options.OptionsFrame:RefreshNav()
	end
end
