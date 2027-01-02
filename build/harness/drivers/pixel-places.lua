-- Checks where things are drawn on a bar and beside it: what a cast will cost or gain, a cast bar's lines and zones, icons, the
-- Five Second Rule strip, the Collapsing Star and Ironfur lines, and Preview Mode's outline (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")
local client = desktop.require("drivers.client-pixels")
local world, PixelsPerUnit, IsWhole, GetRect, GetVisibleSpan, GetClips = client.world, client.PixelsPerUnit, client.IsWhole, client.GetRect, client.GetVisibleSpan, client.GetClips

local hooks = {}
-- Seconds on the client's clock.
local now = 1000

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	client.Install()
	desktop.UnitPartialPower = function() return 0 end
	desktop.UnitStagger = function() return 0 end
	desktop.GetTime = function() return now end
	desktop.GetTimePreciseSec = desktop.GetTime
end

-- The News window needs UI that the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
end

---@param direction trbFillDirection
---@return boolean
local function IsVertical(direction)
	return direction == "bottomTop" or direction == "topBottom"
end

---Where something is along a bar, in UI units from the end that the bar fills from.
---@param bar table
---@param frames table[] # What clips it, and the thing itself
---@param direction trbFillDirection
---@return number from
---@return number to
local function GetSpanOn(bar, frames, direction)
	local barLow, barHigh = GetVisibleSpan({ bar }, direction)
	local low, high = GetVisibleSpan(frames, direction)
	if direction == "rightLeft" or direction == "topBottom" then
		return barHigh - high, barHigh - low
	end
	return low - barLow, high - barLow
end

---Whether something is exactly as long across a bar as the space between the bar's borders.
---@param bar table
---@param frames table[]
---@param direction trbFillDirection
---@param border number
---@return boolean
local function FitsAcross(bar, frames, direction, border)
	local across = IsVertical(direction) and "leftRight" or "bottomTop"
	local from, to = GetSpanOn(bar, frames, across)
	local _, size = GetSpanOn(bar, { bar }, across)
	return math.abs(from - border) < 1e-6 and math.abs(size - to - border) < 1e-6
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
	local function Drain()
		stubs.fireEvents("TRB_DRAIN", ctx.addonName)
	end

	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	local Bar, Class = TRB.Functions.Bar, TRB.Functions.Class
	local settings = Class:GetActiveDisplaySettings()
	local barGroups = TRB.Frames.barGroups
	local layoutSettings = Bar:ResolveFormIndependentBarSettings(settings)
	local directions = { "leftRight", "rightLeft", "bottomTop", "topBottom" }
	-- 1.2, 1.21875, and 2.25 pixels per unit, and one below 1.
	local screens = { { 1440, 0.64 }, { 1440, 0.65 }, { 2160, 0.8 }, { 1080, 0.64 } }
	---Lays the bars out for a screen and a scale.
	---@param screen number[]
	---@return string label
	local function LayOut(screen)
		world.screenHeight, world.scale = screen[1], screen[2]
		Bar:ApplyBarGroupsLayout(settings, barGroups)
		Drain()
		return (" at %g pixels per unit"):format(PixelsPerUnit())
	end
	---A bar of the driver's own, drawn at 1 unit per point of its 100.
	---@param name string
	---@return TRB.Classes.BarNode
	local function CreateNode(name)
		local node = TRB.Classes.BarNode:New(desktop.UIParent, name, 1)
		node.frame:SetPoint("BOTTOMLEFT", desktop.UIParent, "BOTTOMLEFT", 0, 0)
		node:SetTextures("fill", "edge", "back")
		node:SetMinMax(0, 100)
		return node
	end

	-- What a cast will cost is drawn over the end of the fill, and what it will gain after it.
	local casting = CreateNode("PixelPlacesCasting")
	local castSettings = { textures = { castingBar = "fill", resourceBar = "fill" }, colors = {} }
	local castColor = { enabled = true, color = "FFFF0000", gradientDirection = "disabled" }
	---@param amount number
	---@param max number? # The bar's own without one
	local function DrawCast(amount, max)
		Bar:UpdateCastingResourceOverlay(casting, TRB.Data.snapshotData, castSettings, amount, max, castColor, castColor)
	end
	-- Each waits a frame off screen once it is made.
	for _, amount in ipairs({ 20, -20 }) do
		DrawCast(amount, 100)
		Drain()
	end
	local opposites = { leftRight = "rightLeft", rightLeft = "leftRight", bottomTop = "topBottom", topBottom = "bottomTop" }
	---A cost or gain that isn't from where the fill ends to where it will end after the cast, between the borders.
	---@param direction trbFillDirection
	---@param length number
	---@param border number
	---@return string?
	local function FindMisplacedCast(direction, length, border)
		local slot, misplaced, max = casting.overlaySlots.casting, nil, 100
		local barFrame = casting.frame --[[@as table]]
		---@param value number
		---@return number # Where the fill of a value ends, as far as the borders leave it visible
		local function GetFillEnd(value)
			if value <= 0 then
				-- The client draws nothing of an empty fill, wherever its edge is.
				return border
			end
			casting:SetValue(value)
			local _, fillEnd = GetSpanOn(barFrame, { barFrame:GetStatusBarTexture() }, direction)
			return math.max(border, math.min(fillEnd, length - border))
		end
		---@param value number
		---@param amount number
		---@param how string
		local function CheckCast(value, amount, how)
			local overlay = amount > 0 and slot.appendedOverlayFrame or slot.insetOverlayFrame --[[@as table]]
			local frames = GetClips(overlay:GetStatusBarTexture(), barFrame)
			local drawnFrom, drawnTo = GetSpanOn(barFrame, frames, direction)
			local after, now = GetFillEnd(math.min(value + amount, max)), GetFillEnd(value)
			local from, to = math.min(after, now), math.max(after, now)
			local isRight = math.abs(drawnFrom - from) < 1e-6 and math.abs(drawnTo - to) < 1e-6 and FitsAcross(barFrame, frames, direction, border)
			-- Between the same two places nothing shows.
			if not isRight and (to - from > 1e-6 or drawnTo - drawnFrom > 1e-6) then
				misplaced = ("%s, %g long with a border of %g, %g filled: %+g%s from %g to %g instead of %g to %g"):format(direction, length, border, value, amount, how, drawnFrom, drawnTo, from, to)
			elseif rawget(slot.castProbeFrame, "__alpha") ~= 0 then
				misplaced = "what it is measured with shows"
			end
		end
		---Turns the bar, as the options can while a cast is drawn.
		---@param newDirection trbFillDirection
		---@param newLength number
		---@param newBorder number
		local function Turn(newDirection, newLength, newBorder)
			local across = newLength == 20 and 300 or 20
			direction, length = newDirection, newLength
			casting:SetFillDirection(direction)
			casting:SetDimensions(IsVertical(direction) and across or length, IsVertical(direction) and length or across, newBorder)
			border = casting.border
		end
		for _, isUp in ipairs({ false, true }) do
			world.halvesUp = isUp
			for _, value in ipairs({ 0, 7, 23, 41, 80, 93, 100 }) do
				for _, amount in ipairs({ 7, 20, 33, 100, -7, -20, -41 }) do
					-- Nothing is spent from an empty bar.
					if value + amount > value or value > 0 then
						casting:SetValue(value)
						DrawCast(amount, max)
						CheckCast(value, amount, "")
					end
				end
			end
			-- While a cast is drawn, its end moves with the fill.
			for _, amount in ipairs({ 11, -11 }) do
				casting:SetValue(20)
				DrawCast(amount, max)
				for _, value in ipairs({ 31, 54, 13, 77 }) do
					casting:SetValue(value)
					DrawCast(amount, max)
					CheckCast(value, amount, " as the fill moves")
				end
				local ownDirection, ownLength, ownBorder = direction, length, border
				for _, turned in ipairs({ { opposites[direction], 300 / 7, 1 }, { IsVertical(direction) and "rightLeft" or "topBottom", 20, 2 }, { direction, length, border } }) do
					Turn(turned[1], turned[2], turned[3])
					casting:SetValue(77)
					DrawCast(amount, max)
					CheckCast(77, amount, " turned")
				end
				direction, length, border = ownDirection, ownLength, ownBorder
			end
			-- After another cast has ended.
			DrawCast(0, max)
			casting:SetValue(41)
			DrawCast(-13, max)
			CheckCast(41, -13, " after another")
			-- A bar whose maximum the player lowered below the resource's own, the first time in the middle of a cast.
			local resourceMax = TRB.Data.character.maxResource
			TRB.Data.character.maxResource = 120
			max = 60
			local lowered = { bar = {}, maxResource = { enabled = true, value = max / TRB.Data.resourceFactor } }
			for _, amount in ipairs({ -13, 11, 50 }) do
				Bar:SetBarNodePrimaryValue(lowered, "pixelPlacesCasting", casting, 31)
				DrawCast(amount)
				CheckCast(31, amount, " of 60")
			end
			casting:SetMinMax(0, 100)
			max, TRB.Data.character.maxResource = 100, resourceMax
		end
		world.halvesUp = false
		return misplaced
	end

	-- The player's cast bar, drawn from a model filled in by hand.
	local Castbar = TRB.Functions.Castbar
	local castbarSettings, castbarColors = settings.bars.castbar, settings.colors.bars.castbar
	castbarSettings.showTicks, castbarSettings.showEmpowerStages, castbarSettings.showLatency, castbarSettings.showPushback = true, true, true, true
	castbarColors.tick.enabled, castbarColors.latency.enabled, castbarColors.pushback.enabled = true, true, true
	---@param direction trbFillDirection
	---@param border number
	---@return string?
	local function FindMisplacedCastLine(direction, border)
		local node, model, misplaced = Castbar:GetNode(), Castbar:GetModel(), nil
		local barFrame = node.frame --[[@as table]]
		-- As long as the layout draws it: whole pixels, so seldom whole units.
		local length = Bar:RoundToPixels(300)
		node:SetDimensions(IsVertical(direction) and 20 or length, IsVertical(direction) and length or 20, border)
		node:SetFillDirection(direction)
		border = node.border
		local inner = length - 2 * border
		---@param label string
		---@param frame table
		---@param from number
		---@param to number
		local function CheckSpan(label, frame, from, to)
			local drawnFrom, drawnTo = GetSpanOn(barFrame, { frame }, direction)
			if not frame:IsShown() or math.abs(drawnFrom - from) > 1e-6 or math.abs(drawnTo - to) > 1e-6 or not FitsAcross(barFrame, { frame }, direction, border) then
				misplaced = ("%s %s with a border of %g: from %g to %g instead of %g to %g"):format(direction, label, border, drawnFrom, drawnTo, from, to)
			end
		end
		---@param label string
		---@param lines table[]
		---@param fractions number[]
		---@param width number
		local function CheckLines(label, lines, fractions, width)
			local half = Bar:RoundToPixels(width) / 2
			for i, fraction in ipairs(fractions) do
				-- Centered on its time, as far as the borders leave room.
				local center = math.max(border + half, math.min(border + fraction * inner, border + inner - half))
				CheckSpan(label .. " at " .. fraction, lines[i], center - half, center + half)
			end
		end
		model.duration, model.tickInterval, model.latency, model.pushback = 3, 0.5, 0.04, 0.3
		for width = 1, 3 do
			castbarSettings.tickWidth, castbarSettings.tickLatencyWidth = width, false
			local ticks = { 1, 0.83, 0.5, 0.17, 0 }
			model.state, model.ticks = "channel", {}
			for i, fraction in ipairs(ticks) do
				model.ticks[i] = { fraction = fraction }
			end
			Castbar:SetupOverlays(model)
			CheckLines("tick", barFrame.trbCastbarOverlays.ticks, ticks, width)
			model.state, model.empowerStageFractions = "empower", { 0.23, 0.47, 0.71 }
			Castbar:SetupOverlays(model)
			CheckLines("stage", barFrame.trbCastbarOverlays.empower, model.empowerStageFractions, width)
		end
		-- With Latency Width, each mark runs for the latency window, up to the next one and the bar's own end.
		castbarSettings.tickLatencyWidth = true
		local pool = barFrame.trbCastbarOverlays
		for _, latency in ipairs({ 0.04, 0.001 }) do
			model.latency = latency
			-- In whole units first, then the nearest whole pixels.
			local zone = Bar:RoundToPixels(math.max(math.floor(latency / 3 * inner + 0.5), 1))
			local onePixel = Bar:RoundToPixels(1)
			local marks = { 1, 0.83, 0.5, 0.495, 0 }
			model.state, model.ticks = "channel", {}
			for i, fraction in ipairs(marks) do
				model.ticks[i] = { fraction = fraction }
			end
			Castbar:SetupOverlays(model)
			CheckSpan("latency zone of a channel", pool.latency, border, border + zone)
			for i, fraction in ipairs(marks) do
				local from = border + fraction * inner
				local to = math.min(from + zone, border + (marks[i - 1] or 1) * inner)
				if fraction == 1 then
					from = to - onePixel
				end
				CheckSpan("latency mark at " .. fraction, pool.ticks[i], from, math.max(to, from + onePixel))
			end
			model.state = "cast"
			Castbar:SetupOverlays(model)
			CheckSpan("latency zone of a cast", pool.latency, border + inner - zone, border + inner)
			Castbar:UpdatePushbackOverlay(model)
			CheckSpan("pushback", pool.pushback, border + inner - zone - 0.1 * inner, border + inner - zone)
		end
		return misplaced
	end

	-- The target's stage lines, from the client's own stage lengths.
	desktop.UnitExists = function() return true end
	desktop.UnitCastingInfo = function() end
	desktop.UnitChannelInfo = function() return "Cast", "Cast", 136000, now * 1000, (now + 3) * 1000, false, false, 15407, true, 3 end
	local timer = setmetatable({}, { __index = function() return function() return 1 end end })
	desktop.UnitChannelDuration = function() return timer end
	desktop.UnitEmpoweredChannelDuration = function() return timer end
	local stages = nil
	desktop.UnitEmpoweredStagePercentages = function() return stages end
	settings.bars.targetCastbar.showEmpowerStages = true
	settings.displayBar.targetCastbar.neverShow, settings.displayBar.targetCastbar.alwaysShow = false, true
	TRB.Functions.TargetCastbar:Enable()
	---@param direction trbFillDirection
	---@return string?
	local function FindMisplacedTargetLine(direction)
		local node, misplaced = barGroups.targetCastbar:GetNode(1), nil
		local isVertical, length = IsVertical(direction), Bar:RoundToPixels(300)
		node:SetDimensions(isVertical and 20 or length, isVertical and length or 20, 2)
		node:SetFillDirection(direction)
		-- The second has its first and last line at the very ends of the bar.
		for _, lengths in ipairs({ { 0.31, 0.23, 0.17, 0.29 }, { 0.002, 0.5, 0.496, 0.002 } }) do
			stages = lengths
			for width = 1, 3 do
				settings.bars.targetCastbar.empowerStageLineWidth = width
				for _, handler in ipairs(parity.ScriptsOf("TargetCastbar.lua", "OnEvent")) do
					handler.script(handler.frame, "UNIT_SPELLCAST_EMPOWER_START", "target", nil, 15407)
				end
				local half, fraction = Bar:RoundToPixels(width) / 2, 0
				for i = 1, 3 do
					fraction = fraction + lengths[i]
					local line = node.frame.trbTargetStageLines.lines[i]
					local from, to = GetSpanOn(node.frame, { line }, direction)
					-- Centered on its time, as far as the borders leave room.
					local center = math.max(node.border + half, math.min(node.border + fraction * (length - 2 * node.border), length - node.border - half))
					if not line:IsShown() or math.abs(from - center + half) > 1e-6 or math.abs(to - center - half) > 1e-6 or not FitsAcross(node.frame, { line }, direction, node.border) then
						misplaced = ("%s, line %d of %g: from %g to %g around %g"):format(direction, i, width, from, to, center)
					end
				end
			end
		end
		return misplaced
	end

	---An icon that isn't its own gap from its bar, or whose picture covers its border, or a bar with icons that don't fill
	---the room its group keeps for them.
	---@param side trbBarIconSide
	---@return string? misplaced
	---@return integer count # The icons checked
	local function FindMisplacedIcon(side)
		local misplaced, count = nil, 0
		for key in pairs(barGroups.barKeyToRoot) do
			local group, barSettings = barGroups[key], Bar:GetBarSettings(layoutSettings, key)
			local icon = barSettings ~= nil and barSettings.icon or nil --[[@as TRB.Classes.Settings.BarIcon]]
			local box = { math.huge, math.huge, -math.huge, -math.huge }
			for i = 1, group ~= nil and icon ~= nil and group.nodeCount or 0 do
				local node = group:GetNode(i)
				if node.icon ~= nil and node.icon:IsShown() then
					count = count + 1
					local label = ("%s %d, %s"):format(key, i, side)
					local left, bottom, width, height = GetRect(node.frame)
					local iconLeft, iconBottom, iconWidth, iconHeight = GetRect(node.icon)
					local gaps = { left = left - iconLeft - iconWidth, right = iconLeft - left - width, top = iconBottom - bottom - height, bottom = bottom - iconBottom - iconHeight }
					local gap = icon.collapseBorderWidth and -node.border or Bar:RoundToPixels(icon.spacing)
					local offCenter = (side == "left" or side == "right") and iconBottom + iconHeight / 2 - bottom - height / 2 or iconLeft + iconWidth / 2 - left - width / 2
					if math.abs(gaps[side] - gap) > 1e-6 or math.abs(offCenter) > 1e-6 then
						misplaced = ("%s: %g from its bar instead of %g, %g off its middle"):format(label, gaps[side], gap, offCenter)
					end
					local artLeft, artBottom, artWidth, artHeight = GetRect(node.icon.texture)
					for _, inset in ipairs({ artLeft - iconLeft, artBottom - iconBottom, iconLeft + iconWidth - artLeft - artWidth, iconBottom + iconHeight - artBottom - artHeight }) do
						if math.abs(inset - node.border) > 1e-6 then
							misplaced = ("%s: its picture is %g inside a border of %g"):format(label, inset, node.border)
						end
					end
					box[1], box[2] = math.min(box[1], left, iconLeft), math.min(box[2], bottom, iconBottom)
					box[3], box[4] = math.max(box[3], left + width, iconLeft + iconWidth), math.max(box[4], bottom + height, iconBottom + iconHeight)
				end
			end
			-- One hidden for its form or a talent keeps no room.
			if box[1] < box[3] and group.containerFrame:GetWidth() > 1 then
				local left, bottom, width, height = GetRect(group.containerFrame)
				for i, off in ipairs({ box[1] - left, box[2] - bottom, box[3] - left - width, box[4] - bottom - height }) do
					if math.abs(off) > 1e-6 then
						misplaced = ("%s, %s: side %d of its room is off by %g"):format(key, side, i, off)
					end
				end
			end
		end
		return misplaced, count
	end

	-- A bar that never shows keeps no room.
	for key in pairs(barGroups.barKeyToRoot) do
		local visibility = layoutSettings.displayBar[key]
		if visibility ~= nil then
			visibility.neverShow, visibility.alwaysShow = false, true
		end
	end
	local misplacedCast, misplacedLine, misplacedTargetLine, misplacedIcon, iconsChecked = nil, nil, nil, nil, 0
	for _, screen in ipairs(screens) do
		local label = LayOut(screen)
		for _, direction in ipairs(directions) do
			casting:SetFillDirection(direction)
			for border = 0, 3 do
				-- At 150, every other value ends on half a unit.
				for _, length in ipairs({ 300, 150, 181, 300 / 7, 400 / 3 }) do
					casting:SetDimensions(IsVertical(direction) and 20 or length, IsVertical(direction) and length or 20, border)
					local found = FindMisplacedCast(direction, length, casting.border)
					misplacedCast = found ~= nil and found .. label or misplacedCast
				end
				local found = FindMisplacedCastLine(direction, border)
				misplacedLine = found ~= nil and found .. label or misplacedLine
			end
			local found = FindMisplacedTargetLine(direction)
			misplacedTargetLine = found ~= nil and found .. label or misplacedTargetLine
		end
		for _, isShared in ipairs({ false, true }) do
			for _, side in ipairs({ "left", "right", "top", "bottom" }) do
				for key in pairs(barGroups.barKeyToRoot) do
					local barSettings = Bar:GetBarSettings(layoutSettings, key)
					if barSettings ~= nil and barSettings.icon ~= nil then
						barSettings.icon.enabled, barSettings.icon.side, barSettings.icon.spacing, barSettings.icon.collapseBorderWidth = true, side, 3, isShared
					end
				end
				LayOut(screen)
				local found, count = FindMisplacedIcon(side)
				iconsChecked = iconsChecked + count
				misplacedIcon = found ~= nil and found .. label or misplacedIcon
			end
		end
	end
	check("A cast's cost and gain are from where the fill ends to exactly where it will end after the cast, in every direction and at each scale", misplacedCast == nil, misplacedCast)
	check("A cast bar's lines and zones are at their times, between its borders, and a latency mark is as wide as the zone", misplacedLine == nil, misplacedLine)
	check("and the target's stage lines are at theirs", misplacedTargetLine == nil, misplacedTargetLine)
	check("An icon is its own gap from its bar on every side, in the room kept for it, with its picture inside its border", misplacedIcon == nil and iconsChecked > 0, misplacedIcon or "no icons")

	-- The strip inside the border of the bar it hangs on, from the middle of a side and from its corners.
	local strip = settings.bars.fiveSecondRule
	if strip ~= nil and barGroups.fiveSecondRule ~= nil then
		settings.displayBar.fiveSecondRule.neverShow, settings.displayBar.fiveSecondRule.alwaysShow = false, true
		local misplaced, ownBorder = nil, settings.bar.border
		local anchor = Bar:GetBarAnchor(settings, "fiveSecondRule")
		local ownAnchorPoint, ownAttachPoint = anchor.anchorPoint, anchor.attachPoint
		for _, screen in ipairs(screens) do
			for border = 0, 3 do
				for _, point in ipairs({ "TOPRIGHT", "BOTTOMLEFT", "BOTTOM" }) do
					settings.bar.border, anchor.anchorPoint, anchor.attachPoint = border, point, point
					local label = LayOut(screen)
					local node = barGroups.primary:GetNode(1)
					local left, bottom, width, height = GetRect(node.frame)
					local stripLeft, stripBottom, stripWidth, stripHeight = GetRect(barGroups.fiveSecondRule:GetNode(1).frame)
					local fromSide = point == "TOPRIGHT" and bottom + height - stripBottom - stripHeight or stripBottom - bottom
					for _, off in ipairs({ stripLeft - left - node.border, fromSide - node.border, left + width - node.border - stripLeft - stripWidth, stripHeight - Bar:RoundToPixels(strip.height) }) do
						misplaced = math.abs(off) > 1e-6 and ("off by %g at its %s in a border of %g%s"):format(off, point, border, label) or misplaced
					end
				end
			end
		end
		settings.bar.border, anchor.anchorPoint, anchor.attachPoint = ownBorder, ownAnchorPoint, ownAttachPoint
		check("The Five Second Rule strip fills its bar from border to border", misplaced == nil, misplaced)
	end

	-- The outline around the bar last clicked in Preview Mode.
	LayOut(screens[1])
	local Preview = TRB.Functions.Preview
	Preview:SetActive(true)
	Drain()
	local handles = {}
	for _, handler in ipairs(parity.ScriptsOf("Preview.lua", "OnMouseDown")) do
		handles[rawget(handler.frame, "barKey") or ""] = handler
	end
	---Clicks a bar and looks for the outline.
	---@param barKey string
	---@return string # How far it is from each side of the bar, in pixels, and its color
	local function GetOutline(barKey)
		handles[barKey].script(handles[barKey].frame)
		for _, frame in ipairs(desktop.__harness.frames) do
			local backdrop = rawget(frame, "__backdrop")
			if backdrop ~= nil and rawget(frame:GetParent() or {}, "barKey") ~= nil and frame:IsShown() then
				local left, bottom, width, height = GetRect(frame)
				local barLeft, barBottom, barWidth, barHeight = GetRect(handles[barKey].frame)
				local sides = { barLeft - left, barBottom - bottom, left + width - barLeft - barWidth, bottom + height - barBottom - barHeight }
				for i, side in ipairs(sides) do
					sides[i] = math.floor(side * PixelsPerUnit() * 1000 + 0.5) / 1000
				end
				return table.concat(sides, " ") .. ", " .. table.concat({ frame:GetBackdropBorderColor() }, " ")
			end
		end
		return "no outline"
	end
	local outline = GetOutline("primary")
	check("Preview Mode's outline is gold, as far from the bar on every side", outline == "4 4 4 4, 1 0.82 0 1", outline)
	outline = GetOutline("health")
	check("and goes to the next bar that is clicked", outline == "4 4 4 4, 1 0.82 0 1", outline)
	Preview:SetActive(false)
	Drain()
	Preview:SetActive(true)
	Drain()
	outline = GetOutline("primary")
	check("also once Preview Mode was closed and opened again", outline == "4 4 4 4, 1 0.82 0 1", outline)
	Preview:SetActive(false)
	Drain()

	if TRB.Flavor.id == "mainline" and ctx.classId == 8 then
		-- Fire Blast's row, which an update lays out on its own when it finds another number of charges.
		desktop.GetSpecialization = function() return 2 end
		desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
		stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
		Drain()
		settings, barGroups = Class:GetActiveDisplaySettings(), TRB.Frames.barGroups
		local group, cooldown = barGroups.secondary, TRB.Data.snapshotData.snapshots[TRB.Data.spellsData.spells.fireBlast.id].cooldown
		settings.displayBar.secondary.neverShow, settings.displayBar.secondary.alwaysShow = false, true
		---@return string
		local function GetRow()
			local places = { group.nodeCount }
			for i = 1, group.nodeCount do
				local left, bottom, width, height = GetRect(group.nodes[i].frame)
				places[i + 1] = left ~= nil and ("%g %g %g %g"):format(left, bottom, width, height) or "nowhere"
			end
			return table.concat(places, ", ")
		end
		local moved = nil
		for _, direction in ipairs(directions) do
			settings.comboPoints.growthDirection = direction
			Bar:ApplyBarGroupsLayout(settings, barGroups)
			for _, count in ipairs({ 3, 1, 2 }) do
				desktop.C_Spell.GetSpellCharges = function()
					return { currentCharges = count, maxCharges = count, cooldownStartTime = 0, cooldownDuration = 0, chargeModRate = 1 }
				end
				cooldown:Refresh(true)
				TRB.Data.snapshotData.attributes.isTracking = true
				Class:TriggerResourceBarUpdates()
				local updated = GetRow()
				Bar:ApplyBarGroupsLayout(settings, barGroups)
				moved = (group.nodeCount ~= count or updated ~= GetRow()) and ("%s, %d charges: %s instead of %s"):format(direction, count, updated, GetRow()) or moved
			end
		end
		check("An update that finds another number of Fire Blast charges lays their row out as a layout pass does", moved == nil, moved)
	end

	if TRB.Flavor.id ~= "mainline" or (ctx.classId ~= 11 and ctx.classId ~= 12) then
		return errors
	end

	-- Guardian and Devourer, whose lines are placed by code of their own.
	desktop.GetSpecialization = function() return 3 end
	desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
	desktop.GetShapeshiftFormID = function() return 5 end
	TRB.Classes.Talents.IsTalentActive = function() return true end
	stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED,UPDATE_SHAPESHIFT_FORM", ctx.addonName)
	Drain()
	settings, barGroups = Class:GetActiveDisplaySettings(), TRB.Frames.barGroups

	if ctx.classId == 12 then
		-- Collapsing Star: a line on the Soul Fragments bar that shows during Void Metamorphosis.
		settings.displayBar.secondary.neverShow, settings.displayBar.secondary.alwaysShow = false, true
		local fragments, entry = settings.comboPoints, settings.thresholds.thresholdDictionary.collapsingStarThreshold
		local spells, snapshots = TRB.Data.spellsData.spells, TRB.Data.snapshotData.snapshots
		local metamorphosis = snapshots[spells.metamorphosis.id].buff
		---@param isActive boolean
		---@return table line
		---@return TRB.Classes.BarNode node
		local function DrawStar(isActive)
			TRB.Data.snapshotData.attributes.isTracking, metamorphosis.isActive = true, isActive
			TRB.Functions.BarVisibility:MarkDirty()
			Class:TriggerResourceBarUpdates()
			local node = barGroups.secondary:GetNode(1)
			return node:GetThresholds()[1], node
		end
		local misplaced, linesChecked = nil, 0
		entry.enabled, settings.bar.border, settings.bar.fillDirection, settings.thresholds.properties.width = true, 1, "leftRight", 2
		fragments.anchor.matchWidth, fragments.anchor.matchHeight, fragments.border = false, false, 3
		for _, screen in ipairs(screens) do
			for _, direction in ipairs(directions) do
				fragments.fillDirection = direction
				fragments.width, fragments.height = IsVertical(direction) and 24 or 360, IsVertical(direction) and 360 or 24
				-- With the shared width and overlap, as its own are off, and with its own.
				for _, line in ipairs({ { enabled = false, width = 5, overlapBorder = true }, { enabled = true, width = 6, overlapBorder = true }, { enabled = true, width = 1, overlapBorder = false } }) do
					for _, isOverlapping in ipairs({ false, true }) do
						entry.line, settings.thresholds.properties.overlapBorder = line, isOverlapping
						local label = LayOut(screen)
						local star, node = DrawStar(true)
						node:SetValue(spells.collapsingStarThreshold.resource)
						local _, fillEnd = GetSpanOn(node.frame, { node.frame:GetStatusBarTexture() }, direction)
						local from, to = GetSpanOn(node.frame, { star }, direction)
						local width, overlaps = line.enabled and line.width or 2, isOverlapping
						if line.enabled then
							overlaps = line.overlapBorder --[[@as boolean]]
						end
						linesChecked = linesChecked + 1
						if not star:IsShown() or math.abs(to - from - Bar:RoundToPixels(width)) > 1e-6 or fillEnd < from - 1e-6 or fillEnd > to + 1e-6
							or not FitsAcross(node.frame, { star }, direction, overlaps and 0 or node.border) then
							misplaced = ("%s, %g wide, %s the border: from %g to %g for a fill to %g%s"):format(direction, width, overlaps and "over" or "inside", from, to, fillEnd, label)
						end
					end
				end
			end
		end
		check("The Collapsing Star line is on its own value, as wide as its own setting, and inside its own bar's border", misplaced == nil and linesChecked > 0, misplaced)
		local shown = {}
		---@param words string
		---@param isActive boolean
		local function Note(words, isActive)
			shown[#shown + 1] = words .. " " .. tostring(DrawStar(isActive):IsShown())
		end
		Note("during Metamorphosis", true)
		Note("after it", false)
		Note("during the next", true)
		entry.enabled = false
		Note("turned off", true)
		-- The options redraw every line, which shows it again until the next update.
		TRB.Functions.Threshold:RedrawThresholdLines()
		Note("redrawn", true)
		entry.enabled = true
		Note("turned on", true)
		check("and it shows only during Metamorphosis and while it is on", table.concat(shown, ", ") == "during Metamorphosis true, after it false, during the next true, turned off false, redrawn false, turned on true", table.concat(shown, ", "))
		shown = {}
		local star = snapshots[spells.collapsingStar.id].buff
		entry.colors = { over = { mode = "hidden" }, under = { mode = "shared" } }
		star.applications = 1
		Note("below its value", true)
		star.applications = spells.collapsingStarThreshold.resource
		Note("at it, where it is set to hide", true)
		star.applications = 0
		Note("below it again", true)
		TRB.Classes.Talents.IsTalentActive = function() return false end
		Note("without its talent", true)
		check("and only on the side of its value where its color isn't set to hide, and with its talent", table.concat(shown, ", ") == "below its value true, at it, where it is set to hide false, below it again true, without its talent false", table.concat(shown, ", "))
		return errors
	end

	-- Ironfur: the newest application's line rides the end of the fill, and the others follow by the time between them.
	settings.displayBar.ironfur.neverShow, settings.displayBar.ironfur.alwaysShow = false, true
	local ironfurSettings, ironfur = settings.bars.ironfur, TRB.Data.spellsData.spells.ironfur
	local misplaced, linesChecked = nil, 0
	for _, screen in ipairs(screens) do
		for _, direction in ipairs(directions) do
			ironfurSettings.fillDirection = direction
			ironfurSettings.width, ironfurSettings.height = IsVertical(direction) and 20 or 300, IsVertical(direction) and 300 or 20
			for width = 1, 3 do
				settings.thresholds.properties.width = width
				local label = LayOut(screen)
				local node = barGroups.ironfur:GetNode(1)
				local _, length = GetSpanOn(node.frame, { node.frame }, direction)
				-- Two applications 2 seconds apart, from the cast of the second until the first runs out.
				stubs.fireEventWith("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", ironfur.id)
				now = now + 2
				stubs.fireEventWith("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", ironfur.id)
				local buff, barMax = TRB.Data.snapshotData.snapshots[ironfur.id].buff, TRB.Data.snapshotData.attributes.ironfurBarMax
				for _ = 1, 40 do
					TRB.Data.snapshotData.attributes.isTracking = true
					Class:TriggerResourceBarUpdates()
					-- The client's own timer drains the fill.
					node:SetMinMax(0, 1)
					node:SetValue(buff:GetRemainingTime(now) / barMax)
					local stacks = buff.independentStacks
					for i, endTime in ipairs(stacks) do
						local line = node:GetThresholds()[i]
						local from, to = GetSpanOn(node.frame, { line }, direction)
						local due = math.min((stacks[#stacks] - now) / barMax * length, length - node.border) - (stacks[#stacks] - endTime) / barMax * length
						linesChecked = linesChecked + 1
						-- Half a unit for the client's rounding of the fill, and half for closing the seam to it.
						if not line:IsShown() or to > length - node.border + 0.5 + 1e-6 or math.abs(to - due) > 1 + 1e-6 or not IsWhole(to - from) then
							misplaced = ("%s, %g wide, %g seconds left: from %g to %g for %g of %g%s"):format(direction, width, endTime - now, from, to, due, length, label)
						end
					end
					now = now + 0.11
				end
				now = now + 60
				Class:TriggerResourceBarUpdates()
			end
		end
	end
	check("Ironfur's lines are at their time left, whole pixels wide, and at most half a unit over the border at the end", misplaced == nil and linesChecked > 1000, misplaced or linesChecked)

	return errors
end

return hooks
