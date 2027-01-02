-- What the client draws, by its own rounding: keeps the anchors, sizes, fills, and backdrops the stubs drop, and turns them
-- into screen pixels. Call Install, or InstallBackdrops, from a driver's afterInstall hook, after parity.Install.
local desktop = _G --[[@as table<string, any>]]

local M = {}
-- The screen the client reports. Positions come out in UI units, and `Pixels` turns them into what is drawn.
-- `halvesUp`: which way an empty part of exactly half a unit goes. The client decides by the bar's place, so check both ways.
M.world = { screenHeight = 1440, scale = 0.64, inCombat = false, halvesUp = false }
local world = M.world

---@return number
function M.PixelsPerUnit()
	return world.screenHeight / 768 * world.scale
end

---Has every frame answer these methods instead of the stubs' own.
---@param recorders table<string, function>
local function Record(recorders)
	local meta = getmetatable(desktop.CreateFrame("Frame"))
	local index = meta.__index
	meta.__index = function(frame, key)
		return recorders[key] or index(frame, key)
	end
end

---Reports the screen, and keeps each frame's backdrop with its colors.
function M.InstallBackdrops()
	desktop.GetPhysicalScreenSize = function() return world.screenHeight * 16 / 9, world.screenHeight end
	desktop.UIParent.GetEffectiveScale = function() return world.scale end

	local function RebuildBackdrop(frame)
		rawset(frame, "__backdrops", (rawget(frame, "__backdrops") or 0) + 1)
		-- A copy, as a later change to the table draws nothing by itself.
		local backdrop = rawget(frame, "backdropInfo")
		rawset(frame, "__backdrop", backdrop ~= nil and desktop.CopyTable(backdrop) or nil)
		-- The client paints both parts of a new backdrop white.
		rawset(frame, "__borderColor", { 1, 1, 1, 1 })
		rawset(frame, "__backgroundColor", { 1, 1, 1, 1 })
	end
	Record({
		ApplyBackdrop = RebuildBackdrop,
		SetBackdropBorderColor = function(frame, ...) rawset(frame, "__borderColor", { ... }) end,
		SetBackdropColor = function(frame, ...) rawset(frame, "__backgroundColor", { ... }) end,
		GetBackdropBorderColor = function(frame) return unpack(rawget(frame, "__borderColor") or {}) end,
		GetBackdropColor = function(frame) return unpack(rawget(frame, "__backgroundColor") or {}) end,
	})
	local create = desktop.CreateFrame
	desktop.CreateFrame = function(...)
		local frame = create(...)
		if rawget(frame, "SetBackdrop") ~= nil then
			rawset(frame, "SetBackdrop", function(self, backdrop)
				-- The client keeps the table it is given.
				rawset(self, "backdropInfo", backdrop)
				RebuildBackdrop(self)
			end)
		end
		return frame
	end
end

---Keeps each frame's anchors, scale, alpha, and fill settings too.
function M.Install()
	M.InstallBackdrops()
	desktop.InCombatLockdown = function() return world.inCombat end
	Record({
		ClearAllPoints = function(frame) rawset(frame, "__points", {}) end,
		SetPoint = function(frame, point, relativeTo, relativePoint, x, y)
			if type(relativeTo) == "number" then
				relativeTo, relativePoint, x, y = nil, point, relativeTo, relativePoint
			end
			local points = rawget(frame, "__points") or {}
			local index = #points + 1
			for i, anchor in ipairs(points) do
				-- One set again for the same point takes the place of the first.
				index = anchor.point == point and i or index
			end
			points[index] = { point = point, relativeTo = relativeTo or frame:GetParent(), relativePoint = relativePoint or point, x = x or 0, y = y or 0 }
			rawset(frame, "__points", points)
		end,
		SetAllPoints = function(frame, other) rawset(frame, "__points", { { fills = other or frame:GetParent() } }) end,
		SetScale = function(frame, scale) rawset(frame, "__scale", scale) end,
		SetMinMaxValues = function(frame, low, high) rawset(frame, "__range", { low, high }) end,
		GetMinMaxValues = function(frame) return unpack(rawget(frame, "__range") or { 0, 1 }) end,
		SetOrientation = function(frame, orientation) rawset(frame, "__orientation", orientation) end,
		SetReverseFill = function(frame, isReversed) rawset(frame, "__reversed", isReversed) end,
		SetAlpha = function(frame, alpha) rawset(frame, "__alpha", alpha) end,
		SetClipsChildren = function(frame, clips) rawset(frame, "__clips", clips) end,
	})
end

---The nearest whole number to a value, twice, or both of its neighbors when it is halfway: the client then picks either.
---@param value number
---@return number low
---@return number high
function M.Nearest(value)
	local whole = math.floor(value)
	local rest = value - whole
	if math.abs(rest - 0.5) < 0.001 then
		return whole, whole + 1
	elseif rest > 0.5 then
		whole = whole + 1
	end
	return whole, whole
end

---The client rounds every edge to the nearest pixel on its own.
---@param units number
---@return number low
---@return number high
function M.Pixels(units)
	return M.Nearest(units * M.PixelsPerUnit())
end

---The pixels between two edges, or nil when either edge can go two ways.
---@param from number
---@param to number
---@return number?
function M.GetDrawnSize(from, to)
	local fromLow, fromHigh = M.Pixels(from)
	local toLow, toHigh = M.Pixels(to)
	if fromLow ~= fromHigh or toLow ~= toHigh then
		return nil
	end
	return toLow - fromLow
end

---Whether a length is a whole number of pixels.
---@param units number
---@return boolean
function M.IsWhole(units)
	local pixels = units * M.PixelsPerUnit()
	return math.abs(pixels - math.floor(pixels + 0.5)) < 1e-6
end

---How far along a frame an anchor point is, from its left and bottom edges.
---@param point string
---@return number x
---@return number y
function M.Fraction(point)
	local x = point:find("LEFT") ~= nil and 0 or point:find("RIGHT") ~= nil and 1 or 0.5
	local y = point:find("BOTTOM") ~= nil and 0 or point:find("TOP") ~= nil and 1 or 0.5
	return x, y
end

---The length of one of a frame's own units, in UI units.
---@param frame table?
---@return number
local function GetUnit(frame)
	local unit = 1
	while frame ~= nil and frame ~= desktop.UIParent do
		unit = unit * (rawget(frame, "__scale") or 1)
		frame = frame:GetParent()
	end
	return unit
end

---Where a status bar's fill is. The client rounds its empty part to whole units of the bar's own.
---@param bar table
---@return number? left
---@return number bottom
---@return number width
---@return number height
local function GetFillRect(bar)
	local left, bottom, width, height = M.GetRect(bar)
	local range = rawget(bar, "__range") or { 0, 1 }
	local isVertical, unit = rawget(bar, "__orientation") == "VERTICAL", GetUnit(bar)
	local size = isVertical and height or width
	local value = math.max(range[1], math.min(range[2], bar:GetValue()))
	local low, high = M.Nearest(size * (range[2] - value) / (range[2] - range[1]) / unit)
	local empty = (world.halvesUp and high or low) * unit
	if left == nil then
		return nil, 0, width, height
	end
	local skipped = rawget(bar, "__reversed") and empty or 0
	if isVertical then
		return left, bottom + skipped, width, height - empty
	end
	return left + skipped, bottom, width - empty, height
end

---Where a frame's anchors put it, in UI units from the screen's bottom left; nil when it has none.
---@param frame table
---@return number? left
---@return number bottom
---@return number width
---@return number height
function M.GetRect(frame)
	if frame == desktop.UIParent then
		return 0, 0, world.screenHeight * 16 / 9 / M.PixelsPerUnit(), world.screenHeight / M.PixelsPerUnit()
	end
	local parent = frame:GetParent()
	if parent ~= nil and rawget(parent, "__tex") == frame then
		return GetFillRect(parent)
	end
	local unit = GetUnit(frame)
	local width, height = frame:GetWidth() * unit, frame:GetHeight() * unit
	local points = rawget(frame, "__points") or {}
	if points[1] ~= nil and points[1].fills ~= nil then
		return M.GetRect(points[1].fills)
	end
	---@param anchor table
	---@return number? x
	---@return number y
	local function GetSpot(anchor)
		local left, bottom, otherWidth, otherHeight = M.GetRect(anchor.relativeTo)
		if left == nil then
			return nil, 0
		end
		local toX, toY = M.Fraction(anchor.relativePoint)
		return left + toX * otherWidth + anchor.x * unit, bottom + toY * otherHeight + anchor.y * unit
	end
	if points[1] == nil then
		return nil, 0, width, height
	end
	local x, y = GetSpot(points[1])
	if x == nil then
		return nil, 0, width, height
	end
	local fromX, fromY = M.Fraction(points[1].point)
	if points[2] ~= nil then
		-- Two corners set the size too.
		local otherX, otherY = GetSpot(points[2])
		local otherFromX, otherFromY = M.Fraction(points[2].point)
		width = otherFromX ~= fromX and (otherX - x) / (otherFromX - fromX) or width
		height = otherFromY ~= fromY and (otherY - y) / (otherFromY - fromY) or height
	end
	return x - fromX * width, y - fromY * height, width, height
end

---A region with every frame that clips it, up to a bar that it is on.
---@param region table
---@param bar table
---@return table[]
function M.GetClips(region, bar)
	local frames, frame = { region }, region:GetParent()
	while frame ~= nil and frame ~= bar do
		if rawget(frame, "__clips") then
			frames[#frames + 1] = frame
		end
		frame = frame:GetParent()
	end
	return frames
end

---What frames clipped by each other leave along a bar, in UI units from the screen's left or bottom; nothing when to isn't past from.
---@param frames table[]
---@param direction trbFillDirection
---@return number from
---@return number to
function M.GetVisibleSpan(frames, direction)
	local isVertical = direction == "bottomTop" or direction == "topBottom"
	local low, high = -math.huge, math.huge
	for _, frame in ipairs(frames) do
		local left, bottom, width, height = M.GetRect(frame)
		local start = isVertical and bottom or left --[[@as number]]
		low, high = math.max(low, start), math.min(high, start + (isVertical and height or width))
	end
	return low, high
end

return M
