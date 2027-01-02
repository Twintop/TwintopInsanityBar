-- Checks which passes draw a custom threshold line again, and that the others had nothing to write (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
-- What each widget was last told, by widget, then setter.
local watch = { on = false, state = {}, writes = 0 }

---@return string
local function Describe(...)
	local parts = {}
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		parts[i] = type(value) == "number" and ("%.5f"):format(value) or tostring(value)
	end
	return table.concat(parts, ",")
end

---@param widget table
---@param setter string
local function Record(widget, setter, ...)
	watch.writes = watch.writes + 1
	local state = watch.state[widget]
	if state == nil then
		state = { points = "" }
		watch.state[widget] = state
	end
	if setter == "Show" or setter == "Hide" then
		state.shown = setter
	elseif setter == "ClearAllPoints" then
		state.points = ""
	elseif setter == "SetPoint" then
		state.points = state.points .. "(" .. Describe(...) .. ")"
	else
		state[setter] = Describe(...)
	end
end

---@return table<table, table<string, string>>
local function CopyState()
	local copy = {}
	for widget, state in pairs(watch.state) do
		copy[widget] = {}
		for setter, value in pairs(state) do
			copy[widget][setter] = value
		end
	end
	return copy
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1 })
	local meta = getmetatable(desktop.CreateFrame("Frame"))
	local index = meta.__index
	meta.__index = function(self, key)
		local value = index(self, key)
		if watch.on and type(key) == "string" and (key:find("^Set") ~= nil or key == "Show" or key == "Hide" or key == "ClearAllPoints") then
			return function(widget, ...)
				Record(widget, key, ...)
				if type(value) == "function" then
					return value(widget, ...)
				end
			end
		end
		return value
	end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local errors = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		if not ok then
			errors = errors + 1
		end
	end

	local Threshold, Settings, CurveMemo = TRB.Functions.Threshold, TRB.Functions.Settings, TRB.Functions.CurveMemo
	local settings = TRB.Functions.Character:GetActiveSpecCache().settings
	local character, attributes = TRB.Data.character, TRB.Data.snapshotData.attributes
	local thresholds, icons = settings.thresholds, settings.thresholds.icons
	local overlapModes = TRB.Data.constants.thresholdIconOverlapModes
	local frameLevels = TRB.Data.constants.frameLevels
	icons.overlapMode, icons.enabled, icons.desaturated = overlapModes.OFF, true, true
	thresholds.properties.overlapBorder = false
	character.inCombat = true
	settings.bar = settings.bar or {}
	settings.bar.border, settings.bar.fillDirection = 1, "leftRight"
	settings.healthBar = settings.healthBar or {}
	settings.healthBar.border, settings.healthBar.fillDirection = 1, "leftRight"
	settings.comboPoints = settings.comboPoints or {}
	settings.colors.comboPoints = settings.colors.comboPoints or {}
	settings.colors.comboPoints.compressedView = false
	settings.maxResource = nil
	settings.bars = settings.bars or {}
	for _, key in ipairs({ "lineStacks", "lineSecret", "linePercent", "lineActive", "linePower", "lineLive", "lineRecharge", "lineKinds", "lineMana", "lineCast" }) do
		settings.bars[key] = { border = 1, fillDirection = "leftRight" }
	end

	local optionsFrame = CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame
	desktop.ColorPickerFrame:Hide()

	-- The player's resource and health, and counts of what a pass asks for, reads, and looks up.
	local rage, points = desktop.Enum.PowerType.Rage, desktop.Enum.PowerType.ComboPoints
	local world = { power = 0.2, health = 0.9, asked = "", reads = 0, resolved = "", powerMax = 5, liveMax = 5, firstNodes = 1, secondNodes = 2, castMax = 20 }
	desktop.UnitPowerPercent = function(_, powerType, _, curve)
		if world.colorless and curve ~= nil and rawget(curve, "__isColor") then
			return nil
		end
		world.asked = world.asked .. (powerType == points and "points " or "power ")
		return curve ~= nil and curve:Evaluate(world.power) or world.power
	end
	desktop.UnitHealthPercent = function(_, _, curve)
		world.asked = world.asked .. "health "
		return curve ~= nil and curve:Evaluate(world.health) or world.health
	end
	TRB.Data.resource, TRB.Data.resourceFactor = rage, 1
	character.maxResourceUnmodified = 100
	TRB.Data.resource2 = "CUSTOM"

	-- Bars of the kinds a line can sit on, beside the primary bar and the Health bar.
	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	local definitions = {
		lineStacks = { isMultiNode = true, maxNodes = 5 },
		lineSecret = { isMultiNode = true, maxNodes = 5, usesSecretValue = true },
		linePercent = { minMaxMode = "percentage", maxThresholdPercent = 100 },
		lineActive = { isMultiNode = true, maxNodes = 5, thresholdActiveAttribute = "lineSkipActive" },
		linePower = { isMultiNode = true, maxNodes = 5, powerType = points },
		lineLive = { isMultiNode = true, maxNodes = 5, thresholdRuntimeMaxFunc = function() return world.liveMax end },
		lineTimer = { minMaxMode = "custom", thresholdActiveAttribute = "lineSkipActive" },
		lineRecharge = {
			isAmalgamation = true,
			nodeColors = { { key = "word", thresholdMax = 60, thresholdRechargeFunc = function() return world.recharging, world.elapsed, world.duration or 30 end } },
			getNodeCountForKey = function() return 2 end,
			GetColors = function() return {} end,
			GetOrderedNodeKeys = function() return { "word" } end,
		},
		lineKinds = {
			isAmalgamation = true,
			nodeColors = { { key = "first" }, { key = "second" } },
			getNodeCountForKey = function(key) return key == "first" and world.firstNodes or world.secondNodes end,
			GetColors = function() return {} end,
			GetOrderedNodeKeys = function() return { "first", "second" } end,
		},
		lineMana = { minMaxMode = "mana" },
		lineCast = { minMaxMode = "custom", usesSecretValue = true, thresholdMax = 20, thresholdRuntimeMaxFunc = function() return world.castMax end },
	}
	local innerGet = registry.Get
	registry.Get = function(self, key)
		if not world.resolved:find(key, 1, true) then
			world.resolved = world.resolved .. key .. " "
		end
		return definitions[key] or innerGet(self, key)
	end
	attributes.lineSkipActive = true

	---@return table
	local function NewNode()
		local frame = CreateFrame("StatusBar")
		local node = { frame = frame, value = 0, min = 0, max = 1 }
		frame:SetSize(40, 20)
		frame.GetValue = function()
			world.reads = world.reads + 1
			return node.value
		end
		frame.GetMinMaxValues = function() return node.min, node.max end
		node.GetFrame = function() return node.frame end
		node.GetThresholds = function() return {} end
		return node
	end
	---A bar whose nodes the test sets, in place of a real one.
	---@param count integer
	---@return table
	local function NewGroup(count)
		local container = CreateFrame("Frame")
		local group = { nodes = {}, nodeCount = count, maxNodes = count, growthDirection = "leftRight", hold = {} }
		for i = 1, count do
			group.nodes[i] = NewNode()
		end
		group.GetNode = function(_, i) return group.nodes[i] end
		group.GetContainerFrame = function() return container end
		return group
	end
	local groups = {
		primary = NewGroup(1),
		health = NewGroup(1),
		secondary = NewGroup(5),
		lineStacks = NewGroup(5),
		lineSecret = NewGroup(5),
		linePercent = NewGroup(1),
		lineActive = NewGroup(5),
		linePower = NewGroup(5),
		lineLive = NewGroup(5),
		lineTimer = NewGroup(1),
		lineRecharge = NewGroup(2),
		lineKinds = NewGroup(4),
		lineMana = NewGroup(1),
		lineCast = NewGroup(1),
		lineAlternate = NewGroup(1),
	}
	local epoch = 0
	---Records a write to a bar's node, as every one of a real node's own setters does.
	---@param group table
	---@param node table
	local function Stamp(group, node)
		epoch = epoch + 1
		node.valueEpoch, group.hold.valueEpoch = epoch, epoch
		node.told = { node.value, node.min, node.max }
	end
	---Records what the test wrote since the last pass. A bound timer and a smoothed fill move on their own.
	local function StampWrites()
		for _, group in pairs(groups) do
			for _, node in ipairs(group.nodes) do
				local told = node.told
				if told == nil or ((told[1] ~= node.value or told[2] ~= node.min or told[3] ~= node.max) and not node.movesAlone) then
					Stamp(group, node)
				end
			end
		end
	end
	---Fills the first count nodes of a bar and empties the rest.
	---@param key string
	---@param count integer
	local function Fill(key, count)
		for i, node in ipairs(groups[key].nodes) do
			node.value = i <= count and 1 or 0
		end
	end
	groups.linePercent.nodes[1].max = 100

	thresholds.customThresholds = {}
	local lines, entries, keys, names = {}, {}, {}, {}
	---@param name string
	---@param barTarget string
	---@param value number
	---@param fields table?
	local function AddLine(name, barTarget, value, fields)
		local line = { guid = name, name = name, barTarget = barTarget, value = value, iconSourceType = "icon", iconSourceId = 136000 }
		for field, own in pairs(fields or {}) do
			line[field] = own
		end
		lines[name] = Settings:NormalizeCustomThresholdLine(line, name)
		entries[name] = Settings:DefaultThresholdDictionaryEntry(true)
		keys[name] = Settings:GetCustomThresholdDictionaryKey(name)
		names[keys[name]] = name
		thresholds.customThresholds[name] = lines[name]
		thresholds.thresholdDictionary[keys[name]] = entries[name]
	end
	---@param name string
	local function RemoveLine(name)
		thresholds.customThresholds[name] = nil
		thresholds.thresholdDictionary[keys[name]] = nil
	end
	---@param name string
	---@return TRB.Classes.ThresholdFrame
	local function FrameOf(name)
		return TRB.Frames.customThresholds[lines[name].barTarget .. "_" .. keys[name]]
	end
	---@param name string
	---@return table
	local function CacheOf(name)
		return TRB.Data.cache.values.threshold[lines[name].barTarget .. "_" .. keys[name]]
	end
	---The color a line was last told to be.
	---@param name string
	---@return string?
	local function ColorOf(name)
		local state = watch.state[FrameOf(name).texture]
		return state ~= nil and state.SetColorTexture or nil
	end
	---@param color string
	---@return string
	local function Color(color)
		return Describe(TRB.Functions.Color:GetRGBAFromString(color, true))
	end
	local colors = settings.colors.threshold
	colors.under.color, colors.over.color = "FF111111", "FFEEEEEE"
	local UNDER, OVER = Color("FF111111"), Color("FFEEEEEE")

	local drawn, valuesHeld = {}, true
	local innerAdjust = Threshold.AdjustThresholdDisplay
	Threshold.AdjustThresholdDisplay = function(self, spell, ...)
		local name = names[spell.settingKey]
		if name ~= nil then
			drawn[#drawn + 1] = name
			valuesHeld = valuesHeld and thresholds.customThresholds[name].value == lines[name].value and lines[name].value == lines[name].wanted
		end
		return innerAdjust(self, spell, ...)
	end
	---Runs one pass as the tick does, and answers which lines drew, in name order.
	---@return string
	local function Pass()
		drawn, world.asked, world.reads, world.resolved, watch.writes = {}, "", 0, "", 0
		for _, line in pairs(lines) do
			line.wanted = line.value
		end
		StampWrites()
		CurveMemo:SetActive(true)
		watch.on = true
		local ok, err = pcall(Threshold.UpdateCustomThresholdLines, Threshold, settings, groups)
		watch.on = false
		CurveMemo:SetActive(false)
		if not ok then
			check("The pass runs without an error", false, err)
			return "error"
		end
		table.sort(drawn)
		return table.concat(drawn, " ")
	end
	---Has the next pass read the settings again, as the options window opening and closing does.
	local function Edit()
		optionsFrame:Show()
		Settings:GetEditEpoch()
		optionsFrame:Hide()
	end
	---Checks that drawing every line again changes nothing on screen.
	---@param label string
	local function Settled(label)
		local before = CopyState()
		Edit()
		Pass()
		local found = nil
		for widget, state in pairs(watch.state) do
			for setter, value in pairs(state) do
				local old = before[widget] ~= nil and before[widget][setter] or nil
				if old ~= value then
					found = setter .. ": " .. tostring(old) .. " to " .. value
				end
			end
		end
		check(label .. " leaves nothing to write", found == nil, found)
	end
	---Checks that a change draws the lines named on the next pass, and that the pass after it draws and writes nothing.
	---@param label string
	---@param expected string # The lines, in name order
	---@param change fun()
	local function Redraws(label, expected, change)
		change()
		local first, second = Pass(), Pass()
		check(label .. " draws " .. (expected == "" and "no line" or expected), first == expected and second == "", "'" .. first .. "' then '" .. second .. "'")
		check(label .. " writes nothing on the pass after", watch.writes == 0, watch.writes)
		Settled(label)
	end
	---The client telling the addon a unit value changed.
	---@param event string
	---@param token string? # The power type a power event names, when it isn't the primary bar's
	local function Fire(event, token)
		ctx.stubs.fireEventWith(event, "player", event:find("POWER") ~= nil and (token or "RAGE") or nil)
	end

	AddLine("power", "primary", 50)
	AddLine("health", "health", 35)
	AddLine("stacks", "lineStacks", 3)
	AddLine("percent", "linePercent", 40)
	AddLine("secret", "lineSecret", 2)
	AddLine("active", "lineActive", 2)
	local ALL = "active health percent power secret stacks"

	check("The first pass draws every line", Pass() == ALL, table.concat(drawn, " "))
	check("A pass with nothing changed draws none, and asks for no color", Pass() == "" and world.asked == "", table.concat(drawn, " ") .. world.asked)
	check("and looks at no bar", world.resolved == "", world.resolved)
	---Checks that passes stop looking up the lines' bars and reading their nodes.
	---@param label string
	local function Rests(label)
		Pass()
		local draws = Pass()
		check(label .. " leaves the bars alone", draws == "" and world.resolved == "" and world.reads == 0, draws .. " " .. world.resolved .. " " .. world.reads)
	end
	Rests("Nothing changing")
	Settled("The first pass")
	for name in pairs(lines) do
		check("The " .. name .. " line is shown", FrameOf(name):IsShown() == true)
	end

	-- A curve colors the primary bar's line and the Health bar's.
	check("A resource below its line leaves it in its Under color", ColorOf("power") == UNDER, ColorOf("power"))
	world.power = 0.7
	check("A new resource value the client hasn't told of asks for nothing", Pass() == "" and world.asked == "", world.asked)
	Fire("UNIT_POWER_UPDATE")
	check("Once told, the line's color is asked for without a draw", Pass() == "" and world.asked == "power power ", world.asked)
	check("and is its Over color", ColorOf("power") == OVER, ColorOf("power"))
	check("and is asked for once", Pass() == "" and world.asked == "", world.asked)
	Settled("A new resource value")
	for _, event in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
		Fire(event)
		check(event .. " has it asked for again", Pass() == "" and world.asked == "power power ", world.asked)
	end
	check("A Health line is in its Over color", ColorOf("health") == OVER, ColorOf("health"))
	world.health = 0.2
	for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" }) do
		Fire(event)
		check(event .. " has its color asked for again without a draw", Pass() == "" and world.asked == "health health ", world.asked)
	end
	check("and it is in its Under color", ColorOf("health") == UNDER, ColorOf("health"))
	Settled("New health")
	CurveMemo:Clear()
	check("A world change has both asked for again", Pass() == "" and (world.asked == "power power health health " or world.asked == "health health power power "), world.asked)
	Settled("A world change")

	-- A plain count is compared with the line instead.
	check("An empty bar leaves its line in the Under color", ColorOf("stacks") == UNDER, ColorOf("stacks"))
	Redraws("A count short of the line", "", function() Fill("lineStacks", 2) end)
	Redraws("A count reaching the line", "stacks", function() Fill("lineStacks", 3) end)
	check("and puts it in the Over color", ColorOf("stacks") == OVER, ColorOf("stacks"))
	Redraws("A count past the line", "", function() Fill("lineStacks", 5) end)
	Redraws("A count falling under the line", "stacks", function() Fill("lineStacks", 1) end)
	Rests("A count that stopped moving")
	Stamp(groups.lineStacks, groups.lineStacks.nodes[2])
	check("A node written again is read once, with its bar's others", Pass() == "" and world.reads == 5 and Pass() == "" and world.reads == 0, world.reads)
	-- A timer or a smoothed fill moves a node without another write.
	local moving = groups.lineStacks.nodes[3]
	Fill("lineStacks", 2)
	moving.hasTimerDuration, moving.movesAlone = true, true
	Stamp(groups.lineStacks, moving)
	Pass()
	Pass()
	moving.value = 1
	check("A node a timer fills is followed on every pass", Pass() == "stacks" and Pass() == "" and world.reads > 0, table.concat(drawn, " ") .. world.reads)
	moving.value = 0.5
	check("and back under the line", Pass() == "stacks" and ColorOf("stacks") == UNDER, ColorOf("stacks"))
	moving.hasTimerDuration = false
	Stamp(groups.lineStacks, moving)
	Rests("A timer that ended")
	-- The first read after a smoothed write can still find the old fill.
	moving.easedValue = 1
	Stamp(groups.lineStacks, moving)
	Pass()
	for i, step in ipairs({ 0.6, 0.8, 0.95, 1 }) do
		moving.value = step
		check("A smoothed node is followed until it arrives, step " .. i, Pass() == (step == 1 and "stacks" or ""), table.concat(drawn, " "))
	end
	Rests("A smoothed node that arrived")
	-- Each node of some bars is sent to the whole count, and the client stops it at its own end.
	moving.easedValue, moving.value = 4, 0.4
	Stamp(groups.lineStacks, moving)
	check("One sent past its end starts under the line", Pass() == "stacks" and Pass() == "" and world.reads > 0, table.concat(drawn, " ") .. world.reads)
	moving.value = 1
	check("and is followed to that end", Pass() == "stacks", table.concat(drawn, " "))
	Rests("One that got there")
	moving.easedValue, moving.movesAlone = nil, nil
	Redraws("The count falling again", "stacks", function() Fill("lineStacks", 1) end)

	-- A node counts for the part of its own range it fills. One the client keeps secret counts for nothing.
	local stackNodes = groups.lineStacks.nodes
	local innerSecret, SECRET = desktop.issecretvalue, {}
	local function IsStubSecret(value) return value == SECRET or innerSecret(value) end
	desktop.issecretvalue = IsStubSecret
	---@param count number
	local function FillAll(count)
		for i, node in ipairs(stackNodes) do
			node.min, node.max, node.value = i - 1, i, count
		end
	end
	Redraws("Nodes that all hold the count", "stacks", function() FillAll(3) end)
	Redraws("Such nodes falling under the line", "stacks", function() FillAll(2.5) end)
	for _, node in ipairs(stackNodes) do
		node.min, node.max = 0, 1
	end
	Fill("lineStacks", 2)
	Pass()
	Redraws("A full node with no range of its own", "stacks", function() stackNodes[3].min, stackNodes[3].value = 1, 1 end)
	Redraws("The node emptying", "stacks", function() stackNodes[3].min, stackNodes[3].value = 0, 0 end)
	Redraws("A full node whose range is secret", "stacks", function() stackNodes[3].min, stackNodes[3].max, stackNodes[3].value = SECRET, SECRET, 1 end)
	Redraws("A node turning secret", "stacks", function() stackNodes[3].min, stackNodes[3].max, stackNodes[3].value = 0, 1, SECRET end)
	Redraws("The node after it turning secret in its place", "stacks", function() stackNodes[3].value, stackNodes[4].value = 1, SECRET end)
	Redraws("Every node turning secret", "stacks", function()
		for _, node in ipairs(stackNodes) do
			node.value = SECRET
		end
	end)
	check("which puts the line in the Under color", ColorOf("stacks") == UNDER, ColorOf("stacks"))
	Redraws("Every node read again", "stacks", function() Fill("lineStacks", 4) end)
	stackNodes[4].easedValue = SECRET
	Stamp(groups.lineStacks, stackNodes[4])
	check("A node sent to a secret value is read on every pass", Pass() == "" and Pass() == "" and world.reads > 0, world.reads)
	stackNodes[4].easedValue = nil
	Stamp(groups.lineStacks, stackNodes[4])
	desktop.issecretvalue = innerSecret
	Redraws("The nodes emptying", "stacks", function() Fill("lineStacks", 1) end)

	Redraws("A percentage reaching its line", "percent", function() groups.linePercent.nodes[1].value = 40 end)
	Redraws("A percentage past its line", "", function() groups.linePercent.nodes[1].value = 90 end)
	Rests("A percentage that stopped moving")
	Redraws("A percentage falling under its line", "percent", function() groups.linePercent.nodes[1].value = 10 end)
	local percentNode = groups.linePercent.nodes[1]
	check("A percentage moving short of its line is read without a look at its bar", (function() percentNode.value = 20 return Pass() end)() == ""
		and world.resolved == "" and world.reads > 0, world.resolved .. world.reads)
	percentNode.hasTimerDuration, percentNode.movesAlone = true, true
	Stamp(groups.linePercent, percentNode)
	Pass()
	percentNode.value = 60
	check("A bar a timer fills is followed on every pass", Pass() == "percent" and Pass() == "" and world.reads > 0, table.concat(drawn, " ") .. world.reads)
	percentNode.hasTimerDuration = false
	Stamp(groups.linePercent, percentNode)
	percentNode.easedValue = 30
	Stamp(groups.linePercent, percentNode)
	Pass()
	for i, step in ipairs({ 50, 45, 41, 30 }) do
		percentNode.value = step
		check("A smoothed bar is followed until it arrives, step " .. i, Pass() == (step == 30 and "percent" or ""), table.concat(drawn, " "))
	end
	Rests("A smoothed bar that arrived")
	percentNode.easedValue, percentNode.movesAlone = nil, nil
	Redraws("A percentage with another maximum of its bar's own", "percent", function() percentNode.max = 60 end)
	percentNode.value, percentNode.max = 10, 100
	Pass()
	Pass()
	Redraws("A percentage no longer read", "percent", function() percentNode.value, percentNode.easedValue = nil, 30 end)
	Rests("One that can't be read, wherever a smoothed value sent it")
	Redraws("A percentage read again", "percent", function() percentNode.value, percentNode.easedValue = 10, nil end)
	check("A bar whose count is secret keeps its line in the Over color", ColorOf("secret") == OVER, ColorOf("secret"))
	Redraws("A count crossing a line that can't follow it", "", function() Fill("lineSecret", 4) end)
	Rests("A secret count")
	Fill("lineSecret", 1)
	check("which is never counted", Pass() == "" and world.reads == 0, world.reads)

	-- One bar whose lines keep one color, and one whose power colors them.
	AddLine("cast", "lineCast", 8)
	AddLine("mana", "lineMana", 60)
	Redraws("Lines on a bar whose value is secret and on a mana bar", "active cast health mana percent power secret stacks", Edit)
	Rests("Both at rest")
	groups.lineCast.nodes[1].value, groups.lineMana.nodes[1].value = 9, 900
	check("New values on them are never read", Pass() == "" and world.reads == 0 and world.resolved == "", world.reads .. " " .. world.resolved)
	Redraws("Another live maximum for the first", "cast", function() world.castMax = 25 end)
	Redraws("No live maximum for it", "cast", function() world.castMax = nil end)
	definitions.lineCast.thresholdMax = nil
	Edit()
	Pass()
	Redraws("The bar's own maximum, while it has no other", "cast", function() groups.lineCast.nodes[1].max = 40 end)
	Redraws("The bar built again", "cast", function() groups.lineCast = NewGroup(1) end)
	RemoveLine("cast")
	RemoveLine("mana")
	Pass()

	-- One bar with nodes of two kinds, whose talents decide how many each has.
	AddLine("kind", "lineKinds:second", 2)
	Redraws("A line on one kind of a bar's nodes", ALL:gsub("health", "health kind"), Edit)
	check("which sits on that kind's", FrameOf("kind"):GetParent() == groups.lineKinds.nodes[3].frame)
	Rests("That kind at rest")
	Redraws("The other kind filling", "", function() groups.lineKinds.nodes[1].value = 1 end)
	Redraws("That kind reaching the line", "kind", function() groups.lineKinds.nodes[2].value, groups.lineKinds.nodes[3].value = 1, 1 end)
	check("which puts it in the Over color", ColorOf("kind") == OVER, ColorOf("kind"))
	Redraws("The other kind gaining a node with new talents", "kind", function()
		world.firstNodes = 2
		TRB.Data.cache.thresholdLearnedVersion = (TRB.Data.cache.thresholdLearnedVersion or 0) + 1
	end)
	check("which moves the line on", FrameOf("kind"):GetParent() == groups.lineKinds.nodes[4].frame)
	Redraws("A new last node", "kind", function() groups.lineKinds.nodes[4] = NewNode() end)
	Redraws("The other kind losing it again", "kind", function()
		world.firstNodes = 1
		TRB.Data.cache.thresholdLearnedVersion = TRB.Data.cache.thresholdLearnedVersion + 1
	end)
	Redraws("That kind losing its nodes", "", function()
		world.secondNodes = 0
		TRB.Data.cache.thresholdLearnedVersion = TRB.Data.cache.thresholdLearnedVersion + 1
	end)
	check("which hides the line", FrameOf("kind"):IsShown() == false)
	Redraws("That kind having them again", "kind", function()
		world.secondNodes = 2
		TRB.Data.cache.thresholdLearnedVersion = TRB.Data.cache.thresholdLearnedVersion + 1
	end)
	check("which shows it", FrameOf("kind"):IsShown() == true)
	RemoveLine("kind")
	Pass()

	-- What a line's place reads.
	Redraws("A new resource maximum", "power", function() character.maxResourceUnmodified = 120 end)
	Redraws("A wider primary bar", "power", function() groups.primary.nodes[1].frame:SetWidth(60) end)
	Redraws("A taller primary bar", "power", function() groups.primary.nodes[1].frame:SetHeight(26) end)
	Redraws("A taller Health bar", "health", function() groups.health.nodes[1].frame:SetHeight(26) end)
	Redraws("A new primary bar border", "power", function() settings.bar.border = 3 end)
	Redraws("A new primary bar fill direction", "power", function() settings.bar.fillDirection = "bottomTop" end)
	Redraws("A new Health bar border", "health", function() settings.healthBar.border = 3 end)
	Redraws("A new Health bar fill direction", "health", function() settings.healthBar.fillDirection = "rightLeft" end)
	Redraws("Another bar's border and fill direction", "percent", function()
		settings.bars.linePercent.border, settings.bars.linePercent.fillDirection = 2, "topBottom"
	end)
	Redraws("Another bar's scale", ALL, function()
		settings.bars.linePercent.maxScale = 2
		Edit()
	end)
	Redraws("Another resource on the primary bar", "power", function() TRB.Data.resource = desktop.Enum.PowerType.Energy end)
	Redraws("A primary bar with no power of its own", "power", function() TRB.Data.resource = "CUSTOM" end)
	Redraws("Such a bar reaching the line", "power", function() groups.primary.nodes[1].value = 1 end)
	check("which puts it in the Over color", ColorOf("power") == OVER, ColorOf("power"))
	Redraws("Such a bar falling under the line", "power", function() groups.primary.nodes[1].value = 0 end)
	TRB.Data.resource = desktop.Enum.PowerType.Mana
	check("Mana on it draws its line, which asks for its colors and no percent", Pass() == "power" and world.asked == "power power ", world.asked)
	Settled("Mana on it")
	Redraws("Another maximum of Mana, under a line that goes by percent", "", function() character.maxResourceUnmodified = 130 end)
	Rests("Mana at rest")
	character.maxResourceUnmodified = 120
	Redraws("The resource it had", "power", function() TRB.Data.resource = rage end)
	Redraws("A primary bar built again", "power", function() groups.primary = NewGroup(1) end)
	Redraws("A Health bar built again", "health", function() groups.health = NewGroup(1) end)
	character.maxResourceUnmodified = 0
	Pass()
	groups.primary.nodes[1].max = 80
	Redraws("The bar's own maximum, while the resource's isn't known", "power", function() groups.primary.nodes[1].max = 90 end)
	Redraws("A known maximum after it", "power", function() character.maxResourceUnmodified = 100 end)

	-- A line on a bar of nodes sits inside one of them.
	Redraws("A wider node its line isn't on", "", function() groups.lineStacks.nodes[1].frame:SetWidth(55) end)
	Redraws("A wider node its line is on", "stacks", function() groups.lineStacks.nodes[3].frame:SetWidth(55) end)
	Redraws("New nodes from the line's on", "stacks", function()
		for i = 3, 5 do
			stackNodes[i] = NewNode()
		end
	end)
	check("and moves the line to it", FrameOf("stacks"):GetParent() == groups.lineStacks.nodes[3].frame)
	Redraws("Fewer nodes", "stacks", function() groups.lineStacks.nodeCount = 4 end)
	Redraws("Too few nodes for the line", "stacks", function() groups.lineStacks.nodeCount = 2 end)
	check("and hides it", FrameOf("stacks"):IsShown() == false)
	Redraws("Enough nodes again", "stacks", function() groups.lineStacks.nodeCount = 5 end)
	check("and shows it", FrameOf("stacks"):IsShown() == true)
	groups.lineStacks.nodeCount = 0
	Pass()
	Redraws("Fewer nodes on a bar showing none", "stacks", function() groups.lineStacks.maxNodes = 4 end)
	groups.lineStacks.nodeCount, groups.lineStacks.maxNodes = 5, 5
	Pass()
	Redraws("Nodes that span uneven ranges", "stacks", function() groups.lineStacks.nodeBounds = { 0, 1, 2, 6, 8, 10 } end)
	Redraws("Nodes that span other ranges", "stacks", function() groups.lineStacks.nodeBounds = { 0, 2, 5, 6, 8, 10 } end)
	Redraws("Even nodes again", "stacks", function() groups.lineStacks.nodeBounds = nil end)
	local stackGroup = groups.lineStacks
	Redraws("A bar that goes away", "", function() groups.lineStacks = nil end)
	check("which hides its line", FrameOf("stacks"):IsShown() == false)
	Redraws("The bar coming back", "stacks", function() groups.lineStacks = stackGroup end)
	check("which shows it", FrameOf("stacks"):IsShown() == true)

	-- Stacks folded back onto the nodes they share.
	AddLine("low", "secondary", 2)
	AddLine("high", "secondary", 8)
	settings.colors.comboPoints.compressedView = true
	character.maxResource2 = 10
	attributes.resource2 = 1
	Redraws("Two lines on folded stacks", ALL:gsub("health", "health high low"), Edit)
	check("which show the first layer's alone", FrameOf("low"):IsShown() == true and FrameOf("high"):IsShown() == false)
	check("each inside the node its stack fills", FrameOf("low"):GetParent() == groups.secondary.nodes[2].frame
		and FrameOf("high"):GetParent() == groups.secondary.nodes[3].frame)
	Redraws("A higher cap on folded stacks", "high low", function() character.maxResource2 = 12 end)
	Redraws("Stacks reaching the first layer's line", "low", function() attributes.resource2 = 2 end)
	Redraws("Stacks reaching the second layer", "high low", function() attributes.resource2 = 6 end)
	check("which shows the second layer's line alone", FrameOf("low"):IsShown() == false and FrameOf("high"):IsShown() == true)
	Redraws("Stacks reaching the second layer's line", "high", function() attributes.resource2 = 8 end)
	Redraws("Stacks falling to the first layer", "high low", function() attributes.resource2 = 0 end)
	RemoveLine("low")
	RemoveLine("high")
	Pass()
	check("A removed line is put away", FrameOf("low"):IsShown() == false and FrameOf("high"):IsShown() == false)
	settings.colors.comboPoints.compressedView = false

	-- Points a power curve colors need no count.
	TRB.Data.resource2 = points
	AddLine("points", "secondary", 3)
	Redraws("A line on a bar of points", ALL:gsub("percent", "percent points"), Edit)
	groups.lineStacks.nodes[1].value, groups.lineStacks.nodes[2].value = 1, 1
	Pass()
	Rests("Points at rest")
	Fire("UNIT_POWER_FREQUENT", "COMBO_POINTS")
	check("A point gained asks for its color without a draw or a count", Pass() == "" and world.asked:find("points points ", 1, true) ~= nil and world.reads == 0,
		world.asked .. world.reads)
	Settled("A point gained")
	Redraws("A wider point", "points", function() groups.secondary.nodes[3].frame:SetWidth(44) end)
	Redraws("Fewer points", "points", function() groups.secondary.nodeCount = 4 end)
	Redraws("Another border on the points", "points", function() settings.comboPoints.border = (settings.comboPoints.border or 1) + 1 end)
	Redraws("Another fill direction on the points", "points", function() settings.comboPoints.fillDirection = "rightLeft" end)
	Redraws("The points built again", "points", function() groups.secondary = NewGroup(5) end)
	Redraws("One point left", "points", function() groups.secondary.nodeCount = 1 end)
	Redraws("Every point back", "points", function() groups.secondary.nodeCount = 5 end)
	groups.secondary.nodeCount = 0
	Pass()
	Redraws("Fewer points on a bar showing none", "points", function() groups.secondary.maxNodes = 4 end)
	groups.secondary.nodeCount, groups.secondary.maxNodes = 5, 5
	Pass()
	Redraws("Points with no power of their own", "points", function() TRB.Data.resource2 = "CUSTOM" end)
	Redraws("Such points reaching the line", "points", function() Fill("secondary", 3) end)
	check("which puts it in the Over color", ColorOf("points") == OVER, ColorOf("points"))
	-- A specialization can count its points itself.
	local Character = TRB.Functions.Character
	local innerDescriptor = Character.GetActiveSpecDescriptor
	Character.GetActiveSpecDescriptor = function() return { secondary = { thresholdValueAttribute = "lineSkipCount" } } end
	attributes.lineSkipCount = 1
	Redraws("Points a specialization counts", ALL:gsub("percent", "percent points"), Edit)
	check("which start below the line", ColorOf("points") == UNDER, ColorOf("points"))
	Redraws("Its count reaching the line", "points", function() attributes.lineSkipCount = 4 end)
	check("which puts it in the Over color too", ColorOf("points") == OVER, ColorOf("points"))
	Character.GetActiveSpecDescriptor = innerDescriptor
	RemoveLine("points")
	Edit()
	Pass()

	-- A bar that shows one resource at a time gives each its own lines.
	local innerConfig = Character.GetSpecBarGroupConfig
	local forms = {
		primary = { subTargets = { { key = "form", powerType = rage, scale = "raw", max = 100, maxField = "lineSkipMax", factor = 10, contextAttribute = "lineSkipForm",
			contextValues = { 1, 2 }, altBarKey = "lineAlternate", altWhenContextValue = 2 } } },
		secondary = { subTargets = { { key = "stars", max = 40, contextAttribute = "lineSkipStars", activeWhen = true } } },
	}
	Character.GetSpecBarGroupConfig = function() return forms end
	settings.bars.lineAlternate = { border = 1, fillDirection = "leftRight" }
	character.lineSkipMax, attributes.lineSkipForm, attributes.lineSkipStars = 1000, 3, false
	attributes.resource2, attributes.maxResource2 = 5, 40
	AddLine("form", "primary:form", 50)
	AddLine("stars", "secondary:stars", 20)
	check("Lines for a resource its bar isn't showing don't draw", (function() Edit() return Pass() end)() == ALL and Pass() == "", table.concat(drawn, " "))
	check("and stay out of sight", FrameOf("form") == nil and FrameOf("stars") == nil)
	Redraws("A form that shows the resource", "form", function() attributes.lineSkipForm = 1 end)
	Redraws("Another maximum in that form", "form", function() character.lineSkipMax = 1200 end)
	Redraws("Another border in that form", "form power", function() settings.bar.border = settings.bar.border + 1 end)
	Redraws("A form that shows it on another bar", "form", function() attributes.lineSkipForm = 2 end)
	check("which moves the line there", FrameOf("form"):GetParent() == groups.lineAlternate.nodes[1].frame)
	Redraws("Another border on that bar", "form", function() settings.bars.lineAlternate.border = 4 end)
	Redraws("That bar built again", "form", function() groups.lineAlternate = NewGroup(1) end)
	Redraws("A form that doesn't", "", function() attributes.lineSkipForm = 3 end)
	check("which hides the line", FrameOf("form"):IsShown() == false)
	Redraws("The second bar's other resource", "stars", function() attributes.lineSkipStars = true end)
	Redraws("It reaching the line", "stars", function() attributes.resource2 = 25 end)
	check("which puts that line in the Over color", ColorOf("stars") == OVER, ColorOf("stars"))
	Redraws("It moving past the line", "", function() attributes.resource2 = 30 end)
	Rests("It at rest")
	desktop.issecretvalue = IsStubSecret
	groups.secondary.nodes[1].value = SECRET
	Redraws("It turning secret", "stars", function() attributes.resource2 = SECRET end)
	check("which puts the line in the Under color", ColorOf("stars") == UNDER, ColorOf("stars"))
	Rests("A secret one at rest")
	Redraws("It read again past the line", "stars", function() attributes.resource2 = 35 end)
	check("which puts the line in the Over color again", ColorOf("stars") == OVER, ColorOf("stars"))
	attributes.resource2 = SECRET
	Pass()
	Pass()
	Redraws("Its bar's value read again", "stars", function() groups.secondary.nodes[1].value = 1 end)
	Redraws("It read again", "stars", function() attributes.resource2 = 5 end)
	check("short of the line", ColorOf("stars") == UNDER, ColorOf("stars"))
	desktop.issecretvalue = innerSecret
	Redraws("Another maximum for it", "stars", function() attributes.maxResource2 = 50 end)
	Redraws("A kind of resource a curve colors", "stars", function() TRB.Data.resource2 = points end)
	Redraws("The kind it was", "stars", function() TRB.Data.resource2 = "CUSTOM" end)
	Redraws("The second bar's own resource again", "", function() attributes.lineSkipStars = false end)
	check("which hides that line", FrameOf("stars"):IsShown() == false)
	RemoveLine("form")
	RemoveLine("stars")
	Character.GetSpecBarGroupConfig = innerConfig
	Edit()
	Pass()

	-- A recharge's line sits on the node recharging, in seconds.
	world.recharging, world.elapsed = 1, 5
	AddLine("recharge", "lineRecharge:word", 12)
	Redraws("A line on a recharge", ALL:gsub("secret", "recharge secret"), Edit)
	Redraws("The recharge going on", "", function() world.elapsed = 9 end)
	Rests("The recharge")
	Redraws("The recharge reaching the line", "recharge", function() world.elapsed = 14 end)
	check("which puts it in the Over color", ColorOf("recharge") == OVER, ColorOf("recharge"))
	Redraws("The next node recharging", "recharge", function() world.recharging = 2 end)
	check("which moves the line to it", FrameOf("recharge"):GetParent() == groups.lineRecharge.nodes[2].frame)
	Redraws("A shorter recharge", "recharge", function() world.duration = 20 end)
	Redraws("The recharging node built again", "recharge", function() groups.lineRecharge.nodes[2] = NewNode() end)
	Redraws("Every charge back", "", function() world.recharging, world.elapsed = nil, world.duration end)
	Redraws("The first node recharging", "recharge", function() world.recharging, world.elapsed = 1, 0 end)
	RemoveLine("recharge")
	Pass()

	-- Bars of nodes measured against a maximum of their own.
	local innerPower = Character.GetAdditionalPowerValues
	Character.GetAdditionalPowerValues = function() return { max = world.powerMax } end
	AddLine("measured", "linePower", 3)
	AddLine("live", "lineLive", 3)
	Redraws("Lines on two such bars", "active health live measured percent power secret stacks", Edit)
	Rests("Both bars")
	Redraws("Another maximum for the power one shows", "measured", function() world.powerMax = 10 end)
	Redraws("Another live maximum", "live", function() world.liveMax = 10 end)
	Redraws("The first filling", "", function() Fill("linePower", 4) end)
	Redraws("The second filling", "live", function() Fill("lineLive", 4) end)
	Redraws("The second down to one node", "live", function() groups.lineLive.nodeCount = 1 end)
	Rests("One node")
	Redraws("The second with every node", "live", function() groups.lineLive.nodeCount = 5 end)
	Character.GetAdditionalPowerValues = innerPower
	RemoveLine("measured")
	RemoveLine("live")
	Pass()

	-- A timer whose lines show while it runs.
	groups.lineTimer.nodes[1].max, settings.bars.lineTimer = 20, { border = 1, fillDirection = "leftRight" }
	AddLine("timer", "lineTimer", 10)
	Redraws("A line on a running timer", ALL .. " timer", Edit)
	Redraws("The timer reaching the line", "timer", function() groups.lineTimer.nodes[1].value = 15 end)
	Redraws("The timer's own maximum", "timer", function() groups.lineTimer.nodes[1].max = 30 end)
	Rests("A timer that stopped")
	Redraws("Another timer bar in its place", "timer", function()
		groups.lineTimer = NewGroup(1)
		groups.lineTimer.nodes[1].max = 40
	end)
	RemoveLine("timer")
	Pass()

	-- A bar whose lines show only while its mechanic runs.
	Redraws("A mechanic ending", "", function() attributes.lineSkipActive = false end)
	check("and hides its line", FrameOf("active"):IsShown() == false)
	Redraws("The bar filling meanwhile", "", function() Fill("lineActive", 4) end)
	Redraws("The mechanic running again", "active", function() attributes.lineSkipActive = true end)
	check("and shows its line, in the color its bar has now", FrameOf("active"):IsShown() == true and ColorOf("active") == OVER, ColorOf("active"))

	-- Settings, as the options window edits them.
	Redraws("Leaving combat", ALL, function() character.inCombat = false end)
	for _, edit in ipairs({
		{ "A new value", function() lines.power.value = 60 end },
		{ "An offset from the maximum", function() lines.power.value, lines.power.valueMode = -20, "offset" end },
		{ "Another icon", function() lines.power.iconSourceId = 136001 end },
		{ "No icon", function() lines.power.iconSourceType = "none" end },
		{ "A line's own width", function() entries.stacks.line = { enabled = true, width = 5, overlapBorder = true } end },
		{ "A line's own colors", function() entries.stacks.colors.under = { mode = "override", color = "FF336699" } end },
		{ "The shared line width", function() thresholds.properties.width = (thresholds.properties.width or 2) + 1 end },
		{ "The shared overlap setting", function() thresholds.properties.overlapBorder = true end },
		{ "The shared icon size", function() icons.width = (icons.width or 24) + 4 end },
		{ "The shared icon desaturation", function() icons.desaturated = false end },
	}) do
		Redraws(edit[1], ALL, function()
			edit[2]()
			Edit()
		end)
	end
	settings.maxResource = { enabled = true, value = 70 }
	Redraws("A shorter primary bar", ALL, Edit)
	check("which hides a line past its end", FrameOf("power"):IsShown() == false)
	settings.maxResource = nil
	Redraws("The full bar again", ALL, Edit)
	check("which shows it", FrameOf("power"):IsShown() == true)
	settings.maxResource = { enabled = true, value = 90 }
	Edit()
	Pass()
	Redraws("A new resource maximum past a shorter bar's end", "power", function() character.maxResourceUnmodified = 130 end)
	settings.maxResource, character.maxResourceUnmodified = nil, 100
	Edit()
	Pass()
	definitions.linePercent.usesSecretValue = true
	Redraws("A bar whose count turns secret", ALL, Edit)
	check("which puts its line in the Over color", ColorOf("percent") == OVER, ColorOf("percent"))
	definitions.linePercent.usesSecretValue = nil
	Redraws("A bar whose count is plain again", ALL, Edit)
	definitions.lineStacks.thresholdMax = 10
	Edit()
	Pass()
	Redraws("Fewer nodes on a bar with a scale of its own", "stacks", function() groups.lineStacks.nodeCount = 4 end)
	Redraws("Every node on it again", "stacks", function() groups.lineStacks.nodeCount = 5 end)
	definitions.lineStacks.thresholdMax = nil
	Edit()
	Pass()
	optionsFrame:Show()
	check("With the options window open, every pass draws", Pass() == ALL and Pass() == ALL)
	optionsFrame:Hide()
	check("Closing it draws once more, then stops", Pass() == ALL and Pass() == "")
	Redraws("A line turned off", (ALL:gsub(" stacks", "")), function()
		entries.stacks.enabled = false
		Edit()
	end)
	check("and hides it", FrameOf("stacks"):IsShown() == false)
	Redraws("The line turned on again", ALL, function()
		entries.stacks.enabled = true
		Edit()
	end)
	check("and shows it", FrameOf("stacks"):IsShown() == true)
	Redraws("A replaced settings entry", "stacks", function()
		entries.stacks = Settings:DefaultThresholdDictionaryEntry(true)
		thresholds.thresholdDictionary[keys.stacks] = entries.stacks
	end)
	Redraws("A replaced line", "stacks", function()
		lines.stacks = Settings:NormalizeCustomThresholdLine({ guid = "stacks", name = "stacks", barTarget = "lineStacks", value = 2, iconSourceType = "icon", iconSourceId = 136002 }, "stacks")
		thresholds.customThresholds.stacks = lines.stacks
	end)
	Redraws("Another bar under a line", "stacks", function() lines.stacks.barTarget = "lineSecret" end)
	Redraws("The bar it had", "stacks", function() lines.stacks.barTarget = "lineStacks" end)
	check("which shows the line again", FrameOf("stacks"):IsShown() == true)
	check("A line's saved value stands while it draws", valuesHeld)

	-- What else writes to a line.
	Redraws("A reset display cache", ALL, function() TRB.Data.cache.values.threshold = {} end)
	Redraws("A line hidden from outside", "stacks", function() Threshold:Hide("", FrameOf("stacks")) end)
	check("and shows it again", FrameOf("stacks"):IsShown() == true)
	TRB.Frames.barGroups = groups
	local innerUpdates = TRB.Functions.Class.TriggerResourceBarUpdates
	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	drawn = {}
	local redrawn, redrawError = pcall(Threshold.RedrawThresholdLines, Threshold)
	table.sort(drawn)
	check("A redraw draws every line at once", redrawn and table.concat(drawn, " ") == ALL, tostring(redrawError) .. " " .. table.concat(drawn, " "))
	check("and none on the pass after it", Pass() == "", table.concat(drawn, " "))
	TRB.Functions.Class.TriggerResourceBarUpdates = innerUpdates

	-- A line that hides on one side of its value.
	entries.stacks.colors.over = { mode = "hidden", color = "FF00FF00" }
	Fill("lineStacks", 1)
	Redraws("A line set to hide past its value", ALL, Edit)
	check("which shows short of it", FrameOf("stacks"):IsShown() == true)
	Redraws("Reaching its value", "stacks", function() Fill("lineStacks", 2) end)
	check("and hides it", FrameOf("stacks"):IsShown() == false)
	Redraws("Its bar changing shape while it is hidden", "", function() groups.lineStacks.nodes[2].frame:SetWidth(70) end)
	Redraws("Falling short of its value", "stacks", function() Fill("lineStacks", 1) end)
	check("and shows it", FrameOf("stacks"):IsShown() == true)
	entries.stacks.colors.over = { mode = "shared", color = "FF00FF00" }

	-- Icons that make room for each other hold their own levels, and give them back.
	AddLine("nearby", "primary", 50)
	lines.power.value, lines.power.valueMode, lines.power.iconSourceType = 50, "absolute", "icon"
	icons.overlapMode, icons.overlapMaxRows = overlapModes.STAGGER, 3
	local WITH_NEARBY = "active health nearby percent power secret stacks"
	Redraws("Turning the overlap layout on", WITH_NEARBY, Edit)
	---@param name string
	---@return boolean
	local function IsShifted(name)
		local cache = CacheOf(name)
		return (cache.iconStaggerX or 0) ~= 0 or (cache.iconStaggerY or 0) ~= 0
	end
	check("which moves one of two icons in the same place", IsShifted("power") ~= IsShifted("nearby"))
	-- On the harness's screen, with 1.40625 pixels to a unit, a width of 28 is 39 whole pixels and a gap of 2 is 3.
	local shift = math.abs((CacheOf("power").iconStaggerX or 0) - (CacheOf("nearby").iconStaggerX or 0))
	check("by its width and the gap as drawn", icons.width == 28 and icons.overlapSpacing == 2 and math.abs(shift - (39 + 3) / 1.40625) < 1e-6, shift)
	---How far apart the two are once the options window has set how much of an icon others may cover.
	---@param allowance number # Percent
	---@return number
	local function GetShift(allowance)
		icons.overlapAllowance = allowance
		TRB.Functions.Class.TriggerResourceBarUpdates = function() end
		Threshold:RedrawThresholdLines()
		TRB.Functions.Class.TriggerResourceBarUpdates = innerUpdates
		return math.abs((CacheOf("power").iconStaggerX or 0) - (CacheOf("nearby").iconStaggerX or 0))
	end
	-- 3 units less on each side, which are 4 pixels.
	shift = GetShift(20)
	check("and closer by whole pixels where icons may overlap", math.abs(shift - (39 - 2 * 4 + 3) / 1.40625) < 1e-6, shift)
	check("which ends with the setting", math.abs(GetShift(0) - (39 + 3) / 1.40625) < 1e-6)
	-- On a bar that fills sideways they stack by their height: 21 units are 30 pixels, and 2 units less on each side are 3.
	local ownDirection, ownHeight = settings.bar.fillDirection, icons.height
	settings.bar.fillDirection, icons.height = "leftRight", 21
	GetShift(20)
	shift = math.abs((CacheOf("power").iconStaggerY or 0) - (CacheOf("nearby").iconStaggerY or 0))
	check("and by their height on a bar that fills sideways", math.abs(shift - (30 - 2 * 3 + 3) / 1.40625) < 1e-6, shift)
	settings.bar.fillDirection, icons.height = ownDirection, ownHeight
	GetShift(0)
	check("and raises both above every line", FrameOf("power").icon:GetFrameLevel() > frameLevels.thresholdOver and FrameOf("nearby").icon:GetFrameLevel() > frameLevels.thresholdOver)
	Redraws("A line leaving an icon laid out beside it", (WITH_NEARBY:gsub(" power", "")), function()
		entries.power.enabled = false
		Edit()
	end)
	check("which moves the other back", not IsShifted("nearby"))
	Redraws("The line coming back", WITH_NEARBY, function()
		entries.power.enabled = true
		Edit()
	end)
	-- The spell lines' pass gives their node's layout its settings, though it has no line of its own to draw here.
	local spellBar, spellState = TRB.Classes.ThresholdBar:New(), TRB.Classes.ThresholdState:New()
	local spellData = { thresholdSpells = {}, spells = {}, talents = TRB.Data.talents, requireKnown = false }
	---@param from table # The settings the spell lines are drawn with
	local function SpellPass(from)
		spellBar:Set(groups.primary.nodes[1], 100)
		spellState:Refresh(from)
		Threshold:UpdateSpellThresholds(spellBar, spellState, spellData, nil)
	end
	---How many of the two icons show, and whether one of them moved over.
	---@return string
	local function Overlap()
		local shown = (FrameOf("power").icon:IsShown() and 1 or 0) + (FrameOf("nearby").icon:IsShown() and 1 or 0)
		return shown .. " " .. tostring(IsShifted("power") ~= IsShifted("nearby"))
	end
	---@param mode string
	---@return table
	local function IconsWith(mode)
		local other = {}
		for key, value in pairs(icons) do
			other[key] = value
		end
		other.overlapMode = mode
		return other
	end
	SpellPass(settings)
	Pass()
	check("Two icons in the same place stagger", Overlap() == "2 true", Overlap())
	---Swaps the icon settings as Use Global does: a redraw, whose custom lines come before the spell lines' pass.
	---@param swapped table
	local function SwapIcons(swapped)
		thresholds.icons = swapped
		TRB.Data.cache.values.threshold = {}
		Edit()
		Pass()
		SpellPass(settings)
	end
	SwapIcons(IconsWith(overlapModes.TOP_ONLY))
	check("Other icon settings lay them out again", Overlap() == "1 false", Overlap())
	SwapIcons(icons)
	check("and so do the first ones", Overlap() == "2 true", Overlap())
	-- A form draws the spell lines with another specialization's settings, on a bar whose lines never drew yet.
	groups.primary = NewGroup(1)
	SpellPass({ thresholds = setmetatable({ icons = IconsWith(overlapModes.TOP_ONLY) }, { __index = thresholds }), colors = settings.colors, bar = settings.bar })
	Pass()
	check("Custom lines on a new bar follow a form's settings from their first draw", Overlap() == "1 false", Overlap())
	SpellPass(settings)
	check("and the specialization's own once the form is gone", Overlap() == "2 true", Overlap())
	Pass()
	icons.overlapMode = overlapModes.OFF
	Edit()
	check("Turning the overlap layout off draws every line, then once more for the levels", Pass() == WITH_NEARBY and Pass() == WITH_NEARBY and Pass() == "")
	Settled("Turning the overlap layout off")
	check("which gives both icons their levels back", FrameOf("power").icon:GetFrameLevel() <= frameLevels.thresholdOver and FrameOf("nearby").icon:GetFrameLevel() <= frameLevels.thresholdOver)
	RemoveLine("nearby")
	Pass()

	-- An icon the client hasn't loaded shows a question mark until it does.
	local innerTexture = desktop.C_Spell.GetSpellTexture
	local loaded = nil
	desktop.C_Spell.GetSpellTexture = function() return loaded end
	lines.percent.iconSourceType, lines.percent.iconSourceId = "spell", 990021
	Edit()
	check("A line whose icon hasn't loaded isn't drawn again for it", Pass() == ALL and Pass() == "" and Pass() == "", table.concat(drawn, " "))
	loaded = 136005
	check("until it has", Pass() == "percent" and Pass() == "", table.concat(drawn, " "))
	local iconState = watch.state[FrameOf("percent").icon.texture]
	check("and shows it", iconState ~= nil and iconState.SetTexture == Describe(136005), iconState ~= nil and iconState.SetTexture or nil)
	desktop.C_Spell.GetSpellTexture = innerTexture
	lines.percent.iconSourceId = 0
	Redraws("An icon with no ID, which keeps the question mark", ALL, Edit)

	-- A client that gives no color is asked again every pass.
	world.colorless = true
	Fire("UNIT_POWER_UPDATE")
	check("A line whose curve gives no color draws on every pass", Pass() == "power" and Pass() == "power", table.concat(drawn, " "))
	check("in its Under color", ColorOf("power") == UNDER, ColorOf("power"))
	TRB.Data.resource2 = points
	AddLine("points", "secondary", 3)
	Fill("secondary", 1)
	CurveMemo:Clear()
	check("Without one, a line on a bar of points draws on every pass too", Pass() == "points power" and Pass() == "points power", table.concat(drawn, " "))
	check("in its Under color short of the line", ColorOf("points") == UNDER, ColorOf("points"))
	Fill("secondary", 4)
	Pass()
	check("and in its Over color past it", ColorOf("points") == OVER, ColorOf("points"))
	world.colorless = false
	CurveMemo:Clear()
	check("and both stop a pass after it gives one", Pass() == "points power" and Pass() == "", table.concat(drawn, " "))
	-- Nothing counts the points while a curve colors their line.
	Fill("secondary", 1)
	Pass()
	world.colorless = true
	CurveMemo:Clear()
	check("A line on points that loses its color goes by the points there are now", Pass() == "points power" and ColorOf("points") == UNDER, ColorOf("points"))
	world.colorless = false
	CurveMemo:Clear()
	Pass()

	TRB.Data.cache.values.threshold = {}
	thresholds.customThresholds = {}
	Pass()
	for name in pairs(lines) do
		check("With no lines left, the " .. name .. " line is hidden", FrameOf(name):IsShown() == false)
	end
	return errors
end

return hooks
