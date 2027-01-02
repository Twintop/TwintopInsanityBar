-- Checks that bars, borders, threshold lines, end caps, cast bar lines, and the gaps between bars come out in whole screen
-- pixels at ten screen and scale pairs, that a fill ends on its line at the line's own value, and that a new scale lays the bars out
-- again and draws the options window's lines for it (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")
local client = desktop.require("drivers.client-pixels")
local world, PixelsPerUnit, Nearest, Pixels, GetDrawnSize = client.world, client.PixelsPerUnit, client.Nearest, client.Pixels, client.GetDrawnSize
local IsWhole, Fraction, GetRect, GetVisibleSpan = client.IsWhole, client.Fraction, client.GetRect, client.GetVisibleSpan

local hooks = {}

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	client.Install()
	desktop.UnitPartialPower = function() return 0 end
	desktop.UnitStagger = function() return 0 end
end

-- The News window needs UI that the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
end

function hooks.afterEvents(ctx)
	local TRB, stubs = ctx.TRB, ctx.stubs
	local errors = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		if not ok then
			errors = errors + 1
		end
	end

	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	local Bar, Threshold = TRB.Functions.Bar, TRB.Functions.Threshold
	local settings = TRB.Functions.Class:GetActiveDisplaySettings()
	local barGroups = TRB.Frames.barGroups

	local layouts, redraws = 0, 0
	local innerLayout, innerRedraw = Bar.ApplyBarGroupsLayout, Threshold.RedrawThresholdLines
	Bar.ApplyBarGroupsLayout = function(...)
		layouts = layouts + 1
		return innerLayout(...)
	end
	Threshold.RedrawThresholdLines = function(...)
		redraws = redraws + 1
		return innerRedraw(...)
	end
	---The colors of a frame's border and of its background, as text.
	---@param frame table
	---@return string border
	---@return string background
	local function GetColors(frame)
		return table.concat({ frame:GetBackdropBorderColor() }, " "), table.concat({ frame:GetBackdropColor() }, " ")
	end
	---Gives a bar colors that aren't the client's own white.
	---@param node TRB.Classes.BarNode
	local function Paint(node)
		node:SetBorderColor("FF102030")
		node:SetBackgroundColorFromString("FF405060")
	end
	-- Some bars set their textures again on every pass, so only the borders that a new size rebuilds count.
	local rebuilt, recolored = 0, nil
	local BarNode = TRB.Classes.BarNode
	local innerSetDimensions = BarNode.SetDimensions
	BarNode.SetDimensions = function(node, ...)
		local before, border, background = rawget(node.frame, "__backdrops"), GetColors(node.frame)
		innerSetDimensions(node, ...)
		if rawget(node.frame, "__backdrops") ~= before then
			rebuilt = rebuilt + 1
			local newBorder, newBackground = GetColors(node.frame)
			if newBorder ~= border or newBackground ~= background then
				recolored = ("%s has %s around %s for %s around %s"):format(node.name, newBorder, newBackground, border, background)
			end
		end
	end
	---Gives the client a new screen or scale and fires the events it sends for one.
	---@param screenHeight number
	---@param scale number
	---@return integer layouts
	---@return integer redraws
	local function SetScale(screenHeight, scale)
		layouts, redraws, rebuilt = 0, 0, 0
		world.screenHeight, world.scale = screenHeight, scale
		stubs.fireEvents("UI_SCALE_CHANGED,DISPLAY_SIZE_CHANGED", ctx.addonName)
		return layouts, redraws
	end

	---A divider of the options window that isn't whole pixels, that has an edge exactly between two of them, or that doesn't
	---touch a panel beside it.
	---@return string?
	local function FindUnevenWindow()
		local uneven, dividers, panels = nil, {}, {}
		for _, frame in ipairs(desktop.__harness.frames) do
			if frame:GetParent() == desktop.TRB_OptionsFrame then
				local left, bottom, width, height = GetRect(frame)
				if rawget(frame, "__type") == "Texture" then
					dividers[#dividers + 1] = { left = left, right = left + width, top = bottom + height }
					uneven = not IsWhole(math.min(width, height)) and "a divider of " .. math.min(width, height) or uneven
					for _, edge in ipairs({ left, bottom, left + width, bottom + height }) do
						local low, high = Pixels(edge)
						uneven = low ~= high and "a divider's edge between pixels " .. low .. " and " .. high or uneven
					end
				elseif height > 100 then
					panels[#panels + 1] = { left = left, right = left + width, bottom = bottom }
				end
			end
		end
		if #dividers ~= 3 or #panels ~= 2 then
			return #dividers .. " dividers and " .. #panels .. " panels"
		end
		-- In the order they are made: below the title, beside the sidebar, and above the footer; then the sidebar and the content.
		local _, beside, above = unpack(dividers)
		local sidebar, content = unpack(panels)
		for i, gap in ipairs({ sidebar.bottom - above.top, content.bottom - above.top, beside.left - sidebar.right, content.left - beside.right }) do
			uneven = math.abs(gap) > 1e-6 and "gap " .. i .. " between a panel and its divider is " .. gap or uneven
		end
		return uneven
	end
	local unevenWindow = FindUnevenWindow()
	check("The options window's dividers are whole pixels, and its panels touch them", unevenWindow == nil, unevenWindow)

	-- By default the bars only stand above or below each other, so move each one 3 units to the side too.
	local layoutSettings = Bar:ResolveFormIndependentBarSettings(settings)
	for key, root in pairs(barGroups.barKeyToRoot) do
		local anchor = key ~= root and Bar:GetBarAnchor(layoutSettings, key) or nil
		if anchor ~= nil then
			anchor.xOffset = 3
		end
	end
	Bar:ApplyBarGroupsLayout(settings, barGroups)

	-- Rounding, by configured size. 1.2 pixels per unit here.
	SetScale(1440, 0.64)
	local expected = { [0] = 0, [0.3] = 1, [1] = 1, [2] = 2, [3] = 4, [4] = 5, ["1"] = 1, ["2"] = 2, [-0.3] = -1, [-1] = -1, [-2] = -2, [-3] = -4 }
	local wrong = nil
	for size, pixels in pairs(expected) do
		local units = Bar:RoundToPixels(size)
		if math.abs(units * 1.2 - pixels) > 1e-9 then
			wrong = tostring(size) .. " is " .. units * 1.2 .. " pixels"
		end
	end
	check("A size or an offset rounds to the nearest whole pixels, and any but 0 to at least one", wrong == nil, wrong)
	check("No size is 0", Bar:RoundToPixels(nil) == 0)
	check("A rounded size rounds to itself", Bar:RoundToPixels(Bar:RoundToPixels(1)) == Bar:RoundToPixels(1) and Bar:RoundToPixels(Bar:RoundToPixels(3)) == Bar:RoundToPixels(3))
	check("Nodes that share a border overlap by it as drawn", math.abs(Bar:GetDrawnSpacing(Bar:GetEffectiveSpacing({ collapseBorderWidth = true, border = 2, spacing = 5 }), 60, 20) + 2 / 1.2) < 1e-9)
	local reservation = Bar:GetBarIconReservation({ border = 2, icon = { enabled = true, collapseBorderWidth = true, spacing = 5 } }, 20)
	check("and so do a bar and its icon", reservation ~= nil and math.abs(reservation.spacing + 2 / 1.2) < 1e-9)
	check("Other nodes are whole pixels apart", math.abs(Bar:GetDrawnSpacing(Bar:GetEffectiveSpacing({ collapseBorderWidth = false, border = 2, spacing = 3 }), 60, 20) - 4 / 1.2) < 1e-9)

	-- Every bar the specialization has, as the layout pass placed it.
	---@param visit fun(node: TRB.Classes.BarNode, key: string, index: integer, group: TRB.Classes.BarGroup)
	local function ForEachNode(visit)
		for key, group in pairs(barGroups) do
			if type(group) == "table" and group.nodes ~= nil then
				for i = 1, group.nodeCount do
					visit(group.nodes[i], key, i, group)
				end
			end
		end
	end
	---The frame a node starts with: its icon, when that is on its left.
	---@param node TRB.Classes.BarNode
	---@return table
	local function GetFirstFrame(node)
		local icon = node.icon --[[@as table?]]
		local anchor = icon ~= nil and icon:IsShown() and (rawget(icon, "__points") or {})[1] or nil
		return anchor ~= nil and anchor.point == "RIGHT" and icon or node.frame
	end
	---A border that isn't the same whole pixels on all four sides, or that two frames sharing it draw apart.
	---@return string? uneven
	---@return integer count # The borders checked
	local function FindUnevenBorder()
		local uneven, count = nil, 0
		---@param frame table
		---@param border number
		---@param label string
		local function CheckSides(frame, border, label)
			local left, bottom, width, height = GetRect(frame)
			if left == nil then
				return
			end
			count = count + 1
			local pixels = math.floor(border * PixelsPerUnit() + 0.5)
			local sides = {
				GetDrawnSize(left, left + border) or "either",
				GetDrawnSize(left + width - border, left + width) or "either",
				GetDrawnSize(bottom, bottom + border) or "either",
				GetDrawnSize(bottom + height - border, bottom + height) or "either",
			}
			for _, side in ipairs(sides) do
				if side ~= pixels then
					uneven = label .. " is " .. table.concat(sides, ", ") .. " of " .. pixels
				end
			end
		end
		---Two frames beside or below each other share all of a border as it is drawn, or stand whole pixels apart.
		---@param first table
		---@param second table
		---@param border number
		---@param label string
		---@param isBelow boolean? # Whether the second one is below the first
		local function CheckShared(first, second, border, label, isBelow)
			local left, bottom, width = GetRect(first)
			local nextLeft, nextBottom, _, nextHeight = GetRect(second)
			if left == nil or nextLeft == nil then
				return
			end
			local overlap = isBelow and nextBottom + nextHeight - bottom or left + width - nextLeft
			count = count + 1
			if overlap > 1e-6 and math.abs(overlap - border) > 1e-6 then
				uneven = label .. " share " .. overlap .. " of " .. border
			elseif overlap <= 1e-6 and not IsWhole(overlap) then
				uneven = label .. " are " .. -overlap .. " apart"
			end
		end
		ForEachNode(function(node, key, i, group)
			local border, label = node.border, key .. " " .. i
			if border <= 0 then
				return
			end
			CheckSides(node.frame, border, label)
			local backdrop = rawget(node.frame, "__backdrop")
			if backdrop ~= nil and (backdrop.edgeSize ~= border or backdrop.edgeFile == nil or backdrop.insets.left ~= border) then
				uneven = label .. " draws an edge of " .. tostring(backdrop.edgeSize) .. " around an inset of " .. tostring(backdrop.insets.left) .. " for " .. border
			end
			local firstFrame = GetFirstFrame(node)
			if firstFrame ~= node.frame then
				CheckSides(firstFrame, rawget(firstFrame, "__backdrop").edgeSize, label .. "'s icon")
				CheckShared(firstFrame, node.frame, border, label .. "'s icon and bar")
			end
			if i < group.nodeCount and group.growthDirection == "leftRight" then
				CheckShared(node.frame, GetFirstFrame(group.nodes[i + 1]), border, label .. " and the next")
			elseif i < group.nodeCount and group.growthDirection == "topBottom" then
				CheckShared(node.frame, group.nodes[i + 1].frame, border, label .. " and the next", true)
			end
		end)
		return uneven, count
	end

	---A bar that others are placed by as if it had another size than it is drawn with, or whose box in Edit Mode has another
	---width, where Edit Mode doesn't place it.
	---@return string?
	local function FindMiscounted()
		local miscounted = nil
		for key in pairs(barGroups.barKeyToRoot) do
			local group, barSettings = barGroups[key], Bar:GetBarSettings(layoutSettings, key)
			if group ~= nil and barSettings ~= nil and group.layoutWidth ~= nil and not barSettings.insideAnchorBorder then
				local _, width = Bar:ResolveBarWidth(layoutSettings, key)
				local _, height = Bar:ResolveBarHeight(layoutSettings, key)
				if math.abs(width - group.layoutWidth) > 1e-6 or math.abs(height - group.layoutHeight) > 1e-6 then
					miscounted = ("%s is %g by %g but counts as %g by %g"):format(key, group.layoutWidth, group.layoutHeight, width, height)
				end
				local box = key == barGroups.barKeyToRoot[key] and not TRB.Functions.EditMode:IsLayoutEnabled(nil, key) and TRB.Functions.EditMode:GetWrapperFrame(key) or nil
				if box ~= nil and math.abs(box:GetWidth() - group.layoutWidth) > 1e-6 then
					miscounted = ("%s is %g wide in a box of %g"):format(key, group.layoutWidth, box:GetWidth())
				end
			end
		end
		return miscounted
	end
	---A bar, a segment, or an icon beside one that isn't whole pixels wide and high, or a row that isn't whole pixels long.
	---@return string? uneven
	---@return integer count # The bars and segments checked
	local function FindUnevenSize()
		local uneven, count = nil, 0
		---@param size number
		---@param label string
		local function CheckWhole(size, label)
			if not IsWhole(size) then
				uneven = ("%s is %g pixels"):format(label, size * PixelsPerUnit())
			end
		end
		ForEachNode(function(node, key, i, group)
			local isUpright = group.growthDirection == "topBottom" or group.growthDirection == "bottomTop"
			-- Segments that share the length of their row divide it evenly, which doesn't always leave them whole pixels.
			local isLengthMatched = group.fullWidth
			if isUpright then
				isLengthMatched = Bar:GetMatchHeight(Bar:GetBarSettings(layoutSettings, key))
			end
			local isShared = group.nodeCount > 1 and (isLengthMatched or key == "totems")
			count = count + 1
			if not (isShared and not isUpright) then
				CheckWhole(node.width, key .. " " .. i .. "'s width")
			end
			if not (isShared and isUpright) then
				CheckWhole(node.height, key .. " " .. i .. "'s height")
			end
			if node.icon ~= nil and node.icon:IsShown() then
				-- Above, below, or beside an upright row, it is as long as a segment that is no longer than the row is thick.
				local point = rawget(node.icon, "__points")[1].point
				local isLongWay = isShared and isUpright == (point == "LEFT" or point == "RIGHT")
				local size, length = node.icon:GetWidth(), node.icon:GetHeight()
				if point == "TOP" or point == "BOTTOM" then
					size, length = length, size
				end
				CheckWhole(size, key .. " " .. i .. "'s icon")
				if not isLongWay then
					CheckWhole(length, key .. " " .. i .. "'s icon's other side")
				elseif math.abs(length - (isUpright and node.height or math.min(node.width, node.height))) > 1e-6 then
					uneven = ("%s %d's icon is %g long beside %g by %g"):format(key, i, length, node.width, node.height)
				end
			end
			if i == 1 and group.layoutWidth ~= nil then
				CheckWhole(group.layoutWidth, key .. "'s row's width")
				CheckWhole(group.layoutHeight, key .. "'s row's height")
			end
		end)
		return uneven, count
	end
	local setSizes = {}
	---A bar whose set size, which the options go by, changes with the scale.
	---@return string?
	local function FindChangedSize()
		local changed = nil
		for key in pairs(barGroups.barKeyToRoot) do
			local setSize = (Bar:ResolveBarWidth(layoutSettings, key)) .. " by " .. (Bar:ResolveBarHeight(layoutSettings, key))
			setSizes[key] = setSizes[key] or setSize
			if setSizes[key] ~= setSize then
				changed = ("%s is set to %s but counts as set to %s"):format(key, setSizes[key], setSize)
			end
		end
		return changed
	end

	---A bar that isn't its offset away from the bar it is anchored to: in whole pixels from edge to edge, and exactly from or
	---to a middle.
	---@return string? uneven
	---@return integer count # The bars checked
	local function FindUnevenGap()
		local uneven, count = nil, 0
		for key, root in pairs(barGroups.barKeyToRoot) do
			local group, anchor = barGroups[key], Bar:GetBarAnchor(layoutSettings, key)
			local other = key ~= root and anchor ~= nil and barGroups[anchor.barKey] or nil
			if group ~= nil and anchor ~= nil and other ~= nil and (rawget(group.containerFrame, "__points") or {})[1] ~= nil then
				local left, bottom, width, height = GetRect(group.containerFrame)
				local otherLeft, otherBottom, otherWidth, otherHeight = GetRect(other:GetAnchorFrame())
				local x, y = Fraction(anchor.attachPoint)
				local otherX, otherY = Fraction(anchor.anchorPoint)
				local barSettings = Bar:GetBarSettings(layoutSettings, key)
				local inset = barSettings.insideAnchorBorder and other:GetNode(1).border or 0
				count = count + 1
				for _, gap in ipairs({
					{ drawn = left + x * width - otherLeft - otherX * otherWidth, offset = anchor.xOffset or 0, from = x, to = otherX },
					{ drawn = bottom + y * height - otherBottom - otherY * otherHeight, offset = anchor.yOffset or 0, from = y, to = otherY },
				}) do
					local isTyped = gap.from == 0.5 or gap.to == 0.5 or gap.from == gap.to and math.abs(gap.offset) >= 10
					local due = isTyped and gap.offset or Bar:RoundToPixels(gap.offset)
					-- One kept inside the other's border is that much farther in.
					due = due + inset * (1 - 2 * gap.to)
					if math.abs(gap.drawn - due) > 1e-6 then
						uneven = ("%s is %g from %s instead of %g"):format(key, gap.drawn, anchor.barKey, due)
					end
				end
			end
		end
		return uneven, count
	end

	local opposites = { TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT" }
	local bystander = 0
	---Hangs a thin bar where no stack goes by it: in turn on the stack's own side but never shown, across from it, and inside
	---the bar that it hangs on, at the stack's side or the other one.
	---@param anchorKey string
	---@param side string # Of the stack
	local function PlaceBystander(anchorKey, side)
		local barSettings, anchor = Bar:GetBarSettings(layoutSettings, "focusCastbar"), Bar:GetBarAnchor(layoutSettings, "focusCastbar")
		local visibility = layoutSettings.displayBar.focusCastbar
		bystander = bystander % 4 + 1
		barSettings.width, barSettings.height = 2, 2
		anchor.barKey, anchor.matchWidth, anchor.matchHeight, anchor.xOffset, anchor.yOffset = anchorKey, false, false, 0, 0
		anchor.anchorPoint = (bystander == 2 or bystander == 4) and opposites[side] or side
		anchor.attachPoint = (bystander == 1 or bystander == 4) and opposites[side] or side
		visibility.neverShow, visibility.alwaysShow = bystander == 1, bystander ~= 1
	end
	---Stacks bars on one side of another, each by an offset of its own that clears the bars before it.
	---@param anchorKey string
	---@param bars { [1]: string, [2]: number, [3]: number?, [4]: boolean? }[] # Each one's key, its size away from the other bar, that of one segment, and whether it is as wide as that bar
	---@param side string # "TOP", "BOTTOM", "LEFT", or "RIGHT" of the other bar
	---@param gaps number[] # Between each one and the bar before it; negative to overlap
	local function StackBars(anchorKey, bars, side, gaps)
		local isVertical = side == "TOP" or side == "BOTTOM"
		local away = (side == "TOP" or side == "RIGHT") and 1 or -1
		local offset = 0
		for i, bar in ipairs(bars) do
			local key, size = bar[1], bar[3] or bar[2]
			local barSettings, anchor = Bar:GetBarSettings(layoutSettings, key), Bar:GetBarAnchor(layoutSettings, key)
			offset = offset + gaps[i]
			barSettings.width, barSettings.height, barSettings.border = isVertical and 200 or size, isVertical and size or 40, 2
			anchor.barKey, anchor.anchorPoint, anchor.attachPoint = anchorKey, side, opposites[side]
			anchor.matchWidth, anchor.matchHeight = bar[4] or false, false
			anchor.xOffset, anchor.yOffset = isVertical and 0 or away * offset, isVertical and away * offset or 0
			offset = offset + bar[2]
		end
		Bar:ApplyBarGroupsLayout(settings, barGroups)
		for _, bar in ipairs(bars) do
			-- One that a form or a missing talent hides is collapsed to nothing.
			local group = barGroups[bar[1]]
			group.containerFrame:SetSize(group.layoutWidth, group.layoutHeight)
		end
	end
	---How far apart two bars are drawn when the second is set to start a gap past the end of the first: whole pixels unless it
	---is long, and for a gap of -2, the border that they share, which is the thinner one of theirs.
	---@param gap number
	---@param firstKey string
	---@param secondKey string
	---@return number
	local function GetDueGap(gap, firstKey, secondKey)
		if gap == -2 then
			return -math.min(barGroups[firstKey]:GetNode(1).border, barGroups[secondKey]:GetNode(1).border)
		end
		return gap >= 10 and gap or Bar:RoundToPixels(gap)
	end
	---A bar of a stack that isn't drawn its own gap from the one before it.
	---@param anchorKey string
	---@param bars { [1]: string, [2]: number, [3]: number?, [4]: boolean? }[]
	---@param sides string[]
	---@param gapSets number[][]
	---@return string?
	local function FindUnevenStack(anchorKey, bars, sides, gapSets)
		local uneven = nil
		for _, side in ipairs(sides) do
			local isVertical, isAfter = side == "TOP" or side == "BOTTOM", side == "TOP" or side == "RIGHT"
			---@param key string
			---@return number near # The bar's edges by their distance, the one toward the bar it hangs on first
			---@return number far
			local function GetEdges(key)
				local left, bottom, width, height = GetRect(barGroups[key]:GetAnchorFrame())
				local low = isVertical and bottom or left --[[@as number]]
				local high = low + (isVertical and height or width)
				if isAfter then
					return low, high
				end
				return -high, -low
			end
			for _, gaps in ipairs(gapSets) do
				PlaceBystander(anchorKey, side)
				StackBars(anchorKey, bars, side, gaps)
				local _, edge = GetEdges(anchorKey)
				for i, bar in ipairs(bars) do
					local near, far = GetEdges(bar[1])
					local due = GetDueGap(gaps[i], i == 1 and anchorKey or bars[i - 1][1], bar[1])
					if math.abs(near - edge - due) > 1e-6 then
						uneven = ("%s, number %d at the %s of %s, is %g from the one before instead of %g"):format(bar[1], i, side, anchorKey, near - edge, due)
					end
					edge = far
				end
			end
		end
		return uneven
	end
	-- On the target's cast bar, as no specialization has anything else there.
	local allSides = { "TOP", "BOTTOM", "LEFT", "RIGHT" }
	-- The sum of the first two is a hair off in binary.
	local stackedBars = { { "health", 18.3 }, { "castbar", 13.1 }, { "gcd", 24.5 } }
	-- Touching, sharing a border, apart, a mix of these, and the first one past something that isn't a bar.
	local stackGaps = { { 0, 0, 0 }, { -2, -2, -2 }, { 3, 3, 3 }, { 2, -2, 1 }, { 12, 9, -1 } }
	---Puts the icon of a bar on one of its sides. In place, as several specializations can share the settings of an icon.
	---@param key string
	---@param side string
	---@param gap number # Negative to share the bar's border
	---@param isOff boolean?
	---@return fun() restore
	local function SetIcon(key, side, gap, isOff)
		local icon = Bar:GetBarSettings(layoutSettings, key).icon
		local own = desktop.CopyTable(icon)
		icon.enabled, icon.side, icon.spacing, icon.collapseBorderWidth = not isOff, side, math.max(gap, 0), gap < 0
		return function()
			for field, value in pairs(own) do
				icon[field] = value
			end
		end
	end
	---Lays a row out again on its own, as when its number of segments changes. By settings that have the bar that it hangs on
	---at another size, as another specialization's can.
	---@param key string
	---@return string? # A segment that the layout pass had placed elsewhere
	local function FindMovedSegment(key)
		local group, moved, before = barGroups[key], nil, {}
		local other = Bar:GetBarSettings(layoutSettings, Bar:GetBarAnchor(layoutSettings, key).barKey) or {}
		local otherWidth, otherHeight, icon = other.width or 0, other.height or 0, other.icon or {}
		-- A row that a form or a missing talent hides is collapsed to nothing.
		group.containerFrame:SetSize(group.layoutWidth, group.layoutHeight)
		for i = 1, group.nodeCount do
			before[i] = table.concat({ GetRect(group.nodes[i].frame) }, ", ")
		end
		other.width, other.height, icon.enabled = otherWidth + 7, otherHeight + 7, not icon.enabled
		Bar:ApplyMultiNodeBarGroupLayout(layoutSettings, barGroups, key, group, Bar:GetBarSettings(layoutSettings, key))
		other.width, other.height, icon.enabled = otherWidth, otherHeight, not icon.enabled
		for i = 1, group.nodeCount do
			local after = table.concat({ GetRect(group.nodes[i].frame) }, ", ")
			moved = after ~= before[i] and ("segment %d moves from %s to %s when its row is laid out again"):format(i, before[i], after) or moved
		end
		return moved
	end
	---How long the row of segments is drawn, and how long other bars take it for.
	---@param isVertical boolean
	---@return number drawn
	---@return number counted
	local function GetRowLengths(isVertical)
		local row = barGroups.secondary
		local firstLeft, firstBottom, _, firstHeight = GetRect(row.nodes[1].frame)
		local lastLeft, lastBottom, lastWidth = GetRect(row.nodes[row.nodeCount].frame)
		if isVertical then
			return firstBottom + firstHeight - lastBottom, (select(2, Bar:ResolveBarHeight(layoutSettings, "secondary")))
		end
		return lastLeft + lastWidth - firstLeft, (select(2, Bar:ResolveBarWidth(layoutSettings, "secondary")))
	end
	---A row whose segments aren't all the whole pixels nearest to their size, or aren't their own spacing apart with their own
	---border, or a bar stacked after it that doesn't go by its end.
	---@param key string
	---@return string?
	local function FindUnevenRow(key)
		local group, row = barGroups[key], Bar:GetBarSettings(layoutSettings, key)
		if type(group) ~= "table" or group.nodes == nil or row == nil or group.nodeCount < 2 or TRB.Classes.BarTypeRegistry:IsTotemBar(key) then
			return nil
		end
		local own, visibility = desktop.CopyTable(row), layoutSettings.displayBar[Bar:GetVisibilityKey(key)]
		local ownNever, ownAlways, uneven = visibility.neverShow, visibility.alwaysShow, nil
		visibility.neverShow, visibility.alwaysShow = false, true
		for _, direction in ipairs({ "topBottom", "leftRight" }) do
			local isVertical = direction == "topBottom"
			-- Sharing their border, overlapping by more or less, and apart.
			for _, spacing in ipairs({ -2, -5, -1, 2, 3 }) do
				row.growthDirection, row.collapseBorderWidth, row.spacing = direction, spacing == -2, spacing
				local length = group.nodeCount * 20 + (group.nodeCount - 1) * spacing
				uneven = FindUnevenStack("targetCastbar", { { key, length, 20 }, stackedBars[2] }, isVertical and { "TOP", "BOTTOM" } or { "LEFT", "RIGHT" }, { { 0, -2 }, { -2, 0 }, { 3, 2 } }) or uneven
				uneven = FindMovedSegment(key) or uneven
				local edge, due = nil, spacing == -2 and -group.nodes[1].border or Bar:RoundToPixels(spacing)
				local drawnLength = group.nodeCount * Bar:RoundToPixels(20) + (group.nodeCount - 1) * due
				for i = 1, group.nodeCount do
					local left, bottom, width, height = GetRect(group.nodes[i].frame)
					local near, far = isVertical and -bottom - height or left, isVertical and -bottom or left + width
					if edge ~= nil and math.abs(near - edge - due) > 1e-6 then
						uneven = ("segment %d is %g from the one before instead of %g"):format(i, near - edge, due)
					end
					if math.abs(far - near - Bar:RoundToPixels(20)) > 1e-6 then
						uneven = ("segment %d is %g long instead of %g"):format(i, far - near, Bar:RoundToPixels(20))
					end
					if group.nodes[i].border ~= Bar:RoundToPixels(2) then
						uneven = ("segment %d has a border of %g"):format(i, group.nodes[i].border)
					end
					edge = far
				end
				local left, bottom, width, height = GetRect(group.containerFrame)
				local drawn, container = edge - (isVertical and -bottom - height or left), isVertical and height or width
				if math.abs(drawn - drawnLength) > 1e-6 or math.abs(container - drawnLength) > 1e-6 then
					uneven = ("a row of %d, %g apart, is %g long in a container of %g instead of %g"):format(group.nodeCount, spacing, drawn, container, drawnLength)
				end
				-- One that is as long as the bar that it hangs on, and one that is only as wide as it, across its own length. That
				-- bar is as high as itself and its icon.
				local anchor, target = Bar:GetBarAnchor(layoutSettings, key), Bar:GetBarSettings(layoutSettings, "targetCastbar")
				local ownWidth, ownHeight, restoreIcon = target.width, target.height, SetIcon("targetCastbar", "top", 3)
				target.width, target.height = 199, 199
				StackBars("targetCastbar", { { key, length, 20 } }, isVertical and "RIGHT" or "BOTTOM", { 0 })
				row.width, row.height = isVertical and 40 or 20, isVertical and 20 or 40
				for _, isAcross in ipairs({ false, true }) do
					anchor.matchWidth, anchor.matchHeight = isVertical == isAcross, isVertical ~= isAcross
					Bar:ApplyBarGroupsLayout(settings, barGroups)
					uneven = FindMovedSegment(key) or uneven
					local firstLeft, firstBottom, firstWidth, firstHeight = GetRect(group.nodes[1].frame)
					local lastLeft, lastBottom, lastWidth = GetRect(group.nodes[group.nodeCount].frame)
					drawn = isVertical and firstBottom + firstHeight - lastBottom or lastLeft + lastWidth - firstLeft
					local across = isVertical and firstWidth or firstHeight
					local dueLength, dueAcross = Bar:RoundToPixels(199), Bar:RoundToPixels(40)
					if anchor.matchHeight then
						dueLength = 2 * dueLength + Bar:RoundToPixels(3)
					end
					if isAcross then
						dueLength, dueAcross = drawnLength, dueLength
					end
					if math.abs(drawn - dueLength) > 1e-6 or math.abs(across - dueAcross) > 1e-6 then
						uneven = ("a row of %d, %g apart, is %g by %g on a bar of 199 instead of %g by %g"):format(group.nodeCount, spacing, drawn, across, dueLength, dueAcross)
					end
				end
				target.width, target.height = ownWidth, ownHeight
				restoreIcon()
			end
		end
		for field, value in pairs(own) do
			row[field] = value
		end
		visibility.neverShow, visibility.alwaysShow = ownNever, ownAlways
		return uneven and key .. ": " .. uneven
	end
	---A stack around a bar that is no more than a few units thicker than its borders: the one that it hangs on, or one in it.
	---@return string?
	local function FindUnevenThinStack()
		local uneven = nil
		local target = Bar:GetBarSettings(layoutSettings, "targetCastbar")
		local hasIcon = target.icon.enabled
		-- Its icon would take the whole width of a thin one.
		target.icon.enabled = false
		for size = 4, 7 do
			target.width, target.height = size, size
			uneven = FindUnevenStack("targetCastbar", { stackedBars[1], stackedBars[2] }, allSides, { { -2, -2 } }) or uneven
			target.width, target.height = 200, 20
			uneven = FindUnevenStack("targetCastbar", { stackedBars[1], { "gcd", size }, stackedBars[2] }, allSides, { { -2, -2, -2 }, { 0, -2, 3 } }) or uneven
			if uneven ~= nil then
				uneven = uneven .. ", with one of " .. size
				break
			end
		end
		target.icon.enabled = hasIcon
		return uneven
	end
	---A stack past a bar with its icon above or below it. Or a bar that counts as another size than it is drawn with, where one
	---matches the height of that bar and its icon, which in turn matches another bar's or not.
	---@return string?
	local function FindUnevenIconStack()
		local uneven, anchor, iconAnchor = nil, Bar:GetBarAnchor(layoutSettings, "health") --[[@as table]], Bar:GetBarAnchor(layoutSettings, "castbar") --[[@as table]]
		for _, case in ipairs({ { "top", 3 }, { "bottom", 3 }, { "top", -2 }, { "top", 3, true } }) do
			local restoreIcon, length = SetIcon("castbar", case[1], case[2], case[3]), case[3] and 13.1 or 2 * 13.1 + case[2]
			uneven = FindUnevenStack("targetCastbar", { { "castbar", length, 13.1 }, stackedBars[1] }, { "TOP", "BOTTOM" }, { { 0, -2 }, { 3, 2 } }) or uneven
			-- The last one is barely higher than its borders, so it shares a thinner one with its icon.
			for _, height in ipairs({ true, 13.1, 4.4 }) do
				anchor.barKey, anchor.matchHeight, iconAnchor.matchHeight = "castbar", true, height == true
				Bar:GetBarSettings(layoutSettings, "castbar").height = height == true and 13.1 or height
				Bar:ApplyBarGroupsLayout(settings, barGroups)
				uneven = FindMiscounted() or uneven
			end
			-- Out of the way of the stacks that follow.
			anchor.barKey, anchor.matchHeight = "screen", false
			restoreIcon()
		end
		-- One that its icon leaves no room.
		local restoreIcon, castbar = SetIcon("castbar", "left", 3), Bar:GetBarSettings(layoutSettings, "castbar")
		castbar.width, castbar.height = 20, 20
		Bar:ApplyBarGroupsLayout(settings, barGroups)
		uneven = FindUnevenSize() or uneven
		restoreIcon()
		return uneven
	end
	---Bars on one side of another that stand in two columns, one in the first and two in the second. Or, where the two columns
	---mostly cover each other, a stack.
	---@param firstKey string # The bar in the first column
	---@return string? # One that isn't its own gap from the bar before it
	local function FindUnevenColumn(firstKey)
		local uneven = nil
		local target = Bar:GetBarSettings(layoutSettings, "targetCastbar")
		-- Out of the way, where an earlier check left it in one of the columns.
		Bar:GetBarAnchor(layoutSettings, "health").barKey = "screen"
		for _, side in ipairs({ "BOTTOM", "RIGHT" }) do
			local isVertical = side == "BOTTOM"
			local low, high = isVertical and "LEFT" or "BOTTOM", isVertical and "RIGHT" or "TOP"
			target.width, target.height = isVertical and 200 or 20, isVertical and 20 or 200
			---@param key string
			---@param column string # "LEFT", "RIGHT", "TOP", "BOTTOM", or "" for the middle
			---@param shift number # Along the side
			---@param across number # How wide the column is
			---@param offset number # From the side
			---@param size number # Away from the side
			---@param border number?
			local function Place(key, column, shift, across, offset, size, border)
				local barSettings, anchor = Bar:GetBarSettings(layoutSettings, key), Bar:GetBarAnchor(layoutSettings, key)
				barSettings.width, barSettings.height, barSettings.border = isVertical and across or size, isVertical and size or across, border or 2
				anchor.barKey, anchor.matchWidth, anchor.matchHeight = "targetCastbar", false, false
				if isVertical then
					anchor.anchorPoint, anchor.attachPoint, anchor.xOffset, anchor.yOffset = side .. column, "TOP" .. column, shift, -offset
				else
					anchor.anchorPoint, anchor.attachPoint, anchor.xOffset, anchor.yOffset = column .. side, column .. "LEFT", offset, shift
				end
			end
			---@param key string
			---@param lastKey string # The one that it starts after
			---@param gap number
			local function CheckGap(key, lastKey, gap)
				local left, bottom, width, height = GetRect(barGroups[key].containerFrame)
				local lastLeft, lastBottom, lastWidth = GetRect(barGroups[lastKey].containerFrame)
				local drawn = isVertical and lastBottom - bottom - height or left - lastLeft - lastWidth
				local due = GetDueGap(gap, lastKey, key)
				if math.abs(drawn - due) > 1e-6 then
					uneven = ("%s at the %s, %g long, is %g from %s instead of %g"):format(key, side, isVertical and height or width, drawn, lastKey, due)
				end
			end
			for _, columns in ipairs({ { low, 0, high, 0, 100 }, { low, 0, high, 0, 120 }, { "", -60, "", 60, 100 } }) do
				for _, gap in ipairs({ -2, 1, 3 }) do
					-- It ends right where the last one starts.
					Place(firstKey, columns[1], columns[2], columns[5], 0, 20 + gap)
					Place("gcd", columns[3], columns[4], columns[5], 0, 20)
					Place("castbar", columns[3], columns[4], columns[5], 20 + gap, 24)
					Bar:ApplyBarGroupsLayout(settings, barGroups)
					CheckGap("castbar", "gcd", gap)
				end
			end
			for _, columns in ipairs({ { "", -20, 100, "", 20, 100 }, { "", -20, 20, "", 20, 160 }, { "", -20, 160, "", 20, 20 }, { low, 0, 160, high, 0, 160 } }) do
				Place(firstKey, columns[1], columns[2], columns[3], 0, 17)
				Place("gcd", columns[4], columns[5], columns[6], 15, 20)
				Place("castbar", high, 0, 10, 0, 16)
				Bar:ApplyBarGroupsLayout(settings, barGroups)
				CheckGap("gcd", firstKey, -2)
			end
			-- Two that end together or nearly so, each way around, as either one can be asked first.
			for _, keys in ipairs({ { firstKey, "castbar" }, { "castbar", firstKey } }) do
				-- The first one's size and border, the second one's size, and which one the last bar goes by, at which gap.
				for _, case in ipairs({ { 20, 2, 17, 2, 0 }, { 20, 2, 18, 1, 0 }, { 24, 4, 18, 1, -4 } }) do
					Place(keys[1], "", 0, 100, 0, case[1], case[2])
					Place(keys[2], "", 0, 100, 3, case[3])
					Place("gcd", "", 0, 100, 20, 20)
					Bar:ApplyBarGroupsLayout(settings, barGroups)
					CheckGap("gcd", keys[case[4]], case[5])
				end
			end
			-- One that shares the border of the bar that it hangs on, which isn't as wide as its own, past a strip in that bar.
			local ownBorder = target.border
			target.border = 4
			Place(firstKey, "", 0, 100, -8, 3)
			Place("castbar", high, 0, 10, 0, 16)
			Place("gcd", "", 0, 100, -4, 20)
			Bar:ApplyBarGroupsLayout(settings, barGroups)
			CheckGap("gcd", "targetCastbar", -4)
			target.border = ownBorder
		end
		return uneven
	end
	local totemsChecked = false
	---The same with the Totems bar, whose size is set for its whole row, a stack after one that grows downward, one that counts as
	---another size for what it matches, and a row of segments that matches its width or height.
	---@return string?
	local function FindUnevenTotems()
		local totems, visibility = Bar:GetBarSettings(layoutSettings, "totems"), layoutSettings.displayBar.totems
		if barGroups.totems == nil or totems == nil then
			return nil
		end
		local ownAnchor, ownDirection, hadIcon, wasShared, ownSpacing = totems.anchor, totems.growthDirection, totems.icon.enabled, totems.collapseBorderWidth, totems.spacing
		local ownWidth, ownHeight, ownBorder, ownNever, ownAlways = totems.width, totems.height, totems.border, visibility.neverShow, visibility.alwaysShow
		totems.anchor, totems.icon.enabled, visibility.neverShow, visibility.alwaysShow = desktop.CopyTable(ownAnchor), false, false, true
		totems.growthDirection = "leftRight"
		totemsChecked = true
		-- A Druid's needs a talent.
		local innerIsTalentGatedHidden, innerHideResourceBar = Bar.IsBarTalentGatedHidden, Bar.HideResourceBar
		Bar.IsBarTalentGatedHidden, Bar.HideResourceBar = function() return false end, function() end
		local uneven = FindUnevenColumn("totems")
		totems.growthDirection = "topBottom"
		uneven = uneven or FindUnevenStack("targetCastbar", { { "totems", 120 }, stackedBars[2] }, { "TOP", "BOTTOM" }, { { 0, -2 }, { 3, 2 } })
		-- One that matches only a width has its set height for each of its slots.
		local slots = TRB.Functions.Totems:GetSlotCount()
		totems.spacing, totems.collapseBorderWidth = 3, false
		uneven = uneven or FindUnevenStack("targetCastbar", { { "totems", slots * 15 + (slots - 1) * 3, 15, true }, stackedBars[2] }, { "TOP", "BOTTOM" }, { { 0, -2 }, { 3, 2 } })
		local restoreIcon, target = SetIcon("totems", "top", 3), Bar:GetBarSettings(layoutSettings, "targetCastbar")
		target.width, target.height = 200, 20
		-- The last one is barely wider than its borders, and the bar that it matches isn't.
		for _, case in ipairs({ { "leftRight", 3, 250 }, { "topBottom", 3, 250 }, { "topBottom", -2, 250 }, { "topBottom", -2, 4.4 } }) do
			totems.growthDirection, totems.spacing, totems.collapseBorderWidth, totems.width, totems.height = case[1], case[2], case[2] < 0, case[3], 17
			for i = 0, 7 do
				local anchor = totems.anchor --[[@as TRB.Classes.Settings.BarAnchor]]
				anchor.barKey, anchor.matchWidth, anchor.matchHeight = i < 4 and "targetCastbar" or "screen", i % 2 == 1, i % 4 >= 2
				Bar:ApplyBarGroupsLayout(settings, barGroups)
				uneven = uneven or FindMiscounted() or FindUnevenSize()
			end
		end
		totems.growthDirection, totems.spacing, totems.collapseBorderWidth = "leftRight", 3, false
		totems.anchor.barKey, totems.anchor.matchWidth, totems.anchor.matchHeight = "targetCastbar", false, false
		for key, row in pairs(barGroups) do
			local anchor = type(row) == "table" and row.nodes ~= nil and row.nodeCount > 1 and key ~= "totems" and Bar:GetBarAnchor(layoutSettings, key) or nil
			if anchor ~= nil then
				local own = { anchor.barKey, anchor.matchWidth, anchor.matchHeight }
				for _, hasIcons in ipairs({ false, true }) do
					-- Its icons are only as large as its slots, where those are narrower than they are high.
					totems.width, totems.height, totems.icon.enabled = hasIcons and 100 or 250, hasIcons and 30 or 17, hasIcons
					anchor.barKey, anchor.matchWidth, anchor.matchHeight = "totems", not hasIcons, hasIcons
					Bar:ApplyBarGroupsLayout(settings, barGroups)
					uneven = uneven or not hasIcons and FindMiscounted() or FindMovedSegment(key) or FindUnevenSize()
				end
				anchor.barKey, anchor.matchWidth, anchor.matchHeight = unpack(own, 1, 3)
			end
		end
		restoreIcon()
		Bar.IsBarTalentGatedHidden, Bar.HideResourceBar = innerIsTalentGatedHidden, innerHideResourceBar
		totems.anchor, totems.growthDirection, totems.icon.enabled, totems.collapseBorderWidth, totems.spacing = ownAnchor, ownDirection, hadIcon, wasShared, ownSpacing
		totems.width, totems.height, totems.border, visibility.neverShow, visibility.alwaysShow = ownWidth, ownHeight, ownBorder, ownNever, ownAlways
		return uneven
	end
	local ownPlaces = {}
	for _, key in ipairs({ "targetCastbar", "health", "castbar", "gcd", "focusCastbar" }) do
		local barSettings, visibility = Bar:GetBarSettings(layoutSettings, key), layoutSettings.displayBar[key]
		ownPlaces[key] = { width = barSettings.width, height = barSettings.height, border = barSettings.border, anchor = desktop.CopyTable(Bar:GetBarAnchor(layoutSettings, key)) }
		if key ~= "targetCastbar" then
			visibility.neverShow, visibility.alwaysShow = key == "focusCastbar", key ~= "focusCastbar"
		end
	end
	---Puts the stacked bars back where the specialization has them.
	local function Unstack()
		for key, own in pairs(ownPlaces) do
			local barSettings, anchor = Bar:GetBarSettings(layoutSettings, key), Bar:GetBarAnchor(layoutSettings, key)
			barSettings.width, barSettings.height, barSettings.border = own.width, own.height, own.border
			for field, value in pairs(own.anchor) do
				anchor[field] = value
			end
		end
		layoutSettings.displayBar.focusCastbar.neverShow, layoutSettings.displayBar.focusCastbar.alwaysShow = true, false
		Bar:ApplyBarGroupsLayout(settings, barGroups)
	end

	---A threshold line of the specialization's own, or its icon's border or distance, that isn't whole pixels, or a line that
	---doesn't reach its icon. A line without an icon that nothing has placed yet isn't drawn.
	---@return string? uneven
	---@return integer count # The lines and icon borders checked
	local function FindUnevenLine()
		local uneven, count = nil, 0
		---@param size number
		---@param label string
		local function CheckWhole(size, label)
			count = count + 1
			if not IsWhole(size) then
				uneven = label .. " is " .. size * PixelsPerUnit() .. " pixels"
			end
		end
		ForEachNode(function(node, key)
			for i, line in ipairs(node:GetThresholds()) do
				if line.icon ~= nil or (line.trbShown and rawget(line, "__points") ~= nil) then
					CheckWhole(math.min(line:GetWidth(), line:GetHeight()), key .. " line " .. i)
				end
				local backdrop = line.icon ~= nil and rawget(line.icon, "__backdrop") or nil
				if backdrop ~= nil then
					CheckWhole(backdrop.edgeSize or 0, key .. " icon border " .. i)
				end
				local anchor = line.icon ~= nil and (rawget(line.icon, "__points") or {})[1] or nil
				if anchor ~= nil then
					CheckWhole(anchor.x, key .. " icon " .. i .. " to the side")
					CheckWhole(anchor.y, key .. " icon " .. i .. " up")
					CheckWhole(line.icon:GetWidth(), key .. " icon " .. i .. "'s width")
					CheckWhole(line.icon:GetHeight(), key .. " icon " .. i .. "'s height")
				end
				if anchor ~= nil and (line.texture.trbExtendLow or 0) > 0 then
					local _, lineEnd = GetRect(line.texture)
					local _, iconBottom, _, iconHeight = GetRect(line.icon)
					local gap = lineEnd - iconBottom - iconHeight
					uneven = math.abs(gap) > 1e-6 and ("%s line %d ends %g from its icon"):format(key, i, gap) or uneven
				end
			end
		end)
		return uneven, count
	end

	-- Custom lines and a specialization's built-in ones are placed by two functions, so there is one of each.
	local primary = barGroups.primary:GetNode(1)
	local host = CreateFrame("Frame", nil, primary.frame)
	host:SetPoint("BOTTOMLEFT", primary.frame, "BOTTOMLEFT", 0, 0)
	---@return table
	local function CreateLine()
		local line = CreateFrame("Frame", nil, host) --[[@as table]]
		line.texture = line:CreateTexture()
		return line
	end
	local customLine, builtInLine = CreateLine(), CreateLine()
	local builtInCache = { overlapBorder = false }
	local directions = { "leftRight", "rightLeft", "bottomTop", "topBottom" }
	---Draws a line on a bar of a length, short of a border of 2 units at both ends.
	---@param length number
	---@param direction trbFillDirection
	---@param value number
	---@param max number
	---@param thickness number|string
	---@param isBuiltIn boolean
	---@return number offset
	---@return table line
	local function DrawLine(length, direction, value, max, thickness, isBuiltIn)
		local isVertical = direction == "bottomTop" or direction == "topBottom"
		local line = isBuiltIn and builtInLine or customLine
		host:SetSize(isVertical and 20 or length, isVertical and length or 20)
		if isBuiltIn then
			builtInCache.lineThickness = thickness
			Threshold:RepositionThreshold(settings, "pixelSizes", line, true, host, value, max, nil, { fillDirection = direction, border = 2 }, nil, nil, builtInCache)
		else
			Threshold:RepositionThresholdCustomBar("pixelSizes", line, true, host, value, max, nil, 2, true, direction, thickness --[[@as number]], false)
		end
		local anchor = rawget(line, "__points")[1]
		return math.abs(isVertical and anchor.y or anchor.x), line
	end
	local halvesChecked = 0
	---Whether the fill ends inside the line for a value, whichever way the client rounds a halfway edge, and a line of a unit that
	---is below the maximum is on its bar.
	---@param length number
	---@param direction trbFillDirection
	---@param value number
	---@param max number
	---@param thickness number
	---@param isBuiltIn boolean
	---@return boolean? # nil when nothing is filled
	---@return string detail
	local function IsFillInLine(length, direction, value, max, thickness, isBuiltIn)
		local offset, line = DrawLine(length, direction, value, max, thickness, isBuiltIn)
		-- A status bar rounds its empty part to a whole UI unit, measured from the side it fills toward.
		local emptyLow, emptyHigh = Nearest(length - value * length / max)
		if length - emptyLow <= 0 then
			return nil, ""
		end
		halvesChecked = halvesChecked + (emptyLow ~= emptyHigh and thickness == 1 and 1 or 0)
		local isVertical = direction == "bottomTop" or direction == "topBottom"
		local detail = nil
		for i, empty in ipairs({ emptyLow, emptyHigh }) do
			-- What the line hangs on can go the same way as the fill.
			world.halvesUp = i == 2
			local hostLeft, hostBottom = GetRect(host)
			local lineLeft, lineBottom, lineWidth, lineHeight = GetRect(line)
			local start = isVertical and hostBottom or hostLeft --[[@as number]]
			local lineStart = isVertical and lineBottom or lineLeft --[[@as number]]
			local lineSize = isVertical and lineHeight or lineWidth
			local _, from = Pixels(lineStart)
			local to = Pixels(lineStart + lineSize)
			-- A bar of a fraction of a unit can end between two pixels by chance, and so can a line on it.
			local isEven = length % 1 ~= 0 or GetDrawnSize(lineStart, lineStart + lineSize) == math.floor(lineSize * PixelsPerUnit() + 0.5)
			local isReversed = direction == "rightLeft" or direction == "topBottom"
			local fillLow, fillHigh = Pixels(isReversed and start + empty or start + length - empty)
			local barFrom = Pixels(start)
			local _, barTo = Pixels(start + length)
			local isOnBar = thickness > 1 or value >= max or from >= barFrom and to <= barTo
			-- The bar is 20 across.
			local offMiddle = isVertical and lineLeft + lineWidth / 2 - hostLeft - 10 or lineBottom + lineHeight / 2 - hostBottom - 10
			isOnBar = isOnBar and math.abs(offMiddle) < 1e-6
			if empty < length and (fillLow < from or fillHigh > to) or not isEven or not isOnBar then
				detail = ("%s %s %g of %g on %g units, %g wide at %g: fill to %d, line %d to %d"):format(isBuiltIn and "built-in" or "custom", direction, value, max, length, thickness, offset, fillLow, from, to)
			end
		end
		world.halvesUp = false
		return detail == nil, detail or ""
	end

	---Whether a frame and the clips around it leave exactly the inside of a bar's border as drawn.
	---@param frames table[]
	---@param node TRB.Classes.BarNode
	---@return boolean
	---@return string sides
	local function CoversInside(frames, node)
		local left, bottom, right, top = -math.huge, -math.huge, math.huge, math.huge
		for _, frame in ipairs(frames) do
			local frameLeft, frameBottom, frameWidth, frameHeight = GetRect(frame)
			if frameLeft == nil then
				return false, "never placed"
			end
			left, bottom = math.max(left, frameLeft), math.max(bottom, frameBottom)
			right, top = math.min(right, frameLeft + frameWidth), math.min(top, frameBottom + frameHeight)
		end
		local nodeLeft, nodeBottom, nodeWidth, nodeHeight = GetRect(node.frame)
		local sides = { left - nodeLeft, bottom - nodeBottom, nodeLeft + nodeWidth - right, nodeBottom + nodeHeight - top }
		local isInside = true
		for _, side in ipairs(sides) do
			-- The probes that bound a range's color place it to half a thousandth of a unit.
			isInside = isInside and math.abs(side - node.border) <= 0.001
		end
		return isInside, table.concat(sides, ", ") .. " of " .. node.border
	end
	-- Bars of charges: how many, the length of each, the length of all when that is set, and the gap when they share no borders.
	local charges = {}
	for i, shape in ipairs({ { 2, 60 }, { 3, 60 }, { 3, 100, 300 }, { 6, 50, 300 }, { 3, 60, nil, 5 } }) do
		local group = TRB.Classes.BarGroup:New(primary.frame, "PixelSizesCharges" .. i, shape[1])
		group.containerFrame:SetPoint("BOTTOMLEFT", primary.frame, "BOTTOMLEFT", 0, 0)
		group:EnableChargeTracker()
		charges[i] = { group = group, length = shape[2], total = shape[3], gap = shape[4] }
	end
	---A charge whose refill, or the window that shows only that one, isn't the inside of its border while it refills, or whose
	---end cap isn't at the end of the refill or the whole pixels nearest to its 2 units.
	---@return string?
	local function FindMisplacedRefill()
		local misplaced = nil
		for _, charge in ipairs(charges) do
			local group = charge.group
			group.spacing = Bar:GetEffectiveSpacing({ collapseBorderWidth = charge.gap == nil, border = 2, spacing = charge.gap })
			group.fullWidth = charge.total ~= nil
			for _, direction in ipairs(directions) do
				local isReversed = direction == "rightLeft" or direction == "topBottom"
				group.growthDirection = direction
				group:SetAllNodeFillDirections(direction)
				group:ApplyLayout(charge.total or 0, charge.length, 20, 2)
				group:SetChargeRechargeEndCap({ enabled = true, width = 2, color = "FFFFFFFF" }, nil, nil)
				for count = 0, group.nodeCount - 1 do
					group:SetChargeTrackerValue(count)
					local tracker, node = group.chargeTracker --[[@as table]], group.nodes[count + 1]
					local isClipped, clip = CoversInside({ tracker.clip }, node)
					local isDrawn, refill = CoversInside({ tracker.fills[count + 1] }, node)
					tracker.fills[count + 1]:SetMinMaxValues(0, 1)
					tracker.fills[count + 1]:SetValue(0.6)
					local fillFrom, fillTo = GetVisibleSpan({ tracker.fills[count + 1]:GetStatusBarTexture() }, direction)
					local capFrom, capTo = GetVisibleSpan({ tracker.endCaps[count + 1] }, direction)
					local cap, past = (capTo - capFrom) * PixelsPerUnit(), isReversed and fillFrom - capFrom or capTo - fillTo
					-- The cap reaches half a unit past the refill, which closes the seam between them.
					if not isClipped or not isDrawn or math.abs(cap - math.floor(2 * PixelsPerUnit() + 0.5)) > 1e-6 or past < 0 or past > 0.5 + 1e-6 then
						misplaced = ("%d of %d, %s: window %s, refill %s, cap %g pixels, %g past the refill"):format(count + 1, group.nodeCount, direction, clip, refill, cap, past)
					end
				end
			end
		end
		return misplaced
	end
	-- A bar whose fill is drawn by the highest range its value reached, at 10 or 20, or by the color below them, as Arcane
	-- Salvo and Shatter draw theirs. Its end cap is drawn beside them.
	local ranged = BarNode:New(primary.frame, "PixelSizesRanged", 1)
	ranged.frame:SetPoint("BOTTOMLEFT", primary.frame, "BOTTOMLEFT", 0, 0)
	ranged:SetTextures("fill", "edge", "back")
	ranged.frame:SetMinMaxValues(0, 1)
	local rangeSlot = ranged:GetOrCreateOverlaySlot("PixelSizes")
	rangeSlot:CreateRangeOverlays(2)
	rangeSlot:SetRangeOverlayThreshold(1, 10)
	rangeSlot:SetRangeOverlayThreshold(2, 20)
	ranged:ApplyEndCap({ enabled = true, width = 2, color = "FFFFFFFF" }, nil)
	local capSlot = ranged:GetOrCreateOverlaySlot("endCap")
	stubs.fireEvents("TRB_DRAIN", ctx.addonName)
	---A range's color, or the one below them, that shows when it shouldn't, or doesn't cover what the bar has filled.
	---@param direction trbFillDirection
	---@param length number
	---@return string?
	local function FindMisplacedRange(direction, length)
		local isReversed = direction == "rightLeft" or direction == "topBottom"
		local border, misplaced = ranged.border, nil
		local start = GetVisibleSpan({ ranged.frame }, direction)
		for _, share in ipairs({ 1, 0.4, 0 }) do
			ranged.frame:SetValue(share)
			local fillFrom, fillTo = GetVisibleSpan({ ranged.frame:GetStatusBarTexture() }, direction)
			local from, to = math.max(fillFrom, start + border), math.min(fillTo, start + length - border)
			-- An empty bar has reached none.
			for reached = 0, share > 0 and 2 or 0 do
				rangeSlot:SetRangeOverlayValue(1, reached * 10 + 3)
				rangeSlot:SetRangeOverlayValue(2, reached * 10 + 3)
				for index = 0, 2 do
					local gate = rangeSlot.rangeOverlayFrames[index]
					local low, high = GetVisibleSpan({ rangeSlot.rangeBoundsClipFrame, rangeSlot.rangeClipFrame, rangeSlot.rangeShutterFrames[index], gate:GetStatusBarTexture() }, direction)
					-- The client draws nothing of an empty fill.
					local isDrawn = gate:GetValue() > rawget(gate, "__range")[1] and high - low > 1e-6
					local shouldDraw = index == reached and share > 0
					-- Without a border, the color below the ranges can miss half a unit at the bar's start, so that an empty bar stays clear.
					local slack = (border > 0 or index > 0) and 1e-6 or 0.5001
					local startSlack, endSlack = isReversed and 1e-6 or slack, isReversed and slack or 1e-6
					if isDrawn ~= shouldDraw or (shouldDraw and (math.abs(low - from) > startSlack or math.abs(high - to) > endSlack)) then
						misplaced = ("%s, %g long with a border of %g, %g filled, %d ranges reached, color %d: %s"):format(direction, length, border, share, reached, index, isDrawn and low - start .. " to " .. high - start or "not drawn")
					end
				end
			end
		end
		return misplaced
	end
	---An end cap that isn't the same whole pixels wherever the fill ends, that shows on an empty bar, that leaves some of the
	---fill past it, or that isn't as high as the space between the borders.
	---@param direction trbFillDirection
	---@param length number
	---@return string?
	local function FindUnevenCap(direction, length)
		local isReversed = direction == "rightLeft" or direction == "topBottom"
		local border, uneven = ranged.border, nil
		local start = GetVisibleSpan({ ranged.frame }, direction)
		local innerFrom, innerTo = start + border, start + length - border
		-- The first is the width it already has, which a new scale or size has to have drawn again on its own.
		for _, width in ipairs({ 2, 1, 3 }) do
			capSlot:SetEndCapWidth(width)
			local pixels = math.floor(width * PixelsPerUnit() + 0.5)
			for step = 0, 24 do
				ranged.frame:SetValue(step / 24)
				local drawnFrom, drawnTo, longest = math.huge, -math.huge, 0
				for _, frames in ipairs({ { capSlot.endCapFrame, capSlot.endCapClipFrame }, { capSlot.endCapPinnedFrame, capSlot.endCapPinnedClipFrame, capSlot.endCapClipFrame } }) do
					local low, high = GetVisibleSpan(frames, direction)
					local lowPixel, highPixel = Pixels(low), Pixels(high)
					longest = math.max(longest, high - low)
					if high > low and highPixel > lowPixel then
						drawnFrom, drawnTo = math.min(drawnFrom, lowPixel), math.max(drawnTo, highPixel)
					end
				end
				local fillFrom, fillTo = GetVisibleSpan({ ranged.frame:GetStatusBarTexture() }, direction)
				local filled = math.min(fillTo, innerTo) - math.max(fillFrom, innerFrom)
				local drawn = math.max(drawnTo - drawnFrom, 0)
				local isRight = true
				if step == 0 then
					-- However little there is of it, it covers a pixel at some places on the screen.
					isRight = longest < 1e-6
				-- Without a border, up to half a unit of a cap is hidden at the bar's start, so that an empty bar stays clear.
				elseif ((border > 0 or length % 1 == 0) and filled or filled - 0.5) * PixelsPerUnit() >= pixels then
					local past = isReversed and drawnFrom - Pixels(math.max(fillFrom, innerFrom)) or Pixels(math.min(fillTo, innerTo)) - drawnTo
					isRight = drawn == pixels and past <= 0
				else
					isRight = drawn <= pixels
				end
				uneven = not isRight and ("%s, %g long with a border of %g, %d of 24 filled: %d pixels of %d"):format(direction, length, border, step, drawn, pixels) or uneven
			end
			local across = (direction == "leftRight" or direction == "rightLeft") and "bottomTop" or "leftRight"
			local low, high = GetVisibleSpan({ ranged.frame }, across)
			for _, band in ipairs({ capSlot.endCapFrame, capSlot.endCapPinnedFrame }) do
				local from, to = GetVisibleSpan({ band }, across)
				uneven = (math.abs(from - low - border) > 1e-6 or math.abs(high - border - to) > 1e-6) and ("%s with a border of %g: %g high"):format(direction, border, to - from) or uneven
			end
		end
		capSlot:SetEndCapWidth(2)
		return uneven
	end

	---A line riding the fill's edge, as the newest Ironfur's does, that is more than its half-unit nudge over the end border.
	---@param direction trbFillDirection
	---@param length number
	---@return string?
	local function FindLineOverBorder(direction, length)
		local isReversed = direction == "rightLeft" or direction == "topBottom"
		local over = nil
		local start = GetVisibleSpan({ ranged.frame }, direction)
		for step = 0, 40 do
			-- From full to 4 units short of it, and never at a half unit, which the client rounds either way.
			local short = step == 0 and 0 or step / 10 + 0.03
			local share = 1 - short / length
			ranged.frame:SetValue(share)
			Threshold:AnchorThresholdToFillEdge(ranged, customLine, 0, 1, Threshold:GetFillEdgeOvershoot(ranged, share), 2, true)
			local from, to = GetVisibleSpan({ customLine }, direction)
			local past = isReversed and start + ranged.border - from or to - (start + length - ranged.border)
			over = past > 0.5 + 1e-6 and ("%s, %g long with a border of %g, %g short of full: %g over"):format(direction, length, ranged.border, short, past) or over
		end
		return over
	end

	local thinNode = BarNode:New(primary.frame, "PixelSizesThin", 1)
	thinNode:SetTextures("fill", "edge", "back")
	---A bar whose border isn't the nearest whole pixels, or one pixel less where a bar has room between its borders as
	---configured and those would leave no pixel of it.
	---@return string?
	local function FindWrongBorder()
		local wrong = nil
		for _, size in ipairs({ { 3, 1 }, { 5, 2 }, { 7, 3 }, { 4, 2 }, { 20, 3 }, { 20, 0 } }) do
			local thin, border = size[1], size[2]
			local pixels = Bar:RoundToPixels(border) * PixelsPerUnit()
			if thin > 2 * border and thin * PixelsPerUnit() - 2 * pixels < 1 - 1e-3 and pixels > 1 + 1e-3 then
				pixels = pixels - 1
			end
			for _, isUpright in ipairs({ false, true }) do
				thinNode:SetDimensions(isUpright and thin or 100, isUpright and 100 or thin, border)
				wrong = math.abs(thinNode.border * PixelsPerUnit() - pixels) > 1e-6 and ("%g high with a border of %g: %g pixels instead of %g"):format(thin, border, thinNode.border * PixelsPerUnit(), pixels) or wrong
			end
		end
		return wrong
	end

	-- The lines on the cast bars: a channel's ticks, an empowered cast's stages, and the marks a latency window wide.
	local Castbar, now = TRB.Functions.Castbar, 1000
	desktop.GetTime = function() return now end
	desktop.GetTimePreciseSec = desktop.GetTime
	desktop.UnitExists = function() return true end
	desktop.UnitCastingInfo = function() end
	desktop.UnitChannelInfo = function() return "Cast", "Cast", 136000, now * 1000, (now + 3) * 1000, false, false, 15407, true, 3 end
	local timer = setmetatable({}, { __index = function() return function() return 1 end end })
	desktop.UnitChannelDuration = function() return timer end
	desktop.UnitEmpoweredChannelDuration = function() return timer end
	desktop.UnitEmpoweredStagePercentages = function() return { 0.31, 0.23, 0.17, 0.29 } end
	local castSettings, targetSettings = settings.bars.castbar, settings.bars.targetCastbar
	castSettings.showTicks, castSettings.showEmpowerStages, targetSettings.showEmpowerStages = true, true, true
	settings.colors.bars.castbar.tick.enabled = true
	for _, key in ipairs({ "castbar", "targetCastbar" }) do
		local visibility = settings.displayBar[key]
		visibility.neverShow, visibility.alwaysShow = false, true
	end
	TRB.Functions.TargetCastbar:Enable()
	---A cast bar's line that isn't the whole pixels nearest to its width, or a latency mark unlike the others.
	---@return string?
	local function FindUnevenCastLine()
		local uneven = nil
		---@param lines table[]
		---@param expectedCount integer
		---@param pixels integer? # nil for the whole pixels of the first
		---@param label string
		local function CheckLines(lines, expectedCount, pixels, label)
			local count = 0
			for _, line in ipairs(lines) do
				if line:IsShown() then
					count = count + 1
					local _, _, width, height = GetRect(line)
					local drawn = math.min(width, height) * PixelsPerUnit()
					pixels = pixels or math.floor(drawn + 0.5)
					if math.abs(drawn - pixels) > 1e-6 then
						uneven = ("%s is %g pixels of %d"):format(label, drawn, pixels)
					end
				end
			end
			if count ~= expectedCount then
				uneven = label .. ": " .. count .. " drawn of " .. expectedCount
			end
		end
		local node, model = Castbar:GetNode(), Castbar:GetModel()
		local direction = node.fillDirection
		for _, fillDirection in ipairs(directions) do
			node:SetFillDirection(fillDirection)
			for width = 1, 3 do
				local pixels = math.floor(width * PixelsPerUnit() + 0.5)
				castSettings.tickWidth, castSettings.tickLatencyWidth, targetSettings.empowerStageLineWidth = width, false, width
				model.state, model.duration, model.tickInterval, model.latency = "channel", 3, 0.5, 0.04
				model.ticks = { { fraction = 0.83 }, { fraction = 0.67 }, { fraction = 0.5 }, { fraction = 0.33 }, { fraction = 0.17 } }
				Castbar:SetupOverlays(model)
				CheckLines(node.frame.trbCastbarOverlays.ticks, 5, pixels, fillDirection .. " tick")
				model.state, model.empowerStageFractions = "empower", { 0.23, 0.47, 0.71 }
				Castbar:SetupOverlays(model)
				CheckLines(node.frame.trbCastbarOverlays.empower, 3, pixels, fillDirection .. " stage")
			end
			for _, latency in ipairs({ 0.04, 0.001 }) do
				castSettings.tickLatencyWidth, model.state, model.latency = true, "channel", latency
				Castbar:SetupOverlays(model)
				CheckLines(node.frame.trbCastbarOverlays.ticks, 5, latency == 0.001 and math.max(math.floor(PixelsPerUnit() + 0.5), 1) or nil, fillDirection .. " latency mark")
			end
		end
		node:SetFillDirection(direction)
		for _, handler in ipairs(parity.ScriptsOf("TargetCastbar.lua", "OnEvent")) do
			handler.script(handler.frame, "UNIT_SPELLCAST_EMPOWER_START", "target", nil, 15407)
		end
		CheckLines(barGroups.targetCastbar:GetNode(1).frame.trbTargetStageLines.lines, 3, math.floor(3 * PixelsPerUnit() + 0.5), "the target's stage")
		return uneven
	end

	-- On the last one, a pixel is more than 1.5 units.
	local screens = { { 1440, 0.64 }, { 1440, 0.65 }, { 1440, 0.5333333 }, { 1440, 0.8 }, { 1440, 1 }, { 1080, 0.64 }, { 1080, 0.7111111 }, { 1080, 1 }, { 2160, 0.3555556 }, { 2160, 0.64 }, { 768, 0.64 } }
	local lengths = { 300, 555, 417, 181, 555 / 4, 300 / 7, 93.75 }
	local bordersChecked, ownLinesChecked, linesChecked = 0, 0, 0
	local unevenBorder, unevenLine, outside, misplacedRefill, misplacedRange, unevenCap, unevenGap = nil, nil, nil, nil, nil, nil, nil
	local gapsChecked, unevenCastLine, lineOverBorder, unevenStack, unevenThinStack, unevenColumn, unevenRow, wrongBorder = 0, nil, nil, nil, nil, nil, nil, nil
	local sizesChecked, unevenSize = 0, nil
	-- Each line's icon hangs below it and to its side, with the line drawn out to it.
	local icons = settings.thresholds.icons
	icons.xPos, icons.yPos, icons.extendLineToIcon = 7, -19, true
	for index, screen in ipairs(screens) do
		SetScale(screen[1], screen[2])
		local label = (" at %g pixels per unit"):format(PixelsPerUnit())
		local uneven, count = FindUnevenBorder()
		bordersChecked = bordersChecked + count
		unevenBorder = uneven ~= nil and uneven .. label or unevenBorder
		uneven, count = FindUnevenSize()
		uneven = uneven or FindChangedSize() or FindMiscounted()
		sizesChecked = sizesChecked + count
		unevenSize = uneven ~= nil and uneven .. label or unevenSize
		local healthAnchor = Bar:GetBarAnchor(layoutSettings, "health") --[[@as TRB.Classes.Settings.BarAnchor]]
		-- From middle to middle, from edge to edge, once by more than a gap, and from either to the other.
		for _, points in ipairs({ { "BOTTOM", "TOP" }, { "BOTTOMLEFT", "TOPLEFT" }, { "BOTTOMRIGHT", "TOPRIGHT", 12 }, { "BOTTOM", "TOPRIGHT" }, { "BOTTOMRIGHT", "TOP" }, { "LEFT", "TOPRIGHT" }, { "TOPRIGHT", "LEFT" } }) do
			healthAnchor.anchorPoint, healthAnchor.attachPoint, healthAnchor.xOffset, healthAnchor.yOffset = points[1], points[2], points[3] or 3, 3
			Bar:ApplyBarGroupsLayout(settings, barGroups)
			uneven, count = FindUnevenGap()
			gapsChecked = gapsChecked + count
			unevenGap = uneven ~= nil and uneven .. label or unevenGap
		end
		uneven = FindUnevenStack("targetCastbar", stackedBars, allSides, stackGaps)
			-- Two that nearly cover each other, which must not be measured from one another in turn.
			or FindUnevenStack("targetCastbar", { { "health", 3 }, { "castbar", 3 } }, allSides, { { 5, -1 } })
			or FindUnevenIconStack()
		unevenStack = uneven ~= nil and uneven .. label or unevenStack
		for key in pairs(barGroups) do
			uneven = FindUnevenRow(key)
			unevenRow = uneven ~= nil and uneven .. label or unevenRow
		end
		uneven = FindUnevenThinStack()
		unevenThinStack = uneven ~= nil and uneven .. label or unevenThinStack
		uneven = FindUnevenColumn("health") or FindUnevenTotems()
		unevenColumn = uneven ~= nil and uneven .. label or unevenColumn
		Unstack()
		uneven = FindUnevenWindow()
		unevenWindow = uneven ~= nil and uneven .. label or unevenWindow
		uneven = FindWrongBorder()
		wrongBorder = uneven ~= nil and uneven .. label or wrongBorder
		uneven = FindUnevenCastLine()
		unevenCastLine = uneven ~= nil and uneven .. label or unevenCastLine
		uneven, count = FindUnevenLine()
		ownLinesChecked = ownLinesChecked + count
		unevenLine = uneven ~= nil and uneven .. label or unevenLine
		local misplaced = FindMisplacedRefill()
		misplacedRefill = misplaced ~= nil and misplaced .. label or misplacedRefill
		for _, direction in ipairs(directions) do
			ranged:SetFillDirection(direction)
			local isVertical = direction == "bottomTop" or direction == "topBottom"
			for _, size in ipairs({ { 100, 2 }, { 91.5, 2 }, { 555, 1 }, { 300, 3 }, { 74.25, 0 }, { 60.5, 0 }, { 60, 0 }, { 300 / 7, 1 }, { 92.45, 1 } }) do
				local length, border = size[1], size[2]
				ranged:SetDimensions(isVertical and 20 or length, isVertical and length or 20, border)
				-- Each way at half of the scales.
				world.halvesUp = index % 2 == 0
				misplaced = FindMisplacedRange(direction, length)
				misplacedRange = misplaced ~= nil and misplaced .. label or misplacedRange
				uneven = FindUnevenCap(direction, length)
				unevenCap = uneven ~= nil and uneven .. label or unevenCap
				world.halvesUp = false
				local over = FindLineOverBorder(direction, length)
				lineOverBorder = over ~= nil and over .. label or lineOverBorder
			end
			-- Across the fill, both stay inside the borders.
			ranged.frame:SetValue(1)
			rangeSlot:SetRangeOverlayValue(2, 20)
			local isInside, sides = CoversInside({ rangeSlot.rangeBoundsClipFrame, rangeSlot.rangeClipFrame, rangeSlot.rangeShutterFrames[2], rangeSlot.rangeOverlayFrames[2]:GetStatusBarTexture() }, ranged)
			misplacedRange = not isInside and direction .. ": " .. sides .. label or misplacedRange
		end
		for _, isBuiltIn in ipairs({ false, true }) do
			for _, length in ipairs(lengths) do
				for _, direction in ipairs(directions) do
					-- Of 120, many values end on half a unit.
					for _, line in ipairs({ { 1, 130 }, { 1, 120 }, { 2, 130 }, { 3, 130 } }) do
						for value = 1, line[2], 3 do
							local isInLine, detail = IsFillInLine(length, direction, value, line[2], line[1], isBuiltIn)
							if isInLine ~= nil then
								linesChecked = linesChecked + 1
								outside = isInLine == false and detail .. label or outside
							end
						end
					end
				end
			end
		end
	end
	check("Every bar, segment, and icon is whole pixels wide and high at each scale", unevenSize == nil and sizesChecked > 0, unevenSize or "no bars")
	check("Every side of every bar's border is the same whole pixels at each scale, and bars that share one share all of it", unevenBorder == nil and bordersChecked > 0, unevenBorder or "no borders")
	if ownLinesChecked > 0 then
		check("and so are its threshold lines, their icons with their borders, and the icons' distances from them", unevenLine == nil, unevenLine)
	end
	check("A fill ends inside its line at the line's own value, in every direction and at each scale", outside == nil and linesChecked > 1000, outside or linesChecked)
	check("also inside one of a unit, where the client can end the fill half a unit either way", outside == nil and halvesChecked > 1000, outside or halvesChecked)
	check("A refilling charge fills the inside of its own border, in every direction and at each scale, with its end cap at the end of the refill", misplacedRefill == nil, misplacedRefill)
	check("Of a bar's ranges and the color below them, the highest one reached covers what is filled, and the others nothing", misplacedRange == nil, misplacedRange)
	check("An end cap is the same whole pixels wherever the fill ends, from border to border, with none of the fill past it, and none on an empty bar", unevenCap == nil, unevenCap)
	check("A line that rides the fill's edge is at most half a unit over the border at the end", lineOverBorder == nil, lineOverBorder)
	check("A bar hangs whole pixels from another's edge, the nearest to its offset, and exactly its offset from a middle", unevenGap == nil and gapsChecked > 0, unevenGap or "no bars")
	check("and bars that are stacked on one side by offsets that add up are whole pixels from each other", unevenStack == nil, unevenStack)
	check("also after a row of segments, which are all the whole pixels nearest to their size, and whole pixels apart", unevenRow == nil, unevenRow)
	check("Two that share a border share the thinner one of theirs, so a thin bar's fill stays free of its neighbors", unevenThinStack == nil, unevenThinStack)
	check("A bar goes by the bars that it is stacked with, not by those in a column beside them" .. (totemsChecked and ", a Totems bar among them" or ""), unevenColumn == nil, unevenColumn)
	check("A bar barely higher than its borders has them one pixel thinner where that shows its fill, and no other has", wrongBorder == nil, wrongBorder)
	check("The options window's dividers are whole pixels at each scale, and none ends between two", unevenWindow == nil, unevenWindow)
	check("A cast bar's ticks and stages are whole pixels, and its latency marks one width", unevenCastLine == nil, unevenCastLine)

	-- Where a line goes, at 1.2 pixels per unit.
	SetScale(1440, 0.64)
	for _, isUp in ipairs({ false, true }) do
		world.halvesUp = isUp
		DrawLine(301, "leftRight", 50, 100, 1, false)
		local other = CreateFrame("Frame", nil, primary.frame)
		other:SetPoint("BOTTOMLEFT", primary.frame, "BOTTOMLEFT", 500, 0)
		other:SetSize(161, 20)
		customLine:SetParent(other)
		TRB.Data.cache.values.threshold.pixelSizes = nil
		Threshold:RepositionThresholdCustomBar("pixelSizes", customLine, true, other, 50, 100, nil, 2, true, "leftRight", 1, false)
		local lineLeft, _, lineWidth = GetRect(customLine)
		local otherLeft = GetRect(other)
		local fillEnd = otherLeft + 161 - (isUp and 81 or 80)
		check("A line of a unit that moves to another segment hangs on that one, with halves going " .. (isUp and "up" or "down"),
			math.abs(lineLeft - fillEnd) < 0.01 and lineWidth < 1 and customLine.trbProbe:GetParent() == other, ("%g for %g"):format(lineLeft - otherLeft, fillEnd - otherLeft))
		check("and what it hangs on is clear", rawget(customLine.trbProbe, "__alpha") == 0, rawget(customLine.trbProbe, "__alpha"))
		customLine:SetParent(host)
		TRB.Data.cache.values.threshold.pixelSizes = nil
	end
	world.halvesUp = false
	for _, isBuiltIn in ipairs({ false, true }) do
		local kind = isBuiltIn and "Built-in line: " or "Custom line: "
		local moved = nil
		for _, direction in ipairs(directions) do
			-- On the second bar, values end on each of its last units.
			for _, bar in ipairs({ { 417, 130 }, { 120, 120 } }) do
				local length, max = bar[1], bar[2]
				for value = 1, max do
					for _, thickness in ipairs({ 0, 2, 3 }) do
						local offset, before = DrawLine(length, direction, value, max, thickness, isBuiltIn), math.floor(value * length / max)
						if math.abs(offset - before) > 0.003 then
							moved = ("%s %g of %g on %g units, %g wide: %g for %g"):format(direction, value, max, length, thickness, offset, before)
						end
					end
				end
			end
		end
		check(kind .. "one of 2 or 3 units stays where it always was, and one of 0 with it", moved == nil, moved)
		local _, line = DrawLine(417, "leftRight", 50, 130, 0, isBuiltIn)
		check(kind .. "one of 0 is drawn clear", line:GetWidth() == 0.001 and rawget(line.texture, "__alpha") == 0, rawget(line.texture, "__alpha"))
		-- 53 of 130 on 250 units is 101.92, where the fill ends at 102.
		local wide = DrawLine(250, "leftRight", 53, 130, 2, isBuiltIn)
		local thin = DrawLine(250, "leftRight", 53, 130, 1, isBuiltIn)
		check(kind .. "a thinner one moves to where the fill ends", math.abs(wide - 101) < 0.003 and math.abs(thin - (102 - 1 / 1.2)) < 0.003, wide .. " then " .. thin)
		check(kind .. "and back with its width", DrawLine(250, "leftRight", 53, 130, 2, isBuiltIn) == wide)
		local atMaximum = DrawLine(250, "leftRight", 130, 130, 1, isBuiltIn)
		check(kind .. "one at the maximum starts at the end of its bar, however thin", math.abs(atMaximum - 250) < 0.003 and atMaximum == DrawLine(250, "leftRight", 130, 130, 2, isBuiltIn), atMaximum)
		check(kind .. "a width saved as text draws as its number", DrawLine(250, "leftRight", 53, 130, "1", isBuiltIn) == thin)
		local outsideFirst, outsideLast = nil, nil
		for _, direction in ipairs(directions) do
			local isInLine, detail = IsFillInLine(60, direction, 119, 120, 1, isBuiltIn)
			outsideLast = not isInLine and detail or outsideLast
			-- On bars that start between two pixels, like a segment can. The client can round all of the second one's fill away.
			for _, case in ipairs({ { 0.64, 60, 1, 120, 0.35 }, { 0.65, 28 / 1.21875, 33, 1600, 0.32 / 1.21875 }, { 0.65, 28 / 1.21875, 33, 1600, 0.68 / 1.21875 } }) do
				SetScale(1440, case[1])
				host:ClearAllPoints()
				host:SetPoint("BOTTOMLEFT", primary.frame, "BOTTOMLEFT", case[5], case[5])
				isInLine, detail = IsFillInLine(case[2], direction, case[3], case[4], 1, isBuiltIn)
				outsideFirst = not isInLine and detail or outsideFirst
			end
			SetScale(1440, 0.64)
			host:ClearAllPoints()
			host:SetPoint("BOTTOMLEFT", primary.frame, "BOTTOMLEFT", 0, 0)
		end
		check(kind .. "the fill ends inside one in the first unit of its bar", outsideFirst == nil, outsideFirst)
		check(kind .. "and inside one in the last unit, which is still on the bar", outsideLast == nil, outsideLast)
		-- Where float error or a hair more than half a unit decides how a line is placed, and last, where all of the fill can go.
		local outsideHalf = nil
		for _, case in ipairs({ { 0.64, 65 / 1.2, 120 }, { 0.65, 113 / 1.21875, 120 }, { 0.65, 697 / 1.21875, 120 }, { 0.65, 25 / 1.21875, 1600 } }) do
			SetScale(1440, case[1])
			for _, direction in ipairs(directions) do
				for value = 1, 119, 2 do
					local isInLine, detail = IsFillInLine(case[2], direction, value, case[3], 1, isBuiltIn)
					outsideHalf = isInLine == false and detail or outsideHalf
				end
			end
		end
		SetScale(1440, 0.64)
		check(kind .. "and inside one a hair from half a unit", outsideHalf == nil, outsideHalf)
		check(kind .. "one at a value of 0 starts with its bar", DrawLine(300 / 7, "leftRight", 0, 130, 2, isBuiltIn) == 0 and DrawLine(302.5, "leftRight", 0, 130, 1, isBuiltIn) == 0)
		check(kind .. "and so does one at a value too low to fill any of it", DrawLine(28 / 1.21875, "leftRight", 10, 1600, 1, isBuiltIn) == 0)
		-- With these maximums, the share of the bar comes out a hair under or over its whole unit.
		local wandering = nil
		for _, case in ipairs({ { 200, 0.35, 1234567 }, { 600, 0.71, 10294897 }, { 520, 0.95, 7469492 } }) do
			local length, share, max = case[1], case[2], case[3]
			if math.abs(DrawLine(length, "leftRight", share * max, max, 2, isBuiltIn) - share * length) > 0.003 then
				wandering = share .. " of " .. max
			end
		end
		check(kind .. "one at a share of the maximum stays put as the maximum changes", wandering == nil, wandering)
		check(kind .. "it is as long as the space between the borders as drawn", math.abs(line:GetHeight() - (20 - 4 / 1.2)) < 1e-9, line:GetHeight())
	end

	-- A border of 1 unit, drawn a little thinner here, and one of 0, which the client draws 39 units wide if it has an edge.
	thinNode:SetDimensions(100, 20, 2)
	local lineIcons = settings.thresholds.icons
	local ownIconBorder = lineIcons.border
	for _, border in ipairs({ 1, 0 }) do
		local kind = border == 1 and "A border of 1 unit is one pixel: " or "A border of 0 is none: "
		---@param backdrop table
		---@return boolean
		local function IsDrawnRight(backdrop)
			if border == 0 then
				return backdrop.edgeFile == nil
			end
			return backdrop.edgeFile ~= nil and math.abs(backdrop.edgeSize * 1.2 - 1) < 1e-9
		end
		Paint(thinNode)
		recolored = nil
		thinNode:SetDimensions(100, 20, border)
		check(kind .. "a bar's, which keeps its colors", IsDrawnRight(rawget(thinNode.frame, "__backdrop")) and recolored == nil, recolored)
		thinNode:SetTextures("fill", "edge", "back")
		check(kind .. "a bar's with its textures set again", IsDrawnRight(rawget(thinNode.frame, "__backdrop")))
		thinNode:ApplyIconLayout("left", 20, 0, border)
		check(kind .. "a bar icon's", IsDrawnRight(rawget(thinNode.icon --[[@as table]], "__backdrop")))
		lineIcons.border = border
		Threshold:RedrawThresholdLines()
		local wrongIcon, iconsChecked = nil, 0
		ForEachNode(function(node, key)
			for i, line in ipairs(node:GetThresholds()) do
				local backdrop = line.icon ~= nil and rawget(line.icon, "__backdrop") or nil
				if backdrop ~= nil then
					iconsChecked = iconsChecked + 1
					wrongIcon = not IsDrawnRight(backdrop) and key .. " " .. i .. " is " .. tostring(backdrop.edgeSize) or wrongIcon
				end
			end
		end)
		if iconsChecked > 0 then
			check(kind .. "a line icon's", wrongIcon == nil, wrongIcon)
		end
	end
	lineIcons.border = ownIconBorder
	Threshold:RedrawThresholdLines()

	-- The stack's shift stays out of what the client and the settings hold.
	local EditMode = TRB.Functions.EditMode
	---A stack whose first bar doesn't sit a hair off its wrapper's middle or, for the box Edit Mode draws around a stack, whose
	---bars don't fill that box but for the same hair.
	---@param isBoxed boolean
	---@return string?
	local function FindUnshiftedStack(isBoxed)
		local unshifted, stacks = nil, 0
		for key, root in pairs(barGroups.barKeyToRoot) do
			if key == root and barGroups[key] ~= nil then
				local anchor = rawget(barGroups[key].containerFrame, "__points")[1]
				local offs = { anchor.x, anchor.y }
				if isBoxed then
					local left, bottom, right, top = math.huge, math.huge, -math.huge, -math.huge
					for member, memberRoot in pairs(barGroups.barKeyToRoot) do
						if memberRoot == root and barGroups[member] ~= nil and not Bar:IsBarNeverShow(layoutSettings, member) then
							local memberLeft, memberBottom, width, height = GetRect(barGroups[member].containerFrame)
							left, bottom = math.min(left, memberLeft), math.min(bottom, memberBottom)
							right, top = math.max(right, memberLeft + width), math.max(top, memberBottom + height)
						end
					end
					local boxLeft, boxBottom, boxWidth, boxHeight = GetRect(EditMode:GetWrapperFrame(key))
					-- One with no bar that can show has nothing to draw a box around.
					offs = left < right and { left - boxLeft, bottom - boxBottom, right - boxLeft - boxWidth, top - boxBottom - boxHeight } or {}
				end
				stacks = stacks + (#offs > 0 and 1 or 0)
				for _, off in ipairs(offs) do
					if math.abs(off - 0.006) > 1e-6 then
						unshifted = key .. " is off by " .. table.concat(offs, ", ")
					end
				end
			end
		end
		return stacks == 0 and "no stacks" or unshifted
	end
	local unshifted = FindUnshiftedStack(false)
	check("Each stack's first bar sits a hair off its wrapper", unshifted == nil, unshifted)
	local innerIsLayoutEnabled, innerGetAnchorFrameKey, innerGetAnchorFrame = EditMode.IsLayoutEnabled, EditMode.GetAnchorFrameKey, EditMode.GetAnchorFrame
	local innerIsShowingAllBars, innerIsBarTalentGatedHidden = EditMode.IsShowingAllBars, Bar.IsBarTalentGatedHidden
	local innerIsBarVisible, innerHideResourceBar = Bar.IsBarVisible, Bar.HideResourceBar
	EditMode.IsLayoutEnabled = function() return true end
	EditMode.IsShowingAllBars = function() return true end
	-- The box has room for every bar that isn't set to never show, and a Druid's form hides some of them.
	Bar.HideResourceBar = function() end
	Bar.IsBarTalentGatedHidden = function() return false end
	Bar.IsBarVisible = function(self, barSettings, key) return not self:IsBarNeverShow(barSettings, key) end
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	unshifted = FindUnshiftedStack(true)
	check("and, when Edit Mode places it, fills its box but for that hair", unshifted == nil, unshifted)
	for _, side in ipairs(allSides) do
		StackBars("targetCastbar", stackedBars, side, { 2, -2, 1 })
		unshifted = FindUnshiftedStack(true) or unshifted
	end
	check("also with bars stacked on one side of another", unshifted == nil, unshifted)
	local innerRoundToPixels, rounded = Bar.RoundToPixels, 0
	Bar.RoundToPixels = function(...)
		rounded = rounded + 1
		return innerRoundToPixels(...)
	end
	Bar:RefreshWrapperPositioning()
	Bar.RoundToPixels = innerRoundToPixels
	check("which an update in Edit Mode or Preview Mode doesn't work out again", rounded == 0, rounded)
	local unbuilt = barGroups.secondary
	barGroups.secondary = nil
	StackBars("secondary", stackedBars, "BOTTOM", { 2, -2, 1 })
	unshifted = FindUnshiftedStack(true)
	check("and with bars that hang on one that isn't built", unshifted == nil, unshifted)
	barGroups.secondary = unbuilt
	Unstack()
	local ownAnchor, ownHealthAnchor = settings.bar.anchor, settings.healthBar.anchor
	settings.healthBar.anchor = { barKey = "screen", anchorPoint = "CENTER", attachPoint = "CENTER", xOffset = 0, yOffset = -200 }
	settings.bar.anchor = { barKey = "health", anchorPoint = "TOPLEFT", attachPoint = "BOTTOMRIGHT", xOffset = -3, yOffset = 3 }
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	unshifted = FindUnshiftedStack(true)
	check("and with the main bar hung on another", unshifted == nil, unshifted)
	settings.bar.anchor, settings.healthBar.anchor = ownAnchor, ownHealthAnchor
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	local target = CreateFrame("Frame", nil, desktop.UIParent)
	target:SetPoint("CENTER", desktop.UIParent, "CENTER", 0, 0)
	EditMode.GetAnchorFrameKey = function() return "other" end
	EditMode.GetAnchorFrame = function() return target end
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	unshifted = FindUnshiftedStack(true)
	check("and when it is anchored to another frame", unshifted == nil and rawget(EditMode:GetWrapperFrame(), "__points")[1].relativeTo == target, unshifted or "not anchored")
	-- As the Cooldown Manager's size is, in whatever scale of its own.
	target:SetSize(333.3, 251.7)
	local innerIsWidthMatchingEnabled, innerIsHeightMatchingEnabled = EditMode.IsWidthMatchingEnabled, EditMode.IsHeightMatchingEnabled
	EditMode.IsWidthMatchingEnabled, EditMode.IsHeightMatchingEnabled = function() return true end, function() return true end
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	local mainBar = barGroups.primary
	check("A bar that takes its size from a frame of the client's is exactly as large, so that their ends meet", math.abs(mainBar.layoutWidth - 333.3) < 1e-6
		and math.abs(mainBar.layoutHeight - 251.7) < 1e-6, mainBar.layoutWidth .. " by " .. mainBar.layoutHeight)
	local clientRow, rowSettings, rowAnchor = barGroups.secondary, Bar:GetBarSettings(layoutSettings, "secondary"), Bar:GetBarAnchor(layoutSettings, "secondary")
	if clientRow ~= nil and clientRow.nodeCount > 1 and rowSettings ~= nil and rowAnchor ~= nil then
		local ownAnchor, unmatched, miscounted = desktop.CopyTable(rowAnchor), nil, nil
		local totems, totemSettings = barGroups.totems, Bar:GetBarSettings(layoutSettings, "totems")
		local ownTotemAnchor, ownTotemDirection = totemSettings and totemSettings.anchor, totemSettings and totemSettings.growthDirection
		if totemSettings ~= nil then
			totemSettings.anchor = desktop.CopyTable(ownTotemAnchor)
			totemSettings.anchor.barKey, totemSettings.anchor.matchWidth, totemSettings.anchor.matchHeight = "screen", false, false
		end
		---A Totems bar that doesn't count as long as it is drawn.
		---@param isVertical boolean
		---@return string?
		local function FindMiscountedTotems(isVertical)
			if totems == nil or totemSettings == nil then
				return nil
			end
			totemSettings.growthDirection = isVertical and "topBottom" or "leftRight"
			Bar:ApplyBarGroupsLayout(settings, barGroups)
			local drawn = isVertical and totems.layoutHeight or totems.layoutWidth
			local counted = select(2, (isVertical and Bar.ResolveBarHeight or Bar.ResolveBarWidth)(Bar, layoutSettings, "totems"))
			return math.abs(counted - drawn) > 1e-6 and ("Totems, %s: %g for %g"):format(totemSettings.growthDirection, counted, drawn) or nil
		end
		local own = { rowSettings.growthDirection, rowSettings.width, rowSettings.height, rowSettings.border, rowSettings.collapseBorderWidth }
		-- A new stack hooks the frame, which would lay everything out again later.
		local innerHookAnchorFrame = EditMode.HookAnchorFrame
		EditMode.HookAnchorFrame = function() end
		rowAnchor.barKey, rowAnchor.matchWidth, rowAnchor.matchHeight = "screen", false, false
		for _, direction in ipairs({ "leftRight", "topBottom" }) do
			rowSettings.growthDirection = direction
			Bar:ApplyBarGroupsLayout(settings, barGroups)
			unmatched = FindMovedSegment("secondary") or unmatched
			local length, due = GetRowLengths(direction == "topBottom"), direction == "topBottom" and 251.7 or 333.3
			unmatched = math.abs(length - due) > 1e-6 and ("%s: %g long instead of %g"):format(direction, length, due) or unmatched
			miscounted = FindMiscountedTotems(direction == "topBottom") or miscounted
		end
		check("and so does a row of segments, along its length", unmatched == nil, unmatched)
		-- Taking only the other side from the frame, its segments share the border of that size, not the thinner one of their own.
		rowSettings.border, rowSettings.collapseBorderWidth = 3, true
		for _, direction in ipairs({ "leftRight", "topBottom" }) do
			local isVertical = direction == "topBottom"
			EditMode.IsWidthMatchingEnabled, EditMode.IsHeightMatchingEnabled = function() return isVertical end, function() return not isVertical end
			rowSettings.growthDirection, rowSettings.width, rowSettings.height = direction, isVertical and 7 or 60, isVertical and 60 or 7
			Bar:ApplyBarGroupsLayout(settings, barGroups)
			local drawn, counted = GetRowLengths(isVertical)
			miscounted = math.abs(counted - drawn) > 1e-6 and ("%s: %g for %g"):format(direction, counted, drawn) or miscounted
			miscounted = FindMiscountedTotems(isVertical) or miscounted
		end
		if totemSettings ~= nil then
			totemSettings.anchor, totemSettings.growthDirection = ownTotemAnchor, ownTotemDirection
		end
		check("and one that is only as thick as the frame counts as long as it is drawn", miscounted == nil, miscounted)
		rowSettings.growthDirection, rowSettings.width, rowSettings.height, rowSettings.border, rowSettings.collapseBorderWidth = unpack(own, 1, 5)
		rowAnchor.barKey, rowAnchor.matchWidth, rowAnchor.matchHeight = ownAnchor.barKey, ownAnchor.matchWidth, ownAnchor.matchHeight
		EditMode.HookAnchorFrame = innerHookAnchorFrame
	end
	EditMode.IsWidthMatchingEnabled, EditMode.IsHeightMatchingEnabled = innerIsWidthMatchingEnabled, innerIsHeightMatchingEnabled
	EditMode.IsLayoutEnabled, EditMode.GetAnchorFrameKey, EditMode.GetAnchorFrame = innerIsLayoutEnabled, innerGetAnchorFrameKey, innerGetAnchorFrame
	EditMode.IsShowingAllBars, Bar.IsBarTalentGatedHidden = innerIsShowingAllBars, innerIsBarTalentGatedHidden
	Bar.IsBarVisible, Bar.HideResourceBar = innerIsBarVisible, innerHideResourceBar
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	local position = rawget(EditMode:GetWrapperFrame(), "__points")[1]
	check("The wrapper's own position has no part of that", position.x == math.floor(position.x) and position.y == math.floor(position.y), position.x .. ", " .. position.y)

	---Where every bar is, by name.
	---@return table<string, string>
	local function GetPlaces()
		local places = {}
		ForEachNode(function(node, key, i)
			local left, bottom, width, height = GetRect(node.frame)
			if left ~= nil then
				places[key .. " " .. i] = table.concat({ left, bottom, width, height }, ", ")
			end
		end)
		return places
	end
	-- A pass with nothing new to draw. Some classes redraw their lines in every one.
	local places = GetPlaces()
	layouts, redraws, rebuilt = 0, 0, 0
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	stubs.fireEvents("TRB_DRAIN", ctx.addonName)
	local ownRedraws = redraws
	check("Another layout pass rebuilds no border for its size", rebuilt == 0, rebuilt)
	local moved = places["primary 1"] == nil and "no main bar" or nil
	for bar, place in pairs(GetPlaces()) do
		moved = places[bar] ~= place and ("%s from %s to %s"):format(bar, tostring(places[bar]), place) or moved
	end
	check("and moves no bar", moved == nil, moved)

	-- What a new scale does.
	local passes, redrawn = SetScale(1440, 0.64)
	check("The scale events lay nothing out while the scale is the same", passes == 0 and redrawn == 0, passes .. " and " .. redrawn)
	-- A bar that was never shown has no colors yet.
	ForEachNode(Paint)
	recolored = nil
	passes, redrawn = SetScale(1440, 0.9)
	check("A new scale lays the bars out with new borders and redraws the lines, once", passes == 1 and redrawn == ownRedraws + 1 and rebuilt > 0, passes .. ", " .. redrawn .. ", and " .. rebuilt)
	check("and the new borders and the backgrounds in them keep their colors", recolored == nil, recolored)
	local whiteIcon, iconsFound = nil, 0
	ForEachNode(function(node, key, i)
		if node.icon ~= nil and rawget(node.icon, "__backdrop") ~= nil then
			iconsFound = iconsFound + 1
			local border, background = GetColors(node.icon)
			if border == "1 1 1 1" or background == "1 1 1 1" then
				whiteIcon = ("%s %d has %s around %s"):format(key, i, border, background)
			end
		end
	end)
	check("and the icons beside them get theirs back", whiteIcon == nil and iconsFound > 0, whiteIcon or "no icons")
	unevenWindow = FindUnevenWindow()
	check("and the options window's dividers and panels follow", unevenWindow == nil, unevenWindow)
	-- The client sends one of these events for a change, or both in one frame.
	local timerQueue = desktop.__harness.timerQueue
	for i, events in ipairs({ { "UI_SCALE_CHANGED" }, { "DISPLAY_SIZE_CHANGED" }, { "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" } }) do
		layouts, redraws, world.scale = 0, 0, ({ 0.64, 0.9, 0.7 })[i]
		for _, handler in ipairs(parity.ScriptsOf("Bar.lua", "OnEvent")) do
			for _, event in ipairs(events) do
				if handler.frame:IsEventRegistered(event) then
					handler.script(handler.frame, event)
				end
			end
		end
		passes = layouts
		local delay = #timerQueue == 0 and "no" or 0
		for _, timer in ipairs(timerQueue) do
			delay = timer[1] ~= 0 and timer[1] or delay
		end
		stubs.fireEvents("TRB_DRAIN", ctx.addonName)
		check(table.concat(events, " with ") .. " does that once, in the next frame", passes == 0 and delay == 0 and layouts == 1 and redraws == ownRedraws + 1,
			("%d, then %d and %d after %s seconds"):format(passes, layouts, redraws, delay))
	end
	layouts, redraws, world.scale = 0, 0, 0.8
	desktop.UIParent:SetScale(0.8)
	passes = layouts
	stubs.fireEvents("TRB_DRAIN", ctx.addonName)
	check("A scale that another addon sets, which fires neither, does it too", passes == 0 and layouts == 1 and redraws == ownRedraws + 1, passes .. ", then " .. layouts .. " and " .. redraws)
	local onePixel = Bar:RoundToPixels(1)
	passes = SetScale(0, 0.8)
	check("A screen with no height, as while the display mode changes, does nothing", passes == 0 and Bar:RoundToPixels(1) == onePixel, passes .. " and " .. Bar:RoundToPixels(1))
	-- A specialization without bars lays none out.
	local Class = TRB.Functions.Class
	local innerGetSettings = Class.GetActiveDisplaySettings
	Class.GetActiveDisplaySettings = function() return nil end
	SetScale(1440, 0.7)
	Class.GetActiveDisplaySettings = innerGetSettings
	unevenWindow = FindUnevenWindow()
	check("The options window follows without bars too", unevenWindow == nil, unevenWindow)
	world.inCombat = true
	passes, redrawn = SetScale(1440, 0.64)
	check("In combat it waits", passes == 0 and redrawn == 0, passes .. " and " .. redrawn)
	world.inCombat = false
	stubs.fireEvents("PLAYER_REGEN_ENABLED", ctx.addonName)
	check("until combat ends", layouts == 1 and redraws == ownRedraws + 1 and FindUnevenBorder() == nil, layouts .. " and " .. redraws)
	layouts, redraws = 0, 0
	stubs.fireEvents("PLAYER_REGEN_ENABLED", ctx.addonName)
	check("and later combat does nothing", layouts == 0 and redraws == 0, layouts .. " and " .. redraws)
	world.scale = 0.9
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	check("The lines wait for the pass to end, as it can be part of building the bars, and no longer", redraws == ownRedraws and (timerQueue[1] or {})[1] == 0, redraws)
	stubs.fireEvents("TRB_DRAIN", ctx.addonName)
	check("A scale that changed without an event is picked up by the next layout pass", redraws == ownRedraws + 1 and FindUnevenBorder() == nil and FindUnevenLine() == nil, redraws)

	-- Segments and icons set 3 units apart, and the main bar hung on the health bar.
	SetScale(1440, 0.64)
	for key in pairs(barGroups.barKeyToRoot) do
		local barSettings = Bar:GetBarSettings(layoutSettings, key)
		if barSettings ~= nil then
			barSettings.collapseBorderWidth, barSettings.spacing = false, 3
			if barSettings.icon ~= nil then
				barSettings.icon.enabled, barSettings.icon.side, barSettings.icon.collapseBorderWidth, barSettings.icon.spacing = true, "left", false, 3
			end
		end
	end
	settings.healthBar.anchor = { barKey = "screen", anchorPoint = "CENTER", attachPoint = "CENTER", xOffset = 0, yOffset = -200 }
	settings.bar.anchor = { barKey = "health", anchorPoint = "TOP", attachPoint = "BOTTOM", xOffset = 3, yOffset = 3 }
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	local uneven = FindUnevenBorder()
	check("Segments and icons that share no border are whole pixels apart", uneven == nil, uneven)
	uneven = FindUnevenGap()
	settings.bar.anchor.anchorPoint, settings.bar.anchor.attachPoint = "RIGHT", "LEFT"
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	uneven = uneven or FindUnevenGap()
	check("and so is the main bar from one it hangs on, above it or beside it", uneven == nil and barGroups.barKeyToRoot.primary == "health", uneven or barGroups.barKeyToRoot.primary)
	-- A main bar that hangs on another is as high and wide as the first bar of its stack.
	settings.healthBar.height = 20
	uneven = FindUnevenStack("health", { { "castbar", 13 }, { "primary", 20 }, { "gcd", 24.5 } }, { "TOP", "BOTTOM" }, stackGaps)
	check("also past another bar on the same side", uneven == nil, uneven)
	-- As in a Druid's form, which lays some bars out with the settings of the specialization itself.
	local innerResolveSettings, ownLayoutSettings, formSettings = Bar.ResolveFormIndependentBarSettings, layoutSettings, {}
	for key, value in pairs(layoutSettings) do
		formSettings[key] = value
	end
	local ownCastbar = layoutSettings.bars.castbar
	-- Layered, as the code does it, since a bar's settings can be layered themselves.
	formSettings.bars = setmetatable({ castbar = setmetatable({ anchor = desktop.CopyTable(ownCastbar.anchor) }, { __index = ownCastbar }) }, { __index = layoutSettings.bars })
	ownCastbar.anchor.barKey = "targetCastbar"
	Bar.ResolveFormIndependentBarSettings = function(...) return formSettings end
	layoutSettings = formSettings
	uneven = FindUnevenStack("health", { { "castbar", 13 }, { "primary", 20 }, { "gcd", 24.5 } }, { "TOP", "BOTTOM" }, stackGaps)
	check("also one that a Druid's form lays out with other settings", uneven == nil, uneven)
	Bar.ResolveFormIndependentBarSettings, layoutSettings = innerResolveSettings, ownLayoutSettings
	Bar:GetBarAnchor(layoutSettings, "gcd").barKey = nil
	check("One set to hang on no bar doesn't stop the layout pass", pcall(Bar.ApplyBarGroupsLayout, Bar, settings, barGroups))
	local endless, first, second = nil, Bar:GetBarAnchor(layoutSettings, "health") --[[@as table]], Bar:GetBarAnchor(layoutSettings, "castbar") --[[@as table]]
	local ownFirst, ownSecond = desktop.CopyTable(first), desktop.CopyTable(second)
	for _, isWidth in ipairs({ true, false }) do
		first.barKey, first.matchWidth, first.matchHeight = "castbar", isWidth, not isWidth
		second.barKey, second.matchWidth, second.matchHeight = "health", not isWidth, isWidth
		for _, key in ipairs({ "health", "castbar" }) do
			for name, resolve in pairs({ width = Bar.ResolveBarWidth, height = Bar.ResolveBarHeight }) do
				local ok, size = pcall(resolve, Bar, layoutSettings, key)
				endless = not (ok and type(size) == "number") and key .. "'s " .. name .. ": " .. tostring(size) or endless
			end
		end
	end
	for field in pairs({ barKey = true, matchWidth = true, matchHeight = true }) do
		first[field], second[field] = ownFirst[field], ownSecond[field]
	end
	check("and two that hang on each other have a size, where one matches the other's width and that one its height", endless == nil, endless)

	-- Everything that goes by a bar's border goes by the thinner one of a bar that is barely higher than its borders.
	local thinner = Bar:RoundToPixels(3) - 1 / 1.2
	thinNode:SetDimensions(100, 7, 3)
	host:SetSize(100, 7)
	local thinCache = { overlapBorder = false, lineThickness = 2 }
	Threshold:RepositionThreshold(settings, "pixelSizesThin", builtInLine, true, host, 50, 100, nil, { fillDirection = "leftRight", border = 3 }, nil, nil, thinCache)
	Threshold:RepositionThresholdCustomBar("pixelSizesThin", customLine, true, host, 50, 100, nil, 3, true, "leftRight", 2, false)
	thinNode:ApplyIconLayout("left", 7, 0, 3)
	local found = {}
	for i, border in ipairs({
		thinNode.border,
		(7 - builtInLine:GetHeight()) / 2,
		(7 - customLine:GetHeight()) / 2,
		rawget(thinNode.icon --[[@as table]], "__backdrop").edgeSize,
	}) do
		found[i] = math.floor(border / thinner * 1000 + 0.5) / 1000
	end
	check("On a bar barely higher than its borders, its lines and its icon go by the thinner border that it is drawn with", table.concat(found, " ") == "1 1 1 1", table.concat(found, " "))
	for key in pairs(barGroups.barKeyToRoot) do
		local barSettings = Bar:GetBarSettings(layoutSettings, key)
		if barSettings ~= nil then
			barSettings.width, barSettings.height, barSettings.border, barSettings.collapseBorderWidth = 60, 7, 3, true
			if barSettings.icon ~= nil then
				barSettings.icon.collapseBorderWidth = true
			end
		end
	end
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	---Segments with less than a pixel of fill between the borders on two of their sides.
	---@param key string
	---@param side "width"|"height" # The one between those two
	---@return string?
	local function FindLostFill(key, side)
		local node = barGroups[key] ~= nil and barGroups[key]:GetNode(1) or nil
		if node ~= nil and (node[side] - 2 * node.border) * PixelsPerUnit() < 0.99 then
			return ("%s has no fill at a %s of %g with borders of %g"):format(key, side, node[side], node.border)
		end
		return nil
	end
	uneven = FindUnevenBorder() or FindLostFill("secondary", "height") or FindLostFill("totems", "height")
	check("and so do its segments and the icon beside it", uneven == nil, uneven)
	-- How long other bars take a row for, whose segments share the thinner border: thin itself, or as thin or thick as its bar.
	local thinRow, thinSettings, thinAnchor = barGroups.secondary, Bar:GetBarSettings(layoutSettings, "secondary"), Bar:GetBarAnchor(layoutSettings, "secondary")
	if thinRow ~= nil and thinRow.nodeCount > 1 and thinSettings ~= nil and thinAnchor ~= nil then
		local target, ownKey, miscounted = Bar:GetBarSettings(layoutSettings, "targetCastbar"), thinAnchor.barKey, nil
		thinAnchor.barKey, target.icon.enabled = "targetCastbar", false
		for _, direction in ipairs({ "leftRight", "topBottom" }) do
			local isVertical = direction == "topBottom"
			for _, across in ipairs({ { 7 }, { 7, 40 }, { 40, 7 } }) do
				local own, matched = across[1], across[2]
				thinSettings.growthDirection, thinSettings.width, thinSettings.height = direction, isVertical and own or 60, isVertical and 60 or own
				target.width, target.height = matched or 60, matched or 60
				thinAnchor.matchWidth, thinAnchor.matchHeight = isVertical and matched ~= nil, not isVertical and matched ~= nil
				Bar:ApplyBarGroupsLayout(settings, barGroups)
				local drawn, counted = GetRowLengths(isVertical)
				miscounted = math.abs(counted - drawn) > 1e-6 and ("%s, %d thick on one of %s: %g for %g"):format(direction, own, tostring(matched), counted, drawn) or miscounted
			end
		end
		thinAnchor.barKey = ownKey
		check("and its row counts as long as it is drawn", miscounted == nil, miscounted)
	end
	---Lays out rows of thin segments, each with a size of its own or sharing the length of their row.
	---@param direction trbFillDirection
	---@param length number # Of one segment
	---@param border number
	---@param isMatched boolean
	local function LayOutThinRows(direction, length, border, isMatched)
		local isVertical = direction == "topBottom"
		for _, key in ipairs({ "secondary", "totems" }) do
			local group, barSettings, anchor = barGroups[key], Bar:GetBarSettings(layoutSettings, key), Bar:GetBarAnchor(layoutSettings, key)
			if group ~= nil and barSettings ~= nil and anchor ~= nil then
				local rowLength = group.nodeCount * length - (group.nodeCount - 1) * border
				-- The Totems bar's length is its whole row's.
				local configured = key == "totems" and rowLength or length
				barSettings.width, barSettings.height = isVertical and 60 or configured, isVertical and configured or 60
				barSettings.growthDirection, barSettings.border = direction, border
				anchor.matchWidth, anchor.matchHeight = false, false
				if barSettings.icon ~= nil then
					barSettings.icon.enabled = false
				end
				if isMatched and key == "secondary" then
					-- The target's cast bar takes its size from no other bar.
					local target = Bar:GetBarSettings(layoutSettings, "targetCastbar")
					target.width, target.height, target.icon.enabled = rowLength, rowLength, false
					anchor.barKey, anchor.matchWidth, anchor.matchHeight = "targetCastbar", not isVertical, isVertical
				end
			end
		end
		Bar:ApplyBarGroupsLayout(settings, barGroups)
	end
	-- Each one's length and border. Where they share the length of their row, what the thinner overlap takes from the last three
	-- would change which border each gets on its own. The very last has less than a pixel left for its fill.
	for _, size in ipairs({ { 7, 3 }, { 6.3, 3 }, { 4.35, 2 }, { 6, 3, true } }) do
		for _, direction in ipairs({ "topBottom", "leftRight" }) do
			for _, isMatched in ipairs({ false, true }) do
				LayOutThinRows(direction, size[1], size[2], isMatched)
				uneven = FindUnevenBorder() or uneven
				if not size[3] then
					local side = direction == "topBottom" and "height" or "width"
					uneven = FindLostFill("secondary", side) or FindLostFill("totems", side) or uneven
				end
			end
		end
	end
	check("also segments that are as thin along their row", uneven == nil, uneven)
	local totems, totemSettings = barGroups.totems, Bar:GetBarSettings(layoutSettings, "totems")
	if totems ~= nil and totemSettings ~= nil then
		-- Each a bar of 7 beside an icon of 20, and wide enough with it for the border that they share.
		totemSettings.width, totemSettings.height, totemSettings.border = totems.nodeCount * 27 - (totems.nodeCount - 1) * 3, 20, 3
		totemSettings.icon.enabled, totemSettings.icon.side, totemSettings.icon.collapseBorderWidth, totemSettings.icon.spacing = true, "left", false, 0
		Bar:ApplyBarGroupsLayout(settings, barGroups)
		uneven = FindLostFill("totems", "width")
		check("and a totem's bar that is as thin beside its icon", uneven == nil, uneven)
	end

	-- The outline around the bar last clicked in Preview Mode: 2 units thick, 3 from the bar.
	TRB.Functions.Preview:SetActive(true)
	stubs.fireEvents("TRB_DRAIN", ctx.addonName)
	local handle = nil
	for _, handler in ipairs(parity.ScriptsOf("Preview.lua", "OnMouseDown")) do
		handle = rawget(handler.frame, "barKey") == "primary" and handler or handle
	end
	---How many pixels a frame reaches past another on each side, then another size in pixels.
	---@param outer table
	---@param inner table
	---@param size number? # In UI units
	---@return string
	local function GetMargins(outer, inner, size)
		local left, bottom, width, height = GetRect(outer)
		local innerLeft, innerBottom, innerWidth, innerHeight = GetRect(inner)
		local sizes = { innerLeft - left, innerBottom - bottom, left + width - innerLeft - innerWidth, bottom + height - innerBottom - innerHeight, size }
		for i, margin in ipairs(sizes) do
			sizes[i] = math.floor(margin * PixelsPerUnit() * 1000 + 0.5) / 1000
		end
		return table.concat(sizes, " ")
	end
	---Clicks the main bar and measures its outline in pixels.
	---@return string
	local function GetOutline()
		if handle == nil then
			return "no handle"
		end
		handle.script(handle.frame)
		for _, frame in ipairs(desktop.__harness.frames) do
			local backdrop = frame:GetParent() == handle.frame and rawget(frame, "__backdrop") or nil
			if backdrop ~= nil then
				return GetMargins(frame, handle.frame, backdrop.edgeSize)
			end
		end
		return "no outline"
	end
	local outline = GetOutline()
	check("Preview Mode's outline is whole pixels, as far from the bar on every side", outline == "4 4 4 4 2", outline)
	SetScale(1440, 0.9)
	outline = GetOutline()
	check("and a click at a new scale draws it for that one", outline == "5 5 5 5 3", outline)

	-- Pixel Glow, whose lines the library puts at whole units of the frame that it is given.
	local Glow, customGlow = TRB.Functions.Glow, TRB.Details.addonData.libs.CustomGlow
	local started, starts, stoppedOn = {}, 0, nil
	customGlow.PixelGlow_Start = function(frame, _, _, _, length, thickness, xOffset, yOffset, _, key)
		started, starts = { frame, length or "automatic", thickness, xOffset, yOffset }, starts + 1
		-- The library makes what cuts the corners and the backing border on UIParent, and shows the second once the bar has a size.
		local glowFrame = CreateFrame("Frame", nil, frame)
		glowFrame:SetAllPoints(frame)
		glowFrame.masks = { desktop.UIParent:CreateMaskTexture(), desktop.UIParent:CreateMaskTexture() }
		for i, mask in ipairs(glowFrame.masks) do
			local inset = thickness + i - 1
			mask:SetPoint("TOPLEFT", glowFrame, "TOPLEFT", inset, -inset)
			mask:SetPoint("BOTTOMRIGHT", glowFrame, "BOTTOMRIGHT", -inset, inset)
			mask:SetShown(i == 1)
		end
		frame["_PixelGlow" .. key] = glowFrame
	end
	customGlow.PixelGlow_Stop = function(frame) stoppedOn = frame end
	local glow = Glow:DefaultGlow("pixelSizes")
	Glow:GetAll().pixelSizes = glow
	-- No bar of the addon's, whose updates would stop it.
	local glowing = CreateFrame("Frame", nil, primary.frame)
	glowing:SetPoint("BOTTOMLEFT", primary.frame, "BOTTOMLEFT", 5, 7)
	glowing:SetSize(240, 30)
	local cuts = {}
	---What the library is given for a glow.
	---@param length number
	---@return string
	local function GetGlow(length)
		glow.thickness, glow.length, glow.xOffset, glow.yOffset = 3, length, 2, -1
		starts = 0
		Glow:Apply(glowing, glow)
		Glow:Apply(glowing, glow)
		local left, bottom, width, height = GetRect(started[1])
		local barLeft, barBottom, barWidth, barHeight = GetRect(glowing)
		local isOnBar = left == barLeft and bottom == barBottom and width == barWidth and height == barHeight and started[1]:GetFrameLevel() == glowing:GetFrameLevel()
		local glowFrame = started[1]["_PixelGlow" .. glow.guid]
		for _, mask in ipairs(glowFrame.masks) do
			cuts[#cuts + 1] = mask:IsShown() and GetMargins(glowFrame, mask) or "hidden"
		end
		return ("%d of %.3f pixels %s the bar: %s long, %s thick, %s and %s out"):format(starts, (rawget(started[1], "__scale") or 0) * PixelsPerUnit(), isOnBar and "on" or "off", unpack(started, 2))
	end
	SetScale(1440, 0.64)
	local glows = { GetGlow(10), GetGlow(0) }
	SetScale(1440, 0.9)
	glows[3] = GetGlow(0)
	-- 0.9 pixels per unit, where 3 of them come back from units as a hair less.
	SetScale(1080, 0.64)
	glows[4] = GetGlow(10)
	check("Pixel Glow is drawn on its bar in whole pixels, and only started again for a new scale", table.concat(glows, "; ") == "1 of 1.000 pixels on the bar: 12 long, 4 thick, 2 and -1 out"
		.. "; 1 of 1.000 pixels on the bar: automatic long, 4 thick, 2 and -1 out; 1 of 1.000 pixels on the bar: automatic long, 5 thick, 3 and -2 out"
		.. "; 1 of 1.000 pixels on the bar: 9 long, 3 thick, 2 and -1 out", table.concat(glows, "; "))
	check("and its corners are as thick as its lines on every side, with its backing border a pixel wider", table.concat(cuts, ", ")
		== "4 4 4 4, 5 5 5 5, 4 4 4 4, 5 5 5 5, 5 5 5 5, 6 6 6 6, 3 3 3 3, 4 4 4 4", table.concat(cuts, ", "))
	Glow:Clear(glowing)
	check("and is stopped where it runs", stoppedOn == started[1] and glowing.trbGlows == nil)
	local resolved = TRB.Data.resolvedIndicators
	Class:TriggerResourceBarUpdates()
	local version = resolved.passVersion
	Class:TriggerResourceBarUpdates()
	local settled = resolved.passVersion
	SetScale(1440, 0.64)
	Class:TriggerResourceBarUpdates()
	check("A new scale has the next update apply every bar's glows again", settled == version and resolved.passVersion > version, version .. ", " .. settled .. ", then " .. resolved.passVersion)

	return errors
end

return hooks
