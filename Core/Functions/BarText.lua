local _, TRB = ...
local L = TRB.Localization
TRB.Functions = TRB.Functions or {}
TRB.Functions.BarText = {}

---A bar text entry's font string, with the width constraint last applied so repeat writes are skipped.
---@class TRB.Classes.BarTextFont : FontString
---@field public trbConstrainWidth number?
---@field public trbConstrainWrap boolean?

---A bar text entry's frame (TRB.Frames.textFrames) and the font string it holds.
---@class TRB.Classes.BarTextFrame : Frame
---@field public font TRB.Classes.BarTextFont # Created right after the frame

assert(type(TRB.Flavor.globalBarTextAnchorFrames) == "table", "TwintopInsanityBar: flavor has no globalBarTextAnchorFrames (Resources.lua must load from Classes.xml).")

local containerAnchorPrefix = "Container::"

-- Self-driven bar anchor keys → their bar group key. For the cast bars both the bar and its side icon
-- resolve through the same node; the Other Bars have no icon, so they map bar-only.
local castbarAnchorGroupKeys = {
	CastBar = "castbar",
	TargetCastBar = "targetCastbar",
	FocusCastBar = "focusCastbar",
	PetCastBar = "petCastbar",
	CastBarIcon = "castbar",
	TargetCastBarIcon = "targetCastbar",
	FocusCastBarIcon = "focusCastbar",
	PetCastBarIcon = "petCastbar",
	GcdBar = "gcd",
	FatigueBar = "fatigue",
	BreathBar = "breath",
	FeignDeathBar = "feignDeath",
	PetHealthBar = "petHealth",
	PetPowerBar = "petPower",
}
for _, swingKey in ipairs(TRB.Classes.BarTypeRegistry.swingBarKeys) do
	castbarAnchorGroupKeys[swingKey:gsub("^%l", string.upper) .. "Bar"] = swingKey
end
if TRB.Flavor.fiveSecondRule ~= nil then
	castbarAnchorGroupKeys.FiveSecondRuleBar = "fiveSecondRule"
end
for _, skyridingKey in ipairs(TRB.Classes.BarTypeRegistry.skyridingBarKeys) do
	castbarAnchorGroupKeys[skyridingKey:gsub("^%l", string.upper) .. "Bar"] = skyridingKey
end

-- Anchors that ride a charge bar's refilling charge, keyed like castbarAnchorGroupKeys.
local chargeRechargeAnchors = {}
if TRB.Flavor.skyriding ~= nil then
	chargeRechargeAnchors.SkyridingChargesRecharging = "skyridingCharges"
	chargeRechargeAnchors.SecondWindRecharging = "secondWind"
	for anchorKey, groupKey in pairs(chargeRechargeAnchors) do
		castbarAnchorGroupKeys[anchorKey] = groupKey
	end
end

-- The Skyriding variables (filled beside skyridingValidVars), and whether an enabled entry shows one anywhere but on a
-- Skyriding bar, where it stays visible while those bars are hidden.
local skyridingVariables = {}
local skyridingTextOffBar = false
-- The speed variables, and whether an enabled entry shows one anywhere but on a Skyriding bar. Speed has no event,
-- so that text refreshes all the time.
local speedVariables = { ["$movementSpeed"] = true }
if TRB.Flavor.skyriding ~= nil then
	speedVariables["$skyridingSpeed"] = true
end
local speedTextOffBar = false
-- Set by BuildActiveVariableSet: whether every condition using $inCombatTime is a bare check, so its text moves once a second.
local inCombatTimeWholeSeconds = false
-- The combat second the last refresh ran in, -1 before any time has passed.
local lastCombatSecond = nil
-- Filled below beside the tables they come from: the self-driven bar variables, and each satellite refresher's variables.
local selfDrivenBarVariables = {}
local refresherGroupOf = {}
-- Set by BuildActiveVariableSet: whether an enabled entry uses a self-driven variable, and per refresher group, one of its own.
local selfDrivenVarInUse = true
local refresherGroupsInUse = nil
-- Stands in for refresherGroupsInUse until the active set is built, when every refresher runs.
local ALL_REFRESHER_GROUPS = { castbar = true, petCastbar = true, targetCastbar = true, otherBars = true, pet = true, totems = true, customBars = true }

-- Which of the above keys target the side icon frame rather than the bar itself.
local castbarIconAnchors = {
	CastBarIcon = true,
	TargetCastBarIcon = true,
	FocusCastBarIcon = true,
	PetCastBarIcon = true,
}

-- Bar text anchors on the Totems bar: TotemSlot1 and up, each the node showing that slot.
local TOTEM_SLOT_ANCHOR_PATTERN = "^TotemSlot(%d+)$"
-- Bar text anchors on a bar the user added, and on a charges bar's recharging charge: the capture is the bar's key.
local USER_BAR_ANCHOR_PATTERN = "^CustomBar::(.+)$"
local USER_BAR_RECHARGING_ANCHOR_PATTERN = "^CustomBarRecharging::(.+)$"
-- Text bound to a custom bar reads that bar through these; each is rewritten per entry to the bar's own variable.
local BOUND_BAR_SUFFIXES = { "Time", "Stacks", "StacksMax" }
local UNBOUND_BAR_VARIABLES = { "$abilityTime", "$abilityStacks", "$abilityStacksMax" }
local boundBarSuffixSet = { Time = true, Stacks = true, StacksMax = true }
-- Rewritten entry text, by bar key then the text as saved.
---@type table<string, table<string, string>>
local boundTexts = {}
-- The live spec's custom bars and their bare checks, as last registered.
---@type { key: string, resolvers: table<string, fun(): boolean> }[]
local boundBars = {}
-- The bars' own variable names, and the variable list they were added to.
---@type string[]
local boundBarVariables = {}
local boundBarValues = nil
-- The lookup table the unbound names were last blanked in.
local boundWrittenLookup = nil
-- Adds the bars' variables to the live variable list; assigned beside the base resolvers.
---@type fun()
local InjectBoundBarVariables
-- Per totem slot, its name, time, and icon variables. Where slots are elements, each also answers to its element's
-- name, and those lead so the options list them (the slot names stay as unlisted aliases).
local totemElementLabels = {}
local totemElementStems = {}
if TRB.Flavor.totemElements then
	totemElementStems = { "fire", "earth", "water", "air" }
	totemElementLabels = { L["TotemElementFire"], L["TotemElementEarth"], L["TotemElementWater"], L["TotemElementAir"] }
end
local totemSlotVars = {}
-- Each slot's version as last written into which lookup table, so names and icons are rewritten only on a change.
local totemWrittenVersions = {}
local totemWrittenLookup = nil
-- Variable -> its slot, for the bare checks.
local totemVars = {}
for slot = 1, TRB.Flavor.totemElements and 4 or 8 do
	local vars = { names = {}, times = {}, icons = {} }
	local stem = totemElementStems[slot]
	if stem ~= nil then
		vars.names[1] = "$" .. stem .. "TotemName"
		vars.times[1] = "$" .. stem .. "TotemTime"
		vars.icons[1] = "#" .. stem .. "Totem"
	end
	table.insert(vars.names, "$totem" .. slot .. "Name")
	table.insert(vars.times, "$totem" .. slot .. "Time")
	table.insert(vars.icons, "#totem" .. slot)
	for _, group in ipairs({ vars.names, vars.times, vars.icons }) do
		for _, var in ipairs(group) do
			totemVars[var] = slot
		end
	end
	totemSlotVars[slot] = vars
end

---A totem slot's variables, the listed name of each first.
---@param slot integer
---@return { names: string[], times: string[], icons: string[] }?
function TRB.Functions.BarText:GetTotemSlotVariables(slot)
	return totemSlotVars[slot]
end

---What a totem slot's variables describe: its element where slots are elements, else its number.
---@param slot integer
---@param elementFormat string # Localized format taking the element's name
---@param slotFormat string # Localized format taking the slot number
---@return string
local function DescribeTotemSlot(slot, elementFormat, slotFormat)
	local element = totemElementLabels[slot]
	if element ~= nil then
		return string.format(elementFormat, element)
	end
	return string.format(slotFormat, slot)
end

---The name of a totem slot's bar text anchor, as the anchor list shows it.
---@param slot integer
---@return string
function TRB.Functions.BarText:GetTotemSlotAnchorLabel(slot)
	return DescribeTotemSlot(slot, L["BarTextAnchorTotemElement"], L["BarTextAnchorTotemSlot"])
end

---The check for a cast bar or Other Bar finishing its fade; text anchored to it then holds its last value.
---@param groupKey string # A castbarAnchorGroupKeys value
---@return fun(): boolean
local function GetFadeCheck(groupKey)
	if groupKey == "castbar" then
		return function()
			return TRB.Functions.Castbar:IsFadingOut()
		end
	elseif groupKey == "petCastbar" then
		return function()
			return TRB.Functions.PetCastbar:IsFadingOut()
		end
	elseif groupKey == "targetCastbar" or groupKey == "focusCastbar" then
		return function()
			return TRB.Functions.TargetCastbar:IsFadingOut(groupKey)
		end
	elseif TRB.Classes.BarTypeRegistry:IsSkyridingBar(groupKey) then
		return function()
			return TRB.Functions.Skyriding:IsFadingOut(groupKey)
		end
	end
	return function()
		return TRB.Functions.OtherBars:IsFadingOut(groupKey)
	end
end

-- Anchor names come from a small set of settings strings, so the per-tick lookups memoize their
-- normalized form and pattern captures (false records a pattern that did not match).
local normalizedAnchorKeys = {}
local anchorKeyMatches = {}

---An anchor name with its underscores removed, as string.gsub(key, "_", "") returns it.
---@param key string
---@return string
function TRB.Functions.BarText:NormalizeAnchorKey(key)
	local normalized = normalizedAnchorKeys[key]
	if normalized == nil then
		normalized = (string.gsub(key, "_", ""))
		normalizedAnchorKeys[key] = normalized
	end
	return normalized
end

---string.match(key, pattern) for an anchor name, up to two captures.
---@param key string
---@param pattern string
---@return string?, string?
function TRB.Functions.BarText:MatchAnchorKey(key, pattern)
	local byKey = anchorKeyMatches[pattern]
	if byKey == nil then
		byKey = {}
		anchorKeyMatches[pattern] = byKey
	end
	local result = byKey[key]
	if result == nil then
		local first, second = string.match(key, pattern)
		result = first ~= nil and { first, second } or false
		byKey[key] = result
	end
	if result then
		return result[1], result[2]
	end
	return nil, nil
end

---The custom bar an anchor name is on, and whether it is the bar's recharging charge.
---@param relativeToFrame string
---@return string? userBarKey
---@return boolean onRechargingCharge
local function GetUserBarKeyOfAnchor(relativeToFrame)
	local userBarKey = TRB.Functions.BarText:MatchAnchorKey(relativeToFrame, USER_BAR_ANCHOR_PATTERN)
	if userBarKey ~= nil then
		return userBarKey, false
	end
	userBarKey = TRB.Functions.BarText:MatchAnchorKey(relativeToFrame, USER_BAR_RECHARGING_ANCHOR_PATTERN)
	return userBarKey, userBarKey ~= nil
end

-- Anchor key -> the one entry text whose countdown the aura engine draws in place of bar text.
---@type table<string, string>
local engineTimerTexts = {}

-- Anchor key -> the engine countdown style last built for it, false for none.
---@type table<string, TRB.AuraEngineTextStyle|false>
local engineTimerStyles = {}
local engineTimerStyleVersion = 0
local engineTimerStyleFields = { "point", "x", "y", "justifyH", "font", "fallbackFont", "size", "flags", "color", "shadowColor", "shadowX", "shadowY" }

---Whether the aura engine draws this entry's countdown. 12.2 hides a Cooldown Manager buff's remaining time from
---addon code in combat, so an entry that is exactly a bar's default timer is handed to the engine there.
---@param entry TRB.Classes.Settings.DisplayTextEntry
---@return boolean
local function IsEngineDrawnEntry(entry)
	if hasanysecretcaps == nil or not entry.enabled or entry.position == nil then
		return false
	end
	local timerText = engineTimerTexts[entry.position.relativeToFrame]
	return timerText ~= nil and timerText == entry.text and TRB.Functions.AuraEngine:IsAvailable()
end

---The text an entry renders: bound to a custom bar, its $ability variables name that bar's own.
---@param entry TRB.Classes.Settings.DisplayTextEntry
---@return string?
local function ResolveEntryText(entry)
	if IsEngineDrawnEntry(entry) then
		-- The engine draws it, so the area itself stays empty.
		return ""
	end
	local text = entry.text
	local relativeToFrame = entry.position ~= nil and entry.position.relativeToFrame or nil
	if text == nil or relativeToFrame == nil then
		return text
	end
	local userBarKey = GetUserBarKeyOfAnchor(relativeToFrame)
	if userBarKey == nil then
		return text
	end
	local byText = boundTexts[userBarKey]
	if byText == nil then
		byText = {}
		boundTexts[userBarKey] = byText
	end
	local resolved = byText[text]
	if resolved == nil then
		resolved = string.gsub(text, "%$ability(%a+)", function(suffix)
			if boundBarSuffixSet[suffix] then
				return "$" .. userBarKey .. suffix
			end
			return nil
		end)
		byText[text] = resolved
	end
	return resolved
end

local function GetContainerAnchorBarGroupKey(relativeToFrame)
	if type(relativeToFrame) ~= "string" then
		return nil
	end

	return (TRB.Functions.BarText:MatchAnchorKey(relativeToFrame, "^Container::(.+)$"))
end

-- Anchor names every class module resolves to the same bar group, so an inactive spec's text can be matched without live frames.
local sharedAnchorGroupKeys = {
	Resource = "primary",
	ResourceBar = "primary",
	Health = "health",
	HealthBar = "health",
}

---The bar group a shared anchor name resolves to, or nil for a class-specific name.
---@param relativeToFrame string
---@return string?
local function GetSharedAnchorBarGroupKey(relativeToFrame)
	local groupKey = castbarAnchorGroupKeys[relativeToFrame]
	if groupKey ~= nil then
		return groupKey
	end
	if TRB.Functions.BarText:MatchAnchorKey(relativeToFrame, TOTEM_SLOT_ANCHOR_PATTERN) then
		return "totems"
	end
	local userBarKey = GetUserBarKeyOfAnchor(relativeToFrame)
	if userBarKey ~= nil then
		return userBarKey
	end
	local normalized = TRB.Functions.BarText:NormalizeAnchorKey(relativeToFrame)
	groupKey = sharedAnchorGroupKeys[normalized]
	if groupKey ~= nil then
		return groupKey
	end
	if TRB.Functions.BarText:MatchAnchorKey(normalized, "^ComboPoint%d+$") then
		return "secondary"
	end
	return nil
end

---The bar a bar text Relative to Frame name anchors to, or nil when it names no single bar.
---@param relativeToFrame string?
---@return string?
function TRB.Functions.BarText:GetAnchorBarKey(relativeToFrame)
	if relativeToFrame == nil then
		return nil
	end
	return GetSharedAnchorBarGroupKey(relativeToFrame)
end

---Whether a spec can show a bar text entry: one anchored to a bar the spec can't have stays off it.
---@param entry TRB.Classes.Settings.DisplayTextEntry
---@param classId integer?
---@param specId integer?
---@return boolean
function TRB.Functions.BarText:IsEntryInScope(entry, classId, specId)
	local barKey = self:GetAnchorBarKey(entry.position and entry.position.relativeToFrame)
	return barKey == nil or TRB.Classes.BarTypeRegistry:IsBarInScope(barKey, classId, specId)
end

local function GetContainerAnchorDefinition(classId, specId, barGroupKey)
	local specConfig = TRB.Functions.Character:GetSpecBarGroupConfig(classId, specId)
	if specConfig == nil then
		return nil
	end

	local barGroupConfig = specConfig[barGroupKey]
	if barGroupConfig == nil or (barGroupConfig.maxNodes or 1) <= 1 or barGroupConfig.allowContainerAnchor == false then
		return nil
	end

	local resourceTypeDefinition = TRB.Functions.Character:GetResourceTypeDefinition(barGroupConfig.resourceType)
	local label = resourceTypeDefinition and resourceTypeDefinition.containerLabel
	if label == nil then
		return nil
	end

	return {
		id = containerAnchorPrefix .. barGroupKey,
		label = label,
		barGroupKey = barGroupKey,
	}
end

---The spec's multi-node bar containers the bar text editor offers, in no particular order.
---@param classId integer?
---@param specId integer?
---@return table[]
function TRB.Functions.BarText:GetContainerAnchorOptions(classId, specId)
	local specConfig = TRB.Functions.Character:GetSpecBarGroupConfig(classId, specId)
	local options = {}

	if specConfig == nil then
		return options
	end

	for barGroupKey, _ in pairs(specConfig) do
		local definition = GetContainerAnchorDefinition(classId, specId, barGroupKey)
		if definition ~= nil then
			table.insert(options, definition)
		end
	end

	return options
end

---One frame a bar text entry can anchor to.
---@class TRB.Classes.BarTextAnchor
---@field public barKey string
---@field public groupKey string # screen, or the option grouping that owns the bar: spec, castbar, otherBars, petBars, skyriding
---@field public label string
---@field public frame string
---@field public segmented boolean # One of several anchors on a bar with segments, which the menus list in a submenu

---The frames a scope's bar text can anchor to, each bar's anchors together and tagged with its option grouping.
---@class TRB.Classes.BarTextAnchorCatalog
---@field public entries TRB.Classes.BarTextAnchor[]
---@field public primaryLabel string
---@field public frameByLabel table<string, string>
---@field public labelByFrame table<string, string>
---@field public groupByFrame table<string, string>
---@field public groups table<string, boolean> # The groupings with at least one anchor in this scope

---Builds the anchor catalog of a scope, in the order the bar text editor lists it.
---@param classId integer? # nil is the global scope
---@param specId integer?
---@return TRB.Classes.BarTextAnchorCatalog
function TRB.Functions.BarText:GetAnchorCatalog(classId, specId)
	local registry = TRB.Classes.BarTypeRegistry
	local frameByLabel = {}
	-- Grouped by bar key so a bar's container, nodes, and icon stay together.
	local anchorGroups = {}
	---@param barKey string
	---@param label string
	---@param frame string
	---@param isSegment boolean? # A bar's container or one of its segments, not the bar itself or its icon
	local function AddAnchorFrame(barKey, label, frame, isSegment)
		if frameByLabel[label] ~= nil then
			return
		end
		frameByLabel[label] = frame
		if anchorGroups[barKey] == nil then
			anchorGroups[barKey] = { barKey = barKey, labels = {} }
		end
		table.insert(anchorGroups[barKey].labels, label)
		if isSegment then
			anchorGroups[barKey].segmented = true
		end
	end

	local primaryLabel = TRB.Functions.Bar:GetSpecResourceBarName("primary", classId, specId) or L["MainResourceBar"]
	AddAnchorFrame("screen", L["Screen"], "UIParent")
	AddAnchorFrame("primary", primaryLabel, "Resource")
	-- Containers go in first so each leads its bar's nodes.
	for _, containerAnchor in ipairs(self:GetContainerAnchorOptions(classId, specId)) do
		AddAnchorFrame(containerAnchor.barGroupKey, containerAnchor.label, containerAnchor.id, true)
	end
	local anchorFrames
	if classId == nil then -- Global Bar Text
		anchorFrames = TRB.Flavor.globalBarTextAnchorFrames
	else
		local descriptor = TRB.Functions.Character:GetSpecDescriptor(classId, specId)
		anchorFrames = descriptor and descriptor.barTextAnchorFrames or {}
	end
	for barKey, entries in pairs(anchorFrames) do
		for _, entry in ipairs(entries) do
			AddAnchorFrame(barKey, entry.label, entry.frame, true)
		end
	end
	AddAnchorFrame("health", L["HealthBar"], "HealthBar")
	AddAnchorFrame("castbar", L["CastBar"], "CastBar")
	AddAnchorFrame("castbar", L["CastBarIcon"], "CastBarIcon")
	AddAnchorFrame("targetCastbar", L["ResourceTargetCastbar"], "TargetCastBar")
	AddAnchorFrame("targetCastbar", L["ResourceTargetCastbarIcon"], "TargetCastBarIcon")
	AddAnchorFrame("focusCastbar", L["ResourceFocusCastbar"], "FocusCastBar")
	AddAnchorFrame("focusCastbar", L["ResourceFocusCastbarIcon"], "FocusCastBarIcon")

	-- GetOtherBarKeys scopes the list, so a class-scoped bar like Feign Death only reaches its own class.
	local barRegistry = registry:GetInstance()
	for _, otherBarKey in ipairs(barRegistry:GetOtherBarKeys(classId)) do
		local otherBarDef = barRegistry:Get(otherBarKey)
		if otherBarDef ~= nil then
			AddAnchorFrame(otherBarKey, otherBarDef.displayName, otherBarKey:gsub("^%l", string.upper) .. "Bar")
		end
	end

	-- Pet bars reach the Global panel, which every spec's list merges from, and the specs with a pet.
	if classId == nil or registry:SpecHasPet(classId, specId) then
		for _, petBarKey in ipairs(registry.petBarKeys) do
			local petBarDef = barRegistry:Get(petBarKey)
			if petBarDef ~= nil then
				AddAnchorFrame(petBarKey, petBarDef.displayName, petBarKey:gsub("^%l", string.upper) .. "Bar")
			end
		end
		AddAnchorFrame("petCastbar", L["ResourcePetCastbar"], "PetCastBar")
		AddAnchorFrame("petCastbar", L["ResourcePetCastbarIcon"], "PetCastBarIcon")
	end

	-- Totem slots reach the specs with the Totems bar, and the Global panel where it has one; one anchor per slot's node.
	if registry:IsBarInScope("totems", classId, specId) then
		for slot = 1, TRB.Functions.Totems:GetSlotCount() do
			AddAnchorFrame("totems", self:GetTotemSlotAnchorLabel(slot), "TotemSlot" .. slot, true)
		end
	end

	for _, skyridingKey in ipairs(registry.skyridingBarKeys) do
		local skyridingDef = barRegistry:Get(skyridingKey)
		if skyridingDef ~= nil then
			AddAnchorFrame(skyridingKey, skyridingDef.displayName, skyridingKey:gsub("^%l", string.upper) .. "Bar")
		end
	end
	if #registry.skyridingBarKeys > 0 then
		AddAnchorFrame("skyridingCharges", L["SkyridingChargesRecharging"], "SkyridingChargesRecharging")
		AddAnchorFrame("secondWind", L["SecondWindRecharging"], "SecondWindRecharging")
	end

	-- The bars the user added to this spec.
	for _, userBarKey in ipairs(registry:GetUserBarKeys(classId, specId)) do
		local userBarDef = barRegistry:Get(userBarKey)
		AddAnchorFrame(userBarKey, string.format(L["CustomBarsAnchorLabel"], userBarDef.displayName),
			TRB.Functions.CustomBars:GetAnchorName(userBarKey))
		if userBarDef.fillsRecharge then
			AddAnchorFrame(userBarKey, string.format(L["CustomBarsRechargingAnchorLabel"], userBarDef.displayName),
				TRB.Functions.CustomBars:GetRechargingAnchorName(userBarKey))
		end
	end

	-- A group sorts by its first label; the labels within it keep the order they were added in.
	local sortedAnchorGroups = {}
	for _, group in pairs(anchorGroups) do
		sortedAnchorGroups[#sortedAnchorGroups + 1] = group
	end
	TRB.Functions.Bar:SortBarTargets(sortedAnchorGroups, function(group)
		return group.barKey, group.labels[1]
	end)
	local catalog = { entries = {}, primaryLabel = primaryLabel, frameByLabel = frameByLabel, labelByFrame = {}, groupByFrame = {}, groups = {} }
	for _, group in ipairs(sortedAnchorGroups) do
		local groupKey = group.barKey == "screen" and "screen" or registry:GetBarGroup(group.barKey, classId, specId)
		-- A spec lists a lone bar here too, such as a second resource bar, which has nothing to group.
		local segmented = group.segmented == true and #group.labels > 1
		for _, label in ipairs(group.labels) do
			local frame = frameByLabel[label]
			catalog.entries[#catalog.entries + 1] = { barKey = group.barKey, groupKey = groupKey, label = label, frame = frame, segmented = segmented }
			catalog.labelByFrame[frame] = label
			catalog.groupByFrame[frame] = groupKey
		end
		catalog.groups[groupKey] = true
	end
	return catalog
end

---Which option grouping owns an entry's anchor: screen, or the grouping of the bar it is bound to.
---A frame the catalog does not list, like a legacy name, resolves through the bar it names.
---@param entry TRB.Classes.Settings.DisplayTextEntry
---@param catalog TRB.Classes.BarTextAnchorCatalog
---@return string
function TRB.Functions.BarText:GetEntryGroupKey(entry, catalog)
	local relativeToFrame = entry.position and entry.position.relativeToFrame
	local groupKey = catalog.groupByFrame[relativeToFrame]
	if groupKey ~= nil then
		return groupKey
	end
	return TRB.Classes.BarTypeRegistry:GetBarGroup(self:GetAnchorBarKey(relativeToFrame))
end

-- Whether a spec offers a bar's container as an anchor, by class, spec, and bar group. Spec bar group
-- configurations are code data, so each answer holds for the session.
local containerAnchorValid = {}

---@param classId integer?
---@param specId integer?
---@param barGroupKey string
---@return boolean
local function HasContainerAnchor(classId, specId, barGroupKey)
	if classId == nil or specId == nil then
		return false
	end
	local bySpec = containerAnchorValid[classId]
	if bySpec == nil then
		bySpec = {}
		containerAnchorValid[classId] = bySpec
	end
	local byGroup = bySpec[specId]
	if byGroup == nil then
		byGroup = {}
		bySpec[specId] = byGroup
	end
	local valid = byGroup[barGroupKey]
	if valid == nil then
		valid = GetContainerAnchorDefinition(classId, specId, barGroupKey) ~= nil
		byGroup[barGroupKey] = valid
	end
	return valid
end

-- How an anchor name resolves. Every input comes from the name alone, so a plan never goes stale:
-- the bar groups, their nodes, and their visibility are read live on every resolve.
local ANCHOR_SCREEN = 1
local ANCHOR_TOTEM_SLOT = 2
local ANCHOR_RECHARGE = 3
local ANCHOR_SELF_DRIVEN = 4
local ANCHOR_CONTAINER = 5
local ANCHOR_CLASS = 6
-- A bar group with nothing special about it: its container, or its one node.
local ANCHOR_BAR_GROUP = 7
-- The anchors every class resolves to the one node of the same bar.
local SHARED_BAR_ANCHORS = { Resource = "primary", ResourceBar = "primary", HealthBar = "health" }

---@class TRB.Classes.BarTextAnchorPlan
---@field public kind integer # One of the ANCHOR_ kinds
---@field public groupKey string? # The bar group every kind but screen and class rides
---@field public slot integer? # The totem slot a totem slot anchor rides
---@field public wantsIcon boolean? # A self-driven anchor on the bar's side icon instead of the bar
---@field public isFading (fun(): boolean)? # Whether the self-driven bar is fading out, which holds this anchor's text

---@type table<string, TRB.Classes.BarTextAnchorPlan>
local anchorPlans = {}

---@param relativeToFrame string
---@return TRB.Classes.BarTextAnchorPlan
local function GetAnchorPlan(relativeToFrame)
	local plan = anchorPlans[relativeToFrame]
	if plan ~= nil then
		return plan
	end

	local selfDrivenKey = castbarAnchorGroupKeys[relativeToFrame]
	if relativeToFrame == "UIParent" then
		plan = { kind = ANCHOR_SCREEN }
	else
		local totemSlot = TRB.Functions.BarText:MatchAnchorKey(relativeToFrame, TOTEM_SLOT_ANCHOR_PATTERN)
		local userBarKey, onRechargingCharge = GetUserBarKeyOfAnchor(relativeToFrame)
		if totemSlot ~= nil then
			plan = { kind = ANCHOR_TOTEM_SLOT, groupKey = "totems", slot = tonumber(totemSlot) }
		elseif userBarKey ~= nil then
			plan = { kind = onRechargingCharge and ANCHOR_RECHARGE or ANCHOR_BAR_GROUP, groupKey = userBarKey }
		elseif selfDrivenKey ~= nil then
			-- Castbar is an all-spec bar not handled by any class's per-spec GetBarTextFrame; resolve it here
			-- centrally so bar text can anchor to it (or its side icon) regardless of class/spec.
			plan = {
				kind = chargeRechargeAnchors[relativeToFrame] ~= nil and ANCHOR_RECHARGE or ANCHOR_SELF_DRIVEN,
				groupKey = selfDrivenKey,
				wantsIcon = castbarIconAnchors[relativeToFrame],
			}
		elseif SHARED_BAR_ANCHORS[relativeToFrame] ~= nil then
			plan = { kind = ANCHOR_BAR_GROUP, groupKey = SHARED_BAR_ANCHORS[relativeToFrame] }
		else
			local barGroupKey = GetContainerAnchorBarGroupKey(relativeToFrame)
			if barGroupKey ~= nil then
				plan = { kind = ANCHOR_CONTAINER, groupKey = barGroupKey }
			else
				plan = { kind = ANCHOR_CLASS }
			end
		end
	end
	if selfDrivenKey ~= nil then
		plan.isFading = GetFadeCheck(selfDrivenKey)
	end
	anchorPlans[relativeToFrame] = plan
	return plan
end

---Resolves an anchor plan against the live bars.
---@param plan TRB.Classes.BarTextAnchorPlan
---@param relativeToFrame string
---@param classId integer?
---@param specId integer?
---@return Frame|nil, boolean, boolean
local function ResolveAnchorPlan(plan, relativeToFrame, classId, specId)
	local kind = plan.kind
	if kind == ANCHOR_SCREEN then
		return UIParent, true, true
	elseif kind == ANCHOR_CLASS then
		return TRB.Functions.Class:GetBarTextFrame(relativeToFrame)
	end

	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
	local barGroup = barGroups and barGroups[plan.groupKey]
	if kind == ANCHOR_TOTEM_SLOT then
		local node = barGroup and barGroup:GetNode(TRB.Functions.Totems:GetSlotNodeIndex(plan.slot --[[@as integer]]))
		if node ~= nil then
			return node:GetFrame(), true, barGroup.isVisible == true and node.isVisible == true
		end
		return nil, true, false
	end

	if kind == ANCHOR_CONTAINER then
		if not HasContainerAnchor(classId, specId, plan.groupKey --[[@as string]]) then
			return nil, false, false
		end
		if barGroup ~= nil then
			return barGroup:GetContainerFrame(), true, barGroup.isVisible
		end
		return nil, true, false
	end

	if barGroup == nil then
		return nil, true, false
	end
	if kind == ANCHOR_RECHARGE then
		local rechargeFrame = barGroup:GetChargeRechargeFrame()
		if rechargeFrame ~= nil then
			-- Shown only while a charge is actually refilling, which is what hides the text.
			return rechargeFrame, true, barGroup.isVisible and rechargeFrame:IsShown()
		end
		return nil, true, false
	end
	if barGroup.maxNodes > 1 then
		return barGroup:GetContainerFrame(), true, barGroup.isVisible
	end
	local node = barGroup:GetNode(1)
	if node == nil then
		return nil, true, false
	end
	if plan.wantsIcon then
		local iconFrame = node:GetIconFrame()
		-- The icon only shows while a spell is casting; track its live shown state, not just the group's.
		local isVisible = barGroup.isVisible and node.isVisible and iconFrame ~= nil and iconFrame:IsShown()
		return iconFrame, true, isVisible == true
	end
	return node:GetFrame(), true, barGroup.isVisible and node.isVisible
end

---@param relativeToFrame string
---@param classId integer?
---@param specId integer?
---@return Frame|nil, boolean, boolean
function TRB.Functions.BarText:GetAnchorFrame(relativeToFrame, classId, specId)
	classId = classId or TRB.Data.character.classId
	specId = specId or TRB.Data.character.specId
	return ResolveAnchorPlan(anchorPlans[relativeToFrame] or GetAnchorPlan(relativeToFrame), relativeToFrame, classId, specId)
end

---Whether the active spec's anchor is enabled and visible, as GetAnchorFrame reports it.
---@param plan TRB.Classes.BarTextAnchorPlan
---@param relativeToFrame string
---@return boolean
local function IsAnchorShown(plan, relativeToFrame)
	local kind = plan.kind
	if kind == ANCHOR_SCREEN then
		return true
	elseif kind ~= ANCHOR_CLASS then
		-- Every bar group kind resolves hidden while its group is missing or hidden.
		local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
		local barGroup = barGroups and barGroups[plan.groupKey]
		if barGroup == nil or not barGroup.isVisible then
			return false
		end
	end
	local character = TRB.Data.character
	local _, isEnabled, isVisible = ResolveAnchorPlan(plan, relativeToFrame, character.classId, character.specId)
	return (isEnabled and isVisible) and true or false
end

-- What one bar text pass does with an anchor's entries: hold their text while the bar fades out, blank it while
-- the anchor is hidden, or render it.
local ANCHOR_STATE_FADING = 1
local ANCHOR_STATE_HIDDEN = 2
local ANCHOR_STATE_SHOWN = 3

---@param frame Frame?
---@param barGroup TRB.Classes.BarGroup?
---@return boolean
local function BarGroupContainsFrame(frame, barGroup)
	if frame == nil or barGroup == nil then
		return false
	end

	if barGroup.GetContainerFrame and frame == barGroup:GetContainerFrame() then
		return true
	end

	if barGroup.GetAnchorFrame and frame == barGroup:GetAnchorFrame() then
		return true
	end

	if barGroup.GetChargeRechargeFrame and frame == barGroup:GetChargeRechargeFrame() then
		return true
	end

	if barGroup.GetNodes then
		for _, node in ipairs(barGroup:GetNodes()) do
			if node and node.GetFrame and frame == node:GetFrame() then
				return true
			end
			-- Bar text can anchor to a node's side icon frame too, so treat that as belonging to the group.
			if node and node.GetIconFrame and frame == node:GetIconFrame() then
				return true
			end
		end
	end

	return false
end

---@param barTextEntry table?
---@param barGroupKey string
---@param classId integer?
---@param specId integer?
---@return boolean
function TRB.Functions.BarText:IsEntryAnchoredToBarGroup(barTextEntry, barGroupKey, classId, specId)
	local relativeToFrame = barTextEntry and barTextEntry.position and barTextEntry.position.relativeToFrame
	if type(relativeToFrame) ~= "string" then
		return false
	end

	local containerBarGroupKey = GetContainerAnchorBarGroupKey(relativeToFrame)
	if containerBarGroupKey ~= nil then
		return containerBarGroupKey == barGroupKey
	end

	local activeClassId = TRB.Data.character.classId
	local activeSpecId = TRB.Data.character.specId
	if classId ~= nil and specId ~= nil and (classId ~= activeClassId or specId ~= activeSpecId) then
		return GetSharedAnchorBarGroupKey(relativeToFrame) == barGroupKey
	end

	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
	local barGroup = barGroups and barGroups[barGroupKey]
	if barGroup == nil then
		return false
	end

	local anchorFrame = self:GetAnchorFrame(relativeToFrame, classId, specId)
	return BarGroupContainsFrame(anchorFrame, barGroup)
end

-- Hash table for O(1) bar text cache lookups (keyed by cleanedText).
-- Declared at file scope so ClearBarTextCacheHash and GetFromBarTextCache share the same upvalue.
local barTextCacheHash = {}

-- Branch-signature render engine state, declared here so ClearBarTextCacheHash can wipe it.
-- Plans are keyed [entry text][conditional-outcome signature].
local barTextRenderPlans = {}
local barTextSignatureFns = {}
-- Consecutive render throws before an entry gives up and stays on the legacy resolver.
local maxEngineFailures = 3
-- What the bar text passes draw from; nil builds it again on the next pass, and with it what every entry last drew.
---@type TRB.Classes.BarTextDisplayList?
local displayList = nil
-- Set when the active variables change or the lookup tables are replaced, so each refresher writes everything again.
local refreshersStale = true

---Returns true if the value or color has changed for this key, indicating the
---formatted lookup string needs updating. Reuses existing prevState entries to
---avoid table allocation after initial warm-up.
---@param prevState table Memoization state table (TRB.Data.prevLookupState)
---@param key string The lookup key (e.g., "$resource")
---@param rawValue any The current raw value (used for equality comparison only)
---@param color string|table|nil The current color hex string, or a gradient row's color object (nil for uncolored variables)
---@param isSecret boolean|nil When true, the value originates from a WoW API that returns
---        "secret" numbers (e.g., UnitPower, UnitHealth). Secret numbers cannot be
---        compared or stored safely, so we always assume the value has changed.
---@return boolean changed True if the formatted lookup[key] needs rewriting
function TRB.Functions.BarText.LookupChanged(prevState, key, rawValue, color, isSecret)
	if isSecret or issecretvalue(rawValue) then
		-- Invalidate prevState so the next non-secret value is guaranteed to trigger an update
		prevState[key] = nil
		return true
	end
	local prev = prevState[key]
	if prev ~= nil and prev[1] == rawValue and prev[2] == color then
		return false
	end
	if prev == nil then
		prevState[key] = { rawValue, color }
	else
		prev[1] = rawValue
		prev[2] = color
	end
	return true
end

---Refreshes a variable that shows a plain number, if the bar text in use has it.
---@param variable string
---@param value number
---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function TRB.Functions.BarText:RefreshNumber(variable, value, lookup, lookupLogic, prevState, activeVars)
	if activeVars and not activeVars[variable] then
		return
	end
	lookupLogic[variable] = value
	if self.LookupChanged(prevState, variable, value) then
		lookup[variable] = tostring(value)
	end
end

---Marks the lookup data as dirty so the next tick will refresh all lookup variables.
---This is very cheap (a single boolean write) and should be called from any event handler
---that changes data consumed by RefreshLookupData.
function TRB.Functions.BarText:MarkLookupDirty()
	TRB.Data.lookupDirty = true
end

---Clears the lookup memoization state, forcing all variables to be recomputed on next tick.
---Also marks lookup data as dirty.
-- The pet values version last formatted into the lookup tables; nil formats again, as after a settings edit.
local petWrittenVersion = nil

function TRB.Functions.BarText:InvalidateLookupMemoization()
	TRB.Data.prevLookupState = TRB.Data.prevLookupState or {}
	wipe(TRB.Data.prevLookupState)
	petWrittenVersion = nil
	TRB.Data.lookupDirty = true
end

---Clears the bar text format cache hash. Must be called whenever TRB.Data.cache.barText
---is reassigned (spec switch, settings edit, etc.) to keep the O(1) hash in sync.
function TRB.Functions.BarText:ClearBarTextCacheHash()
	-- The hash is a local upvalue; wipe it here where it's in scope
	for k in pairs(barTextCacheHash) do barTextCacheHash[k] = nil end
	wipe(barTextRenderPlans)
	wipe(barTextSignatureFns)
	displayList = nil
end

---Scans all enabled bar text entries and builds a set of which $variable and #icon
---keys are actually referenced. This set is used by RefreshLookupData functions to
---skip computation of variables that no enabled bar text entry uses.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
function TRB.Functions.BarText:BuildActiveVariableSet(settings)
	local activeVars = {}
	local groupsInUse = {}
	local selfDrivenInUse = false
	local offBar = false
	local speedOffBar = false
	local wholeSeconds = true
	-- Per Skyriding variable, the Skyriding bars its entries ride, or "" for anywhere else.
	local skyridingAnchors = {}
	if settings ~= nil and settings.displayText ~= nil then
		local displayText = settings.displayText
		local entries = #displayText.barText
		for i = 1, entries do
			if displayText.barText[i].enabled then
				local text = ResolveEntryText(displayText.barText[i])
				if text and text ~= "" then
					for condition in string.gmatch(text, "%b{}") do
						if string.find(condition, "$inCombatTime", 1, true) and string.match(condition, "^{%s*%$inCombatTime%s*}$") == nil then
							wholeSeconds = false
						end
					end
					local position = displayText.barText[i].position
					local anchorGroupKey = position and castbarAnchorGroupKeys[position.relativeToFrame]
					local onSkyridingBar = TRB.Classes.BarTypeRegistry:IsSkyridingBar(anchorGroupKey)
					-- Extract $variable references (e.g., $resource, $eclipseTime)
					for var in string.gmatch(text, "%$[%a_][%w_]*") do
						activeVars[var] = true
						if not onSkyridingBar then
							offBar = offBar or skyridingVariables[var] == true
							speedOffBar = speedOffBar or speedVariables[var] == true
						end
						if skyridingVariables[var] then
							local anchors = skyridingAnchors[var] or {}
							anchors[onSkyridingBar and anchorGroupKey or ""] = true
							skyridingAnchors[var] = anchors
						end
					end
					-- Extract #icon references (e.g., #casting, #eclipse)
					for icon in string.gmatch(text, "#[%a_][%w_]*") do
						activeVars[icon] = true
					end
				end
			end
		end
	end
	for var in pairs(activeVars) do
		local group = refresherGroupOf[var]
		if group ~= nil then
			groupsInUse[group] = true
		end
		selfDrivenInUse = selfDrivenInUse or selfDrivenBarVariables[var] == true
	end
	refresherGroupsInUse = groupsInUse
	selfDrivenVarInUse = selfDrivenInUse
	TRB.Data.activeVariables = activeVars
	skyridingTextOffBar = offBar
	speedTextOffBar = speedOffBar
	inCombatTimeWholeSeconds = wholeSeconds
	displayList = nil
	refreshersStale = true
	-- Stats and health are formatted only when shown, so a changed set reads them again.
	local snapshotData = TRB.Data.snapshotData
	if snapshotData ~= nil then
		snapshotData.attributes.primaryRefresh = true
		snapshotData.attributes.secondaryRefresh = true
		TRB.Functions.Character:UpdateHealthValues()
	end
	TRB.Functions.Skyriding:SetBarTextUse(offBar, skyridingAnchors)
end

---Creates and returns the common bar text icons shared by all specializations, with any additional spec-specific icons appended.
---@param additionalIcons table|nil Optional array of spec-specific icon entries to append
---@return table # Combined icons table
function TRB.Functions.BarText:GetCommonIcons(additionalIcons)
	local icons = {
		{ variable = "#casting", icon = "", description = L["BarTextIconCasting"], printInSettings = true },
		{ variable = "#targetCasting", icon = "", description = L["BarTextIconTargetCasting"], printInSettings = true },
		{ variable = "#focusCasting", icon = "", description = L["BarTextIconFocusCasting"], printInSettings = true },
		{ variable = "#petCasting", icon = "", description = L["BarTextIconPetCasting"], printInSettings = true, pet = true },
		{ variable = "#item_ITEMID_", icon = "", description = L["BarTextIconCustomItem"], printInSettings = true },
		{ variable = "#spell_SPELLID_", icon = "", description = L["BarTextIconCustomSpell"], printInSettings = true },
	}
	if TRB.Flavor.skyriding ~= nil then
		for _, v in ipairs({
			{ variable = "#surgeForward", icon = "", description = L["BarTextIconSurgeForward"], printInSettings = true },
			{ variable = "#whirlingSurge", icon = "", description = L["BarTextIconWhirlingSurge"], printInSettings = true },
			{ variable = "#lightningRush", icon = "", description = L["BarTextIconLightningRush"], printInSettings = true },
			{ variable = "#secondWind", icon = "", description = L["BarTextIconSecondWind"], printInSettings = true },
			{ variable = "#thrillOfTheSkies", icon = "", description = L["BarTextIconThrillOfTheSkies"], printInSettings = true },
			{ variable = "#groundSkimming", icon = "", description = L["BarTextIconGroundSkimming"], printInSettings = true },
			{ variable = "#staticCharge", icon = "", description = L["BarTextIconStaticCharge"], printInSettings = true },
		}) do
			table.insert(icons, v)
		end
	end
	-- Totem icons, each slot's first name listed and the rest aliases.
	for slot = 1, TRB.Functions.Totems:GetSlotCount() do
		local description = DescribeTotemSlot(slot, L["BarTextIconTotemElement"], L["BarTextIconTotemSlot"])
		for i, var in ipairs(totemSlotVars[slot].icons) do
			table.insert(icons, { variable = var, icon = "", description = description, printInSettings = i == 1, totem = true })
		end
	end
	if additionalIcons then
		for _, v in ipairs(additionalIcons) do
			table.insert(icons, v)
		end
	end
	return icons
end

TRB.Functions.BarText.VariableLogicType = {
	NONE = "none",
	BOOLEAN = "boolean",
	INTEGER = "integer",
	NUMBER = "number",
	TEXT = "text",
	UNKNOWN = "unknown",
}

TRB.Functions.BarText.VariableRenderType = {
	TEXT = "text",
	LOGIC_ONLY = "logicOnly",
	ICON = "icon",
	COMMAND = "command",
	UNKNOWN = "unknown",
}

-- Display groups the bar text variables panel splits its entries into.
TRB.Functions.BarText.VariableCategory = {
	STATS = "stats",
	RESOURCES = "resources",
	ABILITIES = "abilities",
	CAST_BAR = "castBar",
	PET = "pet",
	TOTEMS = "totems",
	OTHER = "other",
	ICONS = "icons",
}

---Determines which display group a bar text variable belongs to.
---Icons are their own group; pipe commands fold into Other alongside the miscellaneous values.
---Every other group comes from the entry's own `category`, declared where the variable is defined:
---GetCommonValues stamps the shared entries, each spec's FillBarTextVariables tags its own.
---@param entry table
---@param sectionKey string
---@return string
function TRB.Functions.BarText:GetVariableCategory(entry, sectionKey)
	if sectionKey == "icons" then
		return self.VariableCategory.ICONS
	elseif sectionKey == "pipe" then
		return self.VariableCategory.OTHER
	end

	entry = entry or {}
	if type(entry.category) == "string" and entry.category ~= "" then
		return entry.category
	end

	return self.VariableCategory.ABILITIES
end

---@param variable string|nil
---@param sectionKey string
---@param entry table
---@return string
local function InferBarTextVariableLogicType(variable, sectionKey, entry)
	if sectionKey == "icons" or sectionKey == "pipe" then
		return TRB.Functions.BarText.VariableLogicType.NONE
	end

	if type(entry.logicType) == "string" and entry.logicType ~= "" then
		return entry.logicType
	end

	local variableName = string.gsub(variable or "", "^%$", "")
	variableName = string.lower(variableName)

	if variableName == "" then
		return TRB.Functions.BarText.VariableLogicType.UNKNOWN
	end

	if entry.logicOnly == true then
		return TRB.Functions.BarText.VariableLogicType.BOOLEAN
	end

	if variableName == "incombat" or variableName == "instealth" or
		string.match(variableName, "usable$") ~= nil or string.match(variableName, "ready$") ~= nil or
		string.match(variableName, "active$") ~= nil then
		return TRB.Functions.BarText.VariableLogicType.BOOLEAN
	end

	if string.match(variableName, "percent$") ~= nil or string.match(variableName, "time$") ~= nil then
		return TRB.Functions.BarText.VariableLogicType.NUMBER
	end

	if string.match(variableName, "stacks$") ~= nil or string.match(variableName, "charges$") ~= nil or
		string.match(variableName, "count$") ~= nil or string.match(variableName, "rating$") ~= nil or
		string.match(variableName, "max$") ~= nil or string.match(variableName, "maxcharges$") ~= nil or
		string.match(variableName, "remainingstacks$") ~= nil or string.match(variableName, "extensionsremaining$") ~= nil then
		return TRB.Functions.BarText.VariableLogicType.INTEGER
	end

	return TRB.Functions.BarText.VariableLogicType.NUMBER
end

---@param variable string|nil
---@param sectionKey string
---@param entry table
---@param logicType string
---@return boolean
local function InferBarTextVariableBooleanCheck(variable, sectionKey, entry, logicType)
	if entry.booleanCheck ~= nil then
		return entry.booleanCheck == true
	end

	if sectionKey == "icons" or sectionKey == "pipe" then
		return false
	end

	if entry.logicOnly == true or logicType == TRB.Functions.BarText.VariableLogicType.BOOLEAN then
		return true
	end

	local variableName = string.gsub(variable or "", "^%$", "")
	variableName = string.lower(variableName)

	if variableName == "casting" or variableName == "health" or variableName == "healthmax" or
		variableName == "healthpercent" or variableName == "absorb" or variableName == "incomingheal" or
		variableName == "gcd" then
		return true
	end

	return string.match(variableName, "time$") ~= nil or string.match(variableName, "stacks$") ~= nil or
		string.match(variableName, "charges$") ~= nil or string.match(variableName, "count$") ~= nil or
		string.match(variableName, "rating$") ~= nil or string.match(variableName, "max$") ~= nil or
		string.match(variableName, "remainingstacks$") ~= nil or string.match(variableName, "extensionsremaining$") ~= nil
end

---Normalizes an entry's declared Cooldown Manager reliance, dropping unrecognized values.
---@param entry table
---@return string? # nil when the variable declares no reliance
local function GetBarTextVariableCdmDependency(entry)
	if entry.cdm == TRB.Data.constants.cdmDependency.REQUIRED then
		return entry.cdm
	end
	return nil
end

---@param entry table
---@param sectionKey string
---@return table
function TRB.Functions.BarText:GetVariableMetadata(entry, sectionKey)
	entry = entry or {}
	sectionKey = sectionKey or "values"

	local secret = entry.secret == true
	local logicType = InferBarTextVariableLogicType(entry.variable, sectionKey, entry)

	-- Comparison operators need a real value in lookupLogic. Icons and pipe commands never write one,
	-- and secret variables write either nothing or a presence boolean -- ResolveConditionalValues also
	-- scrubs any secret that does land there to false, so comparing against one can never succeed.
	-- Booleans compare fine against their "true"/"false" literal, which is why they are not excluded.
	local comparisonUsable = entry.comparisonUsable
	if comparisonUsable == nil then
		comparisonUsable = (not secret) and logicType ~= self.VariableLogicType.NONE and
			logicType ~= self.VariableLogicType.UNKNOWN
	end

	local booleanCheck = InferBarTextVariableBooleanCheck(entry.variable, sectionKey, entry, logicType)

	local renderType = entry.renderType
	if renderType == nil then
		if sectionKey == "icons" then
			renderType = self.VariableRenderType.ICON
		elseif sectionKey == "pipe" then
			renderType = self.VariableRenderType.COMMAND
		-- Booleans render nothing unless the entry declares otherwise, so they default to logic-only.
		elseif entry.logicOnly == true or entry.renderText == false or logicType == self.VariableLogicType.BOOLEAN then
			renderType = self.VariableRenderType.LOGIC_ONLY
		else
			renderType = self.VariableRenderType.TEXT
		end
	end

	return {
		secret = secret,
		logicType = logicType,
		comparisonUsable = comparisonUsable == true,
		booleanCheck = booleanCheck == true,
		logicOnly = renderType == self.VariableRenderType.LOGIC_ONLY,
		renderType = renderType,
		cdm = GetBarTextVariableCdmDependency(entry),
	}
end

---Creates and returns the common bar text values shared by all specializations, with any additional spec-specific values appended.
---@param additionalValues table|nil Optional array of spec-specific value entries to append
---@return table # Combined values table
function TRB.Functions.BarText:GetCommonValues(additionalValues)
	local logicTypes = self.VariableLogicType
	local renderTypes = self.VariableRenderType
	-- A value that can be secret is marked on every flavor, as false where the client has no secret values.
	local secret = TRB.Flavor.secretValues
	local values = {
		-- $gcd is the one stat here that is not secret: it comes from the cached GCD duration rather
		-- than haste math, precisely so it stays usable in comparisons (see UpdateSecondaryStatsSnapshot).
		{ variable = "$gcd", description = L["BarTextVariableGcd"], printInSettings = true, color = false },
		-- The flavor's stat variables are spliced in after $gcd below.

		{ variable = "$health", description = L["BarTextVariable_health"], printInSettings = true, color = false, secret = secret, logicType = logicTypes.INTEGER },
		{ variable = "$healthMax", description = L["BarTextVariable_healthMax"], printInSettings = true, color = false, secret = secret, logicType = logicTypes.INTEGER },
		{ variable = "$healthPercent", description = L["BarTextVariable_healthPercent"], printInSettings = true, color = false, secret = secret },
		{ variable = "$absorb", description = L["BarTextVariable_absorb"], printInSettings = true, color = false, secret = secret, logicType = logicTypes.INTEGER },
		{ variable = "$incomingHeal", description = L["BarTextVariable_incomingHeal"], printInSettings = true, color = false, secret = secret, logicType = logicTypes.INTEGER },
		{ variable = "$healAbsorb", description = L["BarTextVariable_healAbsorb"], printInSettings = true, color = false, secret = secret, logicType = logicTypes.INTEGER },

		-- Booleans default to logic-only (they'd render nothing); this one reads out as "true"/"false"
		-- text, so both types are stated rather than inferred.
		{ variable = "$inCombat", description = L["BarTextVariableInCombat"], printInSettings = true, color = false, category = self.VariableCategory.OTHER,
			logicType = logicTypes.BOOLEAN, renderType = renderTypes.TEXT },
		{ variable = "$inCombatTime", description = L["BarTextVariableInCombatTime"], printInSettings = true, color = false, category = self.VariableCategory.OTHER },
		{ variable = "$movementSpeed", description = L["BarTextVariableMovementSpeed"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.OTHER,
			logicType = logicTypes.INTEGER, booleanCheck = true },

		-- Player cast bar. A bare check gates on the cast being in progress (see castbarTimerVars).
		-- $castSpellName is the one entry here with no lookupLogic value, so it cannot be compared.
		{ variable = "$castTime", description = L["BarTextVariableCastTime"], printInSettings = true, color = false, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$castTimeRemaining", description = L["BarTextVariableCastTimeRemaining"], printInSettings = true, color = false, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$castLatency", description = L["BarTextVariableCastLatency"], printInSettings = true, color = false, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$castLatencyMs", description = L["BarTextVariableCastLatencyMs"], printInSettings = true, color = false, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$castPushback", description = L["BarTextVariableCastPushback"], printInSettings = true, color = false, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$castSpellName", description = L["BarTextVariableCastSpellName"], printInSettings = true, color = false, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.TEXT, booleanCheck = true, comparisonUsable = false },
		{ variable = "$castSpellId", description = L["BarTextVariableCastSpellId"], printInSettings = true, color = false, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.INTEGER, booleanCheck = true },
		{ variable = "$castInterruptible", description = L["BarTextVariableCastInterruptible"], printInSettings = true, color = false, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.BOOLEAN, renderType = renderTypes.TEXT, booleanCheck = true },
		{ variable = "$castUninterruptible", description = L["BarTextVariableCastUninterruptible"], printInSettings = true, color = false, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.BOOLEAN, renderType = renderTypes.TEXT, booleanCheck = true },

		-- Target/Focus cast bars. Values may be secret (enemy casts), so they are display-only: nothing
		-- reaches lookupLogic. A bare check on any of them resolves to "is that unit casting?" instead.
		{ variable = "$targetCastingSpellName", description = L["BarTextVariableTargetCastSpellName"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.TEXT, booleanCheck = true },
		{ variable = "$targetCastTime", description = L["BarTextVariableTargetCastTime"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$targetCastTimeRemaining", description = L["BarTextVariableTargetCastTimeRemaining"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$focusCastingSpellName", description = L["BarTextVariableFocusCastSpellName"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.TEXT, booleanCheck = true },
		{ variable = "$focusCastTime", description = L["BarTextVariableFocusCastTime"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$focusCastTimeRemaining", description = L["BarTextVariableFocusCastTimeRemaining"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.CAST_BAR, booleanCheck = true },

		-- Pet cast bar, which runs on the player cast bar's model: its values are plain, so they compare like the player's.
		{ variable = "$petCastTime", description = L["BarTextVariablePetCastTime"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$petCastTimeRemaining", description = L["BarTextVariablePetCastTimeRemaining"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$petCastPushback", description = L["BarTextVariablePetCastPushback"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.CAST_BAR, booleanCheck = true },
		{ variable = "$petCastSpellName", description = L["BarTextVariablePetCastSpellName"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.TEXT, booleanCheck = true, comparisonUsable = false },
		{ variable = "$petCastSpellId", description = L["BarTextVariablePetCastSpellId"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.INTEGER, booleanCheck = true },
		{ variable = "$petCastInterruptible", description = L["BarTextVariablePetCastInterruptible"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.BOOLEAN, renderType = renderTypes.TEXT, booleanCheck = true },
		{ variable = "$petCastUninterruptible", description = L["BarTextVariablePetCastUninterruptible"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.CAST_BAR,
			logicType = logicTypes.BOOLEAN, renderType = renderTypes.TEXT, booleanCheck = true },

		-- Other Bars timers. A bare check gates on that bar's timer running (see otherBarsVars).
		-- The GCD's seconds come from a DurationObject whose values are secret in restricted content, so
		-- those two are display-only. The mirror timers report plain numbers and can be compared.
		{ variable = "$gcdDuration", description = L["BarTextVariableGcdDuration"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.OTHER, booleanCheck = true },
		{ variable = "$gcdDurationRemaining", description = L["BarTextVariableGcdDurationRemaining"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.OTHER, booleanCheck = true },
		{ variable = "$fatigueDuration", description = L["BarTextVariableFatigueDuration"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
		{ variable = "$fatigueDurationRemaining", description = L["BarTextVariableFatigueDurationRemaining"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
		{ variable = "$breathDuration", description = L["BarTextVariableBreathDuration"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
		{ variable = "$breathDurationRemaining", description = L["BarTextVariableBreathDurationRemaining"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },

		-- Pet bars. Health and power are secret in restricted content, so they are display-only; a bare
		-- check on one resolves to "is a pet out?" instead. $petState reads out as text and can be compared.
		{ variable = "$petName", description = L["BarTextVariablePetName"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.PET,
			logicType = logicTypes.TEXT, booleanCheck = true },
		{ variable = "$petState", description = L["BarTextVariablePetState"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.PET,
			logicType = logicTypes.TEXT, renderType = renderTypes.TEXT },
		{ variable = "$petHealth", description = L["BarTextVariablePetHealth"], printInSettings = true, pet = true, color = false, secret = secret, category = self.VariableCategory.PET, booleanCheck = true },
		{ variable = "$petHealthMax", description = L["BarTextVariablePetHealthMax"], printInSettings = true, pet = true, color = false, secret = secret, category = self.VariableCategory.PET, booleanCheck = true },
		{ variable = "$petHealthPercent", description = L["BarTextVariablePetHealthPercent"], printInSettings = true, pet = true, color = false, secret = secret, category = self.VariableCategory.PET, booleanCheck = true },
		{ variable = "$petResource", description = L["BarTextVariablePetResource"], printInSettings = true, pet = true, color = false, secret = secret, category = self.VariableCategory.PET, booleanCheck = true },
		{ variable = "$petResourceMax", description = L["BarTextVariablePetResourceMax"], printInSettings = true, pet = true, color = false, secret = secret, category = self.VariableCategory.PET, booleanCheck = true },
		{ variable = "$petResourcePercent", description = L["BarTextVariablePetResourcePercent"], printInSettings = true, pet = true, color = false, secret = secret, category = self.VariableCategory.PET, booleanCheck = true },
		{ variable = "$petResourceName", description = L["BarTextVariablePetResourceName"], printInSettings = true, pet = true, color = false, category = self.VariableCategory.PET,
			logicType = logicTypes.TEXT, booleanCheck = true },
	}
	-- Totems, after the pet. Names and times can be secret in combat (secretValues), so they are display-only; a
	-- bare check on one resolves to "is that slot's totem up?" instead. Each slot's first name is listed, the rest aliases.
	for slot = 1, TRB.Functions.Totems:GetSlotCount() do
		local vars = totemSlotVars[slot]
		local nameDescription = DescribeTotemSlot(slot, L["BarTextVariableTotemElementName"], L["BarTextVariableTotemSlotName"])
		local timeDescription = DescribeTotemSlot(slot, L["BarTextVariableTotemElementTime"], L["BarTextVariableTotemSlotTime"])
		for i, var in ipairs(vars.names) do
			table.insert(values, { variable = var, description = nameDescription, printInSettings = i == 1, totem = true, color = false, secret = secret,
				category = self.VariableCategory.TOTEMS, logicType = logicTypes.TEXT, booleanCheck = true })
		end
		for i, var in ipairs(vars.times) do
			table.insert(values, { variable = var, description = timeDescription, printInSettings = i == 1, totem = true, color = false, secret = secret,
				category = self.VariableCategory.TOTEMS, booleanCheck = true })
		end
	end
	-- What a custom bar tracks, for text bound to that bar. A cooldown's time and a charge count can be secret, so
	-- they are display-only; a bare check on one resolves to "is the bar active?" instead.
	local boundBarDescriptions = { L["BarTextVariableAbilityTime"], L["BarTextVariableAbilityStacks"], L["BarTextVariableAbilityStacksMax"] }
	for index, var in ipairs(UNBOUND_BAR_VARIABLES) do
		table.insert(values, { variable = var, description = boundBarDescriptions[index], printInSettings = true, color = false, secret = secret,
			category = self.VariableCategory.ABILITIES, booleanCheck = true })
	end
	-- Swing bars follow Breath, where the flavor has them. Plain seconds, so they can be compared.
	if TRB.Flavor.swingTimers then
		local swingValues = {
			{ variable = "$mainHandSwingDuration", description = L["BarTextVariableMainHandSwingDuration"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$mainHandSwingDurationRemaining", description = L["BarTextVariableMainHandSwingDurationRemaining"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$offHandSwingDuration", description = L["BarTextVariableOffHandSwingDuration"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$offHandSwingDurationRemaining", description = L["BarTextVariableOffHandSwingDurationRemaining"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$rangedSwingDuration", description = L["BarTextVariableRangedSwingDuration"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$rangedSwingDurationRemaining", description = L["BarTextVariableRangedSwingDurationRemaining"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$rangedSwingReadyRemaining", description = L["BarTextVariableRangedSwingReadyRemaining"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$mainHandLocale", description = L["BarTextVariableMainHandLocale"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, logicType = logicTypes.TEXT, booleanCheck = true },
			{ variable = "$offHandLocale", description = L["BarTextVariableOffHandLocale"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, logicType = logicTypes.TEXT, booleanCheck = true },
			{ variable = "$rangedLocale", description = L["BarTextVariableRangedLocale"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, logicType = logicTypes.TEXT, booleanCheck = true },
		}
		local insertAt = #values + 1
		for index, v in ipairs(values) do
			if v.variable == "$breathDurationRemaining" then
				insertAt = index + 1
				break
			end
		end
		for offset, v in ipairs(swingValues) do
			table.insert(values, insertAt + offset - 1, v)
		end
	end
	-- The Five Second Rule follows the GCD. Plain seconds, so they can be compared.
	if TRB.Flavor.fiveSecondRule ~= nil then
		local insertAt = #values + 1
		for index, v in ipairs(values) do
			if v.variable == "$gcdDurationRemaining" then
				insertAt = index + 1
				break
			end
		end
		table.insert(values, insertAt, { variable = "$fiveSecondRuleDuration", description = L["BarTextVariableFiveSecondRuleDuration"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true })
		table.insert(values, insertAt + 1, { variable = "$fiveSecondRuleDurationRemaining", description = L["BarTextVariableFiveSecondRuleDurationRemaining"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true })
	end
	-- Skyriding bars, where the flavor has them. A bare check on a time asks whether it is running.
	if TRB.Flavor.skyriding ~= nil then
		for _, v in ipairs({
			{ variable = "$skyridingSpeed", description = L["BarTextVariableSkyridingSpeed"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.OTHER,
				logicType = logicTypes.INTEGER, booleanCheck = true },
			{ variable = "$skyridingCharges", description = L["BarTextVariableSkyridingCharges"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.OTHER,
				logicType = logicTypes.INTEGER, booleanCheck = true },
			{ variable = "$skyridingChargesMax", description = L["BarTextVariableSkyridingChargesMax"], printInSettings = true, color = false, category = self.VariableCategory.OTHER,
				logicType = logicTypes.INTEGER, booleanCheck = true },
			{ variable = "$skyridingChargeTime", description = L["BarTextVariableSkyridingChargeTime"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$whirlingSurgeTime", description = L["BarTextVariableWhirlingSurgeTime"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$secondWindCharges", description = L["BarTextVariableSecondWindCharges"], printInSettings = true, color = false, secret = secret, category = self.VariableCategory.OTHER,
				logicType = logicTypes.INTEGER, booleanCheck = true },
			{ variable = "$secondWindChargesMax", description = L["BarTextVariableSecondWindChargesMax"], printInSettings = true, color = false, category = self.VariableCategory.OTHER,
				logicType = logicTypes.INTEGER, booleanCheck = true },
			{ variable = "$secondWindTime", description = L["BarTextVariableSecondWindTime"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
			{ variable = "$thrillOfTheSkies", description = L["BarTextVariableThrillOfTheSkies"], printInSettings = true, color = false, category = self.VariableCategory.OTHER,
				logicType = logicTypes.BOOLEAN, booleanCheck = true },
			{ variable = "$groundSkimming", description = L["BarTextVariableGroundSkimming"], printInSettings = true, color = false, category = self.VariableCategory.OTHER,
				logicType = logicTypes.BOOLEAN, booleanCheck = true },
			{ variable = "$staticChargeStacks", description = L["BarTextVariableStaticChargeStacks"], printInSettings = true, color = false, category = self.VariableCategory.OTHER,
				logicType = logicTypes.INTEGER, booleanCheck = true },
			{ variable = "$staticChargeTime", description = L["BarTextVariableStaticChargeTime"], printInSettings = true, color = false, category = self.VariableCategory.OTHER, booleanCheck = true },
		}) do
			table.insert(values, v)
		end
	end
	-- Flavor stats follow $gcd; the first variable of each is listed in the options, the rest are aliases.
	local statIndex = 1
	for _, stat in ipairs(TRB.Flavor.stats) do
		for i, variable in ipairs(stat.variables) do
			statIndex = statIndex + 1
			table.insert(values, statIndex, {
				variable = variable, description = L[stat.descriptionKey], printInSettings = i == 1, color = false, secret = stat.secret,
				logicType = stat.integer and logicTypes.INTEGER or nil, booleanCheck = stat.booleanCheck,
			})
		end
	end
	-- Any shared value not explicitly categorized above is a stat.
	for _, v in ipairs(values) do
		if v.category == nil then
			v.category = self.VariableCategory.STATS
		end
	end
	if additionalValues then
		for _, v in ipairs(additionalValues) do
			table.insert(values, v)
		end
	end
	return values
end

---Sets the text on a bar text frame's font string via a protected call wrapper
---@param frame TRB.Classes.BarTextFrame The bar text frame containing a .font FontString
---@param text string The text to display
local function TryUpdateText(frame, text)
	frame.font:SetText(text)
end

---Applies (or clears) the per-entry text width constraint on a bar text font string.
---When the entry opts in and isn't bound to Screen, the font is clamped to a percentage
---of the bound frame's width and truncated with an ellipsis; otherwise it auto-sizes.
---Memoized on the font so it can be called every refresh (to track live bound-bar resizes)
---without redundant SetWidth calls, which would force text relayout each tick.
---@param font TRB.Classes.BarTextFont The bar text font string
---@param entry table The bar text entry (DisplayTextEntry)
---@param relativeToFrame Frame? The frame the entry is bound to
local function ApplyBarTextWidthConstraint(font, entry, relativeToFrame)
	local targetWidth = 0
	local wrap = true
	if entry.constrainToParent and relativeToFrame ~= nil and relativeToFrame ~= UIParent then
		local frameWidth = relativeToFrame:GetWidth() or 0
		local maxWidth = frameWidth * ((entry.maxWidthPercent or 100) / 100)
		if maxWidth > 0 then
			targetWidth = maxWidth
			wrap = false
		end
	end

	if font.trbConstrainWidth ~= targetWidth or font.trbConstrainWrap ~= wrap then
		font.trbConstrainWidth = targetWidth
		font.trbConstrainWrap = wrap
		font:SetWordWrap(wrap)
		font:SetWidth(targetWidth)
	end
end

---Scans the input string for logic symbols and returns their positions and levels
---@param input string
---@return table
local function ScanForLogicSymbols(input)
	local returnTable = {
		all = {}
	}

	if input == nil or string.len(input) == 0 then
		return returnTable
	end

	local a, b, c, d, e, e_1, e_2, e_3, f, g, h, i, j, k, k_1, l, m, n, o, p, q, r, s, t
	local _
	local currentLevel = 0
	local currentParenthesisLevel = 0
	local min
	local index = 0

	local all = {}
	local ins = {}

	local endLength = (string.len(input) + 1)

	local currentPosition = 0
	while currentPosition <= string.len(input) do
		a, _ = string.find(input, "{", currentPosition)
		b, _ = string.find(input, "}", currentPosition)
		c, _ = string.find(input, "%[", currentPosition) --Escape because this isn't regex
		d, _ = string.find(input, "]", currentPosition)
		e, _ = string.find(input, "||", currentPosition)
		e_1, _ = string.find(input, "|n", currentPosition)
		e_2, _ = string.find(input, "|c", currentPosition)
		e_3, _ = string.find(input, "|r", currentPosition)
		f, _ = string.find(input, "&", currentPosition)
		g, _ = string.find(input, "!", currentPosition)
		h, _ = string.find(input, "%$", currentPosition) --Escape because this isn't regex
		i, _ = string.find(input, "%(", currentPosition) --Escape because this isn't regex
		j, _ = string.find(input, ")", currentPosition)
		k, _ = string.find(input, "==", currentPosition)
		k_1, _ = string.find(input, "=", currentPosition)
		l, _ = string.find(input, "~=", currentPosition)
		m, _ = string.find(input, ">=", currentPosition)
		n, _ = string.find(input, "<=", currentPosition)
		o, _ = string.find(input, ">", currentPosition)
		p, _ = string.find(input, "<", currentPosition)
		q, _ = string.find(input, "+", currentPosition)
		r, _ = string.find(input, "-", currentPosition)
		s, _ = string.find(input, "*", currentPosition)
		t, _ = string.find(input, "/", currentPosition)


		a = a or endLength
		b = b or endLength
		c = c or endLength
		d = d or endLength
		e = e or endLength
		e_1 = e_1 or endLength
		e_2 = e_2 or endLength
		e_3 = e_3 or endLength
		f = f or endLength
		g = g or endLength
		h = h or endLength
		i = i or endLength
		j = j or endLength
		k = k or endLength
		k_1 = k_1 or endLength
		l = l or endLength
		m = m or endLength
		n = n or endLength
		o = o or endLength
		p = p or endLength
		q = q or endLength
		r = r or endLength
		s = s or endLength
		t = t or endLength

		if e == e_1 or e == e_2 or e == e_3 then
			e = endLength
		end

		min = math.min(a, b, c, d, e, f, g, h, i, j, k, k_1, l, m, n, o, p, q, r, s, t)
		index = index + 1

		if min <= string.len(input) then
			ins.position = min
			ins.level = currentLevel
			ins.parenthesisLevel = currentParenthesisLevel
			ins.index = index

			if min == a then
				currentLevel = currentLevel + 1
				currentParenthesisLevel = currentParenthesisLevel + 1
				ins.level = currentLevel
				ins.parenthesisLevel = currentParenthesisLevel
				ins.symbol = "{"
				currentPosition = a + 1
			elseif min == b then
				currentLevel = currentLevel - 1
				currentParenthesisLevel = currentParenthesisLevel - 1
				ins.symbol = "}"
				currentPosition = b + 1
			elseif min == c then
				currentLevel = currentLevel + 1
				currentParenthesisLevel = currentParenthesisLevel + 1
				ins.level = currentLevel
				ins.parenthesisLevel = currentParenthesisLevel
				ins.symbol = "["
				currentPosition = c + 1
			elseif min == d then
				currentLevel = currentLevel - 1
				currentParenthesisLevel = currentParenthesisLevel - 1
				ins.symbol = "]"
				currentPosition = d + 1
			elseif min == e then
				ins.symbol = "|"
				currentPosition = e + 1
			elseif min == f then
				ins.symbol = "&"
				currentPosition = f + 1
			elseif min == g then
				ins.symbol = "!"
				currentPosition = g + 1
			elseif min == h then
				ins.symbol = "$"
				currentPosition = h + 1
			elseif min == i then
				currentParenthesisLevel = currentParenthesisLevel + 1
				ins.parenthesisLevel = currentParenthesisLevel
				ins.symbol = "("
				currentPosition = i + 1
			elseif min == j then
				ins.symbol = ")"
				currentParenthesisLevel = currentParenthesisLevel - 1
				currentPosition = j + 1
			elseif min == k then
				ins.symbol = "=="
				currentPosition = k + 2
			elseif min == l then
				ins.symbol = "~="
				currentPosition = l + 2
			elseif min == m then
				ins.symbol = ">="
				currentPosition = m + 2
			elseif min == n then
				ins.symbol = "<="
				currentPosition = n + 2
			elseif min == k_1 then
				ins.symbol = "="
				currentPosition = k_1 + 1
			elseif min == o then
				ins.symbol = ">"
				currentPosition = o + 1
			elseif min == p then
				ins.symbol = "<"
				currentPosition = p + 1
			elseif min == q then
				ins.symbol = "+"
				currentPosition = q + 1
			elseif min == r then
				ins.symbol = "-"
				currentPosition = r + 1
			elseif min == s then
				ins.symbol = "*"
				currentPosition = s + 1
			elseif min == t then
				ins.symbol = "/"
				currentPosition = t + 1
			else -- Something went wrong. Break for safety
				currentPosition = string.len(input) + 1
				break
			end

			table.insert(all, {
				position = ins.position,
				level = ins.level,
				parenthesisLevel = ins.parenthesisLevel,
				index = ins.index,
				symbol = ins.symbol
			})
		else
			currentPosition = string.len(input) + 1
			break
		end
	end
	returnTable.all = all

	return returnTable
end

---Finds the next symbol index in the table
---@param t table
---@param symbol string
---@param notSymbol boolean?
---@param minIndex number
---@param maxIndex number?
---@param minPosition number?
---@param maxPosition number?
---@return table|nil
local function FindNextSymbolIndex(t, symbol, notSymbol, minIndex, maxIndex, minPosition, maxPosition)
	if t == nil or symbol == nil then
		return nil
	end

	local len = #t
	if len == 0 then
		return nil
	end

	minIndex = minIndex or 0
	minPosition = minPosition or 0
	notSymbol = notSymbol or false
	maxIndex = maxIndex or t[len].index
	maxPosition = maxPosition or t[len].position

	for k, _ in ipairs(t) do
		if t[k] ~= nil and
			((t[k].symbol == symbol and not notSymbol) or (t[k].symbol ~= symbol and notSymbol)) and
			t[k].index >= minIndex and
			t[k].index <= maxIndex and
			t[k].position >= minPosition and
			t[k].position <= maxPosition then
			return t[k]
		end
	end
	return nil
end

---Finds the next symbol level in the table
---@param t table
---@param symbol string
---@param minIndex number
---@param level number
---@return table|nil
local function FindNextSymbolLevel(t, symbol, minIndex, level)
	if t == nil or symbol == nil or level == nil or level < 0 then
		return nil
	end

	minIndex = minIndex or 0

	local len = #t

	if len > 0 then
		for k, _ in ipairs(t) do
			if t[k] ~= nil and t[k].level ~= nil and t[k].index >= minIndex and t[k].symbol == symbol and t[k].level == level then
				return t[k]
			end
		end
	end
	return nil
end

---Gets the symbols cache for the input string
---@param inputString string
---@return table
local function GetFromSymbolsCache(inputString)
	if TRB.Data.cache.symbols[inputString] == nil then
		TRB.Data.cache.symbols[inputString] = ScanForLogicSymbols(inputString)
	end

	return TRB.Data.cache.symbols[inputString]
end

---Converts the supplied string into a table of text and logic blocks
---@param input string
---@return table
local function CreateBarTextTree(input)
    local inputLength = #input

	local returnText = {
		symbols = GetFromSymbolsCache(input),
		barText = {}
	}

    if inputLength == 0 then
        return returnText
    end

    local p = 0
    local indexOffset = 0
    local positionOffset = 0
    local lastIndex = indexOffset

    while p <= inputLength do
        local nextOpenIf = FindNextSymbolIndex(returnText.symbols.all, '{', nil, lastIndex)
        if nextOpenIf then
            local matchedCloseIf = FindNextSymbolLevel(returnText.symbols.all, '}', nextOpenIf.index + 1, nextOpenIf.level)

            if nextOpenIf.position - positionOffset > p then
                table.insert(returnText.barText, string.sub(input, p, nextOpenIf.position - positionOffset - 1))
                p = nextOpenIf.position - positionOffset
            end

            if matchedCloseIf and matchedCloseIf.symbol == '}' and matchedCloseIf.level == nextOpenIf.level then -- no weird nesting of if logic, which is unsupported
                local nextOpenResult = FindNextSymbolLevel(returnText.symbols.all, '[', matchedCloseIf.index + 1, nextOpenIf.level)

                if nextOpenResult and nextOpenResult.symbol == '[' and matchedCloseIf.position - positionOffset + 1 == nextOpenResult.position - positionOffset then -- no weird spacing/nesting
                    local nextCloseResult = FindNextSymbolLevel(returnText.symbols.all, ']', nextOpenResult.index, nextOpenResult.level)
                    if nextCloseResult then
                        local hasElse = false
                        local elseOpenResult = FindNextSymbolLevel(returnText.symbols.all, '[', nextCloseResult.index, nextOpenResult.level)
                        local elseCloseResult

                        if elseOpenResult and elseOpenResult.position - positionOffset == nextCloseResult.position - positionOffset + 1 then
                            elseCloseResult = FindNextSymbolLevel(returnText.symbols.all, ']', elseOpenResult.index, nextOpenResult.level)
                            if elseCloseResult then
                                -- We have if/else
                                hasElse = true
                            end
                        end

                        local logicString = string.trim(string.sub(input, nextOpenIf.position - positionOffset + 1, matchedCloseIf.position - positionOffset - 1))

						local trueText = string.sub(input, nextOpenResult.position - positionOffset + 1, nextCloseResult.position - positionOffset - 1)

						local innerReturnText = {
							logic = logicString,
							logicVariables = {},
							processedLogicStrings = {},
							trueResult = CreateBarTextTree(trueText),
							symbols = GetFromSymbolsCache(logicString)
						}
						
						local s = 1
						local lastLogicIndex = 0
						local logicLength = #logicString
						while s <= logicLength do
							local nextVariable = FindNextSymbolIndex(innerReturnText.symbols.all, '$', nil, lastLogicIndex)
							if nextVariable then
								local nextSymbol = FindNextSymbolIndex(innerReturnText.symbols.all, '$', true, nextVariable.index)
								local variableEnd = logicLength
			
								if nextSymbol then
									variableEnd = nextSymbol.position - 1
								end
			
								local var = string.trim(string.gsub(string.sub(innerReturnText.logic, nextVariable.position, variableEnd), " ", ""))
								local beforeVar = string.trim(string.sub(innerReturnText.logic, s, nextVariable.position - 1))
								local prevSymbol = FindNextSymbolIndex(innerReturnText.symbols.all, '$', true, nextVariable.index - 1, nextVariable.index, nil, nil)
								local nextNextSymbol = FindNextSymbolIndex(innerReturnText.symbols.all, '$', true, nextVariable.index + 1, nextVariable.index + 1, nil, nil)
								local pSymbol = "{"
								local nSymbol = "}"
			
								if prevSymbol then
									pSymbol = prevSymbol.symbol
								end
								if nextNextSymbol then
									nSymbol = nextNextSymbol.symbol
								end
			
								table.insert(innerReturnText.logicVariables, {
									variable = var,
									beforeVar = beforeVar,
									beforeVarIsNot = string.sub(beforeVar, #beforeVar) == "!",
									beforeVarIsNotSubString = string.sub(beforeVar, 0, #beforeVar - 1),
									prevSymbol = pSymbol,
									nextSymbol = nSymbol,
									variableEnd = variableEnd
								})

								s = variableEnd + 1
								lastLogicIndex = nextVariable.index + 1
							else
								s = logicLength + 2
							end
						end

						if elseOpenResult and elseCloseResult then
							local falseText = string.sub(input, elseOpenResult.position - positionOffset + 1, elseCloseResult.position - positionOffset - 1)
							innerReturnText.falseResult = CreateBarTextTree(falseText)
						end

						table.insert(returnText.barText, innerReturnText)

                        if elseCloseResult ~= nil and hasElse == true then
                            p = elseCloseResult.position - positionOffset + 1
                            lastIndex = elseCloseResult.index
                        else
                            p = nextCloseResult.position - positionOffset + 1
                            lastIndex = nextCloseResult.index
                        end
					else -- TRUE result block doesn't close, no matching ]
                        table.insert(returnText.barText, string.sub(input, p, nextOpenResult.position - positionOffset))
                        p = nextOpenResult.position - positionOffset + 1
                        lastIndex = nextOpenResult.index
                    end
				else -- Dump all of the previous "if" stuff verbatim
                    table.insert(returnText.barText, string.sub(input, p, matchedCloseIf.position - positionOffset))
                    p = matchedCloseIf.position - positionOffset + 1
                    lastIndex = matchedCloseIf.index
                end
			elseif matchedCloseIf then --nextCloseIf.position+1 is not [
                table.insert(returnText.barText, string.sub(input, p, matchedCloseIf.position - positionOffset))
                p = matchedCloseIf.position - positionOffset + 1
                lastIndex = matchedCloseIf.index
			else -- End of string
                table.insert(returnText.barText, string.sub(input, p, -1))
                p = inputLength + 1
            end
        else
            table.insert(returnText.barText, string.sub(input, p))
            p = inputLength
            break
        end
    end

    return returnText
end

---Gets the bar text tree cache for the input string
---@param input string
---@return table
local function GetFromBarTextTreeCache(input)
	if TRB.Data.cache.barTextTree[input] == nil then
		TRB.Data.cache.barTextTree[input] = CreateBarTextTree(input)
	end

	return TRB.Data.cache.barTextTree[input]
end


---Builds the normalized Lua expression template and positional variable bindings for a
---conditional node. Shared by the interpreted compiler and the entry codegen.
---@param node table A conditional node from the bar text tree
---@return string templateString
---@return table varInfos
---@return integer varCount
local function BuildConditionalTemplate(node)
	local templateParts = {}
	local varInfos = {}
	local varCount = 0
	local s = 1
	local index = 1

	while s <= #node.logic do
		local nextVariable = node.logicVariables[index]
		if nextVariable then
			varCount = varCount + 1
			local paramName = "v" .. varCount

			-- Pre-compute whether this variable occurrence should use lookupLogic values
			-- (numeric context) vs IsValidVariableForSpec (boolean context), based on
			-- the surrounding symbols which are fixed at parse time.
			local useLookupLogic = nextVariable.prevSymbol ~= "!" and
				((nextVariable.prevSymbol ~= "{" and nextVariable.prevSymbol ~= "|" and nextVariable.prevSymbol ~= "&" and nextVariable.prevSymbol ~= "(") or
				 (nextVariable.nextSymbol ~= "}" and nextVariable.nextSymbol ~= "|" and nextVariable.nextSymbol ~= "&" and nextVariable.nextSymbol ~= ")"))

			varInfos[varCount] = {
				variable = nextVariable.variable,
				useLookupLogic = useLookupLogic
			}

			if nextVariable.beforeVarIsNot then
				table.insert(templateParts, " ")
				table.insert(templateParts, nextVariable.beforeVarIsNotSubString)
				table.insert(templateParts, " (not ")
				table.insert(templateParts, paramName)
				table.insert(templateParts, ") ")
			else
				table.insert(templateParts, " ")
				table.insert(templateParts, nextVariable.beforeVar)
				table.insert(templateParts, " ")
				table.insert(templateParts, paramName)
			end

			s = nextVariable.variableEnd + 1
			index = index + 1
		else
			local remainder = string.trim(string.sub(node.logic, s))
			table.insert(templateParts, " ")
			table.insert(templateParts, remainder)
			s = #node.logic + 2
		end
	end

	local templateString = table.concat(templateParts)

	-- Apply operator normalizations
	templateString = string.lower(templateString)
	templateString = string.gsub(templateString, "%(%)", "")
	templateString = string.gsub(templateString, "=", "==")
	templateString = string.gsub(templateString, "!==", "!=")
	templateString = string.gsub(templateString, "~==", "~=")
	templateString = string.gsub(templateString, ">==", ">=")
	templateString = string.gsub(templateString, "<==", "<=")
	templateString = string.gsub(templateString, "===", "==")
	templateString = string.gsub(templateString, "!=", "~=")
	templateString = string.gsub(templateString, "!", " not ")
	templateString = string.gsub(templateString, "&", " and ")
	templateString = string.gsub(templateString, "||", " or ")

	return templateString, varInfos, varCount
end

---Builds "function(v1,...) return ( <template> ) end" source for a conditional template.
---@param templateString string
---@param varCount integer
---@return string
local function BuildConditionalFunctionSource(templateString, varCount)
	local paramList = {}
	for i = 1, varCount do
		paramList[i] = "v" .. i
	end
	local paramString = table.concat(paramList, ",")
	return "function(" .. paramString .. ") return (" .. templateString .. ") end"
end

---Compiles a conditional expression node into a reusable Lua function.
---The compiled function accepts variable values as positional arguments, eliminating
---the need to rebuild the expression string and call loadstring() every frame.
---@param node table A conditional node from the bar text tree
---@return table compiledExpression { fn, varCount, varInfos } or { invalid = true }
local function CompileConditionalExpression(node)
	local templateString, varInfos, varCount = BuildConditionalTemplate(node)
	local chunk = loadstring("return " .. BuildConditionalFunctionSource(templateString, varCount))
	if chunk then
		local ok, evalFn = pcall(chunk)
		if ok and type(evalFn) == "function" then
			return {
				fn = evalFn,
				varCount = varCount,
				varInfos = varInfos
			}
		end
	end

	return { invalid = true }
end

---Resolves the current values for a compiled expression's variables
---@param compiledExpr table The compiledExpression table with varInfos
---@return table args Array of resolved values in parameter order
local function ResolveConditionalValues(compiledExpr)
	-- Reuse the args table stored on compiledExpr to avoid per-tick allocation
	local args = compiledExpr.args
	if args == nil then
		args = {}
		compiledExpr.args = args
	end
	for i = 1, compiledExpr.varCount do
		local info = compiledExpr.varInfos[i]
		local val
		-- A logic value wins when it is set, so the validator only answers when there is none.
		local logicValue = info.useLookupLogic and TRB.Data.lookupLogic[info.variable] or nil
		if issecretvalue(logicValue) then
			val = false
		elseif logicValue then
			val = logicValue
		else
			val = TRB.Functions.Class:IsValidVariableForSpec(info.variable)
		end
		args[i] = val
	end
	return args
end

-- Reusable buffer stack for RemoveInvalidVariablesFromBarText to avoid per-call table allocation.
-- Stack depth handles recursive calls (conditional true/false branches).
local rivBufferStack = {}
local rivBufferDepth = 0

---Removes invalid variables from the bar text represented within the tree.
---Conditional expressions are compiled to reusable Lua functions on first evaluation,
---then re-evaluated each frame by passing current values as arguments — avoiding
---per-frame string building, operator normalization, and loadstring() compilation.
---@param tree table
---@return string
local function RemoveInvalidVariablesFromBarText(tree)
	if tree == nil or tree.barText == nil then
		return ""
	end

	local barText = tree.barText
	local barTextLen = #barText

	-- Fast path: single-element tree with a plain string (very common for true/false branches)
	if barTextLen == 1 and type(barText[1]) == "string" then
		return barText[1]
	end

	-- Acquire a buffer from the stack (or create one)
	rivBufferDepth = rivBufferDepth + 1
	local returnText = rivBufferStack[rivBufferDepth]
	if returnText == nil then
		returnText = {}
		rivBufferStack[rivBufferDepth] = returnText
	end
	local rtLen = 0

	for idx = 1, barTextLen do
		local v = barText[idx]
		if type(v) == "string" then
			rtLen = rtLen + 1
			returnText[rtLen] = v
		else
			-- Compile the expression template on first evaluation of this node
			if v.compiledExpression == nil then
				v.compiledExpression = CompileConditionalExpression(v)
			end

			local processResult
			local ce = v.compiledExpression

			if ce.invalid then
				processResult = "INVALID"
			else
				local args = ResolveConditionalValues(ce)
				local ok, result = pcall(ce.fn, unpack(args, 1, ce.varCount))
				if not ok then
					processResult = "INVALID"
				elseif result == true or result then
					processResult = "TRUE"
				elseif v.falseResult then
					processResult = "FALSE"
				else
					processResult = "NONE"
				end
			end

			if processResult == "INVALID" then-- Something went wrong, show the error text instead
				rtLen = rtLen + 1
				returnText[rtLen] = L["BarTextInvalidIfElseLogic"]
			elseif processResult == "TRUE" then
				rtLen = rtLen + 1
				returnText[rtLen] = RemoveInvalidVariablesFromBarText(v.trueResult)
			elseif processResult == "FALSE" then
				rtLen = rtLen + 1
				returnText[rtLen] = RemoveInvalidVariablesFromBarText(v.falseResult)
			end
		end
	end

	-- Clear trailing stale entries and release buffer back to stack
	for i = rtLen + 1, #returnText do
		returnText[i] = nil
	end
	local result = table.concat(returnText, "", 1, rtLen)
	rivBufferDepth = rivBufferDepth - 1
    return result
end

---Adds the input to the bar text cache
---@param input string
---@return table
local function AddToBarTextCache(input)
	local barTextVariables = TRB.Data.barTextVariables
	-- A spec without a pet leaves the pet variables as plain text, like any other spec's variable; likewise totems.
	local character = TRB.Data.character
	local hasPet = TRB.Classes.BarTypeRegistry:SpecHasPet(character.classId, character.specId)
	local hasTotems = TRB.Classes.BarTypeRegistry:SpecHasTotems(character.classId, character.specId)
	local iconEntries = #barTextVariables.icons
	local valueEntries = #barTextVariables.values
	local pipeEntries = #barTextVariables.pipe
	local percentEntries = #barTextVariables.percent
	local returnText = ""
	local returnVariables = {}
	local p = 0
	local infinity = 0
	local barTextValuesVars = barTextVariables.values
	table.sort(barTextValuesVars,
		function(a, b)
			return string.len(a.variable) > string.len(b.variable)
		end)
	local barTextIconsVars = barTextVariables.icons
	table.sort(barTextIconsVars,
		function(a, b)
			return string.len(a.variable) > string.len(b.variable)
		end)
	
	--Only loop through this while we're not at the end of the string AND we haven't done 1000 checks. This is a sanity checker to prevent an infinite run for some reason!
	while p <= string.len(input) and infinity < 1000 do
		infinity = infinity + 1
		local a, b, c, d, z, z1
		local match = false
		a, _ = string.find(input, "#", p)
		b, _ = string.find(input, "%$", p)
		c, _ = string.find(input, "|", p)
		d, _ = string.find(input, "%%", p)
		if a ~= nil and (b == nil or a < b) and (c == nil or a < c) and (d == nil or a < d) then
			if string.sub(input, a+1, a+6) == "spell_" then
				z, z1 = string.find(input, "_", a+7)
				if z ~= nil then
					local iconName = string.sub(input, a, z)
					local spellId = string.sub(input, a+7, z-1)
					local spellInfo = C_Spell.GetSpellInfo(spellId) --[[@as SpellInfo]]

					if spellInfo.iconID ~= nil then
						match = true
						if p ~= a then
							returnText = returnText .. string.sub(input, p, a-1)
						end

						returnText = returnText .. "%s"
						TRB.Data.lookup[iconName] = string.format("|T%s:0|t", spellInfo.iconID)
						table.insert(returnVariables, iconName)
						p = z1 + 1
					end
				end
			elseif string.sub(input, a+1, a+5) == "item_" then
				z, z1 = string.find(input, "_", a+6)
				if z ~= nil then
					local iconName = string.sub(input, a, z)
					local itemId = string.sub(input, a+6, z-1)
					local _, icon
					_, _, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemId)

					if icon ~= nil then
						match = true
						if p ~= a then
							returnText = returnText .. string.sub(input, p, a-1)
						end

						returnText = returnText .. "%s"
						TRB.Data.lookup[iconName] = string.format("|T%s:0|t", icon)
						table.insert(returnVariables, iconName)
						p = z1 + 1
					end
				end
			else
				for x = 1, iconEntries do
					z, z1 = string.find(input, barTextIconsVars[x].variable, a-1)
					if z ~= nil and z == a and (hasPet or not barTextIconsVars[x].pet) and (hasTotems or not barTextIconsVars[x].totem) then
						match = true
						if p ~= a then
							returnText = returnText .. string.sub(input, p, a-1)
						end

						returnText = returnText .. "%s"
						table.insert(returnVariables, barTextIconsVars[x].variable)

						p = z1 + 1
						break
					end
				end
			end
		elseif b ~= nil and (c == nil or b < c) and (d == nil or b < d) then
			for x = 1, valueEntries do
				z, z1 = string.find(input, barTextValuesVars[x].variable, b-1)
				if z ~= nil and z == b and (hasPet or not barTextValuesVars[x].pet) and (hasTotems or not barTextValuesVars[x].totem) then
					match = true
					if p ~= b then
						returnText = returnText .. string.sub(input, p, b-1)
					end

					returnText = returnText .. "%s"
					table.insert(returnVariables, barTextValuesVars[x].variable)

					if barTextValuesVars[x].color == true then
						returnText = returnText .. "%s"
						table.insert(returnVariables, "color")
					end

					p = z1 + 1
					break
				end
			end
		elseif c ~= nil and (d == nil or c < d) then
			for x = 1, pipeEntries do
				z, z1 = string.find(input, barTextVariables.pipe[x].variable, c-1)
				if z ~= nil and z == c then
					match = true

					if p == 0 then --Prevent weird newline issues
						returnText = " "
					end

					if p ~= c then
						returnText = returnText .. string.sub(input, p, c-1)
					end

					returnText = returnText .. "%s"
					table.insert(returnVariables, barTextVariables.pipe[x].variable)
					p = z1 + 1
				end
			end
		elseif d ~= nil then
			for x = 1, percentEntries do
				z, z1 = string.find(input, barTextVariables.percent[x].variable, d-1)
				if z ~= nil and z == d then
					match = true
					if p ~= d then
						returnText = returnText .. string.sub(input, p, d-1)
					end

					returnText = returnText .. "%s"
					table.insert(returnVariables, barTextVariables.percent[x].variable)

					p = z1 + 1
					break
				end
			end
		else
			returnText = returnText .. string.sub(input, p, -1)
			p = string.len(input) + 1
			match = true
		end

		if match == false then
			returnText = returnText .. string.sub(input, p, p)
			p = p + 1
		end
	end

	local barTextCacheEntry = {}
	barTextCacheEntry.cleanedText = input
	barTextCacheEntry.stringFormat = returnText
	barTextCacheEntry.variables = returnVariables

	table.insert(TRB.Data.cache.barText, barTextCacheEntry)
	return barTextCacheEntry
end

---Gets the bar text cache for the input string
---@param barText string
---@return table
local function GetFromBarTextCache(barText)
	local cached = barTextCacheHash[barText]
	if cached then
		return cached
	end

	local result = AddToBarTextCache(barText)
	barTextCacheHash[barText] = result
	return result
end

-- Reusable buffer for GetReturnText to avoid allocating a new table every call
local mappingBuffer = {}

---Gets the return text after processing the input text
---@param inputText table
---@return string
local function GetReturnText(inputText)
	local lookup = TRB.Data.lookup
	lookup["color"] = inputText.color
	inputText.text = RemoveInvalidVariablesFromBarText(GetFromBarTextTreeCache(inputText.text))

	local cache = GetFromBarTextCache(inputText.text)
	local cachedTextVariableLength = #cache.variables

	-- Reuse the shared mapping buffer; clear previous entries
	local mapping = mappingBuffer
	local mappingLen = 0

	if cachedTextVariableLength > 0 then
		for y = 1, cachedTextVariableLength do
			mappingLen = mappingLen + 1
			mapping[mappingLen] = lookup[cache.variables[y]]
		end
	end

	-- Nil out any stale entries beyond current length
	for i = mappingLen + 1, #mapping do
		mapping[i] = nil
	end

	if mappingLen > 0 then
		_, inputText.text = pcall(string.format, cache.stringFormat, unpack(mapping, 1, mappingLen))
	elseif string.len(cache.stringFormat) > 0 then
		inputText.text = cache.stringFormat
	else
		inputText.text = ""
	end

	return inputText.color .. inputText.text
end

-- Reusable buffer for building conditional-outcome signatures without allocation.
local signatureBuffer = {}

---Walks the tree evaluating only taken conditionals, appending one outcome char per node
---("T"/"F"/"I") so the branch combination can key a cached render plan. Outcomes must stay identical to
---EmitTreeSignatureSource; "F" absorbs a missing falseResult because that is a static property of a node.
---@param tree table
---@param len integer Current signature buffer length
---@return integer len
local function AppendTreeSignature(tree, len)
	if tree == nil or tree.barText == nil then
		return len
	end
	local barText = tree.barText
	for idx = 1, #barText do
		local v = barText[idx]
		if type(v) ~= "string" then
			if v.compiledExpression == nil then
				v.compiledExpression = CompileConditionalExpression(v)
			end
			local ce = v.compiledExpression
			local outcome
			if ce.invalid then
				outcome = "I"
			else
				local args = ResolveConditionalValues(ce)
				local ok, result = pcall(ce.fn, unpack(args, 1, ce.varCount))
				if not ok then
					outcome = "I"
				elseif result == true or result then
					outcome = "T"
				else
					outcome = "F"
				end
			end
			len = len + 1
			signatureBuffer[len] = outcome
			if outcome == "T" then
				len = AppendTreeSignature(v.trueResult, len)
			elseif outcome == "F" and v.falseResult ~= nil then
				len = AppendTreeSignature(v.falseResult, len)
			end
		end
	end
	return len
end

-- Conditionals per entry are capped so numeric signatures (2 bits each) stay exact integers.
local maxSignatureNodes = 26

---Emits signature-walk source for one tree level: inline arg fetch, secret sanitize, expression
---eval (pcall only when the expression can raise) and branch dispatch accumulating a base-4 sig.
---@param tree table
---@param out table Body lines
---@param preamble table Hoisted expression function definitions
---@param indent string
---@param k integer Next node index
---@return integer|nil k Next node index, or nil when the entry cannot be compiled
local function EmitTreeSignatureSource(tree, out, preamble, indent, k)
	if tree == nil or tree.barText == nil then
		return k
	end
	local barText = tree.barText
	for idx = 1, #barText do
		local v = barText[idx]
		if type(v) ~= "string" then
			if k >= maxSignatureNodes then
				return nil
			end
			local addT = string.format("%.0f", 1 * 4 ^ k)
			local addF = string.format("%.0f", 2 * 4 ^ k)
			local addI = string.format("%.0f", 3 * 4 ^ k)
			local templateString, varInfos, varCount = BuildConditionalTemplate(v)
			local exprSource = BuildConditionalFunctionSource(templateString, varCount)
			if loadstring("return " .. exprSource) == nil then
				-- Statically invalid logic always resolves to the INVALID outcome.
				out[#out + 1] = indent .. "sig = sig + " .. addI
				k = k + 1
			else
				local argNames = {}
				for i = 1, varCount do
					local info = varInfos[i]
					local an = "a" .. k .. "_" .. i
					argNames[i] = an
					local validatorCall = "Class:IsValidVariableForSpec(" .. string.format("%q", info.variable) .. ")"
					if info.useLookupLogic then
						-- A logic value wins when it is set, so the validator only runs when there is none.
						local ln = "l" .. k .. "_" .. i
						out[#out + 1] = indent .. "local " .. ln .. " = logic[" .. string.format("%q", info.variable) .. "]"
						out[#out + 1] = indent .. "local " .. an
						out[#out + 1] = indent .. "if issecretvalue(" .. ln .. ") then " .. an .. " = false elseif " .. ln .. " then " .. an .. " = " .. ln .. " else " .. an .. " = " .. validatorCall .. " end"
					else
						out[#out + 1] = indent .. "local " .. an .. " = " .. validatorCall
					end
				end
				-- Pure boolean expressions cannot raise, so they inline without pcall.
				local safe = true
				for token in string.gmatch(templateString, "[^%s%(%)]+") do
					if token ~= "and" and token ~= "or" and token ~= "not" and string.match(token, "^v%d+$") == nil then
						safe = false
						break
					end
				end
				local nextIndent = indent .. "\t"
				local rName = "r" .. k
				if safe then
					local inlined = string.gsub(templateString, "v(%d+)", "a" .. k .. "_%1")
					out[#out + 1] = indent .. "local " .. rName .. " = (" .. inlined .. ")"
					out[#out + 1] = indent .. "if " .. rName .. " then"
				else
					-- Hoisted names are indexed by preamble position, not by k: true/false subtrees
					-- share slot numbers, and these all land in the same chunk-level scope.
					local eName = "e" .. (#preamble + 1)
					preamble[#preamble + 1] = "local " .. eName .. " = " .. exprSource
					local callArgs = varCount > 0 and (", " .. table.concat(argNames, ", ")) or ""
					out[#out + 1] = indent .. "local ok" .. k .. ", " .. rName .. " = pcall(" .. eName .. callArgs .. ")"
					out[#out + 1] = indent .. "if not ok" .. k .. " then"
					out[#out + 1] = nextIndent .. "sig = sig + " .. addI
					out[#out + 1] = indent .. "elseif " .. rName .. " then"
				end
				out[#out + 1] = nextIndent .. "sig = sig + " .. addT
				-- Branches are mutually exclusive and slot k already records which one ran, so both
				-- subtrees start at k + 1 and the parent resumes past the deeper of the two.
				local kTrue = EmitTreeSignatureSource(v.trueResult, out, preamble, nextIndent, k + 1)
				if kTrue == nil then
					return nil
				end
				out[#out + 1] = indent .. "else"
				out[#out + 1] = nextIndent .. "sig = sig + " .. addF
				local kFalse = k + 1
				if v.falseResult ~= nil then
					kFalse = EmitTreeSignatureSource(v.falseResult, out, preamble, nextIndent, k + 1)
					if kFalse == nil then
						return nil
					end
				end
				out[#out + 1] = indent .. "end"
				k = kTrue > kFalse and kTrue or kFalse
			end
		end
	end
	return k
end

---Compiles an entry's tree into a signature closure. Returns 0 for trees with no conditionals,
---or nil when codegen is not possible (the interpreted walk handles those).
---@param tree table
---@return function|integer|nil
local function CompileEntrySignatureFn(tree)
	local out = {}
	local preamble = {}
	local count = EmitTreeSignatureSource(tree, out, preamble, "\t", 0)
	if count == nil then
		return nil
	end
	if count == 0 then
		return 0
	end
	local src = "local issecretvalue, pcall = issecretvalue, pcall\n"
		.. table.concat(preamble, "\n") .. (#preamble > 0 and "\n" or "")
		.. "return function(Class, logic)\nlocal sig = 0\n"
		.. table.concat(out, "\n")
		.. "\nreturn sig\nend"
	local chunk = loadstring(src)
	if chunk == nil then
		return nil
	end
	local ok, fn = pcall(chunk)
	if ok and type(fn) == "function" then
		return fn
	end
	return nil
end

-- The value last drawn when it was secret, which no later value equals.
local SECRET_VALUE = {}
-- The lookup entries that hold one string for the session.
local CONSTANT_VARIABLES = { ["||n"] = true, ["||c"] = true, ["||r"] = true, ["%%"] = true }

---What an entry is drawing: the plan its conditions chose, and the values that filled it in.
---@class TRB.Classes.BarTextRenderState
---@field public sigText string? # The text the fields below belong to, with colorCode
---@field public colorCode string?
---@field public sigFn (fun(class: table, lookupLogic: table): string|integer)|integer|false|nil # 0 for a text without conditions, false for one that failed to compile
---@field public signature string|integer|nil # What the conditions last came to
---@field public bindings table<table, TRB.Classes.BarTextBinding>? # By plan
---@field public binding TRB.Classes.BarTextBinding? # The one last drawn

---A lookup value an entry shows.
---@class TRB.Classes.BarTextWatchedValue
---@field public var string
---@field public slot integer # Its format argument
---@field public record TRB.Classes.BarTextRenderState # The entry showing it
---@field public drawn any # What it last drew, or SECRET_VALUE

---What one entry draws from one plan: the format's arguments, and the values among them that can change.
---@class TRB.Classes.BarTextBinding
---@field public stringFormat string
---@field public count integer # How many arguments the format takes
---@field public args any[]
---@field public watched TRB.Classes.BarTextWatchedValue[]

---@param state TRB.Classes.BarTextRenderState
---@param plan table
---@return TRB.Classes.BarTextBinding
local function BindPlan(state, plan)
	local lookup = TRB.Data.lookup
	local args, watched = {}, {}
	for slot, var in ipairs(plan.variables) do
		if var == "color" then
			args[slot] = state.colorCode
		elseif CONSTANT_VARIABLES[var] and lookup[var] ~= nil then
			args[slot] = lookup[var]
		else
			watched[#watched + 1] = { var = var, slot = slot, record = state }
		end
	end
	return { stringFormat = plan.stringFormat, count = #plan.variables, args = args, watched = watched }
end

---Whether a value an entry shows differs from what it last drew. A secret can't be compared, so it always does.
---@param watched TRB.Classes.BarTextWatchedValue[]
---@return boolean
local function HasChangedValue(watched)
	local lookup = TRB.Data.lookup
	for i = 1, #watched do
		local item = watched[i]
		local value = lookup[item.var]
		if issecretvalue(value) or item.drawn ~= value then
			return true
		end
	end
	return false
end

---Formats an entry's text from the values its binding shows, remembering them as drawn.
---@param state TRB.Classes.BarTextRenderState
---@return string # Can be secret
local function FormatEntryText(state)
	local lookup = TRB.Data.lookup
	local binding = state.binding --[[@as TRB.Classes.BarTextBinding]]
	local args, watched = binding.args, binding.watched
	for i = 1, #watched do
		local item = watched[i]
		local value = lookup[item.var]
		if issecretvalue(value) then
			item.drawn = SECRET_VALUE
		else
			item.drawn = value
		end
		args[item.slot] = value
	end
	local outputText = binding.stringFormat
	if binding.count > 0 then
		local _
		_, outputText = pcall(string.format, outputText, unpack(args, 1, binding.count))
	end
	return state.colorCode .. outputText
end

---Renders one bar text entry via the signature-keyed plan cache. Plans are built once by the
---legacy resolver so their skeletons match it exactly; after that a tick only re-reads the
---plan's variable values and skips the format entirely when nothing changed.
---@param state TRB.Classes.BarTextRenderState What the entry last drew
---@param text string The entry's raw bar text
---@param colorCode string The "|cAARRGGBB" default color prefix
---@param force boolean True bypasses the unchanged-skip
---@return boolean rendered False when unchanged and not forced
---@return string? output The formatted text, which can be secret
local function RenderBarTextEntry(state, text, colorCode, force)
	local signature
	-- Signatures come from the text, and bindings from the text and the color.
	if state.sigText ~= text or state.colorCode ~= colorCode then
		if state.sigText ~= text then
			state.sigFn = nil
			state.sigText = text
		end
		state.colorCode = colorCode
		state.bindings = {}
		state.binding = nil
	end
	local sigFn = state.sigFn
	if sigFn == nil then
		sigFn = barTextSignatureFns[text]
		if sigFn == nil then
			sigFn = CompileEntrySignatureFn(GetFromBarTextTreeCache(text))
			if sigFn == nil then
				sigFn = false
			end
			barTextSignatureFns[text] = sigFn
		end
		state.sigFn = sigFn
	end
	if sigFn == 0 then
		signature = 0
	elseif sigFn ~= false then
		signature = sigFn(TRB.Functions.Class, TRB.Data.lookupLogic)
	else
		-- Interpreted fallback for entries codegen cannot handle.
		local len = AppendTreeSignature(GetFromBarTextTreeCache(text), 0)
		signature = len == 0 and "" or table.concat(signatureBuffer, "", 1, len)
	end

	local plans = barTextRenderPlans[text]
	if plans == nil then
		plans = {}
		barTextRenderPlans[text] = plans
	end
	local plan = plans[signature]
	if plan == nil then
		plan = GetFromBarTextCache(RemoveInvalidVariablesFromBarText(GetFromBarTextTreeCache(text)))
		plans[signature] = plan
	end

	state.signature = signature
	local binding = state.bindings[plan]
	if binding == nil then
		binding = BindPlan(state, plan)
		state.bindings[plan] = binding
	end
	if state.binding ~= binding then
		state.binding = binding
	elseif not force and not HasChangedValue(binding.watched) then
		return false
	end
	return true, FormatEntryText(state)
end

-- $inCombat's text by combat state; anything else falls back to tostring, as before.
local inCombatTexts = { [true] = "true", [false] = "false" }
-- What the shared values were last written from, and into which tables; speed is false before its first write.
local baseWritten = { lookup = nil, lookupLogic = nil, stats = nil, health = nil, speed = false, combatSecond = nil }

-- "%.Nf" strings memoized by precision so per-tick refreshes skip rebuilding them.
local precisionFormatCache = {}
local function GetPrecisionFormat(precision)
	local fmt = precisionFormatCache[precision]
	if fmt == nil then
		fmt = "%." .. precision .. "f"
		precisionFormatCache[precision] = fmt
	end
	return fmt
end

-- Unit descriptors for RefreshTargetCastbarLookupData, hoisted with precomputed variable names so
-- the per-tick refresh allocates nothing.
local targetCastbarLookupUnits = {
	{ modelKey = "targetCastbar", nameVar = "$targetCastingSpellName", timeVar = "$targetCastTime", remVar = "$targetCastTimeRemaining", iconVar = "#targetCasting" },
	{ modelKey = "focusCastbar", nameVar = "$focusCastingSpellName", timeVar = "$focusCastTime", remVar = "$focusCastTimeRemaining", iconVar = "#focusCasting" },
}

-- Idle short-circuit state for the castbar/other-bars refreshers: their idle writes are constants,
-- so an idle refresher runs one final blanking pass (or the initial one) and then skips entirely.
-- The cast bars the player cast bar's model drives, with their variable names and idle latches. The pet
-- has no latency, and its icon is its own variable rather than #casting.
local castbarLookupUnits = {
	{ modelKey = "castbar", time = "$castTime", remaining = "$castTimeRemaining", latency = "$castLatency", latencyMs = "$castLatencyMs",
		pushback = "$castPushback", spellName = "$castSpellName", spellId = "$castSpellId", interruptible = "$castInterruptible",
		uninterruptible = "$castUninterruptible", wasActive = true, written = {} },
	{ modelKey = "petCastbar", time = "$petCastTime", remaining = "$petCastTimeRemaining", pushback = "$petCastPushback",
		spellName = "$petCastSpellName", spellId = "$petCastSpellId", interruptible = "$petCastInterruptible",
		uninterruptible = "$petCastUninterruptible", icon = "#petCasting", wasActive = true, written = {} },
}
local targetCastbarLookupWasActive = true
local otherBarsLookupWasActive = true
local petLookupWasActive = true
local totemLookupWasActive = true
local skyridingLookupWasActive = true

---The satellite refreshers whose variables an enabled entry uses: all of them until the active set is built. A skipped
---one leaves its latch alone, so its idle values stay accurate for when an entry uses them again.
---@return table<string, boolean> # By refresherGroupOf value
local function GetRefreshersInUse()
	if TRB.Data.activeVariables == nil or refresherGroupsInUse == nil then
		return ALL_REFRESHER_GROUPS
	end
	return refresherGroupsInUse
end

---Refreshes one cast bar's lookup variables from its model. Its pushback formats with latencyPrecision when
---the bar has latency, and with durationPrecision when it does not.
---@param unit table # A castbarLookupUnits entry
---@param settings TRB.Classes.Settings.SpecializationSettingsBase?
local function RefreshCastbarUnitLookupData(unit, settings)
	local castbar = TRB.Data[unit.modelKey]
	local isActive = castbar ~= nil and castbar:IsActive()
	if not isActive and not unit.wasActive then
		return
	end
	unit.wasActive = isActive
	local lookup, lookupLogic = TRB.Data.lookup, TRB.Data.lookupLogic
	---@type TRB.Classes.Settings.CastbarBar?
	local castbarSettings = settings and settings.bars and settings.bars[unit.modelKey]
	local castTimePrecision = castbarSettings and castbarSettings.castTimePrecision or 1
	local durationPrecision = castbarSettings and castbarSettings.durationPrecision or 1
	local latencyPrecision = castbarSettings and castbarSettings.latencyPrecision or 1
	if unit.icon ~= nil then
		lookup[unit.icon] = ""
	end

	local castTime, castRemaining, castLatency, castPushback = 0, 0, 0, 0
	local castSpellName, castSpellId = "", 0
	local isCasting, notInterruptible = false, false
	if isActive then
		local _, remaining, duration = castbar:GetProgress()
		isCasting = true
		notInterruptible = castbar.notInterruptible == true
		castTime = duration or 0
		castRemaining = remaining or 0
		castLatency = castbar.latency or 0
		castPushback = castbar.pushback or 0
		if castbar.spell then
			castSpellName = castbar.displayName or castbar.spell.name or ""
			castSpellId = castbar.spell.id or 0
			-- Source of truth for #casting: the castbar caches spell data for EVERY cast/channel/empower,
			-- so while a cast is active it drives #casting. The resource-prediction snapshot only fills its
			-- icon for resource-relevant spells, which is why #casting was blank for most abilities. When the
			-- castbar is idle/disabled, #casting keeps the snapshot fallback set in RefreshLookupDataBase.
			if castbar.spell.icon and castbar.spell.icon ~= "" then
				lookup[unit.icon or "#casting"] = castbar.spell.icon
			end
		end
		-- Bulk crafting merge: append the craft progress so $castSpellName reads "Recipe Name 3 / 10".
		if castbar.tradeskill and castbar.tradeskillTotal > 1 then
			local progress = string.format("%d / %d", castbar:GetTradeskillIndex(), castbar.tradeskillTotal)
			castSpellName = castSpellName ~= "" and (castSpellName .. " " .. progress) or progress
		end
	end
	lookup[unit.remaining] = castTime > 0 and string.format(GetPrecisionFormat(castTimePrecision), castRemaining) or ""
	lookupLogic[unit.remaining] = castRemaining

	-- Everything else holds through a cast, so it is written only when one of its inputs changes.
	local written = unit.written
	if written.lookup == lookup and written.castTime == castTime
		and written.pushback == castPushback and written.latency == castLatency and written.spellName == castSpellName
		and written.spellId == castSpellId and written.isCasting == isCasting and written.notInterruptible == notInterruptible
		and written.durationPrecision == durationPrecision and written.latencyPrecision == latencyPrecision then
		return
	end
	written.lookup = lookup
	written.castTime, written.pushback, written.latency = castTime, castPushback, castLatency
	written.spellName, written.spellId = castSpellName, castSpellId
	written.isCasting, written.notInterruptible = isCasting, notInterruptible
	written.durationPrecision, written.latencyPrecision = durationPrecision, latencyPrecision

	local durationFormat, latencyFormat = GetPrecisionFormat(durationPrecision), GetPrecisionFormat(latencyPrecision)
	local pushbackFormat = unit.latency ~= nil and latencyFormat or durationFormat
	lookup[unit.time] = castTime > 0 and string.format(durationFormat, castTime) or ""
	lookup[unit.pushback] = castTime > 0 and string.format(pushbackFormat, castPushback) or ""
	lookup[unit.spellName] = castSpellName
	lookup[unit.spellId] = castTime > 0 and tostring(castSpellId) or ""
	-- With nothing casting BOTH read false, rather than $castInterruptible being vacuously true.
	local interruptible = isCasting and not notInterruptible
	local uninterruptible = isCasting and notInterruptible
	lookup[unit.interruptible] = tostring(interruptible)
	lookup[unit.uninterruptible] = tostring(uninterruptible)
	lookupLogic[unit.time] = castTime
	lookupLogic[unit.pushback] = castPushback
	lookupLogic[unit.spellId] = castSpellId
	-- Stored as strings, matching how $inCombat feeds the conditional engine.
	lookupLogic[unit.interruptible] = tostring(interruptible)
	lookupLogic[unit.uninterruptible] = tostring(uninterruptible)
	if unit.latency ~= nil then
		lookup[unit.latency] = castTime > 0 and string.format(latencyFormat, castLatency) or ""
		lookup[unit.latencyMs] = castTime > 0 and string.format("%d", math.floor(castLatency * 1000 + 0.5)) or ""
		lookupLogic[unit.latency] = castLatency
		lookupLogic[unit.latencyMs] = castLatency * 1000
	end
end

---Refreshes ONLY the player and pet cast bar lookup variables (cast/channel/empower) from their dedicated
---models (TRB.Data.castbar, TRB.Data.petCastbar) — deliberately independent of snapshotData.casting, which is
---the resource-prediction path. Values default to empty/zero when nothing is casting. Called from
---RefreshLookupDataBase so castbar variables flow through the single, shared bar text render pipeline.
---Timers format with each bar's own precision settings (independent of the shared timer precision):
---the remaining time uses castTimePrecision, the total uses durationPrecision, and the player's
---$castLatency/$castPushback use latencyPrecision. All values are seconds ($castLatencyMs is whole milliseconds).
---@param settings TRB.Classes.Settings.SpecializationSettingsBase? # Active spec settings (for the bars' precision fields)
---@param inUse table<string, boolean> # The refresher groups in use, of which each of these bars is one
function TRB.Functions.BarText:RefreshCastbarLookupData(settings, inUse)
	for i = 1, #castbarLookupUnits do
		local unit = castbarLookupUnits[i]
		if inUse[unit.modelKey] then
			RefreshCastbarUnitLookupData(unit, settings)
		end
	end
end

---Refreshes the Target/Focus Cast Bar bar text variables from their models. Everything here is
---secret-safe: name/icon are stored raw (SetText/inline-texture handle secret values), and the
---remaining/total seconds come from the DurationObject and are formatted with string.format (allowed on
---secrets). Nothing is written to lookupLogic -- these values may be secret and must not feed the
---arithmetic/comparison conditional engine.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase?
function TRB.Functions.BarText:RefreshTargetCastbarLookupData(settings)
	local target, focus = TRB.Data.targetCastbar, TRB.Data.focusCastbar
	local isActive = (target ~= nil and target:IsActive()) or (focus ~= nil and focus:IsActive())
	if not isActive and not targetCastbarLookupWasActive then
		return
	end
	targetCastbarLookupWasActive = isActive
	local lookup = TRB.Data.lookup
	for _, u in ipairs(targetCastbarLookupUnits) do
		local model = TRB.Data[u.modelKey]
		local nameVar = u.nameVar
		local timeVar = u.timeVar
		local remVar = u.remVar
		local iconVar = u.iconVar

		-- Default to empty, then fill. Never use `secret or ""` -- that tests the secret's truthiness,
		-- which is blocked; only nil-checks (==/~= nil) and string.format are allowed on secrets.
		lookup[nameVar] = ""
		lookup[remVar] = ""
		lookup[timeVar] = ""
		lookup[iconVar] = ""
		if model ~= nil and model:IsActive() then
			local barSettings = settings and settings.bars and settings.bars[u.modelKey] --[[@as TRB.Classes.Settings.CastbarBar?]]
			local name = model.spellName
			if name ~= nil then
				lookup[nameVar] = name
			end
			local rem = model:GetRemainingSeconds()
			if rem ~= nil then
				lookup[remVar] = string.format(GetPrecisionFormat((barSettings and barSettings.castTimePrecision) or 1), rem)
			end
			local total = model:GetTotalSeconds()
			if total ~= nil then
				lookup[timeVar] = string.format(GetPrecisionFormat((barSettings and barSettings.durationPrecision) or 1), total)
			end
			-- Inline icon texture; icon id may be secret (%d works on secret numbers, %s may not).
			local iconId = model.spellIconId
			if iconId ~= nil then
				lookup[iconVar] = string.format("|T%d:0|t", iconId)
			end
		end
	end
end

---Refreshes the baseline lookup data with the current values.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
function TRB.Functions.BarText:RefreshLookupDataBase(settings)
	--Spec specific implementations also needed. This is general/cross-spec data
	local data = TRB.Data
	local snapshotData = data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local lookup, lookupLogic = data.lookup, data.lookupLogic

	-- Read each stat bucket that hasn't been read since it was last invalidated (or ever).
	local character = TRB.Functions.Character
	local attributes = snapshotData.attributes
	if attributes.primaryRefresh ~= false then
		character:UpdatePrimaryStatsSnapshot()
	end
	if attributes.secondaryRefresh ~= false then
		character:UpdateSecondaryStatsSnapshot()
	end

	-- Stats and health change only when Character reads them, which bumps their versions; a spec switch can also
	-- replace the lookup tables.
	local written = baseWritten
	if written.lookup ~= lookup or written.lookupLogic ~= lookupLogic then
		written.lookup, written.lookupLogic = lookup, lookupLogic
		written.stats, written.health, written.speed, written.combatSecond = nil, nil, false, nil
		-- The refreshers' idle latches assume what they last wrote is still there.
		refreshersStale = true
	end

	-- Stats: pre-formatted strings from UpdateStatsSnapshot for display, raw values for the logic side.
	local formatted = snapshotData.formatted
	if written.stats ~= character.statsValuesVersion then
		written.stats = character.statsValuesVersion
		for _, stat in ipairs(TRB.Flavor.stats) do
			local statText = formatted[stat.key] or ""
			local statValue = attributes[stat.key]
			for _, variable in ipairs(stat.variables) do
				lookup[variable] = statText
				lookupLogic[variable] = statValue
			end
		end
	end

	if written.health ~= character.healthValuesVersion then
		written.health = character.healthValuesVersion
		--$health, $healthMax, $healthPercent
		-- Raw secret values for lookupLogic (conditionals use arithmetic, not equality)
		lookupLogic["$health"] = attributes.health
		lookupLogic["$healthMax"] = attributes.healthMax
		lookupLogic["$healthPercent"] = attributes.healthPercent

		-- UpdateHealthValues formatted these.
		lookup["$health"] = formatted.health or ""
		lookup["$healthMax"] = formatted.healthMax or ""
		lookup["$healthPercent"] = formatted.healthPercent or ""

		--$absorb
		lookupLogic["$absorb"] = attributes.absorb
		lookup["$absorb"] = formatted.absorb or ""

		--$incomingHeal
		lookupLogic["$incomingHeal"] = attributes.incomingHeal or 0
		lookup["$incomingHeal"] = formatted.incomingHeal or ""

		--$healAbsorb
		lookupLogic["$healAbsorb"] = attributes.healAbsorb
		lookup["$healAbsorb"] = formatted.healAbsorb or ""
	end

	-- Speed has no event, so it is read on every refresh that shows it. A secret speed can't be made a percent, so its text is empty.
	local activeVars = data.activeVariables
	if activeVars == nil or activeVars["$movementSpeed"] or activeVars["$skyridingSpeed"] then
		local _, speedPercent = character:GetMovementSpeed()
		if written.speed ~= speedPercent then
			written.speed = speedPercent
			local speedText = speedPercent ~= nil and string.format("%.0f", speedPercent) or ""
			for var in pairs(speedVariables) do
				lookup[var] = speedText
			end
		end
	end

	lookup["$gcd"] = formatted.gcd or ""
	lookupLogic["$gcd"] = formatted.gcdRaw or 0

	if lookup["||n"] == nil then
		lookup["||n"] = "\n"
		lookup["||c"] = "|c"
		lookup["||r"] = "|r"
		lookup["%%"] = "%"
	end

	--$inCombatTime
	local characterData = data.character
	local inCombat, combatStartTime = characterData.inCombat, characterData.combatStartTime
	local _inCombatTime = 0
	if inCombat and combatStartTime ~= nil then
		_inCombatTime = GetTime() - combatStartTime
	end
	lookupLogic["$inCombatTime"] = _inCombatTime
	-- Floor to seconds so we only reformat once per second instead of every tick
	local _inCombatTimeSeconds = math.floor(_inCombatTime)
	if written.combatSecond ~= _inCombatTimeSeconds then
		written.combatSecond = _inCombatTimeSeconds
		if _inCombatTime > 0 then
			local minutes = math.floor(_inCombatTime / 60)
			local seconds = _inCombatTimeSeconds - (minutes * 60)
			lookup["$inCombatTime"] = string.format("%02d:%02d", minutes, seconds)
		else
			lookup["$inCombatTime"] = "00:00"
		end
	end
	--#castingIcon
	local casting = snapshotData.casting

	local inCombatText = inCombatTexts[inCombat] or tostring(inCombat)
	lookup["$inCombat"] = inCombatText
	lookup["#casting"] = casting.icon or ""

	lookupLogic["$inCombat"] = inCombatText

	if refreshersStale then
		refreshersStale = false
		for _, unit in ipairs(castbarLookupUnits) do
			unit.wasActive = true
			wipe(unit.written)
		end
		targetCastbarLookupWasActive = true
		otherBarsLookupWasActive = true
		petLookupWasActive = true
		petWrittenVersion = nil
		totemLookupWasActive = true
		skyridingLookupWasActive = true
	end

	-- Castbar variables live in their own function so the isolated castbar bar text path can refresh
	-- them independently of this class-driven (combat/isTracking-gated) refresh.
	local inUse = GetRefreshersInUse()
	self:RefreshCastbarLookupData(settings, inUse)
	if inUse.targetCastbar then
		self:RefreshTargetCastbarLookupData(settings)
	end
	if inUse.otherBars then
		self:RefreshOtherBarsLookupData(settings)
	end
	if inUse.pet then
		self:RefreshPetLookupData(settings)
	end
	if inUse.totems then
		self:RefreshTotemLookupData()
	end
	self:RefreshCustomBarLookupData()
	self:RefreshSkyridingLookupData()

	local shared = Global_TwintopResourceBar
	if shared == nil then
		shared = {}
		Global_TwintopResourceBar = shared
	end
	local resource = shared.resource
	if resource == nil then
		resource = {}
		shared.resource = resource
	end
	resource.resource = attributes.resource-- or 0
	resource.casting = casting.resourceFinal or 0
end

-- The lookup tables the pet text was last written into.
local petWrittenLookup = nil
local petWrittenLookupLogic = nil

-- Pet bar variables, all of which gate on "is a pet out?" in bar text logic.
local petVars = {
	["$petName"] = true, ["$petHealth"] = true, ["$petHealthMax"] = true, ["$petHealthPercent"] = true,
	["$petResource"] = true, ["$petResourceMax"] = true, ["$petResourcePercent"] = true, ["$petResourceName"] = true,
}

---Refreshes the pet bar variables from the cached pet values. Secret health and power reach only `lookup`,
---as formatted strings, and with no pet every one renders empty.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase?
function TRB.Functions.BarText:RefreshPetLookupData(settings)
	local attributes = TRB.Data.snapshotData.attributes
	local state = attributes.petState or "none"
	local hasPet = state ~= "none"
	if not hasPet and not petLookupWasActive then
		return
	end
	petLookupWasActive = hasPet
	local lookup, lookupLogic = TRB.Data.lookup, TRB.Data.lookupLogic
	-- Pet values only change on a pet read; a spec switch can also replace the tables.
	local version = TRB.Functions.Character.petValuesVersion
	if version == petWrittenVersion and lookup == petWrittenLookup and lookupLogic == petWrittenLookupLogic then
		return
	end
	petWrittenVersion = version
	petWrittenLookup = lookup
	petWrittenLookupLogic = lookupLogic

	for var in pairs(petVars) do
		lookup[var] = ""
	end
	lookup["$petState"] = state
	lookupLogic["$petState"] = state

	if not hasPet then
		return
	end

	local precision = settings and settings.precision or nil
	-- Abbreviating is the costly part, so a value no enabled entry shows stays empty.
	local activeVars = TRB.Data.activeVariables
	lookup["$petName"] = attributes.petName or ""
	if activeVars == nil or activeVars["$petHealth"] then
		lookup["$petHealth"] = TRB.Functions.String:ConvertToAbbreviatedNumber(attributes.petHealth)
	end
	if activeVars == nil or activeVars["$petHealthMax"] then
		lookup["$petHealthMax"] = TRB.Functions.String:ConvertToAbbreviatedNumber(attributes.petHealthMax)
	end
	lookup["$petHealthPercent"] = string.format(GetPrecisionFormat((precision and precision.health) or 1), attributes.petHealthPercent)

	if attributes.petPowerType ~= nil then
		if activeVars == nil or activeVars["$petResource"] then
			lookup["$petResource"] = TRB.Functions.String:ConvertToAbbreviatedNumber(attributes.petPower)
		end
		if activeVars == nil or activeVars["$petResourceMax"] then
			lookup["$petResourceMax"] = TRB.Functions.String:ConvertToAbbreviatedNumber(attributes.petPowerMax)
		end
		lookup["$petResourcePercent"] = string.format(GetPrecisionFormat((precision and precision.mana) or 1), attributes.petPowerPercent)
		lookup["$petResourceName"] = attributes.petPowerName or ""
	end
end

---Refreshes the totem variables from the slots. Names, times, and icons may be secret, so they reach only `lookup`,
---through nil tests and engine formatting; an empty slot renders empty.
function TRB.Functions.BarText:RefreshTotemLookupData()
	local totems = TRB.Functions.Totems
	local isActive = totems:GetActiveCount() > 0
	if not isActive and not totemLookupWasActive then
		return
	end
	totemLookupWasActive = isActive
	local lookup = TRB.Data.lookup
	-- A spec switch replaces the table, so every slot is written again.
	if totemWrittenLookup ~= lookup then
		totemWrittenLookup = lookup
		wipe(totemWrittenVersions)
	end

	for slot, vars in ipairs(totemSlotVars) do
		local name, iconText, duration, version = totems:GetSlotDisplay(slot)
		if version ~= totemWrittenVersions[slot] then
			totemWrittenVersions[slot] = version
			local nameText = ""
			if name ~= nil then
				nameText = name
			end
			for _, var in ipairs(vars.names) do
				lookup[var] = nameText
			end
			local iconOut = ""
			if iconText ~= nil then
				iconOut = iconText
			end
			for _, var in ipairs(vars.icons) do
				lookup[var] = iconOut
			end
			if duration == nil then
				for _, var in ipairs(vars.times) do
					lookup[var] = ""
				end
			end
		end
		if duration ~= nil then
			local timeText = self:DurationTimerPrecision(duration)
			for _, var in ipairs(vars.times) do
				lookup[var] = timeText
			end
		end
	end
end

---Refreshes the custom bars' own variables. The unbound $ability names render empty, for text on any other bar.
function TRB.Functions.BarText:RefreshCustomBarLookupData()
	local lookup = TRB.Data.lookup
	if boundWrittenLookup ~= lookup then
		boundWrittenLookup = lookup
		for _, var in ipairs(UNBOUND_BAR_VARIABLES) do
			lookup[var] = ""
		end
	end
	if #boundBars == 0 then
		return
	end
	-- A spec load swaps the variable list after the bars registered.
	if TRB.Data.barTextVariables.values ~= boundBarValues then
		InjectBoundBarVariables()
	end
	if not GetRefreshersInUse().customBars then
		return
	end
	TRB.Functions.CustomBars:WriteLookup(lookup)
end

-- Other Bars variable -> bar key. Each bar contributes $<key>Duration and $<key>DurationRemaining.
local otherBarsVars = {
	["$gcdDuration"] = "gcd", ["$gcdDurationRemaining"] = "gcd",
	["$fatigueDuration"] = "fatigue", ["$fatigueDurationRemaining"] = "fatigue",
	["$breathDuration"] = "breath", ["$breathDurationRemaining"] = "breath",
	["$feignDeathDuration"] = "feignDeath", ["$feignDeathDurationRemaining"] = "feignDeath",
}
for _, swingKey in ipairs(TRB.Classes.BarTypeRegistry.swingBarKeys) do
	otherBarsVars["$" .. swingKey .. "Duration"] = swingKey
	otherBarsVars["$" .. swingKey .. "DurationRemaining"] = swingKey
end
if TRB.Flavor.fiveSecondRule ~= nil then
	otherBarsVars["$fiveSecondRuleDuration"] = "fiveSecondRule"
	otherBarsVars["$fiveSecondRuleDurationRemaining"] = "fiveSecondRule"
end

-- Seconds until the ranged shot can fire, movement included; it outlives the swing, so it has its own gate.
local RANGED_READY_VAR = "$rangedSwingReadyRemaining"

-- Swing hand labels, resolved at render time so a shared profile reads in the viewer's client language.
local swingLocaleVars = {}
if TRB.Flavor.swingTimers then
	swingLocaleVars["$mainHandLocale"] = L["SwingTimerLabelMainHand"]
	swingLocaleVars["$offHandLocale"] = L["SwingTimerLabelOffHand"]
	swingLocaleVars["$rangedLocale"] = L["SwingTimerLabelRanged"]
end

-- The GCD's seconds ride on a DurationObject and are secret in restricted content, so they are
-- display-only. The mirror timers come back as plain numbers from GetMirrorTimerProgress, so those
-- also reach lookupLogic and can be compared in bar text conditionals.
local otherBarsSecretVars = {
	["$gcdDuration"] = true, ["$gcdDurationRemaining"] = true,
}

---Renders a mirror timer's seconds as mm:ss. Minutes are not capped -- no mirror timer runs an hour,
---but a longer one would read 61:xx rather than wrap silently.
---@param seconds number
---@return string
local function FormatMinutesSeconds(seconds)
	if seconds < 0 then
		seconds = 0
	end
	local wholeSeconds = math.floor(seconds)
	local minutes = math.floor(wholeSeconds / 60)
	return string.format("%02d:%02d", minutes, wholeSeconds - (minutes * 60))
end

-- Idle Other Bars text: the mirror timers' zero, and string.format(fmt, 0) by format.
local MIRROR_IDLE_TEXT = FormatMinutesSeconds(0)
local otherBarsIdleTexts = {}

-- Per-bar "$<key>Duration"/"$<key>DurationRemaining" names, built once (the bar key set is static).
local otherBarsVarNamesByKey = {}
local function GetOtherBarsVarNames(barKey)
	local names = otherBarsVarNamesByKey[barKey]
	if names == nil then
		local totalVar = "$" .. barKey .. "Duration"
		names = { total = totalVar, remaining = totalVar .. "Remaining" }
		otherBarsVarNamesByKey[barKey] = names
	end
	return names
end

---Refreshes the Other Bars timer variables: seconds to the bar's precision for the GCD and swing bars, mm:ss
---for the mirror timers. An idle bar reads 0 in its own format, but a bare {$var}[...] gate still hides.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase?
function TRB.Functions.BarText:RefreshOtherBarsLookupData(settings)
	local isActive = TRB.Functions.OtherBars:HasActiveTimer()
	if not isActive and not otherBarsLookupWasActive then
		return
	end
	otherBarsLookupWasActive = isActive

	local lookup, lookupLogic = TRB.Data.lookup, TRB.Data.lookupLogic
	for var, label in pairs(swingLocaleVars) do
		lookup[var] = label
		lookupLogic[var] = label
	end

	local activeVars = TRB.Data.activeVariables
	for _, entry in ipairs(TRB.Functions.OtherBars:GetBars()) do
		local barKey = entry.key
		local barSettings = settings and settings.bars and settings.bars[barKey] --[[@as TRB.Classes.Settings.OtherBar?]]
		local names = GetOtherBarsVarNames(barKey)
		local totalVar = names.total
		local remVar = names.remaining
		-- A spec without this bar's settings doesn't have the bar at all (Feign Death outside Hunter),
		-- so it gets no lookup entries either. Nor does a bar whose variables no enabled entry shows.
		if barSettings ~= nil and (activeVars == nil or activeVars[totalVar] or activeVars[remVar]
			or (entry.heldByMovement and activeVars[RANGED_READY_VAR])) then
			local isMirror = entry.kind == "mirror"
			-- Only the GCD and swing bars carry durationPrecision; the mirror timers have no decimals to configure.
			local fmt
			if not isMirror then
				fmt = GetPrecisionFormat(barSettings.durationPrecision)
			end
			local isSecret = otherBarsSecretVars[totalVar] == true

			-- Default to an idle 0, then fill. Never use `secret or ""` -- that tests the secret's truthiness,
			-- which is blocked; only nil-checks and string.format are allowed on secrets.
			local idleText = MIRROR_IDLE_TEXT
			if not isMirror then
				idleText = otherBarsIdleTexts[fmt]
				if idleText == nil then
					idleText = string.format(fmt, 0)
					otherBarsIdleTexts[fmt] = idleText
				end
			end
			lookup[totalVar] = idleText
			lookup[remVar] = idleText
			if not isSecret then
				lookupLogic[totalVar] = nil
				lookupLogic[remVar] = nil
			end

			local remaining, total = TRB.Functions.OtherBars:GetTimerValues(barKey)
			if remaining ~= nil then
				lookup[remVar] = isMirror and FormatMinutesSeconds(remaining) or string.format(fmt, remaining)
				if not isSecret then
					lookupLogic[remVar] = remaining
				end
			end
			if total ~= nil then
				lookup[totalVar] = isMirror and FormatMinutesSeconds(total) or string.format(fmt, total)
				if not isSecret then
					lookupLogic[totalVar] = total
				end
			end

			if entry.heldByMovement then
				local ready = TRB.Functions.OtherBars:GetRangedSwingReadyRemaining()
				lookup[RANGED_READY_VAR] = string.format(fmt, ready)
				lookupLogic[RANGED_READY_VAR] = ready > 0 and ready or nil
			end
		end
	end
end

---Re-arms the idle latch so the next refresh redraws idle values, such as after a precision change.
function TRB.Functions.BarText:InvalidateOtherBarsLookup()
	otherBarsLookupWasActive = true
end

-- Per charge bar: its variables. Charge counts and times may be secret, so only plain ones reach lookupLogic.
local skyridingChargeVars = {
	{ barKey = "skyridingCharges", charges = "$skyridingCharges", chargesMax = "$skyridingChargesMax", time = "$skyridingChargeTime" },
	{ barKey = "secondWind", charges = "$secondWindCharges", chargesMax = "$secondWindChargesMax", time = "$secondWindTime" },
}

-- What the event-driven Skyriding variables were last written from, and the tables they went into.
local skyridingWritten = { lookup = nil, lookupLogic = nil, version = nil, thrill = nil, skimming = nil, stacks = nil }

---A Skyriding timer's logic value: 0 while it isn't running, like Static Charge's, and nothing while it is secret.
---@param remaining number?
---@return number?
local function SkyridingTimeLogic(remaining)
	if remaining == nil then
		return 0
	end
	if issecretvalue(remaining) then
		return nil
	end
	return remaining
end

---Whether Skyriding text on screen can change: a Skyriding bar shows, or text elsewhere shows a running value.
---@return boolean
local function IsSkyridingTextLive()
	local skyriding = TRB.Functions.Skyriding
	return skyriding:IsRendering() or (skyridingTextOffBar and skyriding:HasLiveValues())
end

---Refreshes the Skyriding variables while any of them can change on screen, then once more as they settle.
function TRB.Functions.BarText:RefreshSkyridingLookupData()
	if TRB.Flavor.skyriding == nil then
		return
	end
	local isActive = IsSkyridingTextLive()
	if not isActive and not skyridingLookupWasActive then
		return
	end
	skyridingLookupWasActive = isActive
	local lookup, lookupLogic = TRB.Data.lookup, TRB.Data.lookupLogic
	local skyriding = TRB.Functions.Skyriding

	-- A spec switch replaces both tables, so everything is written again.
	local written = skyridingWritten
	if written.lookup ~= lookup or written.lookupLogic ~= lookupLogic then
		written.lookup, written.lookupLogic = lookup, lookupLogic
		written.version, written.thrill, written.skimming, written.stacks = nil, nil, nil, nil
	end
	-- Icons and charge counts change only on Skyriding's own events, which move its version.
	local version = skyriding:GetValuesVersion()
	local countsChanged = written.version ~= version
	written.version = version

	if countsChanged then
		for var, icon in pairs(skyriding:GetIcons()) do
			lookup[var] = icon
		end
	end

	for _, vars in ipairs(skyridingChargeVars) do
		local charges, chargesMax, remaining = skyriding:GetChargeValues(vars.barKey)
		if countsChanged then
			lookup[vars.charges] = charges ~= nil and string.format("%d", charges) or ""
			lookup[vars.chargesMax] = chargesMax ~= nil and string.format("%d", chargesMax) or ""
			lookupLogic[vars.charges] = (charges ~= nil and not issecretvalue(charges)) and charges or nil
			lookupLogic[vars.chargesMax] = chargesMax
		end
		lookup[vars.time] = remaining ~= nil and TRB.Functions.BarText:TimerPrecision(remaining) or TRB.Functions.BarText:ZeroTimerText()
		lookupLogic[vars.time] = SkyridingTimeLogic(remaining)
	end

	local cooldownRemaining = skyriding:GetCooldownRemaining()
	lookup["$whirlingSurgeTime"] = cooldownRemaining ~= nil and TRB.Functions.BarText:TimerPrecision(cooldownRemaining) or TRB.Functions.BarText:ZeroTimerText()
	lookupLogic["$whirlingSurgeTime"] = SkyridingTimeLogic(cooldownRemaining)

	-- Stored as strings, matching how $inCombat feeds the conditional engine.
	local thrill, skimming = skyriding:GetBuffStates()
	if thrill ~= written.thrill then
		written.thrill = thrill
		local text = tostring(thrill)
		lookup["$thrillOfTheSkies"] = text
		lookupLogic["$thrillOfTheSkies"] = text
	end
	if skimming ~= written.skimming then
		written.skimming = skimming
		local text = tostring(skimming)
		lookup["$groundSkimming"] = text
		lookupLogic["$groundSkimming"] = text
	end

	local staticChargeStacks, staticChargeRemaining = skyriding:GetStaticCharge()
	staticChargeStacks = staticChargeStacks or 0
	if staticChargeStacks ~= written.stacks then
		written.stacks = staticChargeStacks
		lookup["$staticChargeStacks"] = string.format("%d", staticChargeStacks)
		lookupLogic["$staticChargeStacks"] = staticChargeStacks
	end
	lookup["$staticChargeTime"] = staticChargeRemaining ~= nil and TRB.Functions.BarText:TimerPrecision(staticChargeRemaining) or TRB.Functions.BarText:ZeroTimerText()
	lookupLogic["$staticChargeTime"] = staticChargeRemaining or 0
end

-- Base variables that always have a value, so a bare check on one always passes.
local validBaseVars = {
	["$gcd"] = true,
	["$health"] = true, ["$healthMax"] = true, ["$healthPercent"] = true,
	["$absorb"] = true, ["$incomingHeal"] = true, ["$healAbsorb"] = true,
}
for _, stat in ipairs(TRB.Flavor.stats) do
	for _, var in ipairs(stat.variables) do
		validBaseVars[var] = true
	end
end
for var in pairs(swingLocaleVars) do
	validBaseVars[var] = true
end

-- Skyriding variables' bare checks: is there a value to show, a recharge or cooldown running, or a buff up.
local skyridingValidVars = {}
if TRB.Flavor.skyriding ~= nil then
	local function HasCharges(barKey)
		return function()
			return (TRB.Functions.Skyriding:GetChargeValues(barKey)) ~= nil
		end
	end
	local function IsRecharging(barKey)
		return function()
			return (select(3, TRB.Functions.Skyriding:GetChargeValues(barKey))) ~= nil
		end
	end
	skyridingValidVars["$skyridingCharges"] = HasCharges("skyridingCharges")
	skyridingValidVars["$skyridingChargesMax"] = HasCharges("skyridingCharges")
	skyridingValidVars["$skyridingChargeTime"] = IsRecharging("skyridingCharges")
	skyridingValidVars["$secondWindCharges"] = HasCharges("secondWind")
	skyridingValidVars["$secondWindChargesMax"] = HasCharges("secondWind")
	skyridingValidVars["$secondWindTime"] = IsRecharging("secondWind")
	skyridingValidVars["$whirlingSurgeTime"] = function()
		return TRB.Functions.Skyriding:GetCooldownRemaining() ~= nil
	end
	skyridingValidVars["$thrillOfTheSkies"] = function()
		return (TRB.Functions.Skyriding:GetBuffStates()) == true
	end
	skyridingValidVars["$groundSkimming"] = function()
		return select(2, TRB.Functions.Skyriding:GetBuffStates()) == true
	end
	skyridingValidVars["$staticChargeStacks"] = function()
		return (TRB.Functions.Skyriding:GetStaticCharge()) ~= nil
	end
	skyridingValidVars["$staticChargeTime"] = function()
		return select(2, TRB.Functions.Skyriding:GetStaticCharge()) ~= nil
	end
end

-- Player and pet cast bar variables, which no spec wires up itself, mapped to their model. A bare
-- {$castTime}[...] shortcircuits to "$castTime ~= nil" -- is a cast in progress at all -- matching how the
-- Target/Focus ones below behave.
local castbarTimerVars = {
	["$castTime"] = "castbar", ["$castTimeRemaining"] = "castbar",
	["$castLatency"] = "castbar", ["$castLatencyMs"] = "castbar", ["$castPushback"] = "castbar",
	["$castSpellName"] = "castbar", ["$castSpellId"] = "castbar",
	["$petCastTime"] = "petCastbar", ["$petCastTimeRemaining"] = "petCastbar", ["$petCastPushback"] = "petCastbar",
	["$petCastSpellName"] = "petCastbar", ["$petCastSpellId"] = "petCastbar",
}

-- The cast bars' interruptibility booleans: their model, and whether each asks "can it be interrupted?"
local castbarInterruptVars = {
	["$castInterruptible"] = { modelKey = "castbar", interruptible = true },
	["$castUninterruptible"] = { modelKey = "castbar", interruptible = false },
	["$petCastInterruptible"] = { modelKey = "petCastbar", interruptible = true },
	["$petCastUninterruptible"] = { modelKey = "petCastbar", interruptible = false },
}

-- Each base variable's bare check: true, or a function that answers it. Filled in the order the checks once
-- ran as a chain, and a name keeps the first check that claims it, so every answer matches that chain.
local baseVariableResolvers = {}

---@param var string
---@param resolver true|fun(): any
local function AddBaseResolver(var, resolver)
	if baseVariableResolvers[var] == nil then
		baseVariableResolvers[var] = resolver
	end
end

---A check that a cast bar model is casting.
---@param modelKey string
---@return fun(): any
local function ModelActiveResolver(modelKey)
	return function()
		local model = TRB.Data[modelKey]
		return model ~= nil and model:IsActive()
	end
end

for var, valid in pairs(validBaseVars) do
	if valid then
		AddBaseResolver(var, true)
	end
end
local function SpeedKnown()
	return select(2, TRB.Functions.Character:GetMovementSpeed()) ~= nil
end
for var, isSpeed in pairs(speedVariables) do
	if isSpeed then
		AddBaseResolver(var, SpeedKnown)
	end
end
local function InCombat()
	return TRB.Data.character.inCombat == true
end
AddBaseResolver("$inCombat", InCombat)
AddBaseResolver("$inCombatTime", InCombat)
local modelResolvers = {}
for var, modelKey in pairs(castbarTimerVars) do
	modelResolvers[modelKey] = modelResolvers[modelKey] or ModelActiveResolver(modelKey)
	AddBaseResolver(var, modelResolvers[modelKey])
end
-- These are already booleans that read false when nothing is casting, so they answer for themselves.
for var, interruptVar in pairs(castbarInterruptVars) do
	AddBaseResolver(var, function()
		local castbar = TRB.Data[interruptVar.modelKey]
		if castbar == nil or not castbar:IsActive() then
			return false
		end
		return (castbar.notInterruptible ~= true) == interruptVar.interruptible
	end)
end
-- Target and Focus cast variables are secret on screen, but in logic they ask whether that unit is casting.
for _, modelKey in ipairs({ "targetCastbar", "focusCastbar" }) do
	local prefix = modelKey == "targetCastbar" and "$target" or "$focus"
	modelResolvers[modelKey] = modelResolvers[modelKey] or ModelActiveResolver(modelKey)
	for _, suffix in ipairs({ "CastingSpellName", "CastTime", "CastTimeRemaining" }) do
		AddBaseResolver(prefix .. suffix, modelResolvers[modelKey])
	end
end
-- Other Bars timers ask whether that bar's timer runs; the mirror timers also reach lookupLogic for comparisons.
AddBaseResolver(RANGED_READY_VAR, function()
	return TRB.Functions.OtherBars:IsRangedShotPending()
end)
local otherBarResolvers = {}
for var, barKey in pairs(otherBarsVars) do
	if otherBarResolvers[barKey] == nil then
		if barKey == "fiveSecondRule" then
			-- The pause runs before its bar's Show Below window opens.
			otherBarResolvers[barKey] = function()
				return TRB.Functions.OtherBars:IsFiveSecondRuleRunning()
			end
		else
			otherBarResolvers[barKey] = function()
				return TRB.Functions.OtherBars:IsBarActive(barKey)
			end
		end
	end
	AddBaseResolver(var, otherBarResolvers[barKey])
end
local function HasPet()
	return (TRB.Data.snapshotData.attributes.petState or "none") ~= "none"
end
for var, isPetVar in pairs(petVars) do
	if isPetVar then
		AddBaseResolver(var, HasPet)
	end
end
local totemResolvers = {}
for var, slot in pairs(totemVars) do
	if totemResolvers[slot] == nil then
		totemResolvers[slot] = function()
			return TRB.Functions.Totems:IsSlotActive(slot)
		end
	end
	AddBaseResolver(var, totemResolvers[slot])
end
for var, check in pairs(skyridingValidVars) do
	AddBaseResolver(var, check)
end

InjectBoundBarVariables = function()
	local values = TRB.Data.barTextVariables.values
	for index = #values, 1, -1 do
		if values[index].boundBarKey ~= nil then
			table.remove(values, index)
		end
	end
	for _, bar in ipairs(boundBars) do
		for _, suffix in ipairs(BOUND_BAR_SUFFIXES) do
			values[#values + 1] = { variable = "$" .. bar.key .. suffix, printInSettings = false, color = false, secret = TRB.Flavor.secretValues,
				booleanCheck = true, boundBarKey = bar.key }
		end
	end
	boundBarValues = values
	-- Text parsed before its bar's variables existed kept them as plain text.
	TRB.Functions.BarText:ClearBarTextCacheHash()
	TRB.Data.activeVariables = nil
	TRB.Data.lookupDirty = true
end

---Registers the live spec's custom bars, replacing the last set: each bar's own variables, their bare checks, and
---the refresher that writes them.
---@param bars { key: string, resolvers: table<string, fun(): boolean> }[]
function TRB.Functions.BarText:SetBoundBarVariables(bars)
	for _, var in ipairs(boundBarVariables) do
		baseVariableResolvers[var] = nil
		selfDrivenBarVariables[var] = nil
		refresherGroupOf[var] = nil
	end
	wipe(boundBarVariables)
	wipe(boundTexts)
	boundBars = bars
	for _, bar in ipairs(bars) do
		for _, suffix in ipairs(BOUND_BAR_SUFFIXES) do
			local var = "$" .. bar.key .. suffix
			boundBarVariables[#boundBarVariables + 1] = var
			baseVariableResolvers[var] = bar.resolvers[suffix]
			refresherGroupOf[var] = "customBars"
			-- A timer counts down with nothing else changing.
			if suffix == "Time" then
				selfDrivenBarVariables[var] = true
			end
		end
	end
	InjectBoundBarVariables()
end

---Flags many variables, for baseline stats and stat percentages, as valid for bar text logic
---@param var string
---@return boolean
function TRB.Functions.BarText:IsValidVariableBase(var)
	local resolver = baseVariableResolvers[var]
	if resolver == nil then
		return false
	elseif resolver == true then
		return true
	end
	return resolver()
end

-- Bar text variables whose values come from a self-driven bar: the cast bars (player $cast* / #casting
-- and the target/focus $target*|$focus* / #targetCasting|#focusCasting) and the Other Bars timers. Those
-- bars only need to force a per-frame bar text refresh when one of THESE is actually referenced by an
-- enabled entry -- otherwise a running timer changes nothing the bar text shows and the normal early-out
-- applies. Keyed by variable/icon name.
for var, isSelfDriven in pairs({
	-- Player cast bar (see RefreshCastbarLookupData)
	["$castTime"] = true, ["$castTimeRemaining"] = true, ["$castLatency"] = true, ["$castLatencyMs"] = true,
	["$castPushback"] = true, ["$castSpellName"] = true, ["$castSpellId"] = true,
	["$castInterruptible"] = true, ["$castUninterruptible"] = true, ["#casting"] = true,
	-- Pet cast bar (see RefreshCastbarLookupData)
	["$petCastTime"] = true, ["$petCastTimeRemaining"] = true, ["$petCastPushback"] = true,
	["$petCastSpellName"] = true, ["$petCastSpellId"] = true,
	["$petCastInterruptible"] = true, ["$petCastUninterruptible"] = true, ["#petCasting"] = true,
	-- Target / Focus cast bars (see RefreshTargetCastbarLookupData)
	["$targetCastingSpellName"] = true, ["$targetCastTime"] = true, ["$targetCastTimeRemaining"] = true,
	["#targetCasting"] = true,
	["$focusCastingSpellName"] = true, ["$focusCastTime"] = true, ["$focusCastTimeRemaining"] = true,
	["#focusCasting"] = true,
	-- Other Bars timers (see RefreshOtherBarsLookupData)
	["$gcdDuration"] = true, ["$gcdDurationRemaining"] = true,
	["$fatigueDuration"] = true, ["$fatigueDurationRemaining"] = true,
	["$breathDuration"] = true, ["$breathDurationRemaining"] = true,
	["$feignDeathDuration"] = true, ["$feignDeathDurationRemaining"] = true,
}) do
	selfDrivenBarVariables[var] = isSelfDriven
end
for _, swingKey in ipairs(TRB.Classes.BarTypeRegistry.swingBarKeys) do
	selfDrivenBarVariables["$" .. swingKey .. "Duration"] = true
	selfDrivenBarVariables["$" .. swingKey .. "DurationRemaining"] = true
end
if TRB.Flavor.fiveSecondRule ~= nil then
	selfDrivenBarVariables["$fiveSecondRuleDuration"] = true
	selfDrivenBarVariables["$fiveSecondRuleDurationRemaining"] = true
end
if TRB.Flavor.swingTimers then
	selfDrivenBarVariables[RANGED_READY_VAR] = true
end
-- Skyriding variables (see RefreshSkyridingLookupData)
for var in pairs(skyridingValidVars) do
	selfDrivenBarVariables[var] = true
	skyridingVariables[var] = true
end
for var in pairs(speedVariables) do
	selfDrivenBarVariables[var] = true
end
-- Totem variables (see RefreshTotemLookupData), whose times count down with nothing else changing.
for var in pairs(totemVars) do
	selfDrivenBarVariables[var] = true
end

-- Each satellite refresher's variables, by refresher group.
for _, unit in ipairs(castbarLookupUnits) do
	for field, var in pairs(unit) do
		if field ~= "modelKey" and type(var) == "string" then
			refresherGroupOf[var] = unit.modelKey
		end
	end
end
refresherGroupOf["#casting"] = "castbar"
for _, unit in ipairs(targetCastbarLookupUnits) do
	for _, var in ipairs({ unit.nameVar, unit.timeVar, unit.remVar, unit.iconVar }) do
		refresherGroupOf[var] = "targetCastbar"
	end
end
for var in pairs(otherBarsVars) do
	refresherGroupOf[var] = "otherBars"
end
for var in pairs(swingLocaleVars) do
	refresherGroupOf[var] = "otherBars"
end
refresherGroupOf[RANGED_READY_VAR] = "otherBars"
for var in pairs(petVars) do
	refresherGroupOf[var] = "pet"
end
refresherGroupOf["$petState"] = "pet"
for var in pairs(totemVars) do
	refresherGroupOf[var] = "totems"
end

---Whether any running self-driven bar (the player/target/focus cast bars, or an Other Bars timer)
---drives a variable that an enabled bar text entry actually references. This is what justifies
---bypassing the early-out for a live cast or timer: if nothing on screen shows one of those values, it
---is irrelevant to bar text. When the active variable set hasn't been built yet (nil, e.g. just
---invalidated), returns true so the caller refreshes and rebuilds it rather than skipping a frame.
---@return boolean
local function HasActiveSelfDrivenBarVariableInUse()
	local data = TRB.Data
	if data.activeVariables ~= nil and not selfDrivenVarInUse then
		return false
	end
	local castbar = data.castbar
	if castbar ~= nil and castbar:IsActive() then
		return true
	end
	local target, focus, pet = data.targetCastbar, data.focusCastbar, data.petCastbar
	local functions = TRB.Functions
	local targetFunctions, otherBars = functions.TargetCastbar, functions.OtherBars
	-- A fading bar counts as in use, so the final pass that blanks its variables lands when it leaves the screen.
	return otherBars:HasActiveTimer()
		or functions.Castbar:IsFadingOut()
		or (target ~= nil and target:IsActive())
		or targetFunctions:IsFadingOut("targetCastbar")
		or (focus ~= nil and focus:IsActive())
		or targetFunctions:IsFadingOut("focusCastbar")
		or (pet ~= nil and pet:IsActive())
		or functions.PetCastbar:IsFadingOut()
		or otherBars:IsAnyFadingOut()
		or IsSkyridingTextLive()
		or (speedTextOffBar and not functions.Character:IsSpeedSettled())
		or functions.Totems:GetActiveCount() > 0
		or functions.CustomBars:HasActiveTimer()
end

-- Previous tick's HasActiveSelfDrivenBarVariableInUse result, for detecting the tick a cast/timer ends on.
local selfDrivenBarWasInUse = false
-- Previous tick's HasActiveTimers result: a timer can run out mid-tick with nothing marking the lookup dirty.
local classTimersWereActive = false

-- Reused per-call cache by anchor name: whether Show finds the anchor enabled and visible.
local anchorsShown = {}

-- Reusable table for passing to GetReturnText (avoids per-entry table allocation)
local barTextBuffer = { text = "", color = "" }

-- "|c" .. color by color string, so a visible entry builds no string per tick.
local colorCodes = {}

---Drops the memoized color prefixes so colors no longer in use are freed; ResetColorCaches calls it.
function TRB.Functions.BarText:ClearColorCodes()
	wipe(colorCodes)
end

-- Pre-computed "textFrames"..i key strings (populated on demand, avoids per-frame string concat)
local textFrameKeys = {}
---Returns the cached "textFrames"..i key string for a given bar text entry index, creating it on first access to avoid per-frame string concatenation
---@param i integer The 1-based bar text entry index
---@return string key The cached key string (e.g. "textFrames1")
local function GetTextFrameKey(i)
	local key = textFrameKeys[i]
	if key == nil then
		key = "textFrames" .. i
		textFrameKeys[i] = key
	end
	return key
end

---An enabled entry as a bar text pass draws it, with what its frame last drew.
---@class TRB.Classes.BarTextDisplayRecord : TRB.Classes.BarTextRenderState
---@field public index integer # Its index in the drawn list, and its text frame's
---@field public entry TRB.Classes.Settings.DisplayTextEntry
---@field public frameCache table
---@field public textFrame TRB.Classes.BarTextFrame?
---@field public isCurrent boolean # Whether its frame shows its binding's values, so only a change in them draws it again
---@field public sourceText string? # The entry's text as last resolved
---@field public text string? # What sourceText renders, with a custom bar's own variables named
---@field public prefix string? # Its "|c" color prefix as last resolved from settings
---@field public previewText string?
---@field public engineFailures integer?

---An anchor with the enabled entries on it.
---@class TRB.Classes.BarTextDisplayAnchor
---@field public name string
---@field public plan TRB.Classes.BarTextAnchorPlan
---@field public groupKey string? # The bar group the anchor rides, when its plan names one
---@field public isFading (fun(): boolean)?
---@field public isPolled boolean # Whether more than the visibility version decides if it shows
---@field public restingState integer? # The ANCHOR_STATE_ it has while its bar is not fading
---@field public records TRB.Classes.BarTextDisplayRecord[]
---@field public state integer? # The ANCHOR_STATE_ it was last found in
---@field public level string? # The strata its entries' frames were last raised to
---@field public framesShown boolean? # Whether Show last left its entries' frames shown

---The entries on one anchor that are limited to a share of the width of the frame they are bound to.
---@class TRB.Classes.BarTextWidthLimit
---@field public parent Frame
---@field public records TRB.Classes.BarTextDisplayRecord[]
---@field public width number? # The parent's width the limits were last worked out from

---What the bar text passes draw from until an entry, an anchor, or a text frame changes.
---@class TRB.Classes.BarTextDisplayList
---@field public source TRB.Classes.Settings.DisplayTextEntry[] # What the list was built from, with count and frameCaches
---@field public count integer
---@field public frameCaches table
---@field public epoch integer? # The settings edit epoch its records' colors were resolved in
---@field public anchors TRB.Classes.BarTextDisplayAnchor[]
---@field public screenAnchor TRB.Classes.BarTextDisplayAnchor?
---@field public widthLimits TRB.Classes.BarTextWidthLimit[]
---@field public liveAnchors TRB.Classes.BarTextDisplayAnchor[] # Those that polling or a fade can change, on a bar that showed at the last full walk
---@field public barGroups table? # What the last full walk ran against, with strata and visibilityVersion; nil walks again
---@field public strata string?
---@field public visibilityVersion integer?
---@field public framesVersion integer? # The visibility version Show last placed every frame at, with framesGroups; nil has it go through every entry
---@field public framesGroups table?
---@field public isWatching boolean # Whether the three lists below still match what shows
---@field public watchesScreenOnly boolean
---@field public pending TRB.Classes.BarTextDisplayRecord[] # Shown entries to draw whether or not a value changes
---@field public conditional TRB.Classes.BarTextDisplayRecord[] # Shown entries whose conditions choose what they draw
---@field public watched TRB.Classes.BarTextWatchedValue[] # The values on every other shown entry

---Groups a drawn list's enabled entries by anchor for the passes that follow.
---@param barTextList TRB.Classes.Settings.DisplayTextEntry[]
---@param frameCaches table
---@return TRB.Classes.BarTextDisplayList
local function BuildDisplayList(barTextList, frameCaches)
	local entries = #barTextList
	local anchors, widthLimits = {}, {}
	local textFrames = TRB.Frames.textFrames
	local byName, widthLimitOf = {}, {}
	for i = 1, entries do
		local e = barTextList[i]
		if e.enabled then
			local name = e.position.relativeToFrame
			local anchor = byName[name]
			if anchor == nil then
				local plan = anchorPlans[name] or GetAnchorPlan(name)
				-- A class that moves a name to another node rebuilds the text frames, so its anchors need no polling.
				anchor = {
					name = name, plan = plan, groupKey = plan.groupKey, isFading = plan.isFading, records = {},
					isPolled = plan.kind == ANCHOR_TOTEM_SLOT or plan.wantsIcon ~= nil,
				}
				byName[name] = anchor
				anchors[#anchors + 1] = anchor
			end
			local tfKey = textFrameKeys[i] or GetTextFrameKey(i)
			local frameCache = frameCaches[tfKey]
			if frameCache == nil then
				frameCache = {}
				frameCaches[tfKey] = frameCache
			end
			local textFrame = textFrames[i]
			local record = { index = i, entry = e, frameCache = frameCache, textFrame = textFrame, isCurrent = false }
			anchor.records[#anchor.records + 1] = record
			-- Text bound to the screen has no width to follow.
			local parent = e.constrainToParent and textFrame ~= nil and textFrame:GetParent() or nil
			if parent ~= nil and parent ~= UIParent then
				local widthLimit = widthLimitOf[name]
				if widthLimit == nil or widthLimit.parent ~= parent then
					widthLimit = { parent = parent, records = {} }
					widthLimitOf[name] = widthLimit
					widthLimits[#widthLimits + 1] = widthLimit
				end
				widthLimit.records[#widthLimit.records + 1] = record
			end
		end
	end
	return {
		source = barTextList, count = entries, frameCaches = frameCaches,
		anchors = anchors, screenAnchor = byName.UIParent, widthLimits = widthLimits, liveAnchors = {},
		isWatching = false, watchesScreenOnly = false, pending = {}, conditional = {}, watched = {},
	}
end

---Forgets what a list took from settings, which the options window edits in place.
---@param list TRB.Classes.BarTextDisplayList
local function ForgetSettings(list)
	-- A class can read them to resolve an anchor.
	list.visibilityVersion = nil
	list.framesVersion = nil
	for a = 1, #list.anchors do
		local records = list.anchors[a].records
		for r = 1, #records do
			records[r].prefix = nil
			records[r].isCurrent = false
		end
	end
	for w = 1, #list.widthLimits do
		list.widthLimits[w].width = nil
	end
	list.isWatching = false
end

---The strata bar text draws in. Edit Mode raises every bar stack to DIALOG, which would bury text left below it.
---@return FrameStrata
local function GetBarTextStrata()
	if TRB.Functions.EditMode:IsInEditMode() then
		return "DIALOG"
	end
	return TRB.Data.settings.core.strata.level
end

---How the entries on an anchor stand, for one whose bar shows.
---@param anchor TRB.Classes.BarTextDisplayAnchor
---@param barsChanged boolean # The visibility version moved, so an anchor that isn't polled can have changed too
---@return integer # An ANCHOR_STATE_
local function GetAnchorState(anchor, barsChanged)
	if barsChanged or anchor.isPolled then
		local character = TRB.Data.character
		local _, isEnabled, isVisible = ResolveAnchorPlan(anchor.plan, anchor.name, character.classId, character.specId)
		anchor.restingState = (isEnabled and isVisible) and ANCHOR_STATE_SHOWN or ANCHOR_STATE_HIDDEN
	end
	local isFading = anchor.isFading
	if isFading ~= nil and isFading() then
		return ANCHOR_STATE_FADING
	end
	return anchor.restingState
end

---@param list TRB.Classes.BarTextDisplayList
---@param anchor TRB.Classes.BarTextDisplayAnchor
---@param state integer
---@param strataLevel FrameStrata
local function SetAnchorState(list, anchor, state, strataLevel)
	local records = anchor.records
	if anchor.state ~= state then
		anchor.state = state
		list.isWatching = false
		if state == ANCHOR_STATE_HIDDEN then
			-- A hidden anchor's entries are marked once, then cost nothing until it shows again.
			for r = 1, #records do
				records[r].frameCache.written = false
				records[r].isCurrent = false
			end
		end
	end
	if state ~= ANCHOR_STATE_FADING and anchor.level ~= strataLevel then
		anchor.level = strataLevel
		for r = 1, #records do
			local record = records[r]
			local frameCache = record.frameCache
			if frameCache.level ~= strataLevel then
				local textFrame = record.textFrame
				if textFrame ~= nil then
					textFrame:SetFrameLevel(TRB.Data.constants.frameLevels.barText)
					textFrame:SetFrameStrata(strataLevel)
				end
				frameCache.level = strataLevel
			end
		end
	end
end

---Brings every anchor's state up to date. Only the visibility version, the strata, or the bars themselves change most
---of them, so between those a pass asks the live anchors alone.
---@param list TRB.Classes.BarTextDisplayList
---@param strataLevel FrameStrata
local function UpdateAnchorStates(list, strataLevel)
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
	local visibilityVersion = TRB.Classes.BarGroup.visibilityVersion
	local liveAnchors = list.liveAnchors
	if list.visibilityVersion == visibilityVersion and list.barGroups == barGroups and list.strata == strataLevel then
		for a = 1, #liveAnchors do
			local anchor = liveAnchors[a]
			local state = GetAnchorState(anchor, false)
			if anchor.state ~= state or anchor.level ~= strataLevel then
				SetAnchorState(list, anchor, state, strataLevel)
			end
		end
		return
	end

	-- Until this walk finishes, the live anchors are a partial list.
	list.visibilityVersion = nil
	wipe(liveAnchors)
	local anchors = list.anchors
	for a = 1, #anchors do
		local anchor = anchors[a]
		local groupKey = anchor.groupKey
		local barGroup = groupKey ~= nil and barGroups ~= nil and barGroups[groupKey] or nil
		-- Every bar group kind resolves hidden while its group is missing or hidden.
		local state = ANCHOR_STATE_HIDDEN
		if groupKey == nil or (barGroup ~= nil and barGroup.isVisible) then
			state = GetAnchorState(anchor, true)
			if anchor.isPolled or anchor.isFading ~= nil then
				liveAnchors[#liveAnchors + 1] = anchor
			end
		end
		if anchor.state ~= state or anchor.level ~= strataLevel then
			SetAnchorState(list, anchor, state, strataLevel)
		end
	end
	list.visibilityVersion, list.barGroups, list.strata = visibilityVersion, barGroups, strataLevel
end

---Works out the width limits again on every bound frame that changed width.
---@param widthLimits TRB.Classes.BarTextWidthLimit[]
local function ApplyWidthLimits(widthLimits)
	for w = 1, #widthLimits do
		local widthLimit = widthLimits[w]
		local parent = widthLimit.parent
		local width = parent:GetWidth()
		-- A collapsed bar can show between ticks, so its text keeps the width it had.
		if widthLimit.width ~= width and width >= 1 then
			widthLimit.width = width
			local records = widthLimit.records
			for r = 1, #records do
				local record = records[r]
				local font = record.textFrame.font
				if font ~= nil then
					ApplyBarTextWidthConstraint(font, record.entry, parent)
				end
			end
		end
	end
end

---The "|c" color prefix an entry's settings give its text.
---@param entry TRB.Classes.Settings.DisplayTextEntry
---@param defaultColor any # The display text's default color: the table that holds it, or the color itself
---@return string
local function GetEntryColorPrefix(entry, defaultColor)
	local color = entry.color and entry.color.color
	if entry.useDefaultFontColor then
		local defaultColorType = type(defaultColor)
		if defaultColorType == "table" then
			color = defaultColor.color
		elseif defaultColorType == "string" then
			color = defaultColor
		end
	end
	color = color or "FFFFFFFF"

	local prefix = colorCodes[color]
	if prefix == nil then
		prefix = "|c" .. color
		colorCodes[color] = prefix
	end
	return prefix
end

---Draws one shown entry, whatever its settings say by now.
---@param list TRB.Classes.BarTextDisplayList
---@param record TRB.Classes.BarTextDisplayRecord
---@param visibilityRefresh boolean? # Its frame may have lost its text, so write it whether or not it changed
---@param previewActive boolean
---@param defaultColor any
local function DrawEntry(list, record, visibilityRefresh, previewActive, defaultColor)
	local e = record.entry
	local prefix = record.prefix
	if prefix == nil then
		prefix = GetEntryColorPrefix(e, defaultColor)
		record.prefix = prefix
	end
	local entryText = record.text
	if entryText == nil or record.sourceText ~= e.text then
		entryText = ResolveEntryText(e)
		record.sourceText = e.text
		record.text = entryText
	end
	-- A frame hidden or never written may hold stale text, so it bypasses the unchanged-skip.
	local forceWrite = visibilityRefresh or not record.frameCache.written
	-- An entry that keeps throwing latches to legacy so it stops paying for both paths
	-- every tick; the latch clears whenever the list is built again.
	local engineFailures = record.engineFailures or 0
	if engineFailures > 0 and record.sigText ~= entryText then
		engineFailures = 0
	end
	local renderOk, rendered, returnText = false, false, nil
	if previewActive then
		-- Preview Mode and Edit Mode show where each Bar Text Area sits by writing its name.
		local name = e.name
		if name == nil or name == "" then
			name = L["BarText"]
		end
		returnText = prefix .. name
		rendered = forceWrite or record.previewText ~= returnText
		record.previewText = returnText
		renderOk = true
	elseif engineFailures < maxEngineFailures then
		renderOk, rendered, returnText = pcall(RenderBarTextEntry, record, entryText, prefix, forceWrite)
		if not renderOk then
			record.engineFailures = engineFailures + 1
		elseif engineFailures > 0 then
			record.engineFailures = nil
		end
	end
	if not renderOk then
		barTextBuffer.text = entryText
		barTextBuffer.color = prefix
		returnText = GetReturnText(barTextBuffer)
		rendered = true
	end

	if rendered then
		if record.textFrame == nil then
			-- Frame list is out of sync; rebuild and try once.
			TRB.Functions.BarText:CreateBarTextFrames()
			record.textFrame = TRB.Frames.textFrames[record.index]
		end
		if record.textFrame ~= nil then
			pcall(TryUpdateText, record.textFrame, returnText)
		end
		record.frameCache.written = true
	end
	-- An entry with no compiled conditions has them walked on every pass.
	local isCurrent = renderOk and not previewActive and record.sigFn ~= false and record.textFrame ~= nil
	if record.isCurrent ~= isCurrent then
		record.isCurrent = isCurrent
		list.isWatching = false
	end
end

---Draws every entry that shows.
---@param list TRB.Classes.BarTextDisplayList
---@param screenOnly boolean
---@param visibilityRefresh boolean?
---@param previewActive boolean
---@param defaultColor any
local function DrawShownEntries(list, screenOnly, visibilityRefresh, previewActive, defaultColor)
	local anchors = list.anchors
	for a = 1, #anchors do
		local anchor = anchors[a]
		if anchor.state == ANCHOR_STATE_SHOWN and (not screenOnly or anchor == list.screenAnchor) then
			local records = anchor.records
			for r = 1, #records do
				DrawEntry(list, records[r], visibilityRefresh, previewActive, defaultColor)
			end
		end
	end
end

---Sorts the entries that show by what a pass has to look at to find out whether they changed.
---@param list TRB.Classes.BarTextDisplayList
---@param screenOnly boolean
local function WatchShownEntries(list, screenOnly)
	local pending, conditional, watched = list.pending, list.conditional, list.watched
	wipe(pending)
	wipe(conditional)
	wipe(watched)
	local anchors = list.anchors
	for a = 1, #anchors do
		local anchor = anchors[a]
		if anchor.state == ANCHOR_STATE_SHOWN and (not screenOnly or anchor == list.screenAnchor) then
			for _, record in ipairs(anchor.records) do
				if not record.isCurrent then
					pending[#pending + 1] = record
				elseif record.sigFn ~= 0 then
					conditional[#conditional + 1] = record
				else
					for _, item in ipairs(record.binding.watched) do
						watched[#watched + 1] = item
					end
				end
			end
		end
	end
	list.isWatching, list.watchesScreenOnly = true, screenOnly
end

---Draws the shown entries whose conditions or values changed since they were last drawn.
---@param list TRB.Classes.BarTextDisplayList
---@param screenOnly boolean
---@param defaultColor any
local function DrawChangedEntries(list, screenOnly, defaultColor)
	if not list.isWatching or list.watchesScreenOnly ~= screenOnly then
		WatchShownEntries(list, screenOnly)
	end
	local pending = list.pending
	for r = 1, #pending do
		DrawEntry(list, pending[r], false, false, defaultColor)
	end

	local issecretvalue = issecretvalue
	local lookup, lookupLogic, class = TRB.Data.lookup, TRB.Data.lookupLogic, TRB.Functions.Class
	local conditional = list.conditional
	for r = 1, #conditional do
		local record = conditional[r]
		if record.sigFn(class, lookupLogic) ~= record.signature then
			local rendered, text = RenderBarTextEntry(record, record.text, record.prefix, false)
			if rendered then
				pcall(TryUpdateText, record.textFrame, text)
			end
		else
			local items = record.binding.watched
			for i = 1, #items do
				local item = items[i]
				local value = lookup[item.var]
				if issecretvalue(value) or item.drawn ~= value then
					pcall(TryUpdateText, record.textFrame, FormatEntryText(record))
					break
				end
			end
		end
	end

	local watched = list.watched
	local drawn = nil
	for i = 1, #watched do
		local item = watched[i]
		local value = lookup[item.var]
		if issecretvalue(value) or item.drawn ~= value then
			local record = item.record --[[@as TRB.Classes.BarTextDisplayRecord]]
			-- An entry's values sit together, and drawing it brings all of them up to date.
			if record ~= drawn then
				drawn = record
				pcall(TryUpdateText, record.textFrame, FormatEntryText(record))
			end
		end
	end
end

---Draws the text whose content changed, or all that shows after a change to the bars or the settings.
---@param displayText TRB.Classes.Settings.DisplayText
---@param screenOnly boolean # No bar renders, so only text bound to the screen is drawn
---@param visibilityRefresh boolean?
local function DrawBarText(displayText, screenOnly, visibilityRefresh)
	local barTextList = displayText.barText
	local frameCaches = TRB.Data.cache.values.frame
	local list = displayList
	if list == nil or list.source ~= barTextList or list.count ~= #barTextList or list.frameCaches ~= frameCaches then
		list = BuildDisplayList(barTextList, frameCaches)
		displayList = list
	end

	local previewActive = TRB.Functions.EditMode:IsShowingAllBars()
	-- Edit Mode shows every bar too, so nothing else has to ask about it.
	local strataLevel = previewActive and GetBarTextStrata() or TRB.Data.settings.core.strata.level
	local drawAll = visibilityRefresh or previewActive
	local editEpoch = TRB.Data.editEpoch or TRB.Functions.Settings:GetEditEpoch()
	if list.epoch ~= editEpoch then
		list.epoch = editEpoch
		ForgetSettings(list)
		drawAll = true
	end

	if not screenOnly then
		UpdateAnchorStates(list, strataLevel)
	elseif list.screenAnchor ~= nil then
		SetAnchorState(list, list.screenAnchor, ANCHOR_STATE_SHOWN, strataLevel)
	end
	ApplyWidthLimits(list.widthLimits)

	local defaultColor = displayText.default and displayText.default.color
	-- An entry that throws is left to a walk that draws each on its own.
	if drawAll or not pcall(DrawChangedEntries, list, screenOnly, defaultColor) then
		DrawShownEntries(list, screenOnly, visibilityRefresh, previewActive, defaultColor)
	end
end

---Updates the resource bar text based on the settings
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param refreshText boolean
function TRB.Functions.BarText:UpdateResourceBarText(settings, refreshText)
	-- Consume the visibility-refresh flag set by ProcessBars on hidden→visible
	-- transition. When true, we must bypass the early-out AND force all bar text
	-- entries to be processed, ensuring text content is written to frames that
	-- were just made visible (they may have empty/stale text from when the bar
	-- was hidden).
	local visibilityRefresh = TRB.Data.barTextVisibilityRefreshNeeded
	if visibilityRefresh then
		TRB.Data.barTextVisibilityRefreshNeeded = false
	end

	-- Early-out: if nothing changed since the last refresh and no timers are
	-- ticking down, all lookup values are identical to last tick — skip the refresh and
	-- bar text rendering entirely. During combat $inCombatTime keeps changing, so we
	-- always refresh when in combat. A pending visibility refresh also bypasses this.
	-- An active cast bar bypasses it too -- its $castTimeRemaining etc. change every frame and must keep
	-- updating even out of combat / when every other bar is hidden -- BUT only when an enabled bar text
	-- entry actually references a cast-bar variable. A live cast that no bar text shows is irrelevant here,
	-- so it no longer forces a full per-frame refresh (the cast bar's own fill/text render independently).
	local selfDrivenBarInUse = HasActiveSelfDrivenBarVariableInUse()
	-- The tick a cast/timer ends on: one final pass has to write out its now-empty variables.
	local selfDrivenBarEnded = selfDrivenBarWasInUse and not selfDrivenBarInUse
	selfDrivenBarWasInUse = selfDrivenBarInUse
	-- In combat only $inCombatTime moves on its own, for a spec whose other text inputs all mark the lookup dirty.
	local inCombat = TRB.Data.character.inCombat
	local combatNeedsTick = false
	local combatSecond = nil
	if inCombat then
		local activeVariables = TRB.Data.activeVariables
		if activeVariables == nil or not TRB.Functions.Class:HasEventDrivenCombatText() then
			combatNeedsTick = true
		elseif activeVariables["$inCombatTime"] then
			local combatStartTime = TRB.Data.character.combatStartTime
			local elapsed = combatStartTime ~= nil and GetTime() - combatStartTime or 0
			combatSecond = elapsed > 0 and math.floor(elapsed) or -1
			combatNeedsTick = not inCombatTimeWholeSeconds or combatSecond ~= lastCombatSecond
		end
	end
	local classTimersActive = TRB.Functions.Class:HasActiveTimers()
	-- The tick the last class timer ends on: one final pass writes out its now-empty variables.
	local classTimersEnded = classTimersWereActive and not classTimersActive
	classTimersWereActive = classTimersActive
	if not visibilityRefresh and not selfDrivenBarEnded and not classTimersEnded and not TRB.Data.lookupDirty and not combatNeedsTick and not selfDrivenBarInUse and not classTimersActive then
		-- Custom threshold lines are checked on every tick in combat, and out of it while no bar text was ever shown.
		if inCombat or TRB.Frames.textFrames[1] == nil then
			TRB.Functions.Threshold:UpdateCustomThresholdLines(settings, TRB.Frames.barGroups)
		end
		return
	end
	local isDirty = TRB.Data.lookupDirty
	TRB.Data.lookupDirty = false
	lastCombatSecond = combatSecond

	-- Callers only set refreshText while a resource bar renders, so a cast/timer must drive its own write:
	-- without this its text never updates when every resource bar is set to Never Show.
	refreshText = refreshText or selfDrivenBarInUse or selfDrivenBarEnded

	-- Rebuild the active variable set if it was invalidated (bar text changed, spec switch, etc.)
	if TRB.Data.activeVariables == nil then
		TRB.Functions.BarText:BuildActiveVariableSet(settings)
	end

	--Always refresh the lookup data as this also updates the global variable used by other addons/WAs
	TRB.Functions.BarText:RefreshLookupDataBase(settings)
	TRB.Functions.RefreshLookupData(isDirty)

	--Only parse bar text if we need to refresh the text (or if there are Screen-bound entries)
	if settings ~= nil and settings.displayText ~= nil then
		local displayText = settings.displayText --[[@as TRB.Classes.Settings.DisplayText]]
		-- Ensure frames exist before trying to update them.
		-- This used to be guaranteed by the legacy bar constructor; the OOP bar system must do this too.
		if TRB.Frames.textFrames[1] == nil and #displayText.barText > 0 then
			TRB.Functions.BarText:CreateBarTextFrames()
		end
		DrawBarText(displayText, not (refreshText or visibilityRefresh), visibilityRefresh)
	end

	TRB.Functions.Threshold:UpdateCustomThresholdLines(settings, TRB.Frames.barGroups)
end

---Runs the shared visibility + bar text pipeline now instead of on the next 20Hz tick, for self-driven
---bars that go on screen mid-tick. Marking lookup dirty forces the render past the early-out.
function TRB.Functions.BarText:RenderNow()
	if not TRB.Data.specSupported or TRB.Functions.Bar:IsRenderTransitionActive() then
		return
	end
	local specCache = TRB.Data.specCache and TRB.Data.specCache[TRB.Data.character.compositeKey]
	local settings = specCache and specCache.settings
	if settings == nil then
		return
	end
	TRB.Functions.Character:FlushHealthValues()
	TRB.Functions.Bar:HideResourceBar()
	self:MarkLookupDirty()
	self:UpdateResourceBarText(settings, true)
end

---Repositions an existing bar text frame without rebuilding all bar text frames.
---@param entryIndex integer
---@param classId integer?
---@param specId integer?
---@return boolean
function TRB.Functions.BarText:RepositionBarTextEntry(entryIndex, classId, specId)
	classId = classId or TRB.Data.character.classId
	specId = specId or TRB.Data.character.specId

	if classId ~= TRB.Data.character.classId or specId ~= TRB.Data.character.specId then
		return false
	end

	local className, specName = TRB.Functions.Character:GetClassAndSpecializationNames(classId, specId, true)
	local compositeKey = TRB.Functions.Character:GetCompositeKey(className, specName)
	local settings = TRB.Data.specCache[compositeKey] and TRB.Data.specCache[compositeKey].settings
	local displayText = settings and settings.displayText
	local textFrames = TRB.Frames.textFrames
	local entry = displayText and displayText.barText and displayText.barText[entryIndex]

	if entry == nil or textFrames == nil or textFrames[entryIndex] == nil then
		return false
	end

	local font = textFrames[entryIndex].font
	if font == nil then
		return false
	end

	-- The entry may have moved to another anchor.
	displayList = nil
	for anchorKey, style in pairs(engineTimerStyles) do
		if style then
			style.source = nil
		else
			engineTimerStyles[anchorKey] = nil
		end
	end

	local relativeToFrame
	local isEnabled = true
	if entry.position.relativeToFrame == "UIParent" then
		relativeToFrame = UIParent
	elseif entry.position.relativeToFrame ~= "AllComboPoints" then
		relativeToFrame, isEnabled, _ = TRB.Functions.BarText:GetAnchorFrame(entry.position.relativeToFrame, classId, specId)
		if relativeToFrame == nil and isEnabled then
			relativeToFrame = _G["TwintopResourceBarFrame_" .. entry.position.relativeToFrame]
		end
	end

	textFrames[entryIndex]:SetFrameLevel(TRB.Data.constants.frameLevels.barText)
	textFrames[entryIndex]:SetFrameStrata(GetBarTextStrata())

	if relativeToFrame ~= nil and entry.enabled and isEnabled then
		font:ClearAllPoints()
		font:SetPoint(entry.position.relativeTo, relativeToFrame, entry.position.relativeTo, entry.position.xPos, entry.position.yPos)
		ApplyBarTextWidthConstraint(font, entry, relativeToFrame)
		textFrames[entryIndex]:SetParent(relativeToFrame)
		textFrames[entryIndex]:ClearAllPoints()
		textFrames[entryIndex]:SetAllPoints(font)

		if TRB.Functions.Bar:IsRenderTransitionActive() then
			font:Hide()
			textFrames[entryIndex]:Hide()
		else
			font:Show()
			textFrames[entryIndex]:Show()
		end
	else
		textFrames[entryIndex]:Hide()
		font:Hide()
	end

	return true
end

---The file a bar text font draws with, from its saved name; an entry without a name draws the default, as the #578
---backfill drew it. Never writes the entry, which is the saved table.
---@param fontFaceName string?
---@param fallbackFontFace string
---@return string
local function ResolveFontFace(fontFaceName, fallbackFontFace)
	return TRB.Functions.LibSharedMedia:Resolve("font", fontFaceName, fallbackFontFace, fallbackFontFace)
end

---An entry's font after its Use Default choices.
---@param displayText TRB.Classes.Settings.DisplayText
---@param e TRB.Classes.Settings.DisplayTextEntry
---@param fallbackFontFace string
---@param defaultFontFace string
---@return string fontFace, number fontSize, string fontOutline, table? fontShadow
local function ResolveEntryFont(displayText, e, fallbackFontFace, defaultFontFace)
	local fontFace
	local fontSize = e.fontSize

	if e.useDefaultFontFace then
		fontFace = defaultFontFace
	else
		fontFace = ResolveFontFace(e.fontFaceName, fallbackFontFace)
	end

	if e.useDefaultFontSize then
		fontSize = displayText.default.fontSize
	end

	local fontOutline = e.fontOutline or "OUTLINE"
	if e.useDefaultFontOutline then
		fontOutline = displayText.default.fontOutline or "OUTLINE"
	end

	local fontShadow = e.fontShadow
	if e.useDefaultFontShadow and displayText.default.fontShadow then
		-- Inherit only appearance (color, offsets) from spec defaults; enabled stays per-entry
		fontShadow = fontShadow or {}
		fontShadow = {
			enabled = fontShadow.enabled,
			color = displayText.default.fontShadow.color,
			xOffset = displayText.default.fontShadow.xOffset,
			yOffset = displayText.default.fontShadow.yOffset,
		}
	end
	return fontFace, fontSize, fontOutline, fontShadow
end

---Builds the engine countdown style from the first entry on an anchor that the engine draws.
---@param displayText TRB.Classes.Settings.DisplayText
---@param anchorKey string
---@return TRB.AuraEngineTextStyle?
local function BuildEngineTimerStyle(displayText, anchorKey)
	local fallbackFontFace = TRB.Data.constants.defaultSettings.fonts.fontFace
	for i = 1, #displayText.barText do
		local e = displayText.barText[i]
		if e.position ~= nil and e.position.relativeToFrame == anchorKey and IsEngineDrawnEntry(e) then
			local fontFace, fontSize, fontOutline, fontShadow = ResolveEntryFont(displayText, e, fallbackFontFace,
				ResolveFontFace(displayText.default.fontFaceName, fallbackFontFace))
			local color = e.color and e.color.color
			if e.useDefaultFontColor then
				local defaultColor = displayText.default and displayText.default.color
				if type(defaultColor) == "table" then
					color = defaultColor.color
				elseif type(defaultColor) == "string" then
					color = defaultColor
				end
			end
			local shadow = fontShadow ~= nil and fontShadow.enabled and fontShadow or nil
			return {
				version = 0,
				source = e,
				point = e.position.relativeTo,
				x = e.position.xPos,
				y = e.position.yPos,
				justifyH = e.fontJustifyHorizontal,
				font = fontFace,
				fallbackFont = fallbackFontFace,
				size = fontSize,
				flags = fontOutline,
				color = color or "FFFFFFFF",
				shadowColor = shadow and (shadow.color or "FF000000") or nil,
				shadowX = shadow and (shadow.xOffset or 1) or nil,
				shadowY = shadow and (shadow.yOffset or -1) or nil,
			}
		end
	end
	return nil
end

---Names the one entry text on an anchor whose countdown the aura engine draws where bar text can't read the time.
---@param anchorKey string # The bar's bar text anchor, e.g. "EnrageBar"
---@param text string # The exact entry text, e.g. "{$enrageTime}[$enrageTime]"
function TRB.Functions.BarText:RegisterEngineTimer(anchorKey, text)
	engineTimerTexts[anchorKey] = text
end

---The countdown style for AuraEngine:SetText, taken from the bar text area holding the anchor's registered timer
---text, or nil where bar text draws the timer itself. Cheap enough to call every update.
---@param displayText TRB.Classes.Settings.DisplayText
---@param anchorKey string
---@return TRB.AuraEngineTextStyle?
function TRB.Functions.BarText:GetEngineTimerStyle(displayText, anchorKey)
	if hasanysecretcaps == nil then
		return nil
	end
	local style = engineTimerStyles[anchorKey]
	-- An edited entry text keeps the frames, so the cached style checks its own entry.
	if style == nil or (style and (style.source == nil or not IsEngineDrawnEntry(style.source))) then
		local built = BuildEngineTimerStyle(displayText, anchorKey)
		if built ~= nil then
			local same = false
			if style then
				same = true
				for _, field in ipairs(engineTimerStyleFields) do
					same = same and style[field] == built[field]
				end
			end
			if style and same then
				style.source = built.source
				built = style
			else
				-- The engine repaints on a new version alone.
				engineTimerStyleVersion = engineTimerStyleVersion + 1
				built.version = engineTimerStyleVersion
			end
		end
		style = built or false
		engineTimerStyles[anchorKey] = style
	end
	return style or nil
end

-- The character's own list behind each drawn list that carries another spec's bound text.
---@type table<table, table>
local ownListOf = setmetatable({}, { __mode = "k" })

---Brings the character's drawn bar text list in line with the displayed custom bars: while a form shows another
---specialization's, the text bound to them follows the character's own entries.
---@param displayText TRB.Classes.Settings.DisplayText # The character's composed display text
function TRB.Functions.BarText:ApplyDisplayedBoundText(displayText)
	local own = ownListOf[displayText.barText] or displayText.barText
	local drawn = own
	local bound = TRB.Functions.CustomBars:GetDisplayedBoundText()
	if bound ~= nil and #bound > 0 then
		drawn = {}
		for index, entry in ipairs(own) do
			drawn[index] = entry
		end
		for _, entry in ipairs(bound) do
			drawn[#drawn + 1] = entry
		end
		ownListOf[drawn] = own
	end
	if displayText.barText ~= drawn then
		displayText.barText = drawn
		-- The entries that came or went name variables of their own.
		TRB.Data.activeVariables = nil
	end
end

---Builds the required bar text frames
---@param classId integer?
---@param specId integer?
function TRB.Functions.BarText:CreateBarTextFrames(classId, specId)
	classId = classId or TRB.Data.character.classId
	specId = specId or TRB.Data.character.specId

	-- Don't do this if we're not modifying the current spec's bar text
	if classId ~= TRB.Data.character.classId or specId ~= TRB.Data.character.specId then
		-- A form showing that spec's custom bars draws the text bound to them.
		if not TRB.Functions.CustomBars:IsDisplayedSpec(classId, specId) then
			return
		end
		classId, specId = TRB.Data.character.classId, TRB.Data.character.specId
		self:ClearBarTextCacheHash()
		TRB.Data.activeVariables = nil
		self:InvalidateLookupMemoization()
	end

	-- New font strings start empty; drop what each entry last drew so every one rewrites.
	displayList = nil
	-- The engine countdown's style comes from these entries; a kept style keeps its version if nothing changed.
	for anchorKey, style in pairs(engineTimerStyles) do
		if style then
			style.source = nil
		else
			engineTimerStyles[anchorKey] = nil
		end
	end

	local className, specName = TRB.Functions.Character:GetClassAndSpecializationNames(classId, specId, true)
	local cache = TRB.Data.specCache[TRB.Functions.Character:GetCompositeKey(className, specName)]
	-- A character without a specialization has no bar text.
	if cache == nil then
		return
	end
	local settings = cache.settings
	self:ApplyDisplayedBoundText(settings.displayText)

	---@type TRB.Classes.BarTextFrame[]
	local textFrames = TRB.Frames.textFrames
	local displayText = settings.displayText --[[@as TRB.Classes.Settings.DisplayText]]
	
	local entries = #displayText.barText
	local frameCount = 1
	if entries > 0 then
		local fallbackFontFace = TRB.Data.constants.defaultSettings.fonts.fontFace
		local defaultFontFace = ResolveFontFace(displayText.default.fontFaceName, fallbackFontFace)

		for i = 1, entries do
			local e = displayText.barText[i]

			local fontJustifyHorizontal = e.fontJustifyHorizontal
			local fontFace, fontSize, fontOutline, fontShadow = ResolveEntryFont(displayText, e, fallbackFontFace, defaultFontFace)

			local relativeTo = e.position.relativeTo
			---@type Frame
			local relativeToFrame
			local isEnabled = true
			
			if e.position.relativeToFrame == "UIParent" then
				relativeToFrame = UIParent
			elseif e.position.relativeToFrame == "AllComboPoints" then
			else
				-- Capture isVisible but don't use it for frame creation - parenting needs the frame regardless
				relativeToFrame, isEnabled, _ = TRB.Functions.BarText:GetAnchorFrame(e.position.relativeToFrame, classId, specId)

				if relativeToFrame == nil and isEnabled then
					relativeToFrame = _G["TwintopResourceBarFrame_"..e.position.relativeToFrame]
				end
			end
			
			if textFrames[frameCount] == nil then
				textFrames[frameCount] = CreateFrame("Frame", "TwintopResourceBarFrame_TextFrame"..frameCount, relativeToFrame)
			end

			textFrames[frameCount]:SetFrameLevel(TRB.Data.constants.frameLevels.barText)
			textFrames[frameCount]:SetFrameStrata(GetBarTextStrata())

			if textFrames[frameCount].font == nil then
				textFrames[frameCount].font = TRB.Frames.textFrames[frameCount]:CreateFontString(nil, "BACKGROUND")
			end
			local font = textFrames[frameCount].font

			if relativeToFrame ~= nil and e.enabled and isEnabled then
				font:SetTextColor(255/255, 255/255, 255/255, 1.0)
				font:SetJustifyH(fontJustifyHorizontal)
				-- A registered font whose file won't load leaves the string without a font.
				if not font:SetFont(fontFace, fontSize, fontOutline) then
					font:SetFont(fallbackFontFace, fontSize, fontOutline)
				end

				-- Apply font shadow settings
				if fontShadow and fontShadow.enabled then
					local sr, sg, sb, sa = TRB.Functions.Color:GetRGBAFromString(fontShadow.color or "FF000000", true)
					font:SetShadowColor(sr, sg, sb, sa)
					font:SetShadowOffset(fontShadow.xOffset or 1, fontShadow.yOffset or -1)
				else
					font:SetShadowColor(0, 0, 0, 0)
					font:SetShadowOffset(0, 0)
				end

				-- Clear any stale text from a previous configuration so old bar text
				-- doesn't linger after a reset or entry change.
				font:SetText("")
				font:ClearAllPoints()
				font:SetPoint(relativeTo, relativeToFrame, relativeTo, e.position.xPos, e.position.yPos)
				ApplyBarTextWidthConstraint(font, e, relativeToFrame)
				textFrames[frameCount]:SetParent(relativeToFrame)
				textFrames[frameCount]:ClearAllPoints()
				textFrames[frameCount]:SetAllPoints(font)

				if TRB.Functions.Bar:IsRenderTransitionActive() then
					font:Hide()
					textFrames[frameCount]:Hide()
				else
					font:Show()
					textFrames[frameCount]:Show()
				end
			else
				-- Clear stale text on disabled/hidden frames too
				if font.SetText and font.GetFont and font:GetFont() then
					font:SetText("")
				end
				textFrames[frameCount]:Hide()
				font:Hide()
			end
			frameCount = frameCount + 1
		end
	end
	
	local textFramesEntries = #textFrames
	-- We have extra frames we don't need now, probably because we changed talents/specs/deleted one in config. Hide extras.
	if textFramesEntries >= frameCount then
		for i = frameCount, textFramesEntries do
			textFrames[i]:Hide()
			local extraFont = textFrames[i].font
			if extraFont and extraFont.GetFont and extraFont:GetFont() then
				extraFont:SetText("")
			end
			extraFont:Hide()
		end
	end

	-- All font strings were just cleared to ""; mark lookup dirty so the next tick
	-- repaints instead of early-outing (otherwise text stays blank out of combat).
	TRB.Data.lookupDirty = true
end

---Returns what a Cooldown Manager fed bar text variable renders when the CDM holds no value for it --
---the ability was never added to a viewer, or its group is hidden. Distinct from a known zero: the value
---is unavailable, not absent. The viewer picks the treatment in Global Options; the default is to render
---nothing, so an untracked ability leaves no debris on the bar.
---@param zeroText string? # How this variable renders a zero, used by the "zero" treatment. Callers pass
---                          their own zero rendering so a timer reads "0.0" where a stack count reads "0".
---@return string
function TRB.Functions.BarText:UnknownValue(zeroText)
	local display = TRB.Data.settings.core.cdmUnknownDisplay
	if display == "questionMarks" then
		return "??"
	elseif display == "zero" then
		return zeroText or "0"
	end
	return ""
end

-- m:ss formats by decimal places, the seconds zero-padded to two digits.
local minutesFormatCache = {}

---@param precision integer # Decimal places on the seconds
---@return string
local function GetMinutesFormat(precision)
	local fmt = minutesFormatCache[precision]
	if fmt == nil then
		fmt = "%.0f:%0" .. (precision > 0 and precision + 3 or 2) .. "." .. precision .. "f"
		minutesFormatCache[precision] = fmt
	end
	return fmt
end

---Formats seconds as m:ss, truncated to the decimal places like a clock. Splitting whole steps never carries 60 seconds.
---@param value number
---@param precision integer
---@return string
local function FormatMinutes(value, precision)
	local scale = 10 ^ precision
	local steps = math.floor(value * scale + 0.000001)
	local stepsPerMinute = 60 * scale
	local minutes = math.floor(steps / stepsPerMinute)
	return string.format(GetMinutesFormat(precision), minutes, (steps - minutes * stepsPerMinute) / scale)
end

---Returns a string formatted time value based on settings for precision
---@param value number # Timer value to format
---@param positiveOnly boolean? # Should the timer only ever show a positive number?
---@return string # String formatted value with correct precision based on thresholds
function TRB.Functions.BarText:TimerPrecision(value, positiveOnly)
	if positiveOnly == nil then
		positiveOnly = true
	end

	if issecretvalue(value) then
		-- Secret values cannot be compared, but `string.format` is allowed on them
		-- per the Secret Values rules and produces a secret string that still flows
		-- through `FontString:SetText` for display. Skip the sign and threshold
		-- checks (which would crash) and always render with low precision.
		return string.format(GetPrecisionFormat(TRB.Data.settings.core.timers.precisionLow), value)
	end

	if positiveOnly and value < 0 then
		value = 0
	end

	local timers = TRB.Data.settings.core.timers
	local precision = value >= timers.precisionThreshold and timers.precisionHigh or timers.precisionLow
	if timers.showMinutes and value >= 60 then
		return FormatMinutes(value, precision)
	end
	return string.format(GetPrecisionFormat(precision), value)
end

-- The Timer Precision settings as an engine formatter, and the settings it holds, so it is rebuilt only when they change.
local timerFormatter = nil
local timerFormatterLow, timerFormatterHigh, timerFormatterThreshold, timerFormatterMinutes = nil, nil, nil, nil

---Builds the formatter's breakpoints: a precision change at the threshold, and m:ss from a minute when shown.
---@param low integer
---@param high integer
---@param threshold number
---@param showMinutes boolean
---@return table[]
local function BuildTimerBreakpoints(low, high, threshold, showMinutes)
	local starts = { 0, threshold }
	if showMinutes then
		table.insert(starts, 60)
	end
	table.sort(starts)
	local breakpoints = {}
	local last = nil
	for _, start in ipairs(starts) do
		if start ~= last then
			last = start
			local precision = start >= threshold and high or low
			if showMinutes and start >= 60 then
				-- Rounded down per component, like FormatMinutes, so the seconds never read 60.
				table.insert(breakpoints, { threshold = start, format = GetMinutesFormat(precision), components = {
					{ div = 60, step = 1, rounding = Enum.NumericRuleFormatRounding.Down },
					{ mod = 60, step = 10 ^ -precision, rounding = Enum.NumericRuleFormatRounding.Down },
				} })
			else
				table.insert(breakpoints, { threshold = start, format = GetPrecisionFormat(precision) })
			end
		end
	end
	return breakpoints
end

---Returns a duration object's remaining time formatted like TimerPrecision. The engine formats it, so a secret
---duration still gets the threshold's precision and m:ss instead of always the low precision in seconds.
---@param durationObject any # A LuaDurationObject
---@return string
function TRB.Functions.BarText:DurationTimerPrecision(durationObject)
	return durationObject:FormatRemainingDuration(self:GetTimerFormatter())
end

---The Timer Precision settings as an engine formatter. One shared object, re-pointed when the settings change.
---@return any # A NumericRuleFormatter
function TRB.Functions.BarText:GetTimerFormatter()
	local timers = TRB.Data.settings.core.timers
	local low, high, threshold, showMinutes = timers.precisionLow, timers.precisionHigh, timers.precisionThreshold, timers.showMinutes == true
	if timerFormatter == nil or low ~= timerFormatterLow or high ~= timerFormatterHigh or threshold ~= timerFormatterThreshold
		or showMinutes ~= timerFormatterMinutes then
		timerFormatterLow, timerFormatterHigh, timerFormatterThreshold, timerFormatterMinutes = low, high, threshold, showMinutes
		timerFormatter = timerFormatter or C_StringUtil.CreateNumericRuleFormatter()
		timerFormatter:SetBreakpoints(BuildTimerBreakpoints(low, high, threshold, showMinutes))
	end
	return timerFormatter
end

-- TimerPrecision(0) by precision, so idle timers skip string.format; a precision edit just picks another entry.
local zeroTimerTexts = {}

---Returns TimerPrecision(0) without formatting it again.
---@return string
function TRB.Functions.BarText:ZeroTimerText()
	local timers = TRB.Data.settings.core.timers
	local precision = 0 >= timers.precisionThreshold and timers.precisionHigh or timers.precisionLow
	local text = zeroTimerTexts[precision]
	if text == nil then
		text = string.format(GetPrecisionFormat(precision), 0)
		zeroTimerTexts[precision] = text
	end
	return text
end

---Returns UnknownValue for a timer, looking up its zero text only when the "zero" treatment shows it.
---@return string
function TRB.Functions.BarText:UnknownTimerValue()
	if TRB.Data.settings.core.cdmUnknownDisplay == "zero" then
		return self:ZeroTimerText()
	end
	return self:UnknownValue()
end

---The text of a buff's time left as the Cooldown Manager reads it. Down is a known zero; up with nothing tracking it is
---unknown.
---@param isActive boolean?
---@param remaining number? # secret in combat
---@param remainingText string? # secret in combat; as a viewer formatted it, to its own precision
---@return string
function TRB.Functions.BarText:TrackedTimerText(isActive, remaining, remainingText)
	if not isActive then
		return self:ZeroTimerText()
	elseif remaining ~= nil then
		return self:TimerPrecision(remaining)
	end
	return remainingText or self:UnknownTimerValue()
end

---Whether the bar text in use has any of these variables. Until that is known, it may.
---@param activeVars table<string, boolean>?
---@param variables string[]
---@return boolean
function TRB.Functions.BarText:IsAnyInUse(activeVars, variables)
	if not activeVars then
		return true
	end
	for i = 1, #variables do
		if activeVars[variables[i]] then
			return true
		end
	end
	return false
end

---Refreshes variables that all show one number in one of the text colors, if the bar text in use has any of them.
---@param variables string[]
---@param value number
---@param format string
---@param colorKey string
---@param textColors table # the composed colors.text
---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table<string, boolean>?
function TRB.Functions.BarText:RefreshColoredNumber(variables, value, format, colorKey, textColors, lookup, lookupLogic, prevState, activeVars)
	if not self:IsAnyInUse(activeVars, variables) then
		return
	end
	local color, text = TRB.Functions.Color:GetResolvedTextColor(colorKey, textColors[colorKey].color), nil
	if self.LookupChanged(prevState, variables[1], value, color) then
		text = TRB.Functions.Color:WrapText(color, string.format(format, value))
	end
	for i = 1, #variables do
		local variable = variables[i]
		lookupLogic[variable], lookup[variable] = value, text or lookup[variable]
	end
end

---Refreshes a variable with a buff's time left as the Cooldown Manager reads it.
---@param variable string
---@param buff TRB.Classes.SnapshotBuff
---@param isTracked boolean # false makes the time unknown even while the buff is down
---@param lookup table
---@param lookupLogic table
---@param prevState table
function TRB.Functions.BarText:RefreshTrackedTime(variable, buff, isTracked, lookup, lookupLogic, prevState)
	local isActive, properties, text = buff.isActive, buff.customProperties, nil
	if isTracked then
		text = self:TrackedTimerText(isActive, properties.remaining, properties.remainingText)
	else
		text = self:UnknownTimerValue()
	end
	-- Secret in combat, so logic only learns whether there is a value.
	lookupLogic[variable] = isActive and (properties.remaining ~= nil or properties.remainingText ~= nil)
	if self.LookupChanged(prevState, variable, text) then
		lookup[variable] = text
	end
end

---The text of a buff's stacks as the Cooldown Manager reads them, with the same rules.
---@param isActive boolean?
---@param stacks integer? # secret in combat
---@return string
function TRB.Functions.BarText:TrackedStacksText(isActive, stacks)
	if not isActive then
		return "0"
	elseif stacks ~= nil then
		return string.format("%.0f", stacks)
	end
	return self:UnknownValue("0")
end

---Hides all bar text, except UIParent-bound ("Screen") entries which remain visible
---at full opacity, independent of bar state.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
function TRB.Functions.BarText:Hide(settings)
	if displayList ~= nil then
		displayList.framesVersion = nil
	end
	local textFrames = TRB.Frames.textFrames
	if settings ~= nil and settings.displayText ~= nil then
		local barText = settings.displayText.barText
		local entries = barText and #barText or 0
		for i = 1, #textFrames do
			-- UIParent-attached bar text stays visible even when bars are hidden
			if i <= entries and barText[i] ~= nil
				and barText[i].enabled
				and barText[i].position.relativeToFrame == "UIParent"
				and not TRB.Functions.Bar:IsRenderTransitionActive() then
				textFrames[i]:Show()
				textFrames[i].font:Show()
				-- Screen-bound text is independent of the bar; always fully opaque
				textFrames[i]:SetAlpha(1.0)
			else
				textFrames[i]:Hide()
				textFrames[i].font:Hide()
			end
		end
	else
		for i = 1, #textFrames do
			textFrames[i]:Hide()
			textFrames[i].font:Hide()
		end
	end
end

---Shows or hides a bar text frame and its font, which always go together.
---@param textFrame TRB.Classes.BarTextFrame
---@param isShown boolean
---@return boolean # Whether it was hidden until now
local function SetTextFrameShown(textFrame, isShown)
	if textFrame:IsShown() then
		if not isShown then
			textFrame:Hide()
			textFrame.font:Hide()
		end
		return false
	end
	if isShown then
		textFrame:Show()
		textFrame.font:Show()
	end
	return isShown
end

---Shows the text on every anchor whose bar shows and hides the rest, going through every entry.
---@param barTextList TRB.Classes.Settings.DisplayTextEntry[]
---@param isTransition boolean
---@return boolean # Whether any text was hidden until now
local function ShowEveryEntry(barTextList, isTransition)
	local textFrames = TRB.Frames.textFrames
	local anyBecameVisible = false
	-- Per-call cache: entries sharing the same relativeToFrame skip redundant GetBarTextFrame calls
	wipe(anchorsShown)
	for i = 1, #barTextList do
		local e = barTextList[i]
		local key = e.position.relativeToFrame
		-- A disabled entry hides whatever its anchor, so only enabled entries resolve one.
		local anchorShown = false
		if e.enabled then
			anchorShown = anchorsShown[key]
			if anchorShown == nil then
				anchorShown = IsAnchorShown(anchorPlans[key] or GetAnchorPlan(key), key)
				anchorsShown[key] = anchorShown
			end
		end

		local textFrame = textFrames[i]
		if textFrame ~= nil then
			local isShown = anchorShown and not isTransition
			if SetTextFrameShown(textFrame, isShown) then
				anyBecameVisible = true
			end
			-- Screen-bound text is independent of the bar; always fully opaque
			if isShown and key == "UIParent" then
				textFrame:SetAlpha(1.0)
			end
		end
	end
	return anyBecameVisible
end

---@param list TRB.Classes.BarTextDisplayList
---@param barTextList TRB.Classes.Settings.DisplayTextEntry[]
---@return boolean # Whether a list still holds each enabled entry on its own anchor, and nothing else
local function HoldsEnabledEntries(list, barTextList)
	local enabled = 0
	for i = 1, #barTextList do
		if barTextList[i].enabled then
			enabled = enabled + 1
		end
	end
	local anchors = list.anchors
	for a = 1, #anchors do
		local anchor = anchors[a]
		local records = anchor.records
		for r = 1, #records do
			local entry = barTextList[records[r].index]
			if not entry.enabled or entry.position.relativeToFrame ~= anchor.name then
				return false
			end
		end
		enabled = enabled - #records
	end
	return enabled == 0
end

---Shows and hides the text on the anchors whose bars showed or hid since the last pass over a list's frames.
---@param list TRB.Classes.BarTextDisplayList
---@param barsChanged boolean # The visibility version moved, so an anchor that isn't polled can have changed too
---@return boolean # Whether any text was hidden until now
local function ShowChangedAnchors(list, barsChanged)
	local textFrames = TRB.Frames.textFrames
	local anyBecameVisible = false
	local anchors = list.anchors
	for a = 1, #anchors do
		local anchor = anchors[a]
		if barsChanged or anchor.isPolled then
			local isShown = IsAnchorShown(anchor.plan, anchor.name)
			if anchor.framesShown ~= isShown then
				anchor.framesShown = isShown
				local records = anchor.records
				for r = 1, #records do
					local textFrame = textFrames[records[r].index]
					if textFrame ~= nil and SetTextFrameShown(textFrame, isShown) then
						anyBecameVisible = true
					end
				end
			end
		end
	end
	return anyBecameVisible
end

---Shows all enabled bar text
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
function TRB.Functions.BarText:Show(settings)
	local barTextList = settings.displayText.barText
	local entries = #barTextList
	if entries == 0 then
		return
	end
	local barGroups, visibilityVersion = TRB.Frames.barGroups, TRB.Classes.BarGroup.visibilityVersion
	local isTransition = TRB.Functions.Bar:IsRenderTransitionActive()
	local list = displayList
	if list ~= nil and (isTransition or list.source ~= barTextList or list.count ~= entries
		or list.epoch ~= (TRB.Data.editEpoch or TRB.Functions.Settings:GetEditEpoch())) then
		list.framesVersion = nil
		list = nil
	end

	local anyBecameVisible
	if list ~= nil and list.framesVersion ~= nil then
		anyBecameVisible = ShowChangedAnchors(list, list.framesVersion ~= visibilityVersion or list.framesGroups ~= barGroups)
	else
		anyBecameVisible = ShowEveryEntry(barTextList, isTransition)
		-- The options window turns entries on and off, and moves them, in place.
		if list ~= nil and not HoldsEnabledEntries(list, barTextList) then
			list = nil
		end
		if list ~= nil then
			local anchors = list.anchors
			for a = 1, #anchors do
				anchors[a].framesShown = anchorsShown[anchors[a].name]
			end
		end
	end
	if list ~= nil then
		list.framesVersion, list.framesGroups = visibilityVersion, barGroups
	end

	-- Text that was hidden can hold a stale value, so a pass that draws every entry has to follow.
	if anyBecameVisible then
		self:InvalidateLookupMemoization()
		TRB.Data.barTextVisibilityRefreshNeeded = true
	end
end
