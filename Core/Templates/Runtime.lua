local _, TRB = ...

-- Class template, part 2 of 4 (the Runtime stage): what a class module gets from Install, from the class's DefineClass
-- definition. A class with abilities of its own to track fills hooks on the runtime Install returns.

TRB.Templates.Runtime = {}

local AudioCues = TRB.Functions.AudioCues
local BarText = TRB.Functions.BarText
local lookupChanged = BarText.LookupChanged
local BarVisibility = TRB.Functions.BarVisibility
local Bar = TRB.Functions.Bar
local nodeKeys = Bar.nodeKeys
local Color = TRB.Functions.Color
local Character = TRB.Functions.Character
-- Inside the 20Hz tick these reuse player/pet curve results until the next power or health event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent
local Threshold = TRB.Functions.Threshold
-- With secret values, curves decide what overcaps; without them the resource is compared as a plain number.
local secretValues = TRB.Flavor.secretValues

---What one bar update works with, handed to the hooks that take it. Each specialization reuses its own.
---@class TRB.Templates.BarPass
---@field public currentTime number
---@field public spells TRB.Classes.SpecializationSpellsBase
---@field public snapshots table<integer, TRB.Classes.Snapshot>
---@field public snapshotData TRB.Classes.SnapshotData
---@field public barGroups table<string, TRB.Classes.BarGroup>
---@field public specSettings table # the specialization's saved settings
---@field public settings table # its composed settings, with the globals it uses
---@field public isStealthed boolean # stealthed, by a buff that counts as stealth too; false for a spec that doesn't care
---@field public stealthViaBuff boolean # whether such a buff is active
---@field public conditions table<string, boolean?> # whether each built-in Color Indicator's condition is met; kept between updates
---@field public colors table<string, table> # bar, border, and background color by color target
---@field public claimed table<string, table<string, boolean>> # which of those an indicator set
---@field public gateState TRB.IndicatorGateState
---@field public healthVersion integer? # the health values version the hidden health, pet, and totem bars last took in
---@field public petVersion integer? # the same for the pet's values
---@field public totemsVersion integer? # and for which totems are up

---What Install builds for the player's class, with the hooks its class module may fill. A hook or value set on one of
---`specs` is that specialization's alone.
---@class TRB.Templates.ClassRuntime
---@field public classDef TRB.Templates.ClassDefinition
---@field public specCache table<string, TRB.Classes.SpecCache>
---@field public specs table<string, TRB.Templates.SpecRuntime> # keyed by specName
---@field public talents TRB.Classes.Talents?
---@field public SwitchSpec fun()
---@field public ConstructResourceBar fun(settings: table)
---@field public FillSpellData table<string, fun()> # keyed by specName
---@field public LayOutBars fun() # lays out and paints the active specialization's bars again, after what decides their nodes changed
---@field public RebuildSecondary fun() # builds the active specialization's secondary bar again, after an option changed how many nodes it has
---@field public stance string? # stance the class module last read, matched against a threshold's `stances` set
---@field public events string[]? # client events OnEvent gets while the specialization is active and turned on
---@field public secretEvents table<string, boolean>? # those of `events` that come with a secret first argument, which OnEvent doesn't read
---@field public castCostEvents table<string, boolean>? # the cast events that read a mana cast's cost; nil is its start and pushback
---@field public percentLogicCurve LuaCurveObject? # what bar text conditions read the resource's percent through; nil is a fraction of 1
---@field public thresholdAudioTarget string? # the only bar whose threshold lines play their sounds; nil is every bar
---@field public restsFormHiddenBars boolean? # leaves a bar that its shapeshift form hides as it was drawn last until the form shows it; nil keeps it current
---@field public OnSettingsLoaded fun(settings: table)? # as the bootstrap's hook of that name
---@field public OnReady fun()? # as the bootstrap's hook of that name
---@field public InitializeCache fun(cache: TRB.Classes.SpecCache, spells: TRB.Classes.SpecializationSpellsBase)? # a new spec cache: its character defaults, attributes, and snapshots beyond the spec's buffs
---@field public OnSpecLoaded fun(spells: TRB.Classes.SpecializationSpellsBase)? # SwitchSpec, once the specialization's data is in: start its tracking over
---@field public OnEvent fun(event: string, ...)? # one of `events`
---@field public OnSpellCast fun(event: trbSpellCastType, spellId: integer?, ...)? # any of the player's cast events, with the rest of its payload
---@field public OnSpellCastSucceeded fun(spellId: integer?, castGuid: string?)? # the player's UNIT_SPELLCAST_SUCCEEDED
---@field public CheckClassCharacter fun(spells: TRB.Classes.SpecializationSpellsBase)? # end of CheckCharacter: re-read character values the class module keeps
---@field public GetSecondaryMax fun(spells: TRB.Classes.SpecializationSpellsBase): integer # the secondary bar's maximum, when neither its power nor its declaration says; 0 hides the bar
---@field public GetBarNodeCount fun(barKey: string, settings: table): integer? # how many nodes a bar shows now, when it isn't its maximum; 0 hides the bar
---@field public OnBarsBuilding fun(settings: table)? # before the bars are laid out: work out what their node counts read
---@field public BuildSecondary fun(settings: table, group: TRB.Classes.BarGroup)? # builds the secondary bar's nodes in place of the template
---@field public OnBarsBuilt fun(settings: table, barGroups: table<string, TRB.Classes.BarGroup>)? # once the bars stand: what the class module draws on them
---@field public GetClassTextFrame fun(anchor: string): Frame?, boolean?, boolean? # the frame behind a normalized bar text anchor, whether it is enabled, and whether it shows; nothing leaves it to the declaration
---@field public UpdateClassSnapshot fun(currentTime: number)? # every bar update: advance the class's own timers
---@field public HasStealthBuff fun(pass: TRB.Templates.BarPass): boolean? # whether a buff counts as stealth right now
---@field public UpdateClassConditions fun(pass: TRB.Templates.BarPass)? # sets the condition of every built-in Color Indicator that doesn't follow a buff
---@field public SeedClassColors fun(pass: TRB.Templates.BarPass)? # the unindicated colors that aren't a bar's own settings
---@field public RefreshThresholdState fun(state: TRB.Classes.ThresholdState, pass: TRB.Templates.BarPass)? # what the spec's threshold snowflakes read
---@field public IsFlashing fun(pass: TRB.Templates.BarPass): boolean? # whether the resource bar's flash, when it's turned on, applies
---@field public ColorResourceBar fun(pass: TRB.Templates.BarPass, node: TRB.Classes.BarNode, colors: table)? # colors the resource bar in place of the template
---@field public IsOvercapPaused fun(barKey: string): boolean? # whether the overcap colors of a bar and its text rest right now, besides in stealth
---@field public GetSecondaryCount fun(snapshotData: TRB.Classes.SnapshotData): integer # how many of the secondary bar's nodes are filled, when neither its power nor its buff says
---@field public GetCounterValue fun(snapshotData: TRB.Classes.SnapshotData): number # what the secondary bar's sounds go by, when it isn't the number of filled nodes
---@field public GetNodeFill fun(ownColors: table, place: integer, max: integer): table? # a filled secondary node's own color by its place, in place of Penultimate and Final; nil is the bar's
---@field public PaintSecondary fun(pass: TRB.Templates.BarPass, count: integer)? # draws the secondary bar in place of the template
---@field public UpdateClassAudio fun(pass: TRB.Templates.BarPass)? # every bar update, hidden bars or not: the class's own audio cues
---@field public IsOverThreshold fun(settings: table): boolean? # whether the over-threshold text color applies, when it isn't any threshold ability being usable
---@field public RefreshClassLookupData fun(lookup: table, lookupLogic: table, prevState: table, activeVars: table?)? # the class's own bar text values
---@field public IsValidClassVariable fun(var: string): boolean? # bare checks of the class's own bar text values
---@field public HasClassTimers fun(): boolean? # whether a class timer is counting down

---A built-in Color Indicator that follows a buff, the way a bar update reads it.
---@class TRB.Templates.RuntimeIndicator
---@field public key string
---@field public buffKey string
---@field public buff TRB.Classes.SnapshotBuff # looked up once the snapshots exist
---@field public stacks integer? # how many of the buff's stacks it takes; nil is any
---@field public endOf string? # its endOf settings key, for an indicator that is on only while the buff is ending

---A bar text variable that follows a tracked buff.
---@class TRB.Templates.BuffVariable
---@field public variable string
---@field public buffKey string
---@field public buff TRB.Classes.SnapshotBuff # looked up once the snapshots exist
---@field public isStacks boolean # its stacks rather than its time left
---@field public isTracked boolean # as the Cooldown Manager reads it rather than counted here

---Which of a spec's bar text variables are in use, as of the text it was worked out from.
---@class TRB.Templates.VariableUse
---@field public activeVars table<string, boolean>|false|nil # Core's set for that text; false before the first look
---@field public value boolean
---@field public max boolean
---@field public percent boolean
---@field public resource boolean # any of those three
---@field public casting boolean
---@field public secondary boolean
---@field public stealth boolean
---@field public buffs TRB.Templates.BuffVariable[]
---@field public timers TRB.Classes.SnapshotBuff[] # the buffs whose time or stacks the text shows
---@field public powers TRB.Templates.PowerBar[]

---@class TRB.Templates.AnchorNode
---@field public bar string # bar key
---@field public node integer

---One of a spec's bars that Color Indicators can color.
---@class TRB.Templates.ColoredBar
---@field public key string # its colors.bars key
---@field public target string

---One of a spec's bars that shows a power: its resource bar, or one with a power of the character's besides the spec's own.
---@class TRB.Templates.PowerBar
---@field public key string # bar key
---@field public token string? # nil for the resource bar, whose power Core reads into the snapshot
---@field public powerType integer? # nil for a bar declared without an archetype
---@field public defaultMax integer # its range before the client reports a maximum
---@field public target string? # what Color Indicators call it
---@field public variables TRB.Templates.ResourceVariables? # nil without bar text variables of its own
---@field public aliasesResource boolean # whether $resource can stand for its variables
---@field public precisionKey string? # its `precision` setting
---@field public textColor string # its colors.text key
---@field public overcap TRB.Templates.SpecOvercap? # nil when its power can't overcap
---@field public pausesInStealth boolean # whether its overcap colors pause in stealth
---@field public thresholdBar TRB.Classes.ThresholdBar
---@field public ownConditions table<string, boolean> # the condition of its own Overcap gradients
---@field public ownGradients table<string, table> # the elements those color; refilled each time it is drawn

---One specialization's side of the runtime. What it doesn't set itself reads through to the class's.
---@class TRB.Templates.SpecRuntime : TRB.Templates.ClassRuntime
---@field public spec TRB.Templates.SpecDefinition
---@field public cache TRB.Classes.SpecCache
---@field public pass TRB.Templates.BarPass
---@field public primaryTarget string # what Color Indicators call the resource bar
---@field public secondaryTarget string? # and the secondary bar
---@field public secondaryColorsKey string? # the colors.bars key of the secondary's colors; nil is colors.comboPoints
---@field public secondaryBuff TRB.Classes.SnapshotBuff? # the buff whose stacks fill the secondary bar
---@field public hasPet boolean # whether it can have the pet bars
---@field public coloredBars TRB.Templates.ColoredBar[]
---@field public resourceBar TRB.Templates.PowerBar
---@field public powerBars TRB.Templates.PowerBar[] # the others that show a power
---@field public powerBarKeys table<string, boolean> # their bar keys
---@field public powerTokens table<string, boolean>? # the powers those show
---@field public overcapBars TRB.Templates.PowerBar[] # the bars whose Overcap condition can change, which with secret values only stealth does
---@field public indicators TRB.Templates.RuntimeIndicator[]
---@field public gates table<string, string|string[]|false>? # what each indicator can't be met without; nil when all of them always can be
---@field public buffVariables TRB.Templates.BuffVariable[] # times left first, since reading one ends a buff that ran out
---@field public use TRB.Templates.VariableUse
---@field public validVariables table<string, boolean|fun(var: string): boolean?> # bare checks of its bar text variables; the class module may add its own
---@field public anchorNodes table<string, TRB.Templates.AnchorNode|false> # the node behind each normalized bar text anchor; the class module may add its own
---@field public barPainters table<string, fun(pass: TRB.Templates.BarPass, group: TRB.Classes.BarGroup)> # draws one of the spec's other bars, by bar key; the class module's own, set as it loads and called while the bar is on
---@field public paintedBars { key: string, paint: fun(pass: TRB.Templates.BarPass, group: TRB.Classes.BarGroup) }[] # the bars with a painter, in the spec's order

---Whether a cast is showing a cost or gain.
---@return boolean
local function IsCastingResource()
	local casting = TRB.Data.snapshotData.casting
	return casting.resourceRaw ~= nil and casting.resourceRaw ~= 0
end

---Whether a variable's logic value is a number above zero.
---@param var string
---@return boolean
local function IsAboveZero(var)
	local value = TRB.Data.lookupLogic[var]
	return type(value) == "number" and value > 0
end

---@return boolean
local function IsStealthed()
	return TRB.Data.character.isStealthed == true
end

---The bare check of a bar text variable that follows a buff: while the buff is up, and what it shows is known.
---@param entry TRB.Templates.BuffVariable
---@return fun(): boolean
local function BuildBuffCheck(entry)
	return function()
		local buff = entry.buff
		if buff == nil or not buff.isActive then
			return false
		elseif not entry.isTracked then
			return true
		end
		local properties = buff.customProperties
		if entry.isStacks then
			return properties.stacks ~= nil
		end
		return properties.remaining ~= nil or properties.remainingText ~= nil
	end
end

---The bare checks of the bar text variables a spec's declaration gives it: a maximum and the secondary count always
---pass, and a resource only where it can't be secret, while above zero.
---@param spec TRB.Templates.SpecDefinition
---@param buffVariables TRB.Templates.BuffVariable[]
---@param powerBars TRB.Templates.PowerBar[]
---@return table<string, boolean|fun(var: string): boolean?>
local function BuildValidVariables(spec, buffVariables, powerBars)
	local variables = spec.variables
	local valid = { ["$resourceMax"] = true, [variables.max] = true }
	if not secretValues then
		valid["$resource"], valid[variables.value] = IsAboveZero, IsAboveZero
		if variables.percent ~= nil then
			valid["$resourcePercent"], valid[variables.percent] = IsAboveZero, IsAboveZero
		end
	end
	if variables.casting ~= nil then
		valid[variables.casting] = IsCastingResource
	end
	if spec.stealth then
		valid["$inStealth"] = IsStealthed
	end
	if spec.secondaryVariables ~= nil then
		for i, variable in ipairs(spec.secondaryVariables.values) do
			valid[variable], valid[spec.secondaryVariables.maxes[i]] = true, true
		end
	end
	for _, bar in ipairs(powerBars) do
		local powerVariables = bar.variables
		if powerVariables ~= nil then
			valid[powerVariables.max] = true
			if not secretValues then
				valid[powerVariables.value] = IsAboveZero
				if powerVariables.percent ~= nil then
					valid[powerVariables.percent] = IsAboveZero
				end
			end
		end
	end
	for _, entry in ipairs(buffVariables) do
		valid[entry.variable] = BuildBuffCheck(entry)
	end
	return valid
end

---The bar text variables that follow a buff.
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Templates.BuffVariable[]
local function BuildBuffVariables(spec)
	local variables, stacks = {}, {}
	for _, value in ipairs(spec.barTextValues ~= nil and spec.barTextValues() or {}) do
		local buffKey = value.timer or value.stacks
		if buffKey ~= nil then
			local list = value.timer ~= nil and variables or stacks
			list[#list + 1] = { variable = value.variable, buffKey = buffKey, isStacks = value.timer == nil, isTracked = value.cdm ~= nil }
		end
	end
	for _, entry in ipairs(stacks) do
		variables[#variables + 1] = entry
	end
	return variables
end

---What the runtime goes by for one bar that shows a power.
---@param spec TRB.Templates.SpecDefinition
---@param key string
---@param resource TRB.Templates.Archetype? # nil for a bar declared without an archetype
---@param bar TRB.Templates.SpecBar? # nil for the resource bar
---@return TRB.Templates.PowerBar
local function NewPowerBar(spec, key, resource, bar)
	local overcap = nil
	for _, specOvercap in ipairs(spec.overcaps) do
		if specOvercap.barKey == key then
			overcap = specOvercap
		end
	end
	local textColor = bar ~= nil and bar.textColor or nil
	return {
		key = key,
		token = bar ~= nil and bar.powerToken or nil,
		powerType = resource ~= nil and resource.powerType or nil,
		defaultMax = resource ~= nil and resource.defaultMax or 1,
		target = spec.barTargets[key],
		variables = bar ~= nil and bar.variables or nil,
		aliasesResource = bar ~= nil and bar.aliasesResource == true,
		precisionKey = bar ~= nil and bar.variable or nil,
		textColor = textColor ~= nil and textColor.key or "current",
		overcap = overcap,
		pausesInStealth = spec.stealth == true and overcap ~= nil and overcap.archetype.overcap.pausedInStealth == true,
		thresholdBar = TRB.Classes.ThresholdBar:New(key),
		ownConditions = overcap ~= nil and { [overcap.indicator] = true } or {},
		ownGradients = {},
	}
end

---The built-in Color Indicators that follow a buff, and what each built-in can't be met without.
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Templates.RuntimeIndicator[]
---@return table<string, string|(string|TRB.IndicatorSetGate)[]|false>
local function BuildIndicators(spec)
	local indicators, endingIndicators, gates = {}, {}, {}
	for _, indicator in ipairs(spec.indicators or {}) do
		local gate = indicator.gate
		if gate == nil then
			gate = indicator.buff
		end
		if gate ~= true then
			gates[indicator.key] = gate
		end
		if indicator.buff ~= nil then
			local endOf = indicator.endOf ~= nil and indicator.endOf.key or nil
			local list = endOf ~= nil and endingIndicators or indicators
			list[#list + 1] = { key = indicator.key, buffKey = indicator.buff, stacks = indicator.stacks, endOf = endOf }
		end
	end
	-- Reading the time left ends a buff that ran out, so the rows that do so come last.
	for _, indicator in ipairs(endingIndicators) do
		indicators[#indicators + 1] = indicator
	end
	return indicators, gates
end

---The bar node behind each bar text anchor a spec's bars declare: a bar's nth anchor is its nth node.
---@param spec TRB.Templates.SpecDefinition
---@return table<string, TRB.Templates.AnchorNode|false>
local function BuildAnchorNodes(spec)
	local nodes = {
		Resource = { bar = "primary", node = 1 }, ResourceBar = { bar = "primary", node = 1 },
		Health = { bar = "health", node = 1 }, HealthBar = { bar = "health", node = 1 },
	}
	for _, bar in ipairs(spec.bars) do
		if bar.maxNodes == 1 then
			nodes[string.upper(string.sub(bar.key, 1, 1)) .. string.sub(bar.key, 2) .. "Bar"] = { bar = bar.key, node = 1 }
		end
	end
	local descriptor = TRB.Classes.SpecDescriptor:GetByKey(spec.entry.compositeKey)
	for barKey, anchors in pairs(descriptor ~= nil and descriptor.barTextAnchorFrames or {}) do
		for i, anchor in ipairs(anchors) do
			nodes[BarText:NormalizeAnchorKey(anchor.frame)] = { bar = barKey, node = i }
		end
	end
	return nodes
end

---Builds one specialization's side of a class runtime from what the spec declares.
---@param runtime TRB.Templates.ClassRuntime
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Templates.SpecRuntime
local function NewSpecRuntime(runtime, spec)
	local colors, claimed, barTargets = {}, {}, spec.barTargets
	for _, target in ipairs(spec.colorTargets) do
		colors[target.key], claimed[target.key] = {}, {}
	end
	local resourceBar = NewPowerBar(spec, "primary", spec.archetype)
	local coloredBars, powerBars, powerBarKeys, powerTokens, overcapBars = {}, {}, {}, {}, {}
	if resourceBar.overcap ~= nil and (resourceBar.pausesInStealth or not secretValues) then
		overcapBars[1] = resourceBar
	end
	for _, bar in ipairs(spec.bars) do
		if barTargets[bar.key] ~= nil then
			coloredBars[#coloredBars + 1] = { key = bar.key, target = barTargets[bar.key] }
		end
		if bar.powerToken ~= nil then
			local powerBar = NewPowerBar(spec, bar.key, bar.resource, bar)
			powerBars[#powerBars + 1] = powerBar
			powerBarKeys[bar.key], powerTokens[bar.powerToken] = true, true
			-- With secret values its Overcap rows stay unmet for the shared resolver, and the bar resolves them itself.
			if powerBar.overcap ~= nil and not secretValues then
				overcapBars[#overcapBars + 1] = powerBar
			end
		end
	end
	local conditions = { borderStealth = false }
	if resourceBar.overcap ~= nil then
		-- With secret values the overcap curve decides, and nothing but stealth ever turns the row off.
		conditions[resourceBar.overcap.indicator] = secretValues == true
	end
	local indicators, gates = BuildIndicators(spec)
	local buffVariables = BuildBuffVariables(spec)

	local secondaryTraits = spec.secondary ~= nil and spec.secondary.descriptor or nil
	return setmetatable({
		spec = spec,
		cache = TRB.Classes.SpecCache:New(),
		pass = {
			isStealthed = false,
			stealthViaBuff = false,
			conditions = conditions,
			colors = colors,
			claimed = claimed,
			gateState = Color:NewIndicatorGateState(),
		},
		primaryTarget = barTargets.primary,
		secondaryTarget = barTargets.secondary,
		secondaryColorsKey = secondaryTraits ~= nil and secondaryTraits.colorsBarKey or nil,
		hasPet = TRB.Classes.BarTypeRegistry:SpecHasPet(runtime.classDef.classId, spec.entry.specId),
		coloredBars = coloredBars,
		resourceBar = resourceBar,
		powerBars = powerBars,
		powerBarKeys = powerBarKeys,
		powerTokens = next(powerTokens) ~= nil and powerTokens or nil,
		overcapBars = overcapBars,
		indicators = indicators,
		gates = next(gates) ~= nil and gates or nil,
		buffVariables = buffVariables,
		use = { activeVars = false, buffs = {}, timers = {}, powers = {} },
		validVariables = BuildValidVariables(spec, buffVariables, powerBars),
		anchorNodes = BuildAnchorNodes(spec),
		barPainters = {},
		paintedBars = {},
	}, { __index = runtime }) --[[@as TRB.Templates.SpecRuntime]]
end

---Looks up the snapshot buffs a spec's indicators, bar text, and secondary bar follow, which stay the same from here on.
---@param active TRB.Templates.SpecRuntime
local function ResolveTrackedBuffs(active)
	local spells, snapshots = active.cache.spellsData.spells, active.cache.snapshotData.snapshots
	local secondary = active.spec.secondary
	if secondary ~= nil and secondary.buff ~= nil then
		active.secondaryBuff = snapshots[spells[secondary.buff].id].buff
	end
	for _, indicator in ipairs(active.indicators) do
		indicator.buff = snapshots[spells[indicator.buffKey].id].buff
	end
	for _, entry in ipairs(active.buffVariables) do
		entry.buff = snapshots[spells[entry.buffKey].id].buff
	end
end

---Collects the bars of a spec that something draws.
---@param active TRB.Templates.SpecRuntime
local function ResolvePaintedBars(active)
	wipe(active.paintedBars)
	for _, bar in ipairs(active.spec.bars) do
		local paint = active.barPainters[bar.key]
		if paint ~= nil and not bar.unavailable then
			active.paintedBars[#active.paintedBars + 1] = { key = bar.key, paint = paint }
		end
	end
end

---Works out which of a spec's variables the bar text in use has.
---@param active TRB.Templates.SpecRuntime
---@param activeVars table<string, boolean>?
local function ResolveVariableUse(active, activeVars)
	local spec, use = active.spec, active.use
	local variables, secondary = spec.variables, spec.secondaryVariables
	use.activeVars = activeVars
	use.value = BarText:IsAnyInUse(activeVars, { variables.value, "$resource" })
	use.max = BarText:IsAnyInUse(activeVars, { variables.max, "$resourceMax" })
	use.percent = variables.percent ~= nil and BarText:IsAnyInUse(activeVars, { variables.percent, "$resourcePercent" })
	use.resource = use.value or use.max or use.percent
	use.casting = variables.casting ~= nil and BarText:IsAnyInUse(activeVars, { variables.casting })
	use.secondary = secondary ~= nil and (BarText:IsAnyInUse(activeVars, secondary.values) or BarText:IsAnyInUse(activeVars, secondary.maxes))
	use.stealth = spec.stealth == true and BarText:IsAnyInUse(activeVars, { "$inStealth" })
	wipe(use.buffs)
	wipe(use.timers)
	for _, entry in ipairs(active.buffVariables) do
		local isShown = BarText:IsAnyInUse(activeVars, { entry.variable })
		if isShown then
			use.buffs[#use.buffs + 1] = entry
		end
		if isShown or (use.secondary and entry.buff == active.secondaryBuff) then
			use.timers[#use.timers + 1] = entry.buff
		end
	end
	wipe(use.powers)
	for _, bar in ipairs(active.powerBars) do
		if bar.variables ~= nil and (BarText:IsAnyInUse(activeVars, { bar.variables.value, bar.variables.max, bar.variables.percent })
			or (bar.aliasesResource and BarText:IsAnyInUse(activeVars, { "$resource", "$resourceMax" }))) then
			use.powers[#use.powers + 1] = bar
		end
	end
end

---Installs the runtime for one class and registers it with the bootstrap. Call only from the module of
---the player's class (the class file returns early otherwise).
---@param className string
---@return TRB.Templates.ClassRuntime
function TRB.Templates.Runtime:Install(className)
	local classDef = TRB.Templates.ClassDefinitions[className]
	assert(classDef ~= nil, "TwintopInsanityBar: runtime install for undefined class '" .. tostring(className) .. "'")
	TRB.Functions.Class = TRB.Functions.Class or {}

	---@class TRB.Templates.ClassRuntime
	local runtime = { classDef = classDef, specCache = {}, specs = {}, talents = nil, FillSpellData = {} }
	local specCache = runtime.specCache
	---@type table<integer, TRB.Templates.SpecRuntime>
	local specsById = {}
	for _, spec in ipairs(classDef.specOrder) do
		local specRuntime = NewSpecRuntime(runtime, spec)
		runtime.specs[spec.entry.specName] = specRuntime
		specsById[spec.entry.specId] = specRuntime
		specCache[spec.entry.compositeKey] = specRuntime.cache
	end
	TRB.Data.specCache = specCache
	-- Whether the resource's maximum can't be compared; read again with the character.
	local isMaxSecret = false

	Global_TwintopResourceBar = {}

	---The active specialization's runtime, or nil while the character has no spec yet.
	---@return TRB.Templates.SpecRuntime?
	local function Active()
		return specsById[TRB.Data.character.specId]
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
				items = {},
			}
			cache.spellsData.spells = spec.spellsClass:New()
			if spec.secondary ~= nil and spec.secondary.powerType ~= nil then
				-- The options can draw bar text before the first power read, while the specialization is turned off.
				cache.snapshotData.attributes.resource2, cache.snapshotData.attributes.resource2Modified = 0, 0
			end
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
			local specRuntime = runtime.specs[spec.entry.specName]
			if specRuntime.InitializeCache ~= nil then
				specRuntime.InitializeCache(cache, cache.spellsData.spells)
			end
			ResolveTrackedBuffs(specRuntime)
			ResolvePaintedBars(specRuntime)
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
	---@param active TRB.Templates.SpecRuntime
	---@param snapshotData TRB.Classes.SnapshotData
	---@return integer
	local function GetSecondaryCount(active, snapshotData)
		if active.GetSecondaryCount ~= nil then
			return active.GetSecondaryCount(snapshotData)
		end
		local buff = active.secondaryBuff
		if buff == nil then
			return snapshotData.attributes.resource2 or 0
		end
		return buff.isActive and buff.applications or 0
	end

	---The secondary bar's maximum, which its buff or a power the client doesn't report leaves to its declaration.
	---@param active TRB.Templates.SpecRuntime
	---@param secondary TRB.Templates.ArchetypeSecondary
	---@return integer
	local function GetSecondaryMax(active, secondary)
		if active.GetSecondaryMax ~= nil then
			return active.GetSecondaryMax(active.cache.spellsData.spells)
		end
		local max = secondary.powerType ~= nil and UnitPowerMax("player", secondary.powerType) or 0
		return max > 0 and max or secondary.maxNodes
	end

	---How many nodes the secondary bar shows now.
	---@param active TRB.Templates.SpecRuntime
	---@param secondary TRB.Templates.ArchetypeSecondary
	---@param settings table
	---@return integer
	local function GetSecondaryNodeCount(active, secondary, settings)
		return active.GetBarNodeCount ~= nil and active.GetBarNodeCount("secondary", settings) or TRB.Data.character.maxResource2 or secondary.maxNodes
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
	---@param active TRB.Templates.SpecRuntime
	local function RefreshSecondaryGate(active)
		local hidden = Bar:IsBarTalentGatedHidden("secondary")
		if hidden == secondaryGateHidden then
			return
		end
		secondaryGateHidden = hidden
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
		local sharedSettings = active.cache.settings
		if barGroups ~= nil and sharedSettings ~= nil then
			Bar:ApplyBarGroupsLayout(sharedSettings, barGroups)
		end
		BarVisibility:MarkDirty()
	end

	-- Whether each bar that needs a talent was left out of the current layout, by bar key.
	local barGatesHidden = {}

	---Records which of a specialization's bars their talents leave out.
	---@param active TRB.Templates.SpecRuntime
	---@return boolean isChanged # Whether any of them came or went
	local function ReadBarGates(active)
		local isChanged = false
		for _, bar in ipairs(active.spec.bars) do
			if bar.talent ~= nil then
				local hidden = Bar:IsBarTalentGatedHidden(bar.key)
				if barGatesHidden[bar.key] ~= hidden then
					barGatesHidden[bar.key] = hidden
					isChanged = true
				end
			end
		end
		return isChanged
	end

	---Builds the secondary bar's nodes.
	---@param active TRB.Templates.SpecRuntime
	---@param settings table
	---@param group TRB.Classes.BarGroup
	---@param nodeCount integer
	local function BuildSecondary(active, settings, group, nodeCount)
		if active.BuildSecondary ~= nil then
			active.BuildSecondary(settings, group)
		elseif nodeCount > 0 then
			group:RebuildNodes(nodeCount, settings)
		else
			group:Hide()
		end
	end

	local function ConstructResourceBar(settings)
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
		if not TRB.Data.specSupported then
			return
		end
		local active = Active()
		if active == nil then
			return
		end
		local secondary = active.spec.secondary
		if active.OnBarsBuilding ~= nil then
			active.OnBarsBuilding(settings)
		end
		local nodeCount = secondary ~= nil and GetSecondaryNodeCount(active, secondary, settings) or 0
		if barGroups and barGroups.secondary and nodeCount > barGroups.secondary.maxNodes then
			-- A new group only has its declared nodes, and a specialization that comes back can already have a higher maximum.
			barGroups.secondary:SetMaxNodes(nodeCount)
		end

		if barGroups and barGroups.primary then
			local primaryNode = barGroups.primary:GetNode(1)
			if primaryNode then
				primaryNode:ClearThresholds()
				for _ = 1, Threshold:GetPrimaryLineCount() or 0 do
					local thresholdFrame = CreateFrame("Frame", nil, primaryNode:GetFrame())
					Threshold:ResetThresholdLine(thresholdFrame, settings, true)
					primaryNode:RegisterThreshold(thresholdFrame)
				end
			end
			Bar:ConstructBarGroups(settings, barGroups)
			-- A power bar's lines are made again, in the current settings, as they are first drawn.
			for _, bar in ipairs(active.powerBars) do
				local group = barGroups[bar.key]
				local node = group ~= nil and group:GetNode(1) or nil
				if node ~= nil then
					node:ClearThresholds()
				end
			end
		end

		if barGroups and barGroups.secondary then
			BuildSecondary(active, settings, barGroups.secondary, nodeCount)
		end
		secondaryGateHidden = Bar:IsBarTalentGatedHidden("secondary")
		ReadBarGates(active)
		if barGroups and active.OnBarsBuilt ~= nil then
			active.OnBarsBuilt(settings, barGroups)
		end

		TRB.Functions.Class:CheckCharacter()
		-- Make sure bar visibility and bar text are updated immediately.
		TRB.Functions.Class:TriggerResourceBarUpdates()
	end
	runtime.ConstructResourceBar = ConstructResourceBar

	function runtime.RebuildSecondary()
		local active, group = Active(), TRB.Frames.barGroups.secondary
		if active ~= nil and group ~= nil then
			local settings = active.cache.settings
			BuildSecondary(active, settings, group, GetSecondaryNodeCount(active, active.spec.secondary, settings))
		end
	end

	function runtime.LayOutBars()
		local active = Active()
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
		local settings = active ~= nil and active.cache.settings or nil
		if barGroups ~= nil and settings ~= nil then
			Bar:ApplyBarGroupsLayout(settings, barGroups)
			Bar:ApplyBarGroupsAppearance(settings, barGroups)
		end
		BarVisibility:MarkDirty()
	end

	---Whether the power a bar shows is at or above its overcap threshold, where it can be compared.
	---@param bar TRB.Templates.PowerBar
	---@param specSettings table # The raw settings: the spec cache's composed copy carries no overcap threshold
	---@return boolean
	local function IsOvercapped(bar, specSettings)
		local current, max, overcap
		if bar.token == nil then
			current, max, overcap = TRB.Data.snapshotData.attributes.resource, TRB.Data.character.maxResourceUnmodified, specSettings.overcap
		else
			local power = Character:GetAdditionalPowerValues(bar.token)
			current, max, overcap = power.current, power.max, specSettings.bars[bar.key].overcap
		end
		return max ~= nil and max > 0 and current >= Color:GetOvercapThreshold(overcap, max)
	end

	---Whether a bar's overcap colors, and its text's, rest right now.
	---@param active TRB.Templates.SpecRuntime
	---@param bar TRB.Templates.PowerBar
	---@param isStealthed boolean
	---@return boolean
	local function IsOvercapPaused(active, bar, isStealthed)
		return (bar.pausesInStealth and isStealthed) or (active.IsOvercapPaused ~= nil and active.IsOvercapPaused(bar.key) == true)
	end

	---Whether the character has the ability a threshold line is for.
	---@param spell TRB.Classes.SpellThreshold
	---@return boolean?
	local function HasThresholdAbility(spell)
		if TRB.Flavor.thresholdsRequireKnown then
			return spell:IsKnown() and (not spell.isTalent or runtime.talents:IsTalentActive(spell))
		end
		local talent = runtime.talents.talents[spell.id]
		return spell.baseline or (talent ~= nil and talent:IsActive())
	end

	---Whether any enabled threshold ability of a power bar can be cast right now, for its over-threshold text color. An
	---ability whose line is on a bar that shows no power counts for the resource bar.
	---@param active TRB.Templates.SpecRuntime
	---@param bar TRB.Templates.PowerBar
	---@param settings table
	---@return boolean
	local function AnyThresholdUsable(active, bar, settings)
		local dictionary, isResourceBar = settings.thresholds.thresholdDictionary, bar.token == nil
		for _, spell in ipairs(TRB.Data.cache.thresholdSpells--[=[@as TRB.Classes.SpellThreshold[]]=]) do
			local dictEntry, barKey = dictionary[spell.settingKey], spell.barTarget
			if dictEntry ~= nil and dictEntry.enabled == true and (barKey == bar.key or (isResourceBar and not active.powerBarKeys[barKey]))
				and HasThresholdAbility(spell) and spell:IsUsable() then
				return true
			end
		end
		return false
	end

	---Whether a bar's text takes its over-threshold color in combat.
	---@param active TRB.Templates.SpecRuntime
	---@param bar TRB.Templates.PowerBar
	---@param settings table
	---@return boolean?
	local function IsOverThreshold(active, bar, settings)
		if bar.token == nil and active.IsOverThreshold ~= nil then
			return active.IsOverThreshold(settings)
		end
		return AnyThresholdUsable(active, bar, settings)
	end

	---Reads whether a bar's threshold abilities can be used, if its text shows it, which marks the text when that changed.
	---@param active TRB.Templates.SpecRuntime
	---@param bar TRB.Templates.PowerBar
	local function ReadThresholdUsability(active, bar)
		local settings = active.cache.settings
		local overThreshold = bar.overcap ~= nil and settings.colors.text[bar.overcap.overThresholdText] or nil
		if overThreshold ~= nil and overThreshold.enabled then
			IsOverThreshold(active, bar, settings)
		end
	end

	---What the text of a bar's power paints with, for Color:WrapText: its own color, or in combat the over-threshold color
	---while one of the bar's abilities can be used, and on the live value the overcap color over either.
	---@param active TRB.Templates.SpecRuntime
	---@param bar TRB.Templates.PowerBar
	---@param settings table
	---@return string|colorRGBA color
	---@return string|colorRGBA liveColor # the live value's
	---@return boolean isCurve # whether liveColor follows a curve, so there's no telling if it changed
	local function GetPowerTextColors(active, bar, settings)
		local textColors, key = settings.colors.text, bar.textColor
		if textColors[key] == nil then
			key = "current"
		end
		local color = Color:GetResolvedTextColor(key, textColors[key].color)
		local overcap, character = bar.overcap, TRB.Data.character
		if overcap == nil or not character.inCombat then
			return color, color, false
		end

		local overThreshold, overcapped = textColors[overcap.overThresholdText], textColors[overcap.overcapText]
		if overThreshold ~= nil and overThreshold.enabled and IsOverThreshold(active, bar, settings) then
			color = Color:GetResolvedTextColor(overcap.overThresholdText, overThreshold.color, key)
		end
		if overcapped == nil or not overcapped.enabled or IsOvercapPaused(active, bar, character.isStealthed == true) then
			return color, color, false
		end

		-- The raw settings: the spec cache's composed copy carries no overcap threshold.
		local specSettings = TRB.Data.settings[className][active.spec.entry.specName]
		if not secretValues then
			return color, IsOvercapped(bar, specSettings) and Color:GetResolvedTextColor(overcap.overcapText, overcapped.color) or color, false
		end
		local curve = nil
		if bar.token == nil then
			curve = Color:BuildOvercapTextCurve(specSettings, color, overcap.overcapText, overcapped.color)
		else
			local max = Character:GetAdditionalPowerValues(bar.token).max
			-- Without a maximum to read there's no threshold to step at.
			if not issecretvalue(max) and max ~= nil and max > 0 then
				curve = Color:BuildResourceThresholdCurve(nil, color, Color:GetResolvedTextColor(overcap.overcapText, overcapped.color), specSettings.bars[bar.key].overcap, max)
			end
		end
		if curve == nil then
			return color, color, false
		end
		return color, UnitPowerPercent("player", bar.powerType, true, curve), true
	end

	---$casting's text: abbreviated like the resource, or in whole points the way its archetype drops decimals.
	---@param archetype TRB.Templates.Archetype
	---@param settings table
	---@param amount number
	---@return string|number
	local function FormatCasting(archetype, settings, amount)
		if archetype.points == nil then
			return TRB.Functions.String:ConvertToAbbreviatedNumber(amount)
		elseif archetype.points == "round" then
			return string.format("%.0f", amount)
		end
		-- No more decimals than the resource itself has.
		local decimals = math.min(settings.precision.resource, math.log10(TRB.Data.resourceFactor or 1))
		return TRB.Functions.Number:RoundTo(amount, decimals, "floor")
	end

	---Refreshes the resource's value, maximum, and percent, each with its $resource alias.
	---@param active TRB.Templates.SpecRuntime
	---@param use TRB.Templates.VariableUse
	---@param lookup table
	---@param lookupLogic table
	---@param prevState table
	local function RefreshResourceLookupData(active, use, lookup, lookupLogic, prevState)
		local archetype, variables = active.spec.archetype, active.spec.variables
		local character, snapshotData = TRB.Data.character, TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		local color, liveColor, isCurve = GetPowerTextColors(active, active.resourceBar, active.cache.settings)

		if use.value then
			local variable = variables.value
			local resource = snapshotData.attributes.resourceModified
			lookupLogic["$resource"], lookupLogic[variable] = resource, resource
			local resourceFormatted
			if archetype.points ~= nil then
				resourceFormatted = snapshotData.formatted.resource or ""
			else
				resourceFormatted = snapshotData.formatted.resourceAbbrev or ""
			end
			if lookupChanged(prevState, variable, resourceFormatted, liveColor, isCurve) then
				local formatted = Color:WrapText(liveColor, resourceFormatted)
				lookup["$resource"], lookup[variable] = formatted, formatted
			end
		end

		if use.max then
			local max = character.maxResourceUnmodified
			lookupLogic["$resourceMax"], lookupLogic[variables.max] = max, max
			if archetype.points ~= nil then
				lookup["$resourceMax"], lookup[variables.max] = max, max
			elseif lookupChanged(prevState, variables.max, max, color) then
				local formatted = Color:WrapText(color, TRB.Functions.String:ConvertToAbbreviatedNumber(max))
				lookup["$resourceMax"], lookup[variables.max] = formatted, formatted
			end
		end

		if use.percent then
			local percent = UnitPowerPercent("player", archetype.powerType, false, active.percentLogicCurve)
			lookupLogic["$resourcePercent"], lookupLogic[variables.percent] = percent, percent
			local percentFormatted = snapshotData.formatted.resourcePercent or ""
			if lookupChanged(prevState, variables.percent, percentFormatted, liveColor, isCurve) then
				local formatted = Color:WrapText(liveColor, percentFormatted)
				lookup["$resourcePercent"], lookup[variables.percent] = formatted, formatted
			end
		end
	end

	---Refreshes $casting, what the cast under way costs or generates.
	---@param active TRB.Templates.SpecRuntime
	---@param lookup table
	---@param lookupLogic table
	---@param prevState table
	local function RefreshCastingLookupData(active, lookup, lookupLogic, prevState)
		local archetype, settings = active.spec.archetype, active.cache.settings
		local textColors = settings.colors.text
		local casting = TRB.Data.snapshotData.casting.resourceFinal
		lookupLogic["$casting"] = casting
		local castingColor
		if archetype.points ~= nil and casting < 0 and textColors.spending ~= nil then
			-- With no Spending color of the spec's own, Use Global text colors supplies one, and Color Indicators target Casting.
			local ownSettings = TRB.Data.settings[className][active.spec.entry.specName]
			castingColor = Color:GetResolvedTextColor("spending", textColors.spending.color, ownSettings.colors.text.spending == nil and "casting" or nil)
		else
			castingColor = Color:GetResolvedTextColor("casting", textColors.casting.color)
		end
		if lookupChanged(prevState, "$casting", casting, castingColor) then
			lookup["$casting"] = Color:WrapText(castingColor, FormatCasting(archetype, settings, casting))
		end
	end

	---Refreshes the secondary bar's variables: how many of its nodes are filled, and how many it has.
	---@param active TRB.Templates.SpecRuntime
	---@param lookup table
	---@param lookupLogic table
	---@param prevState table
	local function RefreshSecondaryLookupData(active, lookup, lookupLogic, prevState)
		local variables = active.spec.secondaryVariables --[[@as TRB.Templates.SecondaryVariables]]
		local values, maxes = variables.values, variables.maxes
		local count = GetSecondaryCount(active, TRB.Data.snapshotData)
		local max = TRB.Data.character.maxResource2 or active.spec.secondary.maxNodes
		if lookupChanged(prevState, values[1], count) then
			-- The count can be secret, which format takes.
			local text = string.format("%s", count)
			for i = 1, #values do
				lookupLogic[values[i]], lookup[values[i]] = count, text
			end
		end
		if lookupChanged(prevState, maxes[1], max) then
			local text = tostring(max)
			for i = 1, #maxes do
				lookupLogic[maxes[i]], lookup[maxes[i]] = max, text
			end
		end
	end

	---Refreshes the value, maximum, and percent of a power that another bar shows.
	---@param active TRB.Templates.SpecRuntime
	---@param bar TRB.Templates.PowerBar
	---@param lookup table
	---@param lookupLogic table
	---@param prevState table
	local function RefreshPowerLookupData(active, bar, lookup, lookupLogic, prevState)
		local settings, variables = active.cache.settings, bar.variables --[[@as TRB.Templates.ResourceVariables]]
		local value, max, percent = variables.value, variables.max, variables.percent
		local color, liveColor, isCurve = GetPowerTextColors(active, bar, settings)
		local power = Character:GetAdditionalPowerValues(bar.token --[[@as string]], settings.precision[bar.precisionKey] or 1)
		lookupLogic[value], lookupLogic[max] = power.current, power.max
		if lookupChanged(prevState, value, power.currentFormatted, liveColor, isCurve) then
			lookup[value] = Color:WrapText(liveColor, power.currentFormatted)
		end
		if lookupChanged(prevState, max, power.maxFormatted, color) then
			lookup[max] = Color:WrapText(color, power.maxFormatted)
		end
		if percent ~= nil then
			lookupLogic[percent] = power.percent
			if lookupChanged(prevState, percent, power.percentFormatted, liveColor, isCurve) then
				lookup[percent] = Color:WrapText(liveColor, power.percentFormatted)
			end
		end
	end

	---Refreshes a variable with a buff's time left or stacks as the Cooldown Manager reads them.
	---@param entry TRB.Templates.BuffVariable
	---@param lookup table
	---@param lookupLogic table
	---@param prevState table
	local function RefreshTrackedVariable(entry, lookup, lookupLogic, prevState)
		local variable, buff = entry.variable, entry.buff
		if not entry.isStacks then
			BarText:RefreshTrackedTime(variable, buff, true, lookup, lookupLogic, prevState)
			return
		end
		local stacks = buff.customProperties.stacks
		local text = BarText:TrackedStacksText(buff.isActive, stacks)
		-- Secret in combat, so logic only learns whether there is a value.
		lookupLogic[variable] = buff.isActive and stacks ~= nil
		if lookupChanged(prevState, variable, text) then
			lookup[variable] = text
		end
	end

	---Refreshes the variables that follow a buff.
	---@param variables TRB.Templates.BuffVariable[]
	---@param lookup table
	---@param lookupLogic table
	---@param prevState table
	local function RefreshBuffLookupData(variables, lookup, lookupLogic, prevState)
		local currentTime = GetTime()
		for i = 1, #variables do
			local entry = variables[i]
			local variable, buff = entry.variable, entry.buff
			if entry.isTracked then
				RefreshTrackedVariable(entry, lookup, lookupLogic, prevState)
			elseif entry.isStacks then
				local stacks = buff.isActive and buff.applications or 0
				lookupLogic[variable] = stacks
				if lookupChanged(prevState, variable, stacks) then
					lookup[variable] = string.format("%.0f", stacks)
				end
			else
				local remaining = buff:GetRemainingTime(currentTime)
				lookupLogic[variable] = remaining
				if lookupChanged(prevState, variable, remaining) then
					lookup[variable] = BarText:TimerPrecision(remaining)
				end
			end
		end
	end

	---Refreshes lookup/lookupLogic for the variables the active spec declares, then the class module's own.
	---@param isDirty boolean? # false when only time has passed since the last refresh
	local function RefreshLookupData(isDirty)
		local active = Active()
		if active == nil then
			return
		end
		local data, use = TRB.Data, active.use
		local prevState, lookup, lookupLogic, activeVars = data.prevLookupState, data.lookup, data.lookupLogic, data.activeVariables
		-- Core makes a new set whenever the bar text in use changes.
		if use.activeVars ~= activeVars then
			ResolveVariableUse(active, activeVars)
			isDirty = true
		end

		-- Powers, casts, and stealth change with an event, which marks the lookup dirty; a buff or a class's own count may not.
		if isDirty ~= false then
			if use.resource then
				RefreshResourceLookupData(active, use, lookup, lookupLogic, prevState)
			end
			if use.casting then
				RefreshCastingLookupData(active, lookup, lookupLogic, prevState)
			end
			for i = 1, #use.powers do
				RefreshPowerLookupData(active, use.powers[i], lookup, lookupLogic, prevState)
			end
			if use.stealth then
				lookup["$inStealth"] = ""
				lookupLogic["$inStealth"] = TRB.Data.character.isStealthed == true
			end
		elseif data.character.inCombat then
			-- What can be used may change without an event, and only a line on screen reads it by itself.
			if use.resource then
				ReadThresholdUsability(active, active.resourceBar)
			end
			for i = 1, #use.powers do
				ReadThresholdUsability(active, use.powers[i])
			end
		end
		if use.secondary and (isDirty ~= false or active.secondaryBuff ~= nil or active.GetSecondaryCount ~= nil) then
			RefreshSecondaryLookupData(active, lookup, lookupLogic, prevState)
		end
		if use.buffs[1] ~= nil then
			RefreshBuffLookupData(use.buffs, lookup, lookupLogic, prevState)
		end

		if active.RefreshClassLookupData ~= nil then
			active.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
		end
	end

	-- Reused for every secondary node drawn, so an update allocates nothing.
	local nodeColors = {}

	local thresholdState = TRB.Classes.ThresholdState:New()
	local thresholdData = TRB.Classes.ThresholdData:New()

	---Refills a color target with its bar's own colors.
	---@param target table
	---@param fill table? # nil for a bar whose nodes have colors of their own
	---@param colors table # with the bar's border and background
	local function SeedColors(target, fill, colors)
		wipe(target)
		target.bar = fill
		target.border = colors.border.color
		target.background = colors.background.color
	end

	---The saved colors of the secondary bar.
	---@param active TRB.Templates.SpecRuntime
	---@param specSettings table
	---@return table
	local function GetSecondaryColors(active, specSettings)
		if active.secondaryColorsKey ~= nil then
			return specSettings.colors.bars[active.secondaryColorsKey]
		end
		return specSettings.colors.comboPoints
	end

	---Works out which built-in indicators are on and the colors every indicator leaves the spec's bars with.
	---@param active TRB.Templates.SpecRuntime
	---@param pass TRB.Templates.BarPass
	local function UpdateIndicators(active, pass)
		local specSettings, conditions = pass.specSettings, pass.conditions
		conditions.borderStealth = pass.isStealthed
		local overcapBars = active.overcapBars
		for i = 1, #overcapBars do
			local bar = overcapBars[i]
			-- Overcap's combat gate is its Only In Combat modifier.
			conditions[bar.overcap.indicator] = not IsOvercapPaused(active, bar, pass.isStealthed) and (secretValues or IsOvercapped(bar, specSettings))
		end
		local indicators = active.indicators
		for i = 1, #indicators do
			local indicator = indicators[i]
			local buff = indicator.buff
			local isMet = buff.isActive
			if isMet then
				if indicator.stacks ~= nil then
					isMet = buff.applications >= indicator.stacks
				elseif indicator.endOf ~= nil then
					local endOfSettings = specSettings.endOf[indicator.endOf]
					isMet = endOfSettings.enabled ~= false and buff:GetRemainingTime(pass.currentTime) <= Character:GetEndOfWindow(endOfSettings)
				end
			end
			conditions[indicator.key] = isMet
		end
		local unavailable = nil
		if active.gates ~= nil then
			unavailable = Color:GetUnavailableIndicators(pass.gateState, active.gates, pass.spells, runtime.talents)
		end
		if active.UpdateClassConditions ~= nil then
			active.UpdateClassConditions(pass)
		end

		local colors, claimed = pass.colors, pass.claimed
		if not Color:IsIndicatorPassCurrent(specSettings.colors.shared, conditions, colors, claimed, unavailable) then
			local ownColors = specSettings.colors
			SeedColors(colors[active.primaryTarget], ownColors.bar.base, ownColors.bar)
			if active.spec.secondary ~= nil then
				local secondaryColors = GetSecondaryColors(active, specSettings)
				SeedColors(colors[active.secondaryTarget], secondaryColors.base, secondaryColors)
			end
			for _, bar in ipairs(active.coloredBars) do
				SeedColors(colors[bar.target], ownColors.bars[bar.key].bar, ownColors.bars[bar.key])
			end
			if active.SeedClassColors ~= nil then
				active.SeedClassColors(pass)
			end
			for _, claims in pairs(claimed) do
				wipe(claims)
			end
			Color:ResolveIndicatorPass(ownColors.shared, colors, claimed)
		end
	end

	---Reads what the rules of every bar's threshold lines go by, for the bars drawn after it.
	---@param active TRB.Templates.SpecRuntime
	---@param pass TRB.Templates.BarPass
	local function RefreshThresholdRules(active, pass)
		thresholdState:Refresh(pass.settings)
		thresholdState.stance = active.stance
		thresholdState.stealthViaBuff = pass.stealthViaBuff
		if active.RefreshThresholdState ~= nil then
			active.RefreshThresholdState(thresholdState, pass)
		end
		thresholdData:Refresh(runtime.talents)
	end

	---Whether a bar has threshold lines, or still lists some that a talent change took away, for the next update to hide.
	---@param key string
	---@param node TRB.Classes.BarNode
	---@return boolean
	local function HasLines(key, node)
		return TRB.Data.cache.thresholdLineCounts[key] ~= nil or node.spellLines ~= nil
	end

	---Draws the resource bar: its value, colors, cast overlay, and threshold lines.
	---@param active TRB.Templates.SpecRuntime
	---@param pass TRB.Templates.BarPass
	---@param node TRB.Classes.BarNode
	local function UpdatePrimaryBar(active, pass, node)
		local archetype, target = active.spec.archetype, active.primaryTarget
		local settings, colors = pass.settings, pass.colors[target]
		-- The bar's range is raw units (maxResource); threshold costs are in displayed units.
		Bar:SetBarNodePrimaryValue(settings, "resource", node, pass.snapshotData.attributes.resource)
		if active.ColorResourceBar ~= nil then
			active.ColorResourceBar(pass, node, colors)
		elseif archetype.overcap ~= nil then
			Color:ApplyNodeGradientColors(node, target, colors, Color:GetResolvedGradients(target), archetype.powerType, pass.specSettings.overcap)
		else
			Bar:PaintNode(node, target, colors.bar, colors.border, colors.background)
		end
		Bar:UpdateCastingResourceOverlay(node, pass.snapshotData, settings)

		-- A secret maximum leaves nothing to place the lines against.
		if not isMaxSecret and HasLines("primary", node) then
			local thresholdMax, maxSettings = TRB.Data.character.maxResourceUnmodified, settings.maxResource
			if maxSettings ~= nil and maxSettings.enabled == true and maxSettings.value > 0 then
				thresholdMax = math.min(maxSettings.value, thresholdMax)
			end
			local thresholdBar = active.resourceBar.thresholdBar
			thresholdBar:Set(node, thresholdMax)
			Threshold:UpdateSpellThresholds(thresholdBar, thresholdState, thresholdData, active.spec.spellsClass.thresholdSnowflakes)
		end

		local isFlashing = active.IsFlashing
		if isFlashing ~= nil then
			local barColors = pass.specSettings.colors.bar
			if barColors.flashEnabled and isFlashing(pass) then
				Bar:PulsePrimaryBar(pass.barGroups, barColors)
			else
				Bar:ClearPrimaryPulse(pass.barGroups)
			end
		end
	end

	---Draws the secondary bar's nodes, some filled in colors of their own by their place unless an indicator claims the fill.
	---@param active TRB.Templates.SpecRuntime
	---@param pass TRB.Templates.BarPass
	---@param current integer # filled nodes
	local function UpdateSecondaryBar(active, pass, current)
		local group, target = pass.barGroups.secondary, active.secondaryTarget
		local secondary = active.spec.secondary --[[@as TRB.Templates.ArchetypeSecondary]]
		local max = TRB.Data.character.maxResource2 or secondary.maxNodes
		local chargedColor = secondary.chargedColor
		local charged = chargedColor ~= nil and TRB.Functions.Castbar:GetChargedPoints() or nil
		if Bar:IsGroupHeld(group, max, current, charged) then
			return
		end
		local specSettings = pass.specSettings
		local ownColors = GetSecondaryColors(active, specSettings)
		-- An element an indicator owns keeps the indicator's color over the per-point colors.
		local colors, claimed = pass.colors[target], pass.claimed[target]
		local gradientTargets = Color:GetResolvedGradients(target)
		local fillClaimed = claimed.bar or (gradientTargets ~= nil and gradientTargets.bar)
		local borderClaimed = claimed.border or (gradientTargets ~= nil and gradientTargets.border)
		local backgroundClaimed = claimed.background or (gradientTargets ~= nil and gradientTargets.background)
		local sameColor
		if secondary.sameColorInColors then
			sameColor = ownColors.sameColor
		else
			sameColor = specSettings.comboPoints.sameColor
		end
		for x = 1, max do
			local node = group:GetNode(x)
			if node then
				nodeColors.bar = colors.bar
				nodeColors.border = colors.border
				nodeColors.background = colors.background
				if current >= x then
					Bar:SetBarNodeValue(pass.settings, nodeKeys.comboPoint[x], node, 1, 1)
					if not fillClaimed then
						-- One color for all goes by the count, else each node by its own place.
						local place = sameColor and current or x
						if active.GetNodeFill ~= nil then
							nodeColors.bar = active.GetNodeFill(ownColors, place, max) or colors.bar
						elseif place == max then
							nodeColors.bar = ownColors.final
						elseif place == max - 1 then
							nodeColors.bar = ownColors.penultimate
						end
					end
				else
					Bar:SetBarNodeValue(pass.settings, nodeKeys.comboPoint[x], node, 0, 1)
				end
				if chargedColor ~= nil and charged ~= nil then
					for _, chargedIndex in ipairs(charged) do
						if chargedIndex == x then
							local chargedColors = ownColors[chargedColor]
							if not fillClaimed then
								nodeColors.bar = chargedColors
							end
							if not borderClaimed then
								nodeColors.border = chargedColors.color
							end
							if not backgroundClaimed then
								-- The charged color's hue at the background's own opacity.
								nodeColors.background = string.sub(colors.background, 1, 2) .. string.sub(chargedColors.color, 3)
							end
							break
						end
					end
				end
				Color:ApplyNodeGradientColors(node, target, nodeColors, gradientTargets, active.spec.archetype.powerType, specSettings.overcap)
			end
		end
		Bar:HoldGroup(group, max, current, charged)
	end

	---Colors a power bar. While its own Overcap gradients are met they step at its own power; any others on it step at the
	---spec's resource, like everything in the shared resolver.
	---@param active TRB.Templates.SpecRuntime
	---@param bar TRB.Templates.PowerBar
	---@param pass TRB.Templates.BarPass
	---@param node TRB.Classes.BarNode
	---@param isPaused boolean # whether its overcap colors rest
	---@param max number? # its maximum; nil when that is secret
	---@return boolean followsOwnPower # its colors step at its own power alone
	local function ColorPowerBar(active, bar, pass, node, isPaused, max)
		local target, specSettings = bar.target, pass.specSettings
		if target == nil then
			return true
		end
		local colors, own = pass.colors[target], bar.ownGradients
		if not secretValues or max == nil or bar.overcap == nil or isPaused
			or next(Color:ResolveGradientTargets(specSettings.colors.shared, bar.ownConditions, target, own)) == nil then
			Color:ApplyNodeGradientColors(node, target, colors, Color:GetResolvedGradients(target), active.spec.archetype.powerType, specSettings.overcap)
			return false
		end
		local overcap = specSettings.bars[bar.key].overcap
		Color:ApplyNodeGradientColors(node, target, colors, own, bar.powerType, overcap, max)
		if own.endCap ~= nil and node.endCapConfig ~= nil then
			local curve = Color:BuildResourceThresholdCurve(nil, node.endCapConfig.color, own.endCap.color, overcap, max)
			if curve ~= nil then
				node:ApplyEndCapIndicator(nil, UnitPowerPercent("player", bar.powerType, true, curve))
			end
		end
		return true
	end

	---Draws the value and colors of a bar that shows a power besides the spec's own, and scales its threshold lines.
	---@param active TRB.Templates.SpecRuntime
	---@param bar TRB.Templates.PowerBar
	---@param pass TRB.Templates.BarPass
	---@param node TRB.Classes.BarNode
	---@param power TRB.Classes.AdditionalPowerValues
	---@param isPaused boolean # whether its overcap colors rest
	---@return boolean followsOwnPower # its colors step at its own power alone
	local function DrawPowerBar(active, bar, pass, node, power, isPaused)
		local key, max, barMax = bar.key, power.max, power.max
		local isSecret = issecretvalue(max)
		if not isSecret then
			if max == nil or max == 0 then
				max = bar.defaultMax
			end
			barMax = Bar:GetCustomBarMaxValue(pass.specSettings.bars[key], max)
			-- The node has the size, border, and fill direction the bar is drawn with, wherever that is.
			bar.thresholdBar:Set(node, barMax, bar.powerType, node, max)
		end
		-- A secret value goes to the StatusBar as it is, so the range has to be the bar's own maximum.
		if isSecret or node.rangeMax ~= barMax then
			node:SetMinMax(0, barMax)
		end
		Bar:SetBarNodeValue(pass.settings, key, node, power.current, barMax)
		return ColorPowerBar(active, bar, pass, node, isPaused, not isSecret and max or nil)
	end

	---Updates a power bar, whose value and colors stand until its power, its settings, or an indicator changes.
	---@param active TRB.Templates.SpecRuntime
	---@param bar TRB.Templates.PowerBar
	---@param pass TRB.Templates.BarPass
	---@param group TRB.Classes.BarGroup
	local function PaintPowerBar(active, bar, pass, group)
		local node = group:GetNode(1)
		if node == nil then
			return
		end
		local power = Character:GetAdditionalPowerValues(bar.token --[[@as string]])
		-- Combat decides its own Overcap gradients too.
		local version, isPaused, inCombat = power.version, IsOvercapPaused(active, bar, pass.isStealthed), TRB.Data.character.inCombat
		if not Bar:IsGroupHeld(group, 1, version, isPaused, inCombat) then
			local followsOwnPower = DrawPowerBar(active, bar, pass, node, power, isPaused)
			Bar:HoldGroup(group, 1, version, isPaused, inCombat)
			if followsOwnPower then
				-- The version covers its own power, so another power's event doesn't have to end the hold.
				group.hold.power = nil
			end
		end
		-- A secret maximum leaves nothing to place the lines against.
		if HasLines(bar.key, node) and not issecretvalue(power.max) then
			Threshold:UpdateSpellThresholds(bar.thresholdBar, thresholdState, thresholdData, active.spec.spellsClass.thresholdSnowflakes)
		end
	end

	for _, specRuntime in pairs(runtime.specs) do
		for _, bar in ipairs(specRuntime.powerBars) do
			specRuntime.barPainters[bar.key] = function(pass, group)
				PaintPowerBar(specRuntime, bar, pass, group)
			end
		end
	end

	---Whether health or pet values came in, or a totem came or went, since the last update that asked.
	---@param pass TRB.Templates.BarPass
	---@return boolean
	local function HasNewValues(pass)
		local healthVersion, petVersion, totemsVersion = Character.healthValuesVersion, Character.petValuesVersion, TRB.Functions.Totems:GetActiveVersion()
		if pass.healthVersion == healthVersion and pass.petVersion == petVersion and pass.totemsVersion == totemsVersion then
			return false
		end
		pass.healthVersion, pass.petVersion, pass.totemsVersion = healthVersion, petVersion, totemsVersion
		return true
	end

	---@param active TRB.Templates.SpecRuntime
	local function UpdateResourceBar(active)
		local data = TRB.Data
		local snapshotData, character = data.snapshotData --[[@as TRB.Classes.SnapshotData]], data.character
		local barGroups = TRB.Frames.barGroups --[[@as TRB.Classes.BarGroups]]

		-- Always call HideResourceBar first to ensure visibility is correctly determined
		-- even if we return early due to missing data
		Bar:HideResourceBar()

		if not (barGroups and barGroups.primary) then
			return
		end
		local primaryNode = barGroups.primary:GetNode(1)
		if primaryNode == nil or character.maxResource == nil then
			return
		end
		local attributes = snapshotData.attributes
		if attributes == nil or attributes.resource == nil then
			return
		end

		local spec, pass = active.spec, active.pass
		local specSettings, settings = data.settings[className][spec.entry.specName], active.cache.settings
		-- Never Show can come from Use Global, so the settings in use decide.
		local displayBar = settings.displayBar --[[@as table<string, trbBarVisibilitySetting>]]
		pass.currentTime, pass.barGroups = GetTime(), barGroups
		pass.specSettings, pass.settings = specSettings, settings
		if active.UpdateClassSnapshot ~= nil then
			active.UpdateClassSnapshot(pass.currentTime)
		end
		if spec.stealth then
			pass.stealthViaBuff = active.HasStealthBuff ~= nil and active.HasStealthBuff(pass) or false
			pass.isStealthed = pass.stealthViaBuff or character.isStealthed == true
		end
		-- A secondary without nodes, or that its gate hides, draws nothing and feeds no audio cue.
		local secondaryShown = spec.secondary ~= nil and character.maxResource2 ~= 0 and not IsSecondaryGateHidden()
		local secondaryCount = secondaryShown and GetSecondaryCount(active, snapshotData) or 0

		if attributes.isTracking then
			-- Indicators resolve ahead of the primary bar's visibility guard: the health bar and cast bar
			-- have their own visibility, so they still need coloring when the resource bar is set to Never Show.
			UpdateIndicators(active, pass)
			local thresholdSpells = data.cache.thresholdSpells
			if thresholdSpells[1] ~= nil or thresholdData.thresholdSpells ~= thresholdSpells then
				RefreshThresholdRules(active, pass)
			end
			-- A bar that rests stays as it was drawn last while its shapeshift form hides it.
			local standIn, rests = barGroups.standIn, runtime.restsFormHiddenBars
			if standIn == nil and not displayBar.primary.neverShow and not (rests and barGroups.primary.hiddenByForm) then
				UpdatePrimaryBar(active, pass, primaryNode)
			end
			if secondaryShown and barGroups.secondary and not spec.secondary.unavailable and not displayBar.secondary.neverShow
				and not (rests and barGroups.secondary.hiddenByForm) then
				if active.PaintSecondary ~= nil then
					active.PaintSecondary(pass, secondaryCount)
				else
					UpdateSecondaryBar(active, pass, secondaryCount)
				end
			end
			local paintedBars = active.paintedBars
			for i = 1, #paintedBars do
				local bar = paintedBars[i]
				local key = bar.key
				local display, group = displayBar[key], barGroups[key]
				if key == standIn then
					group = barGroups.primary
				end
				if group ~= nil and not group.parked and not (rests and group.hiddenByForm) and display ~= nil and not display.neverShow then
					bar.paint(pass, group)
					if key == standIn then
						-- The resource's own casts show on whichever bar has its place.
						Bar:UpdateCastingResourceOverlay(primaryNode, snapshotData, settings)
					end
				end
			end
		end
		-- Hidden bars only take in new values, so one that comes back doesn't start from an old one.
		if attributes.isTracking or HasNewValues(pass) then
			if not displayBar.health.neverShow then
				Bar:UpdateHealthBar(barGroups, snapshotData, settings)
			end
			if active.hasPet then
				Bar:UpdatePetBars(barGroups, snapshotData, settings)
			end
			Bar:UpdateTotemBars(barGroups, snapshotData, settings)
		end

		-- Threshold line sounds (independent of bar visibility)
		Threshold:UpdateSpellThresholdAudio(settings, snapshotData, active.thresholdAudioTarget)

		if secondaryShown and spec.secondaryCounterId ~= nil then
			AudioCues:UpdateCounter(specSettings, snapshotData, spec.secondaryCounterId,
				active.GetCounterValue ~= nil and active.GetCounterValue(snapshotData) or secondaryCount)
		end
		if active.UpdateClassAudio ~= nil then
			active.UpdateClassAudio(pass)
		end

		-- Any bar that shows can have text on it, also one that draws itself.
		BarText:UpdateResourceBarText(settings, attributes.isTracking)
	end

	local function SwitchSpec()
		TRB.Data.prevLookupState = {}
		TRB.Data.lookupDirty = true
		Bar:QueueRenderTransition("switchSpec", 0.8)
		Character:DisableSpellRangeCheckUpdate()
		TRB.Data.character.specId = TRB.Flavor.GetSpecializationIndex()

		local active = Active()
		if active ~= nil then
			local spec, cache = active.spec, active.cache
			cache.talents:GetTalents()
			runtime.talents = cache.talents
			runtime.FillSpellData[spec.entry.specName]()
			Character:LoadFromSpecializationCache(cache)
			local pass = active.pass
			pass.spells, pass.snapshots, pass.snapshotData = cache.spellsData.spells, cache.snapshotData.snapshots, cache.snapshotData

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
			if active.OnSpecLoaded ~= nil then
				active.OnSpecLoaded(cache.spellsData.spells)
			end

			-- CRITICAL: EventRegistration MUST be called BEFORE ConstructResourceBar.
			TRB.Functions.Class:EventRegistration()

			if TRB.Data.barConstructedForSpec ~= spec.entry.compositeKey then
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

		local active = Active()
		if active == nil then
			return
		end
		local spec = active.spec
		TRB.Data.character.specName = spec.entry.specName
		TRB.Data.character.compositeKey = spec.entry.compositeKey
		TRB.Data.character.maxResource = UnitPowerMax("player", spec.archetype.powerType, true)
		TRB.Data.character.maxResourceUnmodified = UnitPowerMax("player", spec.archetype.powerType, false)
		isMaxSecret = issecretvalue(TRB.Data.character.maxResourceUnmodified)

		local secondary = spec.secondary
		if secondary ~= nil then
			local maxSecondary = GetSecondaryMax(active, secondary)
			if maxSecondary ~= TRB.Data.character.maxResource2 then
				TRB.Data.character.maxResource2 = maxSecondary
				local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
				local group, sharedSettings = barGroups and barGroups.secondary, active.cache.settings
				if group and sharedSettings then
					local nodeCount = GetSecondaryNodeCount(active, secondary, sharedSettings)
					-- A bar without any hides with the nodes it had, since others may match its size.
					if nodeCount > 0 then
						group:SetMaxNodes(nodeCount)
						-- Core lays out as many nodes as the last rebuild drew.
						group.lastRebuildNodeCount = nodeCount
					end
					if nodeCount > 0 and TRB.Data.specSupported then
						group:Show()
					else
						group:Hide()
					end
					runtime.LayOutBars()
				end
			end
			if secondary.buff ~= nil then
				RefreshSecondaryGate(active)
			end
		end

		-- A bar that comes or goes with a talent leaves the others to close up or make room.
		if TRB.Data.barConstructedForSpec == spec.entry.compositeKey and ReadBarGates(active) then
			runtime.LayOutBars()
		end

		if active.CheckClassCharacter ~= nil then
			active.CheckClassCharacter(active.cache.spellsData.spells)
		end
	end

	local eventFrame = nil

	---Listens to the client events a specialization's class module asked for, and to no others.
	---@param active TRB.Templates.SpecRuntime? # nil while the specialization is turned off
	local function ListenToEvents(active)
		if eventFrame ~= nil then
			eventFrame:UnregisterAllEvents()
		end
		if active == nil or active.events == nil then
			return
		end
		if eventFrame == nil then
			eventFrame = CreateFrame("Frame")
			eventFrame:SetScript("OnEvent", function(_, event, ...)
				local current = Active()
				-- 12.2 can keep which spell an event is about a secret, and no class module can use one then.
				if issecretvalue((...)) and not (current ~= nil and current.secretEvents ~= nil and current.secretEvents[event]) then
					-- DIAGNOSTIC (12.2): for /trb chargelog.
					local log = TRB.Data.countedChargeLog
					if log ~= nil then
						local key = event .. " with a secret id"
						log[key] = (log[key] or 0) + 1
					end
					return
				end
				if current ~= nil and current.OnEvent ~= nil then
					current.OnEvent(event, ...)
				end
			end)
		end
		for _, event in ipairs(active.events) do
			eventFrame:RegisterEvent(event)
		end
	end

	-- The specialization that was last found turned off, while it is the one played.
	local turnedOffSpecName = nil

	function TRB.Functions.Class:EventRegistration()
		local active = Active()
		local spec = active ~= nil and active.spec or nil
		local wasTurnedOn = false
		if active ~= nil and spec ~= nil and TRB.Data.settings.core.enabled[className][spec.entry.specName] == true then
			ListenToEvents(active)
			wasTurnedOn = turnedOffSpecName == spec.entry.specName
			turnedOffSpecName = nil
			if wasTurnedOn then
				-- Nothing heard a proc end while the specialization was off.
				TRB.Functions.Class:ResetProcsOnDeath()
			end
			TRB.Data.specSupported = true
			TRB.Data.resource = spec.archetype.powerType
			TRB.Data.resourceFactor = spec.archetype.resourceFactor or 1
			if spec.secondary ~= nil then
				-- "SPELL" leaves a buff secondary's count to its snapshot instead of UnitPower.
				TRB.Data.resource2 = spec.secondary.powerType or "SPELL"
				TRB.Data.resource2Factor = 1
			else
				TRB.Data.resource2 = nil
			end
			TRB.Data.additionalPowerTokens = active.powerTokens
		else
			ListenToEvents(nil)
			turnedOffSpecName = spec ~= nil and spec.entry.specName or nil
			TRB.Data.specSupported = false
			TRB.Data.additionalPowerTokens = nil
		end

		Character:EventRegistration()
		-- Off since login, its bars never got their lines and what the class adds to them.
		if wasTurnedOn and active ~= nil and spec ~= nil and TRB.Data.barConstructedForSpec == spec.entry.compositeKey then
			ConstructResourceBar(active.cache.settings)
		end
	end

	function TRB.Functions.Class:HideResourceBar(force)
		if not BarVisibility:NeedsFullPass(force) then
			return
		end

		---@type TRB.Classes.SnapshotData
		local snapshotData = TRB.Data.snapshotData or TRB.Classes.SnapshotData:New()
		local barGroups = TRB.Frames.barGroups --[[@as TRB.Classes.BarGroups]]
		local active = Active()

		if active ~= nil then
			local sharedSettings = active.cache.settings
			local secondary = active.spec.secondary
			local secondaryNodes = secondary ~= nil and not secondary.unavailable and GetSecondaryNodeCount(active, secondary, sharedSettings) or nil
			local hasSecondary = secondaryNodes ~= nil and secondaryNodes > 0 and not IsSecondaryGateHidden()
			local entries = BarVisibility:BeginEntries()
			local placeKey = barGroups ~= nil and barGroups.standIn or "primary"
			BarVisibility:AddEntry(entries, barGroups and barGroups.primary, sharedSettings and sharedSettings.displayBar[placeKey], true, 1, nil)
			BarVisibility:AddEntry(entries, barGroups and barGroups.secondary, sharedSettings and sharedSettings.displayBar.secondary, hasSecondary, secondaryNodes, nil)
			for _, bar in ipairs(active.spec.bars) do
				local nodeCount = active.GetBarNodeCount ~= nil and active.GetBarNodeCount(bar.key, sharedSettings) or bar.maxNodes
				local group = barGroups and barGroups[bar.key]
				local hasBar = nodeCount > 0 and not bar.unavailable and not (bar.talent ~= nil and Bar:IsBarTalentGatedHidden(bar.key)) and not (group ~= nil and group.parked)
				BarVisibility:AddEntry(entries, group, sharedSettings and sharedSettings.displayBar[bar.key], hasBar, nodeCount, nil)
			end
			BarVisibility:AddEntry(entries, barGroups and barGroups.health, sharedSettings and sharedSettings.displayBar.health, true, 1, nil)
			BarVisibility:AppendPetEntries(entries, barGroups, sharedSettings)
			BarVisibility:AppendTotemEntries(entries, barGroups, sharedSettings)
			if sharedSettings ~= nil then
				local context = BarVisibility:GetGameStateContext(force)
				BarVisibility:ProcessBars(context, entries, snapshotData, sharedSettings)
			else
				BarVisibility:HideAllEntries(entries, snapshotData, nil)
			end
		else
			BarVisibility:HideAllBarGroups(snapshotData)
		end
	end

	-- A cast's cost is read as it starts, and again when pushback moves its end.
	local defaultCastCostEvents = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_DELAYED = true }

	---A resource that casts spend snapshots the cast's cost, for the casting overlay and $casting.
	---@param event trbSpellCastType
	---@param spellId integer?
	---@param ... any # the rest of the event's payload
	function TRB.Functions.Class:SpellCast(event, spellId, ...)
		local active = Active()
		if active == nil then
			return
		end
		if active.spec.archetype.castsSpend and (active.castCostEvents or defaultCastCostEvents)[event] then
			local casting = TRB.Data.snapshotData.casting --[[@as TRB.Classes.SnapshotCasting]]
			casting:SnapshotManaSpell()
			casting.resourceFinal = casting.resourceRaw
		end
		if event == "UNIT_SPELLCAST_SUCCEEDED" and active.OnSpellCastSucceeded ~= nil then
			active.OnSpellCastSucceeded(spellId, ...)
		end
		if active.OnSpellCast ~= nil then
			active.OnSpellCast(event, spellId, ...)
		end
	end

	---Bare checks of bar text variables, as in {$var}[...].
	---@param var string
	---@return boolean
	function TRB.Functions.Class:IsValidVariableForSpec(var)
		local valid = BarText:IsValidVariableBase(var)
		if valid then return valid end
		-- Every condition in the text comes through here on every redraw, so this looks the specialization up itself.
		local active = specsById[TRB.Data.character.specId]
		if active == nil then return false end
		local check = active.validVariables[var]
		if check == true then
			return true
		elseif check then
			return check(var) or false
		elseif active.IsValidClassVariable ~= nil then
			return active.IsValidClassVariable(var) or false
		end
		return false
	end

	---The bar node behind a bar text anchor: the one a bar declares, else the nth ComboPoint is the secondary's nth node.
	---@param active TRB.Templates.SpecRuntime
	---@param anchor string # normalized
	---@return TRB.Templates.AnchorNode?
	local function GetAnchorNode(active, anchor)
		local found = active.anchorNodes[anchor]
		if found == nil then
			local index = tonumber(string.match(anchor, "^ComboPoint(%d+)$"))
			found = index ~= nil and { bar = "secondary", node = index } or false
			active.anchorNodes[anchor] = found
		end
		return found or nil
	end

	---Gets the Frame for the requested bar text anchor, if the frame is currently enabled and visible.
	---@param relativeToFrame string
	---@return Frame?, boolean, boolean
	function TRB.Functions.Class:GetBarTextFrame(relativeToFrame)
		local barGroups = TRB.Frames.barGroups --[[@as TRB.Classes.BarGroups]]
		if not (barGroups and barGroups.primary) then
			return nil, true, false
		end
		local active = Active()
		if active == nil then
			return nil, true, false
		end
		local anchorKey = BarText:NormalizeAnchorKey(relativeToFrame or "")
		if active.GetClassTextFrame ~= nil then
			local frame, isEnabled, isVisible = active.GetClassTextFrame(anchorKey)
			if isEnabled ~= nil then
				return frame, isEnabled, isVisible == true
			end
		end
		local anchor = GetAnchorNode(active, anchorKey)
		local group = anchor ~= nil and Bar:GetDrawnGroup(barGroups, anchor.bar) or nil
		local node = anchor ~= nil and group ~= nil and group:GetNode(anchor.node) or nil
		if group ~= nil and node ~= nil then
			return node:GetFrame(), true, group.isVisible and node.isVisible
		end
		return nil, true, false
	end

	---Whether a buff that the active spec's bar text shows is up. Its stacks count too: no event has to say that they
	---changed or ran out.
	---@return boolean
	function TRB.Functions.Class:HasActiveTimers()
		local data = TRB.Data
		local active = specsById[data.character.specId]
		if active == nil then
			return false
		end
		if active.HasClassTimers ~= nil and active.HasClassTimers() then
			return true
		end
		local use = active.use
		if use.activeVars ~= data.activeVariables then
			-- The text changed since the last refresh, so any buff may be in it.
			ResolveVariableUse(active, data.activeVariables)
		end
		local timers = use.timers
		for i = 1, #timers do
			if timers[i].isActive then
				return true
			end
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
		local active = specsById[TRB.Data.character.specId]
		if active == nil then
			Bar:HideResourceBar(true)
			return
		end
		UpdateResourceBar(active)
	end

	-- Learning a spell can open a buff secondary's gate.
	for _, spec in ipairs(classDef.specOrder) do
		if spec.secondary ~= nil and spec.secondary.buff ~= nil then
			local function RefreshActiveSecondaryGate()
				local active = Active()
				if active ~= nil and active.secondaryBuff ~= nil and TRB.Data.barConstructedForSpec ~= nil then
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

	-- The class module fills its hooks after this, so they are read as the bootstrap gets to them.
	TRB.Functions.Bootstrap:RegisterClassModule({
		classId = classDef.classId,
		specCache = specCache,
		FillSpecializationCache = FillSpecializationCache,
		SwitchSpec = SwitchSpec,
		ConstructResourceBar = ConstructResourceBar,
		fillSpellData = fillSpellData,
		OnSettingsLoaded = function(settings)
			if runtime.OnSettingsLoaded ~= nil then
				runtime.OnSettingsLoaded(settings)
			end
		end,
		OnReady = function()
			if runtime.OnReady ~= nil then
				runtime.OnReady()
			end
		end,
	})

	TRB.Templates.Runtime.installed = runtime
	return runtime
end
