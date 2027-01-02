-- Checks the Live Frost Mage Shatter bar's Ice Lance charges: nodes by Polished Focus, full charge and custom indicator
-- gates, plain and secret counts, custom threshold lines, the options checkbox, and the stack view coming back.
local desktop = _G --[[@as table<string, any>]]
local debug = desktop.debug
local parity = desktop.require("drivers.parity")

local hooks = {}
local SHATTER, POLISHED_FOCUS = 1246769, 1261082
-- A string, so the bar text's format of the count still runs.
local SECRET = "\1secretShatterStacks"

-- The test clock, the Shatter count the Cooldown Manager reports (nil when untracked), and the options tab groups.
local drv = { now = 1000, stacks = nil, groups = {} }

function hooks.afterInstall(ctx)
	-- Frost for a Mage only: another class's third specialization may not finish its deferred setup in the stubs.
	parity.Install(ctx, { spec = ctx.classId == 8 and 3 or 1, holdDeferredSetup = true })
	local G = desktop
	G.GetTime = function() return drv.now end
	G.UnitPartialPower = function() return 0 end
	local innerIsSecret = G.issecretvalue
	G.issecretvalue = function(value)
		return value == SECRET or (innerIsSecret ~= nil and innerIsSecret(value)) or false
	end
end

function hooks.afterLoad(ctx)
	local TRB = ctx.TRB
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup before optionsPanelFinished.
	TRB.Functions.News.Init = function() end
	local Tabs = TRB.Functions.OptionsUi.Tabs
	local buildTabGroup = Tabs.BuildTabGroup
	Tabs.BuildTabGroup = function(self, parent, ...)
		local r = buildTabGroup(self, parent, ...)
		drv.groups[#drv.groups + 1] = parent
		return r
	end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local errors = 0
	local function check(label, ok)
		print((ok and "PASS " or "FAIL ") .. label)
		if not ok then
			errors = errors + 1
		end
	end
	local function try(label, fn)
		local ok, err = xpcall(fn, function(e) return debug.traceback(tostring(e), 2) end)
		if not ok then
			errors = errors + 1
			print("DRIVER ERROR " .. label .. "\n    " .. tostring(err):gsub("\n", "\n    "))
		end
	end

	TRB.Functions.Bar.UpdateHealthBar = function() end
	-- Only the render checks draw, through the real update.
	local triggerUpdates = TRB.Functions.Class.TriggerResourceBarUpdates
	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_SETUP_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end
	check("the deferred setup finishes", TRB.Details.addonData.optionsPanelFinished == true)

	local barGroups = TRB.Frames.barGroups
	if TRB.Flavor.id ~= "mainline" or ctx.classId ~= 8 then
		check("only a Live Frost Mage has the Shatter bar", barGroups == nil or barGroups.shatter == nil)
		return errors
	end

	local Class = TRB.Functions.Class
	local Bar = TRB.Functions.Bar
	local BarNode = TRB.Classes.BarNode
	local OverlaySlot = TRB.Classes.OverlaySlot
	TRB.Functions.Character:FillSpecializationCacheSettings("mage", "frost")
	local cache = TRB.Data.specCache.mage_frost
	local settings = cache.settings
	local group = barGroups.shatter
	local shatterSettings = settings.bars.shatter
	local shatterColors = settings.colors.bars.shatter
	check("the Shatter bar is built, with Ice Lance charges on for a new install", group ~= nil and shatterSettings ~= nil
		and shatterSettings.chargeView == true and shatterColors ~= nil)
	if group == nil or shatterSettings == nil or shatterColors == nil then
		return errors
	end

	-- Settings saved before charges were the default keep one node per stack.
	local function Migrated(frost)
		local saved = { mage = { frost = frost } }
		try("the migrations", function() TRB.Flavor.PortForwardSettings(saved) end)
		return saved.mage.frost
	end
	check("saved Shatter settings without the option keep the stack view", Migrated({ bars = { shatter = { width = 30 } } }).bars.shatter.chargeView == false)
	check("a saved choice stays", Migrated({ bars = { shatter = { chargeView = true } } }).bars.shatter.chargeView == true
		and Migrated({ bars = { shatter = { chargeView = false } } }).bars.shatter.chargeView == false)
	-- The 12.1.0 step that added the Shatter bar copies the current defaults.
	check("settings from before the Shatter bar get it with charges on", Migrated({ bars = {} }).bars.shatter.chargeView == true
		and Migrated({}).bars.shatter.chargeView == true)
	shatterSettings.chargeView = false

	-- Node ranges, sizes, values, and the gates each charge's overlay slot opens.
	local ranges, values, valueMaxes, gateThresholds, gateValues = {}, {}, {}, {}, {}
	local setMinMax = BarNode.SetMinMax
	BarNode.SetMinMax = function(node, min, max)
		ranges[node] = { min, max }
		return setMinMax(node, min, max)
	end
	local setValue = Bar.SetBarNodeValue
	Bar.SetBarNodeValue = function(self, nodeSettings, key, node, value, maxResource)
		values[node] = value
		valueMaxes[node] = maxResource
		return setValue(self, nodeSettings, key, node, value, maxResource)
	end
	local setThreshold = OverlaySlot.SetRangeOverlayThreshold
	OverlaySlot.SetRangeOverlayThreshold = function(slot, index, threshold)
		gateThresholds[slot] = gateThresholds[slot] or {}
		gateThresholds[slot][index] = threshold
		return setThreshold(slot, index, threshold)
	end
	local setGateValue = OverlaySlot.SetRangeOverlayValue
	OverlaySlot.SetRangeOverlayValue = function(slot, index, value)
		gateValues[slot] = gateValues[slot] or {}
		gateValues[slot][index] = value
		return setGateValue(slot, index, value)
	end
	local hideResourceBar = Bar.HideResourceBar
	Bar.HideResourceBar = function(self, ...)
		local r = hideResourceBar(self, ...)
		TRB.Data.snapshotData.attributes.isTracking = true
		return r
	end
	local cdm = TRB.Functions.CooldownManager
	local resolve, read = cdm.ResolveTrackedSpellId, cdm.Read
	cdm.ResolveTrackedSpellId = function(self, sourceGroup, spellId, ...)
		if spellId == SHATTER and drv.stacks ~= nil then
			return SHATTER
		end
		return resolve(self, sourceGroup, spellId, ...)
	end
	cdm.Read = function(self, trackedId, signal, sourceGroup, ...)
		if trackedId == SHATTER and drv.stacks ~= nil then
			return true, drv.stacks
		end
		return read(self, trackedId, signal, sourceGroup, ...)
	end

	local function Layout()
		try("layout", function() Bar:ApplyBarGroupsLayout(settings, barGroups) end)
	end
	local function Remap()
		try("CheckCharacter", function() Class:CheckCharacter() end)
	end
	local function Draw()
		-- Past the render transition a layout starts.
		drv.now = drv.now + 1
		try("draw", function() triggerUpdates() end)
	end
	---Draws after settings changed in place, which the options window has every pass read again.
	local function DrawEdited()
		TRB.Functions.Color:MarkPaintStale()
		Draw()
	end
	local function Node(index)
		return group:GetNode(index)
	end
	local function Range(index, min, max)
		local r = ranges[Node(index)]
		return r ~= nil and r[1] == min and r[2] == max
	end
	local function Bounds(...)
		local expected = { ... }
		local bounds = group.nodeBounds
		if bounds == nil or #bounds ~= #expected then
			return false
		end
		for i = 1, #expected do
			if bounds[i] ~= expected[i] then
				return false
			end
		end
		return true
	end
	local function Near(a, b)
		return a ~= nil and b ~= nil and math.abs(a - b) < 0.001
	end
	---The thresholds of the gates a charge shows, in paint order, and their colors.
	local function Gates(index)
		local slot = Node(index):GetOverlaySlot("shatterCharge")
		local shown, colors = {}, {}
		if slot ~= nil and slot.rangeOverlayFrames ~= nil then
			for i = 1, #slot.rangeOverlayFrames do
				if slot.rangeOverlayFrames[i]:IsShown() then
					shown[#shown + 1] = gateThresholds[slot] and gateThresholds[slot][i]
					colors[#colors + 1] = slot.rangeColors[i]
				end
			end
		end
		return shown, colors, slot
	end
	local function List(t)
		local parts = {}
		for i = 1, #t do
			parts[i] = tostring(t[i])
		end
		return table.concat(parts, ",")
	end

	Layout()
	check("the stack view has a node per stack, each one stack wide", group.nodeCount == 20 and group.nodeBounds == nil
		and Range(1, 0, 1) and Range(7, 6, 7) and Range(20, 19, 20))

	shatterSettings.chargeView = true
	Layout()
	check("Ice Lance charges take 5 stacks each without Polished Focus", group.nodeCount == 4 and Bounds(0, 5, 10, 15, 20)
		and Range(1, 0, 5) and Range(2, 5, 10) and Range(4, 15, 20))
	check("equal charges are equally wide", Near(Node(1).width, Node(4).width) and Near(Node(2).width, Node(3).width))
	check("the nodes past the charges hide", not Node(5):GetFrame():IsShown() and not Node(20):GetFrame():IsShown())

	cache.talents.talents[POLISHED_FOCUS] = TRB.Classes.Talent:New(POLISHED_FOCUS, 1, 1)
	Remap()
	check("Polished Focus makes it 6 stacks each, the last charge holding the 2 left over", TRB.Data.character.shatterStackThreshold == 6
		and group.nodeCount == 4 and Bounds(0, 6, 12, 18, 20) and Range(3, 12, 18) and Range(4, 18, 20))
	---How far the charges reach, from the first one's start to the last one's end.
	---@return number
	local function GetDrawnWidth()
		local drawnWidth = Bar:GetDrawnSpacing(Bar:GetEffectiveSpacing(shatterSettings), Node(1).width, Node(1).height) * (group.nodeCount - 1)
		for i = 1, group.nodeCount do
			drawnWidth = drawnWidth + Node(i).width
		end
		return drawnWidth
	end
	check("the last charge is a third as wide", Near(Node(1).width, Node(3).width) and Near(Node(4).width * 3, Node(1).width))
	check("and ends with the bar that they are matched to", shatterSettings.anchor.matchWidth == true and Near(GetDrawnWidth(), barGroups.primary.layoutWidth))

	-- With a fixed node width, the size the anchor tree and Edit Mode read is what the bar draws.
	local savedMatchWidth, savedWidth = shatterSettings.anchor.matchWidth, shatterSettings.width
	-- 44 pixels on the harness's screen, a third of which isn't whole pixels.
	shatterSettings.anchor.matchWidth, shatterSettings.width = false, 31
	Layout()
	local spacing, drawnWidth = Bar:GetEffectiveSpacing(shatterSettings), GetDrawnWidth()
	local totalWidth, reportedWidth = Bar:GetMultiNodeBarTotalWidth("shatter", shatterSettings, group)
	check("a fixed node width sizes a full charge, and the bar reports the width it draws", Near(Node(1).width, Bar:RoundToPixels(shatterSettings.width))
		and Near(reportedWidth, drawnWidth) and Near(group.layoutWidth, drawnWidth))
	check("beside the one that its settings add up to", Near(totalWidth, shatterSettings.width * (3 + 1 / 3) + spacing * (group.nodeCount - 1)))
	check("the last charge is the whole pixels nearest to a third of that", Near(Node(4).width, 15 / 1.40625))
	shatterSettings.width = 13
	Layout()
	-- A border of 2 units is 3 pixels on the harness's screen, which has 1.40625 to a unit.
	check("a last charge too narrow for the border that the others share keeps its fill, with a border a pixel thinner", shatterSettings.border == 2
		and Near(Node(1).border, 3 / 1.40625) and Near(Node(3).border, 3 / 1.40625) and Near(Node(4).border, 2 / 1.40625) and Node(4).width - 2 * Node(4).border > 1 / 1.40625)
	shatterSettings.width = savedWidth
	shatterSettings.anchor.matchWidth = savedMatchWidth
	Layout()

	drv.stacks = 15
	Draw()
	check("each charge takes the count at its own scale", values[Node(1)] == 15 and valueMaxes[Node(1)] == 6
		and valueMaxes[Node(3)] == 18 and valueMaxes[Node(4)] == 20)
	local gates1, colors1, slot1 = Gates(1)
	local gates4 = Gates(4)
	check("a full Ice Lance gates on its last stack in the full charge color", List(gates1) == "6" and colors1[1] == shatterColors.threshold
		and List(Gates(2)) == "12" and List(Gates(3)) == "18")
	check("the 18-20 charge is no full Ice Lance, so it gets no full charge color", #gates4 == 0)
	check("the gates read the count", slot1 ~= nil and gateValues[slot1] ~= nil and gateValues[slot1][1] == 15)

	-- Nothing changed, so a second draw writes nothing, or only the count to each gate when the count is secret.
	local gateWrites = { range = 0, show = 0, value = 0 }
	local wrappedGates = {}
	for index = 1, 3 do
		local slot = Node(index):GetOverlaySlot("shatterCharge")
		for i = slot:GetRangeBaselineIndex(), #slot.rangeOverlayFrames do
			local gate = slot.rangeOverlayFrames[i]
			local setRange, show, setGateFill = gate.SetMinMaxValues, gate.Show, gate.SetValue
			gate.SetMinMaxValues = function(self, ...) gateWrites.range = gateWrites.range + 1 return setRange(self, ...) end
			gate.Show = function(self, ...) gateWrites.show = gateWrites.show + 1 return show(self, ...) end
			gate.SetValue = function(self, ...) gateWrites.value = gateWrites.value + 1 return setGateFill(self, ...) end
			wrappedGates[#wrappedGates + 1] = gate
		end
	end
	Draw()
	check("an unchanged draw writes nothing to the gates", gateWrites.range == 0 and gateWrites.show == 0 and gateWrites.value == 0)
	drv.stacks = SECRET
	Draw()
	gateWrites.range, gateWrites.show, gateWrites.value = 0, 0, 0
	Draw()
	check("with a secret count it skips the gates' ranges and shows, writing only the count", gateWrites.range == 0 and gateWrites.show == 0
		and gateWrites.value == 3)
	drv.stacks = 15
	for _, gate in ipairs(wrappedGates) do
		gate.SetMinMaxValues, gate.Show, gate.SetValue = nil, nil, nil
	end

	local indicator1, indicator2 = shatterColors.customIndicators[1], shatterColors.customIndicators[2]
	local savedModes = { indicator1.mode, indicator2.mode, indicator1.value, indicator2.value }
	indicator1.mode, indicator1.value = "enabled", 12
	DrawEdited()
	local gates2, colors2 = Gates(2)
	check("a custom indicator on a charge's last stack replaces its full charge color", List(gates2) == "12" and colors2[1] == indicator1)
	indicator2.mode, indicator2.value = "enabled", 9
	DrawEdited()
	gates2, colors2 = Gates(2)
	check("custom indicators in one charge gate in stack order, with no full charge color", List(gates2) == "9,12"
		and colors2[1] == indicator2 and colors2[2] == indicator1)
	check("charges without a custom indicator keep their full charge color", List(Gates(1)) == "6" and List(Gates(3)) == "18")
	indicator1.mode, indicator2.mode, indicator1.value, indicator2.value = savedModes[1], savedModes[2], savedModes[3], savedModes[4]

	shatterColors.threshold.enabled = false
	DrawEdited()
	check("with Change Shatter color at Ice Lance stacks off, no charge gates", #Gates(1) == 0 and #Gates(2) == 0 and #Gates(3) == 0)
	shatterColors.threshold.enabled = true

	drv.stacks = SECRET
	DrawEdited()
	local _, _, secretSlot = Gates(2)
	check("a secret count goes straight to the nodes and the gates", values[Node(2)] == SECRET
		and secretSlot ~= nil and gateValues[secretSlot][1] == SECRET)
	drv.stacks = 15

	-- Custom threshold lines sit at their stack inside its charge.
	local positions = {}
	local Threshold = TRB.Functions.Threshold
	local reposition = Threshold.RepositionThresholdCustomBar
	Threshold.RepositionThresholdCustomBar = function(self, frameKey, threshold, show, parentFrame, positionValue, positionMax, ...)
		positions[frameKey] = { parentFrame = parentFrame, value = positionValue, max = positionMax }
		return reposition(self, frameKey, threshold, show, parentFrame, positionValue, positionMax, ...)
	end
	local lines = {}
	settings.thresholds.customThresholds = settings.thresholds.customThresholds or {}
	for _, stack in ipairs({ 9, 12, 19 }) do
		local guid = "trbDriverShatter" .. stack
		local dictionaryKey = TRB.Functions.Settings:GetCustomThresholdDictionaryKey(guid)
		settings.thresholds.customThresholds[guid] = TRB.Functions.Settings:NormalizeCustomThresholdLine({ guid = guid, name = "Driver", barTarget = "shatter",
			value = stack, iconSourceType = "none", iconSourceId = 0 }, guid)
		settings.thresholds.thresholdDictionary[dictionaryKey] = TRB.Functions.Settings:DefaultThresholdDictionaryEntry(true)
		lines[stack] = { guid = guid, dictionaryKey = dictionaryKey }
	end
	try("custom threshold lines", function() Threshold:UpdateCustomThresholdLines(settings, barGroups) end)
	local function LineAt(stack, nodeIndex, fraction)
		for frameKey, position in pairs(positions) do
			if frameKey:find(lines[stack].dictionaryKey, 1, true) then
				return position.parentFrame == Node(nodeIndex):GetFrame() and Near(position.value, fraction) and position.max == 1
			end
		end
		return false
	end
	check("a line at 9 stacks sits halfway through the second charge", LineAt(9, 2, 0.5))
	check("a line at 12 stacks sits at the end of the second charge", LineAt(12, 2, 1))
	check("a line at 19 stacks sits halfway through the 18-20 charge", LineAt(19, 4, 0.5))
	for _, line in pairs(lines) do
		settings.thresholds.customThresholds[line.guid] = nil
		settings.thresholds.thresholdDictionary[line.dictionaryKey] = nil
	end
	Threshold.RepositionThresholdCustomBar = reposition

	shatterSettings.chargeView = false
	Layout()
	Draw()
	local _, _, offSlot = Gates(1)
	check("turning it off brings back a node per stack", group.nodeCount == 20 and group.nodeBounds == nil
		and Range(1, 0, 1) and Range(4, 3, 4) and Near(Node(1).width, Node(4).width))
	check("and takes the charge gates down", offSlot ~= nil and #Gates(1) == 0 and #Gates(2) == 0
		and not offSlot.rangeOverlayFrames[offSlot:GetRangeBaselineIndex()]:IsShown())
	check("the stack view passes the count unscaled, as before", values[Node(7)] == 15 and valueMaxes[Node(7)] == nil)

	-- The options checkbox writes the setting and redraws the live bar.
	local Tabs = TRB.Functions.OptionsUi.Tabs
	local Primitives = TRB.Functions.OptionsUi.Primitives
	local ColorPickers = TRB.Functions.OptionsUi.ColorPickers
	-- The stub frames report no anchors, so the rows are read from what each builder is given.
	local buildCheckboxRow, buildGradient = Primitives.BuildCheckboxRow, ColorPickers.BuildGradientColorPicker
	local checkboxY, barColorY = nil, nil
	Primitives.BuildCheckboxRow = function(self, parent, name, label, tooltip, y, ...)
		if name == "TwintopResourceBar_Mage_Frost_shatterChargeView" then
			checkboxY = y
		end
		return buildCheckboxRow(self, parent, name, label, tooltip, y, ...)
	end
	ColorPickers.BuildGradientColorPicker = function(self, parent, description, colorTable, textWidth, frameSize, x, y, ...)
		if colorTable == TRB.Data.settings.mage.frost.colors.bars.shatter.bar then
			barColorY = y
		end
		return buildGradient(self, parent, description, colorTable, textWidth, frameSize, x, y, ...)
	end
	local createFrame = desktop.CreateFrame
	local growthMenu = nil
	desktop.CreateFrame = function(frameType, name, ...)
		local frame = createFrame(frameType, name, ...)
		if type(name) == "string" and name:find("_shatter_GrowthDirection$") then
			rawset(frame, "SetupMenu", function(_, generator) growthMenu = generator end)
		end
		return frame
	end
	local built = 0
	for _, parent in ipairs(drv.groups) do
		if parent.tabConstructors ~= nil and parent.tabConstructors.shatterBar ~= nil then
			built = built + 1
			try("the Shatter tab", function() Tabs:EnsureTabConstructed(parent, "shatterBar") end)
		end
	end
	Primitives.BuildCheckboxRow, ColorPickers.BuildGradientColorPicker = buildCheckboxRow, buildGradient
	desktop.CreateFrame = createFrame
	local L = TRB.Localization
	local controls = TRB.Frames.interfaceSettingsFrameContainer.controls.mage_frost
	local checkbox = controls ~= nil and controls.checkBoxes ~= nil and controls.checkBoxes.shatterChargeView or nil
	check("the Shatter tab has the Show Ice Lance charges checkbox", built > 0 and checkbox ~= nil
		and checkbox.tooltip == L["MageFrostCheckboxShatterChargeViewTooltip"])
	check("it shares the Shatter bar color's row", checkboxY ~= nil and checkboxY == barColorY)
	local shatterDef = TRB.Classes.BarTypeRegistry:GetInstance():Get("shatter")
	local stackWidth = string.format(L["SecondaryWidth"], shatterDef.displayName)
	local stackHeight = string.format(L["SecondaryHeight"], shatterDef.displayName)
	local function Titles(width, height)
		local widthSlider, heightSlider = controls and controls.shatterWidth, controls and controls.shatterHeight
		return widthSlider ~= nil and heightSlider ~= nil
			and widthSlider.Title:GetText() == width and heightSlider.Title:GetText() == height
	end
	-- Picks a growth direction from the tab's dropdown, which applies it a frame later.
	local function Grow(value)
		local generator = growthMenu
		if generator == nil then
			return
		end
		local menu = { picks = {} }
		function menu:CreateRadio(_, _, setSelected, data) self.picks[data] = setSelected end
		generator(nil, menu)
		menu.picks[value](value)
		stubs.fireEvents("TRB_DRAIN_GROWTH", ctx.addonName)
	end
	check("the stack view keeps the Shatter size slider titles", Titles(stackWidth, stackHeight))
	if checkbox ~= nil then
		local checked = true
		checkbox.GetChecked = function() return checked end
		try("checking it", function() checkbox.__scripts.OnClick(checkbox) end)
		check("checking it turns on Ice Lance charges on the live bar", TRB.Data.settings.mage.frost.bars.shatter.chargeView == true
			and group.nodeCount == 4 and Bounds(0, 6, 12, 18, 20))
		check("and retitles the width slider, which sizes one charge", Titles(L["MageFrostShatterChargeWidth"], stackHeight))
		check("the Shatter tab has a growth direction dropdown", growthMenu ~= nil)
		if growthMenu ~= nil then
			try("growing bottom to top", function() Grow("bottomTop") end)
			check("growing vertically moves that title to the height slider", Titles(stackWidth, L["MageFrostShatterChargeHeight"]))
			try("growing left to right", function() Grow("leftRight") end)
			check("growing left to right gives it back to the width slider", Titles(L["MageFrostShatterChargeWidth"], stackHeight))
		end
		checked = false
		try("unchecking it", function() checkbox.__scripts.OnClick(checkbox) end)
		check("unchecking it brings the stacks back", TRB.Data.settings.mage.frost.bars.shatter.chargeView == false
			and group.nodeCount == 20)
		check("and the Shatter size slider titles", Titles(stackWidth, stackHeight))
	end

	return errors
end

return hooks
