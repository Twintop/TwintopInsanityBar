local addonName, TRB = ...
TRB.Functions = TRB.Functions or {}
TRB.Functions.Bootstrap = {}

-- The addon's load sequence, shared by every class module. A class runtime module registers itself
-- once (see RegisterClassModule) and Core does the rest: settings load/merge/migrate at ADDON_LOADED,
-- saving at PLAYER_LOGOUT, the deferred first-time setup (spell data, options panel,
-- bar construction) once the character is known, and the spec re-switch on spec/talent changes.
--
-- Only the module for the player's class ever registers (each module returns early otherwise), so
-- there is exactly one registration per session.

---@class TRB.Functions.Bootstrap.ClassModule
---@field classId integer
---@field specCache table<string, TRB.Classes.SpecCache> # The module's spec cache table, keyed by composite key
---@field FillSpecializationCache fun() # Builds specCache from TRB.Data.settings after they are loaded
---@field SwitchSpec fun() # Rebuilds everything for the active spec (spell data, lookups, bars)
---@field ConstructResourceBar fun(settings: table) # Reconstructs the bars for the given spec settings
---@field fillSpellData fun()[]? # Spell data fillers to run once during the deferred setup, before the first SwitchSpec (a module may fill inside SwitchSpec instead and leave this empty)
---@field OnSettingsLoaded fun(settings: table)? # After the settings are merged and migrated: seed class-specific bar text, run one-shot migrations
---@field OnBeforeReady fun()? # Runs synchronously the moment the deferred setup is scheduled (e.g. initialize class state the setup relies on)
---@field OnReady fun()? # Runs at the end of the deferred setup, after the shared enable prompts (e.g. show a class bar's own enable prompt)
---@field extraEvents string[]? # Additional events to register on the bootstrap frame; delivered to OnEvent
---@field OnEvent fun(event: string, ...): boolean? # Sees every event first; return true to consume it (the shared handling is skipped)

local registeredModule = nil
local eventFrame = CreateFrame("Frame")

-- A loading screen, a spec change, or a talent change re-runs SwitchSpec.
local switchSpecEvents = { PLAYER_ENTERING_WORLD = true, PLAYER_SPECIALIZATION_CHANGED = true, TRAIT_CONFIG_UPDATED = true }
for _, talentEvent in ipairs(TRB.Flavor.talentEvents) do
	switchSpecEvents[talentEvent] = true
end

-- The save as it was read, until it is loaded. Only one from before profiles needs this copy: loading changes the save in
-- place, but the profiles in it stay as they were, and every login starts from them.
---@type table?
local savedWithoutProfiles = nil

local SLASH_COMMANDS = { "/twintop", "/tt", "/tib", "/tit", "/ttib", "/ttit", "/trb", "/trt", "/ttrt", "/ttrb" }

---Loads, migrates and merges the saved variables into TRB.Data.settings for the registered class.
---@param module TRB.Functions.Bootstrap.ClassModule
---@param classEntry TRB.Data.ClassRegistryEntry
local function LoadSettings(module, classEntry)
	local options = TRB.Options[classEntry.classModuleName]
	TRB.Flavor.ResolveSavedVariables()
	local saved = TRB.Flavor.GetSavedVariables()
	savedWithoutProfiles = saved ~= nil and saved.profiles == nil and TRB.Functions.Table:DeepCopy(saved) or nil

	if saved and TRB.Functions.Table:Length(saved) > 0 then
		TRB.Functions.Profiles:ReplaceSavedWithResolvedPieces(saved)
		TRB.Functions.Settings:PortForwardSettings()

		local settings = options.LoadDefaultSettings(false)
		local savedClass = saved[classEntry.className]

		-- A spec the user never initialized (no displayText in the saved data) starts from the full default bar text,
		-- marked as such; every other spec keeps whatever the saved list holds, even an empty one.
		local fullDefaults = nil
		for _, specEntry in ipairs(classEntry.specs) do
			local savedSpec = savedClass and savedClass[specEntry.specName]
			if savedSpec == nil or savedSpec.displayText == nil then
				fullDefaults = fullDefaults or options.LoadDefaultSettings(true)[classEntry.className]
				settings[classEntry.className][specEntry.specName].displayText = fullDefaults[specEntry.specName].displayText
			end
		end

		-- Clear core barText defaults before merge so the user's saved list (even if empty)
		-- takes precedence. Only skip when no saved core displayText exists (first-run seeding).
		if saved.core and saved.core.displayText and saved.core.displayText.barText then
			settings.core.displayText.barText = {}
		end
		-- Same for the visibility presets: the saved list is the whole list, so a deleted preset stays deleted.
		if saved.core and saved.core.visibilityPresets then
			settings.core.visibilityPresets = {}
		end
		TRB.Data.settings = TRB.Functions.Table:Merge(settings, saved)
		TRB.Data.settings = TRB.Functions.Settings:CleanupSettings(TRB.Data.settings)

		-- One-shot manual migrations the flavor keeps behind settings.manualUpdateChecks.
		if TRB.Flavor.RunManualUpdateChecks ~= nil then
			TRB.Flavor.RunManualUpdateChecks(TRB.Data.settings, classEntry)
		end
	else
		TRB.Data.settings = options.LoadDefaultSettings(true)
	end

	-- Only Global Options' bars here: each class is linked once its own defaults, which add the shared bars, are merged in.
	TRB.Functions.Settings:AutoLinkGlobalVisibilityPresets(TRB.Data.settings)

	if module.OnSettingsLoaded ~= nil then
		module.OnSettingsLoaded(TRB.Data.settings)
	end

	module.FillSpecializationCache()

	for i, command in ipairs(SLASH_COMMANDS) do
		_G["SLASH_TWINTOP" .. i] = command
	end
end

---The deferred first-time setup: fill spell data, switch to the active spec, build the
---options panel and construct the bars. Delayed a little to let other addons register their media.
---@param module TRB.Functions.Bootstrap.ClassModule
---@param classEntry TRB.Data.ClassRegistryEntry
local function StartDeferredSetup(module, classEntry)
	TRB.Details.addonData.optionsPanelStarted = true
	if module.OnBeforeReady ~= nil then
		module.OnBeforeReady()
	end

	-- Delay creation a bit so other addons' media is registered before the bars first draw.
	C_Timer.After(0, function()
		C_Timer.After(1, function()
			local options = TRB.Options[classEntry.classModuleName]

			for _, fill in ipairs(module.fillSpellData or {}) do
				fill()
			end

			TRB.Data.barConstructedForSpec = nil
			module.SwitchSpec()
			TRB.Functions.CooldownManager:RelinkActiveConditions()
			TRB.Functions.Aura:RefreshConditionSpells()

			options.ConstructOptionsPanel(module.specCache)

			-- Reconstruct just in case
			local constructedFor = TRB.Data.barConstructedForSpec
			if constructedFor and module.specCache[constructedFor] and module.specCache[constructedFor].settings then
				module.ConstructResourceBar(module.specCache[constructedFor].settings)
			end

			TRB.Functions.Class:EventRegistration()
			TRB.Functions.News:Init()
			TRB.Functions.Skyriding:ShowEnablePrompt()
			TRB.Functions.Totems:ShowEnablePrompt()
			if module.OnReady ~= nil then
				module.OnReady()
			end
			TRB.Details.addonData.optionsPanelFinished = true
		end)
	end)
end

---Says in chat that the settings didn't load, when they didn't.
---@return boolean # Whether the addon is off for the session because of it
function TRB.Functions.Bootstrap:WarnNotLoaded()
	if TRB.Details.addonData.loaded then
		return false
	end
	print(TRB.Localization["SettingsNotLoadedChatMessage"])
	return true
end

local warnedNotLoaded = false

local function OnEvent(_, event, arg1, ...)
	-- Wrong game version for this build: halt before anything reads or writes settings.
	if TRB.Functions.VersionGate:IsBlocked() then
		return
	end

	if event == "PLAYER_SPECIALIZATION_CHANGED" and arg1 ~= "player" then
		return
	end

	if TRB.Data.character.classId == nil or TRB.Data.character.classId == 0 then
		_, _, TRB.Data.character.classId = UnitClass("player")
	end

	if TRB.Data.character.specId == nil or TRB.Data.character.specId == 0 then
		TRB.Data.character.specId = TRB.Flavor.GetSpecializationIndex() or 0
	end

	local module = registeredModule
	if module == nil or TRB.Data.character.classId ~= module.classId then
		return
	end

	if module.OnEvent ~= nil and module.OnEvent(event, arg1, ...) == true then
		return
	end

	local classEntry = TRB.Data.classRegistryByIds[module.classId]

	if event == "ADDON_LOADED" and arg1 == addonName then
		if not TRB.Details.addonData.loaded then
			LoadSettings(module, classEntry)
			-- Stays off after an error in there, so that nothing runs on half-loaded settings or saves them.
			TRB.Details.addonData.loaded = true
			savedWithoutProfiles = nil
		end
	elseif event == "PLAYER_ENTERING_WORLD" and not warnedNotLoaded then
		warnedNotLoaded = true
		TRB.Functions.Bootstrap:WarnNotLoaded()
	end

	if event == "PLAYER_LOGOUT" then
		-- A save that failed to load goes back with every setting, and with the flavor's stamp that loading takes off.
		local settings = TRB.Details.addonData.loaded and TRB.Data.settings or savedWithoutProfiles or TRB.Flavor.GetSavedVariables()
		if settings ~= nil then
			TRB.Flavor.WriteSavedVariables(settings)
		end
	end

	if TRB.Details.addonData.loaded and TRB.Data.character.specId > 0 then
		if not TRB.Details.addonData.optionsPanelStarted then
			StartDeferredSetup(module, classEntry)
		end

		if TRB.Details.addonData.optionsPanelFinished and switchSpecEvents[event] then
			TRB.Functions.Bar:QueueRenderTransition("eventPreSwitch", 0.8)
			C_Timer.After(0, function()
				C_Timer.After(0.1, function()
					module.SwitchSpec()
					TRB.Functions.CooldownManager:RelinkActiveConditions()
					TRB.Functions.Aura:RefreshConditionSpells()
				end)
			end)
		end
	end
end

---Registers the player's class runtime module and starts the load sequence for it.
---@param module TRB.Functions.Bootstrap.ClassModule
function TRB.Functions.Bootstrap:RegisterClassModule(module)
	assert(registeredModule == nil, "TwintopInsanityBar: a class module is already registered with the bootstrap")
	assert(type(module.classId) == "number" and TRB.Data.classRegistryByIds[module.classId] ~= nil, "TwintopInsanityBar: bootstrap registration for an unknown class")
	assert(type(module.FillSpecializationCache) == "function" and type(module.SwitchSpec) == "function" and type(module.ConstructResourceBar) == "function" and type(module.specCache) == "table",
		"TwintopInsanityBar: bootstrap registration is missing a required field")
	registeredModule = module

	eventFrame:RegisterEvent("ADDON_LOADED")
	eventFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
	eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
	eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
	eventFrame:RegisterEvent("PLAYER_LOGOUT") -- Fired when about to log out
	for _, talentEvent in ipairs(TRB.Flavor.talentEvents) do
		eventFrame:RegisterEvent(talentEvent)
	end
	for _, extraEvent in ipairs(module.extraEvents or {}) do
		eventFrame:RegisterEvent(extraEvent)
	end
	eventFrame:SetScript("OnEvent", OnEvent)
end
