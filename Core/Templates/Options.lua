local _, TRB = ...
local L = TRB.Localization
local oUi = TRB.Data.constants.optionsUi
local OptionsUi = TRB.Functions.OptionsUi
-- With secret values, the Overcap indicator is a gradient drawn from a curve; without them it is one more priority row.
local secretValues = TRB.Flavor.secretValues

-- Class template, part 4 of 4: the options of a declared class. Install fills TRB.Options.<Class> with each spec's
-- default settings and bar text and with the options panel. Every class installs, since the panel shows them all.

TRB.Templates.Options = {}

---What the panels of one spec share. A panel builder gets it along with the panel, its controls, the spec's settings,
---and where to start, and gives back where the next options go.
---@class TRB.Templates.PanelContext
---@field public spec TRB.Templates.SpecDefinition
---@field public specOptions TRB.Templates.SpecOptions
---@field public className string
---@field public specName string
---@field public classId integer
---@field public specId integer
---@field public namePrefix string # "<Class>_<Spec>", for global frame names
---@field public resourceName string
---@field public maxResource integer
---@field public textColors TRB.Templates.TextColorRow[]

---One of a spec's text colors, for the Font & Text pickers and the Color Indicator targets.
---@class TRB.Templates.TextColorRow
---@field public key string # colors.text key
---@field public label string # localized
---@field public checkbox { name: string, controlKey: string, tooltip: string }? # turns it on and off
---@field public plain boolean? # takes no gradient indicator
---@field public ownOptions boolean? # Font & Text leaves its picker to the class's options file

-- What a bar offers Color Indicators, by the names a declaration gives them.
local elementLabels = {
	bar = L["BarElementBar"],
	border = L["BarElementBorder"],
	background = L["BarElementBackground"],
	endCap = L["EndCap"],
}

---A bar's localized name.
---@param bar TRB.Templates.SpecBar
---@return string
local function BarName(bar)
	return bar.name or TRB.Classes.BarTypeRegistry:GetInstance():Get(bar.key).displayName
end

---Lists a spec's text colors in the order its options show them.
---@param spec TRB.Templates.SpecDefinition
---@param namePrefix string
---@return TRB.Templates.TextColorRow[]
local function ListTextColors(spec, namePrefix)
	local archetype = spec.archetype
	local resourceName = archetype.resourceName
	---@type TRB.Templates.TextColorLabels
	local labels = archetype.textColorLabels or {
		header = L["TemplateTextColorsHeader"],
		current = string.format(L["TemplateColorPickerCurrentResource"], resourceName),
		casting = string.format(L["TemplateColorPickerCastingResource"], resourceName),
	}
	---@type TRB.Templates.TextColorRow[]
	local rows = { { key = "current", label = labels.current } }
	-- $casting's colors come along where the options offer the variable itself.
	if spec.variables.casting ~= nil and spec.castingLabel ~= "" then
		for _, key in ipairs(spec.castingColors or { "casting", "spending" }) do
			if labels[key] ~= nil then
				rows[#rows + 1] = { key = key, label = labels[key] }
			end
		end
	end
	---Adds the over-threshold and overcap colors of the resource a bar shows, if it can overcap.
	---@param barKey string
	---@param frameName string
	local function addOvercap(barKey, frameName)
		for _, overcap in ipairs(spec.overcaps) do
			if overcap.barKey == barKey then
				local overcapLabels = overcap.archetype.overcap --[[@as TRB.Templates.ArchetypeOvercap]]
				if overcapLabels.textOverThreshold ~= nil then
					rows[#rows + 1] = { key = overcap.overThresholdText, label = overcapLabels.textOverThreshold,
						checkbox = { name = frameName .. "OverThresholdTextEnable", controlKey = overcap.overThresholdText .. "Enabled", tooltip = overcapLabels.textOverThresholdTooltip } }
				end
				rows[#rows + 1] = { key = overcap.overcapText, label = overcapLabels.textOvercap,
					checkbox = { name = frameName .. "OvercapTextEnable", controlKey = overcap.overcapText .. "TextEnabled", tooltip = overcapLabels.textOvercapTooltip } }
			end
		end
	end
	addOvercap("primary", namePrefix .. "_")
	for _, bar in ipairs(spec.bars) do
		if bar.textColor ~= nil then
			rows[#rows + 1] = { key = bar.textColor.key, label = bar.textColor.label, plain = bar.textColor.plain, ownOptions = bar.textColor.ownOptions }
		end
	end
	for _, bar in ipairs(spec.bars) do
		addOvercap(bar.key, namePrefix .. "_" .. bar.key)
	end
	return rows
end

---Builds the resource bar's tab.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@return number
local function BuildResourcePanel(context, parent, controls, settings, yCoord)
	local classId, specId, resourceName = context.classId, context.specId, context.resourceName
	local flash = context.specOptions.flash
	yCoord = OptionsUi.Layout:GenerateBarDimensionsOptions(parent, controls, settings, classId, specId, yCoord)
	yCoord = OptionsUi.Colors:GenerateBaseColorsOptions(parent, controls, settings, classId, specId, yCoord - 40, resourceName, true, settings.colors.bar.spending ~= nil)
	if settings.maxResource ~= nil then
		yCoord = OptionsUi.Colors:GenerateMaxResourceOptions(parent, controls, settings, classId, specId, yCoord - 40, resourceName, 1, context.maxResource)
	end
	if flash ~= nil then
		yCoord = OptionsUi.Textures:GenerateFlashOptions(parent, controls, settings, classId, specId, yCoord - 40, flash.label, flash.shortLabel or flash.label)
	end
	return yCoord
end

---Builds the health bar's tab.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@return number
local function BuildHealthPanel(context, parent, controls, settings, yCoord)
	yCoord = OptionsUi.Layout:GenerateHealthBarDimensionsOptions(parent, controls, settings, context.classId, context.specId, yCoord, context.resourceName)
	return OptionsUi.Colors:GenerateHealthBarColorOptions(parent, controls, settings, context.classId, context.specId, yCoord - 60)
end

---Builds a checkbox beside one of a bar's colors.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param controlKey string
---@param checkbox TRB.Templates.ColorCheckbox
---@param owner table # the settings table with its value
---@param yCoord number
local function BuildColorCheckbox(context, parent, controls, controlKey, checkbox, owner, yCoord)
	controls.checkBoxes[controlKey] = OptionsUi.Primitives:BuildCheckboxRow(parent, "TwintopResourceBar_" .. context.namePrefix .. "_" .. controlKey, checkbox.label, checkbox.tooltip, yCoord,
		function() return owner[checkbox.key] end,
		function(checked)
			owner[checkbox.key] = checked
			if OptionsUi.GlobalSettings:IsEditingActiveSpec(context.classId, context.specId) then
				if checkbox.onChange ~= nil then
					checkbox.onChange()
				end
				TRB.Data.cache.colors.bar = {}
				TRB.Data.lookupDirty = true
				TRB.Functions.Class:TriggerResourceBarUpdates()
			end
		end)
end

---Builds one of the colors a bar's nodes can take, with the checkbox beside it.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param colorControls table
---@param colors table # the bar's colors in the spec's settings
---@param row TRB.Templates.BarColor
---@param barKey string
---@param barName string
---@param yCoord number
local function BuildBarColorRow(context, parent, controls, colorControls, colors, row, barKey, barName, yCoord)
	OptionsUi.ColorPickers:BuildGradientColorRow(parent, colorControls, colors, row.key, row.label or barName, yCoord, context.classId, context.specId)
	local checkbox = row.checkbox
	if checkbox ~= nil then
		BuildColorCheckbox(context, parent, controls, barKey .. "_" .. row.key .. "_" .. checkbox.key, checkbox, checkbox.inColor and colors[row.key] or colors, yCoord)
	end
end

---Builds the color section of a bar drawn with a bar type's colors, with the rows its spec adds.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@param barTypeKey string
---@param bar TRB.Templates.SpecBar? # nil for a secondary bar
---@return number
local function BuildBarTypeColors(context, parent, controls, settings, yCoord, barTypeKey, bar)
	local barType = TRB.Classes.BarTypeRegistry:GetInstance():Get(barTypeKey)
	local colors = barType:GetColors(settings)
	local buildRows = context.specOptions.barRows ~= nil and context.specOptions.barRows[barTypeKey] or nil
	return OptionsUi.CustomBarColors:GenerateCustomBarColorOptions(parent, controls, settings, context.classId, context.specId, yCoord, barType, function(rowParent, rowY)
		for _, row in ipairs(bar ~= nil and bar.colors or {}) do
			BuildBarColorRow(context, rowParent, controls, controls.colors.bars[barTypeKey], colors, row, barTypeKey, barType.displayName, rowY)
			rowY = rowY - 30
		end
		return buildRows ~= nil and buildRows(rowParent, controls, colors, rowY) or rowY
	end)
end

---Builds the tab of one of the spec's bars besides its resource, secondary, and health bars.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@param bar TRB.Templates.SpecBar
---@return number
local function BuildBarPanel(context, parent, controls, settings, yCoord, bar)
	local barType, resource = TRB.Classes.BarTypeRegistry:GetInstance():Get(bar.key), bar.resource
	yCoord = OptionsUi.Layout:GenerateCustomBarDimensionsOptions(parent, controls, settings, context.classId, context.specId, yCoord, barType, context.resourceName)
	yCoord = BuildBarTypeColors(context, parent, controls, settings, yCoord - 90, bar.key, bar)
	if resource ~= nil and resource.overcap ~= nil then
		yCoord = OptionsUi.Colors:GenerateCustomBarMaxValueOptions(parent, controls, settings, context.classId, context.specId, yCoord - 60, bar.key, resource.resourceName, 1,
			TRB.Templates.Settings:MaxResource(context.spec, resource))
	end
	return yCoord
end

-- Core's own rows for the secondary colors it draws as overlays or partial fills.
local secondaryOverlayRows = {
	regenerating = "GenerateSecondaryPartialFillColorOptions",
	casting = "GenerateSecondaryCastingOverlayOptions",
	spending = "GenerateSecondarySpendingOverlayOptions",
}

---Whether Color Indicators can color an element of the secondary bar, which is also when it has options.
---@param spec TRB.Templates.SpecDefinition
---@param element string
---@return boolean
local function SecondaryOffers(spec, element)
	for _, target in ipairs(spec.colorTargets) do
		if target.barKey == "secondary" and target.elements ~= nil then
			return tContains(target.elements, element)
		end
	end
	return true
end

---Builds the secondary bar's tab.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@return number
local function BuildSecondaryPanel(context, parent, controls, settings, yCoord)
	local classId, specId = context.classId, context.specId
	local secondary = context.spec.secondary --[[@as TRB.Templates.ArchetypeSecondary]]
	yCoord = OptionsUi.Layout:GenerateComboPointDimensionsOptions(parent, controls, settings, classId, specId, yCoord, context.spec.secondaryResource.resourceName, secondary.name, secondary.maxNodes > 1)

	yCoord = yCoord - 60
	if secondary.colors == nil then
		return BuildBarTypeColors(context, parent, controls, settings, yCoord, secondary.descriptor.colorsBarKey)
	end
	local labels = secondary.colorLabels --[[@as TRB.Templates.SecondaryColorLabels]]
	controls.comboPointColorsSection = OptionsUi.Primitives:BuildSectionHeader(parent, labels.header, oUi.xCoord, yCoord)
	controls.colors.comboPoints = {}
	local colors, colorControls = settings.colors.comboPoints, controls.colors.comboPoints

	yCoord = yCoord - 30
	for _, row in ipairs(secondary.colors) do
		local overlay = secondaryOverlayRows[row.key]
		if overlay ~= nil then
			yCoord = OptionsUi.CustomBarColors[overlay](OptionsUi.CustomBarColors, parent, controls, settings, classId, specId, yCoord, secondary.name)
		else
			BuildBarColorRow(context, parent, controls, colorControls, colors, row, "comboPoints", secondary.name, yCoord)
			if row.key == "final" and labels.sameColor ~= nil then
				BuildColorCheckbox(context, parent, controls, "sameColorComboPoint", { key = "sameColor", label = labels.sameColor, tooltip = labels.sameColorTooltip },
					secondary.sameColorInColors and colors or settings.comboPoints, yCoord)
			end
			yCoord = yCoord - 30
		end
	end

	OptionsUi.ColorPickers:BuildColorRow(parent, colorControls, colors, "border", labels.border, yCoord, classId, specId)
	yCoord = yCoord - 30
	OptionsUi.ColorPickers:BuildColorRow(parent, colorControls, colors, "background", labels.background, yCoord, classId, specId)
	colorControls.background:SetScript("OnMouseDown", function(_, button)
		OptionsUi.ColorPickers:ColorOnMouseDown(button, colors, colorControls, "background", "backdrop", OptionsUi.ColorPickers:GetSecondaryBackdropFrames(), classId, specId)
	end)
	if SecondaryOffers(context.spec, "endCap") then
		yCoord = OptionsUi.ColorPickers:GenerateEndCapOptions(parent, controls, yCoord, colors, context.namePrefix .. "_ComboPoints", "endCapComboPoints", L["EndCap"], classId, specId)
	end
	return yCoord
end

---Builds the Threshold Settings tab.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@return number
local function BuildThresholdSettingsPanel(context, parent, controls, settings, yCoord)
	local classId, specId = context.classId, context.specId
	local thresholdColors = context.specOptions.thresholdColors or {}
	---@type TRB.Classes.OptionsUi.Color[]
	local custom = {}
	for i, color in ipairs(thresholdColors.custom or {}) do
		custom[i] = {
			name = color.key,
			colorLocalization = color.label,
			hasEnabledCheckbox = color.checkboxLabel ~= nil,
			enabledCheckboxLocalization = color.checkboxLabel,
			enabledCheckboxTooltipLocalization = color.checkboxTooltip,
		}
	end
	yCoord = OptionsUi.Thresholds:GenerateThresholdLineColorOptions(parent, controls, settings, classId, specId, yCoord, context.resourceName, true, true,
		thresholdColors.unusable ~= false, thresholdColors.outOfRange ~= false, custom)
	yCoord = OptionsUi.Thresholds:GenerateThresholdLineIconsOptions(parent, controls, settings, classId, specId, yCoord - 40)
	return OptionsUi.Thresholds:GenerateThresholdLineBehaviorOptions(parent, controls, settings, classId, specId, yCoord - 40)
end

---Builds the Thresholds tab.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@return number
local function BuildThresholdListPanel(context, parent, controls, settings, yCoord)
	local secondary = context.spec.secondary
	local barTargetLabels = { primary = context.resourceName, secondary = secondary ~= nil and secondary.name or nil }
	for _, bar in ipairs(context.spec.bars) do
		barTargetLabels[bar.key] = BarName(bar)
	end
	return OptionsUi.ThresholdList:GenerateThresholdListPanel(parent, controls, settings, context.classId, context.specId, yCoord, {
		barTargetLabels = barTargetLabels,
		labels = context.specOptions.thresholdLabels,
		tooltips = context.specOptions.thresholdTooltips,
	})
end

---The bars of a spec that the Textures and Visibility tables list one by one, and whether it has a mana bar, which they list themselves.
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Classes.BarTypeDefinition[] # A new list, as the tables add to it.
---@return boolean
local function TableBars(spec)
	local barTypes, hasManaBar = TRB.Templates.Settings:BarTypes(spec), false
	for i = #barTypes, 1, -1 do
		if barTypes[i].key == "mana" then
			table.remove(barTypes, i)
			hasManaBar = true
		elseif spec.bars[i].unavailable then
			table.remove(barTypes, i)
		end
	end
	return barTypes, hasManaBar
end

---The spec's secondary bar, unless this client can't fill it.
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Templates.ArchetypeSecondary?
local function OfferedSecondary(spec)
	local secondary = spec.secondary
	return secondary ~= nil and not secondary.unavailable and secondary or nil
end

---Builds the Textures tab.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@return number
local function BuildTexturesPanel(context, parent, controls, settings, yCoord)
	local secondary = OfferedSecondary(context.spec)
	local barTypes, hasManaBar = TableBars(context.spec)
	return OptionsUi.Textures:GenerateBarTexturesOptions(parent, controls, settings, context.classId, context.specId, yCoord,
		secondary ~= nil, secondary ~= nil and secondary.name or nil, hasManaBar, barTypes, settings.textures.comboPointsCastingBar ~= nil)
end

---Builds the Visibility tab.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@return number
local function BuildVisibilityPanel(context, parent, controls, settings, yCoord)
	local secondary = OfferedSecondary(context.spec)
	local barTypes, hasManaBar = TableBars(context.spec)
	return OptionsUi.Visibility:GenerateBarVisibilityOptions(parent, controls, settings, context.classId, context.specId, yCoord, context.resourceName, nil,
		secondary ~= nil, secondary ~= nil and secondary.name or nil, true, hasManaBar, barTypes, hasManaBar and OptionsUi.Visibility:CreateManaBarThresholdTypes() or nil)
end

---Builds the Font & Text tab.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@return number
local function BuildFontTextPanel(context, parent, controls, settings, yCoord)
	local classId, specId = context.classId, context.specId
	local labels = context.spec.archetype.textColorLabels
	yCoord = OptionsUi.Text:GenerateDefaultFontOptions(parent, controls, settings, classId, specId, yCoord)
	yCoord = yCoord - 40
	controls.textDisplaySection = OptionsUi.Primitives:BuildSectionHeader(parent, labels ~= nil and labels.header or L["TemplateTextColorsHeader"], oUi.xCoord, yCoord)
	yCoord = OptionsUi.Text:GenerateUseDefaultTextColors(parent, controls, settings, classId, specId, yCoord)

	local textColors = {}
	for _, row in ipairs(context.textColors) do
		if not row.ownOptions then
			textColors[#textColors + 1] = row
		end
	end
	-- Two to a row, with their checkboxes in a row of their own right below.
	for i = 1, #textColors, 2 do
		yCoord = yCoord - 30
		local hasCheckbox = false
		for column = 0, 1 do
			local row = textColors[i + column]
			local x = column == 0 and oUi.xCoord or oUi.xCoord2
			if row ~= nil then
				local picker = OptionsUi.ColorPickers:BuildColorPicker(parent, row.label, settings.colors.text[row.key].color, oUi.colorPickerTextWidth, oUi.colorPickerFrameSize, x, yCoord)
				controls.colors.text[row.key] = picker
				picker:SetScript("OnMouseDown", function(_, button)
					OptionsUi.ColorPickers:ColorOnMouseDown(button, settings.colors.text, controls.colors.text, row.key, nil, nil, classId, specId)
				end)
				if row.checkbox ~= nil then
					hasCheckbox = true
					controls.checkBoxes[row.checkbox.controlKey] = OptionsUi.Primitives:BuildEnabledCheckbox(parent, "TwintopResourceBar_" .. row.checkbox.name,
						row.checkbox.tooltip, settings.colors.text[row.key], x + oUi.xPadding, yCoord - 30)
				end
			end
		end
		if hasCheckbox then
			yCoord = yCoord - 30
		end
	end
	return OptionsUi.Text:GenerateUseDefaultDecimalPrecision(parent, controls, settings, classId, specId, yCoord)
end

---What a target offers Color Indicators, for the ones that don't offer the usual four.
---@param elements (string|TRB.Templates.LabeledKey)[]?
---@return TRB.Classes.OptionsUi.BarElementDef[]?
local function TargetElements(elements)
	if elements == nil then
		return nil
	end
	local defs = {}
	for i, element in ipairs(elements) do
		defs[i] = type(element) == "string" and { key = element, label = elementLabels[element] } or element
	end
	return defs
end

---Builds the Color Indicators tab. Every spec has it, for custom indicators; the spec's own built-ins follow Stealth.
---@param context TRB.Templates.PanelContext
---@param parent Frame
---@param controls table
---@param settings table
---@param yCoord number
---@return number
local function BuildIndicatorColorsPanel(context, parent, controls, settings, yCoord)
	local spec = context.spec
	local indicatorDefs, endOfConfigs, stacksConfigs = {}, {}, {}
	local gradientDefs = secretValues and {} or indicatorDefs
	if spec.stealth then
		indicatorDefs[1] = { key = "borderStealth", label = L["TemplateIndicatorStealth"], tooltip = L["TemplateIndicatorStealthTooltip"], colorLabel = L["TemplateIndicatorStealthColor"] }
	end
	for _, indicator in ipairs(spec.indicators or {}) do
		if indicator.label ~= nil then
			local defs = indicator.isGradient and gradientDefs or indicatorDefs
			defs[#defs + 1] = { key = indicator.key, label = indicator.label, tooltip = indicator.tooltip, colorLabel = indicator.colorLabel, cdm = indicator.cdm }
		end
		local endOf, minStacks = indicator.endOf, indicator.minStacks
		if endOf ~= nil then
			endOfConfigs[#endOfConfigs + 1] = {
				endOfKey = endOf.key,
				sectionHeader = endOf.sectionHeader,
				gcdRadioLabel = endOf.gcdRadioLabel,
				gcdSliderLabel = endOf.gcdSliderLabel,
				timeRadioLabel = endOf.timeRadioLabel,
				timeSliderLabel = endOf.timeSliderLabel,
				gcdSliderMax = endOf.gcdSliderMax,
				timeSliderMax = endOf.timeSliderMax,
			}
		end
		if minStacks ~= nil then
			stacksConfigs[#stacksConfigs + 1] = {
				stacksKey = minStacks.key,
				sectionHeader = minStacks.sectionHeader,
				sliderLabel = minStacks.sliderLabel,
				sliderMax = minStacks.max,
			}
		end
	end
	for _, overcap in ipairs(spec.overcaps) do
		local labels = overcap.archetype.overcap --[[@as TRB.Templates.ArchetypeOvercap]]
		local onlyBar = overcap.barKey ~= "primary"
		gradientDefs[#gradientDefs + 1] = {
			key = overcap.indicator,
			label = labels.indicatorLabel,
			tooltip = labels.indicatorTooltip,
			colorLabel = labels.indicatorColorLabel,
			barKeys = onlyBar and { spec.barTargets[overcap.barKey] } or nil,
			-- A gradient on text steps at the spec's own resource, not at the bar's.
			excludesText = onlyBar and secretValues,
		}
	end

	local secondary = OfferedSecondary(spec)
	local barNames = { primary = context.resourceName, secondary = secondary ~= nil and secondary.name or nil }
	for _, bar in ipairs(spec.bars) do
		barNames[bar.key] = not bar.unavailable and BarName(bar) or nil
	end
	local barTargetDefs = {}
	for _, target in ipairs(spec.colorTargets) do
		-- Only the bars on offer have a name here.
		if barNames[target.barKey] ~= nil then
			barTargetDefs[#barTargetDefs + 1] = {
				key = target.key,
				label = target.label or barNames[target.barKey],
				elements = TargetElements(target.elements),
				gradientExcluded = target.plainFill and { bar = true } or nil,
			}
		end
	end
	local textElements, plainText = {}, nil
	for i, row in ipairs(context.textColors) do
		textElements[i] = { key = row.key, label = row.label }
		if row.plain then
			plainText = plainText or {}
			plainText[row.key] = true
		end
	end
	barTargetDefs[#barTargetDefs + 1] = OptionsUi.Indicators:BuildTextTargetDef(textElements, plainText)

	yCoord = OptionsUi.Indicators:GenerateIndicatorColorsPanel(parent, controls, settings, context.classId, context.specId, yCoord, {
		indicatorDefs = indicatorDefs,
		gradientDefs = secretValues and gradientDefs or nil,
		barTargetDefs = barTargetDefs,
		ddNamePrefix = "TwintopResourceBar_" .. context.namePrefix,
		endOfConfigs = #endOfConfigs > 0 and endOfConfigs or nil,
		stacksConfigs = #stacksConfigs > 0 and stacksConfigs or nil,
		overcapConfig = spec.archetype.overcap ~= nil and {
			primaryResourceString = context.resourceName,
			primaryResourceMax = context.maxResource,
		} or nil,
		thresholdLabels = context.specOptions.thresholdLabels,
	})
	for i, overcap in ipairs(spec.overcaps) do
		if overcap.barKey ~= "primary" then
			if i == 1 then
				yCoord = yCoord - 40
				controls.overcappingConfiguration = OptionsUi.Primitives:BuildSectionHeader(parent, L["OvercappingConfigurationHeader"], oUi.xCoord, yCoord)
			end
			yCoord = OptionsUi.Colors:GenerateOvercapThresholdRows(parent, controls, settings.bars[overcap.barKey].overcap, context.namePrefix, overcap.archetype.resourceType,
				yCoord - (i == 1 and 40 or 60), overcap.archetype.resourceName, TRB.Templates.Settings:MaxResource(spec, overcap.archetype))
		end
	end
	return yCoord
end

---Builds the reset-defaults tab for one spec.
---@param classDef TRB.Templates.ClassDefinition
---@param spec TRB.Templates.SpecDefinition
---@param specOptions TRB.Templates.SpecOptions
---@param loadDefaultSettings fun(includeBarText: boolean?, classic: boolean?): table
---@return fun(parent: Frame)
local function BuildResetDefaultsPanel(classDef, spec, specOptions, loadDefaultSettings)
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
			TRB.Templates.Settings:ApplyDefaultBarText(settings.displayText, spec, specOptions, classic)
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

---The width a bar's tab needs for its title.
---@param title string
---@return integer
local function BarTabWidth(title)
	return #title > 20 and oUi.tabWidth.xlarge or oUi.tabWidth.medium
end

---Builds the options panel of one spec: its title row and its tabs.
---@param context TRB.Templates.PanelContext
---@param cache TRB.Classes.SpecCache
---@param resetDefaultsPanel fun(parent: Frame)
local function ConstructSpecPanel(context, cache, resetDefaultsPanel)
	local spec, specOptions = context.spec, context.specOptions
	local className, specName, compositeKey = context.className, context.specName, spec.entry.compositeKey
	local moduleName, fullLabel = spec.entry.classModuleName, spec.entry.localizedFullName
	local interfaceSettingsFrame = TRB.Frames.interfaceSettingsFrameContainer
	local controls = interfaceSettingsFrame.controls[compositeKey] or {}
	controls.colors = { text = {} }
	controls.labels = {}
	controls.textbox = {}
	controls.checkBoxes = {}
	controls.dropDown = {}
	controls.buttons = controls.buttons or {}
	interfaceSettingsFrame.controls[compositeKey] = controls

	local panel = CreateFrame("Frame", "TwintopResourceBar_Options_" .. context.namePrefix)
	interfaceSettingsFrame[specName .. "DisplayPanel"] = panel
	TRB.Options.OptionsFrame:RegisterSpecPanel(className, compositeKey, fullLabel, panel)
	local yCoord = OptionsUi.Profiles:BuildSpecTitleRow(panel, controls, fullLabel, TRB.Data.settings.core.enabled[className], specName,
		"TwintopResourceBar_" .. context.namePrefix .. "_enabled", specName .. moduleName .. "Enabled", className, specName)

	---A tab's constructor: the shared options, and any the spec adds under them, or above them on Threshold Settings.
	---@param tabKey string
	---@param build fun(context: TRB.Templates.PanelContext, parent: Frame, controls: table, settings: table, yCoord: number, bar: TRB.Templates.SpecBar?): number
	---@param bar TRB.Templates.SpecBar?
	---@return fun(parent: Frame)
	local function tab(tabKey, build, bar)
		local extra = specOptions.panels ~= nil and specOptions.panels[tabKey] or nil
		return function(parent)
			if parent == nil then
				return
			end
			local settings = TRB.Data.settings[className][specName]
			local top = 5
			if extra ~= nil and tabKey == "thresholdSettings" then
				top = extra(parent, controls, settings, top) or top
			end
			local bottom = build(context, parent, controls, settings, top, bar)
			if extra ~= nil and tabKey ~= "thresholdSettings" then
				extra(parent, controls, settings, bottom)
			end
		end
	end

	local tabs = {
		{ "resourceBar", context.resourceName, oUi.tabWidth.small, tab("resourceBar", BuildResourcePanel), visibilityKey = "primary" },
	}
	---@param isPowerBar boolean
	local function addBarTabs(isPowerBar)
		for _, bar in ipairs(spec.bars) do
			if (bar.resource ~= nil) == isPowerBar and not bar.unavailable then
				local title, tabKey = BarName(bar), bar.key .. "Bar"
				tabs[#tabs + 1] = { tabKey, title, oUi.tabWidth[bar.tabWidth] or BarTabWidth(title), tab(tabKey, BuildBarPanel, bar), visibilityKey = bar.key }
			end
		end
	end
	addBarTabs(true)
	local secondary = OfferedSecondary(spec)
	if secondary ~= nil then
		local title = secondary.tabLabel or secondary.name
		tabs[#tabs + 1] = { "comboPoints", title, BarTabWidth(title), tab("comboPoints", BuildSecondaryPanel), visibilityKey = "secondary" }
	end
	addBarTabs(false)
	tabs[#tabs + 1] = { "healthBar", L["TabHealth"], oUi.tabWidth.small, tab("healthBar", BuildHealthPanel), visibilityKey = "health" }
	tabs[#tabs + 1] = { "indicatorColors", L["TabIndicatorColors"], oUi.tabWidth.large, tab("indicatorColors", BuildIndicatorColorsPanel) }
	tabs[#tabs + 1] = { "thresholdSettings", L["TabThresholdSettings"], oUi.tabWidth.large, tab("thresholdSettings", BuildThresholdSettingsPanel) }
	if specOptions.thresholds ~= nil then
		tabs[#tabs + 1] = { "thresholds", L["TabThresholds"], oUi.tabWidth.large, tab("thresholds", BuildThresholdListPanel), true }
	end
	tabs[#tabs + 1] = OptionsUi.CustomThresholds:BuildTabDefinition(className, specName, controls)
	tabs[#tabs + 1] = OptionsUi.AudioCues:BuildTabDefinition(className, specName, controls)
	tabs[#tabs + 1] = { "barTextures", L["TabTextures"], oUi.tabWidth.small, tab("barTextures", BuildTexturesPanel) }
	tabs[#tabs + 1] = { "barVisibility", L["TabVisibility"], oUi.tabWidth.small, tab("barVisibility", BuildVisibilityPanel) }
	tabs[#tabs + 1] = { "fontText", L["TabFontText"], oUi.tabWidth.medium, tab("fontText", BuildFontTextPanel) }
	tabs[#tabs + 1] = { "barText", L["TabBarText"], oUi.tabWidth.small, tab("barText", function(_, parent, _, settings, top)
		OptionsUi.Primitives:BuildSectionHeader(parent, L["BarDisplayTextCustomizationHeader"], oUi.xCoord, top)
		return OptionsUi.BarText:GenerateBarTextEditor(parent, controls, settings, context.classId, context.specId, top - 30, cache)
	end) }
	tabs[#tabs + 1] = { "resetDefaults", L["TabResetDefaults"], oUi.tabWidth.medium, resetDefaultsPanel }

	-- BuildTabGroup recognizes a spec panel by its classToken_specName prefix; that earns it its nav sections and spec-scoped tab headers.
	local tabClassName, tabSpecName = TRB.Functions.Character:GetClassAndSpecializationNames(context.classId, context.specId)
	OptionsUi.Tabs:BuildTabGroup(panel, tabClassName .. "_" .. tabSpecName, tabs, yCoord)
end

---Installs TRB.Options.<Class> for one class.
---@param className string
---@param optionsBySpec table<string, TRB.Templates.SpecOptions>? # by specName; a spec without an entry adds nothing to its declaration
function TRB.Templates.Options:Install(className, optionsBySpec)
	local classDef = TRB.Templates.ClassDefinitions[className]
	assert(classDef ~= nil, "TwintopInsanityBar: options install for undefined class '" .. tostring(className) .. "'")

	local options = TRB.Options[classDef.classModuleName] or {}
	TRB.Options[classDef.classModuleName] = options
	local specConstructors = {}

	for i, spec in ipairs(classDef.specOrder) do
		local specName = spec.entry.specName
		local specOptions = optionsBySpec ~= nil and optionsBySpec[specName] or {}
		options[spec.specPascal] = {}
		TRB.Frames.interfaceSettingsFrameContainer.controls[spec.entry.compositeKey] = {}

		---@param classic boolean?
		---@return TRB.Classes.Settings.DisplayTextEntry[]
		options[spec.specPascal .. "LoadDefaultBarTextSettings"] = function(classic)
			return TRB.Templates.Settings:LoadBarText(spec, specOptions, classic)
		end

		---@param includeBarText boolean?
		---@param classic boolean?
		---@return table
		local function loadDefaultSettings(includeBarText, classic)
			return TRB.Templates.Settings:Load(spec, specOptions, includeBarText, classic)
		end
		options[spec.specPascal .. "LoadDefaultSettings"] = loadDefaultSettings

		local namePrefix = classDef.classModuleName .. "_" .. spec.specPascal
		---@type TRB.Templates.PanelContext
		local context = {
			spec = spec,
			specOptions = specOptions,
			className = className,
			specName = specName,
			classId = classDef.classId,
			specId = spec.entry.specId,
			namePrefix = namePrefix,
			resourceName = spec.archetype.resourceName,
			maxResource = TRB.Templates.Settings:MaxResource(spec, spec.archetype),
			textColors = ListTextColors(spec, namePrefix),
		}
		local resetDefaultsPanel = BuildResetDefaultsPanel(classDef, spec, specOptions, loadDefaultSettings)
		specConstructors[i] = function(cache)
			ConstructSpecPanel(context, cache, resetDefaultsPanel)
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
