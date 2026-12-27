local _, TRB = ...
local L = TRB.Localization

TRB.Functions.Settings = {}

---Creates spec-level threshold definitions for secondary Mana Bar visibility options.
---@return table<string, table>
function TRB.Functions.Settings:LoadDefaultManaBarVisibilityThresholds()
	return {
		manaPercent = {
			valueType = "percent",
			powerType = Enum.PowerType.Mana,
		},
		manaValue = {
			valueType = "value",
			powerType = Enum.PowerType.Mana,
			maxValue = TRB.Flavor.manaVisibilityMax,
		},
	}
end

---Creates a new independent copy of the default hard-hide visibility conditions.
---@return trbBarVisibilityHideConditions
function TRB.Functions.Settings:LoadDefaultBarVisibilityHideConditions()
	local conditions = {
		isMountedAny = false,
		isMountedGround = false,
		isMountedFlying = false,
		isSteadyFlightFlying = false,
		isSkyriding = false,
		isSkyridingFlying = false,
		inVehicle = false,
		inPetBattle = true,
		onTaxi = true,
		isDead = false,
		inCombat = false,
		outOfCombat = false,
	}
	for _, condition in ipairs(TRB.Classes.SpecDescriptor:GetFormConditions()) do
		conditions[condition.key] = false
	end
	for key in pairs(TRB.Flavor.unavailableVisibilityConditions) do
		conditions[key] = nil
	end
	return conditions
end

---Creates a new independent copy of NewSpecGlobalDefaults()
---@return TRB.Classes.Settings.SpecializationGlobalEnabled
local function NewSpecGlobalDefaults()
	-- Every toggle but the Font & Text tab's ships on: Global Options drives a fresh install until the user opts a spec out.
    local defaults = {
		--specEnable = false,
		bar = true,
		comboPoints = true,
		healthBar = true,
		thresholdIcons = true,
		displayBar = true,
		displayText = false,
		globalBarText = true,
		textColors = false,
		thresholdColors = true,
		thresholdBehavior = true,
		healthBarColors = true,
		precision = false,
		textures = true,
		castbarDimensions = true,
		castbarColors = true,
		castbarOverlays = true,
		castbarEmpower = true,
		castbarText = true,
		castbarShield = true,
		targetCastbarDimensions = true,
		targetCastbarColors = true,
		targetCastbarEmpower = true,
		targetCastbarText = true,
		targetCastbarShield = true,
		focusCastbarDimensions = true,
		focusCastbarColors = true,
		focusCastbarEmpower = true,
		focusCastbarText = true,
		focusCastbarShield = true,
		gcdDimensions = true,
		gcdColors = true,
		fatigueDimensions = true,
		fatigueColors = true,
		breathDimensions = true,
		breathColors = true
	}
	for _, key in ipairs(TRB.Classes.BarTypeRegistry.swingBarKeys) do
		defaults[key .. "Dimensions"] = true
		defaults[key .. "Colors"] = true
	end
	if TRB.Flavor.fiveSecondRule ~= nil then
		defaults.fiveSecondRuleDimensions = true
		defaults.fiveSecondRuleColors = true
	end
	for _, key in ipairs(TRB.Classes.BarTypeRegistry.skyridingBarKeys) do
		defaults[key .. "Dimensions"] = true
		defaults[key .. "Colors"] = true
	end
	return defaults
end

---The pet bars' "use global" toggles, which only a spec with a pet gets.
---@return table<string, boolean>
local function NewSpecPetGlobalDefaults()
	return {
		-- Pet Resource colors stay per spec: pets run on different powers, so one shared fill would miscolor most.
		petPowerDimensions = true,
		petPowerColors = false,
		petHealthDimensions = true,
		petHealthColors = true,
		petCastbarDimensions = true,
		petCastbarColors = true,
		petCastbarOverlays = true,
		petCastbarText = true,
		petCastbarShield = true
	}
end

---The Totems bar's "use global" toggles, which only a spec with totems gets. Colors stay per spec: Shaman elements and
---other classes' summons want different ones.
---@return table<string, boolean>
local function NewSpecTotemGlobalDefaults()
	return {
		totemsDimensions = true,
		totemsColors = false
	}
end

---Loads the default settings structure
---@param classic boolean?
---@return table
function TRB.Functions.Settings:LoadDefaultSettings(classic)
	local settings = {
		-- One-shot per-class manual migration flags; only flavors with a migration history seed any.
		manualUpdateChecks = TRB.Flavor.DefaultManualUpdateChecks ~= nil and TRB.Flavor.DefaultManualUpdateChecks() or {},
		core = {
			dataRefreshRate = 5.0,
			reactionTime = 0.1,
			cooldownManagerGracePeriod = 10.0,
			news = {
				enabled = true,
				lastUpdate = ""
			},
			numberAbbreviation = true,
			-- What a Cooldown Manager fed bar text variable renders when the CDM has no value for it (the
			-- ability is not in a viewer, or its group is hidden): "questionMarks", "zero" or "nothing".
			cdmUnknownDisplay = "nothing",
			minimap = {
				hide = false,
			},
			audio = {
				channel = {
					name = L["AudioChannelMaster"],
					channel = "Master"
				}
			},
			strata = {
				level = "BACKGROUND",
				name = L["StrataBackground"]
			},
			timers = {
				precisionLow = 1,
				precisionHigh = 0,
				precisionThreshold = 5,
				showMinutes = false
			},
			-- User-defined Border Glow appearances, keyed by guid. Color Indicators on any spec point at
			-- these by id, so they live in core rather than per spec.
			glows = {},
			-- Bootstrap drops these when the saved settings hold their own list, so a deleted preset stays deleted.
			visibilityPresets = TRB.Functions.Settings:DefaultVisibilityPresets(),
			visibilityPresetsSeeded = true,
			thresholds = {
				properties = {
					width = 2,
					overlapBorder=true
				},
				icons = TRB.Functions.Settings:DefaultThresholdIconSettings(),
				behavior = TRB.Functions.Settings:DefaultThresholdBehaviorSettings(),
			},
			displayBar = {
				primary = {
					neverShow = false,
					alwaysShow = true,
					conditions = {},
					hideConditions = TRB.Functions.Settings:LoadDefaultBarVisibilityHideConditions(),
					smooth = true,
					activeAlpha = 100,
					inactiveAlpha = 0,
					fadeDuration = 0,
					fadeDelay = 0,
					resourceConditionType = "none",
					resourceConditionOperator = ">=",
					resourceConditionValue = 0
				},
				secondary = {
					neverShow = false,
					alwaysShow = true,
					conditions = {},
					hideConditions = TRB.Functions.Settings:LoadDefaultBarVisibilityHideConditions(),
					smooth = false,
					activeAlpha = 100,
					inactiveAlpha = 0,
					fadeDuration = 0,
					fadeDelay = 0,
					resourceConditionType = "none",
					resourceConditionOperator = ">=",
					resourceConditionValue = 0
				},
				health = {
					neverShow = false,
					alwaysShow = true,
					conditions = {},
					hideConditions = TRB.Functions.Settings:LoadDefaultBarVisibilityHideConditions(),
					smooth = true,
					activeAlpha = 100,
					inactiveAlpha = 0,
					fadeDuration = 0,
					fadeDelay = 0,
					resourceConditionType = "none",
					resourceConditionOperator = ">=",
					resourceConditionValue = 0
				},
				utility = {
					neverShow = true,
					alwaysShow = false,
					conditions = {},
					hideConditions = TRB.Functions.Settings:LoadDefaultBarVisibilityHideConditions(),
					smooth = true,
					activeAlpha = 100,
					inactiveAlpha = 0,
					fadeDuration = 0,
					fadeDelay = 0,
					resourceConditionType = "none",
					resourceConditionOperator = ">=",
					resourceConditionValue = 0
				},
				castbar = TRB.Functions.Settings:DefaultCastbarVisibility(),
			},
			overcap = {
				mode = "relative",
				relative = 0,
				fixed = 100
			},
			bar = TRB.Functions.Settings:DefaultBarDimensions(classic),
			comboPoints = TRB.Functions.Settings:DefaultComboPointsDimensions(classic),
			healthBar = TRB.Functions.Settings:DefaultHealthDimensions(classic),
			bars = {
				castbar = TRB.Functions.Settings:DefaultCastbarBarSettings(classic),
			},
			precision = {
				health = 1,
				secondary = 2,
				resource = 0,
				mana = 1
			},
			colors = {
				text = {
					current = {
						color = "FFC2A3E0",
						enabled = true
					},
					casting = {
						color = "FFFFFFFF",
						enabled = true
					},
					spending = {
						color = "FF555555",
						enabled = true
					},
					passive = {
						color = "FFDF00FF",
						enabled = true
					},
					overThreshold = {
						color = "FF00FF00",
						enabled = false
					},
					overcap = {
						color = "FFFF0000",
						enabled = true
					},
				},
				healthBar = TRB.Functions.Settings:DefaultHealthBarColors(),
				bars = {
					castbar = TRB.Functions.Settings:DefaultCastbarBarColors(),
				},
				threshold = {
					under = {
						color = "FFFFFFFF"
					},
					over = {
						color = "FF00FF00"
					},
					unusable = {
						color = "FFFF0000"
					},
					special = {
						color = "FFFF00FF",
						enabled = true
					},
					outOfRange = {
						color = "FF440000",
						enabled = true,
						show = true
					},
				}
			},
			-- Utility's own textures too, which a class's Utility bar follows until a specialization opts it out.
			textures = TRB.Functions.Settings:DefaultTextures(true, { TRB.Classes.BarTypeRegistry:GetInstance():Get("utility") }),
			displayText={
				default = {
					fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
					fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
					fontJustifyHorizontal = "LEFT",
					fontJustifyHorizontalName = L["PositionLeft"],
					fontSize = 18,
					color = {
						color = "FFFFFFFF"
					},
					fontOutline = "OUTLINE",
					fontShadow = {
						enabled = false,
						color = "FF000000",
						xOffset = 1,
						yOffset = -1,
					},
				},
				barText = TRB.Functions.Settings:LoadDefaultGlobalBarTextSettings(classic),
				migrations = {
					healthBarText = true,
					castBarText = true,
					-- These sets are already in the defaults above (Target and Focus Cast Bars, Other Bars) and
					-- in the Hunter specs' own bar text (Feign Death), so a fresh install must start with them
					-- marked done or PortForwardSettings would add a second copy on the next login.
					targetCastBarText = true,
					focusCastBarText = true,
					otherBarsText = true,
					hunterFeignDeathBarText = true,
					petBarsText = true,
					swingTimersText = true,
					skyridingBarText = true,
					totemBarText = true,
					totemSpecBarText = true
				}
			},
			-- Per-class/spec "use global" toggles; populated from the class/spec registry below.
			global = {
				globalEnable = false
			},
			-- Per-class/spec enable flags; populated from the class/spec registry below.
			enabled = {},
			experimental = {
			},
			editMode = {
				layouts = {}
			}
		},
	}

	-- The class/spec skeleton comes from the flavor registry: settings.core.global[class][spec] carries the
	-- "use global" toggles, settings.core.enabled[class][spec] the enable flags, and settings[class][spec]
	-- the per-spec settings the class options modules fill in.
	for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
		local globalClass, enabledClass, specClass = {}, {}, {}
		for _, specEntry in ipairs(classEntry.specs) do
			globalClass[specEntry.specName] = NewSpecGlobalDefaults()
			if specEntry.descriptor ~= nil and specEntry.descriptor.pet ~= nil then
				for key, value in pairs(NewSpecPetGlobalDefaults()) do
					globalClass[specEntry.specName][key] = value
				end
			end
			if TRB.Classes.BarTypeRegistry:SpecHasTotems(specEntry.classId, specEntry.specId) and TRB.Classes.BarTypeRegistry:HasGlobalTotems() then
				for key, value in pairs(NewSpecTotemGlobalDefaults()) do
					globalClass[specEntry.specName][key] = value
				end
			end
			for key, value in pairs(specEntry.descriptor and specEntry.descriptor.useGlobalDefaults or {}) do
				globalClass[specEntry.specName][key] = value
			end
			enabledClass[specEntry.specName] = true
			specClass[specEntry.specName] = {}
		end
		settings.core.global[classEntry.className] = globalClass
		settings.core.enabled[classEntry.className] = enabledClass
		settings[classEntry.className] = specClass
	end

	-- The player cast bar's core bars, colors, and displayBar are inline above; this adds its textures.
	self:InjectCastbarDefaults(settings.core, nil, nil, classic)

	-- Target/Focus cast bars are all-spec standalone bars; core is the global-defaults source for the
	-- per-spec "Use Global" toggle, so seed its bars/colors/displayBar/textures the same way specs do.
	-- Table:Merge(defaults, saved) then backfills these into existing saved core settings.
	self:InjectTargetCastbarDefaults(settings.core, classic)

	-- Other Bars follow the same rule. Core is the global scope, which excludes the Hunter-only Feign
	-- Death bar -- Hunter specs own that one outright.
	self:InjectOtherBarsDefaults(settings.core, nil, classic)

	-- Pet bars too. Core has no one spec, so it takes every pet bar regardless of scope: it is the source
	-- the pet specs' "Use Global" toggles read from.
	self:InjectPetBarsDefaults(settings.core, nil, nil, classic, true)

	-- The Totems bar too, for the specs with totems to follow, where it has a global scope.
	if TRB.Classes.BarTypeRegistry:HasGlobalTotems() then
		self:InjectTotemBarsDefaults(settings.core, nil, nil, classic, true)
	end

	self:InjectSkyridingDefaults(settings.core, classic)

	return settings
end

---Per-profile port-forward hook. Calls PortForwardSettings against the given
---profile subtable, then brings its audio cues up to the current shape. Use for
---migrating individual profiles in the profiles.list structure, including ones
---that just arrived from an import. The `profile` parameter should be shaped
---like a top-level settings table (i.e. has optional `core` and class/spec
---keys), which is exactly how profiles are stored.
---@param profile table?
function TRB.Functions.Settings:PortForwardProfile(profile)
	if profile == nil then
		return
	end
	self:PortForwardSettings(profile)
	-- CleanupSettings only ever sees the live settings table, so a profile that is not seeded and
	-- normalized here keeps whatever cue shape it was saved or exported with.
	self:SeedAllAudioCues(profile)
	self:NormalizeAllAudioCues(profile)
	-- Same for the indicator order lists: ApplyToRuntime overlays them by index, so a profile whose
	-- list is shorter than the live one would leave a duplicate of the live tail behind.
	self:ReconcileAllSharedIndicators(profile)
end

---The presets a fresh install ships with, built from the defaults the shipped bars use, under fixed guids.
---@return table<string, table>
function TRB.Functions.Settings:DefaultVisibilityPresets()
	local barVisibility = TRB.Functions.BarVisibility
	local presets = {}

	---@param guid string
	---@param name string # The localized name
	---@param profileKey string
	---@param entry table # A default visibility entry to take the values from
	local function Add(guid, name, profileKey, entry)
		local preset = { guid = guid, name = name, profileKey = profileKey }
		barVisibility:CopyPresetFields(entry, preset)
		preset.alwaysShow = preset.alwaysShow == true
		preset.smooth = preset.smooth == true
		preset.activeAlpha = preset.activeAlpha or 100
		preset.inactiveAlpha = preset.inactiveAlpha or 0
		preset.fadeDuration = preset.fadeDuration or 0
		preset.fadeDelay = preset.fadeDelay or 0
		presets[guid] = preset
	end

	---@param alwaysShow boolean
	---@param smooth boolean
	---@return table
	local function Standard(alwaysShow, smooth)
		return {
			alwaysShow = alwaysShow,
			conditions = {},
			hideConditions = self:LoadDefaultBarVisibilityHideConditions(),
			smooth = smooth,
			activeAlpha = 100,
			inactiveAlpha = 0,
			fadeDuration = 0,
			fadeDelay = 0,
		}
	end

	Add("trb-visibility-standard-always", L["VisibilityPresetAlwaysShow"], "standard", Standard(true, true))
	Add("trb-visibility-standard-always-steady", L["VisibilityPresetAlwaysShowNoSmoothing"], "standard", Standard(true, false))
	Add("trb-visibility-standard-conditions", L["VisibilityPresetConditionsOnly"], "standard", Standard(false, true))
	Add("trb-visibility-standard-conditions-steady", L["VisibilityPresetConditionsOnlyNoSmoothing"], "standard", Standard(false, false))
	Add("trb-visibility-castbar", L["VisibilityPresetCastbar"], "castbar", self:DefaultCastbarVisibility())
	Add("trb-visibility-target-castbar", L["VisibilityPresetTargetCastbar"], "targetCastbar", self:DefaultTargetCastbarVisibility())
	Add("trb-visibility-pet-castbar", L["VisibilityPresetPetCastbar"], "petCastbar", self:DefaultPetCastbarVisibility())
	Add("trb-visibility-pet-bars", L["VisibilityPresetPetBars"], "petBar", self:DefaultPetBarVisibility())
	Add("trb-visibility-totems", L["VisibilityPresetTotems"], "totemBar", self:DefaultTotemBarVisibility(true))
	Add("trb-visibility-skyriding", L["VisibilityPresetSkyridingBars"], "skyriding", self:DefaultSkyridingBarVisibility("skyridingCharges"))
	Add("trb-visibility-skyriding-speed", L["VisibilityPresetSkyridingSpeed"], "skyriding", self:DefaultSkyridingBarVisibility("skyridingSpeed"))
	Add("trb-visibility-timers", L["VisibilityPresetMirrorTimers"], "timerBar", self:DefaultOtherBarVisibility("fatigue"))
	Add("trb-visibility-gcd", L["VisibilityPresetGcd"], "timerEnvironment", self:DefaultOtherBarVisibility("gcd"))
	if TRB.Flavor.swingTimers then
		Add("trb-visibility-swing-main-hand", L["VisibilityPresetMainHandSwing"], "mainHandSwing", self:DefaultOtherBarVisibility("mainHandSwing"))
		Add("trb-visibility-swing-off-hand", L["VisibilityPresetOffHandSwing"], "timerEnvironment", self:DefaultOtherBarVisibility("offHandSwing"))
		Add("trb-visibility-swing-ranged", L["VisibilityPresetRangedSwing"], "rangedSwing", self:DefaultOtherBarVisibility("rangedSwing"))
	end
	return presets
end

---Adds the shipped visibility presets to a settings-shaped table's Global Options, once. A table that has been seeded keeps
---exactly the presets it has, so one the user deleted stays deleted.
---@param settings table # The saved variables, one stored profile, or the live settings
function TRB.Functions.Settings:SeedVisibilityPresets(settings)
	local core = settings.core
	if type(core) ~= "table" or core.visibilityPresetsSeeded == true then
		return
	end
	core.visibilityPresets = core.visibilityPresets or {}
	for guid, preset in pairs(self:DefaultVisibilityPresets()) do
		if core.visibilityPresets[guid] == nil then
			core.visibilityPresets[guid] = preset
		end
	end
	core.visibilityPresetsSeeded = true
end

---Points bars whose visibility equals a preset's exactly at it, once per table, so nothing changes on screen.
---@param settings table # The live settings or one stored profile; its Global Options hold the presets to match against
---@param includeCore boolean # Link Global Options' own bars
---@param classFilter boolean|string # true links every class, false none, a class name just that class
local function LinkVisibilityPresets(settings, includeCore, classFilter)
	local core = settings.core
	if type(core) ~= "table" or type(core.visibilityPresets) ~= "table" then
		return
	end
	local barVisibility = TRB.Functions.BarVisibility
	local candidates = {}

	---@param displayBar table?
	---@param isSpec boolean # A preset can match whatever forms a specialization's bar hides in, since those stay with the bar
	local function LinkTable(displayBar, isSpec)
		if type(displayBar) ~= "table" or displayBar.presetAutoLink == true then
			return
		end
		isSpec = isSpec and barVisibility:KeepsFormConditions(displayBar)
		for key, entry in pairs(displayBar) do
			if type(entry) == "table" and entry.presetId == nil then
				local profileKey = barVisibility:GetProfileKeyForBar(key)
				if candidates[profileKey] == nil then
					candidates[profileKey] = {}
					for _, preset in ipairs(barVisibility:GetPresetsOrdered(profileKey, core.visibilityPresets)) do
						local signature = barVisibility:GetPresetSignature(preset, profileKey)
						if candidates[profileKey][signature] == nil then
							candidates[profileKey][signature] = preset
						end
					end
				end
				local preset = candidates[profileKey][barVisibility:GetPresetSignature(entry, profileKey, isSpec)]
				if preset ~= nil then
					entry.presetId = preset.guid
				end
			end
		end
		displayBar.presetAutoLink = true
	end

	if includeCore then
		LinkTable(core.displayBar, false)
	end
	for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
		local classPiece = settings[classEntry.className]
		if type(classPiece) == "table" and (classFilter == true or classFilter == classEntry.className) then
			for _, specEntry in ipairs(classEntry.specs) do
				local piece = classPiece[specEntry.specName]
				if type(piece) == "table" then
					LinkTable(piece.displayBar, true)
				end
			end
		end
	end
end

---Links a stored profile's matching bars to presets. A profile holds every table complete, so all of them are checked.
---@param settings table
function TRB.Functions.Settings:AutoLinkVisibilityPresets(settings)
	LinkVisibilityPresets(settings, true, true)
end

---Links Global Options' matching bars to presets, once the defaults are merged into the live settings.
---@param settings table
function TRB.Functions.Settings:AutoLinkGlobalVisibilityPresets(settings)
	LinkVisibilityPresets(settings, true, false)
end

---Links one class's matching bars to presets, once that class's defaults, including the shared bars injected into every
---specialization, are merged into the live settings.
---@param settings table
---@param className string
function TRB.Functions.Settings:AutoLinkClassVisibilityPresets(settings, className)
	LinkVisibilityPresets(settings, false, className)
end

---Runs the flavor's saved-variable migrations against a settings-shaped table (defaults to the live
---saved variables). Flavors with no migration history leave TRB.Flavor.PortForwardSettings undefined.
---@param settings table?
function TRB.Functions.Settings:PortForwardSettings(settings)
	if TRB.Flavor.PortForwardSettings ~= nil then
		TRB.Flavor.PortForwardSettings(settings)
	end
end

---@param oldSettings table? # The raw saved-variables table to clean
---@return table # A new table containing only recognized top-level keys
function TRB.Functions.Settings:CleanupSettings(oldSettings)
	local newSettings = {}
	if oldSettings ~= nil then
		for k, v in pairs(oldSettings) do
			if k == "manualUpdateChecks" or
				k == "profiles" or
				k == "core" or
				TRB.Data.classRegistry[k] ~= nil
			then
				newSettings[k] = v
			end
		end
	end

	local function NormalizeOverlayFullHeight(settings)
		if type(settings) ~= "table" or type(settings.colors) ~= "table" then
			return
		end

		if type(settings.colors.bar) == "table" and type(settings.colors.bar.casting) == "table" and settings.colors.bar.casting.fullHeight == nil then
			settings.colors.bar.casting.fullHeight = false
		end
		if type(settings.colors.bar) == "table" and type(settings.colors.bar.spending) == "table" and settings.colors.bar.spending.fullHeight == nil then
			settings.colors.bar.spending.fullHeight = false
		end
		if type(settings.colors.comboPoints) == "table" and type(settings.colors.comboPoints.casting) == "table" and settings.colors.comboPoints.casting.fullHeight == nil then
			settings.colors.comboPoints.casting.fullHeight = false
		end
		if type(settings.colors.comboPoints) == "table" and type(settings.colors.comboPoints.spending) == "table" and settings.colors.comboPoints.spending.fullHeight == nil then
			settings.colors.comboPoints.spending.fullHeight = false
		end

		if type(settings.colors.healthBar) == "table" then
			if type(settings.colors.healthBar.absorb) == "table" and settings.colors.healthBar.absorb.fullHeight == nil then
				settings.colors.healthBar.absorb.fullHeight = false
			end
			if type(settings.colors.healthBar.incomingHeal) == "table" and settings.colors.healthBar.incomingHeal.fullHeight == nil then
				settings.colors.healthBar.incomingHeal.fullHeight = false
			end
			if type(settings.colors.healthBar.healAbsorb) == "table" and settings.colors.healthBar.healAbsorb.fullHeight == nil then
				settings.colors.healthBar.healAbsorb.fullHeight = false
			end
		end
	end

	NormalizeOverlayFullHeight(newSettings.core)
	for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
		local className = classEntry.className
		if type(newSettings[className]) == "table" then
			for _, specSettings in pairs(newSettings[className]) do
				NormalizeOverlayFullHeight(specSettings)
			end
		end
	end

	-- Runs last, on the fully merged table, so saved cues, defaults, and any user-added guid cues
	-- are all present and get stamped together. Seeding goes first: it can add cues that then need
	-- the same normalization pass as everything else.
	TRB.Functions.Settings:SeedAllAudioCues(newSettings)
	TRB.Functions.Settings:NormalizeAllAudioCues(newSettings)

	-- The merge above overlays nodeOrder/gradientOrder by index, so a saved list can hide a default
	-- key appended past its end. Reconcile against the defaults.
	TRB.Functions.Settings:ReconcileAllSharedIndicators(newSettings)

	return newSettings
end

---Gets the default primary bar dimensions
---@param classic boolean?
---@return TRB.Classes.Settings.PrimaryBar
function TRB.Functions.Settings:DefaultBarDimensions(classic)
	local width = 300
	local border = 2

	if classic then
		border = 4
		width = 555
	end

	return {
		width = width,
		height = 30,
		xPos = 0,
		yPos = -200,
		border = border,
		fillDirection = "leftRight",
		anchor = {
			barKey = "screen",
			anchorPoint = "CENTER",
			attachPoint = "CENTER",
			xOffset = 0,
			yOffset = -200,
			matchWidth = false,
			matchHeight = false,
		},
	}
end

---Gets the default health bar dimensions
---@param classic boolean?
---@return TRB.Classes.Settings.SecondaryBar
function TRB.Functions.Settings:DefaultHealthDimensions(classic)
	local width = 300
	local height = 20
	local yPos = 0
	local border = 2

	if classic then
		yPos = -4
		width = 555
		height = 13
		border = 1
	end

	return {
		width = width,
		height = height,
		xPos = 0,
		yPos = yPos,
		border = border,
		spacing = 0,
		fillDirection = "leftRight",
		relativeTo = "BOTTOM",
		relativeToName = L["PositionBelowMiddle"],
		fullWidth = true,
		anchor = {
			barKey = "primary",
			anchorPoint = "BOTTOM",
			attachPoint = "TOP",
			xOffset = 0,
			yOffset = yPos,
			matchWidth = true,
			matchHeight = false,
		},
	}
end

---Gets the default secondary (comboPoints) dimensions
---@param classic boolean?
---@return TRB.Classes.Settings.SecondaryBar
function TRB.Functions.Settings:DefaultComboPointsDimensions(classic)
	if classic then
		return {
			width = 25,
			height = 13,
			xPos = 0,
			yPos = 4,
			border = 1,
			spacing = 14,
			collapseBorderWidth = false,
			fillDirection = "leftRight",
			growthDirection = "leftRight",
			relativeTo = "TOP",
			relativeToName = L["PositionAboveMiddle"],
			fullWidth = true,
			anchor = {
				barKey = "primary",
				anchorPoint = "TOP",
				attachPoint = "BOTTOM",
				xOffset = 0,
				yOffset = 4,
				matchWidth = true,
				matchHeight = false,
			},
		}
	end

	return {
		width = 60,
		height = 20,
		xPos = 0,
		yPos = 0,
		border = 2,
		spacing = 0,
		collapseBorderWidth = true,
		fillDirection = "leftRight",
		growthDirection = "leftRight",
		relativeTo ="TOP",
		relativeToName = L["PositionAboveMiddle"],
		fullWidth = true,
		anchor = {
			barKey = "primary",
			anchorPoint = "TOP",
			attachPoint = "BOTTOM",
			xOffset = 0,
			yOffset = 0,
			matchWidth = true,
			matchHeight = false,
		},
	}
end

---Gets the default secondary partial-fill color configuration.
---@param enabled boolean?
---@return table
function TRB.Functions.Settings:DefaultSecondaryPartialFillColor(enabled)
	if enabled == nil then
		enabled = false
	end

	return {
		color = "FFFF4500",
		color2 = "FFFF4500",
		gradientDirection = "disabled",
		enabled = enabled
	}
end

---Gets the default secondary casting overlay color configuration.
---@param enabled boolean?
---@return table
function TRB.Functions.Settings:DefaultSecondaryCastingOverlayColor(enabled)
	if enabled == nil then
		enabled = true
	end

	return {
		color = "FFFFFFFF",
		color2 = "FFFFFFFF",
		gradientDirection = "disabled",
		enabled = enabled,
		fullHeight = false
	}
end

---Gets the default secondary spending overlay color configuration.
---@param enabled boolean?
---@return table
function TRB.Functions.Settings:DefaultSecondarySpendingOverlayColor(enabled)
	if enabled == nil then
		enabled = true
	end

	return {
		color = "FF555555",
		color2 = "FF555555",
		gradientDirection = "disabled",
		enabled = enabled,
		fullHeight = false
	}
end

---Gets the default end cap settings entry for a bar
---@return TRB.Classes.Settings.EndCapColorEntry
function TRB.Functions.Settings:DefaultEndCapColorEntry()
	return {
		color = "FFFFFFFF",
		enabled = false,
		width = 2,
		useBorderColor = false,
		useBorderColorExceptDefault = false
	}
end

--- Gets the default health bar color configuration including border, background, absorb, incoming heal, and step-based thresholds.
---@return table # Health bar color settings with low/medium/high color steps and overlay defaults
function TRB.Functions.Settings:DefaultHealthBarColors()
	return {
		border = { color = "FF008800" },
		background = { color = "66000000" },
		absorb = { color = "CCFFFFB9", enabled = true, mode = "appended", fullHeight = false },
		incomingHeal = { color = "CC80b980", enabled = true, mode = "appended", fullHeight = false },
		healAbsorb = { color = "CCCC4444", enabled = true, mode = "inset", fullHeight = false },
		endCap = self:DefaultEndCapColorEntry(),
		type = "step",
		low = { color = "FFFF0000", threshold = 0.0 },
		medium = { color = "FFFFFF00", threshold = 0.30 },
		high = { color = "FF00FF00", threshold = 0.70 }
	}
end

---Gets the default mana bar dimensions
---@param classic boolean?
---@return TRB.Classes.Settings.SecondaryBar
function TRB.Functions.Settings:DefaultManaBarDimensions(classic)
	if classic then
		return {
			width = 25,
			height = 13,
			xPos = 0,
			yPos = 4,
			border = 1,
			spacing = 0,
			collapseBorderWidth = true,
			fillDirection = "leftRight",
			growthDirection = "leftRight",
			relativeTo = "TOP",
			relativeToName = L["PositionAboveMiddle"],
			fullWidth = true,
			anchor = {
				barKey = "primary",
				anchorPoint = "TOP",
				attachPoint = "BOTTOM",
				xOffset = 0,
				yOffset = 4,
				matchWidth = true,
				matchHeight = false,
			},
		}
	end

	return {
		width = 30,
		height = 20,
		xPos = 0,
		yPos = 0,
		border = 2,
		spacing = 0,
		collapseBorderWidth = true,
		fillDirection = "leftRight",
		growthDirection = "leftRight",
		relativeTo = "TOP",
		relativeToName = L["PositionAboveMiddle"],
		fullWidth = true,
		anchor = {
			barKey = "primary",
			anchorPoint = "TOP",
			attachPoint = "BOTTOM",
			xOffset = 0,
			yOffset = 0,
			matchWidth = true,
			matchHeight = false,
		},
	}
end

---Gets the default mana bar colors
---@return TRB.Classes.Settings.GenericBarColorsBase
function TRB.Functions.Settings:DefaultManaBarColors()
	return {
		bar = { color = "FF0000FF", color2 = "FF0000FF", gradientDirection = "disabled" },
		border = { color = "FF0000AA" },
		background = { color = "66000000" },
		endCap = self:DefaultEndCapColorEntry()
	}
end

--[[
	Custom Bar Default Settings
	These functions provide defaults for bars stored under settings.bars.<key>,
	settings.colors.bars.<key>, and settings.textures.bars.<key>.
]]

---Gets the default dimensions for a custom bar (single node, fullWidth)
---@param classic boolean?
---@return TRB.Classes.Settings.SecondaryBar
function TRB.Functions.Settings:DefaultCustomBarDimensions(classic)
	if classic then
		return {
			width = 555,
			height = 13,
			xPos = 0,
			yPos = 4,
			border = 1,
			spacing = 0,
			collapseBorderWidth = true,
			fillDirection = "leftRight",
			growthDirection = "leftRight",
			relativeTo = "TOP",
			relativeToName = L["PositionAboveMiddle"],
			fullWidth = true,
			anchor = {
				barKey = "primary",
				anchorPoint = "TOP",
				attachPoint = "BOTTOM",
				xOffset = 0,
				yOffset = 4,
				matchWidth = true,
				matchHeight = false,
			},
		}
	end

	return {
		width = 300,
		height = 20,
		xPos = 0,
		yPos = 0,
		border = 2,
		spacing = 0,
		collapseBorderWidth = true,
		fillDirection = "leftRight",
		growthDirection = "leftRight",
		relativeTo = "TOP",
		relativeToName = L["PositionAboveMiddle"],
		fullWidth = true,
		anchor = {
			barKey = "primary",
			anchorPoint = "TOP",
			attachPoint = "BOTTOM",
			xOffset = 0,
			yOffset = 0,
			matchWidth = true,
			matchHeight = false,
		},
	}
end

---Gets the default colors for a simple custom bar (no thresholds)
---@param barColor string? # ARGB hex color for bar (default: blue)
---@param borderColor string? # ARGB hex color for border (default: dark blue)
---@param backgroundColor string? # ARGB hex color for background (default: transparent black)
---@return table
function TRB.Functions.Settings:DefaultCustomBarColors(barColor, borderColor, backgroundColor)
	return {
		bar = { color = barColor or "FF0000FF", color2 = barColor or "FF0000FF", gradientDirection = "disabled" },
		border = { color = borderColor or "FF0000AA" },
		background = { color = backgroundColor or "66000000" },
		endCap = self:DefaultEndCapColorEntry()
	}
end

---Gets the default colors for a threshold-based custom bar (like Stagger or Health)
---@param lowColor string? # ARGB hex color for low state
---@param mediumColor string? # ARGB hex color for medium state
---@param highColor string? # ARGB hex color for high state
---@param mediumThreshold number? # Threshold for medium state (0-1)
---@param highThreshold number? # Threshold for high state (0-1)
---@param colorType string? # "step", "linear", or "none"
---@return table
function TRB.Functions.Settings:DefaultCustomBarThresholdColors(lowColor, mediumColor, highColor, mediumThreshold, highThreshold, colorType)
	return {
		border = { color = "FF000066" },
		background = { color = "66000000" },
		type = colorType or "step",
		low = { color = lowColor or "FF00FF00", color2 = lowColor or "FF00FF00", gradientDirection = "disabled", threshold = 0.0 },
		medium = { color = mediumColor or "FFFFFF00", color2 = mediumColor or "FFFFFF00", gradientDirection = "disabled", threshold = mediumThreshold or 0.30 },
		high = { color = highColor or "FFFF0000", color2 = highColor or "FFFF0000", gradientDirection = "disabled", threshold = highThreshold or 0.70 }
	}
end

---Gets the default textures for a custom bar (nested structure)
---@return table
function TRB.Functions.Settings:DefaultCustomBarTextures()
	return {
		bar = "Interface\\Addons\\TwintopInsanityBar\\StatusBars\\smoother.tga",
		barName = L["LSMStatusBarSmoother"],
		border = "Interface\\Buttons\\WHITE8X8",
		borderName = "1 Pixel",
		background = "Interface\\Tooltips\\UI-Tooltip-Background",
		backgroundName = "Blizzard Tooltip"
	}
end

---Default visibility for a bar the user added on the Custom Bars tab: shown while its timer runs or its count isn't 0.
---@return trbBarVisibilitySetting
function TRB.Functions.Settings:DefaultUserBarVisibility()
	return {
		neverShow = false,
		alwaysShow = false,
		conditions = { whenActive = true },
		hideConditions = self:LoadDefaultBarVisibilityHideConditions(),
		activeAlpha = 100,
		inactiveAlpha = 0,
		fadeDuration = 0,
		fadeDelay = 0,
		resourceConditionType = "none",
		resourceConditionOperator = ">=",
		resourceConditionValue = 0
	}
end

---Gets default Castbar bar dimensions (single node, full width; wider/taller default than a generic bar)
---@param classic boolean?
---@return TRB.Classes.Settings.SecondaryBar
function TRB.Functions.Settings:DefaultCastbarBarDimensions(classic)
	local dims = self:DefaultCustomBarDimensions(classic)
	-- Castbars sit below the health bar by default so they never overlap the primary resource bar.
	dims.relativeTo = "BOTTOM"
	dims.relativeToName = L["PositionBelowMiddle"]
	dims.anchor.barKey = "health"
	dims.anchor.anchorPoint = "BOTTOM"
	dims.anchor.attachPoint = "TOP"
	return dims
end

---Gets the default Castbar visibility entry (displayBar.castbar). Uses castbar-specific show conditions
---(casting/channeling/empowered) instead of the standard environment conditions; alwaysShow keeps the
---empty bar frame on screen while idle, neverShow fully disables castbar processing.
---@return trbBarVisibilitySetting
function TRB.Functions.Settings:DefaultCastbarVisibility()
	return {
		neverShow = false,
		alwaysShow = false,
		conditions = {
			casting = true,
			channeling = true,
			empowered = true
		},
		hideConditions = {
			inVehicle = false
		},
		activeAlpha = 100,
		inactiveAlpha = 0,
		fadeDuration = 0.5,
		fadeDelay = 0,
		resourceConditionType = "none",
		resourceConditionOperator = ">=",
		resourceConditionValue = 0
	}
end

---Gets the default Castbar bar settings (dimensions + behavior flags). Built-in tick profiles are NOT
---stored here -- they are static code data resolved at render time by TRB.Functions.Castbar:GetTickProfile.
---tickProfiles stays an empty table, reserved for future user-authored per-spell overrides.
---@param classic boolean?
---@param className string? # Accepted for signature compatibility; no longer used (tick profiles are code data)
---@param specName string? # Accepted for signature compatibility; no longer used (tick profiles are code data)
---@return TRB.Classes.Settings.CastbarBar
function TRB.Functions.Settings:DefaultCastbarBarSettings(classic, className, specName)
	local settings = self:DefaultCastbarBarDimensions(classic) --[[@as TRB.Classes.Settings.CastbarBar]]
	settings.showTicks = true
	settings.tickWidth = 1
	settings.tickLatencyWidth = true
	settings.showLatency = true
	settings.showPushback = true
	settings.showEmpowerStages = true
	settings.empowerSegmentedFill = false
	settings.castTimePrecision = 1
	settings.durationPrecision = 1
	settings.latencyPrecision = 1
	settings.disableBlizzardCastbar = true
	settings.mergeTradeskill = true
	settings.targetClassColor = false
	settings.targetClassColorPvpOnly = false
	settings.targetClassColorFriendly = false
	settings.tickProfiles = {}
	settings.icon = self:DefaultBarIconSettings()
	settings.uninterruptibleShield = self:DefaultCastbarShieldSettings()
	settings.height = 30
	return settings
end

---Gets the default side ability icon settings for a bar. Generic: any bar type that renders a side icon
---uses this same block, so the layout and options code stays bar-agnostic. The border is not configured
---here -- it follows the bar's own border thickness and color.
---@return TRB.Classes.Settings.BarIcon
function TRB.Functions.Settings:DefaultBarIconSettings()
	return {
		enabled = true,
		side = "left",
		spacing = 2,
		collapseBorderWidth = false,
		zoom = 10,
		showTooltip = false
	}
end

---Gets the default uninterruptible shield settings for a cast bar. Its own bar-level block (a sibling of
---`icon`, not nested inside it) so it is globally toggleable as its own section and shows independent of the
---icon. Defaults: drawn behind the target at 175% (peeking out), fully opaque, centered, untinted.
---@return TRB.Classes.Settings.CastBarIconShield
function TRB.Functions.Settings:DefaultCastbarShieldSettings()
	return {
		mode = "behind",
		target = "icon",
		sizePercent = 175,
		opacity = 100,
		anchor = "CENTER",
		colorSource = "default",
		customColor = "FFFFFFFF"
	}
end

---Gets the default Castbar colors. `bar` is the standard-cast fill; `channel` and `uninterruptible`
---recolor the fill per state, and `uninterruptibleBorder` recolors the border for that same state, so an
---uninterruptible cast still reads as one when an indicator has claimed the fill (and vice versa).
---Overlay colors (latency/pushback) and tick lines are separate. Empower fill uses absolute per-level
---colors: `base` while charging toward Level I, then `level1`..`level4` as each empower level is reached
---(mapped from GetCurrentEmpowerStage at render time; game max is 4).
---@return table
function TRB.Functions.Settings:DefaultCastbarBarColors()
	return {
		bar = { color = "FFFFCC00", color2 = "FFFFCC00", gradientDirection = "disabled" },
		channel = { color = "FF00CCFF", color2 = "FF00CCFF", gradientDirection = "disabled" },
		uninterruptible = { color = "ff555555", color2 = "ff555555", gradientDirection = "disabled" },
		uninterruptibleBorder = { color = "FF222222" },
		border = { color = "FF000000" },
		background = { color = "66000000" },
		useClassColor = false,
		latency = { color = "80FF0000", enabled = true },
		pushback = { color = "80FF00FF", enabled = true },
		tick = { color = "FFFFFFFF", enabled = true },
		endCap = self:DefaultEndCapColorEntry(),
		empowerStages = {
			useClassColor = false,
			base = { color = "FFC8B0FF" },
			level1 = { color = "FFFFCC00" },
			level2 = { color = "FFFFAA00" },
			level3 = { color = "FFFF6600" },
			level4 = { color = "FFFF3000" }
		}
	}
end

---Central injector: adds castbar defaults (bars/colors/textures/displayBar) to a spec's default settings
---table so the standard defaults->saved Table:Merge carries them into every spec of every class. Idempotent.
---@param specDefaults table # A single spec's default settings table (from a class's LoadDefaultSettings)
---@param className string? # Lowercase class name, for the per-spec tick profile lookup
---@param specName string? # Lowercase spec name, for the per-spec tick profile lookup
---@param classic boolean?
function TRB.Functions.Settings:InjectCastbarDefaults(specDefaults, className, specName, classic)
	if type(specDefaults) ~= "table" then
		return
	end

	-- Dimensions + behavior under bars.castbar
	specDefaults.bars = specDefaults.bars or {}
	if specDefaults.bars.castbar == nil then
		specDefaults.bars.castbar = self:DefaultCastbarBarSettings(classic, className, specName)
	end

	-- Colors under colors.bars.castbar
	specDefaults.colors = specDefaults.colors or {}
	specDefaults.colors.bars = specDefaults.colors.bars or {}
	if specDefaults.colors.bars.castbar == nil then
		specDefaults.colors.bars.castbar = self:DefaultCastbarBarColors()
	end

	-- Visibility under displayBar.castbar (BarVisibility-style entry with castbar-specific conditions)
	specDefaults.displayBar = specDefaults.displayBar or {}
	if specDefaults.displayBar.castbar == nil then
		specDefaults.displayBar.castbar = self:DefaultCastbarVisibility()
	end

	-- Flat texture keys castbarBar / castbarBorder / castbarBackground
	specDefaults.textures = specDefaults.textures or {}
	if specDefaults.textures.castbarBar == nil then
		local tex = self:DefaultCustomBarTextures()
		specDefaults.textures.castbarBar = tex.bar
		specDefaults.textures.castbarBarName = tex.barName
		specDefaults.textures.castbarBorder = tex.border
		specDefaults.textures.castbarBorderName = tex.borderName
		specDefaults.textures.castbarBackground = tex.background
		specDefaults.textures.castbarBackgroundName = tex.backgroundName
	end
end

---Gets default Target/Focus Cast Bar dimensions: a standalone bar anchored to the SCREEN (its own
---EditMode root), NOT part of the main anchor stack. Fixed width, center-upper by default.
---@param classic boolean?
---@return table
function TRB.Functions.Settings:DefaultTargetCastbarBarDimensions(classic)
	local dims = self:DefaultCustomBarDimensions(classic)
	dims.fullWidth = false
	dims.width = 300
	dims.relativeTo = "SCREEN"
	dims.relativeToName = L["PositionScreen"]
	dims.anchor.barKey = "screen"
	dims.anchor.anchorPoint = "CENTER"
	dims.anchor.attachPoint = "CENTER"
	dims.anchor.xOffset = 0
	dims.anchor.yOffset = 0
	dims.anchor.matchWidth = false
	dims.anchor.matchHeight = false
	return dims
end

---Gets the default Target/Focus Cast Bar behavior settings (dimensions + flags). Secret-safe render, so
---no tick/latency/pushback/empower overlay flags -- only the elements the secret-safe path supports.
---@param classic boolean?
---@param unitKey string? # "targetCastbar" or "focusCastbar"; Target ships larger and above center
---@return table
function TRB.Functions.Settings:DefaultTargetCastbarBarSettings(classic, unitKey)
	local settings = self:DefaultTargetCastbarBarDimensions(classic)
	settings.height = 24
	settings.castTimePrecision = 1
	settings.durationPrecision = 1
	settings.interruptColor = true
	settings.interruptHostileOnly = true
	settings.showEmpowerStages = true
	settings.empowerStageLineWidth = 1
	settings.classColor = false
	settings.classColorPvpOnly = false
	settings.classColorFriendly = false
	settings.icon = self:DefaultBarIconSettings()
	settings.uninterruptibleShield = self:DefaultCastbarShieldSettings()

	if unitKey == "targetCastbar" then
		settings.width = 500
		settings.height = 40
		settings.anchor.yOffset = 300
	end

	return settings
end

---Gets the default bar text entries for a Target/Focus Cast Bar: spell name (left) and remaining time
---(right), anchored to the given bar frame. Mirrors LoadDefaultCastBarTextSettings. Timing is secret, so
---the display value can't be compared with {$var>0}; instead the variables resolve to a boolean ("is the
---unit casting?") in logic context (see IsValidVariableBase), so a bare {$var}[...] conditional gates it.
---@param relativeToFrame string # "TargetCastBar" or "FocusCastBar"
---@param relativeToFrameName string # Localized display name for the anchor frame
---@param spellNameVar string # e.g. "$targetCastingSpellName"
---@param remainingVar string # e.g. "$targetCastTimeRemaining"
---@param castTimeVar string # e.g. "$targetCastTime"
---@param leftFontSize number # Font size for the left (spell name) entry
---@param rightFontSize number # Font size for the right (remaining / cast time) entry
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultTargetFocusCastBarTextSettings(relativeToFrame, relativeToFrameName, spellNameVar, remainingVar, castTimeVar, leftFontSize, rightFontSize)
	return {
		{
			useDefaultFontColor = true,
			useDefaultFontFace = true,
			useDefaultFontSize = false,
			useDefaultFontOutline = true,
			useDefaultFontShadow = true,
			enabled = true,
			name = L["PositionLeft"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = true,
			maxWidthPercent = 75,
			text = "{" .. spellNameVar .. "}[" .. spellNameVar .. "]",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "LEFT",
			fontJustifyHorizontalName = L["PositionLeft"],
			fontSize = leftFontSize,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = 6,
				yPos = 0,
				relativeTo = "LEFT",
				relativeToName = L["PositionLeft"],
				relativeToFrame = relativeToFrame,
				relativeToFrameName = relativeToFrameName
			}
		},
		{
			useDefaultFontColor = true,
			useDefaultFontFace = true,
			useDefaultFontSize = false,
			useDefaultFontOutline = true,
			useDefaultFontShadow = true,
			enabled = true,
			name = L["PositionRight"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			text = "{" .. remainingVar .. "}[" .. remainingVar .. " / " .. castTimeVar .. "]",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "RIGHT",
			fontJustifyHorizontalName = L["PositionRight"],
			fontSize = rightFontSize,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = -2,
				yPos = 0,
				relativeTo = "RIGHT",
				relativeToName = L["PositionRight"],
				relativeToFrame = relativeToFrame,
				relativeToFrameName = relativeToFrameName
			}
		}
	}
end

---Default Target Cast Bar text; the fresh-install defaults and the targetCastBarText migration share it.
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultTargetCastBarTextSettings()
	return self:LoadDefaultTargetFocusCastBarTextSettings("TargetCastBar", L["ResourceTargetCastbar"], "$targetCastingSpellName", "$targetCastTimeRemaining", "$targetCastTime", 20, 20)
end

---Default Focus Cast Bar text; the fresh-install defaults and the focusCastBarText migration share it.
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultFocusCastBarTextSettings()
	return self:LoadDefaultTargetFocusCastBarTextSettings("FocusCastBar", L["ResourceFocusCastbar"], "$focusCastingSpellName", "$focusCastTimeRemaining", "$focusCastTime", 14, 12)
end

---Gets the default bar text entry for one of the Other Bars: its remaining time, sitting on the bar
---itself. One entry per bar -- these show a single number, unlike the cast bars' name/timing pair. The
---remaining value is display-only (the GCD's is secret), so the text is gated by a bare {$var} check,
---which resolves to "is this timer running?" in logic context, rather than by a comparison.
---@param relativeToFrame string # "GcdBar", "FatigueBar", "BreathBar" or "FeignDeathBar"
---@param relativeToFrameName string # Localized display name for the anchor frame, also the entry's name
---@param remainingVar string # e.g. "$fatigueDurationRemaining"
---@param anchorPoint string # "CENTER" or "RIGHT"
---@param fontSize number
---@param enabled boolean? # Whether the entry is enabled by default (default: true)
---@return TRB.Classes.Settings.DisplayTextEntry
function TRB.Functions.Settings:LoadDefaultOtherBarTextSettings(relativeToFrame, relativeToFrameName, remainingVar, anchorPoint, fontSize, enabled)
	local anchorName = L["PositionCenter"]
	local xPos = 0
	if anchorPoint == "RIGHT" then
		anchorName = L["PositionRight"]
		xPos = -2
	end

	return {
		useDefaultFontColor = true,
		useDefaultFontFace = true,
		useDefaultFontSize = false,
		useDefaultFontOutline = true,
		useDefaultFontShadow = true,
		enabled = enabled ~= false,
		name = relativeToFrameName,
		guid = TRB.Functions.String:Guid(),
		constrainToParent = false,
		maxWidthPercent = 100,
		text = "{" .. remainingVar .. "}[" .. remainingVar .. "]",
		fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
		fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
		fontJustifyHorizontal = anchorPoint,
		fontJustifyHorizontalName = anchorName,
		fontSize = fontSize,
		fontOutline = "OUTLINE",
		fontOutlineName = L["FontOutlineOutline"],
		fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
		color = { color = "FFFFFFFF" },
		position = {
			xPos = xPos,
			yPos = 0,
			relativeTo = anchorPoint,
			relativeToName = anchorName,
			relativeToFrame = relativeToFrame,
			relativeToFrameName = relativeToFrameName
		}
	}
end

---Default Pet bar text: the pet's name and resource on Pet Resource, its health percent on Pet Health.
---Seeded into the global list, so one edit covers every pet spec.
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultPetBarTextSettings()
	local entries = {}

	local name = self:LoadDefaultOtherBarTextSettings("PetPowerBar", L["ResourcePetPower"], "$petName", "CENTER", 12)
	name.name = L["ResourcePetName"]
	name.text = "{$petName}[$petName]"
	name.fontJustifyHorizontal = "LEFT"
	name.fontJustifyHorizontalName = L["PositionLeft"]
	name.position.relativeTo = "LEFT"
	name.position.relativeToName = L["PositionLeft"]
	name.position.xPos = 2
	entries[#entries + 1] = name

	local power = self:LoadDefaultOtherBarTextSettings("PetPowerBar", L["ResourcePetPower"], "$petResource", "RIGHT", 12)
	power.text = "{$petResource}[$petResource]"
	entries[#entries + 1] = power

	local health = self:LoadDefaultOtherBarTextSettings("PetHealthBar", L["ResourcePetHealth"], "$petHealthPercent", "CENTER", 10)
	health.text = "{$petHealthPercent}[$petHealthPercent%]"
	entries[#entries + 1] = health

	return entries
end

---Default Pet Cast Bar text, kept apart because cast bar text carries its own font defaults.
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultPetCastBarTextSettings()
	return self:LoadDefaultTargetFocusCastBarTextSettings("PetCastBar", L["ResourcePetCastbar"], "$petCastSpellName", "$petCastTimeRemaining", "$petCastTime", 12, 10)
end

---Adds default bar text that came after a specialization's list was saved. Flagged so deleted entries stay deleted; the
---scan skips a text that its frame already has.
---@param displayText TRB.Classes.Settings.DisplayText
---@param flag string # The displayText.migrations key that marks it as added
---@param loadEntries fun(): TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:SeedBarText(displayText, flag, loadEntries)
	displayText.migrations = displayText.migrations or {}
	if not displayText.migrations[flag] then
		local shown = {}
		for _, entry in ipairs(displayText.barText) do
			if entry.position ~= nil then
				shown[tostring(entry.position.relativeToFrame) .. tostring(entry.text)] = true
			end
		end
		for _, entry in ipairs(loadEntries()) do
			if not shown[entry.position.relativeToFrame .. entry.text] then
				table.insert(displayText.barText, entry)
			end
		end
	end
	displayText.migrations[flag] = true
end

---Seeds the Pet bars' default text into saved global bar text, from each flavor's PortForwardSettings.
---Flagged so deleted entries stay deleted; the scan skips any pet frame that already has text.
---@param core table? # The saved core settings
function TRB.Functions.Settings:SeedPetBarsText(core)
	local displayText = core ~= nil and core.displayText or nil
	if displayText == nil or type(displayText.barText) ~= "table" then
		return
	end
	displayText.migrations = displayText.migrations or {}
	if not displayText.migrations.petBarsText then
		local anchoredFrames = {}
		for _, entry in ipairs(displayText.barText) do
			if entry.position ~= nil and entry.position.relativeToFrame ~= nil then
				anchoredFrames[entry.position.relativeToFrame] = true
			end
		end
		for _, entries in ipairs({ self:LoadDefaultPetBarTextSettings(), self:LoadDefaultPetCastBarTextSettings() }) do
			for _, entry in ipairs(entries) do
				if not anchoredFrames[entry.position.relativeToFrame] then
					table.insert(displayText.barText, entry)
				end
			end
		end
	end
	displayText.migrations.petBarsText = true
end

---Default swing timer bar text: each bar's hand on its left and time to the next swing on its right. Empty
---without swing bars.
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultSwingTimerBarTextSettings()
	local handLabels = { mainHandSwing = L["SwingTimerLabelMainHand"], offHandSwing = L["SwingTimerLabelOffHand"], rangedSwing = L["SwingTimerLabelRanged"] }
	-- The label renders through a variable, so a shared profile reads in the viewer's client language.
	local handVariables = { mainHandSwing = "$mainHandLocale", offHandSwing = "$offHandLocale", rangedSwing = "$rangedLocale" }
	local entries = {}
	for _, key in ipairs(TRB.Classes.BarTypeRegistry.swingBarKeys) do
		local definition = TRB.Classes.BarTypeRegistry:GetInstance():Get(key)
		local frameKey = key:gsub("^%l", string.upper) .. "Bar"

		local label = self:LoadDefaultOtherBarTextSettings(frameKey, definition.displayName, "", "CENTER", 13)
		label.name = handLabels[key]
		label.text = handVariables[key]
		label.fontJustifyHorizontal = "LEFT"
		label.fontJustifyHorizontalName = L["PositionLeft"]
		label.position.relativeTo = "LEFT"
		label.position.relativeToName = L["PositionLeft"]
		label.position.xPos = 2
		entries[#entries + 1] = label

		entries[#entries + 1] = self:LoadDefaultOtherBarTextSettings(frameKey, definition.displayName, "$" .. key .. "DurationRemaining", "RIGHT", 13)
	end
	return entries
end

---Seeds the swing timer bars' default text into saved global bar text, from the flavor's PortForwardSettings.
---Flagged so deleted entries stay deleted; the scan skips any swing frame that already has text.
---@param core table? # The saved core settings
function TRB.Functions.Settings:SeedSwingTimersText(core)
	local displayText = core ~= nil and core.displayText or nil
	if displayText == nil or type(displayText.barText) ~= "table" then
		return
	end
	displayText.migrations = displayText.migrations or {}
	if not displayText.migrations.swingTimersText then
		local anchoredFrames = {}
		for _, entry in ipairs(displayText.barText) do
			if entry.position ~= nil and entry.position.relativeToFrame ~= nil then
				anchoredFrames[entry.position.relativeToFrame] = true
			end
		end
		for _, entry in ipairs(self:LoadDefaultSwingTimerBarTextSettings()) do
			if not anchoredFrames[entry.position.relativeToFrame] then
				table.insert(displayText.barText, entry)
			end
		end
	end
	displayText.migrations.swingTimersText = true
end

---Default Skyriding bar text: the speed on the Speed bar, each charge bar's refill time on its refilling charge,
---and Whirling Surge's cooldown. Empty without Skyriding bars.
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultSkyridingBarTextSettings()
	local entries = {}
	if TRB.Flavor.skyriding == nil then
		return entries
	end

	local speed = self:LoadDefaultOtherBarTextSettings("SkyridingSpeedBar", L["ResourceSkyridingSpeed"], "$skyridingSpeed", "CENTER", 13)
	speed.text = "{$skyridingSpeed}[$skyridingSpeed%]"
	entries[#entries + 1] = speed

	local chargesRecharge = self:LoadDefaultOtherBarTextSettings("SkyridingChargesRecharging", L["SkyridingChargesRecharging"], "$skyridingChargeTime", "CENTER", 11)
	chargesRecharge.name = L["ResourceSkyridingCharges"]
	entries[#entries + 1] = chargesRecharge

	entries[#entries + 1] = self:LoadDefaultOtherBarTextSettings("WhirlingSurgeBar", L["ResourceWhirlingSurge"], "$whirlingSurgeTime", "CENTER", 10)

	local secondWindRecharge = self:LoadDefaultOtherBarTextSettings("SecondWindRecharging", L["SecondWindRecharging"], "$secondWindTime", "CENTER", 10)
	secondWindRecharge.name = L["ResourceSecondWind"]
	entries[#entries + 1] = secondWindRecharge
	return entries
end

---Seeds the Skyriding bars' default text into saved global bar text, from the flavor's PortForwardSettings.
---Flagged so deleted entries stay deleted; the scan skips any Skyriding frame that already has text.
---@param core table? # The saved core settings
function TRB.Functions.Settings:SeedSkyridingBarsText(core)
	local displayText = core ~= nil and core.displayText or nil
	if displayText == nil or type(displayText.barText) ~= "table" then
		return
	end
	displayText.migrations = displayText.migrations or {}
	if not displayText.migrations.skyridingBarText then
		local anchoredFrames = {}
		for _, entry in ipairs(displayText.barText) do
			if entry.position ~= nil and entry.position.relativeToFrame ~= nil then
				anchoredFrames[entry.position.relativeToFrame] = true
			end
		end
		for _, entry in ipairs(self:LoadDefaultSkyridingBarTextSettings()) do
			if not anchoredFrames[entry.position.relativeToFrame] then
				table.insert(displayText.barText, entry)
			end
		end
	end
	displayText.migrations.skyridingBarText = true
end

---Default Totems bar text: each slot's totem name on the left of its node and its time left on the right. The name
---gives way to the time on a narrow node.
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultTotemBarTextSettings()
	local entries = {}
	for slot = 1, TRB.Functions.Totems:GetSlotCount() do
		local vars = TRB.Functions.BarText:GetTotemSlotVariables(slot)
		if vars ~= nil then
			local frameKey = "TotemSlot" .. slot
			local label = TRB.Functions.BarText:GetTotemSlotAnchorLabel(slot)
			local nameVar = vars.names[1]

			local name = self:LoadDefaultOtherBarTextSettings(frameKey, label, nameVar, "CENTER", 10)
			name.name = string.format(L["BarTextEntryTotemName"], label)
			name.text = "{" .. nameVar .. "}[" .. nameVar .. "]"
			name.constrainToParent = true
			name.maxWidthPercent = 60
			name.fontJustifyHorizontal = "LEFT"
			name.fontJustifyHorizontalName = L["PositionLeft"]
			name.position.relativeTo = "LEFT"
			name.position.relativeToName = L["PositionLeft"]
			name.position.xPos = 2
			entries[#entries + 1] = name

			local time = self:LoadDefaultOtherBarTextSettings(frameKey, label, vars.times[1], "RIGHT", 10)
			time.name = string.format(L["BarTextEntryTotemTime"], label)
			entries[#entries + 1] = time
		end
	end
	return entries
end

---Adds the Totems bar's default text to a bar text list, skipping any totem slot that already has text.
---@param barText TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:AppendTotemBarText(barText)
	local anchoredFrames = {}
	for _, entry in ipairs(barText) do
		if entry.position ~= nil and entry.position.relativeToFrame ~= nil then
			anchoredFrames[entry.position.relativeToFrame] = true
		end
	end
	for _, entry in ipairs(self:LoadDefaultTotemBarTextSettings()) do
		if not anchoredFrames[entry.position.relativeToFrame] then
			table.insert(barText, entry)
		end
	end
end

---Seeds the Totems bar's default text, from each flavor's PortForwardSettings: into the global list, or without a
---global scope into each spec with the bar. Flagged so deleted entries stay deleted.
---@param settings table # Shaped like the saved variables
function TRB.Functions.Settings:SeedTotemBarsText(settings)
	local displayText = settings.core ~= nil and settings.core.displayText or nil
	if displayText == nil or type(displayText.barText) ~= "table" then
		return
	end
	displayText.migrations = displayText.migrations or {}
	local migrations = displayText.migrations
	if TRB.Classes.BarTypeRegistry:HasGlobalTotems() then
		if not migrations.totemBarText then
			self:AppendTotemBarText(displayText.barText)
		end
		migrations.totemBarText = true
		return
	end

	if not migrations.totemSpecBarText then
		-- Unreleased test builds seeded the global list here, where the specs would draw it twice.
		for i = #displayText.barText, 1, -1 do
			local position = displayText.barText[i].position
			if position ~= nil and TRB.Functions.BarText:GetAnchorBarKey(position.relativeToFrame) == "totems" then
				table.remove(displayText.barText, i)
			end
		end
		for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
			local classSettings = settings[classEntry.className]
			for _, specEntry in ipairs(classEntry.specs) do
				local spec = type(classSettings) == "table" and classSettings[specEntry.specName] or nil
				if TRB.Classes.BarTypeRegistry:SpecHasTotems(specEntry.classId, specEntry.specId)
					and type(spec) == "table" and spec.displayText ~= nil and type(spec.displayText.barText) == "table" then
					self:AppendTotemBarText(spec.displayText.barText)
				end
			end
		end
	end
	migrations.totemBarText = true
	migrations.totemSpecBarText = true
end

---Moves a built-in Totems bar still at the old default spot on the main bar onto the bar its spec now puts it on
---(descriptor totems.anchorBarKey), once per spec; a bar the user placed anywhere else stays put.
---@param settings table # A saved-variables shaped table
function TRB.Functions.Settings:MigrateTotemBarAnchors(settings)
	local oldAnchors = { self:DefaultCustomBarDimensions(false).anchor, self:DefaultCustomBarDimensions(true).anchor }
	for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
		local classSettings = settings[classEntry.className]
		for _, specEntry in ipairs(classEntry.specs) do
			local spec = type(classSettings) == "table" and classSettings[specEntry.specName] or nil
			local totemInfo = TRB.Classes.BarTypeRegistry:GetTotemSpecInfo(specEntry.classId, specEntry.specId)
			local displayText = type(spec) == "table" and spec.displayText or nil
			if totemInfo ~= nil and totemInfo.builtIn and totemInfo.anchorBarKey ~= nil and type(displayText) == "table" then
				displayText.migrations = displayText.migrations or {}
				if not displayText.migrations.totemBarAnchor then
					local bars = (spec --[[@as table]]).bars
					for _, key in ipairs(TRB.Classes.BarTypeRegistry:GetTotemBarKeys(specEntry.classId, specEntry.specId)) do
						local bar = type(bars) == "table" and bars[key] or nil
						local anchor = type(bar) == "table" and bar.anchor or nil
						if type(anchor) == "table" then
							for _, old in ipairs(oldAnchors) do
								if anchor.barKey == old.barKey and anchor.anchorPoint == old.anchorPoint and anchor.attachPoint == old.attachPoint
									and anchor.xOffset == old.xOffset and anchor.yOffset == old.yOffset then
									anchor.barKey = totemInfo.anchorBarKey
									break
								end
							end
						end
					end
					displayText.migrations.totemBarAnchor = true
				end
			end
		end
	end
end

---Gets the default Target/Focus Cast Bar colors. `bar` is the standard-cast fill, `channel` recolors a
---channel, `empower` recolors an empowered cast (differentiated by event), `uninterruptible` /
---`uninterruptibleBorder` recolor the fill / border when a hostile cast can't be interrupted (via the
---native secret-boolean evaluator), and `empowerStageLine` colors the empower stage boundary lines.
---@return table
function TRB.Functions.Settings:DefaultTargetCastbarBarColors()
	return {
		bar = { color = "FFFFCC00", color2 = "FFFFCC00", gradientDirection = "disabled" },
		channel = { color = "FF00CCFF", color2 = "FF00CCFF", gradientDirection = "disabled" },
		empower = { color = "FFFF8000", color2 = "FFFF8000", gradientDirection = "disabled" },
		uninterruptible = { color = "ff555555", color2 = "ff555555", gradientDirection = "disabled" },
		uninterruptibleBorder = { color = "FF222222" },
		empowerStageLine = { color = "FFFFFFFF" },
		border = { color = "FF000000" },
		background = { color = "66000000" },
		endCap = self:DefaultEndCapColorEntry()
	}
end

---Gets the default Target/Focus Cast Bar visibility entry: castbar-style show conditions (casting/
---channeling/empowered), runtime-driven like the player castbar.
---@return table
function TRB.Functions.Settings:DefaultTargetCastbarVisibility()
	return {
		neverShow = true,
		alwaysShow = false,
		conditions = { casting = true, channeling = true, empowered = true },
		hideConditions = { inVehicle = false },
		activeAlpha = 100,
		inactiveAlpha = 0,
		fadeDuration = 0.5,
		fadeDelay = 0,
		resourceConditionType = "none",
		resourceConditionOperator = ">=",
		resourceConditionValue = 0
	}
end

---Central injector: adds the Target and Focus Cast Bar defaults (bars/colors/displayBar/textures) to a
---spec's default settings table for both unit bars, so the standard defaults->saved Table:Merge carries
---them into every spec of every class. Idempotent. Mirrors InjectCastbarDefaults.
---@param specDefaults table
---@param classic boolean?
function TRB.Functions.Settings:InjectTargetCastbarDefaults(specDefaults, classic)
	if type(specDefaults) ~= "table" then
		return
	end
	specDefaults.bars = specDefaults.bars or {}
	specDefaults.colors = specDefaults.colors or {}
	specDefaults.colors.bars = specDefaults.colors.bars or {}
	specDefaults.displayBar = specDefaults.displayBar or {}
	specDefaults.textures = specDefaults.textures or {}

	-- Both bars share the same default shape; Focus starts slightly below Target (positions are then
	-- independently movable via EditMode).
	for _, key in ipairs({ "targetCastbar", "focusCastbar" }) do
		if specDefaults.bars[key] == nil then
			specDefaults.bars[key] = self:DefaultTargetCastbarBarSettings(classic, key)
		end
		if specDefaults.colors.bars[key] == nil then
			specDefaults.colors.bars[key] = self:DefaultTargetCastbarBarColors()
		end
		if specDefaults.displayBar[key] == nil then
			specDefaults.displayBar[key] = self:DefaultTargetCastbarVisibility()
		end
		local barTex = key .. "Bar"
		if specDefaults.textures[barTex] == nil then
			local tex = self:DefaultCustomBarTextures()
			specDefaults.textures[barTex] = tex.bar
			specDefaults.textures[key .. "BarName"] = tex.barName
			specDefaults.textures[key .. "Border"] = tex.border
			specDefaults.textures[key .. "BorderName"] = tex.borderName
			specDefaults.textures[key .. "Background"] = tex.background
			specDefaults.textures[key .. "BackgroundName"] = tex.backgroundName
		end
	end
end

---Gets default Other Bars dimensions: a standalone bar anchored to the SCREEN (its own EditMode root),
---NOT part of the main anchor stack. Mirrors DefaultTargetCastbarBarDimensions.
---@param classic boolean?
---@return table
function TRB.Functions.Settings:DefaultOtherBarDimensions(classic)
	local dims = self:DefaultCustomBarDimensions(classic)
	dims.fullWidth = false
	dims.width = 300
	dims.relativeTo = "SCREEN"
	dims.relativeToName = L["PositionScreen"]
	dims.anchor.barKey = "screen"
	dims.anchor.anchorPoint = "CENTER"
	dims.anchor.attachPoint = "CENTER"
	dims.anchor.xOffset = 0
	dims.anchor.yOffset = 0
	dims.anchor.matchWidth = false
	dims.anchor.matchHeight = false
	return dims
end

---Gets the default visibility entry for an Other Bar: Never Show, with When Active (its timer running) ticked
---so enabling it does something immediately.
---@param barKey string? # The bar this entry is for; the GCD takes a shorter tail than the mirror timers
---@return trbBarVisibilitySetting
function TRB.Functions.Settings:DefaultOtherBarVisibility(barKey)
	-- The GCD recycles every ~1.5s, so any fade tail leaves it on screen most of the time and reads as a
	-- bar that never goes away. The mirror timers fire once in a while and fade out normally.
	local fadeDuration = 0.5
	-- The Five Second Rule restarts with nearly every cast, just as often.
	if barKey == "gcd" or barKey == "fiveSecondRule" then
		fadeDuration = 0
	end
	-- The full standard hide set: these timers run in exactly the situations people suppress bars for.
	local hideConditions = self:LoadDefaultBarVisibilityHideConditions()
	if barKey == "mainHandSwing" then
		hideConditions.isItemMissing = false
	end

	local conditions = { whenActive = true }
	if barKey == "rangedSwing" then
		conditions.heldByMovement = true
	end

	return {
		neverShow = true,
		alwaysShow = false,
		conditions = conditions,
		hideConditions = hideConditions,
		activeAlpha = 100,
		inactiveAlpha = 0,
		fadeDuration = fadeDuration,
		fadeDelay = 0,
		resourceConditionType = "none",
		resourceConditionOperator = ">=",
		resourceConditionValue = 0
	}
end

---Gets the default Global Cooldown bar settings. `timerDirection` picks how the fill runs: "deplete"
---(default) drains a full bar as the GCD runs down, "fill" grows an empty one. It maps straight onto
---Enum.StatusBarTimerDirection at render time.
---@param classic boolean?
---@return TRB.Classes.Settings.OtherBar
function TRB.Functions.Settings:DefaultGcdBarSettings(classic)
	local settings = self:DefaultOtherBarDimensions(classic) --[[@as TRB.Classes.Settings.OtherBar]]
	settings.height = 10
	settings.timerDirection = "deplete"
	settings.durationPrecision = 1

	-- Sits flush under the Cast Bar, its natural companion: both count the same cast down. Specs whose
	-- cast bar group is absent fall back automatically -- BuildAnchorForest walks up to the nearest
	-- existing ancestor rather than orphaning the bar.
	settings.relativeTo = "BOTTOM"
	settings.relativeToName = L["PositionBelowMiddle"]
	settings.anchor.barKey = "castbar"
	settings.anchor.anchorPoint = "BOTTOM"
	settings.anchor.attachPoint = "TOP"
	settings.anchor.xOffset = 0
	settings.anchor.yOffset = -2
	settings.anchor.matchWidth = true
	return settings
end

---Gets the default Global Cooldown bar colors.
---@return table
function TRB.Functions.Settings:DefaultGcdBarColors()
	return {
		bar = { color = "FFFFFFFF", color2 = "FFFFFFFF", gradientDirection = "disabled" },
		border = { color = "FF000000" },
		background = { color = "66000000" },
		endCap = self:DefaultEndCapColorEntry()
	}
end

---Gets the default Five Second Rule bar settings: a thin borderless strip along the inside bottom of the Mana bar.
---@param classic boolean?
---@return TRB.Classes.Settings.OtherBar
function TRB.Functions.Settings:DefaultFiveSecondRuleBarSettings(classic)
	local settings = self:DefaultOtherBarDimensions(classic) --[[@as TRB.Classes.Settings.OtherBar]]
	local primary = self:DefaultBarDimensions(classic)
	settings.width = primary.width
	settings.height = 4
	settings.border = 0
	settings.timerDirection = "deplete"
	settings.durationPrecision = 1
	settings.insideAnchorBorder = true
	settings.showBelow = { enabled = false, mode = "time", gcdsMax = 2, timeMax = 3 }

	settings.relativeTo = "BOTTOM"
	settings.relativeToName = L["PositionBelowMiddle"]
	settings.anchor.barKey = "primary"
	settings.anchor.anchorPoint = "BOTTOM"
	settings.anchor.attachPoint = "BOTTOM"
	settings.anchor.xOffset = 0
	settings.anchor.yOffset = 0
	settings.anchor.matchWidth = true
	return settings
end

---Gets the default Five Second Rule bar colors: a lighter blue than the Mana bar it sits on.
---@return table
function TRB.Functions.Settings:DefaultFiveSecondRuleBarColors()
	return {
		bar = { color = "FF66B3FF", color2 = "FF66B3FF", gradientDirection = "disabled" },
		border = { color = "FF000000" },
		background = { color = "00000000" },
		endCap = self:DefaultEndCapColorEntry()
	}
end

---The mirror timer bars form a single anchored stack: Fatigue is the tree root (screen-anchored, its own
---EditMode wrapper) and each of the others hangs off the one before it, so moving Fatigue moves the whole
---group. Maps bar key -> the key it anchors to; absent means "root".
local mirrorTimerAnchorParent = {
	breath = "fatigue",
	feignDeath = "breath",
}

---Gets the default settings for one of the mirror timer bars (Fatigue / Breath / Feign Death).
---`disableBlizzardBar` suppresses only this timer's frame inside Blizzard's "Duration Bars" Edit Mode
---system, mirroring the cast bar's disableBlizzardCastbar.
---@param classic boolean?
---@param barKey string # "fatigue", "breath" or "feignDeath"
---@return TRB.Classes.Settings.OtherBar
function TRB.Functions.Settings:DefaultMirrorTimerBarSettings(classic, barKey)
	local settings = self:DefaultOtherBarDimensions(classic) --[[@as TRB.Classes.Settings.OtherBar]]
	settings.height = 18
	settings.disableBlizzardBar = true
	-- No durationPrecision: these read as mm:ss, so there are no decimals to configure. Only the GCD,
	-- which runs under two seconds, has one.

	local parentKey = mirrorTimerAnchorParent[barKey]
	if parentKey == nil then
		-- Root of the stack: sits well above screen center, clear of the action bars and the middle of
		-- the screen. Moving it moves the whole group.
		settings.anchor.yOffset = 300
	else
		-- Sits below its parent: this bar's TOP against the parent's BOTTOM, matching its width so the
		-- stack reads as one block.
		settings.relativeTo = "BOTTOM"
		settings.relativeToName = L["PositionBelowMiddle"]
		settings.anchor.barKey = parentKey
		settings.anchor.anchorPoint = "BOTTOM"
		settings.anchor.attachPoint = "TOP"
		settings.anchor.yOffset = -4
		settings.anchor.matchWidth = true
	end

	return settings
end

---Gets the default colors for one of the mirror timer bars. Each takes a fill that reads as its hazard:
---Fatigue amber, Breath blue, Feign Death grey-violet.
---@param barKey string # "fatigue", "breath" or "feignDeath"
---@return table
function TRB.Functions.Settings:DefaultMirrorTimerBarColors(barKey)
	local fill = "FFB0A0D0"
	if barKey == "fatigue" then
		fill = "FFFFAA00"
	elseif barKey == "breath" then
		fill = "FF00AAFF"
	end

	return {
		bar = { color = fill, color2 = fill, gradientDirection = "disabled" },
		border = { color = "FF000000" },
		background = { color = "66000000" },
		endCap = self:DefaultEndCapColorEntry()
	}
end

-- Swing timer stack: Main Hand is the screen-anchored root, and each other bar hangs off the one before it.
local swingTimerAnchorParent = {
	offHandSwing = "mainHandSwing",
	rangedSwing = "offHandSwing",
}

---Gets the default settings for one swing timer bar. It grows to full by the next swing, as Blizzard's does.
---@param classic boolean?
---@param barKey string # "mainHandSwing", "offHandSwing" or "rangedSwing"
---@return TRB.Classes.Settings.OtherBar
function TRB.Functions.Settings:DefaultSwingTimerBarSettings(classic, barKey)
	local settings = self:DefaultOtherBarDimensions(classic) --[[@as TRB.Classes.Settings.OtherBar]]
	settings.width = 200
	settings.height = 20
	settings.timerDirection = "fill"
	settings.durationPrecision = 1
	-- One Hide Blizzard switch for all three swing bars, stored on Main Hand, where the client has Blizzard's bars.
	if barKey == "mainHandSwing" and TRB.Flavor.blizzardSwingTimer then
		settings.disableBlizzardBar = true
	end

	local parentKey = swingTimerAnchorParent[barKey]
	if parentKey == nil then
		-- Between screen center and the main stack.
		settings.anchor.yOffset = -100
	else
		settings.relativeTo = "BOTTOM"
		settings.relativeToName = L["PositionBelowMiddle"]
		settings.anchor.barKey = parentKey
		settings.anchor.anchorPoint = "BOTTOM"
		settings.anchor.attachPoint = "TOP"
		settings.anchor.yOffset = -2
		settings.anchor.matchWidth = true
	end

	return settings
end

---Gets the default colors for one swing timer bar: Main Hand gold, Off Hand blue, Ranged green.
---@param barKey string # "mainHandSwing", "offHandSwing" or "rangedSwing"
---@return table
function TRB.Functions.Settings:DefaultSwingTimerBarColors(barKey)
	local fill = "FFE6CC80"
	if barKey == "offHandSwing" then
		fill = "FFA0C8FF"
	elseif barKey == "rangedSwing" then
		fill = "FF9CD67A"
	end

	local colors = {
		bar = { color = fill, color2 = fill, gradientDirection = "disabled" },
		border = { color = "FF000000" },
		background = { color = "66000000" },
		endCap = self:DefaultEndCapColorEntry()
	}
	if barKey == "rangedSwing" then
		colors.moving = { color = "FFD05050", enabled = true }
		colors.movingBackground = { color = "CC701010" }
	end
	return colors
end

---Central injector: adds the Other Bars defaults (bars/colors/displayBar/textures) to a spec's default
---settings table, so the standard defaults->saved Table:Merge carries them into every spec of every
---class. Idempotent. Mirrors InjectTargetCastbarDefaults. Feign Death only ever fires for Hunters, so
---only Hunter specs get it -- not even the global scope.
---@param specDefaults table
---@param classId integer? # nil for the global (core) scope, which gets every bar
---@param classic boolean?
function TRB.Functions.Settings:InjectOtherBarsDefaults(specDefaults, classId, classic)
	if type(specDefaults) ~= "table" then
		return
	end
	specDefaults.bars = specDefaults.bars or {}
	specDefaults.colors = specDefaults.colors or {}
	specDefaults.colors.bars = specDefaults.colors.bars or {}
	specDefaults.displayBar = specDefaults.displayBar or {}
	specDefaults.textures = specDefaults.textures or {}

	local isSwingKey = {}
	for _, key in ipairs(TRB.Classes.BarTypeRegistry.swingBarKeys) do
		isSwingKey[key] = true
	end

	for _, key in ipairs(TRB.Classes.BarTypeRegistry:GetOtherBarKeys(classId)) do
		if specDefaults.bars[key] == nil then
			if key == "gcd" then
				specDefaults.bars[key] = self:DefaultGcdBarSettings(classic)
			elseif key == "fiveSecondRule" then
				specDefaults.bars[key] = self:DefaultFiveSecondRuleBarSettings(classic)
			elseif isSwingKey[key] then
				specDefaults.bars[key] = self:DefaultSwingTimerBarSettings(classic, key)
			else
				specDefaults.bars[key] = self:DefaultMirrorTimerBarSettings(classic, key)
			end
		end
		if specDefaults.colors.bars[key] == nil then
			if key == "gcd" then
				specDefaults.colors.bars[key] = self:DefaultGcdBarColors()
			elseif key == "fiveSecondRule" then
				specDefaults.colors.bars[key] = self:DefaultFiveSecondRuleBarColors()
			elseif isSwingKey[key] then
				specDefaults.colors.bars[key] = self:DefaultSwingTimerBarColors(key)
			else
				specDefaults.colors.bars[key] = self:DefaultMirrorTimerBarColors(key)
			end
		end
		if specDefaults.displayBar[key] == nil then
			specDefaults.displayBar[key] = self:DefaultOtherBarVisibility(key)
		end
		local barTex = key .. "Bar"
		if specDefaults.textures[barTex] == nil then
			local tex = self:DefaultCustomBarTextures()
			specDefaults.textures[barTex] = tex.bar
			specDefaults.textures[key .. "BarName"] = tex.barName
			specDefaults.textures[key .. "Border"] = tex.border
			specDefaults.textures[key .. "BorderName"] = tex.borderName
			specDefaults.textures[key .. "Background"] = tex.background
			specDefaults.textures[key .. "BackgroundName"] = tex.backgroundName
		end
	end
end

-- Skyriding stack: Speed is the screen-anchored root, Charges and then Second Wind sit on top of it, and
-- Whirling Surge hangs below. Maps bar key -> the key it anchors to and whether it sits above that bar.
local skyridingAnchorParent = {
	skyridingCharges = { barKey = "skyridingSpeed", above = true },
	secondWind = { barKey = "skyridingCharges", above = true },
	whirlingSurge = { barKey = "skyridingSpeed", above = false },
}

-- Bar heights in the stack.
local skyridingBarHeights = {
	skyridingSpeed = 20,
	skyridingCharges = 14,
	whirlingSurge = 10,
	secondWind = 10,
}

-- A charge bar's width is per node, which only applies once it stops matching the Speed bar's width.
local skyridingNodeWidths = {
	skyridingCharges = 50,
	secondWind = 100,
}

---Gets the default settings for one Skyriding bar.
---@param classic boolean?
---@param barKey string # "skyridingSpeed", "skyridingCharges", "whirlingSurge" or "secondWind"
---@return TRB.Classes.Settings.SecondaryBar
function TRB.Functions.Settings:DefaultSkyridingBarSettings(classic, barKey)
	local settings = self:DefaultOtherBarDimensions(classic)
	settings.height = skyridingBarHeights[barKey]

	local parent = skyridingAnchorParent[barKey]
	if parent == nil then
		settings.anchor.yOffset = 250
		return settings
	end

	if skyridingNodeWidths[barKey] ~= nil then
		settings.width = skyridingNodeWidths[barKey]
	end
	settings.anchor.barKey = parent.barKey
	settings.anchor.matchWidth = true
	-- Each bar overlaps the one it sits on by a border width, so the stack shares one border between bars.
	if parent.above then
		settings.relativeTo = "TOP"
		settings.relativeToName = L["PositionAboveMiddle"]
		settings.anchor.anchorPoint = "TOP"
		settings.anchor.attachPoint = "BOTTOM"
		settings.anchor.yOffset = -settings.border
	else
		settings.relativeTo = "BOTTOM"
		settings.relativeToName = L["PositionBelowMiddle"]
		settings.anchor.anchorPoint = "BOTTOM"
		settings.anchor.attachPoint = "TOP"
		settings.anchor.yOffset = settings.border
	end
	return settings
end

---Gets the default colors for one Skyriding bar.
---@param barKey string # "skyridingSpeed", "skyridingCharges", "whirlingSurge" or "secondWind"
---@return TRB.Classes.Settings.SkyridingBarColors
function TRB.Functions.Settings:DefaultSkyridingBarColors(barKey)
	local function Fill(color, enabled)
		return { color = color, color2 = color, gradientDirection = "disabled", enabled = enabled }
	end

	local colors = {
		border = { color = "FF000000" },
		background = { color = "66000000" },
		endCap = self:DefaultEndCapColorEntry()
	}
	if barKey == "skyridingSpeed" then
		colors.bar = Fill("FF5599FF")
		colors.thrillOfTheSkies = Fill("FFFFAA00", true)
		colors.groundSkimming = Fill("FF33DD77", true)
		-- Shaped like an end cap so it shares the end cap options; its width is the line's.
		colors.passiveSpeedCap = { color = "FFFFFFFF", enabled = true, width = 2, useBorderColor = false, useBorderColorExceptDefault = false }
	elseif barKey == "whirlingSurge" then
		colors.bar = Fill("FF7755AA")
		colors.ready = Fill("FFCC88FF")
		colors.unusable = Fill("FF6E6878", true)
	elseif barKey == "secondWind" then
		colors.bar = Fill("FF66DDAA")
		colors.recharging = Fill("FF337755")
	else
		colors.bar = Fill("FF33AAFF")
		colors.recharging = Fill("FF336699")
	end
	return colors
end

---Gets the default visibility entry for a Skyriding bar: shown while skyriding, hidden otherwise. Second Wind
---starts disabled, and every bar does after a No to the Skyriding bars prompt.
---@param barKey string
---@return trbBarVisibilitySetting
function TRB.Functions.Settings:DefaultSkyridingBarVisibility(barKey)
	local hideConditions = self:LoadDefaultBarVisibilityHideConditions()
	hideConditions.isNotSkyriding = true

	return {
		neverShow = barKey == "secondWind" or TRB.Functions.Skyriding:AreBarsDeclined(),
		alwaysShow = false,
		conditions = { isSkyriding = true },
		hideConditions = hideConditions,
		smooth = barKey == "skyridingSpeed",
		activeAlpha = 100,
		inactiveAlpha = 0,
		fadeDuration = 0.5,
		fadeDelay = 0,
		resourceConditionType = "none",
		resourceConditionOperator = ">=",
		resourceConditionValue = 0
	}
end

---Central injector: adds the Skyriding bars' defaults (bars/colors/displayBar/textures) to a spec's default
---settings table, so the standard defaults->saved Table:Merge carries them into every spec. Idempotent.
---@param specDefaults table
---@param classic boolean?
function TRB.Functions.Settings:InjectSkyridingDefaults(specDefaults, classic)
	if type(specDefaults) ~= "table" then
		return
	end
	specDefaults.bars = specDefaults.bars or {}
	specDefaults.colors = specDefaults.colors or {}
	specDefaults.colors.bars = specDefaults.colors.bars or {}
	specDefaults.displayBar = specDefaults.displayBar or {}
	specDefaults.textures = specDefaults.textures or {}

	for _, key in ipairs(TRB.Classes.BarTypeRegistry.skyridingBarKeys) do
		if specDefaults.bars[key] == nil then
			specDefaults.bars[key] = self:DefaultSkyridingBarSettings(classic, key)
		end
		if specDefaults.colors.bars[key] == nil then
			specDefaults.colors.bars[key] = self:DefaultSkyridingBarColors(key)
		end
		if specDefaults.displayBar[key] == nil then
			specDefaults.displayBar[key] = self:DefaultSkyridingBarVisibility(key)
		end
		local barTex = key .. "Bar"
		if specDefaults.textures[barTex] == nil then
			local tex = self:DefaultCustomBarTextures()
			specDefaults.textures[barTex] = tex.bar
			specDefaults.textures[key .. "BarName"] = tex.barName
			specDefaults.textures[key .. "Border"] = tex.border
			specDefaults.textures[key .. "BorderName"] = tex.borderName
			specDefaults.textures[key .. "Background"] = tex.background
			specDefaults.textures[key .. "BackgroundName"] = tex.backgroundName
		end
	end
end

---Default settings for one Pet bar. Pet Resource is a screen-anchored root left of centre; Pet Health
---hangs off its bottom edge at the player pair's 3:2 height ratio, so moving one moves both.
---@param classic boolean?
---@param barKey string # "petHealth" or "petPower"
---@return TRB.Classes.Settings.OtherBar
function TRB.Functions.Settings:DefaultPetBarSettings(classic, barKey)
	local settings = self:DefaultOtherBarDimensions(classic) --[[@as TRB.Classes.Settings.OtherBar]]
	settings.width = 200

	if barKey == "petHealth" then
		settings.height = 12
		settings.relativeTo = "BOTTOM"
		settings.relativeToName = L["PositionBelowMiddle"]
		settings.anchor.barKey = "petPower"
		settings.anchor.anchorPoint = "BOTTOM"
		settings.anchor.attachPoint = "TOP"
		settings.anchor.yOffset = 0
		settings.anchor.matchWidth = true
	else
		settings.height = 18
		settings.anchor.xOffset = -300
		settings.anchor.yOffset = -120
	end

	return settings
end

---Default Pet Health colors: the player health bar's border and red, yellow, and green curve, so the two read alike.
---@return table
function TRB.Functions.Settings:DefaultPetHealthBarColors()
	local colors = self:DefaultCustomBarThresholdColors("FFFF0000", "FFFFFF00", "FF00FF00", 0.30, 0.70, "step")
	colors.border = self:DefaultHealthBarColors().border
	colors.endCap = self:DefaultEndCapColorEntry()
	return colors
end

-- Fill and border per pet power token: Blizzard's power colors, and the addon's own mana bar for Mana.
local petPowerColors = {
	FOCUS = { fill = "FFFF8040", border = "FFAA5522" },
	ENERGY = { fill = "FFFFFF00", border = "FFAAAA00" },
	MANA = { fill = "FF0000FF", border = "FF0000AA" },
}

---Default Pet Resource colors for a spec, keyed on the power its pet uses. A scope with no one spec
---(core) takes Focus.
---@param classId integer?
---@param specId integer?
---@return table
function TRB.Functions.Settings:DefaultPetPowerBarColors(classId, specId)
	local petInfo = TRB.Classes.BarTypeRegistry:GetPetSpecInfo(classId, specId)
	local palette = petPowerColors[petInfo ~= nil and petInfo.power or "FOCUS"] or petPowerColors.FOCUS

	return {
		bar = { color = palette.fill, color2 = palette.fill, gradientDirection = "disabled" },
		border = { color = palette.border },
		background = { color = "66000000" },
		endCap = self:DefaultEndCapColorEntry()
	}
end

---Default visibility for a Pet bar: Never Show, with the alive and dead pet states ticked.
---@return trbBarVisibilitySetting
function TRB.Functions.Settings:DefaultPetBarVisibility()
	return {
		neverShow = true,
		alwaysShow = false,
		conditions = { isPetAlive = true, isPetDead = true, isPetMissing = false },
		hideConditions = self:LoadDefaultBarVisibilityHideConditions(),
		activeAlpha = 100,
		inactiveAlpha = 0,
		fadeDuration = 0.5,
		fadeDelay = 0,
		resourceConditionType = "none",
		resourceConditionOperator = ">=",
		resourceConditionValue = 0
	}
end

---Default Pet Cast Bar settings: the player Cast Bar's, less what only the player's casts have, flush
---under Pet Health.
---@param classic boolean?
---@return TRB.Classes.Settings.CastbarBar
function TRB.Functions.Settings:DefaultPetCastbarBarSettings(classic)
	local settings = self:DefaultCastbarBarDimensions(classic) --[[@as TRB.Classes.Settings.CastbarBar]]
	settings.fullWidth = false
	settings.width = 200
	settings.height = 16
	settings.anchor.barKey = "petHealth"
	settings.anchor.xOffset = 0
	settings.anchor.yOffset = 0
	settings.anchor.matchWidth = true
	settings.showPushback = true
	settings.tickWidth = 1
	settings.castTimePrecision = 1
	settings.durationPrecision = 1
	settings.icon = self:DefaultBarIconSettings()
	settings.uninterruptibleShield = self:DefaultCastbarShieldSettings()
	return settings
end

---Default Pet Cast Bar colors: the player Cast Bar's, without latency or empower.
---@return table
function TRB.Functions.Settings:DefaultPetCastbarBarColors()
	local colors = self:DefaultCastbarBarColors()
	colors.latency = nil
	colors.empowerStages = nil
	return colors
end

---Default Pet Cast Bar visibility: Never Show, with casting and channeling ticked.
---@return trbBarVisibilitySetting
function TRB.Functions.Settings:DefaultPetCastbarVisibility()
	local visibility = self:DefaultCastbarVisibility()
	visibility.neverShow = true
	visibility.conditions.empowered = nil
	return visibility
end

---Adds the Pet bars' defaults to a spec's default settings so Table:Merge carries them into saves.
---Idempotent; a spec with no pet gets nothing, which keeps the bars off its tabs and target lists.
---@param specDefaults table
---@param classId integer?
---@param specId integer?
---@param classic boolean?
---@param includeAllScopes boolean? # For the core scope, which owns every pet bar's global defaults
function TRB.Functions.Settings:InjectPetBarsDefaults(specDefaults, classId, specId, classic, includeAllScopes)
	if type(specDefaults) ~= "table" then
		return
	end
	local keys = includeAllScopes and TRB.Classes.BarTypeRegistry.petScopeKeys
		or TRB.Classes.BarTypeRegistry:GetPetScopeKeys(classId, specId)
	if #keys == 0 then
		return
	end
	specDefaults.bars = specDefaults.bars or {}
	specDefaults.colors = specDefaults.colors or {}
	specDefaults.colors.bars = specDefaults.colors.bars or {}
	specDefaults.displayBar = specDefaults.displayBar or {}
	specDefaults.textures = specDefaults.textures or {}

	for _, key in ipairs(keys) do
		if specDefaults.bars[key] == nil then
			if key == "petCastbar" then
				specDefaults.bars[key] = self:DefaultPetCastbarBarSettings(classic)
			else
				specDefaults.bars[key] = self:DefaultPetBarSettings(classic, key)
			end
		end
		if specDefaults.colors.bars[key] == nil then
			if key == "petHealth" then
				specDefaults.colors.bars[key] = self:DefaultPetHealthBarColors()
			elseif key == "petCastbar" then
				specDefaults.colors.bars[key] = self:DefaultPetCastbarBarColors()
			else
				specDefaults.colors.bars[key] = self:DefaultPetPowerBarColors(classId, specId)
			end
		end
		if specDefaults.displayBar[key] == nil then
			if key == "petCastbar" then
				specDefaults.displayBar[key] = self:DefaultPetCastbarVisibility()
			else
				specDefaults.displayBar[key] = self:DefaultPetBarVisibility()
			end
		end
		local barTex = key .. "Bar"
		if specDefaults.textures[barTex] == nil then
			local tex = self:DefaultCustomBarTextures()
			specDefaults.textures[barTex] = tex.bar
			specDefaults.textures[key .. "BarName"] = tex.barName
			specDefaults.textures[key .. "Border"] = tex.border
			specDefaults.textures[key .. "BorderName"] = tex.borderName
			specDefaults.textures[key .. "Background"] = tex.background
			specDefaults.textures[key .. "BackgroundName"] = tex.backgroundName
		end
	end
end

---Default Totems bar settings: a freestanding screen-rooted bar 300px below center, under the main stack's -200, whose
---nodes share its width. A bar that comes with the spec sits above the main bar instead, like the spec's own bars.
---@param classic boolean?
---@param builtIn boolean?
---@return TRB.Classes.Settings.TotemBar
function TRB.Functions.Settings:DefaultTotemBarSettings(classic, builtIn)
	local settings
	if builtIn then
		settings = self:DefaultCustomBarDimensions(classic) --[[@as TRB.Classes.Settings.TotemBar]]
	else
		settings = self:DefaultOtherBarDimensions(classic) --[[@as TRB.Classes.Settings.TotemBar]]
		settings.anchor.yOffset = -300
	end
	settings.showAllSlots = false
	settings.disableBlizzardBar = false
	settings.icon = self:DefaultBarIconSettings()
	settings.icon.spacing = 0
	settings.icon.collapseBorderWidth = true
	return settings
end

---Default Totems bar colors. Where slots are elements, each element's color is its node's fill, so there is no bar color.
---@return table
function TRB.Functions.Settings:DefaultTotemBarColors()
	local colors = {
		border = { color = "FF000000" },
		background = { color = "66000000" },
		endCap = self:DefaultEndCapColorEntry(),
		ending = { color = "FFFF0000", enabled = true, mode = "time", timeMax = 3, gcdsMax = 2 }
	}
	if TRB.Flavor.totemElements then
		colors.nodeColors = {
			earth = { color = "FF9C7A3C", color2 = "FF9C7A3C", gradientDirection = "disabled" },
			fire = { color = "FFFF5A1F", color2 = "FFFF5A1F", gradientDirection = "disabled" },
			water = { color = "FF2E86FF", color2 = "FF2E86FF", gradientDirection = "disabled" },
			air = { color = "FFB8E6FF", color2 = "FFB8E6FF", gradientDirection = "disabled" }
		}
	else
		colors.bar = { color = "FF0070DD", color2 = "FF0070DD", gradientDirection = "disabled" }
	end
	return colors
end

---Default Totems bar visibility: shown while a totem is up, Never Show until the enable prompt's Yes. Other Bars specs
---start Never Show on their own settings; a spec whose bar comes with it starts Always Show.
---@param forPreset boolean? # The visibility preset, which carries no Never Show of its own
---@param totemInfo TRB.Classes.SpecDescriptor.Totems? # The spec's Totems trait; nil for Global Options
---@return trbBarVisibilitySetting
function TRB.Functions.Settings:DefaultTotemBarVisibility(forPreset, totemInfo)
	local optIn = totemInfo ~= nil and totemInfo.placement == "otherBars"
	local builtIn = totemInfo ~= nil and totemInfo.builtIn == true
	local visibility = {
		neverShow = optIn or (not forPreset and not builtIn and TRB.Functions.Totems:AreBarsDeclined()),
		alwaysShow = builtIn,
		conditions = { isTotemActive = true, isTotemMissing = false },
		hideConditions = self:LoadDefaultBarVisibilityHideConditions(),
		activeAlpha = 100,
		inactiveAlpha = 0,
		fadeDuration = 0.5,
		fadeDelay = 0,
		resourceConditionType = "none",
		resourceConditionOperator = ">=",
		resourceConditionValue = 0
	}
	-- Global Options' copy follows the Shaman answer, so an opt-in spec keeps its own.
	if optIn then
		visibility.useGlobal = false
	end
	return visibility
end

---Adds the Totems bar's defaults to a spec's default settings so Table:Merge carries them into saves. Idempotent; a
---spec without totems gets nothing, which keeps the bar off its tabs and target lists.
---@param specDefaults table
---@param classId integer?
---@param specId integer?
---@param classic boolean?
---@param includeAllScopes boolean? # For the core scope, which owns the bar's global defaults
function TRB.Functions.Settings:InjectTotemBarsDefaults(specDefaults, classId, specId, classic, includeAllScopes)
	if type(specDefaults) ~= "table" then
		return
	end
	local keys = includeAllScopes and TRB.Classes.BarTypeRegistry.totemBarKeys
		or TRB.Classes.BarTypeRegistry:GetTotemBarKeys(classId, specId)
	if #keys == 0 then
		return
	end
	specDefaults.bars = specDefaults.bars or {}
	specDefaults.colors = specDefaults.colors or {}
	specDefaults.colors.bars = specDefaults.colors.bars or {}
	specDefaults.displayBar = specDefaults.displayBar or {}
	specDefaults.textures = specDefaults.textures or {}

	local totemInfo = TRB.Classes.BarTypeRegistry:GetTotemSpecInfo(classId, specId)
	for _, key in ipairs(keys) do
		if specDefaults.bars[key] == nil then
			specDefaults.bars[key] = self:DefaultTotemBarSettings(classic, totemInfo ~= nil and totemInfo.builtIn)
			if totemInfo ~= nil and totemInfo.builtIn and totemInfo.anchorBarKey ~= nil then
				specDefaults.bars[key].anchor.barKey = totemInfo.anchorBarKey
				-- A new spec starts where MigrateTotemBarAnchors would put it.
				specDefaults.displayText = specDefaults.displayText or {}
				specDefaults.displayText.migrations = specDefaults.displayText.migrations or {}
				specDefaults.displayText.migrations.totemBarAnchor = true
			end
		end
		if specDefaults.colors.bars[key] == nil then
			specDefaults.colors.bars[key] = self:DefaultTotemBarColors()
		end
		if specDefaults.displayBar[key] == nil then
			specDefaults.displayBar[key] = self:DefaultTotemBarVisibility(false, totemInfo)
		end
		local barTex = key .. "Bar"
		if specDefaults.textures[barTex] == nil then
			local tex = self:DefaultCustomBarTextures()
			specDefaults.textures[barTex] = tex.bar
			specDefaults.textures[key .. "BarName"] = tex.barName
			specDefaults.textures[key .. "Border"] = tex.border
			specDefaults.textures[key .. "BorderName"] = tex.borderName
			specDefaults.textures[key .. "Background"] = tex.background
			specDefaults.textures[key .. "BackgroundName"] = tex.backgroundName
		end
	end
end

---Central injector: adds end cap defaults to a spec's primary bar and combo point color tables so the
---standard defaults->saved Table:Merge carries them into every spec of every class. Idempotent.
---Custom bars get theirs from their Default*BarColors functions instead.
---@param specDefaults table # A single spec's default settings table (from a class's LoadDefaultSettings)
function TRB.Functions.Settings:InjectEndCapDefaults(specDefaults)
	if type(specDefaults) ~= "table" or type(specDefaults.colors) ~= "table" then
		return
	end

	if type(specDefaults.colors.bar) == "table" and specDefaults.colors.bar.endCap == nil then
		specDefaults.colors.bar.endCap = self:DefaultEndCapColorEntry()
	end
	if type(specDefaults.colors.comboPoints) == "table" and specDefaults.colors.comboPoints.endCap == nil then
		specDefaults.colors.comboPoints.endCap = self:DefaultEndCapColorEntry()
	end
end

---Gets default Utility bar dimensions (anchored below health bar)
---@param classic boolean?
---@return TRB.Classes.Settings.SecondaryBar
function TRB.Functions.Settings:DefaultUtilityBarDimensions(classic)
	if classic then
		return {
			width = 25,
			height = 13,
			xPos = 0,
			yPos = 4,
			border = 1,
			spacing = 14,
			collapseBorderWidth = false,
			fillDirection = "leftRight",
			growthDirection = "leftRight",
			relativeTo = "BOTTOM",
			relativeToName = L["PositionBelowMiddle"],
			fullWidth = true,
			anchor = {
				barKey = "health",
				anchorPoint = "BOTTOM",
				attachPoint = "TOP",
				xOffset = 0,
				yOffset = 4,
				matchWidth = true,
				matchHeight = false,
			},
		}
	end

	return {
		width = 30,
		height = 20,
		xPos = 0,
		yPos = 0,
		border = 2,
		spacing = 0,
		collapseBorderWidth = true,
		fillDirection = "leftRight",
		growthDirection = "leftRight",
		relativeTo = "BOTTOM",
		relativeToName = L["PositionBelowMiddle"],
		fullWidth = true,
		anchor = {
			barKey = "health",
			anchorPoint = "BOTTOM",
			attachPoint = "TOP",
			xOffset = 0,
			yOffset = 0,
			matchWidth = true,
			matchHeight = false,
		},
	}
end

---Gets default Utility bar colors (generic; class modules should override via BarTypeRegistry)
---@return table
function TRB.Functions.Settings:DefaultUtilityBarColors()
	return {
		border = { color = "FF888888" },
		background = { color = "66000000" },
		endCap = self:DefaultEndCapColorEntry(),
		nodeColors = {
			charge1 = { color = "FFAAAAAA", color2 = "FFAAAAAA", gradientDirection = "disabled", enabled = true },
			charge2 = { color = "FFAAAAAA", color2 = "FFAAAAAA", gradientDirection = "disabled", enabled = true },
			charge3 = { color = "FFAAAAAA", color2 = "FFAAAAAA", gradientDirection = "disabled", enabled = true }
		}
	}
end




---Migrates anchor blocks for all bar settings in the provided settings table.
---Synthesizes anchor blocks from legacy relativeTo/xPos/yPos/fullWidth fields.
---@param settingsTable table # The top-level settings table (e.g., TRB.Data.settings)
---@param forceResync boolean? # If true, re-synthesize all anchor blocks even if they already exist
function TRB.Functions.Settings:MigrateBarAnchors(settingsTable, forceResync)
	if not settingsTable then
		return
	end

	local anchorMap = TRB.Data.constants.relativeToAnchorMap

	local function MigrateOne(barSettings)
		if barSettings == nil then return end
		if barSettings.anchor ~= nil and not forceResync then return end
		-- When forceResync is true but the anchor block already has a valid barKey,
		-- trust it over stale legacy fields (fixes export/import losing screen anchors).
		if barSettings.anchor ~= nil and barSettings.anchor.barKey ~= nil then return end
		if barSettings.relativeTo then
			local mapping = anchorMap[barSettings.relativeTo]
			if mapping then
				barSettings.anchor = {
					barKey = "primary",
					anchorPoint = mapping.anchorPoint,
					attachPoint = mapping.attachPoint,
					xOffset = barSettings.xPos or 0,
					yOffset = barSettings.yPos or 0,
					matchWidth = barSettings.fullWidth or false,
					matchHeight = false,
				}
			end
		elseif barSettings.xPos ~= nil and barSettings.yPos ~= nil and barSettings.relativeTo == nil then
			-- Primary bar (has xPos/yPos but no relativeTo) → screen anchor
			barSettings.anchor = {
				barKey = "screen",
				anchorPoint = "CENTER",
				attachPoint = "CENTER",
				xOffset = barSettings.xPos or 0,
				yOffset = barSettings.yPos or -200,
				matchWidth = false,
				matchHeight = false,
			}
		end
	end

	for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
		local className = classEntry.className
		if settingsTable[className] then
			for specName, specSettings in pairs(settingsTable[className]) do
				if type(specSettings) == "table" then
					MigrateOne(specSettings.bar)
					MigrateOne(specSettings.comboPoints)
					MigrateOne(specSettings.healthBar)
					if specSettings.bars then
						for _, barDimSettings in pairs(specSettings.bars) do
							if type(barDimSettings) == "table" then
								MigrateOne(barDimSettings)
							end
						end
					end
				end
			end
		end
	end
end

---Gets the default textures for bars
---@param includeComboPoints boolean?
---@param customBars TRB.Classes.BarTypeDefinition[]?
---@return table
function TRB.Functions.Settings:DefaultTextures(includeComboPoints, customBars)
	local textures = {
		background="Interface\\Tooltips\\UI-Tooltip-Background",
		backgroundName="Blizzard Tooltip",
		border="Interface\\Buttons\\WHITE8X8",
		borderName="1 Pixel",
		resourceBar="Interface\\Addons\\TwintopInsanityBar\\StatusBars\\smoother.tga",
		resourceBarName=L["LSMStatusBarSmoother"],
		lockBar=true,
		lockBorder=true,
		lockBackground=true,
		lockOverlay=true,
		useGlobal={},
		healthBackground="Interface\\Tooltips\\UI-Tooltip-Background",
		healthBackgroundName="Blizzard Tooltip",
		healthBorder="Interface\\Buttons\\WHITE8X8",
		healthBorderName="1 Pixel",
		healthBar="Interface\\Addons\\TwintopInsanityBar\\StatusBars\\smoother.tga",
		healthBarName=L["LSMStatusBarSmoother"],
		absorbBar="Interface\\Buttons\\WHITE8X8",
		absorbBarName="Solid",
		incomingHealBar="Interface\\Buttons\\WHITE8X8",
		incomingHealBarName="Solid",
		healAbsorbBar="Interface\\Buttons\\WHITE8X8",
		healAbsorbBarName="Solid",
		castingBar="Interface\\Addons\\TwintopInsanityBar\\StatusBars\\smoother.tga",
		castingBarName=L["LSMStatusBarSmoother"],
	}
	if includeComboPoints then
		textures.comboPointsBackground="Interface\\Tooltips\\UI-Tooltip-Background"
		textures.comboPointsBackgroundName="Blizzard Tooltip"
		textures.comboPointsBorder="Interface\\Buttons\\WHITE8X8"
		textures.comboPointsBorderName="1 Pixel"
		textures.comboPointsBar="Interface\\Addons\\TwintopInsanityBar\\StatusBars\\smoother.tga"
		textures.comboPointsBarName=L["LSMStatusBarSmoother"]
	end
	if customBars then
		for _, barTypeDef in ipairs(customBars) do
			local defaults = barTypeDef:GetDefaultTextures()
			local key = barTypeDef.key
			textures[key .. "Bar"] = defaults.bar
			textures[key .. "BarName"] = defaults.barName
			textures[key .. "Border"] = defaults.border
			textures[key .. "BorderName"] = defaults.borderName
			textures[key .. "Background"] = defaults.background
			textures[key .. "BackgroundName"] = defaults.backgroundName
		end
	end
	return textures
end

-- The texture keys the main bars own; every other bar owns <key>Bar, <key>Border, and <key>Background.
local textureRowKeys = {
	primary = { bar = "resourceBar", border = "border", background = "background", overlays = { "castingBar" } },
	secondary = { bar = "comboPointsBar", border = "comboPointsBorder", background = "comboPointsBackground", overlays = { "comboPointsCastingBar" } },
	health = { bar = "healthBar", border = "healthBorder", background = "healthBackground", overlays = { "absorbBar", "incomingHealBar", "healAbsorbBar" } },
}
local textureKeysByBar = {}

---The four texture locks, each matching one kind of texture across every bar.
TRB.Functions.Settings.textureLockKeys = { "lockBar", "lockBorder", "lockBackground", "lockOverlay" }

---What each lock matches: the texture the others copy, the main bars' textures that copy it, and the suffix that adds every registered bar's.
TRB.Functions.Settings.textureLockGroups = {
	lockBar = { source = "resourceBar", suffix = "Bar", fixed = { "castingBar", "healthBar", "comboPointsBar", "comboPointsCastingBar" } },
	lockBorder = { source = "border", suffix = "Border", fixed = { "healthBorder", "comboPointsBorder" } },
	lockBackground = { source = "background", suffix = "Background", fixed = { "healthBackground", "comboPointsBackground" } },
	lockOverlay = { source = "absorbBar", fixed = { "incomingHealBar", "healAbsorbBar" } },
}

-- The lock over each of the main bars' own textures.
local textureLockOfFixedKey = {}
for lock, group in pairs(TRB.Functions.Settings.textureLockGroups) do
	for _, key in ipairs(group.fixed) do
		textureLockOfFixedKey[key] = lock
	end
end

---The texture keys a bar row owns: its fill, border, and background, and the overlays that go with it.
---@param barKey string # primary, secondary, health, or a registered bar's key
---@return { bar: string, border: string, background: string, overlays: string[], all: string[] }
function TRB.Functions.Settings:GetTextureKeysForBar(barKey)
	local keys = textureKeysByBar[barKey]
	if keys == nil then
		keys = textureRowKeys[barKey] or {
			bar = barKey .. "Bar",
			border = barKey .. "Border",
			background = barKey .. "Background",
			overlays = {},
		}
		keys.all = { keys.bar, keys.border, keys.background, unpack(keys.overlays) }
		textureKeysByBar[barKey] = keys
	end
	return keys
end

local textureMedia = nil

---Drops the memoized texture media, for when a custom bar is added or deleted.
function TRB.Functions.Settings:ResetTextureMedia()
	textureMedia = nil
end

---Each texture key's media type and what it draws while its pick isn't loaded: the slot's default, else the main bar's
---of that type. Built on first use, once every bar type has registered.
---@return table<string, { mediaType: string, fallback: string }>
local function GetTextureMedia()
	if textureMedia == nil then
		local defaults = TRB.Functions.Settings:DefaultTextures(true)
		local typeDefaults = { statusbar = defaults.resourceBar, border = defaults.border, background = defaults.background }
		local media = {}
		local function Add(key, mediaType, fallback)
			media[key] = { mediaType = mediaType, fallback = fallback or typeDefaults[mediaType] }
		end

		for barKey in pairs(textureRowKeys) do
			local keys = TRB.Functions.Settings:GetTextureKeysForBar(barKey)
			Add(keys.bar, "statusbar", defaults[keys.bar])
			Add(keys.border, "border", defaults[keys.border])
			Add(keys.background, "background", defaults[keys.background])
			for _, overlay in ipairs(keys.overlays) do
				Add(overlay, "statusbar", defaults[overlay])
			end
		end

		for barKey, definition in pairs(TRB.Classes.BarTypeRegistry:GetInstance():GetAll()) do
			local keys = TRB.Functions.Settings:GetTextureKeysForBar(barKey)
			local barDefaults = definition:GetDefaultTextures()
			Add(keys.bar, "statusbar", barDefaults.bar)
			Add(keys.border, "border", barDefaults.border)
			Add(keys.background, "background", barDefaults.background)
		end
		textureMedia = media
	end
	return textureMedia
end

---Points every texture at its saved name's file, in a table that is never saved.
---@param textures table
---@return table
local function ResolveTextureNames(textures)
	local LibSharedMedia = TRB.Functions.LibSharedMedia
	for key, media in pairs(GetTextureMedia()) do
		local path = textures[key]
		-- An unset key, like the mana bar's, keeps drawing what an unset key draws.
		if path ~= nil then
			textures[key] = LibSharedMedia:Resolve(media.mediaType, textures[key .. "Name"], path, media.fallback)
		end
	end
	return textures
end

local globalTextureBars = nil
---The bars whose textures follow Global Options until a specialization opts them out: the main, secondary, health, and
---Utility bars, and every cast bar, Other Bar, and Skyriding bar Global offers. The mana bar, class bars, and pet bars are the spec's own.
---@return { keys: string[], set: table<string, boolean> }
function TRB.Functions.Settings:GetGlobalTextureBars()
	if globalTextureBars == nil then
		local registry = TRB.Classes.BarTypeRegistry:GetInstance()
		local definitions = {}
		registry:AppendCastbar(definitions)
		registry:AppendTargetFocusCastbars(definitions)
		registry:AppendOtherBars(definitions, nil)
		registry:AppendSkyridingBars(definitions)
		local keys = { "primary", "secondary", "health", "utility" }
		for _, definition in ipairs(definitions) do
			keys[#keys + 1] = definition.key
		end
		local set = {}
		for _, key in ipairs(keys) do
			set[key] = true
		end
		globalTextureBars = { keys = keys, set = set }
	end
	return globalTextureBars
end

---Whether a specialization's bar draws with Global Options' textures: the bar's own `useGlobal`, or the specialization's
---flag while the bar has none. Only the bars Global offers can.
---@param specTextures table?
---@param barKey string
---@param specFollowsGlobal boolean? # The specialization's flag, from BarVisibility:SpecFollowsGlobal
---@return boolean
function TRB.Functions.Settings:TextureFollowsGlobal(specTextures, barKey, specFollowsGlobal)
	if not self:GetGlobalTextureBars().set[barKey] then
		return false
	end
	local useGlobal = specTextures and specTextures.useGlobal
	if type(useGlobal) == "table" and useGlobal[barKey] ~= nil then
		return useGlobal[barKey] == true
	end
	return specFollowsGlobal == true
end

---Layers a specialization's textures over Global's: each bar Global offers follows it as TextureFollowsGlobal says, and a
---lock matches every bar to the main bar. Always a copy, with each texture resolved from its saved name.
---@param coreTextures table
---@param specTextures table?
---@param specFollowsGlobal boolean? # The specialization's flag, which a bar with no choice of its own follows
---@return table
function TRB.Functions.Settings:ResolveTextures(coreTextures, specTextures, specFollowsGlobal)
	specTextures = specTextures or {}
	local globalBars = self:GetGlobalTextureBars()
	---@type table<string, boolean>
	local followed = {}
	local anyFollowed = false
	for _, barKey in ipairs(globalBars.keys) do
		followed[barKey] = self:TextureFollowsGlobal(specTextures, barKey, specFollowsGlobal)
		anyFollowed = anyFollowed or followed[barKey]
	end
	if not anyFollowed then
		return ResolveTextureNames(TRB.Functions.Table:ShallowCopy(specTextures))
	end

	-- A copy, so layering this spec's own textures on top never writes them into Global's saved table.
	local textures = {}
	for key, value in pairs(coreTextures) do
		textures[key] = value
	end
	for _, barKey in ipairs(globalBars.keys) do
		if not followed[barKey] then
			for _, key in ipairs(self:GetTextureKeysForBar(barKey).all) do
				if specTextures[key] ~= nil then
					textures[key] = specTextures[key]
					textures[key .. "Name"] = specTextures[key .. "Name"]
				end
			end
		end
	end

	-- The main bar's owner decides the locks, since the locks match every bar to its textures.
	local lockSource = followed.primary and coreTextures or specTextures
	for _, lock in ipairs(self.textureLockKeys) do
		textures[lock] = lockSource[lock]
	end

	-- The bars Global's Textures panel offers take Global's textures; the mana bar, class bars, and pet bars keep
	-- the spec's own, and a lock matches every one of them to the main bar's.
	for prefix in pairs(TRB.Classes.BarTypeRegistry:GetInstance():GetAll()) do
		local prefixFollowed = followed[prefix] == true
		for _, lock in ipairs(self.textureLockKeys) do
			local group = self.textureLockGroups[lock]
			if group.suffix ~= nil then
				local key = prefix .. group.suffix
				if textures[lock] then
					textures[key] = textures[group.source]
					textures[key .. "Name"] = textures[group.source .. "Name"]
				elseif specTextures[key] ~= nil and (not prefixFollowed or textures[key] == nil) then
					textures[key] = specTextures[key]
					textures[key .. "Name"] = specTextures[key .. "Name"]
				end
			end
		end
	end

	-- Editing a lock's source only updates the copies in its own table, so a main bar owned apart from the main bar takes the lock here.
	for _, barKey in ipairs({ "secondary", "health" }) do
		if followed[barKey] ~= followed.primary then
			for _, key in ipairs(self:GetTextureKeysForBar(barKey).all) do
				local lock = textureLockOfFixedKey[key]
				if lock ~= nil and textures[lock] then
					local source = self.textureLockGroups[lock].source
					textures[key] = textures[source]
					textures[key .. "Name"] = textures[source .. "Name"]
				end
			end
		end
	end

	return ResolveTextureNames(textures)
end

---Moves a textures table from the one Texture Lock to the four locks, which all take its value.
---@param textures table
local function MigrateTextureLocks(textures)
	if textures.textureLock == nil then
		return
	end
	local locked = textures.textureLock == true
	for _, lock in ipairs(TRB.Functions.Settings.textureLockKeys) do
		textures[lock] = locked
	end
	textures.textureLock = nil
end

-- The keys the mana bar's texture options wrote but nothing ever read.
local oldManaTextureKeys = { "manaBarBar", "manaBarBarName", "manaBarBorder", "manaBarBorderName", "manaBarBackground", "manaBarBackgroundName" }

---The Utility bar's default textures, by texture key.
---@return table<string, { path: string?, name: string? }>
local function GetUtilityDefaultTextures()
	local definition = TRB.Classes.BarTypeRegistry:GetInstance():Get("utility")
	local defaults = definition ~= nil and definition:GetDefaultTextures() or {}
	local keys = TRB.Functions.Settings:GetTextureKeysForBar("utility")
	return {
		[keys.bar] = { path = defaults.bar, name = defaults.barName },
		[keys.border] = { path = defaults.border, name = defaults.borderName },
		[keys.background] = { path = defaults.background, name = defaults.backgroundName },
	}
end

---Whether a specialization's Utility bar textures differ from the defaults, which Global's start from. Utility drew with
---the specialization's own textures before it became a Global bar, so one that differs keeps them.
---@param textures table # The specialization's textures
---@return boolean
local function UtilityTexturesDiffer(textures)
	if textures[TRB.Functions.Settings:GetTextureKeysForBar("utility").bar] == nil then
		return false
	end
	for key, default in pairs(GetUtilityDefaultTextures()) do
		if textures[key] ~= default.path then
			return true
		end
	end
	return false
end

---Threshold icons: the cooldown time option starts off wherever the cooldown swipe was off, since neither drew before it.
---@param settings table # A saved-variables shaped table
function TRB.Functions.Settings:MigrateThresholdIconCooldownText(settings)
	local function Migrate(piece)
		local thresholds = type(piece) == "table" and type(piece.thresholds) == "table" and piece.thresholds or nil
		local icons = thresholds ~= nil and type(thresholds.icons) == "table" and thresholds.icons or nil
		if icons ~= nil and icons.showCooldown == false and icons.showCooldownText == nil then
			icons.showCooldownText = false
		end
	end
	Migrate(settings.core)
	for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
		local classPiece = settings[classEntry.className]
		if type(classPiece) == "table" then
			for _, specEntry in ipairs(classEntry.specs) do
				Migrate(classPiece[specEntry.specName])
			end
		end
	end
end

-- What a Steady Flight tick becomes: together these mean exactly its old "mounted and flying".
local STEADY_FLIGHT_SPLIT_KEYS = { "isSkyridingFlying", "isSteadyFlightFlying" }

---Steady Flight and Steady Flight (Flying Only) both meant mounted and flying. Each tick becomes Skyriding (Flying Only) and
---Steady Flight (Flying Only), or the second alone on a flavor without skyriding, so every bar shows exactly as before.
---@param settings table # A saved-variables shaped table, one stored profile, or an import
function TRB.Functions.Settings:SplitSteadyFlightTicks(settings)
	local splitKeys = {}
	for _, key in ipairs(STEADY_FLIGHT_SPLIT_KEYS) do
		if not TRB.Flavor.unavailableVisibilityConditions[key] then
			splitKeys[#splitKeys + 1] = key
		end
	end

	---@param conditions table?
	---@param steadyKey string # The list's Steady Flight key
	local function Split(conditions, steadyKey)
		if type(conditions) ~= "table" or (conditions[steadyKey] ~= true and conditions.isSteadyFlightFlying ~= true) then
			return
		end
		if conditions[steadyKey] == true then
			conditions[steadyKey] = false
		end
		for _, key in ipairs(splitKeys) do
			conditions[key] = true
		end
	end

	---@param entry table
	local function SplitEntry(entry)
		Split(entry.conditions, "isSteadyFlight")
		Split(entry.hideConditions, "isMountedFlying")
	end

	---@param displayBar table?
	local function SplitDisplayBar(displayBar)
		if type(displayBar) ~= "table" then
			return
		end
		for barKey, entry in pairs(displayBar) do
			-- The Skyriding bars read their own Skyriding (Flying Only), whatever the mount, and never list Steady Flight.
			if type(entry) == "table" and not TRB.Classes.BarTypeRegistry:IsSkyridingBar(barKey) then
				SplitEntry(entry)
			end
		end
	end

	local core = type(settings.core) == "table" and settings.core or nil
	if core ~= nil then
		SplitDisplayBar(core.displayBar)
		if type(core.visibilityPresets) == "table" then
			for _, preset in pairs(core.visibilityPresets) do
				if type(preset) == "table" and preset.profileKey ~= "skyriding" then
					SplitEntry(preset)
				end
			end
		end
	end
	for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
		local classPiece = settings[classEntry.className]
		if type(classPiece) == "table" then
			for _, specEntry in ipairs(classEntry.specs) do
				local piece = classPiece[specEntry.specName]
				if type(piece) == "table" then
					SplitDisplayBar(piece.displayBar)
				end
			end
		end
	end
end

---Splits the Steady Flight ticks in a settings-shaped table and in every profile it stores.
---@param settings table # The saved variables or an import
function TRB.Functions.Settings:SplitSteadyFlightTicksWithProfiles(settings)
	self:SplitSteadyFlightTicks(settings)
	local list = type(settings.profiles) == "table" and settings.profiles.list or nil
	if type(list) == "table" then
		for _, profile in pairs(list) do
			if type(profile) == "table" then
				self:SplitSteadyFlightTicks(profile)
			end
		end
	end
end

---Textures: the one Texture Lock became four, the Utility bar began following Global, and the mana bar's unread texture
---keys are dropped. A specialization's Use Global flag stays the choice of every bar that has none of its own.
---@param settings table # A saved-variables shaped table
function TRB.Functions.Settings:MigrateTextures(settings)
	local core = type(settings.core) == "table" and settings.core or nil
	local coreTextures = core ~= nil and type(core.textures) == "table" and core.textures or nil
	if coreTextures ~= nil then
		-- Nothing drew Global's Utility textures before, and copying a spec's Textures to Global could have filled them.
		if coreTextures.textureLock ~= nil then
			for key, default in pairs(GetUtilityDefaultTextures()) do
				if coreTextures[key] ~= nil and default.path ~= nil then
					coreTextures[key] = default.path
					coreTextures[key .. "Name"] = default.name
				end
			end
		end
		MigrateTextureLocks(coreTextures)
		-- Global has no mana bar of its own; these keys only ever travelled with a copy.
		for _, key in ipairs(oldManaTextureKeys) do
			coreTextures[key] = nil
		end
	end
	for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
		local classPiece = settings[classEntry.className]
		if type(classPiece) == "table" then
			for _, specEntry in ipairs(classEntry.specs) do
				local piece = classPiece[specEntry.specName]
				local textures = type(piece) == "table" and type(piece.textures) == "table" and piece.textures or nil
				if textures ~= nil then
					-- Only a table from before the four locks can hold Utility textures chosen while Utility ignored Global.
					if textures.textureLock ~= nil and UtilityTexturesDiffer(textures) then
						textures.useGlobal = type(textures.useGlobal) == "table" and textures.useGlobal or {}
						textures.useGlobal.utility = false
					end
					MigrateTextureLocks(textures)
					-- Left unset, the mana bar keeps drawing the main bar's textures, whichever Global Options it is paired with.
					for _, key in ipairs(oldManaTextureKeys) do
						textures[key] = nil
					end
				end
			end
		end
	end
end

---Gets default settings for "End Of" buff tracking configuration
---@param mode "gcd"|"time" # Whether to use GCD count or time for the threshold
---@param gcdsMax number # Number of GCDs for the threshold (when mode is "gcd")
---@param timeMax number # Seconds for the threshold (when mode is "time")
---@param extraOptions table? # Optional table of additional options to merge into the result
---@return TRB.Classes.Settings.GenericTrackingOverX
function TRB.Functions.Settings:DefaultEndOfSettings(mode, gcdsMax, timeMax, extraOptions)
	local settings = {
		enabled = true,
		mode = mode or "gcd",
		gcdsMax = gcdsMax or 2,
		timeMax = timeMax or 3.0
	}

	if extraOptions then
		for k, v in pairs(extraOptions) do
			settings[k] = v
		end
	end

	return settings
end

---Marks a bar text entry to inherit all shared font settings by default.
---@param entry TRB.Classes.Settings.DisplayTextEntry
---@return TRB.Classes.Settings.DisplayTextEntry
function TRB.Functions.Settings:ApplySharedFontDefaultsToBarTextEntry(entry)
	if entry ~= nil then
		entry.useDefaultFontColor = true
		entry.useDefaultFontFace = true
		entry.useDefaultFontSize = true
		entry.useDefaultFontOutline = true
		entry.useDefaultFontShadow = true
	end
	return entry
end

---Marks all bar text entries in a list to inherit shared font settings by default.
---@param textSettings TRB.Classes.Settings.DisplayTextEntry[]
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:ApplySharedFontDefaultsToBarTextEntries(textSettings)
	if textSettings ~= nil then
		for _, entry in ipairs(textSettings) do
			TRB.Functions.Settings:ApplySharedFontDefaultsToBarTextEntry(entry)
		end
	end
	return textSettings
end

-- Where a default bar text entry sits at each anchor point, in words and in pixels.
local barTextPoints = {
	LEFT = { xPos = 2, name = L["PositionLeft"], entryName = L["PositionLeft"] },
	CENTER = { xPos = 0, name = L["PositionCenter"], entryName = L["PositionMiddle"] },
	RIGHT = { xPos = -2, name = L["PositionRight"], entryName = L["PositionRight"] },
}

---What sets one default bar text entry apart from the others.
---@class TRB.Classes.Settings.DefaultBarTextOptions
---@field public text string
---@field public point "LEFT"|"CENTER"|"RIGHT"|nil # where in its frame it sits; nil is CENTER
---@field public justify "LEFT"|"CENTER"|"RIGHT"|nil # nil is point
---@field public frame string? # key of the bar or node it is on; nil is the resource bar
---@field public frameName string? # localized, for a frame of its own
---@field public name string? # localized; nil names it after its point
---@field public fontSize number? # nil is 14

---Creates a default bar text entry
---@param options TRB.Classes.Settings.DefaultBarTextOptions
---@return TRB.Classes.Settings.DisplayTextEntry
function TRB.Functions.Settings:DefaultBarTextEntry(options)
	local point = options.point or "CENTER"
	local justify = options.justify or point
	return TRB.Functions.Settings:ApplySharedFontDefaultsToBarTextEntry({
		useDefaultFontColor = false,
		useDefaultFontFace = false,
		useDefaultFontSize = false,
		useDefaultFontOutline = false,
		useDefaultFontShadow = false,
		enabled = true,
		name = options.name or barTextPoints[point].entryName,
		guid = TRB.Functions.String:Guid(),
		constrainToParent = false,
		maxWidthPercent = 100,
		text = options.text,
		fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
		fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
		fontJustifyHorizontal = justify,
		fontJustifyHorizontalName = barTextPoints[justify].name,
		fontSize = options.fontSize or 14,
		fontOutline = "OUTLINE",
		fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
		color = { color = "FFFFFFFF" },
		position = {
			xPos = barTextPoints[point].xPos,
			yPos = 0,
			relativeTo = point,
			relativeToName = barTextPoints[point].name,
			relativeToFrame = options.frame or "Resource",
			relativeToFrameName = options.frameName or L["MainResourceBar"],
		},
	})
end

---Creates a default bar text entry for buff time display with icon
---@param variable string # The bar text variable name without $ (e.g., "bestialWrathTime")
---@param icon string # The icon reference without # (e.g., "bestialWrath")
---@param classic boolean # Whether to use classic layout
---@param classicPosition "LEFT"|"CENTER"|"RIGHT"? # Position for classic layout (default: CENTER)
---@param regularPosition "LEFT"|"CENTER"|"RIGHT"? # Position for regular layout (default: RIGHT)
---@return TRB.Classes.Settings.DisplayTextEntry
function TRB.Functions.Settings:DefaultBuffTimeBarTextEntry(variable, icon, classic, classicPosition, regularPosition)
	return TRB.Functions.Settings:DefaultBarTextEntry({
		text = "{$" .. variable .. "}[#" .. icon .. "$" .. variable .. "]",
		point = classic and (classicPosition or "CENTER") or (regularPosition or "RIGHT"),
	})
end

---Get the locale-specific default font constants
---@return {fontFace: string, fontFaceName: string}
function TRB.Functions.Settings:DefaultFontConstants()
	local locale = GetLocale()
	if locale == "ruRU" then
		return {
			fontFace = "Fonts\\FRIZQT___CYR.TTF",
			fontFaceName = "Friz Quadrata TT",
		}
	elseif locale == "koKR" then
		return {
			fontFace = "Fonts\\2002.TTF",
			fontFaceName = "기본 글꼴",
		}
	elseif locale == "zhCN" then
		return {
			fontFace = "Fonts\\ARKai_T.ttf",
			fontFaceName = "默认",
		}
	elseif locale == "zhTW" then
		return {
			fontFace = "Fonts\\bLEI00D.TTF",
			fontFaceName = "預設",
		}
	else
		return {
			fontFace = "Fonts\\FRIZQT__.TTF",
			fontFaceName = "Friz Quadrata TT"
		}
	end
end

TRB.Data.constants.defaultSettings.fonts = TRB.Functions.Settings:DefaultFontConstants()

---Gets the default settings for threshold icons
---@return table
function TRB.Functions.Settings:DefaultThresholdIconSettings()
	return {
		showCooldown = true,
		showCooldownText = true,
		rechargeMode = "edge",
		border = 2,
		relativeTo = "BOTTOM",
		relativeToName = L["ThresholdIconPositionBelowRight"],
		enabled = true,
		desaturated = true,
		xPos = 0,
		yPos = 12,
		width = 24,
		height = 24,
		overlapMode = TRB.Data.constants.thresholdIconOverlapModes.OFF,
		overlapSpacing = 2,
		overlapMaxRows = 3,
		overlapAllowance = 0,
		extendLineToIcon = false
	}
end

---Gets the default shared Threshold Line Behavior settings
---@return TRB.Classes.Settings.ThresholdBehavior
function TRB.Functions.Settings:DefaultThresholdBehaviorSettings()
	return {
		trackCooldowns = true,
		hideOnCooldown = {
			enabled = false,
			mode = "gcd",
			gcdsMax = 2,
			timeMax = 3
		},
		hideNoTarget = {
			enabled = false,
			outOfCombat = false
		}
	}
end

---Creates default per-threshold settings for a threshold dictionary entry.
---When `enabled` is false on a sub-entry (audio, individual color, icon, line),
---the global setting is used instead.
---@param isEnabled boolean # Whether the threshold is enabled by default
---@return TRB.Classes.Settings.ThresholdDictionaryEntry
function TRB.Functions.Settings:DefaultThresholdDictionaryEntry(isEnabled)
	return {
		enabled = isEnabled,
		audio = {
			enabled = false,
			sound = "",
			soundName = "",
			playOutOfCombat = true,
		},
		colors = {
			under = {
				color = "FFFFFFFF",
				mode = "shared",
			},
			over = {
				color = "FF00FF00",
				mode = "shared",
			},
			unusable = {
				color = "FFFF0000",
				mode = "shared",
			},
			outOfRange = {
				color = "FF440000",
				mode = "shared",
			},
		},
		icon = {
			enabled = false,
			show = true,
			width = 24,
			height = 24,
			xPos = 0,
			yPos = 12,
			relativeTo = "BOTTOM",
			desaturated = true,
			showCooldown = true,
			showCooldownText = true,
			rechargeMode = "edge",
			border = 2,
			priority = "normal",
			neverHide = false,
			excludeFromLayout = false,
		},
		line = {
			enabled = false,
			width = 2,
			overlapBorder = true,
		},
	}
end

---Creates default threshold line colors.
---@return TRB.Classes.Settings.ThresholdColors
function TRB.Functions.Settings:DefaultThresholdColors()
	return {
		under = {
			color = "FFFFFFFF"
		},
		over = {
			color = "FF00FF00"
		},
		unusable = {
			color = "FFFF0000",
			enabled = true,
			show = true
		},
		special = {
			color = "FFFF00FF",
			enabled = true
		},
		outOfRange = {
			color = "FF440000",
			enabled = true,
			show = true
		},
	}
end

---Creates default specialization threshold settings.
---@return TRB.Classes.Settings.Thresholds
function TRB.Functions.Settings:DefaultThresholdSettings()
	return {
		properties = {
			width = 2,
			overlapBorder = true,
		},
		icons = TRB.Functions.Settings:DefaultThresholdIconSettings(),
		behavior = TRB.Functions.Settings:DefaultThresholdBehaviorSettings(),
		specProperties = {},
		thresholdDictionary = {},
		customThresholds = {},
	}
end

---@param entry TRB.Classes.Settings.ThresholdDictionaryEntry?
---@param isEnabled boolean?
---@return TRB.Classes.Settings.ThresholdDictionaryEntry
function TRB.Functions.Settings:NormalizeThresholdDictionaryEntry(entry, isEnabled)
	local defaultEntry = TRB.Functions.Settings:DefaultThresholdDictionaryEntry(isEnabled == true)
	if type(entry) ~= "table" then
		return defaultEntry
	end

	-- Backfill defaults into the EXISTING entry while preserving its table identity
	-- (and the identity of every nested table). The options color pickers capture
	-- references to entry.colors.under/over/staticColor; replacing the entry with a
	-- fresh DeepMergeCopy table would orphan those references, so live edits would
	-- neither apply in real time nor persist to disk. DeepMergeInto mutates in place.
	local merged = TRB.Functions.Table:DeepMergeCopy(defaultEntry, entry)
	TRB.Functions.Table:DeepMergeInto(entry, merged)
	return entry
end

---Custom thresholds use the shared thresholdDictionary entry shape, but a namespaced key
---keeps them from colliding with predefined spell threshold setting keys.
---@param guid string?
---@return string?
function TRB.Functions.Settings:GetCustomThresholdDictionaryKey(guid)
	if guid == nil then
		return nil
	end

	local key = tostring(guid)
	local prefix = "custom:"
	if string.sub(key, 1, string.len(prefix)) == prefix then
		return key
	end

	return prefix .. key
end

---@param customThreshold table?
---@param guid string?
---@return TRB.Classes.Settings.CustomThresholdLine
function TRB.Functions.Settings:NormalizeCustomThresholdLine(customThreshold, guid)
	local line = customThreshold
	if type(line) ~= "table" then
		line = {}
	end

	local resolvedGuid = line.guid or guid or TRB.Functions.String:Guid()
	line.guid = resolvedGuid
	line.name = line.name or L["CustomThresholdDefaultName"]
	line.barTarget = line.barTarget or "primary"
	line.value = tonumber(line.value) or 0
	line.valueMode = (line.valueMode == "offset") and "offset" or "absolute"
	line.iconSourceType = line.iconSourceType or "none"
	if line.iconSourceType ~= "spell" and line.iconSourceType ~= "item" and line.iconSourceType ~= "icon" and line.iconSourceType ~= "none" then
		line.iconSourceType = "none"
	end
	line.iconSourceId = tonumber(line.iconSourceId) or 0

	return line --[[@as TRB.Classes.Settings.CustomThresholdLine]]
end

---Seeds the counter cues the addon ships for a spec, once per counter source, then never again.
---
---Shipped cues cannot live in the defaults factories. `Table:Merge(defaults, saved)` only iterates
---`saved`, so a key present in `defaults` and absent from `saved` is never visited and simply
---survives -- meaning a cue the user deleted would come back on the next load. Seeding instead
---makes the cues user-owned from the moment they first appear, so deletion is permanent.
---
---The marker lives on the spec settings table. That is deliberate: it rides through the merge
---(saved wins), but Reset Defaults replaces the whole spec table with a fresh one that has no
---marker, so resetting restores the shipped set.
---@param spec table? # A single spec's settings table
---@param compositeKey string? # "className_specName"
function TRB.Functions.Settings:SeedAudioCues(spec, compositeKey)
	if spec == nil then
		return
	end

	local definition = TRB.Functions.AudioCues:GetDefinition(compositeKey)
	if definition == nil then
		return
	end

	spec.audio = spec.audio or {}
	spec.audioSeeded = spec.audioSeeded or {}

	for _, source in ipairs(definition.counters) do
		if not spec.audioSeeded[source.id] then
			spec.audioSeeded[source.id] = true
			for _, seed in ipairs(source.defaultCues or {}) do
				-- Existing users already hold these under the same ids, so this adds nothing for
				-- them; it only populates a spec seeing the source for the first time.
				if spec.audio[seed.id] == nil then
					spec.audio[seed.id] = {
						id = seed.id,
						kind = "counter",
						source = source.id,
						name = seed.name,
						enabled = seed.enabled,
						sound = seed.sound,
						soundName = seed.soundName,
						configuration = {
							thresholdValue = seed.thresholdValue,
						},
					}
				end
			end
		end
	end
end

---Runs SeedAudioCues across every spec in a settings table.
---@param settings table? # The full addon settings table
function TRB.Functions.Settings:SeedAllAudioCues(settings)
	if settings == nil then
		return
	end

	for compositeKey, entry in pairs(TRB.Data.specRegistry) do
		local class = settings[entry.className]
		if class ~= nil then
			TRB.Functions.Settings:SeedAudioCues(class[entry.specName], compositeKey)
		end
	end
end

---Brings a spec's `audio` table up to the current cue shape: stamps `id`/`kind`/`source` on every
---entry, maps pre-refactor counter keys onto their registered source, and drops entries the spec's
---cue registry no longer recognizes.
---
---Runs both on load (for saved settings) and after an import merge, so an export string produced
---before the refactor self-heals into the current shape.
---@param spec table? # A single spec's settings table
---@param compositeKey string? # "className_specName"
function TRB.Functions.Settings:NormalizeAudioCues(spec, compositeKey)
	if spec == nil or type(spec.audio) ~= "table" then
		return
	end

	local definition = TRB.Functions.AudioCues:GetDefinition(compositeKey)
	if definition == nil then
		return
	end

	local builtInIds = {}
	for _, builtIn in ipairs(definition.builtIns) do
		builtInIds[builtIn.id] = true
	end

	-- Pre-refactor counter keys (chiThreshold1, holyPowerThreshold2, ...) declared by each source.
	local legacyCounterSources = {}
	for _, source in ipairs(definition.counters) do
		for _, legacyId in ipairs(source.legacyIds or {}) do
			legacyCounterSources[legacyId] = source
		end
	end

	local knownSources = {}
	for _, source in ipairs(definition.counters) do
		knownSources[source.id] = true
	end

	for id, cue in pairs(spec.audio) do
		if type(cue) ~= "table" then
			spec.audio[id] = nil
		elseif builtInIds[id] then
			cue.id = id
			cue.kind = "builtin"
			cue.source = nil
		elseif legacyCounterSources[id] ~= nil then
			cue.id = id
			cue.kind = "counter"
			cue.source = legacyCounterSources[id].id
		elseif (cue.kind == "counter" and knownSources[cue.source]) or cue.kind == "buff" then
			-- User-added cue from a current-shape save or import.
			cue.id = cue.id or id
		else
			-- Belongs to a spec that no longer declares it, or was never a real cue.
			spec.audio[id] = nil
		end
	end

	-- Counter cues need a threshold to compare against; built-ins get whatever config their registry
	-- entry declares, so consuming code can read cue.configuration.<key> without nil guards.
	-- A built-in's Play out of combat default comes from its spec defaults, never from here: profile pieces are
	-- normalized without them, and a value filled in would overlay the default on load.
	for _, cue in pairs(spec.audio) do
		if cue.kind == "counter" then
			cue.configuration = cue.configuration or {}
			local source = TRB.Functions.AudioCues:GetCounterSource(compositeKey, cue.source)
			if cue.configuration.thresholdValue == nil and source ~= nil then
				cue.configuration.thresholdValue = source.min
			end
			if TRB.Functions.AudioCues:SourceSupportsPlayOnDrop(source) then
				if cue.configuration.playOnDrop == nil then
					cue.configuration.playOnDrop = false
				end
			else
				cue.configuration.playOnDrop = nil
			end
			if cue.configuration.playOutOfCombat == nil then
				cue.configuration.playOutOfCombat = source == nil or not source.requiresCombat
			end
			cue.name = cue.name or (source and source.defaultName)
		elseif cue.kind == "buff" then
			cue.configuration = cue.configuration or {}
			if type(cue.configuration.conditions) ~= "table" then
				cue.configuration.conditions = {}
			end
			if cue.configuration.playOutOfCombat == nil then
				cue.configuration.playOutOfCombat = true
			end
			cue.name = cue.name or L["AudioCueBuffAlertDefaultName"]
		else
			local builtIn = TRB.Functions.AudioCues:GetBuiltIn(compositeKey, cue.id)
			if builtIn ~= nil and builtIn.config ~= nil then
				cue.configuration = cue.configuration or {}
				for _, descriptor in ipairs(builtIn.config) do
					if cue.configuration[descriptor.key] == nil then
						cue.configuration[descriptor.key] = descriptor.default
					end
				end
			end
		end
	end

	TRB.Functions.AudioCues:InvalidateCache(spec)
end

---Runs NormalizeAudioCues across every spec in a settings table.
---@param settings table? # The full addon settings table
function TRB.Functions.Settings:NormalizeAllAudioCues(settings)
	if settings == nil then
		return
	end

	for compositeKey, entry in pairs(TRB.Data.specRegistry) do
		local class = settings[entry.className]
		if class ~= nil then
			TRB.Functions.Settings:NormalizeAudioCues(class[entry.specName], compositeKey)
		end
	end
end

---Whether an indicator key names one the user added, as the options panel numbers them.
---@param key any
---@return boolean
local function IsCustomIndicatorKey(key)
	return type(key) == "string" and key:match("^custom_%d+$") ~= nil
end

---Whether an indicator key names a copy of a built-in, as the options panel numbers them.
---@param key any
---@return boolean
local function IsCopyIndicatorKey(key)
	return type(key) == "string" and key:match("^copy_%d+$") ~= nil
end

---Whether an indicator key names a row the user added: a custom indicator or a copy of a built-in.
---@param key any
---@return boolean
local function IsAddedIndicatorKey(key)
	return IsCustomIndicatorKey(key) or IsCopyIndicatorKey(key)
end

---Drops a spec's custom indicators, numbered built-in copies, and deleted built-ins before a piece carrying its own
---indicators merges over it, since the same `custom_<n>` or `copy_<n>` key names a different row in each.
---@param spec table? # The spec settings being merged into
---@param incoming table? # The spec piece merging over it
function TRB.Functions.Settings:ClearUserIndicatorsForMerge(spec, incoming)
	local incomingShared = type(incoming) == "table" and type(incoming.colors) == "table" and incoming.colors.shared or nil
	local shared = type(spec) == "table" and type(spec.colors) == "table" and spec.colors.shared or nil
	if type(incomingShared) ~= "table" or type(incomingShared.indicatorColors) ~= "table" or type(shared) ~= "table" or type(shared.indicatorColors) ~= "table" then
		return
	end

	for key, indicator in pairs(shared.indicatorColors) do
		if type(indicator) == "table" and (indicator.custom ~= nil or indicator.copyOf ~= nil) and IsAddedIndicatorKey(key) then
			shared.indicatorColors[key] = nil
		end
	end
	for _, listName in ipairs({ "nodeOrder", "gradientOrder" }) do
		local list = shared[listName]
		if type(list) == "table" then
			for i = #list, 1, -1 do
				if IsAddedIndicatorKey(list[i]) then
					table.remove(list, i)
				end
			end
		end
	end
	shared.removed = nil
end

---Repairs a spec's `colors.shared` order lists after merges that overlay them by index: keys move to their
---default list, duplicates collapse, missing defaults and lost custom indicators and copies append, deleted
---built-ins stay out, and dead customs and copies drop.
---@param spec table? # A single spec's settings table
---@param defaultShared table? # That spec's default `colors.shared` (nodeOrder, gradientOrder, indicatorColors)
function TRB.Functions.Settings:ReconcileSharedIndicators(spec, defaultShared)
	if spec == nil or type(spec.colors) ~= "table" or type(spec.colors.shared) ~= "table" then
		return
	end
	if defaultShared == nil or type(defaultShared.nodeOrder) ~= "table" then
		return
	end

	local shared = spec.colors.shared
	local defaultGradientOrder = defaultShared.gradientOrder or {}
	local defaultIndicatorColors = defaultShared.indicatorColors or {}

	-- Which list the defaults keep each key in
	local listFor = {} ---@type table<string, string>
	for _, key in ipairs(defaultShared.nodeOrder) do
		listFor[key] = "nodeOrder"
	end
	for _, key in ipairs(defaultGradientOrder) do
		listFor[key] = "gradientOrder"
	end

	local seen = {} ---@type table<string, boolean>
	local result = { nodeOrder = {}, gradientOrder = {} } ---@type table<string, string[]>
	shared.indicatorColors = shared.indicatorColors or {}
	local indicatorColors = shared.indicatorColors
	-- A built-in that starts deleted stays deleted until it is added back, which saves false.
	if type(defaultShared.removed) == "table" then
		for key, isRemoved in pairs(defaultShared.removed) do
			if isRemoved == true and (type(shared.removed) ~= "table" or shared.removed[key] == nil) then
				shared.removed = type(shared.removed) == "table" and shared.removed or {}
				shared.removed[key] = true
			end
		end
	end
	local removed = type(shared.removed) == "table" and shared.removed or {}

	---Copies a saved list's not-yet-seen keys into the list the defaults assign them (or a copy's built-in)
	---to; a key the defaults don't know stays in the list it was saved in.
	---@param listName string
	local function Take(listName)
		if type(shared[listName]) ~= "table" then
			return
		end
		for _, key in ipairs(shared[listName]) do
			local indicator = indicatorColors[key]
			if not seen[key] and not removed[key] and not (indicator == nil and IsAddedIndicatorKey(key)) then
				seen[key] = true
				local copyOf = type(indicator) == "table" and indicator.copyOf or nil
				table.insert(result[listFor[copyOf or key] or listName], key)
			end
		end
	end

	Take("nodeOrder")
	Take("gradientOrder")

	---Appends the default keys the save never had, seeding their colors from the defaults.
	---@param defaultList string[]
	---@param target string
	local function Append(defaultList, target)
		for _, key in ipairs(defaultList) do
			if not seen[key] and not removed[key] then
				seen[key] = true
				table.insert(result[target], key)
				if shared.indicatorColors[key] == nil and defaultIndicatorColors[key] ~= nil then
					shared.indicatorColors[key] = TRB.Functions.Table:DeepCopy(defaultIndicatorColors[key])
				end
			end
		end
	end

	Append(defaultShared.nodeOrder, "nodeOrder")
	Append(defaultGradientOrder, "gradientOrder")

	local orphans = {}
	for key, indicator in pairs(indicatorColors) do
		if not seen[key] and type(indicator) == "table"
			and ((indicator.custom ~= nil and IsCustomIndicatorKey(key)) or (indicator.copyOf ~= nil and IsCopyIndicatorKey(key))) then
			orphans[#orphans + 1] = key
		end
	end
	table.sort(orphans, function(a, b)
		local aNumber, bNumber = tonumber(a:match("%d+$")), tonumber(b:match("%d+$"))
		if aNumber == bNumber then
			return a < b
		end
		return aNumber < bNumber
	end)
	for _, key in ipairs(orphans) do
		table.insert(result[listFor[indicatorColors[key].copyOf] or "nodeOrder"], key)
	end

	-- A copy takes its built-in's default modifiers it leaves unset, as the login's merge does for the built-in itself.
	for key, indicator in pairs(indicatorColors) do
		local defaultEntry = type(indicator) == "table" and indicator.copyOf ~= nil and IsCopyIndicatorKey(key)
			and defaultIndicatorColors[indicator.copyOf] or nil
		if defaultEntry ~= nil and type(defaultEntry.modifiers) == "table" then
			for modifier, value in pairs(defaultEntry.modifiers) do
				if type(indicator.modifiers) ~= "table" then
					indicator.modifiers = {}
				end
				if indicator.modifiers[modifier] == nil then
					indicator.modifiers[modifier] = value
				end
			end
		end
	end

	-- Refill in place: the options panel and spec caches hold on to these tables.
	for listName, keys in pairs(result) do
		if type(shared[listName]) == "table" then
			wipe(shared[listName])
		else
			shared[listName] = {}
		end
		for i, key in ipairs(keys) do
			shared[listName][i] = key
		end
	end
end

-- Default `colors.shared` per spec, keyed by compositeKey and kept for the session: the reconcile runs
-- once per stored profile plus twice on the live table at every login, and each class's defaults
-- factory builds the whole class. `false` marks a spec whose defaults define no shared indicators.
local sharedIndicatorDefaults = {} ---@type table<string, table|false>

---Returns a spec's default `colors.shared`, building and caching its whole class on first use.
---@param entry TRB.Data.SpecRegistryEntry
---@return table?
local function GetSharedIndicatorDefaults(entry)
	local cached = sharedIndicatorDefaults[entry.compositeKey]
	if cached ~= nil then
		return cached or nil
	end

	local options = TRB.Options and TRB.Options[entry.classModuleName]
	local classDefaults = nil
	if options ~= nil and type(options.LoadDefaultSettings) == "function" then
		local loaded = options.LoadDefaultSettings(false)
		classDefaults = loaded and loaded[entry.className] or nil
	end

	for _, specEntry in ipairs(TRB.Data.classRegistry[entry.className].specs) do
		local specDefaults = classDefaults and classDefaults[specEntry.specName] or nil
		local shared = nil
		if type(specDefaults) == "table" and type(specDefaults.colors) == "table" then
			shared = specDefaults.colors.shared
		end
		sharedIndicatorDefaults[specEntry.compositeKey] = shared or false
	end

	return sharedIndicatorDefaults[entry.compositeKey] or nil
end

---A spec's default `colors.shared`, shared across callers: deep copy anything written into settings.
---@param compositeKey string
---@return table?
function TRB.Functions.Settings:GetDefaultSharedIndicators(compositeKey)
	local entry = TRB.Data.specRegistry[compositeKey]
	if entry == nil then
		return nil
	end
	return GetSharedIndicatorDefaults(entry)
end

---Runs ReconcileSharedIndicators across every spec in a settings table.
---@param settings table? # The full addon settings table, or a profile shaped like one
function TRB.Functions.Settings:ReconcileAllSharedIndicators(settings)
	if settings == nil then
		return
	end

	for _, entry in pairs(TRB.Data.specRegistry) do
		local class = settings[entry.className]
		local spec = class ~= nil and class[entry.specName] or nil
		if type(spec) == "table" then
			TRB.Functions.Settings:ReconcileSharedIndicators(spec, GetSharedIndicatorDefaults(entry))
		end
	end
	-- It edits rows and lists in place.
	TRB.Functions.Color:InvalidateIndicatorPass()
end

---Sanitizes the saved node order of every multi-node bar in one spec's settings, so the per-tick
---GetOrderedNodeKeys reads can return it as is.
---@param specSettings table # One spec's settings
function TRB.Functions.Settings:SanitizeNodeOrders(specSettings)
	for _, definition in pairs(TRB.Classes.BarTypeRegistry:GetInstance():GetAll()) do
		if definition.nodeColors ~= nil then
			local colorSettings = definition:GetColors(specSettings)
			if colorSettings ~= nil then
				definition:SanitizeNodeOrder(colorSettings)
			end
		end
	end
end

---Runs SanitizeNodeOrders across every spec in a settings table.
---@param settings table? # The full addon settings table
function TRB.Functions.Settings:SanitizeAllNodeOrders(settings)
	if settings == nil then
		return
	end

	for _, entry in pairs(TRB.Data.specRegistry) do
		local class = settings[entry.className]
		local spec = class ~= nil and class[entry.specName] or nil
		if type(spec) == "table" then
			TRB.Functions.Settings:SanitizeNodeOrders(spec)
		end
	end
end

---Returns default bar text for the health bar
---@param classic boolean?
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultHealthBarTextSettings(classic)
	---@type TRB.Classes.Settings.DisplayTextEntry[]
	local textSettings = {
	}

	if classic then
		table.insert(textSettings, {
			useDefaultFontColor = false,
			useDefaultFontFace = false,
			useDefaultFontSize = false,
			useDefaultFontOutline = false,
			useDefaultFontShadow = false,
			enabled = true,
			name = L["PositionRight"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			text="$health/$healthMax $healthPercent%",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "RIGHT",
			fontJustifyHorizontalName = L["PositionRight"],
			fontSize=13,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = -2,
				yPos = 0,
				relativeTo = "RIGHT",
				relativeToName = L["PositionRight"],
				relativeToFrame = "HealthBar",
				relativeToFrameName = L["HealthBar"]
			}
		})
	else
		table.insert(textSettings, {
			useDefaultFontColor = false,
			useDefaultFontFace = false,
			useDefaultFontSize = false,
			useDefaultFontOutline = false,
			useDefaultFontShadow = false,
			enabled = true,
			name = L["PositionLeft"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			text="$healthPercent%",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "LEFT",
			fontJustifyHorizontalName = L["PositionLeft"],
			fontSize=14,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = 2,
				yPos = 0,
				relativeTo = "LEFT",
				relativeToName = L["PositionLeft"],
				relativeToFrame = "HealthBar",
				relativeToFrameName = L["HealthBar"]
			}
		})
		table.insert(textSettings, {
			useDefaultFontColor = false,
			useDefaultFontFace = false,
			useDefaultFontSize = false,
			useDefaultFontOutline = false,
			useDefaultFontShadow = false,
			enabled = true,
			name = L["PositionRight"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			text="$health",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "RIGHT",
			fontJustifyHorizontalName = L["PositionRight"],
			fontSize=14,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = -2,
				yPos = 0,
				relativeTo = "RIGHT",
				relativeToName = L["PositionRight"],
				relativeToFrame = "HealthBar",
				relativeToFrameName = L["HealthBar"]
			}
		})
	end
	return TRB.Functions.Settings:ApplySharedFontDefaultsToBarTextEntries(textSettings)
end


---Returns default global bar text
---@param classic boolean?
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultGlobalBarTextSettings(classic)
	---@type TRB.Classes.Settings.DisplayTextEntry[]
	local textSettings = {
		{
			enabled = false,
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			useDefaultFontFace = false,
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			fontJustifyHorizontalName = "Center",
			text = "{$inCombatTime}[$inCombatTime]",
			useDefaultFontColor = false,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			name = "Combat Time",
			position = {
				relativeToName = "Center",
				relativeTo = "CENTER",
				xPos = -400,
				relativeToFrameName = "Screen",
				yPos = -200,
				relativeToFrame = "UIParent",
			},
			fontJustifyHorizontal = "CENTER",
			useDefaultFontSize = false,
			useDefaultFontOutline = false,
			useDefaultFontShadow = false,
			color = {
				color = "fffe7878",
			},
			fontSize = 48,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
		},
	}

	local extraTextSettings = TRB.Functions.Settings:LoadDefaultHealthBarTextSettings(classic)

	for x = 1, #extraTextSettings do
		table.insert(textSettings, extraTextSettings[x])
	end

	-- Other Bars timers, one readout each. Feign Death is Hunter-only and lives in those specs' own bar
	-- text instead, so it is absent here. Existing users get these through the otherBarsText migration --
	-- keep the two lists in step, or they will be seeded twice. The GCD's ships disabled: its bar is thin
	-- and recycles every ~1.5s, so the readout is seeded ready to turn on rather than on by default.
	table.insert(textSettings, TRB.Functions.Settings:LoadDefaultOtherBarTextSettings("GcdBar", L["ResourceGcd"], "$gcdDurationRemaining", "RIGHT", 10, false))
	table.insert(textSettings, TRB.Functions.Settings:LoadDefaultOtherBarTextSettings("FatigueBar", L["ResourceFatigue"], "$fatigueDurationRemaining", "CENTER", 12))
	table.insert(textSettings, TRB.Functions.Settings:LoadDefaultOtherBarTextSettings("BreathBar", L["ResourceBreath"], "$breathDurationRemaining", "CENTER", 12))

	-- Existing users get these through SeedSwingTimersText.
	for _, entry in ipairs(TRB.Functions.Settings:LoadDefaultSwingTimerBarTextSettings()) do
		table.insert(textSettings, entry)
	end

	for _, entry in ipairs(TRB.Functions.Settings:LoadDefaultPetBarTextSettings()) do
		table.insert(textSettings, entry)
	end

	-- Existing users get these through SeedSkyridingBarsText.
	for _, entry in ipairs(TRB.Functions.Settings:LoadDefaultSkyridingBarTextSettings()) do
		table.insert(textSettings, entry)
	end

	-- Existing users get these through SeedTotemBarsText. Without a global scope the specs carry their own.
	if TRB.Classes.BarTypeRegistry:HasGlobalTotems() then
		for _, entry in ipairs(TRB.Functions.Settings:LoadDefaultTotemBarTextSettings()) do
			table.insert(textSettings, entry)
		end
	end

	textSettings = TRB.Functions.Settings:ApplySharedFontDefaultsToBarTextEntries(textSettings)

	-- We don't want to apply shared font defaults to cast bar text settings because they have their own defaults that are different from the global defaults
	local castBarTextSettings = TRB.Functions.Settings:LoadDefaultCastBarTextSettings()

	for x = 1, #castBarTextSettings do
		table.insert(textSettings, castBarTextSettings[x])
	end

	-- Target and Focus Cast Bar text carries its own font sizes too. Existing users get it through the
	-- targetCastBarText and focusCastBarText migrations.
	for _, entry in ipairs(TRB.Functions.Settings:LoadDefaultTargetCastBarTextSettings()) do
		table.insert(textSettings, entry)
	end
	for _, entry in ipairs(TRB.Functions.Settings:LoadDefaultFocusCastBarTextSettings()) do
		table.insert(textSettings, entry)
	end
	for _, entry in ipairs(TRB.Functions.Settings:LoadDefaultPetCastBarTextSettings()) do
		table.insert(textSettings, entry)
	end
	return textSettings
end

---Returns default bar text for the Cast Bar
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultCastBarTextSettings()
	---@type TRB.Classes.Settings.DisplayTextEntry[]
	local textSettings = {
		{
			useDefaultFontColor = true,
			useDefaultFontFace = true,
			useDefaultFontSize = false,
			useDefaultFontOutline = true,
			useDefaultFontShadow = true,
			enabled = true,
			name = L["PositionLeft"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = true,
			maxWidthPercent = 75,
			text = "$castSpellName",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "LEFT",
			fontJustifyHorizontalName = L["PositionLeft"],
			fontSize = 18,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = 6,
				yPos = 0,
				relativeTo = "LEFT",
				relativeToName = L["PositionLeft"],
				relativeToFrame = "CastBar",
				relativeToFrameName = L["CastBar"]
			}
		},
		{
			useDefaultFontColor = true,
			useDefaultFontFace = true,
			useDefaultFontSize = true,
			useDefaultFontOutline = true,
			useDefaultFontShadow = true,
			enabled = true,
			name = L["PositionRight"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			text = "{$castTime>0}[{$castPushback>0}[||cFFFF00FF$castPushback||r + ]$castTimeRemaining / $castTime]",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "RIGHT",
			fontJustifyHorizontalName = L["PositionRight"],
			fontSize = 14,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = -2,
				yPos = 0,
				relativeTo = "RIGHT",
				relativeToName = L["PositionRight"],
				relativeToFrame = "CastBar",
				relativeToFrameName = L["CastBar"]
			}
		},
		{
			useDefaultFontColor = false,
			useDefaultFontFace = true,
			useDefaultFontSize = false,
			useDefaultFontOutline = true,
			useDefaultFontShadow = true,
			enabled = true,
			name = L["PositionBottomRight"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			text = "$castLatencyMs",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "RIGHT",
			fontJustifyHorizontalName = L["PositionRight"],
			fontSize = 10,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFF0000" },
			position = {
				xPos = -2,
				yPos = 2,
				relativeTo = "BOTTOMRIGHT",
				relativeToName = L["PositionBottomRight"],
				relativeToFrame = "CastBar",
				relativeToFrameName = L["CastBar"]
			}
		}
	}

	return textSettings
end

---Returns default bar text for a secondary mana bar (used by DPS casters like Shadow Priest, Balance Druid, Elemental Shaman)
---@param classic boolean?
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:LoadDefaultManaBarTextSettings(classic)
	---@type TRB.Classes.Settings.DisplayTextEntry[]
	local textSettings = {}

	if classic then
		table.insert(textSettings, {
			useDefaultFontColor = false,
			useDefaultFontFace = false,
			useDefaultFontSize = false,
			useDefaultFontOutline = false,
			useDefaultFontShadow = false,
			enabled = true,
			name = L["PositionRight"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			text="$mana/$manaMax $manaPercent%",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "RIGHT",
			fontJustifyHorizontalName = L["PositionRight"],
			fontSize=13,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = -2,
				yPos = 0,
				relativeTo = "RIGHT",
				relativeToName = L["PositionRight"],
				relativeToFrame = "ManaBar",
				relativeToFrameName = L["ManaBar"]
			}
		})
	else
		table.insert(textSettings, {
			useDefaultFontColor = false,
			useDefaultFontFace = false,
			useDefaultFontSize = false,
			useDefaultFontOutline = false,
			useDefaultFontShadow = false,
			enabled = true,
			name = L["PositionLeft"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			text="$manaPercent%",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "LEFT",
			fontJustifyHorizontalName = L["PositionLeft"],
			fontSize=14,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = 2,
				yPos = 0,
				relativeTo = "LEFT",
				relativeToName = L["PositionLeft"],
				relativeToFrame = "ManaBar",
				relativeToFrameName = L["ManaBar"]
			}
		})
		table.insert(textSettings, {
			useDefaultFontColor = false,
			useDefaultFontFace = false,
			useDefaultFontSize = false,
			useDefaultFontOutline = false,
			useDefaultFontShadow = false,
			enabled = true,
			name = L["PositionRight"],
			guid = TRB.Functions.String:Guid(),
			constrainToParent = false,
			maxWidthPercent = 100,
			text="$mana",
			fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
			fontJustifyHorizontal = "RIGHT",
			fontJustifyHorizontalName = L["PositionRight"],
			fontSize=14,
			fontOutline = "OUTLINE",
			fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
			color = { color = "FFFFFFFF" },
			position = {
				xPos = -2,
				yPos = 0,
				relativeTo = "RIGHT",
				relativeToName = L["PositionRight"],
				relativeToFrame = "ManaBar",
				relativeToFrameName = L["ManaBar"]
			}
		})
	end
	return TRB.Functions.Settings:ApplySharedFontDefaultsToBarTextEntries(textSettings)
end


---@alias trbIncludeResourceType
---| '"resource"' # Generic $resource centered
---| '"mana"' # $mana% left, $mana / $manaMax right on Resource Bar
---| '"manaBar"' # $mana% left, $mana right on Mana Bar

---Adds default bar text that is used globally
---@param includeResourceType trbIncludeResourceType?
---@param classic boolean?
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Functions.Settings:GlobalLoadDefaultBarTextSettings(includeResourceType, classic)
	---@type TRB.Classes.Settings.DisplayTextEntry[]
	local textSettings = {}

	local relativeToFrame = "Resource"
	local relativeToFrameName = L["MainResourceBar"]
	if includeResourceType == "manaBar" then
		relativeToFrame = "ManaBar"
		relativeToFrameName = L["ManaBar"]
	end

	if includeResourceType == "resource" then
		if classic then
			table.insert(textSettings, {
				useDefaultFontColor = false,
				useDefaultFontFace = false,
				useDefaultFontSize = false,
				useDefaultFontOutline = false,
				useDefaultFontShadow = false,
				enabled = true,
				name = L["PositionRight"],
				guid = TRB.Functions.String:Guid(),
				constrainToParent = false,
				maxWidthPercent = 100,
				text="{$casting}[#casting$casting+]$resource",
				fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
				fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
				fontJustifyHorizontal = "RIGHT",
				fontJustifyHorizontalName = L["PositionRight"],
				fontSize=20,
				fontOutline = "OUTLINE",
				fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
				color = { color = "FFFFFFFF" },
				position = {
					xPos = -2,
					yPos = 0,
					relativeTo = "RIGHT",
					relativeToName = L["PositionRight"],
					relativeToFrame = "Resource",
					relativeToFrameName = L["MainResourceBar"]
				}
			})
		else
			table.insert(textSettings,
			{
				useDefaultFontColor = false,
				useDefaultFontFace = false,
				useDefaultFontSize = false,
				useDefaultFontOutline = false,
				useDefaultFontShadow = false,
				enabled = true,
				name = L["PositionMiddle"],
				guid = TRB.Functions.String:Guid(),
				constrainToParent = false,
				maxWidthPercent = 100,
				text="$resource",
				fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
				fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
				fontJustifyHorizontal = "CENTER",
				fontJustifyHorizontalName = L["PositionCenter"],
				fontSize=16,
				fontOutline = "OUTLINE",
				fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
				color = { color = "FFFFFFFF" },
				position = {
					xPos = 0,
					yPos = 0,
					relativeTo = "CENTER",
					relativeToName = L["PositionCenter"],
					relativeToFrame = "Resource",
					relativeToFrameName = L["MainResourceBar"]
				}
			})
		end
	elseif includeResourceType == "mana" or includeResourceType == "manaBar" then
		if classic then
			table.insert(textSettings, {
				useDefaultFontColor = false,
				useDefaultFontFace = false,
				useDefaultFontSize = false,
				useDefaultFontOutline = false,
				useDefaultFontShadow = false,
				enabled = true,
				name = L["PositionRight"],
				guid = TRB.Functions.String:Guid(),
				constrainToParent = false,
				maxWidthPercent = 100,
				text="{$casting}[#casting$casting+]$mana/$manaMax $manaPercent%",
				fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
				fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
				fontJustifyHorizontal = "RIGHT",
				fontJustifyHorizontalName = L["PositionRight"],
				fontSize=16,
				fontOutline = "OUTLINE",
				fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
				color = { color = "FFFFFFFF" },
				position = {
					xPos = -2,
					yPos = 0,
					relativeTo = "RIGHT",
					relativeToName = L["PositionRight"],
					relativeToFrame = relativeToFrame,
					relativeToFrameName = relativeToFrameName
				}
			})
		else
			table.insert(textSettings,
			{
				useDefaultFontColor = false,
				useDefaultFontFace = false,
				useDefaultFontSize = false,
				useDefaultFontOutline = false,
				useDefaultFontShadow = false,
				enabled = true,
				name = L["PositionLeft"],
				guid = TRB.Functions.String:Guid(),
				constrainToParent = false,
				maxWidthPercent = 100,
				text="$manaPercent%",
				fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
				fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
				fontJustifyHorizontal = "LEFT",
				fontJustifyHorizontalName = L["PositionLeft"],
				fontSize=16,
				fontOutline = "OUTLINE",
				fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
				color = { color = "FFFFFFFF" },
				position = {
					xPos = 2,
					yPos = 0,
					relativeTo = "LEFT",
					relativeToName = L["PositionLeft"],
					relativeToFrame = relativeToFrame,
					relativeToFrameName = relativeToFrameName
				}
			})
			table.insert(textSettings, {
				useDefaultFontColor = false,
				useDefaultFontFace = false,
				useDefaultFontSize = false,
				useDefaultFontOutline = false,
				useDefaultFontShadow = false,
				enabled = true,
				name = L["PositionRight"],
				guid = TRB.Functions.String:Guid(),
				constrainToParent = false,
				maxWidthPercent = 100,
				text="$mana",
				fontFace = TRB.Data.constants.defaultSettings.fonts.fontFace,
				fontFaceName = TRB.Data.constants.defaultSettings.fonts.fontFaceName,
				fontJustifyHorizontal = "RIGHT",
				fontJustifyHorizontalName = L["PositionRight"],
				fontSize=16,
				fontOutline = "OUTLINE",
				fontShadow = { enabled = false, color = "FF000000", xOffset = 1, yOffset = -1 },
				color = { color = "FFFFFFFF" },
				position = {
					xPos = -2,
					yPos = 0,
					relativeTo = "RIGHT",
					relativeToName = L["PositionRight"],
					relativeToFrame = relativeToFrame,
					relativeToFrameName = relativeToFrameName
				}
			})
		end
	end

	return TRB.Functions.Settings:ApplySharedFontDefaultsToBarTextEntries(textSettings)
end

-- Moves whenever settings may have been edited in place, so what a render path kept from them is read again.
local editEpoch = 0
local editOptionsFrame = nil
local editWasOpen = false

---A number that differs from an earlier call's when the options window or its color picker, which outlives the
---window, was open at any point since. Both edit settings in place.
---@return integer
function TRB.Functions.Settings:GetEditEpoch()
	local optionsFrame = TRB.Frames.optionsFrame
	if optionsFrame ~= editOptionsFrame then
		editOptionsFrame = optionsFrame
		editEpoch = editEpoch + 1
		if optionsFrame ~= nil then
			optionsFrame:HookScript("OnShow", function()
				editEpoch = editEpoch + 1
			end)
		end
	end
	local isOpen = (optionsFrame ~= nil and optionsFrame:IsShown() == true) or (ColorPickerFrame ~= nil and ColorPickerFrame:IsShown() == true)
	if isOpen or editWasOpen then
		editEpoch = editEpoch + 1
	end
	editWasOpen = isOpen
	return editEpoch
end
