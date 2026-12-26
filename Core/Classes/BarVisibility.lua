local _, TRB = ...
-- Inside the 20Hz tick these reuse player/pet curve results until the next power or health event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent
local UnitHealthPercent = TRB.Functions.CurveMemo.UnitHealthPercent
TRB.Classes = TRB.Classes or {}
TRB.Functions = TRB.Functions or {}
-- The flavor's shapeshift form conditions; every descriptor is declared before this file loads.
local FORM_CONDITIONS = TRB.Classes.SpecDescriptor:GetFormConditions()
-- Hard-hide form conditions that stay with a specialization's bar, so Global Options and presets only ever add to them.
local OWN_FORM_KEYS = {}
-- displayBar flags that only settings from before that still have.
local OLD_FORM_FLAGS = {}
for _, group in ipairs(TRB.Classes.SpecDescriptor:GetFormConditionGroups()) do
	if group.staysWithBar then
		for _, key in ipairs(group.keys) do
			OWN_FORM_KEYS[key] = true
		end
		for _, flag in ipairs(group.oldFlags or {}) do
			OLD_FORM_FLAGS[flag] = true
		end
	end
end

---@class TRB.Classes.BarVisibilityContext
---@field force boolean # Whether to force-hide all bars (e.g., spec switch or render transition)
---@field specSupported boolean # Whether the current spec is enabled in addon settings
---@field inCombat boolean # Whether the player is currently in combat
---@field inVehicle boolean # Whether the player is currently in a vehicle
---@field inPetBattle boolean # Whether the player is currently in a pet battle
---@field onTaxi boolean # Whether the player is currently on a flight path
---@field isDead boolean # Whether the player is currently dead or a ghost
---@field hasTarget boolean # Whether the player has a target selected
---@field targetIsFriendly boolean # Whether the current target is friendly
---@field targetIsEnemy boolean # Whether the current target is unfriendly
---@field isMountedAny boolean # Whether the player is currently mounted (any mount)
---@field isMountedGround boolean # Whether the player is mounted and on the ground (not flying, any mount type)
---@field isMountedFlying boolean # The Hide list's Steady Flight: the same as isSteadyFlight
---@field isSkyriding boolean # Whether the player is mounted on a skyriding-capable mount in a skyriding-enabled area
---@field isSkyridingFlying boolean # Whether the player is actively skyriding (mounted, canGlide, and flying)
---@field isNotSkyriding boolean # Whether isSkyriding is false; the Skyriding bars read their own, from canGlide alone
---@field isSteadyFlight boolean # Whether the player is on a flying mount, not skyriding, somewhere flying works, on the ground or in the air
---@field isSteadyFlightFlying boolean # Whether the player is mounted, flying, and not skyriding
---@field inGroup boolean # Whether the player is in a group (party or raid)
---@field inRaid boolean # Whether the player is in a raid group
---@field inInstance boolean # Whether the player is in any instance (dungeon, raid, scenario, arena, battleground)
---@field inDungeon boolean # Whether the player is in a 5-man dungeon instance
---@field inRaidInstance boolean # Whether the player is in a raid instance
---@field inBattleground boolean # Whether the player is in a battleground
---@field inArena boolean # Whether the player is in an arena
---@field inDelve boolean # Whether the player is in a delve (scenario with isDelve flag)
---@field isPvpFlagged boolean # Whether the player is PVP flagged
---@field isWarMode boolean # Whether War Mode is enabled
---@field isPetAlive boolean # Whether the player's pet is out and alive
---@field isPetDead boolean # Whether the player's pet is out and dead
---@field isPetMissing boolean # Whether the player has no pet out
---@field isTotemActive boolean # Whether any totem slot holds a totem that hasn't run out
---@field isTotemMissing boolean # Whether no totem slot does
TRB.Classes.BarVisibilityContext = {}
TRB.Classes.BarVisibilityContext.__index = TRB.Classes.BarVisibilityContext

---Creates a new BarVisibilityContext with explicit values.
---@param params table # Table of context fields
---@return TRB.Classes.BarVisibilityContext
function TRB.Classes.BarVisibilityContext:New(params)
	local self = setmetatable({}, TRB.Classes.BarVisibilityContext)
	params = params or {}
	self.force = params.force or false
	self.specSupported = params.specSupported or false
	self.inCombat = params.inCombat or false
	self.inVehicle = params.inVehicle or false
	self.inPetBattle = params.inPetBattle or false
	self.onTaxi = params.onTaxi or false
	self.isDead = params.isDead or false
	self.hasTarget = params.hasTarget or false
	self.targetIsFriendly = params.targetIsFriendly or false
	self.targetIsEnemy = params.targetIsEnemy or false
	self.isMountedAny = params.isMountedAny or false
	self.isMountedGround = params.isMountedGround or false
	self.isMountedFlying = params.isMountedFlying or false
	self.isSkyriding = params.isSkyriding or false
	self.isSkyridingFlying = params.isSkyridingFlying or false
	self.isNotSkyriding = params.isNotSkyriding or false
	self.isSteadyFlight = params.isSteadyFlight or false
	self.isSteadyFlightFlying = params.isSteadyFlightFlying or false
	self.inGroup = params.inGroup or false
	self.inRaid = params.inRaid or false
	self.inInstance = params.inInstance or false
	self.inDungeon = params.inDungeon or false
	self.inRaidInstance = params.inRaidInstance or false
	self.inBattleground = params.inBattleground or false
	self.inArena = params.inArena or false
	self.inDelve = params.inDelve or false
	self.isPvpFlagged = params.isPvpFlagged or false
	self.isWarMode = params.isWarMode or false
	for _, condition in ipairs(FORM_CONDITIONS) do
		self[condition.key] = params[condition.key] or false
	end
	self.isPetAlive = params.isPetAlive or false
	self.isPetDead = params.isPetDead or false
	self.isPetMissing = params.isPetMissing or false
	self.isTotemActive = params.isTotemActive or false
	self.isTotemMissing = params.isTotemMissing or false
	return self
end

---Reads current game state into an existing context, overwriting every field exactly as New would set it.
---@param target TRB.Classes.BarVisibilityContext # The context to fill
---@param force boolean # Force-hide flag from the caller
---@return TRB.Classes.BarVisibilityContext
function TRB.Classes.BarVisibilityContext:FillFromGameState(target, force)
	local hasTarget = UnitExists("target") == true
	local targetIsFriendly = false
	local targetIsEnemy = false
	if hasTarget then
		targetIsFriendly = UnitIsFriend("player", "target") == true
		targetIsEnemy = UnitCanAttack("player", "target") == true
	end

	local isFlying = IsFlying()
	-- Only a skyriding client glides, and a client without skyriding may have no GetGlidingInfo.
	local isGliding = TRB.Flavor.skyriding ~= nil and C_PlayerInfo.GetGlidingInfo() or false
	local isMountedAny = TRB.Data.character.isMounted or false
	local canSkyriding = TRB.Data.character.isSkyriding or false
	local isMountedGround = isMountedAny and not isFlying and not isGliding
	local isSkyriding = isMountedAny and canSkyriding
	local isSkyridingFlying = isMountedAny and canSkyriding and isFlying
	local isSteadyFlight = isMountedAny and not canSkyriding and TRB.Data.character.isFlyingMount == true and (isFlying or IsFlyableArea())
	local isSteadyFlightFlying = isMountedAny and isFlying and not canSkyriding
	local isMountedFlying = isSteadyFlight
	local onTaxi = TRB.Data.character.onTaxi
	if onTaxi == nil then
		onTaxi = UnitOnTaxi("player") or false
	end

	local isDead = UnitIsDeadOrGhost("player") or false
	local petState = TRB.Data.snapshotData and TRB.Data.snapshotData.attributes.petState or "none"

	-- Shapeshift forms only exist for a class whose display follows them (descriptor `forms`); the
	-- class module keeps currentShapeshiftForm up to date.
	local activeDescriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	local form = nil
	if activeDescriptor ~= nil and activeDescriptor.forms ~= nil then
		form = TRB.Data.character.currentShapeshiftForm or activeDescriptor.forms.defaultForm
	end

	-- Instance type: cached on ZONE_CHANGED_NEW_AREA
	local instanceType = TRB.Data.character.instanceType or "none"
	local inDungeon = (instanceType == "party")
	local inRaidInstance = (instanceType == "raid")
	local inBattleground = (instanceType == "pvp")
	local inArena = (instanceType == "arena")
	local inInstance = (inDungeon or inRaidInstance or inBattleground or inArena or instanceType == "scenario")

	-- Delves are scenarios with the isDelve flag set in ScenarioInfo
	local inDelve = false
	if instanceType == "scenario" then
		local scenarioInfo = C_ScenarioInfo.GetScenarioInfo()
		if scenarioInfo and scenarioInfo.type == 8 then
			inDelve = true
		end
	end

	target.force = force or false
	target.specSupported = TRB.Data.specSupported or false
	target.inCombat = TRB.Data.character.inCombat or false
	target.inVehicle = TRB.Data.character.inVehicle or false
	target.inPetBattle = TRB.Data.character.inPetBattle or false
	target.onTaxi = onTaxi or false
	target.isDead = isDead or false
	target.hasTarget = hasTarget
	target.targetIsFriendly = targetIsFriendly
	target.targetIsEnemy = targetIsEnemy
	target.isMountedAny = isMountedAny or false
	target.isMountedGround = isMountedGround or false
	target.isMountedFlying = isMountedFlying or false
	target.isSkyriding = isSkyriding or false
	target.isSkyridingFlying = isSkyridingFlying or false
	target.isNotSkyriding = not isSkyriding
	target.isSteadyFlight = isSteadyFlight or false
	target.isSteadyFlightFlying = isSteadyFlightFlying or false
	target.inGroup = IsInGroup() or false
	target.inRaid = IsInRaid() or false
	target.inInstance = inInstance
	target.inDungeon = inDungeon
	target.inRaidInstance = inRaidInstance
	target.inBattleground = inBattleground
	target.inArena = inArena
	target.inDelve = inDelve
	target.isPvpFlagged = UnitIsPVP("player") or false
	target.isWarMode = C_PvP.IsWarModeDesired() or false
	for _, condition in ipairs(FORM_CONDITIONS) do
		target[condition.key] = form ~= nil and condition.forms[form] == true
	end
	target.isPetAlive = petState == "alive"
	target.isPetDead = petState == "dead"
	target.isPetMissing = petState == "none"
	local totemActive = TRB.Functions.Totems:GetActiveCount() > 0
	target.isTotemActive = totemActive
	target.isTotemMissing = not totemActive
	return target
end

---Convenience constructor that reads current game state into a new context.
---@param force boolean # Force-hide flag from the caller
---@param settings table|nil # The spec's settings table (unused in new system, kept for API compat)
---@return TRB.Classes.BarVisibilityContext
function TRB.Classes.BarVisibilityContext:NewFromGameState(force, settings)
	return self:FillFromGameState(setmetatable({}, TRB.Classes.BarVisibilityContext), force)
end

---@class TRB.Classes.BarVisibilityEntry
---@field barGroup TRB.Classes.BarGroup|nil # The BarGroup to show/hide (nil = skip)
---@field visibilitySettings trbBarVisibilitySetting|nil # The displayBar sub-table for this bar (must have .neverShow and .conditions), or nil to force-hide
---@field enabled boolean # Class-level precondition (false = always hide regardless of settings)
---@field showNodesCount number|nil # If set, calls :ShowNodes(n) when showing the bar
---@field setMaxNodes number|nil # If set, calls :SetMaxNodes(n) before showing the bar
---@field boolShowCached boolean|nil # Cached result of ShouldShowBar from last dirty evaluation; used by Phase 3 to skip curve when boolean conditions already satisfied
---@field forceHideCached boolean|nil # Cached result of hard-hide/force/unsupported evaluation from last dirty evaluation
---@field thresholdEligibleCached boolean|nil # Cached threshold eligibility from last dirty evaluation; false when force/neverShow/unsupported prevent curve evaluation
---@field isActive boolean|nil # A custom bar's own state for its When Active condition: its timer is running or its count isn't 0
TRB.Classes.BarVisibilityEntry = {}
TRB.Classes.BarVisibilityEntry.__index = TRB.Classes.BarVisibilityEntry

---Creates a new BarVisibilityEntry.
---@param barGroup TRB.Classes.BarGroup|nil # The bar group to control
---@param visibilitySettings trbBarVisibilitySetting|nil # The displayBar.<key> settings sub-table (must have .neverShow and .conditions), or nil
---@param enabled boolean # Whether this bar is active for the current spec/state
---@param showNodesCount number|nil # Node count to pass to :ShowNodes() when visible
---@param setMaxNodes number|nil # If set, calls :SetMaxNodes() before Show
---@return TRB.Classes.BarVisibilityEntry
function TRB.Classes.BarVisibilityEntry:New(barGroup, visibilitySettings, enabled, showNodesCount, setMaxNodes)
	local self = setmetatable({}, TRB.Classes.BarVisibilityEntry)
	self.barGroup = barGroup
	self.visibilitySettings = visibilitySettings
	self.enabled = enabled
	self.showNodesCount = showNodesCount
	self.setMaxNodes = setMaxNodes
	return self
end

---@class TRB.Functions.BarVisibility
TRB.Functions.BarVisibility = {}

-- Dirty-flag cache: visibility results are deterministic for a given set of inputs.
-- We skip re-evaluation unless an input has changed (MarkDirty was called).
TRB.Functions.BarVisibility.dirtyToken = 0
TRB.Functions.BarVisibility.lastAppliedToken = -1
-- When true, at least one bar is mid-fade and needs per-tick interpolation.
TRB.Functions.BarVisibility.fading = false
-- When true, the last pass is still on screen with nothing marked since, so the next one has nothing to do.
TRB.Functions.BarVisibility.settled = false
-- When true, at least one bar has a resource/health threshold curve active.
-- Character.lua checks this to MarkCurveDirty on resource/health changes.
TRB.Functions.BarVisibility.hasResourceCurve = false
-- When true, a resource/health value moved since the last pass; NeedsFullPass decides whether re-applying
-- the recorded curve alphas covers it.
TRB.Functions.BarVisibility.curveDirty = false
-- When true, a self-driven bar showed or hid since the last pass; ProcessBars decides whether its entries can stand.
TRB.Functions.BarVisibility.selfDrivenDirty = false
-- What the last full pass handed to the curve and, in entriesShowing, whether it left an entry showing; nil once that may be out of date.
TRB.Functions.BarVisibility.curveReplay = { count = 0, valid = false, settings = nil, barGroups = nil, entriesShowing = nil }
-- Inputs NewFromGameState reads live that no event marks dirty, as the last full or kept pass saw them.
TRB.Functions.BarVisibility.curveRecheck = {}

---One of the specialization's own Use Global flags, which a bar that has never chosen for itself follows.
---@param core table? # The Global Options table whose flags to read
---@param className string?
---@param specName string?
---@param flagKey "displayBar"|"textures" # The flag of the settings the bar would take from Global
---@return boolean
function TRB.Functions.BarVisibility:SpecFollowsGlobal(core, className, specName, flagKey)
	if className == nil or specName == nil then
		return false
	end
	local classFlags = core and type(core.global) == "table" and core.global[className] or nil
	local flags = type(classFlags) == "table" and classFlags[specName] or nil
	return type(flags) == "table" and flags[flagKey] == true
end

---The displayBar key of the Global Options entry a bar follows: its bar type's `globalKey`, else its own.
---@param key string # The bar's displayBar key
---@return string
function TRB.Functions.BarVisibility:GetGlobalKey(key)
	local definition = TRB.Classes.BarTypeRegistry:GetInstance():Get(key)
	return definition ~= nil and definition.globalKey or key
end

---The Global Options entry a bar follows, or nil when there is none.
---@param key string # The bar's displayBar key
---@param coreDisplayBar table? # Global Options' displayBar
---@return table?
function TRB.Functions.BarVisibility:GetGlobalEntry(key, coreDisplayBar)
	return coreDisplayBar ~= nil and coreDisplayBar[self:GetGlobalKey(key)] or nil
end

---Whether a specialization's bar follows Global Options' visibility: Global Options has an entry for the bar, and the
---bar's own `useGlobal` says so, or is nil and the specialization's flag says so.
---@param key string # The displayBar key
---@param coreDisplayBar table? # Global Options' displayBar
---@param specDisplayBar table? # The specialization's displayBar
---@param specFollowsGlobal boolean? # The specialization's flag, from SpecFollowsGlobal
---@param className string? # The specialization's class, whose Totems visibility may be its own outright
---@param specName string?
---@return boolean
function TRB.Functions.BarVisibility:IsEntryGlobal(key, coreDisplayBar, specDisplayBar, specFollowsGlobal, className, specName)
	local registry = TRB.Classes.BarTypeRegistry
	if self:GetGlobalEntry(key, coreDisplayBar) == nil or not registry:IsGlobalScopeBar(key) then
		return false
	end
	if registry:IsTotemBar(key) and className ~= nil and specName ~= nil then
		local registryEntry = TRB.Functions.Character:GetSpecRegistryEntry(TRB.Functions.Character:GetCompositeKey(className, specName))
		if registryEntry ~= nil and not registry:CanTotemVisibilityFollowGlobal(registryEntry.classId, registryEntry.specId) then
			return false
		end
	end
	local specEntry = specDisplayBar and specDisplayBar[key]
	if type(specEntry) == "table" and specEntry.useGlobal ~= nil then
		return specEntry.useGlobal == true
	end
	return specFollowsGlobal == true
end

-- Visibility presets: named field sets in core.visibilityPresets that a bar entry takes through its presetId.

---The entry fields a preset covers. Never Show and the resource/health thresholds stay per bar: the bar tab's Enabled
---box and the Skyriding prompt write Never Show straight onto a bar, and a threshold compares one bar's own resource.
local PRESET_FIELDS = { "alwaysShow", "conditions", "hideConditions", "smooth", "activeAlpha", "inactiveAlpha", "fadeDuration", "fadeDelay" }
TRB.Functions.BarVisibility.presetFields = PRESET_FIELDS

local PRESET_TABLE_FIELDS = { conditions = true, hideConditions = true }

local castbarProfileKeys = { castbar = "castbar", targetCastbar = "targetCastbar", focusCastbar = "targetCastbar", petCastbar = "petCastbar" }

---Which family of condition lists a bar offers, which is also the kind of preset it can use.
---@param barKey string # The displayBar key
---@return "standard"|"castbar"|"targetCastbar"|"petCastbar"|"timerBar"|"timerEnvironment"|"rangedSwing"|"mainHandSwing"|"petBar"|"totemBar"|"skyriding"
function TRB.Functions.BarVisibility:GetProfileKeyForBar(barKey)
	local registry = TRB.Classes.BarTypeRegistry
	if castbarProfileKeys[barKey] ~= nil then
		return castbarProfileKeys[barKey]
	end
	if registry:IsPetBar(barKey) then
		return "petBar"
	end
	if registry:IsTotemBar(barKey) then
		return "totemBar"
	end
	if registry:IsSkyridingBar(barKey) then
		return "skyriding"
	end
	-- When Active and the standard conditions, as the Global Cooldown bar offers.
	if registry:IsUserBar(barKey) then
		return "timerEnvironment"
	end
	if registry:GetBarGroup(barKey) == "otherBars" then
		if barKey == "mainHandSwing" or barKey == "rangedSwing" then
			return barKey
		end
		local definition = registry:GetInstance():Get(barKey)
		return (definition ~= nil and definition.environmentShowConditions) and "timerEnvironment" or "timerBar"
	end
	return "standard"
end

---The preset definitions of Global Options, keyed by guid. Reading never creates the saved table; NewPreset does.
---@return table<string, table>
function TRB.Functions.BarVisibility:GetPresets()
	local core = TRB.Data.settings and TRB.Data.settings.core
	return core and core.visibilityPresets or {}
end

---One preset by id, or nil when it was deleted after a bar was pointed at it.
---@param presetId string?
---@return table?
function TRB.Functions.BarVisibility:GetPreset(presetId)
	if presetId == nil then
		return nil
	end
	local preset = self:GetPresets()[presetId]
	return type(preset) == "table" and preset or nil
end

---Presets sorted by name, for the tables and menus.
---@param profileKey string? # Only presets for this family of bars
---@param presets table<string, table>? # Defaults to Global Options' presets
---@return table[]
function TRB.Functions.BarVisibility:GetPresetsOrdered(profileKey, presets)
	local ordered = {}
	for _, preset in pairs(presets or self:GetPresets()) do
		if type(preset) == "table" and (profileKey == nil or preset.profileKey == profileKey) then
			ordered[#ordered + 1] = preset
		end
	end
	table.sort(ordered, function(a, b)
		local aName, bName = a.name or "", b.name or ""
		if aName == bName then
			return (a.guid or "") < (b.guid or "")
		end
		return aName < bName
	end)
	return ordered
end

---The true keys of a condition table as one sorted string, so a missing key and a false one compare equal.
---@param conditions table?
---@param onlyKeys table<string, boolean>? # Count only these keys
---@param skipKeys table<string, boolean>? # Leave out these keys
---@return string
local function TrueKeys(conditions, onlyKeys, skipKeys)
	local keys = {}
	for key, value in pairs(conditions or {}) do
		if value == true and (onlyKeys == nil or onlyKeys[key]) and (skipKeys == nil or not skipKeys[key]) then
			keys[#keys + 1] = key
		end
	end
	table.sort(keys)
	return table.concat(keys, ",")
end

-- The cast bars only ever read these two hard-hide conditions, so the rest never tell their presets apart.
local CASTBAR_HIDE_KEYS = { inVehicle = true, isDead = true }
local CASTBAR_PROFILE_KEYS = { castbar = true, targetCastbar = true, petCastbar = true }

---A string identifying the preset-covered values of an entry or preset, so equal looks compare equal.
---@param source table
---@param profileKey string? # The kind of bar, which decides which hard-hide conditions count
---@param isSpecBar boolean? # Leave out the form conditions that stay with a specialization's bar
---@return string
function TRB.Functions.BarVisibility:GetPresetSignature(source, profileKey, isSpecBar)
	return table.concat({
		tostring(source.alwaysShow == true),
		tostring(source.smooth == true),
		tostring(source.activeAlpha or 100),
		tostring(source.inactiveAlpha or 0),
		tostring(source.fadeDuration or 0),
		tostring(source.fadeDelay or 0),
		TrueKeys(source.conditions),
		TrueKeys(source.hideConditions, CASTBAR_PROFILE_KEYS[profileKey] and CASTBAR_HIDE_KEYS or nil, isSpecBar and OWN_FORM_KEYS or nil),
	}, ";")
end

---The first preset of a bar's kind whose values equal the entry's exactly, or nil.
---@param entry table
---@param profileKey string
---@param presets table<string, table>? # Defaults to Global Options' presets
---@return table?
function TRB.Functions.BarVisibility:FindMatchingPreset(entry, profileKey, presets)
	local signature = self:GetPresetSignature(entry, profileKey)
	for _, preset in ipairs(self:GetPresetsOrdered(profileKey, presets)) do
		if self:GetPresetSignature(preset, profileKey) == signature then
			return preset
		end
	end
	return nil
end

---Copies the preset-covered fields from one entry or preset onto another, leaving everything else alone.
---@param source table
---@param destination table
---@param isSpecBar boolean? # One of the two is a specialization's bar, so the form conditions that stay with a bar aren't copied over
function TRB.Functions.BarVisibility:CopyPresetFields(source, destination, isSpecBar)
	local ownConditions = destination.hideConditions or {}
	for _, field in ipairs(PRESET_FIELDS) do
		local value = TRB.Functions.Table:DeepCopy(source[field])
		if value == nil and PRESET_TABLE_FIELDS[field] then
			value = {}
		end
		destination[field] = value
	end
	if isSpecBar then
		for key in pairs(OWN_FORM_KEYS) do
			destination.hideConditions[key] = ownConditions[key]
		end
	end
end

---Creates a preset from an entry's current values and stores it.
---@param source table # An entry or preset to copy the values from
---@param profileKey string
---@param name string
---@param isSpecBar boolean? # The source is a specialization's bar, whose own form conditions stay with it
---@return table preset
function TRB.Functions.BarVisibility:NewPreset(source, profileKey, name, isSpecBar)
	local preset = { guid = TRB.Functions.String:Guid(), name = name, profileKey = profileKey }
	self:CopyPresetFields(source, preset, isSpecBar)
	local core = TRB.Data.settings.core
	core.visibilityPresets = core.visibilityPresets or {}
	core.visibilityPresets[preset.guid] = preset
	return preset
end

---A copy of a visibility entry as the spec cache holds it, with its preset's values laid over it. A preset that no
---longer exists leaves the entry's own values standing.
---@param entry table # The saved entry the values come from
---@param own table? # The specialization's entry for the bar, whose form conditions stay with it
---@return table
function TRB.Functions.BarVisibility:ComposeEntry(entry, own)
	local composed = TRB.Functions.Table:DeepCopy(entry)
	local preset = self:GetPreset(entry.presetId)
	if preset ~= nil then
		self:CopyPresetFields(preset, composed)
	end
	if own ~= nil and own.hideConditions ~= nil then
		for key in pairs(OWN_FORM_KEYS) do
			composed.hideConditions = composed.hideConditions or {}
			composed.hideConditions[key] = own.hideConditions[key] or composed.hideConditions[key] or false
		end
	end
	return composed
end

---Points an entry at a preset. Its own copy of the values is brought up to date too, for anything that reads the
---saved entry directly or finds the preset gone.
---@param entry table
---@param presetId string
---@param isSpecBar boolean? # The entry is a specialization's, so its own form conditions stay
function TRB.Functions.BarVisibility:LinkEntry(entry, presetId, isSpecBar)
	entry.presetId = presetId
	local preset = self:GetPreset(presetId)
	if preset ~= nil then
		self:CopyPresetFields(preset, entry, isSpecBar)
	end
end

---Detaches an entry from its preset, keeping the values it was showing.
---@param entry table
---@param isSpecBar boolean? # The entry is a specialization's, so its own form conditions were showing too
function TRB.Functions.BarVisibility:UnlinkEntry(entry, isSpecBar)
	if self:GetPreset(entry.presetId) ~= nil then
		self:CopyPresetFields(self:ComposeEntry(entry, isSpecBar and entry or nil), entry)
	end
	entry.presetId = nil
end

---Runs a function on every visibility entry of a settings-shaped table: Global Options' and each specialization's.
---@param settings table # The live settings, the saved variables, or one stored profile
---@param fn fun(entry: table, key: string, displayBar: table, isCore: boolean, className: string?, specName: string?)
---@param skipCore boolean? # Leave out Global Options' entries
---@param skipSpec (fun(className: string, specName: string): boolean)? # Leave out the specializations this returns true for
function TRB.Functions.BarVisibility:ForEachEntry(settings, fn, skipCore, skipSpec)
	local function Visit(displayBar, isCore, className, specName)
		if type(displayBar) ~= "table" then
			return
		end
		for key, entry in pairs(displayBar) do
			if type(entry) == "table" then
				fn(entry, key, displayBar, isCore, className, specName)
			end
		end
	end
	if not skipCore and type(settings.core) == "table" then
		Visit(settings.core.displayBar, true)
	end
	for _, classEntry in ipairs(TRB.Data.classRegistryOrder) do
		local classPiece = settings[classEntry.className]
		if type(classPiece) == "table" then
			for _, specEntry in ipairs(classEntry.specs) do
				local piece = classPiece[specEntry.specName]
				if type(piece) == "table" and (skipSpec == nil or not skipSpec(classEntry.className, specEntry.specName)) then
					Visit(piece.displayBar, false, classEntry.className, specEntry.specName)
				end
			end
		end
	end
end

---Runs a function on every visibility entry that reads Global Options' presets: the live settings, and the specializations
---of each stored profile that the live settings do not hold. A stored profile's Global Options keep presets of their own.
---@param fn fun(entry: table, key: string, displayBar: table, isCore: boolean, className: string?, specName: string?)
function TRB.Functions.BarVisibility:ForEachEntryOfAllProfiles(fn)
	local settings = TRB.Data.settings
	self:ForEachEntry(settings, fn)
	local profiles = settings.profiles
	if type(profiles) ~= "table" or type(profiles.list) ~= "table" then
		return
	end
	for profileName, profile in pairs(profiles.list) do
		if type(profile) == "table" then
			self:ForEachEntry(profile, fn, true, function(className, specName)
				return TRB.Functions.Profiles:ResolveSpecProfileName(className, specName) == profileName
			end)
		end
	end
end

---Brings the saved values of every entry using a preset up to date after the preset changed.
---@param presetId string
function TRB.Functions.BarVisibility:PushPresetToEntries(presetId)
	local preset = self:GetPreset(presetId)
	if preset == nil then
		return
	end
	self:ForEachEntryOfAllProfiles(function(entry, _, _, isCore)
		if entry.presetId == presetId then
			self:CopyPresetFields(preset, entry, not isCore)
		end
	end)
end

---How many bars take their settings from a preset.
---@param presetId string
---@return integer
function TRB.Functions.BarVisibility:CountPresetUses(presetId)
	return self:CountAllPresetUses()[presetId] or 0
end

---How many bars take their settings from each preset, by preset id, in one pass, stored profiles included. A bar that
---follows Global Options counts for the preset on Global Options' entry, since its own entry is never read.
---@return table<string, integer>
function TRB.Functions.BarVisibility:CountAllPresetUses()
	local uses = {}
	local core = TRB.Data.settings.core
	local coreDisplayBar = core and core.displayBar or {}
	self:ForEachEntryOfAllProfiles(function(entry, key, displayBar, isCore, className, specName)
		local read = entry
		if not isCore and self:IsEntryGlobal(key, coreDisplayBar, displayBar, self:SpecFollowsGlobal(core, className, specName, "displayBar"), className, specName) then
			read = self:GetGlobalEntry(key, coreDisplayBar) or entry
		end
		if read.presetId ~= nil then
			uses[read.presetId] = (uses[read.presetId] or 0) + 1
		end
	end)
	return uses
end

---Detaches every entry that names a preset, stored profiles included, each keeping the values it was showing.
---@param presetId string
function TRB.Functions.BarVisibility:UnlinkPreset(presetId)
	self:ForEachEntryOfAllProfiles(function(entry, _, _, isCore)
		if entry.presetId == presetId then
			self:UnlinkEntry(entry, not isCore)
		end
	end)
end

---Whether a specialization's form conditions stay with its bars, so that a preset can match whatever forms they hide in.
---@param displayBar table # The specialization's
---@return boolean
function TRB.Functions.BarVisibility:KeepsFormConditions(displayBar)
	for flag in pairs(OLD_FORM_FLAGS) do
		if displayBar[flag] ~= nil then
			return false
		end
	end
	return true
end

---Which preset an imported entry keeps: its own, only while the presets it will read hold that preset with the entry's
---values. Otherwise nil, so the bar shows its own values, which are what the exporter's bar showed.
---@param entry table # The entry as imported, a specialization's
---@param key string # Its displayBar key
---@param presets table<string, table>? # The presets the entry will read
---@param displayBar table # The specialization's
---@return string?
function TRB.Functions.BarVisibility:GetImportedPresetId(entry, key, presets, displayBar)
	local preset = entry.presetId ~= nil and presets ~= nil and presets[entry.presetId] or nil
	if type(preset) ~= "table" then
		return nil
	end
	local profileKey, keepsForms = self:GetProfileKeyForBar(key), self:KeepsFormConditions(displayBar)
	if preset.profileKey ~= profileKey or self:GetPresetSignature(preset, profileKey, keepsForms) ~= self:GetPresetSignature(entry, profileKey, keepsForms) then
		return nil
	end
	return entry.presetId
end

---Settles the preset links of an imported specialization piece that was written whole, through GetImportedPresetId.
---@param piece table
---@param presets table<string, table>? # The presets the piece will read
function TRB.Functions.BarVisibility:SettleImportedPresetLinks(piece, presets)
	if type(piece.displayBar) ~= "table" then
		return
	end
	for key, entry in pairs(piece.displayBar) do
		if type(entry) == "table" then
			entry.presetId = self:GetImportedPresetId(entry, key, presets, piece.displayBar)
		end
	end
end

-- Reused by every HideResourceBar pass so building entries and the context allocates nothing.
local pooledEntries = {}
local entryPool = {}
local pooledContext = setmetatable({}, TRB.Classes.BarVisibilityContext)
local pooledContextFilled = false
local recheckScratch = {}
-- The context and the entries the last full pass read.
local seenContext = {}
local seenEntries = { count = 0 }

---Returns the shared entry list, emptied, for one HideResourceBar pass. Its entries are only valid until the next call.
---@return TRB.Classes.BarVisibilityEntry[]
function TRB.Functions.BarVisibility:BeginEntries()
	for i = #pooledEntries, 1, -1 do
		pooledEntries[i] = nil
	end
	return pooledEntries
end

---Appends a pooled entry, reset to exactly what BarVisibilityEntry:New builds. Same parameters as New.
---@param entries TRB.Classes.BarVisibilityEntry[] # The list from BeginEntries
---@param barGroup TRB.Classes.BarGroup|nil
---@param visibilitySettings trbBarVisibilitySetting|nil
---@param enabled boolean
---@param showNodesCount number|nil
---@param setMaxNodes number|nil
function TRB.Functions.BarVisibility:AddEntry(entries, barGroup, visibilitySettings, enabled, showNodesCount, setMaxNodes)
	local index = #entries + 1
	local entry = entryPool[index]
	if entry == nil then
		entry = setmetatable({}, TRB.Classes.BarVisibilityEntry)
		entryPool[index] = entry
	end
	entry.barGroup = barGroup
	entry.visibilitySettings = visibilitySettings
	entry.enabled = enabled
	entry.showNodesCount = showNodesCount
	entry.setMaxNodes = setMaxNodes
	entry.isActive = nil
	entry.boolShowCached = nil
	entry.forceHideCached = nil
	entry.thresholdEligibleCached = nil
	entries[index] = entry
end

---Returns the shared context filled from current game state. Only valid until the next call.
---@param force boolean # Force-hide flag from the caller
---@return TRB.Classes.BarVisibilityContext
function TRB.Functions.BarVisibility:GetGameStateContext(force)
	-- A fade-only pass reads nothing from the context but force.
	if not force and pooledContextFilled and not self.selfDrivenDirty and self.dirtyToken == self.lastAppliedToken then
		pooledContext.force = false
		return pooledContext
	end
	pooledContextFilled = true
	return TRB.Classes.BarVisibilityContext:FillFromGameState(pooledContext, force)
end

---Reads the visibility inputs that change without an event.
---@param into table
local function ReadUneventedInputs(into)
	local hasTarget = UnitExists("target") == true
	into.hasTarget = hasTarget
	into.targetIsFriendly = hasTarget and UnitIsFriend("player", "target") == true
	into.targetIsEnemy = hasTarget and UnitCanAttack("player", "target") == true
	into.isFlying = IsFlying() == true
	into.isGliding = TRB.Flavor.skyriding ~= nil and (C_PlayerInfo.GetGlidingInfo()) == true
	-- Only Steady Flight on a flying mount reads it, and a client that can't fly may lack it.
	into.isFlyableArea = TRB.Data.character.isFlyingMount == true and IsFlyableArea() == true
	into.isWarMode = C_PvP.IsWarModeDesired() == true
end

---@return boolean # Whether every unevented input still reads as the last full or kept pass saw it
local function UneventedInputsUnchanged(recorded)
	ReadUneventedInputs(recheckScratch)
	for key, value in pairs(recheckScratch) do
		if recorded[key] ~= value then
			return false
		end
	end
	return true
end

---Copies what a full pass read and how it left its bars, for InputsUnchanged.
---@param context TRB.Classes.BarVisibilityContext
---@param entries TRB.Classes.BarVisibilityEntry[]
local function RecordInputs(context, entries)
	for key, value in pairs(context) do
		seenContext[key] = value
	end
	seenEntries.count = #entries
	seenEntries.editEpoch = TRB.Data.editEpoch or TRB.Functions.Settings:GetEditEpoch()
	for i = 1, #entries do
		local entry, seen = entries[i], seenEntries[i]
		if seen == nil then
			seen = {}
			seenEntries[i] = seen
		end
		seen.barGroup, seen.visibilitySettings, seen.enabled = entry.barGroup, entry.visibilitySettings, entry.enabled
		seen.showNodesCount, seen.setMaxNodes, seen.isActive = entry.showNodesCount, entry.setMaxNodes, entry.isActive
		local barGroup = entry.barGroup
		if barGroup ~= nil then
			seen.isVisible, seen.currentAlpha, seen.layoutVersion = barGroup.isVisible, barGroup.currentAlpha, barGroup.layoutVersion
		end
	end
end

---@param context TRB.Classes.BarVisibilityContext
---@param entries TRB.Classes.BarVisibilityEntry[]
---@return boolean # Whether a pass would read just what the last recorded one did, with its bars as that one left them
local function InputsUnchanged(context, entries)
	if #entries ~= seenEntries.count or seenEntries.editEpoch ~= (TRB.Data.editEpoch or TRB.Functions.Settings:GetEditEpoch()) then
		return false
	end
	for key, value in pairs(context) do
		if seenContext[key] ~= value then
			return false
		end
	end
	for i = 1, #entries do
		local entry, seen = entries[i], seenEntries[i]
		local barGroup = entry.barGroup
		if seen.barGroup ~= barGroup or seen.visibilitySettings ~= entry.visibilitySettings or seen.enabled ~= entry.enabled
			or seen.showNodesCount ~= entry.showNodesCount or seen.setMaxNodes ~= entry.setMaxNodes or seen.isActive ~= entry.isActive then
			return false
		end
		-- A class's character check shows, hides, or sizes some of its bars itself.
		if barGroup ~= nil and (seen.isVisible ~= barGroup.isVisible or seen.currentAlpha ~= barGroup.currentAlpha
			or seen.layoutVersion ~= barGroup.layoutVersion) then
			return false
		end
	end
	return true
end

local function HasMatchingFormCondition(conditions, context)
	for _, condition in ipairs(FORM_CONDITIONS) do
		local key = condition.key
		if conditions[key] == true and context[key] == true then
			return true
		end
	end
	return false
end

---Whether one of a bar's own form conditions hides it in the current shapeshift form.
---@param entry trbBarVisibilitySetting? # its composed entry
---@return boolean
function TRB.Functions.BarVisibility:IsHiddenByForm(entry)
	local conditions = entry ~= nil and entry.hideConditions or nil
	if conditions == nil then
		return false
	end
	local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	local forms = descriptor and descriptor.forms
	local form = forms ~= nil and (TRB.Data.character.currentShapeshiftForm or forms.defaultForm) or nil
	if form == nil then
		return false
	end
	for _, condition in ipairs(FORM_CONDITIONS) do
		if conditions[condition.key] == true and condition.forms[form] == true then
			return true
		end
	end
	return false
end

-- Only the pet bars offer these, in both their show and hide lists.
local PET_VISIBILITY_KEYS = { "isPetAlive", "isPetDead", "isPetMissing" }

local function HasMatchingPetCondition(conditions, context)
	for _, key in ipairs(PET_VISIBILITY_KEYS) do
		if conditions[key] == true and context[key] == true then
			return true
		end
	end
	return false
end

-- Only the Totems bar offers these, in both its show and hide lists.
local TOTEM_VISIBILITY_KEYS = { "isTotemActive", "isTotemMissing" }

local function HasMatchingTotemCondition(conditions, context)
	for _, key in ipairs(TOTEM_VISIBILITY_KEYS) do
		if conditions[key] == true and context[key] == true then
			return true
		end
	end
	return false
end

---Marks visibility state as dirty, forcing the next ProcessBars call to re-evaluate.
---Call this whenever any input to visibility evaluation changes:
---  inCombat, inVehicle, inPetBattle, onTaxi, specSupported,
---  isMountedAny, isMountedGround, isMountedFlying, isSkyriding, isSkyridingFlying, isSteadyFlight, isSteadyFlightFlying, hasTarget, inGroup, inRaid,
---  inInstance, inDungeon, inRaidInstance, inBattleground, inArena, isPvpFlagged, isWarMode,
---  shapeshift form, pet state,
---  per-bar visibility settings, talent gates, maxResource2.
function TRB.Functions.BarVisibility:MarkDirty()
	self.dirtyToken = self.dirtyToken + 1
	self.settled = false
end

---Returns true if a re-evaluation is needed (inputs have changed since last ProcessBars).
---@param force boolean|nil # If true, always returns true (bypasses cache)
---@return boolean
function TRB.Functions.BarVisibility:IsDirty(force)
	if force then
		return true
	end
	if self.fading then
		return true
	end
	return self.dirtyToken ~= self.lastAppliedToken
end

---Marks the cache as up-to-date after a successful ProcessBars evaluation.
function TRB.Functions.BarVisibility:MarkClean()
	self.lastAppliedToken = self.dirtyToken
	self.curveDirty = false
	self.selfDrivenDirty = false
end

---Marks that a resource or health value a threshold curve may read has changed. Unlike MarkDirty, the
---next pass only re-applies the curve alphas when nothing else changed (see NeedsFullPass).
function TRB.Functions.BarVisibility:MarkCurveDirty()
	-- Edit Mode and Preview Mode run ProcessBars themselves and never reach NeedsFullPass.
	if TRB.Functions.EditMode:IsShowingAllBars() then
		self:MarkDirty()
		return
	end
	self.curveDirty = true
	self.settled = false
end

---Marks that a bar that renders itself showed or hid as its cast or timer started or ended. No condition reads those, so
---unlike after MarkDirty, the next pass keeps what the entries came to when nothing they read has changed.
function TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
	-- Edit Mode and Preview Mode show these bars as entries.
	if TRB.Functions.EditMode:IsShowingAllBars() then
		self:MarkDirty()
		return
	end
	self.selfDrivenDirty = true
	self.settled = false
end

---Has Bar:HideResourceBar look again without marking anything, for what it reads itself: a render transition, or every
---bar being placed.
function TRB.Functions.BarVisibility:Unsettle()
	self.settled = false
end

---Records whether the pass that just ran left nothing to fade or apply, so Bar:HideResourceBar has nothing to do until
---the next mark.
function TRB.Functions.BarVisibility:Settle()
	self.settled = not self.fading and not self.curveDirty and not self.selfDrivenDirty and self.dirtyToken == self.lastAppliedToken
end

---The HideResourceBar gate: true when ProcessBars has to run. A value change alone re-applies the recorded curve alphas
---instead, a self-driven bar's mark is left to ProcessBars, and anything else gets a full pass.
---@param force boolean|nil # If true, always returns true
---@return boolean
function TRB.Functions.BarVisibility:NeedsFullPass(force)
	if self.selfDrivenDirty then
		return true
	end
	if self.curveDirty then
		self.curveDirty = false
		if not force and not self.fading and self.dirtyToken == self.lastAppliedToken
			and UneventedInputsUnchanged(self.curveRecheck) and self:ReplayCurves() then
			return false
		end
		self:MarkDirty()
		return true
	end
	return self:IsDirty(force)
end

---Applies an entry's threshold curve alpha to its container, or its fade alpha when the curve can't be read.
---@param barGroup TRB.Classes.BarGroup
---@param visSettings trbBarVisibilitySetting
---@param settings table|nil
---@param currentAlpha number
local function ApplyCurveAlpha(barGroup, visSettings, settings, currentAlpha)
	local curveResult = TRB.Functions.BarVisibility:EvaluateVisibilityCurve(visSettings, settings)
	barGroup.hideVersion = barGroup.hideVersion + 1
	if curveResult ~= nil and type(curveResult.GetRGBA) == "function" then
		local _, _, _, secretAlpha = curveResult:GetRGBA()
		barGroup.containerFrame:SetAlpha(secretAlpha)
	else
		barGroup.containerFrame:SetAlpha(currentAlpha)
	end
end

---Whether the last full pass recorded this bar as curve-driven.
---@return boolean
local function IsCurveRecorded(replay, barGroup, visSettings)
	for i = 1, replay.count do
		local item = replay[i]
		if item.barGroup == barGroup and item.visibilitySettings == visSettings then
			return true
		end
	end
	return false
end

---Re-applies the curve alphas the last full pass recorded, as its Phase 3 did.
---@return boolean # false, having applied nothing, when the record no longer matches the bars on screen
function TRB.Functions.BarVisibility:ReplayCurves()
	local replay = self.curveReplay
	if not replay.valid or replay.barGroups ~= TRB.Frames.barGroups then
		return false
	end
	for i = 1, replay.count do
		local barGroup = replay[i].barGroup
		if not barGroup.isVisible or barGroup.currentAlpha <= 0 then
			return false
		end
	end
	for i = 1, replay.count do
		local item = replay[i]
		ApplyCurveAlpha(item.barGroup, item.visibilitySettings, replay.settings, item.barGroup.currentAlpha)
	end
	return true
end

---Whether what the entries came to in the last full pass stands, with their curves applied again if so: nothing is marked
---or fading, and this pass was handed what that one was.
---@param context TRB.Classes.BarVisibilityContext
---@param entries TRB.Classes.BarVisibilityEntry[]
---@param settings table?
---@return boolean # false, having applied nothing, when only a full pass will do
function TRB.Functions.BarVisibility:KeepEntries(context, entries, settings)
	local replay = self.curveReplay
	return replay.entriesShowing ~= nil and not self.fading and self.dirtyToken == self.lastAppliedToken
		and replay.settings == settings and InputsUnchanged(context, entries) and self:ReplayCurves()
end

---Discards the applied show/alpha state of every bar group so the next ProcessBars pass
---rebuilds it from scratch, then marks visibility dirty.
---
---ProcessBars memoizes what it has already applied: it only calls Show()/ShowNodes() on a
---hidden→visible transition, SetTargetAlpha() no-ops when the target is unchanged, and frame
---alpha is only written while a bar is showing. Layout passes mutate that same state
---independently (ApplyBarGroupsLayout shows the primary group and its node directly, and
---ConstructAnchoredBarGroup shows or hides anchored/custom groups plus their nodes). After a
---bar flips off and back on, those two views disagree: the group reads as already visible, so
---Phase 3 skips ShowNodes() even though the hide pass called HideAllNodes(), leaving a bar that
---occupies its layout space but draws nothing until an unrelated event marks visibility dirty.
---
---Hide() is used rather than clearing isVisible directly so the flag and the frame stay in
---agreement -- if ProcessBars then resolves the bar as hidden, it simply stays hidden.
function TRB.Functions.BarVisibility:InvalidateAppliedState()
	local barGroups = TRB.Frames.barGroups
	-- In Edit Mode the self-driven bars ARE ProcessBars entries, so they must be reset like every other
	-- bar; outside it they render themselves from live state and nothing would show them again.
	local skipSelfDriven = not TRB.Functions.EditMode:IsShowingAllBars()
	if barGroups ~= nil then
		for key, group in pairs(barGroups) do
			local isSelfDriven = skipSelfDriven and TRB.Classes.BarTypeRegistry:IsSelfDriven(key)
			if not isSelfDriven and type(group) == "table" and group.Hide ~= nil and group.containerFrame ~= nil then
				group:Hide()
				-- Defeats SetTargetAlpha's no-op guard so Phase 3 re-applies frame alpha.
				group.targetAlpha = -1
			end
		end
	end

	self:MarkDirty()
end

---Evaluates whether a bar has any configured hard-hide condition active.
---@param context TRB.Classes.BarVisibilityContext # The shared environment snapshot
---@param entry TRB.Classes.BarVisibilityEntry # The bar entry to evaluate
---@return boolean # true if a hard-hide condition is currently active
function TRB.Functions.BarVisibility:ShouldForceHideBar(context, entry)
	if entry.visibilitySettings == nil then
		return false
	end

	local conditions = entry.visibilitySettings.hideConditions
	if conditions == nil then
		return false
	end

	if conditions.isMountedAny == true and context.isMountedAny then
		return true
	end
	if conditions.isMountedGround == true and context.isMountedGround then
		return true
	end
	if conditions.isMountedFlying == true and context.isMountedFlying then
		return true
	end
	if conditions.isSkyriding == true and context.isSkyriding then
		return true
	end
	if conditions.isSkyridingFlying == true and context.isSkyridingFlying then
		return true
	end
	if conditions.isNotSkyriding == true and context.isNotSkyriding then
		return true
	end
	if conditions.isSteadyFlightFlying == true and context.isSteadyFlightFlying then
		return true
	end
	if conditions.inVehicle == true and context.inVehicle then
		return true
	end
	if conditions.inPetBattle == true and context.inPetBattle then
		return true
	end
	if conditions.onTaxi == true and context.onTaxi then
		return true
	end
	if conditions.isDead == true and context.isDead then
		return true
	end
	if conditions.inCombat == true and context.inCombat then
		return true
	end
	if conditions.outOfCombat == true and not context.inCombat then
		return true
	end
	if HasMatchingFormCondition(conditions, context) then
		return true
	end
	if HasMatchingPetCondition(conditions, context) then
		return true
	end
	if HasMatchingTotemCondition(conditions, context) then
		return true
	end

	return false
end

---Evaluates whether a single bar should be shown. Pure function, no side effects.
---@param context TRB.Classes.BarVisibilityContext # The shared environment snapshot
---@param entry TRB.Classes.BarVisibilityEntry # The bar entry to evaluate
---@return boolean # true if the bar should be shown, false if it should be hidden
function TRB.Functions.BarVisibility:ShouldShowBar(context, entry)
	-- No bar group or disabled by class-level precondition
	if entry.barGroup == nil or not entry.enabled then
		return false
	end

	-- No visibility settings available (no settings loaded yet)
	if entry.visibilitySettings == nil then
		return false
	end

	-- Global force-hide conditions
	if context.force or not context.specSupported then
		return false
	end

	-- "Never Show" override
	if entry.visibilitySettings.neverShow then
		return false
	end

	-- Per-bar hard-hide conditions override Always Show and threshold visibility.
	if self:ShouldForceHideBar(context, entry) then
		return false
	end

	-- "Always Show" override
	if entry.visibilitySettings.alwaysShow then
		return true
	end

	-- Evaluate conditions (OR logic)
	local conditions = entry.visibilitySettings.conditions

	-- Legacy support: if no conditions table exists but visibility string does, use old logic
	if conditions == nil then
		local visibility = entry.visibilitySettings.visibility
		if visibility == "always" then
			return true
		elseif visibility == "combat" then
			return context.inCombat or context.inVehicle
		end
		return false
	end

	-- A custom bar's own show state, which no other bar's entry carries.
	if conditions.whenActive and entry.isActive then
		return true
	end

	-- ProcessBars handles the OR with the resource/health threshold independently.
	return self:MatchesShowConditions(context, conditions)
end

---Whether any ticked Show Bar When condition holds in the context. Thresholds are evaluated separately.
---@param context TRB.Classes.BarVisibilityContext # The shared environment snapshot
---@param conditions trbBarVisibilityConditions # The bar's show conditions
---@return boolean
function TRB.Functions.BarVisibility:MatchesShowConditions(context, conditions)
	-- OR-evaluate: if ANY enabled condition matches the current context, show the bar
	if conditions.inCombat and context.inCombat then
		return true
	end
	if conditions.outOfCombat and not context.inCombat then
		return true
	end
	if conditions.inVehicle and context.inVehicle then
		return true
	end
	if conditions.hasFriendlyTarget and context.hasTarget and context.targetIsFriendly then
		return true
	end
	if conditions.hasUnfriendlyTarget and context.hasTarget and context.targetIsEnemy then
		return true
	end
	if conditions.isMountedAny and context.isMountedAny then
		return true
	end
	if conditions.isMountedGround and context.isMountedGround then
		return true
	end
	if conditions.isSkyriding and context.isSkyriding then
		return true
	end
	if conditions.isSkyridingFlying and context.isSkyridingFlying then
		return true
	end
	if conditions.isNotSkyriding and context.isNotSkyriding then
		return true
	end
	if conditions.isSteadyFlight and context.isSteadyFlight then
		return true
	end
	if conditions.isSteadyFlightFlying and context.isSteadyFlightFlying then
		return true
	end
	if conditions.inGroup and context.inGroup then
		return true
	end
	if conditions.inRaid and context.inRaid then
		return true
	end
	if conditions.inInstance and context.inInstance then
		return true
	end
	if conditions.inDungeon and context.inDungeon then
		return true
	end
	if conditions.inRaidInstance and context.inRaidInstance then
		return true
	end
	if conditions.inBattleground and context.inBattleground then
		return true
	end
	if conditions.inArena and context.inArena then
		return true
	end
	if conditions.inDelve and context.inDelve then
		return true
	end
	if conditions.isPvpFlagged and context.isPvpFlagged then
		return true
	end
	if conditions.isWarMode and context.isWarMode then
		return true
	end
	if HasMatchingFormCondition(conditions, context) then
		return true
	end
	if HasMatchingPetCondition(conditions, context) then
		return true
	end
	if HasMatchingTotemCondition(conditions, context) then
		return true
	end

	return false
end

-- Visibility alpha curve cache: keyed by all inputs so curves are reused when settings
-- haven't changed.  Uses the shared stepColorCurves cache in TRB.Data.cache.
TRB.Data.cache = TRB.Data.cache or {}
TRB.Data.cache.stepColorCurves = TRB.Data.cache.stepColorCurves or {}

local VISIBILITY_HEALTH_MAX = 1000000

---@param conditionType string
---@param settings table|nil
---@return table|nil
function TRB.Functions.BarVisibility:GetVisibilityThresholdDefinition(conditionType, settings)
	if settings ~= nil and settings.barVisibilityThresholds ~= nil then
		return settings.barVisibilityThresholds[conditionType]
	end
	return nil
end

---Gets the normalization max value for visibility threshold comparisons.
---For primary resource value thresholds, use the spec's configured max value from the
---associated options/default settings rather than the live character max.
---@param conditionType string
---@param settings table|nil
---@return number
function TRB.Functions.BarVisibility:GetVisibilityThresholdMaxValue(conditionType, settings)
	local thresholdDefinition = self:GetVisibilityThresholdDefinition(conditionType, settings)
	if thresholdDefinition ~= nil and type(thresholdDefinition.maxValue) == "number" then
		return thresholdDefinition.maxValue
	end

	if conditionType == "healthValue" then
		return VISIBILITY_HEALTH_MAX
	end

	if conditionType == "resourceValue" then
		if TRB.Data.resource == Enum.PowerType.Mana then
			return TRB.Flavor.manaVisibilityMax
		end

		local specCache = nil
		if TRB.Data.specCache ~= nil and TRB.Data.character ~= nil then
			if TRB.Data.character.compositeKey ~= nil then
				specCache = TRB.Data.specCache[TRB.Data.character.compositeKey]
			end
			if specCache == nil and TRB.Data.character.specName ~= nil then
				specCache = TRB.Data.specCache[TRB.Data.character.specName]
			end
		end

		local maxResourceSettings = settings and settings.maxResource
		if maxResourceSettings == nil and specCache ~= nil and specCache.settings ~= nil then
			maxResourceSettings = specCache.settings.maxResource
		end

		if maxResourceSettings ~= nil then
			local value = maxResourceSettings.value
			if type(value) == "number" and value > 0 then
				return value
			end
		end

		local maxRes = TRB.Data.character and TRB.Data.character.maxResourceUnmodified or 100
		if maxRes <= 0 then
			maxRes = 100
		end
		return maxRes
	end

	return 100
end

---Builds (or retrieves from cache) a Step ColorCurve whose alpha channel encodes
---visibility: activeAlpha on one side of the threshold, inactiveAlpha on the other.
---RGB is always (1,1,1) — only the alpha channel matters.
---
---For ">=" the curve is: [0, inactive) → [threshold, active) → [2.0, active)
---For "<=" the curve is: [0, active) → [threshold+ε, inactive) → [2.0, inactive)
---
---@param conditionType string # "resourcePercent"|"resourceValue"|"healthPercent"|"healthValue"|"petHealthPercent"|"petResourcePercent" or a spec-defined threshold type
---@param operator string # ">=" or "<="
---@param thresholdValue number # The user-configured threshold (0–100 for percent, raw for value)
---@param activeAlpha number # 0–100 alpha when condition is met
---@param inactiveAlpha number # 0–100 alpha when condition is not met
---@param settings table|nil # Spec settings used to resolve spec-defined threshold types
---@return any # A C_CurveUtil color curve
function TRB.Functions.BarVisibility:BuildVisibilityAlphaCurve(conditionType, operator, thresholdValue, activeAlpha, inactiveAlpha, settings)
	local cache = TRB.Data.cache.stepColorCurves
	local thresholdDefinition = self:GetVisibilityThresholdDefinition(conditionType, settings)

	-- Compute threshold as a fraction of 0.0–1.0 (the scale UnitPowerPercent/UnitHealthPercent use)
	local thresholdFraction
	if thresholdDefinition ~= nil and thresholdDefinition.valueType == "percent" then
		thresholdFraction = (thresholdValue or 0) / 100
	elseif thresholdDefinition ~= nil and thresholdDefinition.valueType == "value" then
		local maxValue = self:GetVisibilityThresholdMaxValue(conditionType, settings)
		if maxValue <= 0 then maxValue = 100 end
		thresholdFraction = (thresholdValue or 0) / maxValue
	elseif conditionType == "resourcePercent" then
		thresholdFraction = (thresholdValue or 0) / 100
	elseif conditionType == "resourceValue" then
		local maxRes = self:GetVisibilityThresholdMaxValue(conditionType, settings)
		if maxRes <= 0 then maxRes = 100 end
		thresholdFraction = (thresholdValue or 0) / maxRes
	elseif conditionType == "healthPercent" or conditionType == "petHealthPercent" or conditionType == "petResourcePercent" then
		thresholdFraction = (thresholdValue or 0) / 100
	elseif conditionType == "healthValue" then
		local maxHP = self:GetVisibilityThresholdMaxValue(conditionType, settings)
		if maxHP <= 0 then maxHP = 1 end
		thresholdFraction = (thresholdValue or 0) / maxHP
	else
		thresholdFraction = 0
	end

	-- Clamp
	if thresholdFraction < 0 then thresholdFraction = 0 end

	-- Normalize alphas to 0.0–1.0
	local activeA = (activeAlpha or 100) / 100
	local inactiveA = (inactiveAlpha or 0) / 100

	local fastCurve = TRB.Functions.Color:GetFastCurve(cache, "visibility", conditionType, operator, thresholdFraction, activeA, inactiveA)
	if fastCurve ~= nil then
		return fastCurve
	end

	-- Build a cache key from all inputs
	local fullKey = "vis_" .. conditionType .. "_" .. operator .. "_" .. tostring(thresholdFraction) .. "_" .. tostring(activeA) .. "_" .. tostring(inactiveA)

	if cache[fullKey] == nil then
		local curve = C_CurveUtil.CreateColorCurve()
		curve:SetType(Enum.LuaCurveType.Step)

		if operator == "<=" then
			-- Active when BELOW threshold: [0, active) → [threshold+ε, inactive) → [2.0, inactive)
			local activeColor = CreateColor(1, 1, 1, activeA)
			local inactiveColor = CreateColor(1, 1, 1, inactiveA)
			curve:AddPoint(0, activeColor)
			curve:AddPoint(thresholdFraction + 0.001, inactiveColor)
			curve:AddPoint(2.0, inactiveColor)
		else
			-- ">=" (default): Active when AT or ABOVE threshold: [0, inactive) → [threshold, active) → [2.0, active)
			local activeColor = CreateColor(1, 1, 1, activeA)
			local inactiveColor = CreateColor(1, 1, 1, inactiveA)
			curve:AddPoint(0, inactiveColor)
			curve:AddPoint(thresholdFraction, activeColor)
			curve:AddPoint(2.0, activeColor)
		end

		cache[fullKey] = curve
	end
	TRB.Functions.Color:SetFastCurve(cache, cache[fullKey], "visibility", conditionType, operator, thresholdFraction, activeA, inactiveA)

	return cache[fullKey]
end

-- Inactive-alpha colors keyed by alpha, standing in for a curve result when a threshold can't be measured.
local unmetVisibilityColors = {}

---@param inactiveAlpha number # 0-100
---@return table # A ColorMixin carrying the inactive alpha
local function GetUnmetVisibilityColor(inactiveAlpha)
	local color = unmetVisibilityColors[inactiveAlpha]
	if color == nil then
		color = CreateColor(1, 1, 1, inactiveAlpha / 100)
		unmetVisibilityColors[inactiveAlpha] = color
	end
	return color
end

---Evaluates the visibility alpha curve for an entry's resource/health condition.
---Passes the curve to UnitPowerPercent or UnitHealthPercent, which returns a secret
---ColorMixin.  The alpha channel of that color encodes the visibility decision.
---@param visSettings trbBarVisibilitySetting # The bar's visibility settings
---@param settings table|nil # Spec settings used to resolve spec-defined threshold types
---@return any|nil # A secret ColorMixin with alpha encoding visibility, or nil if not applicable
function TRB.Functions.BarVisibility:EvaluateVisibilityCurve(visSettings, settings)
	local conditionType = visSettings.resourceConditionType
	local operator = visSettings.resourceConditionOperator or ">="
	local threshold = visSettings.resourceConditionValue or 0
	local activeAlpha = visSettings.activeAlpha or 100
	local inactiveAlpha = visSettings.inactiveAlpha or 0
	local thresholdDefinition = self:GetVisibilityThresholdDefinition(conditionType, settings)

	local curve = self:BuildVisibilityAlphaCurve(conditionType, operator, threshold, activeAlpha, inactiveAlpha, settings)

	if thresholdDefinition ~= nil and thresholdDefinition.powerType ~= nil then
		return UnitPowerPercent("player", thresholdDefinition.powerType, true, curve)
	elseif conditionType == "resourcePercent" or conditionType == "resourceValue" then
		return UnitPowerPercent("player", TRB.Data.resource, true, curve)
	elseif conditionType == "healthPercent" or conditionType == "healthValue" then
		return UnitHealthPercent("player", true, curve)
	elseif conditionType == "petHealthPercent" or conditionType == "petResourcePercent" then
		-- No pet, or no pet power, leaves nothing to measure, so the threshold is not met.
		local attributes = TRB.Data.snapshotData.attributes
		if (attributes.petState or "none") == "none" then
			return GetUnmetVisibilityColor(inactiveAlpha)
		elseif conditionType == "petHealthPercent" then
			return UnitHealthPercent("pet", true, curve)
		elseif attributes.petPowerType == nil then
			return GetUnmetVisibilityColor(inactiveAlpha)
		end
		return UnitPowerPercent("pet", attributes.petPowerType, true, curve)
	end
	return nil
end

---Finishes a pass once its entries are settled: counts the bars that render themselves, restarts their idle displays, and
---shows or hides the bar text.
---@param anyShowing boolean # Whether any entry is showing
---@param snapshotData TRB.Classes.SnapshotData
---@param barTextSettings table?
---@return boolean # Whether any bar is showing (isTracking value)
local function FinishPass(anyShowing, snapshotData, barTextSettings)
	-- Not a ProcessBars entry, but isTracking gates the bar text its anchored entries render through, so it
	-- counts as showing for as long as it is on screen -- IsActive() blanks that text through every fade-out.
	if not anyShowing and (TRB.Functions.Castbar:IsRendering() or TRB.Functions.PetCastbar:IsRendering()) then
		anyShowing = true
	end
	-- Same for the target/focus cast bars.
	if not anyShowing and TRB.Functions.TargetCastbar:IsRendering() then
		anyShowing = true
	end
	-- Other Bars count while on screen, running or resting: they often show when nothing else does.
	if not anyShowing and TRB.Functions.OtherBars:IsRendering() then
		anyShowing = true
	end
	-- Skyriding bars too, which mostly show while every other bar is hidden by a mounted condition.
	if not anyShowing and TRB.Functions.Skyriding:IsRendering() then
		anyShowing = true
	end

	-- Kick the castbar's idle display (Always Show / non-zero inactive alpha) when no cast is active:
	-- its self-driven updater stops while idle-hidden, so this is what restarts it after settings
	-- changes, spec swaps, or reconstructions.
	local displaySettings = TRB.Functions.Class:GetActiveDisplaySettings()
	TRB.Functions.Castbar:EnsureIdleState(displaySettings)
	TRB.Functions.PetCastbar:EnsureIdleState(displaySettings)
	TRB.Functions.OtherBars:EnsureIdleState(displaySettings)
	TRB.Functions.Skyriding:EnsureIdleState(displaySettings)

	-- Detect hidden→visible transition: when the bar was not tracking but is now
	-- showing, fully invalidate the lookup memoization cache so that every
	-- variable is recomputed on the next RefreshLookupData pass.
	local wasTracking = snapshotData.attributes.isTracking
	snapshotData.attributes.isTracking = anyShowing
	if anyShowing and not wasTracking then
		TRB.Functions.BarText:InvalidateLookupMemoization()
		TRB.Data.barTextVisibilityRefreshNeeded = true
	elseif wasTracking and not anyShowing then
		TRB.Functions.Color:ClearResolvedText()
	end

	if anyShowing and barTextSettings ~= nil then
		TRB.Functions.BarText:Show(barTextSettings)
	else
		TRB.Functions.BarText:Hide(barTextSettings)
	end
	return anyShowing
end

---Evaluates and applies visibility for all bar entries. Sets isTracking and controls BarText.
---Uses alpha-based visibility with fade interpolation instead of binary Show/Hide.
---For entries with a resource/health threshold curve, the secret alpha from the curve
---is applied directly to the container frame (secret-safe via SetAlpha), identical in
---spirit to overcap color handling. Lua never compares the secret value.
---@param context TRB.Classes.BarVisibilityContext # The shared environment snapshot
---@param entries TRB.Classes.BarVisibilityEntry[] # Array of bar entries to process
---@param snapshotData TRB.Classes.SnapshotData # The snapshot data to update isTracking on
---@param settings table|nil # The spec settings the visibility curves read, and BarText:Show/Hide unless barTextSettings is given
---@param barTextSettings table|nil # The settings whose bar text list built the text frames, when they differ from settings
---@return boolean # Whether any bar is showing (isTracking value)
function TRB.Functions.BarVisibility:ProcessBars(context, entries, snapshotData, settings, barTextSettings)
	-- The bars the user added join every class's list here; Edit Mode's and Preview's entries already hold every group.
	if not TRB.Functions.EditMode:IsShowingAllBars() then
		TRB.Functions.CustomBars:AppendVisibilityEntries(entries, TRB.Frames.barGroups)
	end

	local curveReplay = self.curveReplay
	if self.selfDrivenDirty then
		if self:KeepEntries(context, entries, settings) then
			local isShowing = FinishPass(curveReplay.entriesShowing, snapshotData, barTextSettings or settings)
			ReadUneventedInputs(self.curveRecheck)
			self:MarkClean()
			return isShowing
		end
		self:MarkDirty()
	end

	local anyShowing = false
	local anyFading = false
	local anyEntryHasCurve = false
	local conditionsChanged = (self.dirtyToken ~= self.lastAppliedToken) or context.force
	local isRenderTransition = TRB.Functions.Bar:IsRenderTransitionActive()

	-- A forced, render transition, or Edit Mode pass leaves no record, so the next value change still gets a full pass.
	local recordPass = conditionsChanged and not context.force and not isRenderTransition
		and not TRB.Functions.EditMode:IsShowingAllBars()
	-- A fade-only pass has no Phase 1 results, so the last full pass's record says which bars the curve drives.
	local useCurveRecord = not conditionsChanged and not isRenderTransition and curveReplay.valid
		and curveReplay.barGroups == TRB.Frames.barGroups
	if conditionsChanged then
		curveReplay.count = 0
		curveReplay.valid = false
	end

	for _, entry in ipairs(entries) do
		if entry.barGroup ~= nil then
			local visSettings = entry.visibilitySettings
			local hasCurve = visSettings ~= nil
				and visSettings.resourceConditionType ~= nil
				and visSettings.resourceConditionType ~= "none"
			if hasCurve then
				anyEntryHasCurve = true
			end

			-- Phase 1: Evaluate conditions and compute target alpha (only when dirty)
			if conditionsChanged then
				local boolShow = self:ShouldShowBar(context, entry)
				local forceHide = context.force
					or not context.specSupported
					or not entry.enabled
					or visSettings == nil
					or (visSettings and visSettings.neverShow == true)
					or self:ShouldForceHideBar(context, entry)
				-- Cache boolShow and thresholdEligible so Phase 3 can:
				--  (a) skip the curve when boolean conditions already satisfy the OR,
				--  (b) skip the curve when force/neverShow/unsupported make it ineligible.
				entry.boolShowCached = boolShow
				entry.forceHideCached = forceHide
				local thresholdEligible = entry.enabled
					and visSettings ~= nil
					and not forceHide
				entry.thresholdEligibleCached = thresholdEligible
				local targetAlpha, fadeDuration
				local fadeDelay = 0

				if forceHide then
					targetAlpha = 0
					fadeDuration = 0
					fadeDelay = 0
					-- A bar leaves with its shapeshift form, also during a fade: another one can have its place by now.
					if entry.barGroup.currentAlpha > 0 and self:IsHiddenByForm(visSettings) then
						entry.barGroup.targetAlpha = -1
					end
				elseif hasCurve and boolShow then
					-- Boolean conditions already satisfied (OR short-circuit).
					-- Show at active alpha; the curve is not needed this tick.
					targetAlpha = (visSettings and visSettings.activeAlpha or 100) / 100
					fadeDuration = 0
				elseif hasCurve then
					-- Boolean conditions did not match. The curve decides visibility.
					-- Keep the bar renderable at active alpha so the curve can supply
					-- the final opacity in Phase 3 (identical pattern to overcap colors).
					if thresholdEligible then
						targetAlpha = (visSettings and visSettings.activeAlpha or 100) / 100
						fadeDuration = 0
					else
						targetAlpha = (visSettings and visSettings.inactiveAlpha or 0) / 100
						fadeDuration = visSettings and visSettings.fadeDuration or 0
						fadeDelay = visSettings and visSettings.fadeDelay or 0
					end
				elseif boolShow then
					targetAlpha = (visSettings and visSettings.activeAlpha or 100) / 100
					fadeDuration = 0
				else
					targetAlpha = (visSettings and visSettings.inactiveAlpha or 0) / 100
					fadeDuration = visSettings and visSettings.fadeDuration or 0
					fadeDelay = visSettings and visSettings.fadeDelay or 0
				end

				-- During render transitions, snap to 0 instantly (no fade)
				if isRenderTransition then
					targetAlpha = 0
					fadeDuration = 0
					fadeDelay = 0
				end

				entry.barGroup:SetTargetAlpha(targetAlpha, fadeDuration, fadeDelay)
			end

			-- Phase 2: Interpolate fade (runs every tick while fading)
			local currentAlpha, stillFading = entry.barGroup:UpdateFade()
			if stillFading then
				anyFading = true
			end

			-- Phase 3: Apply alpha, show/hide, and apply secret curve alpha if applicable
			if currentAlpha > 0 then
				anyShowing = true
				if not entry.barGroup.isVisible then
					if entry.setMaxNodes then
						entry.barGroup:SetMaxNodes(entry.setMaxNodes)
					end
					entry.barGroup:Show()
					if entry.showNodesCount then
						entry.barGroup:ShowNodes(entry.showNodesCount)
					end
				end

				-- If a curve is active, boolean conditions didn't already satisfy
				-- the OR, AND the entry is eligible (not force-hidden/neverShow/
				-- unsupported), evaluate the curve and apply the secret alpha.
				-- Otherwise fall through to the normal fade alpha.
				local curveDriven
				if useCurveRecord then
					curveDriven = IsCurveRecorded(curveReplay, entry.barGroup, visSettings)
				else
					curveDriven = hasCurve and not entry.boolShowCached and entry.thresholdEligibleCached
				end
				if curveDriven then
					ApplyCurveAlpha(entry.barGroup, visSettings, settings, currentAlpha)
					if recordPass then
						local index = curveReplay.count + 1
						local item = curveReplay[index]
						if item == nil then
							item = {}
							curveReplay[index] = item
						end
						item.barGroup = entry.barGroup
						item.visibilitySettings = visSettings
						curveReplay.count = index
					end
				else
					entry.barGroup.hideVersion = entry.barGroup.hideVersion + 1
					entry.barGroup.containerFrame:SetAlpha(currentAlpha)
				end
			else
				if entry.barGroup.isVisible then
					entry.barGroup:Hide()
				end
			end
		end
	end

	self.fading = anyFading
	self.hasResourceCurve = anyEntryHasCurve

	-- Collapse/expand container frames based on resolved visibility.
	-- Visible bars are expanded back to their layout height.
	-- Hidden bars fall into two categories:
	--   1. Permanently hidden (neverShow, disabled by class precondition, or no settings):
	--      collapsed to 0.001 so children anchored through them slide together (no gap).
	--   2. Dynamically hidden (conditions like "in combat" not met, but bar is eligible):
	--      maintain layoutHeight as an invisible positioning scaffold so that bars
	--      anchored through them stay in place and don't shift when visibility toggles.
	for _, entry in ipairs(entries) do
		if entry.barGroup ~= nil and entry.barGroup.containerFrame then
			if entry.barGroup.currentAlpha > 0 then
				entry.barGroup.hiddenByForm = false
				if entry.barGroup.layoutHeight and entry.barGroup.layoutHeight > 0 then
					entry.barGroup.containerFrame:SetHeight(entry.barGroup.layoutHeight)
				end
				if entry.barGroup.layoutWidth and entry.barGroup.layoutWidth > 0 then
					entry.barGroup.containerFrame:SetWidth(entry.barGroup.layoutWidth)
				end
			else
				-- Determine if this bar is permanently hidden (collapse) or
				-- dynamically hidden (maintain height as invisible scaffold).
				local hiddenByForm = self:IsHiddenByForm(entry.visibilitySettings)
				entry.barGroup.hiddenByForm = hiddenByForm
				local isPermanentlyHidden = not entry.enabled
					or entry.visibilitySettings == nil
					or entry.visibilitySettings.neverShow == true
					or entry.forceHideCached == true
					-- A fade-only pass doesn't look at the conditions, and a shapeshift form hides as Never Show does.
					or hiddenByForm
				if isPermanentlyHidden then
					entry.barGroup.containerFrame:SetHeight(0.001)
					entry.barGroup.containerFrame:SetWidth(0.001)
				else
					-- Dynamically hidden: keep layout dimensions so anchored bars don't shift
					if entry.barGroup.layoutHeight and entry.barGroup.layoutHeight > 0 then
						entry.barGroup.containerFrame:SetHeight(entry.barGroup.layoutHeight)
					end
					if entry.barGroup.layoutWidth and entry.barGroup.layoutWidth > 0 then
						entry.barGroup.containerFrame:SetWidth(entry.barGroup.layoutWidth)
					end
				end
			end
		end
	end

	-- A fade-only pass can leave a collapsed bar at its layout size, so nothing is kept over it.
	curveReplay.entriesShowing = nil
	if recordPass then
		curveReplay.entriesShowing = anyShowing
	end
	anyShowing = FinishPass(anyShowing, snapshotData, barTextSettings or settings)

	if recordPass then
		curveReplay.settings = settings
		curveReplay.barGroups = TRB.Frames.barGroups
		curveReplay.valid = true
		ReadUneventedInputs(self.curveRecheck)
		RecordInputs(context, entries)
	end

	if conditionsChanged then
		self:MarkClean()
	end
	return anyShowing
end

---Appends the Pet Resource and Pet Health entries on a spec with a pet, and nothing on any other spec.
---@param entries TRB.Classes.BarVisibilityEntry[]
---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param settings table? # The spec cache settings
function TRB.Functions.BarVisibility:AppendPetEntries(entries, barGroups, settings)
	local character = TRB.Data.character
	if not TRB.Classes.BarTypeRegistry:SpecHasPet(character.classId, character.specId) then
		return
	end
	local displayBar = settings and settings.displayBar
	for _, barKey in ipairs(TRB.Classes.BarTypeRegistry.petBarKeys) do
		self:AddEntry(entries, barGroups and barGroups[barKey], displayBar and displayBar[barKey],
			not TRB.Functions.Bar:IsBarTalentGatedHidden(barKey), 1, nil)
	end
end

---Appends the Totems bar's entry on a spec with totems, and nothing on any other spec.
---@param entries TRB.Classes.BarVisibilityEntry[]
---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param settings table? # The spec cache settings
function TRB.Functions.BarVisibility:AppendTotemEntries(entries, barGroups, settings)
	local character = TRB.Data.character
	if not TRB.Classes.BarTypeRegistry:SpecHasTotems(character.classId, character.specId) then
		return
	end
	local displayBar = settings and settings.displayBar
	local bars = settings and settings.bars
	for _, barKey in ipairs(TRB.Classes.BarTypeRegistry.totemBarKeys) do
		local nodeCount = TRB.Functions.Totems:GetVisibleNodeCount(bars and bars[barKey])
		self:AddEntry(entries, barGroups and barGroups[barKey], displayBar and displayBar[barKey], true, nodeCount, nil)
	end
end

---Hides all bars in the entries list unconditionally. Used for fallback paths (no settings, unsupported spec).
---@param entries TRB.Classes.BarVisibilityEntry[]|nil # Array of bar entries, or nil
---@param snapshotData TRB.Classes.SnapshotData # The snapshot data to update
---@param settings table|nil # Settings to pass to BarText:Hide, may be nil
function TRB.Functions.BarVisibility:HideAllEntries(entries, snapshotData, settings)
	if entries then
		for _, entry in ipairs(entries) do
			if entry.barGroup ~= nil then
				entry.barGroup.targetAlpha = 0
				entry.barGroup.currentAlpha = 0
				entry.barGroup:Hide()
				-- Collapse container so anchored children slide together
				if entry.barGroup.containerFrame then
					entry.barGroup.containerFrame:SetHeight(0.001)
					entry.barGroup.containerFrame:SetWidth(0.001)
				end
			end
		end
	end

	self.fading = false
	self.curveReplay.valid = false
	snapshotData.attributes.isTracking = false
	TRB.Functions.Color:ClearResolvedText()
	if settings ~= nil then
		TRB.Functions.BarText:Hide(settings)
	end

	self:MarkClean()
end

---Hides all bar groups in TRB.Frames.barGroups unconditionally. Used when no entries are available.
---@param snapshotData TRB.Classes.SnapshotData # The snapshot data to update
function TRB.Functions.BarVisibility:HideAllBarGroups(snapshotData)
	local barGroups = TRB.Frames.barGroups
	if barGroups then
		for _, group in pairs(barGroups) do
			if type(group) == "table" and group.Hide then
				group.targetAlpha = 0
				group.currentAlpha = 0
				group:Hide()
			end
		end
	end
	self.fading = false
	self.curveReplay.valid = false
	snapshotData.attributes.isTracking = false
	TRB.Functions.Color:ClearResolvedText()

	self:MarkClean()
end

---Convenience: Builds entries from barGroups for Edit Mode display.
---Every bar previews at full size so it can be repositioned, except bars set to "Never Show",
---which get a collapsing entry so they don't render in Edit Mode.
---@param barGroups table # TRB.Frames.barGroups
---@param displayBar table|nil # The displayBar settings table (used to resolve per-bar Never Show)
---@param maxResource2 number|nil # Max secondary resource count (for ShowNodes)
---@return TRB.Classes.BarVisibilityEntry[]
function TRB.Functions.BarVisibility:BuildEditModeEntries(barGroups, displayBar, maxResource2)
	local entries = {}
	local alwaysVis = { neverShow = false, alwaysShow = true, conditions = {}, hideConditions = {} }
	local neverVis = { neverShow = true, alwaysShow = false, conditions = {}, hideConditions = {} }

	-- In Edit Mode a bar previews at full size unless it is set to "Never Show", in which case
	-- it gets a collapsing entry (ProcessBars shrinks its container to 0.001) so it doesn't render.
	local visSource = displayBar and { displayBar = displayBar } or nil
	local function visFor(barKey)
		if TRB.Functions.Bar:IsBarNeverShow(visSource, barKey) then
			return neverVis
		end
		return alwaysVis
	end

	-- Primary
	if barGroups.primary then
		entries[#entries + 1] = TRB.Classes.BarVisibilityEntry:New(
			barGroups.primary,
			visFor("primary"),
			true,
			nil,
			nil
		)
	end

	-- Secondary: only when nodes exist
	if barGroups.secondary and (maxResource2 or 0) > 0 then
		entries[#entries + 1] = TRB.Classes.BarVisibilityEntry:New(
			barGroups.secondary,
			visFor("secondary"),
			true,
			maxResource2,
			nil
		)
	end

	-- Health
	if barGroups.health then
		entries[#entries + 1] = TRB.Classes.BarVisibilityEntry:New(
			barGroups.health,
			visFor("health"),
			true,
			1,
			nil
		)
	end

	-- Utility
	if barGroups.utility then
		entries[#entries + 1] = TRB.Classes.BarVisibilityEntry:New(
			barGroups.utility,
			visFor("utility"),
			true,
			1,
			nil
		)
	end

	-- Iterate remaining bar groups (custom bar types: mana, stagger, defensives, cast bars, etc.)
	for key, group in pairs(barGroups) do
		if type(group) == "table" and group.Hide and key ~= "primary" and key ~= "secondary" and key ~= "health" and key ~= "utility" then
			local nodeCount = group.maxNodes or 1
			entries[#entries + 1] = TRB.Classes.BarVisibilityEntry:New(
				group,
				visFor(key),
				true,
				nodeCount,
				nil
			)
		end
	end

	return entries
end
