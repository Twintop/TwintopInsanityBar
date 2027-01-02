-- Checks which passes paint a node again, and that one a pass leaves alone had nothing left to paint (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
-- Widget setters and glow calls made while watching.
local watch = { on = false, writes = 0, last = nil }
local FILL, BORDER, BACKGROUND, CAP, OTHER, CLAIMED = "FF111111", "FF222222", "80333333", "FF444444", "FF555555", "FF666666"
local KEY = "nodePaintProbe"

---Counts the writes a function makes.
---@param fn fun()
---@return integer writes
---@return string? last # The last setter it called
local function CountWrites(fn)
	watch.on, watch.writes, watch.last = true, 0, nil
	fn()
	watch.on = false
	return watch.writes, watch.last
end

local function CountWrite(name)
	if watch.on then
		watch.writes, watch.last = watch.writes + 1, name
	end
end

-- What each widget setter was last given, and, while watched, what it had been given before.
local given = { values = setmetatable({}, { __mode = "k" }), before = nil }

---Notes one setter call.
---@param widget table
---@param name string
local function NoteGiven(widget, name, ...)
	local values = given.values[widget]
	if values == nil then
		values = {}
		given.values[widget] = values
	end
	local before = given.before
	if before ~= nil then
		before[widget] = before[widget] or {}
		if before[widget][name] == nil then
			before[widget][name] = values[name] or "nothing"
		end
	end
	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = tostring((select(i, ...)))
	end
	values[name] = table.concat(parts, ",")
end

---Runs a function and finds a widget setter it left with another value.
---@param fn fun()
---@return string? change
local function FindChange(fn)
	local before = {}
	given.before = before
	fn()
	given.before = nil
	for widget, names in pairs(before) do
		for name, value in pairs(names) do
			if given.values[widget][name] ~= value then
				return name .. ": " .. value .. " to " .. given.values[widget][name]
			end
		end
	end
	return nil
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	desktop.UnitStagger = function() return 0 end
	desktop.UnitPartialPower = function() return 0 end
	local meta = getmetatable(desktop.CreateFrame("Frame"))
	local index = meta.__index
	local noted = {}
	meta.__index = function(self, key)
		local value = index(self, key)
		if type(key) ~= "string" or key:find("^Set") == nil or value == nil then
			return value
		end
		CountWrite(key)
		-- A method the stubs don't define is a callable table.
		local byMethod = noted[key] or setmetatable({}, { __mode = "k" })
		noted[key] = byMethod
		if byMethod[value] == nil then
			byMethod[value] = function(widget, ...)
				if type(widget) == "table" then
					NoteGiven(widget, key, ...)
				end
				return value(widget, ...)
			end
		end
		return byMethod[value]
	end
end

-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local errors = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		if not ok then
			errors = errors + 1
		end
	end
	local function try(label, fn)
		local ok, err = xpcall(fn, desktop.debug.traceback)
		if not ok then
			check(label .. " runs without an error", false, err)
		end
		return ok
	end
	local function Drain(prefix)
		for i = 1, 20 do
			local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. prefix .. "_" .. i, ctx.addonName)
			if timerFailures == 0 then
				break
			end
		end
	end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	Drain("SETUP")

	local Bar, Color, Glow = TRB.Functions.Bar, TRB.Functions.Color, TRB.Functions.Glow
	local Character, Settings = TRB.Functions.Character, TRB.Functions.Settings
	local resolved = TRB.Data.resolvedIndicators
	local colorCache = TRB.Data.cache.colors
	local customGlow = TRB.Details.addonData.libs.CustomGlow
	for _, name in ipairs({ "PixelGlow_Start", "PixelGlow_Stop", "AutoCastGlow_Start", "AutoCastGlow_Stop", "ButtonGlow_Start", "ButtonGlow_Stop",
		"ProcGlow_Start", "ProcGlow_Stop" }) do
		customGlow[name] = function() CountWrite(name) end
	end
	local optionsFrame = desktop.CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame
	desktop.ColorPickerFrame:Hide()

	-- One node, and each thing that writes to it or that its paint reads, in turn.
	local node = TRB.Classes.BarNode:New(desktop.UIParent, "NodePaintTest", 1)
	node:SetDimensions(100, 20, 2)
	node:SetTextures("fill", "border", "background")
	local endCap = { enabled = true, color = CAP, width = 2, useBorderColor = true, useBorderColorExceptDefault = false }
	node:ApplyEndCap(endCap, OTHER)
	---@type { key: string?, fill: any, border: any, background: any, element: string?, elementColor: string? }
	local want = { key = KEY, fill = FILL, border = BORDER, background = BACKGROUND }
	-- Only a full paint clears a record's source.
	local UNPAINTED = {}
	---@return boolean painted # Whether the pass painted the node, rather than leaving it alone
	local function Paint()
		node.painted.source = UNPAINTED
		Bar:PaintNode(node, want.key, want.fill, want.border, want.background, want.element, want.elementColor)
		return node.painted.source ~= UNPAINTED
	end
	local function Source(kind, key)
		local cached = colorCache[kind][key]
		return cached ~= nil and cached.source or nil
	end
	---Whether the node wears the flat colors asked for.
	local function IsWorn()
		return (type(want.fill) ~= "string" or (Source("bar", node.resourceKey) == want.fill and not node.gradientActive))
			and (not want.border or Source("border", node.borderKey) == want.border)
			and (not want.background or Source("backdrop", node.backgroundKey) == want.background)
	end
	---Checks that a change has the next pass paint the node, and the one after leave it alone.
	---@param label string
	---@param change fun()
	local function Repaints(label, change)
		Paint()
		local settled = not Paint()
		change()
		local first, second = Paint(), Paint()
		check(label .. " has the node painted once", settled and first and not second, tostring(settled) .. " " .. tostring(first) .. " " .. tostring(second))
		check(label .. " leaves the node in its own colors", IsWorn())
	end
	---Checks that something which changes nothing the paint covers leaves the node alone.
	---@param label string
	---@param change fun()
	local function Keeps(label, change)
		Paint()
		change()
		check(label .. " leaves the node alone", not Paint())
	end
	local red = { GetRGBA = function() return 1, 0, 0, 1 end }
	---What a widget's setter was last given.
	---@param widget table
	---@param name string
	---@return string?
	local function LastGiven(widget, name)
		return (given.values[widget] or {})[name]
	end
	local function CapColor()
		return LastGiven(node.overlaySlots.endCap:GetEndCapFrame().texture, "SetVertexColor")
	end
	---@param color string
	local function AsGiven(color)
		return table.concat({ Color:GetRGBAFromString(color, true) }, ",")
	end

	check("The first pass paints the node", Paint() and IsWorn())
	check("A pass with nothing changed leaves it alone", not Paint())
	Repaints("Another fill written over it", function() node:SetColor(OTHER) end)
	Repaints("Another border written over it", function() node:SetBorderColor(OTHER) end)
	Repaints("Another background written over it", function() node:SetBackgroundColorFromString(OTHER) end)
	Repaints("A background given as numbers", function() node:SetBackgroundColor(1, 0, 0, 1) end)
	Repaints("A two-color fill written over it", function() node:SetColorGradient(OTHER, CAP, "horizontal") end)
	Keeps("Its own colors written again", function()
		node:SetColor(FILL)
		node:SetBorderColor(BORDER)
		node:SetBackgroundColorFromString(BACKGROUND)
	end)
	Repaints("A curve over its fill", function() node:SetColorCurve(red) end)
	Repaints("A curve over its border", function() node:SetBorderColorCurve(red) end)
	Repaints("A curve over its background", function() node:SetBackgroundColorCurve(red) end)
	want.fill, want.border, want.background = false, false, false
	Keeps("Curves over elements it doesn't paint", function()
		node:SetColorCurve(red)
		node:SetBorderColorCurve(red)
		node:SetBackgroundColorCurve(red)
	end)
	Repaints("Its own colors after the curves", function() want.fill, want.border, want.background = FILL, BORDER, BACKGROUND end)

	Repaints("New textures", function() node:SetTextures("fill2", "border2", "background2") end)
	Repaints("A new size", function() node:SetDimensions(120, 24, 2) end)
	Repaints("A new border size", function() node:SetDimensions(120, 24, 3) end)
	Repaints("A new fill direction", function() node:SetFillDirection("rightLeft") end)
	Keeps("The same fill direction", function() node:SetFillDirection("rightLeft") end)
	endCap.width = 4
	Repaints("New End Cap settings", function() node:ApplyEndCap(endCap, OTHER) end)
	Keeps("The same End Cap settings", function() node:ApplyEndCap(endCap, OTHER) end)
	Repaints("An End Cap colored by something else", function()
		node:ApplyEndCapIndicator(OTHER, nil)
		check("Its color shows on the cap", CapColor() == AsGiven(OTHER), CapColor())
	end)
	check("and the cap wears the border's color again", CapColor() == AsGiven(BORDER), CapColor())
	Repaints("An End Cap colored by a curve", function()
		node:ApplyEndCapIndicator(nil, red)
		check("Its color shows on the cap too", CapColor() == "1,0,0,1", CapColor())
	end)
	check("and the cap wears the border's color after it", CapColor() == AsGiven(BORDER), CapColor())
	local function IsIconWorn()
		return node._iconBorderR ~= nil and node._iconBorderR == colorCache.border[node.borderKey].r
			and node._iconBackgroundR ~= nil and node._iconBackgroundR == colorCache.backdrop[node.backgroundKey].r
	end
	Repaints("An icon frame made", function() node:EnsureIcon() end)
	check("and the icon wears the bar's colors", IsIconWorn())
	Repaints("A side icon laid out", function() node:ApplyIconLayout("left", 20, 2, 1, 0) end)
	check("and the icon still wears them", IsIconWorn())
	Repaints("The icon's own border color", function() node:SetIconBorderColorString("FFFFFFFF") end)
	check("and its border is the bar's again", node._iconBorderR == colorCache.border[node.borderKey].r)
	Repaints("The icon's own background color", function() node:SetIconBackgroundColorString("FFFFFFFF") end)
	check("and its background is the bar's again", node._iconBackgroundR == colorCache.backdrop[node.backgroundKey].r)

	Repaints("Another fill asked for", function() want.fill = OTHER end)
	Repaints("Another border asked for", function() want.border = OTHER end)
	Repaints("Another background asked for", function() want.background = OTHER end)
	local twoColors = { color = FILL, color2 = OTHER, gradientDirection = "horizontal" }
	Repaints("A two-color fill asked for", function() want.fill = twoColors end)
	check("and it is drawn", node.gradientActive == true)
	Repaints("Its two colors cleared", function() node:ClearGradient() end)
	check("and they are drawn again", node.gradientActive == true)
	Repaints("One color again", function() want.fill = FILL end)
	Repaints("Another bar's indicators asked for", function() want.key = KEY .. "2" end)
	want.key = KEY
	Repaints("An End Cap element", function() want.element = "endCap2" end)
	Repaints("An End Cap element's color", function() want.elementColor = CLAIMED end)
	check("and the cap wears it", node.endCapIndicatorActive == true)
	Repaints("An End Cap's own color put back over it", function() node:ApplyEndCapIndicator(nil, nil) end)
	check("and the cap wears the element's color again", node.endCapIndicatorActive == true)
	Repaints("No End Cap element", function() want.element, want.elementColor = nil, nil end)

	Repaints("The color caches cleared", function() Character:ResetColorCaches() end)
	local activeSettings = Character:GetActiveSpecCache().settings
	Repaints("Every bar's appearance applied again", function() Bar:ApplyBarGroupsAppearance(activeSettings, TRB.Frames.barGroups) end)
	Repaints("Every bar built again", function() Bar:ConstructBarGroups(activeSettings, TRB.Frames.barGroups) end)
	Repaints("An End Cap color a specialization resolved", function() Color:SetResolvedEndCap(KEY, CLAIMED) end)
	check("and the cap wears it", node.endCapIndicatorActive == true)
	Keeps("The same End Cap color resolved again", function() Color:SetResolvedEndCap(KEY, CLAIMED) end)
	Repaints("No End Cap color", function() Color:SetResolvedEndCap(KEY, nil) end)

	-- The same node with curves over some of its elements, which follow the player's resource.
	local CurveMemo = TRB.Functions.CurveMemo
	local function StepCurve(color)
		return Color:BuildResourceThresholdCurve(nil, BORDER, color, nil, 100)
	end
	---@type { fill: any, border: any, background: any, power: integer }
	local curves = { fill = nil, border = StepCurve(CLAIMED), background = nil, power = 0 }
	local function DrawFromCurves()
		Bar:PaintCurvedNode(node, want.key, want.fill, want.border, want.background, curves.fill, curves.border, curves.background, curves.power)
	end
	local drawCurved = DrawFromCurves
	local function PaintCurved()
		return CountWrites(drawCurved)
	end
	---Checks that a change has the next pass draw the node, and the one after leave it alone.
	---@param label string
	---@param change fun()
	local function DrawsCurves(label, change)
		PaintCurved()
		local settled = PaintCurved()
		change()
		local first = PaintCurved()
		local second, last = PaintCurved()
		check(label .. " has the node's curves drawn once", settled == 0 and first > 0 and second == 0,
			settled .. " " .. first .. " " .. second .. " " .. tostring(last))
	end
	---Checks that something the curves don't follow leaves the node alone.
	---@param label string
	---@param change fun()
	local function KeepsCurves(label, change)
		PaintCurved()
		change()
		local writes, last = PaintCurved()
		check(label .. " leaves the node's curves alone", writes == 0, last)
	end
	local function BorderSource()
		return Source("border", node.borderKey)
	end
	want.fill, want.border, want.background = FILL, BORDER, BACKGROUND
	check("A curve takes over an element from its own color", PaintCurved() > 0 and BorderSource() == nil and Source("bar", node.resourceKey) == FILL)
	for _, event in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
		DrawsCurves("The player's " .. event, function() stubs.fireEventWith(event, "player", "MANA") end)
		KeepsCurves("The pet's " .. event, function() stubs.fireEventWith(event, "pet", "MANA") end)
	end
	KeepsCurves("The player's health", function() stubs.fireEventWith("UNIT_HEALTH", "player") end)
	DrawsCurves("Every stored result dropped", function() CurveMemo:Clear() end)
	KeepsCurves("The same curve built again", function() curves.border = StepCurve(CLAIMED) end)
	DrawsCurves("Another curve", function() curves.border = StepCurve(OTHER) end)
	DrawsCurves("Another resource", function() curves.power = 3 end)
	DrawsCurves("A curve over its fill too", function() curves.fill = StepCurve(CLAIMED) end)
	DrawsCurves("A curve over its background too", function() curves.background = StepCurve(CAP) end)
	DrawsCurves("Another fill curve", function() curves.fill = StepCurve(CAP) end)
	DrawsCurves("Another background curve", function() curves.background = StepCurve(CLAIMED) end)
	DrawsCurves("Another fill written over its curve", function() node:SetColor(OTHER) end)
	DrawsCurves("Another border written over its curve", function() node:SetBorderColor(OTHER) end)
	DrawsCurves("Another background written over its curve", function() node:SetBackgroundColorFromString(OTHER) end)
	DrawsCurves("Another curve written over its fill", function() node:SetColorCurve(red) end)
	DrawsCurves("Another curve written over its border", function() node:SetBorderColorCurve(red) end)
	DrawsCurves("Another curve written over its background", function() node:SetBackgroundColorCurve(red) end)
	DrawsCurves("The color caches cleared under curves", function() Character:ResetColorCaches() end)
	DrawsCurves("New textures under curves", function() node:SetTextures("fill3", "border3", "background3") end)
	DrawsCurves("A new size under curves", function() node:SetDimensions(110, 22, 2) end)
	DrawsCurves("An End Cap color under curves", function() Color:SetResolvedEndCap(KEY, CLAIMED) end)
	DrawsCurves("No End Cap color under curves", function() Color:SetResolvedEndCap(KEY, nil) end)
	DrawsCurves("Its background's own color back", function() curves.background = nil end)
	check("and the background wears it", Source("backdrop", node.backgroundKey) == BACKGROUND)
	DrawsCurves("Another background beside curves", function() want.background = OTHER end)
	want.background = BACKGROUND
	-- A fill the caller draws itself, by a curve of its own on every pass.
	DrawsCurves("A fill left to something else", function() want.fill, curves.fill = false, nil end)
	KeepsCurves("That fill's own curve", function() node:SetColorCurve(red) end)
	want.fill = FILL
	-- The cap keeps its own color under the threshold and follows the border from it.
	local exceptDefault = { enabled = true, color = CAP, width = 4, useBorderColor = true, useBorderColorExceptDefault = true }
	local capColors = {}
	local capSlot = node.overlaySlots.endCap
	capSlot.SetEndCapColorResult = function(_, result) capColors[#capColors + 1] = result end
	DrawsCurves("An End Cap that follows only an indicator's border", function() node:ApplyEndCap(exceptDefault, BORDER) end)
	check("and the cap is drawn from its own color", #capColors > 0 and desktop.CreateColor(Color:GetRGBAFromString(CAP, true)):IsEqualTo(capColors[#capColors]))
	capSlot.SetEndCapColorResult = nil
	node:ApplyEndCap(endCap, OTHER)
	DrawsCurves("Its border's own color back", function() curves.border = nil end)
	check("and the border wears it", BorderSource() == BORDER and IsWorn())
	check("A node with no curves left is painted as any other", not Paint())

	-- The same again from gradient rows, whose curves are kept until something they are made from changes.
	local rows, rowColors = { border = { color = CLAIMED } }, { bar = FILL, border = BORDER, background = BACKGROUND }
	---@type { max: number?, overcap: table?, power: integer }
	local rowOf = { max = 100, overcap = { mode = "fixed", fixed = 80 }, power = 0 }
	local buildCurve, built = Color.BuildResourceThresholdCurve, 0
	Color.BuildResourceThresholdCurve = function(...)
		built = built + 1
		return buildCurve(...)
	end
	drawCurved = function()
		Color:ApplyNodeGradientColors(node, KEY, rowColors, rows, rowOf.power, rowOf.overcap, rowOf.max)
	end
	want.key = KEY
	check("A row takes over an element from its own color", PaintCurved() > 0 and BorderSource() == nil and Source("bar", node.resourceKey) == FILL)
	PaintCurved()
	built = 0
	check("A pass with nothing changed leaves it alone and makes no curve", PaintCurved() == 0 and built == 0, built)
	stubs.fireEventWith("UNIT_POWER_FREQUENT", "player", "MANA")
	check("The player's resource moving draws the curves it has", PaintCurved() > 0 and built == 0 and PaintCurved() == 0, built)
	KeepsCurves("The same row in another table", function() rows = { border = rows.border } end)
	DrawsCurves("Another row", function() rows.border = { color = OTHER } end)
	DrawsCurves("A row edited in place, by code that says so", function()
		rows.border.color = CLAIMED
		Color:MarkPaintStale()
	end)
	DrawsCurves("Another color under a row", function() rowColors.border = CAP end)
	DrawsCurves("Another fill beside a row", function() rowColors.bar = OTHER end)
	DrawsCurves("Another background beside a row", function() rowColors.background = OTHER end)
	DrawsCurves("Another maximum", function() rowOf.max = 160 end)
	DrawsCurves("Another resource under a row", function() rowOf.power = 3 end)
	DrawsCurves("A row on its fill too", function() rows.bar = { color = CLAIMED } end)
	DrawsCurves("A row on its background too", function() rows.background = { color = CAP } end)
	DrawsCurves("Another row on its fill", function() rows.bar = { color = CAP } end)
	DrawsCurves("Another row on its background", function() rows.background = { color = CLAIMED } end)
	DrawsCurves("Another fill under a row", function() rowColors.bar = FILL end)
	DrawsCurves("Another background under a row", function() rowColors.background = BACKGROUND end)
	DrawsCurves("Another fill written over a row's curve", function() node:SetColor(OTHER) end)
	DrawsCurves("Another border written over a row's curve", function() node:SetBorderColor(OTHER) end)
	DrawsCurves("Another background written over a row's curve", function() node:SetBackgroundColorFromString(OTHER) end)
	DrawsCurves("Another curve written over a row's fill", function() node:SetColorCurve(red) end)
	DrawsCurves("Another curve written over a row's border", function() node:SetBorderColorCurve(red) end)
	DrawsCurves("Another curve written over a row's background", function() node:SetBackgroundColorCurve(red) end)
	DrawsCurves("Flat colors painted by something else", function() Bar:PaintNode(node, KEY, FILL, BORDER, BACKGROUND) end)
	DrawsCurves("Other curves painted by something else", function()
		Bar:PaintCurvedNode(node, KEY, FILL, BORDER, BACKGROUND, StepCurve(OTHER), StepCurve(OTHER), StepCurve(OTHER), rowOf.power)
	end)
	DrawsCurves("The color caches cleared under a row", function() Character:ResetColorCaches() end)
	DrawsCurves("A row's fill back to its own color", function() rows.bar = nil end)
	check("and the fill wears it", Source("bar", node.resourceKey) == FILL)
	DrawsCurves("A row's background back to its own color", function() rows.background = nil end)
	check("and the background wears it too", Source("backdrop", node.backgroundKey) == BACKGROUND)
	local ownMax = TRB.Data.character.maxResourceUnmodified
	TRB.Data.character.maxResourceUnmodified = 100
	DrawsCurves("The player's own maximum", function() rowOf.max = nil end)
	DrawsCurves("Another maximum of the player's", function() TRB.Data.character.maxResourceUnmodified = 120 end)
	TRB.Data.character.maxResourceUnmodified = ownMax
	rowColors.border = BORDER
	DrawsCurves("A maximum no curve can be made for", function() rowOf.max = 0 end)
	check("and the border wears its own color", BorderSource() == BORDER)
	DrawsCurves("One it can", function() rowOf.max = 100 end)
	DrawsCurves("No rows", function() rows = nil end)
	check("and the node wears its own colors", BorderSource() == BORDER and not Paint() and IsWorn())
	Color.BuildResourceThresholdCurve = buildCurve

	-- A Color Indicator pass over rows of the driver's own.
	local GLOW = "nodePaintGlow"
	Glow:GetAll()[GLOW] = Glow:DefaultGlow(GLOW)
	local flat = { enabled = true, color = CLAIMED, targets = { [KEY] = { endCap = true, glows = { [GLOW] = true } } } }
	local gradientCap = { enabled = true, isGradient = true, color = CLAIMED, targets = { [KEY] = { endCap = true } } }
	local gradientGlow = { enabled = true, isGradient = true, color = CLAIMED, targets = { [KEY] = { glows = { [GLOW] = true } } } }
	local shared = { indicatorColors = { flat = flat, gradientCap = gradientCap, gradientGlow = gradientGlow }, nodeOrder = { "flat" },
		gradientOrder = { "gradientCap", "gradientGlow" } }
	local met, conditionMap, ownColors = {}, {}, {}
	local barColorMap = { [KEY] = ownColors }
	local function Pass()
		wipe(ownColors)
		wipe(conditionMap)
		for key, isMet in pairs(met) do
			conditionMap[key] = isMet
		end
		Color:ApplyIndicatorColors(shared, conditionMap, barColorMap)
	end
	TRB.Data.resource = TRB.Data.resource or desktop.Enum.PowerType.Mana
	Pass()
	Keeps("A pass where no row turned on or off", Pass)
	Repaints("A row turning on", function()
		met.flat = true
		Pass()
	end)
	check("and its glow runs and its End Cap color shows", node.frame.trbGlows ~= nil and node.endCapIndicatorActive == true)
	Repaints("A row turning off", function()
		met.flat = nil
		Pass()
	end)
	check("and both are gone", node.frame.trbGlows == nil and node.endCapIndicatorActive == false)
	-- A border that follows the resource leaves no plain color for the cap to go back to.
	rows, rowOf.max = { border = { color = OTHER } }, 100
	met.flat = true
	Pass()
	PaintCurved()
	check("A flat row on the End Cap shows over a border that follows the resource", CapColor() == AsGiven(CLAIMED), CapColor())
	met.flat = nil
	Pass()
	PaintCurved()
	check("and the cap wears that border's color on the pass it turns off", BorderSource() == nil and CapColor() ~= AsGiven(CLAIMED)
		and CapColor() == LastGiven(node.frame, "SetBackdropBorderColor"), CapColor())
	rows = nil
	PaintCurved()
	Repaints("A pass made to resolve again", function()
		Color:InvalidateIndicatorPass()
		Pass()
	end)
	Repaints("Rows reconciled in place", function()
		Settings:ReconcileAllSharedIndicators({})
		Pass()
	end)
	for _, key in ipairs({ "gradientCap", "gradientGlow" }) do
		met[key] = true
		Pass()
		check("The " .. key .. " row, which follows the resource, has every pass paint the node", Paint() and Paint() and Paint())
		met[key] = nil
		Pass()
		check("and one more once it turns off", Paint() and not Paint() and node.endCapIndicatorActive == false)
	end
	optionsFrame:Show()
	Pass()
	Paint()
	Pass()
	check("With the options window open, every pass paints the node", Paint())
	optionsFrame:Hide()
	Pass()
	check("and the one after it closes", Paint())
	Pass()
	check("and none after that", not Paint())
	shared.gradientOrder[3] = "flat"
	met.flat = true
	Pass()
	check("A flat row listed among the gradient ones stays flat", next(resolved.gradients[KEY] or {}) == nil)
	shared.gradientOrder[3] = nil
	met.flat = nil
	Pass()
	-- A custom row's own condition, in a specialization with no copy of a built-in row.
	local readCondition, isConditionMet = TRB.Functions.CooldownManager.ReadCondition, true
	TRB.Functions.CooldownManager.ReadCondition = function() return isConditionMet end
	shared.indicatorColors.custom = { enabled = true, color = OTHER, custom = { conditions = { {} } }, targets = { [KEY] = { endCap = true } } }
	shared.nodeOrder[2] = "custom"
	Pass()
	check("A custom row is on while its own condition is met", resolved.barEndCaps[KEY] == OTHER)
	isConditionMet = false
	Pass()
	check("and off once it isn't", resolved.barEndCaps[KEY] == nil)
	shared.indicatorColors.custom, shared.nodeOrder[2] = nil, nil
	TRB.Functions.CooldownManager.ReadCondition = readCondition
	Pass()
	-- A row that can't be read stops one pass; the next reads every row again.
	shared.indicatorColors.late = setmetatable({}, { __index = function() error("unreadable") end })
	shared.nodeOrder[2] = "late"
	met.late = true
	check("A row that can't be read stops the pass", not pcall(Pass))
	shared.indicatorColors.late = { enabled = true, color = OTHER, targets = { [KEY] = { endCap = true } } }
	Pass()
	check("and the row is on once it can be", resolved.barEndCaps[KEY] == OTHER)
	shared.indicatorColors.late, shared.nodeOrder[2], met.late = nil, nil, nil
	Pass()

	-- The shared bars, whose rows the pass resolves for them: drawn again for a new pass, new values, or new settings.
	local snapshotData = TRB.Data.snapshotData
	local attributes = snapshotData.attributes
	local green = { GetRGBA = function() return 0, 1, 0, 1 end }
	local activeColors = Character:GetActiveSpecCache().settings
	local specHasPet = TRB.Classes.BarTypeRegistry.SpecHasPet
	TRB.Classes.BarTypeRegistry.SpecHasPet = function() return true end
	attributes.healthMax, attributes.health, attributes.healthColor = 100, 50, green
	attributes.petHealthMax, attributes.petHealth, attributes.petHealthColor = 100, 50, green
	attributes.petPowerType, attributes.petPowerMax, attributes.petPower = 0, 100, 50
	attributes.absorb = 10
	local function OwnColors(border)
		return { bar = FILL, border = { color = border }, background = { color = BACKGROUND }, absorb = { enabled = true, color = CAP, mode = "appended" } }
	end
	local function SharedSettings(border)
		local own = OwnColors(border)
		return {
			displayBar = { petHealth = {}, petPower = {} },
			colors = { healthBar = own, bars = { petHealth = own, petPower = own } },
			textures = activeColors.textures,
		}
	end
	local sharedBars = {
		{ key = "healthBar", group = "health", version = "healthValuesVersion", value = "health", update = "UpdateHealthBar" },
		{ key = "petHealthBar", group = "petHealth", version = "petValuesVersion", value = "petHealth", update = "UpdatePetBars" },
		{ key = "petPowerBar", group = "petPower", version = "petValuesVersion", value = "petPower", update = "UpdatePetBars" },
	}
	for _, bar in ipairs(sharedBars) do
		local sharedNode = TRB.Classes.BarNode:New(desktop.UIParent, "NodePaint" .. bar.group, 1)
		sharedNode:SetDimensions(100, 20, 2)
		sharedNode:SetTextures("fill", "border", "background")
		sharedNode:ApplyEndCap(endCap, OTHER)
		local drawn = {}
		for _, name in ipairs({ "SetColorCurve", "SetBorderColorCurve", "SetBackgroundColorCurve", "SetValue" }) do
			sharedNode[name] = function(self, ...)
				drawn[name] = (drawn[name] or 0) + 1
				return TRB.Classes.BarNode[name](self, ...)
			end
		end
		local groups = { [bar.group] = { GetNode = function() return sharedNode end } }
		local settings = SharedSettings(BORDER)
		local function Draw()
			wipe(drawn)
			return CountWrites(function() Bar[bar.update](Bar, groups, snapshotData, settings) end)
		end
		local function Border()
			local cached = colorCache.border[sharedNode.borderKey]
			return cached ~= nil and cached.source or nil
		end
		---Checks that a change is drawn on the next pass, and that the one after writes nothing.
		local function DrawsOnce(label, change, isDrawn)
			Draw()
			local settled = Draw()
			change()
			local first = Draw()
			local isRight = isDrawn == nil or isDrawn()
			local second, last = Draw()
			check(bar.key .. ": " .. label .. " draws it once", settled == 0 and first > 0 and second == 0 and isRight,
				settled .. " " .. first .. " " .. second .. " " .. tostring(last) .. " " .. tostring(isRight))
		end
		-- The health bar's overlays wait a frame off screen once they are made.
		Draw()
		Drain("SHARED")
		DrawsOnce("a new value", function()
			attributes[bar.value] = attributes[bar.value] + 10
			Character[bar.version] = Character[bar.version] + 1
		end, function() return drawn.SetValue == 1 end)
		DrawsOnce("another value written over it", function() sharedNode:SetValue(5) end, function() return drawn.SetValue == 1 end)
		if bar.group ~= "petPower" then
			DrawsOnce("another fill color written over it", function() sharedNode:SetColorCurve(red) end, function() return drawn.SetColorCurve == 1 end)
		end
		DrawsOnce("another border written over it", function() sharedNode:SetBorderColor(OTHER) end, function() return Border() == BORDER end)
		DrawsOnce("another background written over it", function() sharedNode:SetBackgroundColorFromString(OTHER) end)
		if bar.group == "health" then
			DrawsOnce("a new size, which its overlays follow,", function() sharedNode:SetDimensions(120, 24, 3) end)
		end
		DrawsOnce("other settings", function() settings = SharedSettings(OTHER) end, function() return Border() == OTHER end)
		local row = { enabled = true, color = CLAIMED, targets = { [bar.key] = { bar = true, border = true, background = true, endCap = true } } }
		shared.indicatorColors.shared, shared.nodeOrder[2] = row, "shared"
		Color:InvalidateIndicatorPass()
		Pass()
		DrawsOnce("a row turning on", function()
			met.shared = true
			Pass()
		end, function() return Border() == CLAIMED and sharedNode.endCapIndicatorActive == true end)
		DrawsOnce("a row turning off", function()
			met.shared = nil
			Pass()
		end, function() return Border() == OTHER and sharedNode.endCapIndicatorActive == false end)
		shared.indicatorColors.shared, shared.nodeOrder[2] = nil, nil
		for _, element in ipairs({ "bar", "border", "background", "endCap" }) do
			-- The two health fills are curves of their own, so no row can target them.
			if element ~= "bar" or bar.group == "petPower" then
				shared.indicatorColors.shared = { enabled = true, isGradient = true, color = CLAIMED, targets = { [bar.key] = { [element] = true } } }
				shared.gradientOrder[3] = "shared"
				met.shared = true
				Color:InvalidateIndicatorPass()
				Pass()
				local first = Draw()
				local setter = element == "bar" and "SetColorCurve" or element == "border" and "SetBorderColorCurve"
					or element == "background" and "SetBackgroundColorCurve" or nil
				local curved = setter == nil and sharedNode.endCapIndicatorActive or (setter ~= nil and drawn[setter] == 1)
				local second = Draw()
				if bar.group == "petPower" and setter ~= nil then
					CurveMemo:Clear()
					local third = Draw()
					check(bar.key .. ": a gradient row on its " .. element .. " is drawn again once the player's resource moves",
						first > 0 and second == 0 and third > 0 and curved, first .. " " .. second .. " " .. third .. " " .. tostring(curved))
				else
					check(bar.key .. ": a gradient row on its " .. element .. " is drawn on every pass", first > 0 and second > 0 and curved,
						first .. " " .. second .. " " .. tostring(curved))
				end
				met.shared = nil
				Pass()
				first = Draw()
				check(bar.key .. ": and its own color comes back once the " .. element .. " row is off", first > 0 and Draw() == 0
					and Border() == OTHER and sharedNode.endCapIndicatorActive == false, first)
				shared.indicatorColors.shared, shared.gradientOrder[3] = nil, nil
			end
		end
		Pass()
	end
	TRB.Classes.BarTypeRegistry.SpecHasPet = specHasPet
	Glow:GetAll()[GLOW] = nil
	Repaints("A bar no indicator can target", function() want.key = nil end)
	Repaints("Another border written over one", function() node:SetBorderColor(CLAIMED) end)

	-- The overlay of a cast's cost or gain: drawn again when anything it reads changes, else only moved with the fill.
	local casting = { enabled = true, color = FILL, gradientDirection = "disabled" }
	local spending = { enabled = true, color = BORDER, gradientDirection = "disabled" }
	local cast = { amount = 20, max = 100, casting = casting, spending = spending, texture = "casting" }
	local castSettings = { textures = { castingBar = "own", resourceBar = "fill" }, colors = {} }
	local function DrawCast()
		Bar:UpdateCastingResourceOverlay(node, TRB.Data.snapshotData, castSettings, cast.amount, cast.max, cast.casting, cast.spending, cast.texture)
	end
	---Checks that a change is drawn on the next pass, and that the one after writes nothing.
	---@param label string
	---@param change fun()
	local function Redraws(label, change)
		DrawCast()
		local settled = CountWrites(DrawCast)
		change()
		local first = CountWrites(DrawCast)
		local second, last = CountWrites(DrawCast)
		check(label .. " draws the casting overlay once", settled == 0 and first > 0 and second == 0,
			settled .. " " .. first .. " " .. second .. " " .. tostring(last))
	end
	---Which of the overlays of a gain and a cost are drawn.
	---@return string
	local function ShownOverlays()
		local slot = node.overlaySlots.casting
		local hasGain = LastGiven(slot:GetAppendedOverlayFrame(), "SetValue") ~= "0"
		local hasCost = LastGiven(slot:GetInsetOverlayFrame(), "SetValue") ~= "0"
		return hasGain and hasCost and "both" or hasGain and "gain" or hasCost and "cost" or "none"
	end
	---Whether the copy of the bar that ends the overlay is given a value as the fill is.
	---@param value any
	---@param isSmooth boolean
	---@return boolean
	local function IsCopied(value, isSmooth)
		local probe = node.overlaySlots.casting.castProbeFrame --[[@as StatusBar]]
		probe:SetValue(-1)
		node:SetValue(value, isSmooth)
		return LastGiven(probe, "SetValue") == LastGiven(node.frame, "SetValue")
	end
	node.frame.GetMinMaxValues = function() return 0, 100 end
	node:SetValue(50)
	-- Each overlay waits a frame off screen once it is made.
	DrawCast()
	Drain("GAIN")
	DrawCast()
	cast.amount = -20
	DrawCast()
	cast.amount = 20
	check("A gain right after a cost whose overlay isn't ready is drawn", CountWrites(DrawCast) > 0)
	cast.amount = -20
	DrawCast()
	Drain("COST")
	DrawCast()
	cast.amount = 20
	DrawCast()
	check("A cast's gain shows after the fill, and no cost over it", ShownOverlays() == "gain", ShownOverlays())
	check("and its end goes where the fill does, at once or smoothed", IsCopied(60, false) and IsCopied(70, true) and IsCopied(50, false))
	Redraws("A new gain", function() cast.amount = 30 end)
	Redraws("A new maximum", function() cast.max = 120 end)
	Redraws("A fill run empty", function() node:SetValue(0) end)
	Redraws("A fill come back", function() node:SetValue(50) end)
	Redraws("Another casting color", function() cast.casting = { enabled = true, color = OTHER, gradientDirection = "disabled" } end)
	Redraws("Another casting texture", function() cast.texture = "casting2" end)
	Redraws("Its color edited in place", function()
		cast.casting.color = CLAIMED
		Color:InvalidateIndicatorPass()
		Pass()
	end)
	Redraws("A cost", function() cast.amount = -30 end)
	check("and it shows over the fill, with no gain after it", ShownOverlays() == "cost", ShownOverlays())
	node:SetValue(100)
	check("and the fill takes it along, with nothing to draw", CountWrites(DrawCast) == 0)
	-- A table errors in arithmetic and in < and >, as a secret value does, but not in == or a truth test.
	local innerSecret, SECRET = desktop.issecretvalue, {}
	desktop.issecretvalue = function(value) return value == SECRET end
	for _, amount in ipairs({ -30, 30 }) do
		cast.amount = amount
		try("A cast over a secret value", function()
			DrawCast()
			check("A cast of " .. amount .. " over a secret value ends where the fill goes", IsCopied(SECRET, true) and IsCopied(SECRET, false))
			DrawCast()
			check("and has nothing more to draw", CountWrites(DrawCast) == 0)
			cast.amount = amount / 2
			DrawCast()
			check("and another one starts from it", LastGiven(node.overlaySlots.casting.castProbeFrame, "SetValue") == LastGiven(node.frame, "SetValue"))
		end)
	end
	desktop.issecretvalue = innerSecret
	node:SetValue(100)
	cast.amount = -30
	DrawCast()
	Redraws("Another spending color", function() cast.spending = { enabled = true, color = OTHER, gradientDirection = "disabled" } end)
	Redraws("The cast's end", function() cast.amount = 0 end)
	check("and both overlays are empty", ShownOverlays() == "none", ShownOverlays())
	check("and only the fill is given a value", not IsCopied(40, false) and CountWrites(function() node:SetValue(50) end) == 1)
	Redraws("The next cast", function() cast.amount = 30 end)
	for amount, kind in pairs({ [30] = "casting", [-30] = "spending" }) do
		local own = cast[kind]
		cast.amount = amount
		Redraws("Only the " .. kind .. " color turned off", function() cast[kind] = { enabled = false, color = OTHER } end)
		check("and no overlay shows", ShownOverlays() == "none", ShownOverlays())
		Redraws("The " .. kind .. " color turned on", function() cast[kind] = own end)
	end
	node:SetTimerDuration({})
	node:ClearTimerDuration()
	cast.amount = 30
	DrawCast()
	check("A cast after the client's own timer starts from an empty fill", LastGiven(node.overlaySlots.casting.castProbeFrame, "SetValue"):find("^0,") ~= nil)
	node:SetMinMax(0, 100)
	node:SetValue(50)
	DrawCast()
	Redraws("Both colors turned off", function() cast.casting, cast.spending = { enabled = false, color = OTHER }, { enabled = false, color = OTHER } end)

	-- Every specialization's real update: a node it leaves alone must have nothing left to paint.
	local audit = { passes = 0, unpassed = 0, held = 0, painted = 0, curves = 0, curved = 0, curvesHeld = 0, late = nil }
	---@param label string
	---@param paint fun()
	local function AuditHeld(label, paint)
		audit.held = audit.held + 1
		local count, last = CountWrites(paint)
		if count > 0 then
			audit.late = audit.late or (label .. " still wrote " .. tostring(last))
		end
	end
	local force = nil
	-- A pass that stands, asked to be seeded and resolved again: the class's own tables, and copies of what they held.
	local reseed = { on = false, asked = 0, map = nil, flags = nil, caps = nil, keptMap = nil, keptFlags = nil, keptCaps = nil }
	---@param byBar table<string, table>?
	---@return table<string, table>?
	local function CopyByBar(byBar)
		if byBar == nil then
			return nil
		end
		local copy = {}
		for barKey, elements in pairs(byBar) do
			local kept = {}
			for key, value in pairs(elements) do
				kept[key] = value
			end
			copy[barKey] = kept
		end
		return copy
	end
	---@param a table?
	---@param b table?
	---@return string? difference
	local function FindDifference(a, b)
		for key, value in pairs(a or {}) do
			local other = b ~= nil and b[key] or nil
			if type(value) == "table" and type(other) == "table" and value ~= other then
				local inner = FindDifference(value, other) or FindDifference(other, value)
				if inner ~= nil then
					return key .. "." .. inner
				end
			elseif value ~= other then
				return tostring(key)
			end
		end
		return nil
	end
	-- A spec that calls ApplyIndicatorColors seeds on every tick, so there is nothing kept to compare.
	local applyIndicatorColors, isWholePass = Color.ApplyIndicatorColors, false
	Color.ApplyIndicatorColors = function(...)
		isWholePass = true
		applyIndicatorColors(...)
		isWholePass = false
	end
	local isIndicatorPassCurrent = Color.IsIndicatorPassCurrent
	Color.IsIndicatorPassCurrent = function(self, sharedColors, map, barColorMap, overrides, ...)
		audit.passes = audit.passes + 1
		if force ~= nil then
			for key, row in pairs(sharedColors ~= nil and sharedColors.indicatorColors or {}) do
				-- A gradient row keeps its own condition, which its step is worked out under.
				if not row.isGradient then
					map[key] = force(key)
				end
			end
		end
		local isCurrent = isIndicatorPassCurrent(self, sharedColors, map, barColorMap, overrides, ...)
		if isCurrent and reseed.on and not isWholePass then
			reseed.asked = reseed.asked + 1
			reseed.map, reseed.flags, reseed.caps = barColorMap, overrides, resolved.barEndCaps
			reseed.keptMap, reseed.keptFlags, reseed.keptCaps = CopyByBar(barColorMap), CopyByBar(overrides), CopyByBar({ caps = resolved.barEndCaps })
			return false
		end
		return isCurrent
	end
	-- The harness has no talents or spellbook; a forced condition stands for a learned spell.
	local getUnavailable, noneUnavailable = Color.GetUnavailableIndicators, {}
	Color.GetUnavailableIndicators = function(...)
		return force ~= nil and noneUnavailable or getUnavailable(...)
	end
	local paintNode = Bar.PaintNode
	Bar.PaintNode = function(self, target, barKey, fill, border, background, element, elementColor)
		if audit.passes == 0 then
			audit.unpassed = audit.unpassed + 1
		end
		local source = target.painted.source
		target.painted.source = UNPAINTED
		local isHeld = paintNode(self, target, barKey, fill, border, background, element, elementColor)
		if target.painted.source ~= UNPAINTED then
			audit.painted = audit.painted + 1
			return isHeld
		end
		target.painted.source = source
		AuditHeld(target.name, function()
			if barKey ~= nil then
				Bar:ApplyNodeIndicators(target, barKey, element, elementColor)
			end
			if border ~= false then target:SetBorderColor(border) end
			if fill ~= false then Color:ApplyFillColor(target, fill) end
			if background ~= false then target:SetBackgroundColorFromString(background) end
		end)
		return isHeld
	end
	-- What the curves of a node last drew, against what they give now on a pass that leaves them alone.
	local BarNode = TRB.Classes.BarNode
	local worn = setmetatable({}, { __mode = "k" })
	for _, name in ipairs({ "SetColorCurve", "SetBorderColorCurve", "SetBackgroundColorCurve" }) do
		local setter = BarNode[name]
		BarNode[name] = function(self, result, companion)
			worn[self] = worn[self] or {}
			worn[self][name] = { result = result, companion = companion }
			audit.curves = audit.curves + 1
			return setter(self, result, companion)
		end
	end
	---@param a table?
	---@param b table?
	---@return boolean
	local function IsSameColor(a, b)
		if a == nil or b == nil then
			return a == b
		end
		return a:IsEqualTo(b)
	end
	local paintCurvedNode = Bar.PaintCurvedNode
	Bar.PaintCurvedNode = function(self, target, barKey, fill, border, background, fillCurve, borderCurve, backgroundCurve, powerType)
		local before = audit.curves
		paintCurvedNode(self, target, barKey, fill, border, background, fillCurve, borderCurve, backgroundCurve, powerType)
		if fillCurve ~= nil or borderCurve ~= nil or backgroundCurve ~= nil then
			audit.curved = audit.curved + 1
		end
		if audit.curves ~= before then
			return
		end
		for name, curve in pairs({ SetColorCurve = fillCurve, SetBorderColorCurve = borderCurve, SetBackgroundColorCurve = backgroundCurve }) do
			audit.curvesHeld = audit.curvesHeld + 1
			local last = worn[target][name]
			local companion = name == "SetBorderColorCurve" and Color:EvaluateEndCapCurve(target, curve, powerType) or nil
			if not IsSameColor(last.result, desktop.UnitPowerPercent("player", powerType, true, curve)) or not IsSameColor(last.companion, companion) then
				audit.late = audit.late or (target.name .. " still wears an old " .. name)
			end
		end
	end
	-- A node whose rows, colors, and resource all stand never reaches the two above, so they are asked here instead.
	local applyNodeGradientColors = Color.ApplyNodeGradientColors
	Color.ApplyNodeGradientColors = function(self, target, barKey, colors, gradients, powerType, overcap, maxResource)
		local held, painted, curved = audit.held, audit.painted, audit.curved
		applyNodeGradientColors(self, target, barKey, colors, gradients, powerType, overcap, maxResource)
		local fillCurve, borderCurve, backgroundCurve = self:GetGradientCurves(gradients, colors, overcap, maxResource)
		if fillCurve == nil and borderCurve == nil and backgroundCurve == nil then
			return
		end
		local record = target.painted
		if record.fillCurve ~= fillCurve or record.borderCurve ~= borderCurve or record.backgroundCurve ~= backgroundCurve then
			audit.late = audit.late or (target.name .. " kept a curve its rows no longer make")
		end
		if audit.held == held and audit.painted == painted and audit.curved == curved then
			local wrote = audit.curves
			Bar:PaintCurvedNode(target, barKey, colors.bar, colors.border, colors.background, fillCurve, borderCurve, backgroundCurve, powerType)
			if audit.painted ~= painted or audit.curves ~= wrote then
				audit.late = audit.late or (target.name .. " was left alone with something to paint")
			end
		end
	end
	-- A shared bar's hold is asked for by node, so its colors are looked up here.
	local isSharedPaintHeld = Bar.IsSharedPaintHeld
	Bar.IsSharedPaintHeld = function(self, target, source)
		local isHeld = isSharedPaintHeld(self, target, source)
		local groups = TRB.Frames.barGroups
		---@type string?, table?
		local barKey, colors = nil, nil
		if groups.health ~= nil and target == groups.health:GetNode(1) then
			barKey, colors = "healthBar", source.healthBar
		elseif groups.petHealth ~= nil and target == groups.petHealth:GetNode(1) then
			barKey, colors = "petHealthBar", source.bars.petHealth
		elseif groups.petPower ~= nil and target == groups.petPower:GetNode(1) then
			barKey, colors = "petPowerBar", source.bars.petPower
		end
		if isHeld and barKey ~= nil and colors ~= nil then
			local indicators = Color:GetResolvedIndicators(barKey)
			local border = (indicators and indicators.border) or colors.border.color
			local background = (indicators and indicators.background) or colors.background.color
			AuditHeld(barKey, function()
				Color:ApplyResolvedBorderOrBackground(target, barKey, "border", border)
				Color:ApplyResolvedBorderOrBackground(target, barKey, "background", background)
				Color:ApplyResolvedEndCap(target, barKey)
				Glow:ApplyIndicatorGlow(target, barKey)
			end)
		end
		return isHeld
	end
	local power = 60
	desktop.UnitPower = function() return power end
	desktop.UnitPowerMax = function() return 100 end
	local function Update()
		audit.passes = 0
		try("power", function() Character:UpdateResourceValues() end)
		try("the update", function() TRB.Functions.Class:TriggerResourceBarUpdates() end)
	end
	---Has a class seed and resolve a pass that stands, and notes anything that leaves another color behind.
	local function Reseed()
		-- A pulsing bar follows the clock.
		local getTime, now = desktop.GetTime, desktop.GetTime()
		desktop.GetTime = function() return now end
		Update()
		reseed.on, reseed.map, reseed.flags, reseed.caps = true, nil, nil, nil
		local asked = reseed.asked
		local change = FindChange(Update)
		reseed.on = false
		desktop.GetTime = getTime
		if reseed.asked == asked then
			return
		end
		audit.reseeded = audit.reseeded or FindDifference(reseed.keptMap, reseed.map) or FindDifference(reseed.map, reseed.keptMap)
			or FindDifference(reseed.keptFlags, reseed.flags) or FindDifference(reseed.flags, reseed.keptFlags)
			or FindDifference(reseed.keptCaps, { caps = reseed.caps }) or FindDifference({ caps = reseed.caps }, reseed.keptCaps) or change
	end

	local entries = {}
	for _, entry in ipairs(Character:GetSpecRegistryEntriesOrdered()) do
		if entry.classId == ctx.classId then
			entries[#entries + 1] = entry
		end
	end
	-- Each live Druid specialization draws its own bars only in its form.
	local druidForms = { druid_balance = { 31, "moonkin" }, druid_feral = { 1, "cat" }, druid_guardian = { 5, "bear" }, druid_restoration = { 0, "humanoid" } }
	for _, entry in ipairs(entries) do
		local label = entry.compositeKey
		force = nil
		if TRB.Data.character.compositeKey ~= label then
			desktop.GetSpecialization = function() return entry.specId end
			desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
			stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
			Drain("SPEC")
		end
		check(label .. ": the specialization is live", TRB.Data.character.compositeKey == label)
		local form = TRB.Flavor.id == "mainline" and druidForms[label] or nil
		if form ~= nil then
			desktop.GetShapeshiftFormID = function() return form[1] end
			TRB.Data.character.currentShapeshiftFormId, TRB.Data.character.currentShapeshiftForm = form[1], form[2]
		end
		local rows = TRB.Data.settings[entry.className][entry.specName].colors.shared.indicatorColors
		local keys = {}
		for key, row in pairs(rows) do
			keys[#keys + 1] = key
			row.enabled = true
		end
		table.sort(keys)
		audit.unpassed, audit.held, audit.painted, audit.curved, audit.curvesHeld, audit.late = 0, 0, 0, 0, 0, nil
		reseed.asked, audit.reseeded = 0, nil
		optionsFrame:Show()
		Update()
		optionsFrame:Hide()
		-- All off, all on, then each on alone, with a pass over the same state and a change of power after each.
		for i = -1, #keys do
			force = function(key) return i == 0 or key == keys[i] end
			TRB.Data.character.inCombat = i % 2 == 0
			Update()
			Update()
			Reseed()
			-- The default curves step at a full bar.
			power = power == 100 and 40 or 100
			CurveMemo:Clear()
			Update()
		end
		check(label .. ": a pass resolved before every paint", audit.unpassed == 0, audit.unpassed)
		check(label .. ": nodes are left alone", audit.held > 0 and audit.painted > 0, audit.held .. " of " .. (audit.held + audit.painted))
		check(label .. ": curves are left alone too", audit.curved == 0 or audit.curvesHeld > 0, audit.curvesHeld .. " of " .. audit.curved)
		check(label .. ": with nothing left to paint", audit.late == nil, audit.late)
		check(label .. ": a pass left standing holds what seeding and resolving it again gives", audit.reseeded == nil, audit.reseeded)
		check(label .. ": and passes stand", (reseed.asked > 0) == (form == nil), reseed.asked)
	end

	print(string.format("DRIVER node-paint: %d failures", errors))
	return errors
end

return hooks
