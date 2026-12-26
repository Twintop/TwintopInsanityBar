local _, TRB = ...
local L = TRB.Localization
-- With secret values, the Overcap indicator is a gradient drawn from a curve; without them it is one more priority row.
local secretValues = TRB.Flavor.secretValues
local Settings = TRB.Functions.Settings

-- Class template, part 3 of 4: a spec's default settings, from its declaration and what its class's options file adds.

---What a class's options file gives Install for one spec, on top of the spec's declaration.
---@class TRB.Templates.SpecOptions
---@field public thresholds table<string, boolean>? # its threshold abilities by setting key: whether each line starts enabled
---@field public thresholdLabels table<string, string>? # localized names of the lines that need more than their spell's
---@field public thresholdTooltips table<string, string>? # localized
---@field public thresholdColors TRB.Templates.ThresholdColors?
---@field public barText (fun(spec: TRB.Templates.SpecDefinition, classic: boolean?): TRB.Classes.Settings.DisplayTextEntry[])? # its own default bar text, listed before its resource's
---@field public barTextSeeds string[]? # displayText.migrations flags of the default bar text that is added to older lists once
---@field public flash TRB.Templates.FlashLabels? # its resource bar can flash
---@field public spendingOverlay string? # default color of the resource bar's overlay for what a cast spends; nil draws it in the casting color
---@field public defaults fun(settings: table, classic: boolean?)? # adds the settings only this spec has
---@field public panels table<string, TRB.Templates.PanelBuilder>? # more options by tab key: above the tab's own on "thresholdSettings", below them on the others
---@field public barRows table<string, TRB.Templates.BarRowBuilder>? # more rows by bar key, between the bar's fill colors and its border

---Adds options to a tab from yCoord down, and gives back where the next ones go.
---@alias TRB.Templates.PanelBuilder fun(parent: Frame, controls: table, settings: table, yCoord: number): number?

---Adds rows to a bar's color section from yCoord down, and gives back where the next one goes.
---@alias TRB.Templates.BarRowBuilder fun(parent: Frame, controls: table, colors: table, yCoord: number): number

---Which threshold line colors a spec has besides under and over the cost.
---@class TRB.Templates.ThresholdColors
---@field public unusable boolean? # false leaves out the color for a line that can't be used
---@field public outOfRange boolean? # false offers no color for a target out of range
---@field public custom TRB.Templates.ThresholdColor[]?

---@class TRB.Templates.ThresholdColor
---@field public key string # colors.threshold key
---@field public color string # default color
---@field public label string # localized
---@field public checkboxLabel string? # nil when it can't be turned off
---@field public checkboxTooltip string?

---What a bar flashes for, in words.
---@class TRB.Templates.FlashLabels
---@field public label string # localized
---@field public shortLabel string? # nil is label

TRB.Templates.Settings = {}

---A fill color without a gradient.
---@param color string
---@return table
local function FillColor(color)
	return { color = color, color2 = color, gradientDirection = "disabled" }
end

---A bar's default visibility.
---@param startsHidden boolean?
---@param smooth boolean?
---@param hiddenWhen string[]? # the Always Hide Bar When conditions it starts out with
---@return table
local function BarVisibility(startsHidden, smooth, hiddenWhen)
	local hideConditions = Settings:LoadDefaultBarVisibilityHideConditions()
	for _, condition in ipairs(hiddenWhen or {}) do
		hideConditions[condition] = true
	end
	return {
		neverShow = startsHidden == true,
		alwaysShow = startsHidden ~= true,
		conditions = {},
		hideConditions = hideConditions,
		smooth = smooth == true,
		activeAlpha = 100,
		inactiveAlpha = 0,
		fadeDuration = 0,
		fadeDelay = 0,
	}
end

-- Secondary colors with a default of their own, and those Core draws as overlays or partial fills.
local secondaryColorDefaults = { penultimate = "FFFF9900", final = "FFFF0000" }
local secondaryOverlayDefaults = {
	regenerating = function() return Settings:DefaultSecondaryPartialFillColor(false) end,
	casting = function() return Settings:DefaultSecondaryCastingOverlayColor(true) end,
	spending = function() return Settings:DefaultSecondarySpendingOverlayColor(true) end,
}

---A secondary bar's default colors.
---@param secondary TRB.Templates.ArchetypeSecondary
---@param resourceColors TRB.Templates.ArchetypeColors
---@return table
local function SecondaryColors(secondary, resourceColors)
	local colors = {
		border = { color = secondary.borderColor or resourceColors.barBorder },
		background = { color = secondary.backgroundColor or resourceColors.barBackground },
	}
	if secondary.sameColorInColors then
		colors.sameColor = false
	end
	for _, row in ipairs(secondary.colors) do
		local overlay = secondaryOverlayDefaults[row.key]
		colors[row.key] = overlay ~= nil and overlay() or FillColor(row.color or secondaryColorDefaults[row.key] or resourceColors.barBase)
		local checkbox = row.checkbox
		if checkbox ~= nil then
			local owner = checkbox.inColor and colors[row.key] or colors
			owner[checkbox.key] = checkbox.default
		end
	end
	return colors
end

---A Color Indicator's default targets: everything it can color, off unless the row turns it on.
---@param spec TRB.Templates.SpecDefinition
---@param declared table<string, table<string, boolean>>?
---@param onlyBar string? # the one bar it can color; nil is any of them
---@return table<string, table<string, boolean>>
local function IndicatorTargets(spec, declared, onlyBar)
	local targets = {}
	for _, target in ipairs(spec.colorTargets) do
		if onlyBar == nil or target.barKey == onlyBar then
			targets[target.key] = { bar = false, border = false, background = false }
		end
	end
	for key, elements in pairs(declared or {}) do
		targets[key] = targets[key] or {}
		for element, isTarget in pairs(elements) do
			targets[key][element] = isTarget
		end
	end
	return targets
end

---Adds a spec's built-in Color Indicators to its default settings, in the order they are declared.
---@param settings table
---@param spec TRB.Templates.SpecDefinition
local function AddIndicators(settings, spec)
	local shared = settings.colors.shared
	---@param key string
	---@param color string
	---@param row { targets: table?, modifiers: TRB.IndicatorModifiers?, startsOff: boolean?, startsRemoved: boolean?, isGradient: boolean? }
	---@return table
	local function add(key, color, row)
		local isGradient = secretValues and row.isGradient
		local entry = isGradient and { color = color, isGradient = true } or FillColor(color)
		entry.enabled = not (row.startsOff or row.startsRemoved)
		entry.targets = IndicatorTargets(spec, row.targets)
		entry.modifiers = TRB.Functions.Table:DeepCopy(row.modifiers)
		shared.indicatorColors[key] = entry
		if row.startsRemoved then
			shared.removed = shared.removed or {}
			shared.removed[key] = true
		else
			local order = isGradient and shared.gradientOrder or shared.nodeOrder
			order[#order + 1] = key
		end
		return entry
	end

	if spec.stealth then
		add("borderStealth", "FF000000", { targets = { [spec.barTargets.primary] = { border = true } } })
	end
	for _, indicator in ipairs(spec.indicators or {}) do
		add(indicator.key, indicator.color, indicator)
		for _, copy in ipairs(indicator.copies or {}) do
			add(copy.key, copy.color, copy).copyOf = indicator.key
		end
		local endOf, minStacks = indicator.endOf, indicator.minStacks
		if endOf ~= nil then
			settings.endOf = settings.endOf or {}
			settings.endOf[endOf.key] = Settings:DefaultEndOfSettings(endOf.mode, endOf.gcdsMax, endOf.timeMax)
		end
		if minStacks ~= nil then
			settings.stacks = settings.stacks or {}
			settings.stacks[minStacks.key] = { min = minStacks.default }
		end
	end

	local order = secretValues and shared.gradientOrder or shared.nodeOrder
	for _, overcap in ipairs(spec.overcaps) do
		local barKey = overcap.barKey
		order[#order + 1] = overcap.indicator
		shared.indicatorColors[overcap.indicator] = {
			color = overcap.archetype.overcap.color,
			enabled = true,
			modifiers = { onlyInCombat = true },
			isGradient = secretValues or nil,
			targets = IndicatorTargets(spec, { [spec.barTargets[barKey]] = { border = true } }, barKey ~= "primary" and barKey or nil),
		}
	end
end

---A spec's default textures.
---@param spec TRB.Templates.SpecDefinition
---@return table
local function Textures(spec)
	local barTypes = {}
	for _, bar in ipairs(spec.bars) do
		if not bar.sharesTextures then
			barTypes[#barTypes + 1] = TRB.Classes.BarTypeRegistry:GetInstance():Get(bar.key)
		end
	end
	return Settings:DefaultTextures(spec.secondary ~= nil, barTypes)
end

---Adds a spec's bars besides its resource, secondary, and health bars to its default settings.
---@param settings table
---@param spec TRB.Templates.SpecDefinition
---@param classic boolean?
local function AddBars(settings, spec, classic)
	for _, bar in ipairs(spec.bars) do
		local barType = TRB.Classes.BarTypeRegistry:GetInstance():Get(bar.key)
		settings.bars = settings.bars or {}
		settings.bars[bar.key] = barType:GetDefaultDimensions(classic)
		if bar.inPlaceForms ~= nil then
			settings.bars[bar.key].inPlace = false
		end
		settings.colors.bars = settings.colors.bars or {}
		settings.colors.bars[bar.key] = barType:GetDefaultColors()
		settings.displayBar[bar.key] = BarVisibility(bar.startsHidden, bar.smooth, spec.hiddenWhen[bar.key])
		if bar.textColor ~= nil then
			settings.colors.text[bar.textColor.key] = { color = bar.textColor.color }
		end
		if bar.key == "mana" then
			settings.barVisibilityThresholds = Settings:LoadDefaultManaBarVisibilityThresholds()
		end
	end
end

---Adds a spec's secondary bar to its default settings.
---@param settings table
---@param spec TRB.Templates.SpecDefinition
---@param classic boolean?
local function AddSecondary(settings, spec, classic)
	local secondary = spec.secondary
	if secondary == nil then
		return
	end
	settings.comboPoints = Settings:DefaultComboPointsDimensions(classic)
	if spec.secondaryAnchor ~= nil then
		settings.comboPoints.anchor.barKey = spec.secondaryAnchor
	end
	if secondary.colors ~= nil then
		settings.colors.comboPoints = SecondaryColors(secondary, spec.secondaryResource.colors)
	else
		local barTypeKey = secondary.descriptor.colorsBarKey
		settings.colors.bars = { [barTypeKey] = TRB.Classes.BarTypeRegistry:GetInstance():Get(barTypeKey):GetDefaultColors() }
	end
	for _, row in ipairs(secondary.colors or {}) do
		if row.key == "casting" then
			settings.textures.comboPointsCastingBar = settings.textures.comboPointsBar
			settings.textures.comboPointsCastingBarName = settings.textures.comboPointsBarName
		end
	end
end

---Adds the settings of a spec's built-in audio cues, all off, to its default settings.
---@param settings table
---@param spec TRB.Templates.SpecDefinition
local function AddAudioCues(settings, spec)
	for _, cue in ipairs(TRB.Functions.AudioCues:GetDefinition(spec.entry.compositeKey).builtIns) do
		local configuration = cue.requiresCombat and { playOutOfCombat = false } or nil
		for _, control in ipairs(cue.config or {}) do
			configuration = configuration or {}
			configuration[control.key] = control.default
		end
		settings.audio[cue.id] = {
			name = cue.label,
			enabled = false,
			sound = cue.sound or "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = cue.soundName or L["LSMSoundBoxingArenaGong"],
			configuration = configuration,
		}
	end
end

---The most of a resource a spec can have, for the options that ask for a value of it.
---@param spec TRB.Templates.SpecDefinition
---@param archetype TRB.Templates.Archetype
---@return integer
function TRB.Templates.Settings:MaxResource(spec, archetype)
	return spec.entry.resources[archetype.variable] or archetype.defaultMax
end

---Adds what goes with a resource that can overcap to a spec's default settings, on the bar that shows it.
---@param settings table
---@param spec TRB.Templates.SpecDefinition
---@param overcap TRB.Templates.SpecOvercap
local function AddOvercap(settings, spec, overcap)
	local archetype = overcap.archetype
	local barSettings = overcap.barKey == "primary" and settings or settings.bars[overcap.barKey]
	local maxResource = TRB.Templates.Settings:MaxResource(spec, archetype)
	barSettings.maxResource = { value = maxResource, enabled = false }
	barSettings.overcap = { mode = "relative", relative = 0, fixed = maxResource }
	if archetype.overcap.textOverThreshold ~= nil then
		settings.colors.text[overcap.overThresholdText] = { color = "FF00FF00", enabled = false }
	end
	settings.colors.text[overcap.overcapText] = { color = archetype.colors.textOvercap or "FFFF0000", enabled = true }
end

---Adds default bar text to the nodes of one of a spec's bars, an entry each.
---@param entries TRB.Classes.Settings.DisplayTextEntry[]
---@param spec TRB.Templates.SpecDefinition
---@param barKey string # "secondary" or a bar type key
---@param describe fun(node: integer): TRB.Classes.Settings.DefaultBarTextOptions? # nil skips the node; the node gives its frame, and its name when it has none
---@return TRB.Classes.Settings.DisplayTextEntry[] entries
function TRB.Templates.Settings:AddNodeText(entries, spec, barKey, describe)
	for node, anchor in ipairs(TRB.Classes.SpecDescriptor:GetByKey(spec.entry.compositeKey).barTextAnchorFrames[barKey]) do
		local options = describe(node)
		if options ~= nil then
			options.frame, options.frameName = anchor.frame, anchor.label
			options.justify = options.justify or "LEFT"
			options.name = options.name or anchor.label
			entries[#entries + 1] = Settings:DefaultBarTextEntry(options)
		end
	end
	return entries
end

---A spec's default bar text: its own, its resource's, its power bars', then what every spec has.
---@param spec TRB.Templates.SpecDefinition
---@param specOptions TRB.Templates.SpecOptions
---@param classic boolean?
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Templates.Settings:LoadBarText(spec, specOptions, classic)
	local textSettings = specOptions.barText ~= nil and specOptions.barText(spec, classic) or {}
	local ownAnchor = spec.anchors ~= nil and spec.anchors[1] or nil
	for _, entry in ipairs(Settings:GlobalLoadDefaultBarTextSettings(spec.archetype.defaultText, classic)) do
		local position = entry.position
		if ownAnchor ~= nil and position.relativeToFrame == "Resource" then
			position.relativeToFrame, position.relativeToFrameName = ownAnchor.frame, ownAnchor.label
			-- $resource is the resource of the form in use, which this bar doesn't always show.
			entry.text = entry.text:gsub("%$resource", spec.variables.value)
		end
		textSettings[#textSettings + 1] = entry
	end
	for _, bar in ipairs(spec.bars) do
		if bar.resource ~= nil then
			self:AddNodeText(textSettings, spec, bar.key, function()
				return { text = bar.variables.value, justify = "CENTER", fontSize = 16 }
			end)
		end
	end
	-- Totems text is the spec's own unless the global list already has it for every spec.
	if TRB.Classes.BarTypeRegistry:SpecHasTotems(spec.entry.classId, spec.entry.specId) and not TRB.Classes.BarTypeRegistry:HasGlobalTotems() then
		Settings:AppendTotemBarText(textSettings)
	end
	return Settings:ApplySharedFontDefaultsToBarTextEntries(textSettings)
end

---Gives a spec its default bar text, marked as holding what is added to older lists once.
---@param displayText table # The spec's bar text settings
---@param spec TRB.Templates.SpecDefinition
---@param specOptions TRB.Templates.SpecOptions
---@param classic boolean?
function TRB.Templates.Settings:ApplyDefaultBarText(displayText, spec, specOptions, classic)
	displayText.barText = self:LoadBarText(spec, specOptions, classic)
	for _, seed in ipairs(specOptions.barTextSeeds or {}) do
		displayText.migrations = displayText.migrations or {}
		displayText.migrations[seed] = true
	end
end

---A spec's default settings.
---@param spec TRB.Templates.SpecDefinition
---@param specOptions TRB.Templates.SpecOptions
---@param includeBarText boolean?
---@param classic boolean?
---@return table
function TRB.Templates.Settings:Load(spec, specOptions, includeBarText, classic)
	local archetype = spec.archetype
	local colors = archetype.colors
	local thresholdColors = specOptions.thresholdColors or {}

	local thresholdDictionary = {}
	for settingKey, startsEnabled in pairs(specOptions.thresholds or {}) do
		thresholdDictionary[settingKey] = { enabled = startsEnabled }
	end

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
			icons = Settings:DefaultThresholdIconSettings(),
			behavior = Settings:DefaultThresholdBehaviorSettings(),
			thresholdDictionary = thresholdDictionary,
			customThresholds = {},
		},
		displayBar = {
			primary = BarVisibility(false, true, spec.hiddenWhen.primary),
			secondary = BarVisibility(spec.secondary ~= nil and spec.secondary.startsHidden, spec.secondary ~= nil and spec.secondary.smooth, spec.hiddenWhen.secondary),
			health = BarVisibility(false, true, spec.hiddenWhen.health),
		},
		bar = Settings:DefaultBarDimensions(classic),
		healthBar = Settings:DefaultHealthDimensions(classic),
		colors = {
			text = {
				current = { color = colors.textCurrent },
				casting = { color = colors.textCasting },
				spending = colors.textSpending ~= nil and { color = colors.textSpending } or nil,
				passive = { color = colors.textPassive },
			},
			bar = {
				border = { color = colors.barBorder },
				background = { color = colors.barBackground },
				base = FillColor(colors.barBase),
				casting = FillColor(colors.textCasting),
			},
			healthBar = Settings:DefaultHealthBarColors(),
			threshold = {
				under = { color = "FFFFFFFF" },
				over = { color = "FF00FF00" },
				unusable = thresholdColors.unusable ~= false and { color = "FFFF0000" } or nil,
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
	}
	settings.colors.bar.casting.enabled = true
	for _, custom in ipairs(thresholdColors.custom or {}) do
		settings.colors.threshold[custom.key] = { color = custom.color, enabled = custom.checkboxLabel ~= nil or nil }
	end
	if specOptions.spendingOverlay ~= nil then
		settings.colors.bar.spending = FillColor(specOptions.spendingOverlay)
		settings.colors.bar.spending.enabled = true
	end
	if specOptions.flash ~= nil then
		settings.colors.bar.flashAlpha = 0.7
		settings.colors.bar.flashPeriod = 0.5
		settings.colors.bar.flashEnabled = true
	end

	settings.textures = Textures(spec)
	AddSecondary(settings, spec, classic)
	AddBars(settings, spec, classic)
	for _, overcap in ipairs(spec.overcaps) do
		AddOvercap(settings, spec, overcap)
	end
	AddIndicators(settings, spec)
	AddAudioCues(settings, spec)

	if specOptions.defaults ~= nil then
		specOptions.defaults(settings, classic)
	end
	if includeBarText then
		self:ApplyDefaultBarText(settings.displayText, spec, specOptions, classic)
	end
	return settings
end

---Registers the bar type of a power bar: the resource bar's height and border, the shown resource's colors, and threshold
---lines of its own.
---@param key string
---@param archetype TRB.Templates.Archetype
---@param fields table? # bar type fields in place of the usual ones
function TRB.Templates.Settings:RegisterPowerBarType(key, archetype, fields)
	-- A custom line on such a resource is a percent of it, as on a resource bar.
	local isPercent = TRB.Flavor.resourceTypes[archetype.resourceType].percentScale == true
	local definition = {
		key = key,
		displayName = archetype.resourceName,
		isMultiNode = false,
		maxNodes = 1,
		hasSameColor = false,
		-- The runtime ranges it to the power's own maximum, capped by the bar's override.
		minMaxMode = isPercent and "mana" or "custom",
		hasSpacing = false,
		hasThresholds = true,
		powerType = not isPercent and archetype.powerType or nil,
		visibilityKey = key,
		-- thresholdMax only sizes the slider; lines place against the live max, capped by the bar's override.
		thresholdScaleFromLiveMax = true,
		thresholdMax = isPercent and 100 or archetype.defaultMax,
		thresholdDecimals = 0,
		defaultDimensionsFunc = function(classic)
			local dimensions = Settings:DefaultCustomBarDimensions(classic)
			local resourceBar = Settings:DefaultBarDimensions(classic)
			dimensions.height = resourceBar.height
			dimensions.border = resourceBar.border
			dimensions.anchor.barKey = "primary"
			return dimensions
		end,
		defaultColorsFunc = function()
			return Settings:DefaultCustomBarColors(archetype.colors.barBase, archetype.colors.barBorder, archetype.colors.barBackground)
		end,
		defaultTexturesFunc = function()
			return Settings:DefaultCustomBarTextures()
		end,
	}
	for field, value in pairs(fields or {}) do
		definition[field] = value
	end
	TRB.Classes.BarTypeRegistry:GetInstance():Register(TRB.Classes.BarTypeDefinition:New(definition))
end

---The bar types of a spec's bars besides its resource, secondary, and health bars.
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Classes.BarTypeDefinition[] # A new list each time, as the options generators add to it.
function TRB.Templates.Settings:BarTypes(spec)
	local barTypes = {}
	for i, bar in ipairs(spec.bars) do
		barTypes[i] = TRB.Classes.BarTypeRegistry:GetInstance():Get(bar.key)
	end
	return barTypes
end
