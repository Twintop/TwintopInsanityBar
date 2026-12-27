local _, TRB = ...
local L = TRB.Localization

-- Class template, part 1 of 4 (the Classes stage): what a class file gets from declaring its specs. A flavor fills the
-- archetypes; the other parts build the rest. Of TRB.Functions only AudioCues may be called at load time.

---@class TRB.Templates.Archetype
---@field public key string # archetype name
---@field public powerType integer # Enum.PowerType of the primary resource
---@field public powerToken string # UNIT_POWER_UPDATE token of the primary resource
---@field public resourceType string # GetSpecConfiguration resourceType, a TRB.Flavor.resourceTypes key
---@field public resourceName string # localized resource name
---@field public variable string # bar text variable stem (without "$"), e.g. "mana" -> $mana, $manaMax
---@field public defaultMax integer # maxResource before the client reports one
---@field public resourceFactor integer? # raw UnitPower units per displayed unit; nil means 1
---@field public defaultText "resource"|"mana" # GlobalLoadDefaultBarTextSettings resource type
---@field public colors TRB.Templates.ArchetypeColors
---@field public secondary TRB.Templates.ArchetypeSecondary?
---@field public overcap TRB.Templates.ArchetypeOvercap? # a resource that can overcap: its Overcap indicator and text colors
---@field public castsSpend boolean? # casts spend the resource, so a cast shows its cost on the bar and as $casting
---@field public points "round"|"floor"|nil # its text is in points at the user's precision instead of abbreviated, and $casting loses its decimals this way
---@field public colorTarget string? # what Color Indicators call its bar; nil is "resourceBar"
---@field public descriptor TRB.Classes.SpecDescriptor? # descriptor fields every spec of the archetype gets
---@field public thresholdSnowflakes TRB.Classes.ThresholdSnowflakes? # the threshold line rules the resource brings along
---@field public labels TRB.Templates.ResourceLabels? # nil words its bar text variables from resourceName
---@field public textColorLabels TRB.Templates.TextColorLabels? # nil words its text colors from resourceName

---Localized descriptions of a resource's bar text variables, for a flavor that words its own.
---@class TRB.Templates.ResourceLabels
---@field public value string
---@field public max string
---@field public percent string? # nil leaves out the percent variables
---@field public casting string|false # empty keeps $casting out of the options list, false leaves it out

---Localized labels of a resource's text colors, for a flavor that words its own.
---@class TRB.Templates.TextColorLabels
---@field public header string
---@field public current string
---@field public casting string? # nil offers no color for it
---@field public spending string? # for a resource with a color of its own for what a cast spends

---The default Overcap indicator color and the localized labels of a resource's overcap and over-threshold options.
---@class TRB.Templates.ArchetypeOvercap
---@field public color string
---@field public indicatorLabel string
---@field public indicatorTooltip string
---@field public indicatorColorLabel string
---@field public textOverThreshold string? # nil without a text color for being able to use a threshold ability
---@field public textOverThresholdTooltip string?
---@field public textOvercap string
---@field public textOvercapTooltip string
---@field public pausedInStealth boolean? # its colors pause in stealth for a spec that cares about it, since the resource is saved up there

---@class TRB.Templates.ArchetypeColors
---@field public textCurrent string
---@field public textCasting string
---@field public textSpending string? # $casting's color while the cast spends; nil is textCasting
---@field public textPassive string
---@field public textOvercap string? # nil is red
---@field public barBase string
---@field public barBorder string
---@field public barBackground string

---Localized text of a secondary bar's color section.
---@class TRB.Templates.SecondaryColorLabels
---@field public header string
---@field public sameColor string? # the "use highest color for all" checkbox, beside the final color; nil without one
---@field public sameColorTooltip string?
---@field public border string
---@field public background string

---One of the colors a bar's nodes can take.
---@class TRB.Templates.BarColor
---@field public key string # settings key among the bar's colors
---@field public color string? # default color; nil is orange for "penultimate", red for "final", Core's own for "regenerating", "casting", and "spending", and the resource's for any other
---@field public label string? # localized label of its color picker; nil is the bar's name
---@field public checkbox TRB.Templates.ColorCheckbox?

---A checkbox beside a color picker.
---@class TRB.Templates.ColorCheckbox
---@field public key string # settings key
---@field public inColor boolean? # kept with the color itself instead of beside the bar's colors
---@field public default boolean? # nil leaves it to the bar type's default colors
---@field public label string
---@field public tooltip string?
---@field public onChange fun()? # what else a click on the spec being played has to redo, before the bars are redrawn

---What Color Indicators can color on a bar. A key on its own offers the bar's fill, border, background, and End Cap.
---@class TRB.Templates.ColorTarget
---@field public key string? # nil when only single nodes can be colored
---@field public label string? # localized; nil is the bar's name
---@field public nodes TRB.Templates.LabeledKey[]? # targets of single nodes, listed after the bar's own
---@field public elements (string|TRB.Templates.LabeledKey)[]? # what it offers instead: "bar", "border", "background", "endCap", or elements of its own
---@field public plainFill boolean? # its fill takes no gradient indicator

---@class TRB.Templates.LabeledKey
---@field public key string
---@field public label string # localized

---Localized descriptions of a secondary bar's bar text variables, for a flavor that words its own.
---@class TRB.Templates.SecondaryLabels
---@field public value string
---@field public max string

---A secondary bar's nodes, filled by an archetype's power or by the stacks of a buff the spec tracks.
---@class TRB.Templates.ArchetypeSecondary
---@field public resourceType string
---@field public name string # localized bar name
---@field public tabLabel string? # localized; nil is its name
---@field public colorTarget string|TRB.Templates.ColorTarget|nil # what Color Indicators call the bar; nil is "comboPointsBar"
---@field public sameColorInColors boolean? # its "use highest color for all" setting is kept with its colors, not its dimensions
---@field public colorLabels TRB.Templates.SecondaryColorLabels? # nil when it is drawn with a bar type's colors
---@field public colors TRB.Templates.BarColor[]? # in the order its options list them; nil when it is drawn with a bar type's
---@field public borderColor string? # default color; nil is the resource's
---@field public backgroundColor string? # default color; nil is the resource's
---@field public chargedColor string? # key of the color its charged points take, for a power whose points can be charged
---@field public smooth boolean? # its fill moves smoothly by default
---@field public startsHidden boolean? # set to Never Show by default
---@field public unavailable boolean? # this client can't fill it: never shown, and left out of the options
---@field public nodeLabels string[]? # localized bar text anchor label per node
---@field public nodeFrame string? # what those anchors' frame keys start with; nil is "ComboPoint", for ComboPoint_1 and so on
---@field public anchors TRB.Classes.SpecDescriptor.AnchorFrame[]? # its bar text anchors, when they aren't one per node
---@field public maxNodes integer
---@field public frameName string? # its frame's name; nil is the usual combo point frame
---@field public endCapMode string? # which of its nodes show an End Cap: "all" for nodes that fill on their own
---@field public powerType integer? # the power filling the nodes; nil when a buff's stacks do
---@field public variable string? # bar text variable stem for a power, e.g. "comboPoints"; a buff's come from its class module
---@field public aliases string[]? # more stems for the same variables, kept out of the options list
---@field public labels TRB.Templates.SecondaryLabels? # nil words its bar text variables from its name
---@field public secret boolean? # its bar text value is secret
---@field public buff string? # spell field name of the spec buff whose stacks fill the nodes; its spell gates the bar
---@field public audioCueSource TRB.Classes.AudioCueCounterSource? # counter the node count feeds
---@field public descriptor TRB.Classes.SpecDescriptor.Secondary? # its descriptor traits
---@field public configuration table? # more fields of its bar configuration, such as the sub-targets its thresholds offer

---One of a spec's bars besides its resource, secondary, and health bars. A power bar is one that shows another resource
---whole: its archetype fills in whatever its declaration doesn't say about that resource.
---@class TRB.Templates.SpecBar
---@field public key string # bar type key
---@field public archetype string? # the archetype of the resource a power bar shows
---@field public name string? # localized name of its tab and Color Indicator target; nil is its bar type's
---@field public frameName string
---@field public maxNodes integer? # nil is 1 for a power bar
---@field public resourceType string? # nil leaves it out of the spec's bar configuration, so no threshold or other bar can use it
---@field public nodeLabels string[]? # localized bar text anchor label per node
---@field public nodeFrame string? # what those anchors' frame keys start with
---@field public anchors TRB.Classes.SpecDescriptor.AnchorFrame[]? # its bar text anchors, when they aren't one per node
---@field public talent string? # spell field name of the talent the bar needs
---@field public powerToken string? # UNIT_POWER_UPDATE token of the power the runtime template fills it with, when that isn't the spec's own
---@field public variable string? # what that power's bar text variables start with, without the "$"
---@field public percent boolean? # false leaves the percent out of a power bar's bar text variables
---@field public aliasesResource boolean? # its variables also refresh while the text uses $resource, which the class module copies from them
---@field public textColor TRB.Templates.BarTextColor? # without one its text takes the resource's
---@field public colorTarget string|TRB.Templates.ColorTarget|nil # what Color Indicators call the bar; nil is its key and "Bar" for a power bar, and any other bar they can't color
---@field public inPlaceForms string[]? # the shapeshift forms it is drawn in the resource bar's place in, while its `inPlace` setting is on
---@field public allowContainerAnchor boolean? # false offers no bar text anchor to the bar as a whole
---@field public colors TRB.Templates.BarColor[]? # more of its bar type's colors to offer, between its fill colors and its border
---@field public smooth boolean? # its fill moves smoothly by default
---@field public startsHidden boolean? # set to Never Show by default
---@field public unavailable boolean? # this client can't fill it: never shown, and left out of the options
---@field public sharesTextures boolean? # has no textures by default, which draws it with the resource bar's
---@field public tabWidth string? # its tab's width, an oUi.tabWidth key; nil goes by its name
---@field public resource TRB.Templates.Archetype? # DefineClass sets it from `archetype`
---@field public variables TRB.Templates.ResourceVariables? # DefineClass names them from `variable`

---A text color of a bar's own.
---@class TRB.Templates.BarTextColor
---@field public key string # colors.text key
---@field public color string # default color
---@field public label string # localized
---@field public plain boolean? # takes no gradient indicator
---@field public ownOptions boolean? # its class's options file offers the color, not the Font & Text tab's list

---An #icon bar text variable with more than one name or a description of its own.
---@class TRB.Templates.SpecIcon
---@field public spell string # spell field name
---@field public names string[] # variable names without the "#"; the options list only the first
---@field public description string? # localized; nil is the spell's name

---The audio cue triggers a spec declares, on top of its secondary bar's counter.
---@class TRB.Templates.SpecAudioCues
---@field public builtIns TRB.Classes.AudioCueBuiltIn[]?
---@field public counters TRB.Classes.AudioCueCounterSource[]?

---Per-class template definitions, keyed by lowercase class name. Filled by DefineClass.
---@class TRB.Templates.ClassDefinition
---@field public className string
---@field public classModuleName string
---@field public classId integer
---@field public specs table<string, TRB.Templates.SpecDefinition> # keyed by specName
---@field public specsById table<integer, TRB.Templates.SpecDefinition>
---@field public specOrder TRB.Templates.SpecDefinition[]

---The names of a resource's bar text variables, "$" included.
---@class TRB.Templates.ResourceVariables
---@field public value string
---@field public max string
---@field public percent string? # nil without percent variables
---@field public casting string? # nil without $casting

---The names of a secondary bar's bar text variables, "$" included. Aliases show the same.
---@class TRB.Templates.SecondaryVariables
---@field public values string[]
---@field public maxes string[]

---A resource that can overcap on one of a spec's bars, and what the settings of its options are called.
---@class TRB.Templates.SpecOvercap
---@field public barKey string
---@field public archetype TRB.Templates.Archetype
---@field public indicator string # its built-in Color Indicator
---@field public overThresholdText string # colors.text key while one of the bar's threshold abilities can be used
---@field public overcapText string # colors.text key while it overcaps

---@class TRB.Templates.SpecDefinition
---@field public entry TRB.Data.SpecRegistryEntry
---@field public archetype TRB.Templates.Archetype
---@field public variables TRB.Templates.ResourceVariables
---@field public secondaryVariables TRB.Templates.SecondaryVariables? # nil without a secondary bar, or when its text comes from its class module
---@field public spellsClass table # TRB.Classes.<Flavor>.<Class>.<Spec>Spells
---@field public specPascal string # e.g. "BeastMastery"
---@field public fillSpells fun(spells: TRB.Classes.SpecializationSpellsBase)? # adds the spec's abilities to a new spell set
---@field public icons TRB.Templates.SpecIcon[] # its #icon bar text variables
---@field public castingLabel string|false|nil # $casting's description: empty keeps it out of the options list, false leaves it out, nil words it from the resource's name
---@field public castingColors string[]? # which of $casting's text colors its options offer; nil is every one its archetype words
---@field public stealth boolean? # spec cares about stealth: $inStealth and stealth-gated thresholds
---@field public buffs string[]? # spell field names the class module tracks as buff snapshots
---@field public barTextValues (fun(): table[])? # the class module's own bar text values, listed after the archetype's; `timer` or `stacks`, a buff's spell field name, makes one that buff's time left or stacks, with `cdm` as the Cooldown Manager reads them
---@field public indicators TRB.Templates.SpecIndicator[]? # built-in Color Indicators, listed after Stealth
---@field public secondary TRB.Templates.ArchetypeSecondary? # the spec's own secondary bar, else its archetype's
---@field public secondaryAnchor string? # the bar its secondary bar sits on by default; nil is the resource bar
---@field public anchors TRB.Classes.SpecDescriptor.AnchorFrame[]? # its resource bar's bar text anchors, besides the one every resource bar has
---@field public secondaryResource TRB.Templates.Archetype # the resource of the bar its secondary bar sits on
---@field public secondaryCounterId string? # the audio cue counter the secondary's node count feeds
---@field public bars TRB.Templates.SpecBar[] # its bars besides the resource, secondary, and health bars
---@field public hiddenWhen table<string, string[]> # the Always Hide Bar When conditions each bar starts out with, by bar key
---@field public overcaps TRB.Templates.SpecOvercap[] # its resource's, then its power bars'
---@field public thresholdSnowflakes TRB.Classes.ThresholdSnowflakes?
---@field public colorTargets TRB.Templates.SpecColorTarget[] # what its Color Indicators can color, in menu order
---@field public barTargets table<string, string> # what they call each bar as a whole, by bar key

---One of the things a spec's Color Indicators can color, besides the bars every spec has.
---@class TRB.Templates.SpecColorTarget
---@field public key string # indicator targets key
---@field public barKey string # the bar it is on
---@field public isNode boolean # a single node of that bar instead of the whole bar
---@field public label string? # localized; nil is the bar's name
---@field public elements (string|TRB.Templates.LabeledKey)[]? # nil is fill, border, background, and End Cap
---@field public plainFill boolean? # its fill takes no gradient indicator

---A built-in Color Indicator: on while one of the spec's tracked buffs is active, at a number of stacks, or only while
---it is ending. Without a buff, the class module sets its condition.
---@class TRB.Templates.SpecIndicator
---@field public key string # indicatorColors and nodeOrder key
---@field public buff string? # spell field name, one of the spec's buffs
---@field public stacks integer? # how many stacks of the buff it takes; nil is any
---@field public gate string|(string|TRB.IndicatorSetGate)[]|boolean|nil # spell field names or class set pieces it can't be met without, any of them; nil is its buff, true nothing, and false keeps it from ever being met
---@field public color string? # default color; it and the rest of a row's options are nil while the flavor lists its own
---@field public targets table<string, table<string, boolean>>? # default targets; none when nil
---@field public modifiers TRB.IndicatorModifiers? # default modifiers
---@field public label string? # the row's localized name in the Add Built-in and Change Source menus; nil keeps the row out of the options
---@field public tooltip string?
---@field public colorLabel string? # the row's localized label
---@field public cdm TRB.CdmDependency? # what it needs of the Cooldown Manager, shown as a badge
---@field public endOf TRB.Templates.SpecIndicatorEndOf? # makes the row an ending one, with its own configuration section
---@field public minStacks TRB.Templates.SpecIndicatorMinStacks? # gives the row a configuration section for how many stacks it takes
---@field public startsOff boolean? # listed, but turned off by default
---@field public startsRemoved boolean? # left out of the list until added from the Add Built-in menu
---@field public isGradient boolean? # with secret values its colors follow a curve along a power, which the class module draws
---@field public copies TRB.Templates.SpecIndicatorCopy[]? # default rows that follow this built-in too, listed after it

---A default row that follows a built-in under a key of its own, such as its Not Active counterpart.
---@class TRB.Templates.SpecIndicatorCopy
---@field public key string # indicatorColors and nodeOrder key
---@field public color string # default color
---@field public targets table<string, table<string, boolean>>? # default targets; none when nil
---@field public modifiers TRB.IndicatorModifiers? # default modifiers

---How an ending indicator's window is set: within some GCDs or seconds of the buff ending.
---@class TRB.Templates.SpecIndicatorEndOf
---@field public key string # endOf settings key
---@field public mode string? # default mode, "gcd" or "time"; nil is "gcd"
---@field public gcdsMax number? # default GCD count; nil is 2
---@field public timeMax number? # default seconds; nil is 3
---@field public gcdSliderMax number? # nil is Core's own
---@field public timeSliderMax number? # nil is Core's own
---@field public sectionHeader string? # the configuration section's localized header
---@field public gcdRadioLabel string?
---@field public gcdSliderLabel string?
---@field public timeRadioLabel string?
---@field public timeSliderLabel string?

---How many stacks an indicator takes, for one that leaves it to the user.
---@class TRB.Templates.SpecIndicatorMinStacks
---@field public key string # stacks settings key
---@field public default integer
---@field public max integer # the slider's maximum
---@field public sectionHeader string # the configuration section's localized header
---@field public sliderLabel string

---How one spec is declared to DefineClass: an archetype key on its own, or a table when the spec
---brings abilities, icons, stealth, buffs, bar text values, indicators, or a secondary bar along with it.
---@class TRB.Templates.SpecDeclaration
---@field public archetype string
---@field public spells fun(spells: TRB.Classes.SpecializationSpellsBase)?
---@field public icons (string|TRB.Templates.SpecIcon)[]? # a spell field name on its own is also the variable's name
---@field public castingLabel string|false|nil # $casting's description in place of its archetype's
---@field public castingColors string[]? # which of $casting's text colors its options offer, "casting" and "spending"; nil is every one its archetype words
---@field public stealth boolean?
---@field public buffs string[]?
---@field public barTextValues (fun(): table[])?
---@field public indicators TRB.Templates.SpecIndicator[]?
---@field public secondary TRB.Templates.ArchetypeSecondary? # a secondary bar of its own, for an archetype without one
---@field public secondaryAnchor string? # the bar the secondary bar sits on by default; nil is the resource bar
---@field public anchors TRB.Classes.SpecDescriptor.AnchorFrame[]? # its resource bar's bar text anchors, besides the one every resource bar has; its default text sits on the first
---@field public bars TRB.Templates.SpecBar[]?
---@field public hiddenWhen table<string, string[]>? # by bar key ("primary", "secondary", or a bar type's): the Always Hide Bar When conditions it starts out with
---@field public tickProfiles (fun(): table<integer, TRB.Classes.Settings.CastbarTickProfile>)? # fresh tables each call; nil reads them from the spells
---@field public tickModifiers (fun(): table<integer, TRB.Classes.CastbarTickModifier[]>)? # fresh tables each call
---@field public thresholdSnowflakes TRB.Classes.ThresholdSnowflakes? # nil takes its archetype's
---@field public audioCues TRB.Templates.SpecAudioCues?
---@field public descriptor TRB.Classes.SpecDescriptor? # descriptor fields on top of what the declaration gives

TRB.Templates = {
	---The flavor's resource archetypes, by name.
	---@type table<string, TRB.Templates.Archetype>
	Archetypes = {},
	---Every declared class, by lowercase class name.
	---@type table<string, TRB.Templates.ClassDefinition>
	ClassDefinitions = {},
	Classes = {},
}

---Channel tick profiles for a spell set, keyed by every rank's spell ID. A spell opts in with a `tickProfile`
---for all ranks, or a `rankTickProfiles` list in `rankIds` order for ranks that tick differently.
---@param spells TRB.Classes.SpecializationSpellsBase
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Templates.Classes:CastbarTickProfilesFromSpells(spells)
	local profiles = {}
	for _, spell in pairs(spells) do
		local profile = spell.attributes.tickProfile
		local rankProfiles = spell.attributes.rankTickProfiles
		if profile ~= nil or rankProfiles ~= nil then
			for rank, rankId in ipairs(spell.rankIds or { spell.id }) do
				profiles[rankId] = rankProfiles and rankProfiles[rank] or profile
			end
		end
	end
	return profiles
end

---The names of the bar text variables for how much of a power there is.
---@param stem string
---@param hasPercent boolean
---@return TRB.Templates.ResourceVariables
local function NamePowerVariables(stem, hasPercent)
	local value = "$" .. stem
	return { value = value, max = value .. "Max", percent = hasPercent and value .. "Percent" or nil }
end

---Whether a resource has percent variables, which goes by the labels the flavor gave it.
---@param archetype TRB.Templates.Archetype
---@return boolean
local function HasPercentVariables(archetype)
	return archetype.labels == nil or archetype.labels.percent ~= nil
end

---Each bar declaration in its full form, with what a power bar's archetype knows about the resource it shows.
---@param bars TRB.Templates.SpecBar[]?
---@return TRB.Templates.SpecBar[]
local function NormalizeBars(bars)
	local normalized = {}
	for i, declared in ipairs(bars or {}) do
		local bar = {}
		if declared.archetype ~= nil then
			local archetype = TRB.Templates.Archetypes[declared.archetype]
			assert(archetype ~= nil, "TwintopInsanityBar: bar '" .. declared.key .. "' shows unknown archetype '" .. declared.archetype .. "'")
			local textColorLabels = archetype.textColorLabels
			bar.resource = archetype
			bar.maxNodes = 1
			bar.name = archetype.resourceName
			bar.resourceType = archetype.resourceType
			bar.powerToken = archetype.powerToken
			bar.variable = archetype.variable
			bar.percent = HasPercentVariables(archetype)
			bar.colorTarget = declared.key .. "Bar"
			bar.tabWidth = "small"
			bar.textColor = {
				key = declared.key,
				color = archetype.colors.textCurrent,
				label = textColorLabels ~= nil and textColorLabels.current or string.format(L["TemplateColorPickerCurrentResource"], archetype.resourceName),
			}
		end
		for key, value in pairs(declared) do
			bar[key] = value
		end
		if bar.variable ~= nil then
			bar.variables = NamePowerVariables(bar.variable, bar.percent ~= false)
		end
		normalized[i] = bar
	end
	return normalized
end

---Lists the resources that can overcap on a spec's bars, its own first.
---@param archetype TRB.Templates.Archetype
---@param bars TRB.Templates.SpecBar[]
---@return TRB.Templates.SpecOvercap[]
local function ListOvercaps(archetype, bars)
	local overcaps = {}
	if archetype.overcap ~= nil then
		overcaps[1] = { barKey = "primary", archetype = archetype, indicator = "borderOvercap", overThresholdText = "overThreshold", overcapText = "overcap" }
	end
	for _, bar in ipairs(bars) do
		if bar.resource ~= nil and bar.resource.overcap ~= nil then
			overcaps[#overcaps + 1] = {
				barKey = bar.key,
				archetype = bar.resource,
				indicator = bar.key .. "Overcap",
				overThresholdText = bar.key .. "OverThreshold",
				overcapText = bar.key .. "Overcap",
			}
		end
	end
	return overcaps
end

---The names of a secondary bar's bar text variables.
---@param secondary TRB.Templates.ArchetypeSecondary?
---@return TRB.Templates.SecondaryVariables?
local function NameSecondaryVariables(secondary)
	if secondary == nil or secondary.variable == nil then
		return nil
	end
	local variables = { values = { "$" .. secondary.variable }, maxes = { "$" .. secondary.variable .. "Max" } }
	for _, alias in ipairs(secondary.aliases or {}) do
		variables.values[#variables.values + 1] = "$" .. alias
		variables.maxes[#variables.maxes + 1] = "$" .. alias .. "Max"
	end
	return variables
end

---A resource's bar text value entry; without a description it is a silent alias.
---@param variable string
---@param description string
---@param secret boolean?
---@return table
local function ResourceValue(variable, description, secret)
	return { variable = variable, description = description, printInSettings = description ~= "", color = false, secret = secret, category = TRB.Functions.BarText.VariableCategory.RESOURCES }
end

---Adds the bar text value entries of a resource; the spec's own are each followed by their $resource alias.
---@param values table[]
---@param archetype TRB.Templates.Archetype
---@param variables TRB.Templates.ResourceVariables
---@param castingLabel string? # for $casting, in place of the resource's own
---@param hasAliases boolean?
local function AddResourceValues(values, archetype, variables, castingLabel, hasAliases)
	local resourceName = archetype.resourceName
	---@type TRB.Templates.ResourceLabels
	local labels = archetype.labels or {
		value = string.format(L["TemplateBarTextVariable_resource"], resourceName),
		percent = string.format(L["TemplateBarTextVariable_resourcePercent"], resourceName),
		max = string.format(L["TemplateBarTextVariable_resourceMax"], resourceName),
		casting = string.format(L["TemplateBarTextVariable_casting"], resourceName),
	}
	---@param variable string?
	---@param alias string
	---@param description string?
	---@param secret boolean?
	local function add(variable, alias, description, secret)
		if variable == nil then
			return
		end
		values[#values + 1] = ResourceValue(variable, description or "", secret)
		if hasAliases then
			values[#values + 1] = ResourceValue(alias, "", secret)
		end
	end
	local secret = TRB.Flavor.secretValues
	add(variables.value, "$resource", labels.value, secret)
	add(variables.percent, "$resourcePercent", labels.percent, secret)
	add(variables.max, "$resourceMax", labels.max)
	if variables.casting ~= nil then
		values[#values + 1] = ResourceValue(variables.casting, castingLabel or labels.casting --[[@as string]])
	end
end

---Adds a secondary bar's bar text value entries, each followed by its aliases.
---@param values table[]
---@param secondary TRB.Templates.ArchetypeSecondary
---@param variables TRB.Templates.SecondaryVariables
local function AddSecondaryValues(values, secondary, variables)
	---@type TRB.Templates.SecondaryLabels
	local labels = secondary.labels or {
		value = string.format(L["TemplateBarTextVariable_secondary"], secondary.name),
		max = string.format(L["TemplateBarTextVariable_secondaryMax"], secondary.name),
	}
	for i, variable in ipairs(variables.values) do
		values[#values + 1] = ResourceValue(variable, i == 1 and labels.value or "", secondary.secret)
	end
	for i, variable in ipairs(variables.maxes) do
		values[#values + 1] = ResourceValue(variable, i == 1 and labels.max or "")
	end
end

---Builds the spell-set class for one spec: a SpecializationSpellsBase derivative the spec's own
---spell builder fills, plus the FillBarTextVariables filler the options panel and cross-class views use.
---@param classModule table # TRB.Classes.<Flavor>.<Class>
---@param spec TRB.Templates.SpecDefinition
local function DefineSpellsClass(classModule, spec)
	local base = TRB.Classes.SpecializationSpellsBase
	local spellsClass = setmetatable({}, { __index = base })
	spellsClass.__index = spellsClass
	local fillSpells = spec.fillSpells

	---Creates the spec's spell set. Empty for a spec that declared no abilities.
	function spellsClass:New()
		local self = setmetatable(base:New(), spellsClass)
		if fillSpells ~= nil then
			fillSpells(self)
		end
		return self
	end

	local icons = spec.icons
	local stealth = spec.stealth
	local barTextValues = spec.barTextValues

	---Fills barTextVariables for the options panel display.
	---@param specCacheEntry TRB.Classes.SpecCache
	function spellsClass.FillBarTextVariables(specCacheEntry)
		if getmetatable(specCacheEntry.spellsData.spells) == base then
			specCacheEntry.spellsData.spells = spellsClass:New()
		end
		specCacheEntry.spellsData:FillSpellData()
		local spells = specCacheEntry.spellsData.spells

		local iconVariables = {}
		for _, icon in ipairs(icons) do
			local spell = spells[icon.spell]
			for i, name in ipairs(icon.names) do
				iconVariables[#iconVariables + 1] = { variable = "#" .. name, icon = spell.icon, description = icon.description or spell.name, printInSettings = i == 1 }
			end
		end
		specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons(iconVariables)
		local values = {}
		AddResourceValues(values, spec.archetype, spec.variables, spec.castingLabel or nil, true)
		for _, bar in ipairs(spec.bars) do
			if bar.resource ~= nil then
				AddResourceValues(values, bar.resource, bar.variables --[[@as TRB.Templates.ResourceVariables]])
			end
		end
		if spec.secondary ~= nil and spec.secondaryVariables ~= nil then
			AddSecondaryValues(values, spec.secondary, spec.secondaryVariables)
		end
		if stealth then
			values[#values + 1] = { variable = "$inStealth", description = L["BarTextVariableInStealth"], printInSettings = true, color = false }
		end
		if barTextValues ~= nil then
			for _, entry in ipairs(barTextValues()) do
				values[#values + 1] = entry
			end
		end
		specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues(values)
	end

	spellsClass.thresholdSnowflakes = spec.thresholdSnowflakes or spec.archetype.thresholdSnowflakes

	classModule[spec.specPascal .. "Spells"] = spellsClass
	spec.spellsClass = spellsClass
end

---Builds the BarGroupsFactory Core expects on the class module.
---@param classModule table
---@param classDef TRB.Templates.ClassDefinition
local function DefineBarGroupsFactory(classModule, classDef)
	local factory = {}
	factory.__index = factory

	---Creates BarGroup instances for the specified specialization.
	---@param specId integer
	---@return table<string, TRB.Classes.BarGroup>
	function factory:CreateForSpec(specId)
		local spec = classDef.specsById[specId]
		local barGroups = {}
		if spec == nil then
			return barGroups
		end

		-- Every bar is parented to UIParent for independent visibility.
		barGroups.primary = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame", 1, true)
		if spec.secondary ~= nil then
			barGroups.secondary = TRB.Classes.BarGroup:New(UIParent, spec.secondary.frameName or "TwintopResourceBarFrame_ComboPoint", spec.secondary.maxNodes, false)
			barGroups.secondary.endCapMode = spec.secondary.endCapMode
		end
		for _, bar in ipairs(spec.bars) do
			barGroups[bar.key] = TRB.Classes.BarGroup:New(UIParent, bar.frameName, bar.maxNodes, false)
		end
		barGroups.health = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame_Health", 1, false)
		return barGroups
	end

	---Gets the bar group configuration for a spec.
	---@param specId integer
	---@return table
	function factory:GetSpecConfiguration(specId)
		local spec = classDef.specsById[specId]
		if spec == nil then
			return {}
		end
		local config = {
			primary = { maxNodes = 1, isPrimary = true, resourceType = spec.archetype.resourceType },
			health = { maxNodes = 1, isPrimary = false, resourceType = "Health" },
		}
		if spec.secondary ~= nil then
			config.secondary = { maxNodes = spec.secondary.maxNodes, isPrimary = false, resourceType = spec.secondary.resourceType }
			for key, value in pairs(spec.secondary.configuration or {}) do
				config.secondary[key] = value
			end
		end
		for _, bar in ipairs(spec.bars) do
			if bar.resourceType ~= nil then
				config[bar.key] = { maxNodes = bar.maxNodes, isPrimary = false, resourceType = bar.resourceType, allowContainerAnchor = bar.allowContainerAnchor }
			end
		end
		return config
	end

	classModule.BarGroupsFactory = factory
end

---Each icon declaration in its full form.
---@param icons (string|TRB.Templates.SpecIcon)[]?
---@return TRB.Templates.SpecIcon[]
local function NormalizeIcons(icons)
	local normalized = {}
	for i, icon in ipairs(icons or {}) do
		normalized[i] = type(icon) == "string" and { spell = icon, names = { icon } } or icon
	end
	return normalized
end

---Registers a spec's audio cue triggers: its secondary bar's counter, then its own.
---@param spec TRB.Templates.SpecDefinition
---@param audioCues TRB.Templates.SpecAudioCues?
local function RegisterAudioCues(spec, audioCues)
	local secondaryCounter = spec.secondary ~= nil and spec.secondary.audioCueSource or nil
	if secondaryCounter == nil and audioCues == nil then
		return
	end
	local counters = {}
	if secondaryCounter ~= nil then
		spec.secondaryCounterId = secondaryCounter.id
		counters[1] = secondaryCounter
	end
	for _, counter in ipairs(audioCues ~= nil and audioCues.counters or {}) do
		counters[#counters + 1] = counter
	end
	TRB.Functions.AudioCues:Register(spec.entry.compositeKey, { builtIns = audioCues ~= nil and audioCues.builtIns or nil, counters = counters })
end

---A bar's bar text anchors: the ones it lists, or one per node label.
---@param bar TRB.Templates.ArchetypeSecondary|TRB.Templates.SpecBar
---@return TRB.Classes.SpecDescriptor.AnchorFrame[]
local function BarAnchors(bar)
	if bar.anchors ~= nil then
		return bar.anchors
	end
	local anchors = {}
	for i, label in ipairs(bar.nodeLabels or {}) do
		anchors[i] = { label = label, frame = (bar.nodeFrame or "ComboPoint") .. "_" .. i }
	end
	return anchors
end

---Builds a spec's descriptor: its archetype's fields, what its bars give, then the fields it declares itself.
---@param spec TRB.Templates.SpecDefinition
---@param declared TRB.Classes.SpecDescriptor?
---@return TRB.Classes.SpecDescriptor
local function BuildDescriptor(spec, declared)
	local descriptor = {}
	for key, value in pairs(spec.archetype.descriptor or {}) do
		descriptor[key] = value
	end

	local anchorFrames, talentGates, unavailableBars, customBars, inPlaceBars = { primary = spec.anchors }, {}, {}, {}, {}
	local secondary = spec.secondary
	if secondary ~= nil then
		local traits = secondary.descriptor
		descriptor.secondary = traits
		-- The bar type whose colors it draws with is exported along with it.
		customBars[1] = traits ~= nil and traits.colorsBarKey or nil
		anchorFrames.secondary = BarAnchors(secondary)
		talentGates.secondary = secondary.buff
		unavailableBars.secondary = secondary.unavailable or nil
	end
	for _, bar in ipairs(spec.bars) do
		anchorFrames[bar.key] = BarAnchors(bar)
		talentGates[bar.key] = bar.talent
		unavailableBars[bar.key] = bar.unavailable or nil
		customBars[#customBars + 1] = bar.key
		for _, form in ipairs(bar.inPlaceForms or {}) do
			inPlaceBars[form] = bar.key
		end
	end
	descriptor.barTextAnchorFrames = next(anchorFrames) ~= nil and anchorFrames or nil
	descriptor.talentGatedBars = next(talentGates) ~= nil and talentGates or nil
	descriptor.unavailableBars = next(unavailableBars) ~= nil and unavailableBars or nil
	descriptor.customBars = next(customBars) ~= nil and customBars or nil
	descriptor.inPlaceBars = next(inPlaceBars) ~= nil and inPlaceBars or nil

	for key, value in pairs(declared or {}) do
		descriptor[key] = value
	end
	return descriptor
end

---Lists what a spec's Color Indicators can color: its resource, its secondary bar and the power bar that one sits on, then
---its other bars, with the single nodes of each after it.
---@param archetype TRB.Templates.Archetype
---@param secondary TRB.Templates.ArchetypeSecondary?
---@param secondaryAnchor string?
---@param bars TRB.Templates.SpecBar[]
---@return TRB.Templates.SpecColorTarget[]
---@return table<string, string> barTargets
local function ListColorTargets(archetype, secondary, secondaryAnchor, bars)
	local targets, barTargets = {}, {}
	---@param barKey string
	---@param declared string|TRB.Templates.ColorTarget|nil
	local function add(barKey, declared)
		if declared == nil then
			return
		end
		local target = type(declared) == "string" and { key = declared } or declared --[[@as TRB.Templates.ColorTarget]]
		if target.key ~= nil then
			targets[#targets + 1] = { key = target.key, barKey = barKey, isNode = false, label = target.label, elements = target.elements, plainFill = target.plainFill }
			barTargets[barKey] = target.key
		end
		for _, node in ipairs(target.nodes or {}) do
			targets[#targets + 1] = { key = node.key, barKey = barKey, isNode = true, label = node.label, elements = target.elements, plainFill = target.plainFill }
		end
	end
	add("primary", archetype.colorTarget or "resourceBar")
	if secondary ~= nil then
		add("secondary", secondary.colorTarget or "comboPointsBar")
	end
	for _, bar in ipairs(bars) do
		if bar.key == secondaryAnchor then
			add(bar.key, bar.colorTarget)
		end
	end
	for _, bar in ipairs(bars) do
		if bar.key ~= secondaryAnchor then
			add(bar.key, bar.colorTarget)
		end
	end
	return targets, barTargets
end

---Declares a class: one archetype per spec. Generates TRB.Classes.<Flavor>.<Class> (spell sets, BarGroupsFactory),
---registers the bar text variable fillers and declares the spec descriptors.
---@param className string # lowercase class key, e.g. "priest"
---@param specDeclarations table<string, string|TRB.Templates.SpecDeclaration> # specName -> archetype key or declaration
---@return TRB.Templates.ClassDefinition
function TRB.Templates.Classes:DefineClass(className, specDeclarations)
	local classEntry = TRB.Data.classRegistry[className]
	assert(classEntry ~= nil, "TwintopInsanityBar: DefineClass for unknown class '" .. tostring(className) .. "'")

	local classModules = TRB.Classes[TRB.Flavor.classNamespace]
	local classModule = classModules[classEntry.classModuleName] or {}
	classModules[classEntry.classModuleName] = classModule

	---@type TRB.Templates.ClassDefinition
	local classDef = {
		className = className,
		classModuleName = classEntry.classModuleName,
		classId = classEntry.classId,
		specs = {},
		specsById = {},
		specOrder = {},
	}

	for _, entry in ipairs(classEntry.specs) do
		local declaration = specDeclarations[entry.specName]
		if type(declaration) == "string" then
			declaration = { archetype = declaration }
		end
		local archetype = declaration ~= nil and TRB.Templates.Archetypes[declaration.archetype] or nil
		assert(archetype ~= nil, "TwintopInsanityBar: DefineClass '" .. className .. "' has no archetype for spec '" .. entry.specName .. "'")

		local secondary, secondaryAnchor = declaration.secondary or archetype.secondary, declaration.secondaryAnchor
		local castingLabel = declaration.castingLabel
		if castingLabel == nil and archetype.labels ~= nil then
			castingLabel = archetype.labels.casting
		end
		local variables = NamePowerVariables(archetype.variable, HasPercentVariables(archetype))
		if castingLabel ~= false then
			variables.casting = "$casting"
		end
		local bars = NormalizeBars(declaration.bars)
		local secondaryResource = archetype
		for _, bar in ipairs(bars) do
			if bar.key == secondaryAnchor then
				secondaryResource = bar.resource or archetype
			end
		end
		local colorTargets, barTargets = ListColorTargets(archetype, secondary, secondaryAnchor, bars)
		---@class TRB.Templates.SpecDefinition
		local spec = {
			entry = entry,
			archetype = archetype,
			variables = variables,
			secondaryVariables = NameSecondaryVariables(secondary),
			specPascal = entry.specLocaleKey:sub(#classEntry.classModuleName + 1),
			fillSpells = declaration.spells,
			icons = NormalizeIcons(declaration.icons),
			castingLabel = castingLabel,
			castingColors = declaration.castingColors,
			stealth = declaration.stealth,
			buffs = declaration.buffs,
			barTextValues = declaration.barTextValues,
			indicators = declaration.indicators,
			secondary = secondary,
			secondaryAnchor = secondaryAnchor,
			anchors = declaration.anchors,
			secondaryResource = secondaryResource,
			bars = bars,
			hiddenWhen = declaration.hiddenWhen or {},
			overcaps = ListOvercaps(archetype, bars),
			thresholdSnowflakes = declaration.thresholdSnowflakes,
			colorTargets = colorTargets,
			barTargets = barTargets,
		}
		-- A buff secondary counts that buff's snapshot, which only a tracked buff has.
		local secondaryBuff = secondary ~= nil and secondary.buff or nil
		if secondaryBuff ~= nil then
			local tracked = false
			for _, buffKey in ipairs(spec.buffs or {}) do
				tracked = tracked or buffKey == secondaryBuff
			end
			assert(tracked, "TwintopInsanityBar: DefineClass '" .. className .. "' spec '" .. entry.specName .. "' fills its secondary bar from '" .. secondaryBuff .. "', which its buffs don't list")
		end
		DefineSpellsClass(classModule, spec)
		classDef.specs[entry.specName] = spec
		classDef.specsById[entry.specId] = spec
		classDef.specOrder[#classDef.specOrder + 1] = spec

		TRB.Data.barTextVariablesRegistry = TRB.Data.barTextVariablesRegistry or {}
		TRB.Data.barTextVariablesRegistry[entry.compositeKey] = spec.spellsClass.FillBarTextVariables

		local spellsClass = spec.spellsClass
		TRB.Data.castbarTickProfilesRegistry = TRB.Data.castbarTickProfilesRegistry or {}
		TRB.Data.castbarTickProfilesRegistry[entry.compositeKey] = declaration.tickProfiles or function()
			return self:CastbarTickProfilesFromSpells(spellsClass:New())
		end
		TRB.Data.castbarTickModifiersRegistry = TRB.Data.castbarTickModifiersRegistry or {}
		TRB.Data.castbarTickModifiersRegistry[entry.compositeKey] = declaration.tickModifiers

		RegisterAudioCues(spec, declaration.audioCues)
		local descriptor = BuildDescriptor(spec, declaration.descriptor)
		if next(descriptor) ~= nil then
			TRB.Classes.SpecDescriptor:Declare(entry.compositeKey, descriptor)
		end
	end

	DefineBarGroupsFactory(classModule, classDef)
	TRB.Templates.ClassDefinitions[className] = classDef
	return classDef
end
