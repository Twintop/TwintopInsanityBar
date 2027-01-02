local _, TRB = ...
-- Inside the 20Hz tick these reuse player/pet curve results until the next power or health event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent
TRB.Functions = TRB.Functions or {}
TRB.Functions.Bar = {}

-- Node keys by prefix and index (nodeKeys.comboPoint[3] is "comboPoint3"), so tick loops read a string instead of building one.
---@type table<string, table<integer, string>>
TRB.Functions.Bar.nodeKeys = setmetatable({}, {
	__index = function(byPrefix, prefix)
		local keys = setmetatable({}, {
			__index = function(byIndex, index)
				local key = prefix .. index
				byIndex[index] = key
				return key
			end
		})
		byPrefix[prefix] = keys
		return keys
	end
})

local renderTransitionState = {
	active = true,
	token = 0,
	reason = "init",
	defaultDelay = 0.6
}

---Sets the alpha (opacity) of all bar groups and legacy bar container frames
---@param alpha number The alpha value to apply (0 = fully transparent, 1 = fully opaque)
local function SetBarGroupsAlpha(alpha)
	local barGroups = TRB.Frames.barGroups
	if not barGroups then
		return
	end

	for _, group in pairs(barGroups) do
		if type(group) == "table" and group.SetAlpha then
			group:SetAlpha(alpha)
			-- Sync fade state so the visibility system doesn't conflict
			if group.currentAlpha ~= nil then
				group.currentAlpha = alpha
				group.targetAlpha = alpha
			end
		elseif type(group) == "table" and group.GetContainerFrame then
			local container = group:GetContainerFrame()
			if container and container.SetAlpha then
				container:SetAlpha(alpha)
			end
		end
	end

	-- Also handle legacy frames just in case
	if TRB.Frames.barContainerFrame then
		TRB.Frames.barContainerFrame:SetAlpha(alpha)
	end
	if TRB.Frames.resource2ContainerFrame then
		TRB.Frames.resource2ContainerFrame:SetAlpha(alpha)
	end
end

-- Initialize transition state early to prevent flash on load
-- We'll clear this after a safe delay
C_Timer.After(10, function()
	if renderTransitionState.active and renderTransitionState.reason == "init" then
		TRB.Functions.Bar:EndRenderTransition("init:timeout")
	end
end)

---Hides all bar groups, legacy frames, and bar text, and sets isTracking to false
local function HideAllBarGroupsAndBarText()
	local barGroups = TRB.Frames.barGroups

	if barGroups then
		for _, group in pairs(barGroups) do
			if type(group) == "table" and group.Hide then
				group:Hide()
			end
		end
	end

	-- Brutally hide legacy frames
	if TRB.Frames.barContainerFrame then
		TRB.Frames.barContainerFrame:Hide()
	end
	if TRB.Frames.resource2ContainerFrame then
		TRB.Frames.resource2ContainerFrame:Hide()
	end

	if TRB.Data.snapshotData and TRB.Data.snapshotData.attributes then
		TRB.Data.snapshotData.attributes.isTracking = false
		TRB.Functions.Color:ClearResolvedText()
	end

	if TRB.Data.specCache and TRB.Data.character and TRB.Data.character.compositeKey then
		local specCacheEntry = TRB.Data.specCache[TRB.Data.character.compositeKey]
		if specCacheEntry and specCacheEntry.settings then
			TRB.Functions.BarText:Hide(specCacheEntry.settings)
		end
	end
end

---Builds a map from barKey to its root barKey by traversing a forest
---@param forest table<string, table> # Forest from BuildAnchorForest
---@return table<string, string> # Map of barKey -> rootBarKey
local function BuildBarKeyToRootMap(forest)
	local map = {}
	local function traverse(node, rootKey)
		map[node.barKey] = rootKey
		if node.children then
			for _, child in ipairs(node.children) do
				traverse(child, rootKey)
			end
		end
	end
	for rootKey, rootNode in pairs(forest) do
		traverse(rootNode, rootKey)
	end
	return map
end

---Builds a map from barKey to its effective parent barKey in the current forest.
---Root nodes are omitted (no parent).
---@param forest table<string, table>
---@return table<string, string>
local function BuildEffectiveParentMap(forest)
	local parentMap = {}
	local function traverse(node, parentKey)
		if parentKey ~= nil then
			parentMap[node.barKey] = parentKey
		end
		if node.children then
			for _, child in ipairs(node.children) do
				traverse(child, node.barKey)
			end
		end
	end
	for _, rootNode in pairs(forest) do
		traverse(rootNode, nil)
	end
	return parentMap
end

---Builds a map from barKey to its depth in the current anchor forest.
---Tree roots are depth 0; every step down an anchor chain adds 1.
---@param forest table<string, table>
---@return table<string, integer>
local function BuildBarDepthMap(forest)
	local depthMap = {}
	local function traverse(node, depth)
		depthMap[node.barKey] = depth
		if node.children then
			for _, child in ipairs(node.children) do
				traverse(child, depth + 1)
			end
		end
	end
	for _, rootNode in pairs(forest) do
		traverse(rootNode, 0)
	end
	return depthMap
end

---Resolves the frame level for a bar from its depth in the anchor forest, so that a bar always
---layers above the bar it is anchored to. Depths are cached on barGroups by ApplyBarGroupsLayout.
---@param barKey string # "primary", "secondary", "health", or a BarTypeRegistry key
---@return integer
function TRB.Functions.Bar:GetBarFrameLevel(barKey)
	local frameLevels = TRB.Data.constants.frameLevels
	local barGroups = TRB.Frames.barGroups
	local depth = barGroups and barGroups.barDepths and barGroups.barDepths[barKey]
	if depth == nil then
		-- Appearance passes can run before the first layout pass has built the forest. Fall back to
		-- the default anchor topology every bar ships with: anchored to primary, which is the root.
		depth = (barKey == "primary") and 0 or 1
	end
	return frameLevels.bar + (depth * frameLevels.barDepthStride)
end

---Computes the width of each Combo Point node
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@return number
local function GetComboPointNodeWidth(settings)
	if settings.comboPoints ~= nil and TRB.Data.character.maxResource2 ~= nil and TRB.Data.character.maxResource2 > 0 then
		if settings.comboPoints.fullWidth then
			local nodes = TRB.Data.character.maxResource2
			local nodeSpacing = settings.comboPoints.spacing + settings.comboPoints.border * 2
			local width = ((settings.bar.width - ((nodes - 1) * (nodeSpacing - settings.comboPoints.border * 2))) / nodes)
			return width
		else
			return settings.comboPoints.width
		end
	end
	return 0
end

-- Screen pixels per UI unit: nil until a size or a layout pass first needs it, and read again by every layout pass.
---@type number?
local pixelsPerUnit = nil
-- Rounded sizes by configured size, kept while the scale holds.
---@type table<number|string, number>
local roundedSizes = {}

---@return number
local function ReadPixelsPerUnit()
	local _, screenHeight = GetPhysicalScreenSize()
	-- It reads 0 while the display mode changes.
	if screenHeight == 0 then
		return pixelsPerUnit or 1
	end
	return screenHeight / 768 * UIParent:GetEffectiveScale()
end

---Rounds a width, height, border, line, gap, or offset to whole screen pixels. The client rounds each edge on its own, so
---any other size comes out a pixel larger in some places than in others.
---@param size number|string|nil # Configured size in UI units; anything but 0 is always at least one pixel
---@return number # In UI units
function TRB.Functions.Bar:RoundToPixels(size)
	size = size or 0
	local rounded = roundedSizes[size]
	if rounded == nil then
		pixelsPerUnit = pixelsPerUnit or ReadPixelsPerUnit()
		local units = tonumber(size) or 0
		rounded = math.max(math.floor(math.abs(units) * pixelsPerUnit + 0.5), 1) / pixelsPerUnit
		if units == 0 then
			rounded = 0
		elseif units < 0 then
			rounded = -rounded
		end
		roundedSizes[size] = rounded
	end
	return rounded
end

---@return number # How long one screen pixel is, in UI units
function TRB.Functions.Bar:GetPixelSize()
	pixelsPerUnit = pixelsPerUnit or ReadPixelsPerUnit()
	return 1 / pixelsPerUnit
end

---Returns the border of a bar, or of its icon, as it is drawn. On a bar barely higher than its two borders, rounding them
---up would leave no pixel for the fill, so there they are one pixel thinner.
---@param border number|string # Configured size
---@param width number # As drawn
---@param height number
---@return number # In UI units
function TRB.Functions.Bar:GetDrawnBorder(border, width, height)
	local drawnBorder = self:RoundToPixels(border)
	local pixel = 1 / (pixelsPerUnit or 1)
	local room = math.min(width, height)
	-- To a hundredth of a pixel, as a scale is rarely exact, and neither is a size read from a frame.
	local isFillHidden = room - 2 * drawnBorder < 0.99 * pixel
	if isFillHidden and drawnBorder > 1.01 * pixel and room > 2 * (tonumber(border) or 0) + 0.01 * pixel then
		drawnBorder = drawnBorder - pixel
	end
	return drawnBorder
end

---Returns the space between two bars or segments as it is drawn. An overlap is a shared border, so it is as thin as theirs.
---@param spacing number # Configured size; negative to overlap
---@param width number # Of the smaller one
---@param height number
---@return number # In UI units
function TRB.Functions.Bar:GetDrawnSpacing(spacing, width, height)
	if spacing < 0 then
		return -self:GetDrawnBorder(-spacing, width, height)
	end
	return self:RoundToPixels(spacing)
end

---Returns how the segments of a row are drawn. With a size of their own they are whole pixels, so they all look the same.
---Where they share the length of the row, they take what rounding the space between them changes, so the row stays as long.
---@param length number? # Of the whole row, as drawn, if they share it
---@param size number? # Configured size of a full segment, if they don't
---@param spacing number # Configured size; negative to overlap
---@param gaps integer
---@param units number # How many full segments long the row is without its gaps
---@param cross number # The segments' size across the row, as drawn
---@param border number? # Configured size
---@return number drawnSpacing # In UI units
---@return number extent # Of a full segment
---@return number? sharedBorder # The border that they overlap by, as drawn, if they share one
function TRB.Functions.Bar:GetDrawnSegments(length, size, spacing, gaps, units, cross, border)
	local extent = length ~= nil and (length - gaps * self:RoundToPixels(spacing)) / units or self:RoundToPixels(size)
	local drawnSpacing = self:GetDrawnSpacing(spacing, extent, cross)
	if length ~= nil then
		extent = (length - gaps * drawnSpacing) / units
	end
	local isShared = spacing < 0 and spacing == -(border or 0)
	return drawnSpacing, extent, isShared and -drawnSpacing or nil
end

---@param size number
---@return number size # As configured
---@return number drawnSize # In whole screen pixels
local function GetSizes(size)
	return size, TRB.Functions.Bar:RoundToPixels(size)
end

---@type (fun())[]
local scaleListeners = {}

---Calls `listener()` after every change of the UI scale, for whatever RoundToPixels sizes outside the bars.
---@param listener fun()
function TRB.Functions.Bar:AddScaleListener(listener)
	scaleListeners[#scaleListeners + 1] = listener
end

---Draws a frame's changed `backdropInfo` and keeps its colors, which ApplyBackdrop paints white.
---@param frame BackdropTemplate
function TRB.Functions.Bar:ReapplyBackdrop(frame)
	local borderR, borderG, borderB, borderA = frame:GetBackdropBorderColor()
	local backgroundR, backgroundG, backgroundB, backgroundA = frame:GetBackdropColor()
	frame:ApplyBackdrop()
	frame:SetBackdropBorderColor(borderR, borderG, borderB, borderA)
	frame:SetBackdropColor(backgroundR, backgroundG, backgroundB, backgroundA)
end

---Reads the scale again. After a change, every rounded size is stale, and so are the lines and icons drawn with them.
local function RefreshPixelsPerUnit()
	local current = ReadPixelsPerUnit()
	if current == pixelsPerUnit then
		return
	end
	if pixelsPerUnit ~= nil then
		-- Next frame, as a layout pass can be part of building the bars.
		C_Timer.After(0, function()
			TRB.Functions.Threshold:RedrawThresholdLines()
			for _, listener in ipairs(scaleListeners) do
				listener()
			end
		end)
	end
	pixelsPerUnit = current
	wipe(roundedSizes)
end

---Lays the displayed bars out again if the scale they were drawn at changed. In combat that waits for its end.
local function ApplyScaleChange()
	if pixelsPerUnit ~= nil and pixelsPerUnit ~= ReadPixelsPerUnit() and not InCombatLockdown() then
		-- Not left to the layout pass, which stops early for a specialization without bars.
		RefreshPixelsPerUnit()
		TRB.Functions.Bar:ApplyBarGroupsLayout(TRB.Functions.Class:GetActiveDisplaySettings(), TRB.Frames.barGroups)
	end
end

local function CheckScale()
	-- Next frame, as one change can fire both scale events; the second check then finds nothing new.
	C_Timer.After(0, ApplyScaleChange)
end

local scaleFrame = CreateFrame("Frame")
scaleFrame:RegisterEvent("UI_SCALE_CHANGED")
scaleFrame:RegisterEvent("DISPLAY_SIZE_CHANGED")
scaleFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
scaleFrame:SetScript("OnEvent", CheckScale)
-- An addon that sets the scale itself fires neither event.
hooksecurefunc(UIParent, "SetScale", CheckScale)

-- In UI units: an edge exactly between two pixels rounds either way, which pulls a bar's fill, border, and lines apart.
local ROOT_SHIFT = 0.006

---Anchors a stack's root bar inside its wrapper, or the options window on the screen. Everything hung on it follows.
---@param containerFrame Frame
---@param point FramePoint # Used on both frames
---@param wrapperFrame Frame
---@param xOffset number?
---@param yOffset number?
function TRB.Functions.Bar:AnchorRootContainer(containerFrame, point, wrapperFrame, xOffset, yOffset)
	containerFrame:SetPoint(point, wrapperFrame, point, (xOffset or 0) + ROOT_SHIFT, (yOffset or 0) + ROOT_SHIFT)
end

-- In UI units: an offset this long clears other bars instead of leaving a gap, so it keeps its length.
local LONG_OFFSET = 10

---@param point string?
---@param isVertical boolean
---@return integer # 1 at the top or right edge of a bar, -1 at the bottom or left one, 0 between them
local function GetPointSide(point, isVertical)
	point = point or "CENTER"
	if string.find(point, isVertical and "TOP" or "RIGHT", 1, true) then
		return 1
	elseif string.find(point, isVertical and "BOTTOM" or "LEFT", 1, true) then
		return -1
	end
	return 0
end

---How high or wide a bar is laid out.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string
---@param isVertical boolean
---@return number length # As configured
---@return number drawnLength
local function GetLength(settings, barKey, isVertical)
	if isVertical then
		return TRB.Functions.Bar:ResolveBarHeight(settings, barKey)
	end
	return TRB.Functions.Bar:ResolveBarWidth(settings, barKey)
end

---A bar that hangs outside one edge of its anchor, by its configured distance from that edge.
---@class TRB.Classes.StackedBar
---@field public start number
---@field public length number # Away from the edge
---@field public drawnLength number
---@field public border number
---@field public low number # The two ends of the part of the edge that it covers
---@field public high number

---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string
---@param anchor TRB.Classes.Settings.BarAnchor
---@param isVertical boolean
---@param edge TRB.Classes.StackedBar # The anchor itself, which covers all of its edge
---@return TRB.Classes.StackedBar
local function GetStackedBar(settings, barKey, anchor, isVertical, edge)
	local barSettings, across = TRB.Functions.Bar:GetBarSettings(settings, barKey), GetLength(settings, barKey, not isVertical)
	local length, drawnLength = GetLength(settings, barKey, isVertical)
	local low = (GetPointSide(anchor.anchorPoint, not isVertical) + 1) / 2 * edge.high - (GetPointSide(anchor.attachPoint, not isVertical) + 1) / 2 * across
		+ (tonumber(anchor[isVertical and "xOffset" or "yOffset"]) or 0)
	return {
		start = GetPointSide(anchor.anchorPoint, isVertical) * (tonumber(anchor[isVertical and "yOffset" or "xOffset"]) or 0),
		length = length,
		drawnLength = drawnLength,
		border = tonumber(barSettings and barSettings.border) or 0,
		low = low,
		high = low + across,
	}
end

---How far a gap is from touching a bar or sharing its border, whichever is nearer.
---@param gap number # Negative to overlap
---@param border number
---@return number
local function GetMiss(gap, border)
	return math.min(math.abs(gap), math.abs(gap + border))
end

---How far from the edge of its anchor a stacked bar is drawn.
---@param bar TRB.Classes.StackedBar
---@param stack TRB.Classes.StackedBar[] # The other bars outside that edge
---@param edge TRB.Classes.StackedBar # The anchor itself
---@return number
local function GetDrawnStart(bar, stack, edge)
	-- The gap is the one from the edge it was most likely placed by: the anchor's, or the far one of a bar that starts nearer.
	local before, gap, miss = edge, bar.start, GetMiss(bar.start, edge.border)
	for _, other in ipairs(stack) do
		-- In hundredths, as a difference of fractions is rarely exactly 0.
		local otherGap = math.floor((bar.start - other.start - other.length) * 100 + 0.5) / 100
		local otherMiss = GetMiss(otherGap, other.border)
		if other.start < bar.start and (otherMiss < miss or otherMiss == miss and other.start > before.start)
			-- Not one that stands beside this one, in a column of its own.
			and math.min(bar.high, other.high) - math.max(bar.low, other.low) > math.min(bar.high - bar.low, other.high - other.low) / 2 then
			before, gap, miss = other, otherGap, otherMiss
		end
	end

	if math.abs(gap) < LONG_OFFSET then
		local thinner = math.min(bar.drawnLength, before.drawnLength)
		gap = TRB.Functions.Bar:GetDrawnSpacing(gap, thinner, thinner)
	end
	if before == edge then
		return gap
	end
	return GetDrawnStart(before, stack, edge) + before.drawnLength + gap
end

---One of the two offsets GetDrawnOffsets returns.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string
---@param anchor TRB.Classes.Settings.BarAnchor
---@param isVertical boolean
---@return number
local function GetDrawnOffset(settings, barKey, anchor, isVertical)
	local Bar = TRB.Functions.Bar
	local offsetKey = isVertical and "yOffset" or "xOffset"
	local offset = tonumber(anchor[offsetKey]) or 0
	local side, attachSide = GetPointSide(anchor.anchorPoint, isVertical), GetPointSide(anchor.attachPoint, isVertical)
	if offset == 0 or side == 0 or attachSide == 0 or anchor.barKey == nil then
		return offset
	elseif side == attachSide then
		return math.abs(offset) < LONG_OFFSET and Bar:RoundToPixels(offset) or offset
	end

	local anchorSettings, stack = Bar:GetBarSettings(settings, anchor.barKey), {}
	local anchorLength, drawnAnchorLength = GetLength(settings, anchor.barKey, isVertical)
	local edge = {
		start = 0,
		length = anchorLength,
		drawnLength = drawnAnchorLength,
		border = tonumber(anchorSettings and anchorSettings.border) or 0,
		low = 0,
		high = GetLength(settings, anchor.barKey, not isVertical),
	}
	for _, otherKey in ipairs(Bar:GetAllBarKeys(TRB.Frames.barGroups)) do
		local other = Bar:GetBarAnchor(settings, otherKey)
		-- Only bars that start nearer to the anchor, so no two are measured from each other.
		if other ~= nil and other.barKey == anchor.barKey and side * (offset - (tonumber(other[offsetKey]) or 0)) > 0 and not Bar:IsBarNeverShow(settings, otherKey)
			and GetPointSide(other.anchorPoint, isVertical) == side and GetPointSide(other.attachPoint, isVertical) == attachSide then
			stack[#stack + 1] = GetStackedBar(settings, otherKey, other, isVertical, edge)
		end
	end
	return side * GetDrawnStart(GetStackedBar(settings, barKey, anchor, isVertical, edge), stack, edge)
end

---Returns how far from its anchor point a bar is drawn. A gap or a shared border is whole pixels, also between bars that
---are stacked on one anchor by offsets that add up. An offset from a bar's middle leaves no gap and stays as configured.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string
---@param anchor TRB.Classes.Settings.BarAnchor
---@return number xOffset
---@return number yOffset
local function GetDrawnOffsets(settings, barKey, anchor)
	return GetDrawnOffset(settings, barKey, anchor, false), GetDrawnOffset(settings, barKey, anchor, true)
end

---Returns the effective spacing for a bar group, accounting for collapseBorderWidth.
---When collapseBorderWidth is enabled, adjacent node borders overlap by using negative
---spacing equal to the border width, producing pixel-perfect single-width borders.
---@param barSettings table # The bar's settings (e.g., settings.comboPoints or settings.bars.<key>)
---@return number # The effective spacing value to use for layout
function TRB.Functions.Bar:GetEffectiveSpacing(barSettings)
	if barSettings and barSettings.collapseBorderWidth then
		return -(barSettings.border or 0)
	end
	return (barSettings and barSettings.spacing) or 0
end

---Derives the WoW StatusBar orientation string from a fillDirection setting.
---@param fillDirection trbFillDirection? # The fill direction setting
---@return string # "HORIZONTAL" or "VERTICAL"
function TRB.Functions.Bar:GetOrientationFromFillDirection(fillDirection)
	if fillDirection == "bottomTop" or fillDirection == "topBottom" then
		return "VERTICAL"
	end
	return "HORIZONTAL"
end

---Derives whether the StatusBar fill should be reversed from a fillDirection setting.
---@param fillDirection trbFillDirection? # The fill direction setting
---@return boolean # true for rightLeft or topBottom
function TRB.Functions.Bar:GetReverseFillFromFillDirection(fillDirection)
	return fillDirection == "rightLeft" or fillDirection == "topBottom"
end

---Creates an invisible status bar for other frames to hang on the edge of its fill, which the client rounds as it does a bar's own.
---@param name string?
---@param parent Frame
---@return StatusBar
function TRB.Functions.Bar:CreateProbe(name, parent)
	local probe = CreateFrame("StatusBar", name, parent)
	probe:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	probe:SetMinMaxValues(0, 1)
	probe:SetValue(0, Enum.StatusBarInterpolation.Immediate)
	probe:SetAlpha(0)
	probe:Show()
	return probe
end

---Turns a probe the way a bar fills.
---@param probe StatusBar
---@param fillDirection trbFillDirection?
function TRB.Functions.Bar:SetProbeDirection(probe, fillDirection)
	probe:SetOrientation(self:GetOrientationFromFillDirection(fillDirection))
	probe:SetReverseFill(self:GetReverseFillFromFillDirection(fillDirection))
end

---Returns whether a fill direction is vertical.
---@param fillDirection trbFillDirection? # The fill direction setting
---@return boolean # true for bottomTop or topBottom
function TRB.Functions.Bar:IsVerticalFill(fillDirection)
	return fillDirection == "bottomTop" or fillDirection == "topBottom"
end

---Returns how long a row is whose segments have a size of their own.
---@param barGroup TRB.Classes.BarGroup?
---@param nodeCount integer
---@param size number # Configured size of a full segment
---@param drawnCross number # Across the row
---@param spacing number
---@param border number?
---@return number length # As configured
---@return number drawnLength
local function GetRowLength(barGroup, nodeCount, size, drawnCross, spacing, border)
	local Bar = TRB.Functions.Bar
	if barGroup ~= nil and barGroup.nodeCount == nodeCount then
		local _, _, drawnLength = barGroup:GetDrawnNodes(nil, size, spacing, drawnCross, border)
		return size * barGroup:GetExtentUnits() + spacing * (nodeCount - 1), drawnLength
	end
	local drawnSize = Bar:RoundToPixels(size)
	return size * nodeCount + spacing * (nodeCount - 1), drawnSize * nodeCount + Bar:GetDrawnSpacing(spacing, drawnSize, drawnCross) * (nodeCount - 1)
end

---Calculates the total rendered width of a multi-node bar group (e.g., combo points).
---For horizontal-growth multi-node bars, `barSettings.width` is per-node width:
---  totalWidth = nodeCount * nodeWidth + (nodeCount - 1) * spacing
---For vertical-growth multi-node bars, width is just the per-node width (cross axis).
---@param barKey string # The bar key (e.g., "secondary")
---@param barSettings table? # The bar's settings (e.g., settings.comboPoints)
---@param barGroup TRB.Classes.BarGroup? # The bar group (for nodeCount)
---@param drawnHeight number? # Where it matches another bar's or a client frame's
---@return number totalWidth # As configured, or 0 if not applicable
---@return number drawnWidth # In whole screen pixels
function TRB.Functions.Bar:GetMultiNodeBarTotalWidth(barKey, barSettings, barGroup, drawnHeight)
	if not barSettings then
		return 0, 0
	end

	if TRB.Classes.BarTypeRegistry:IsTotemBar(barKey) then
		-- Its own size is its whole row's, not one segment's.
		return GetSizes(barSettings.width or 0)
	end

	-- Determine if this bar is multi-node
	local isMultiNode = false
	local maxNodes = 1
	if barKey == "secondary" then
		isMultiNode = true
		maxNodes = TRB.Data.character.maxResource2 or 5
	else
		-- Check the BarTypeRegistry for custom multi-node bars (e.g., defensives)
		local registry = TRB.Classes.BarTypeRegistry:GetInstance()
		if registry then
			local barTypeDef = registry:Get(barKey)
			if barTypeDef and barTypeDef.isMultiNode and (barTypeDef.maxNodes or 1) > 1 then
				isMultiNode = true
				maxNodes = barTypeDef.maxNodes
			end
		end
	end

	if not isMultiNode then
		return GetSizes(barSettings.width or 0)
	end

	-- For vertical growth, the width is just the per-node width (cross axis)
	local growthDirection = barSettings.growthDirection
	if growthDirection == "topBottom" or growthDirection == "bottomTop" then
		return GetSizes(barSettings.width or barSettings.height or 0)
	end

	-- Resolve actual node count from the bar group if available
	local nodeCount = maxNodes
	if barGroup and barGroup.lastRebuildNodeCount then
		nodeCount = barGroup.lastRebuildNodeCount
	elseif barGroup and barGroup.nodeCount and barGroup.nodeCount > 0 then
		nodeCount = barGroup.nodeCount
	end
	drawnHeight = drawnHeight or self:RoundToPixels(barSettings.height)
	return GetRowLength(barGroup, nodeCount, barSettings.width or 10, drawnHeight, self:GetEffectiveSpacing(barSettings), barSettings.border)
end

---Calculates the total rendered height of a multi-node bar group.
---For vertical-growth multi-node bars: totalHeight = nodeCount * nodeHeight + (nodeCount - 1) * spacing
---For horizontal-growth multi-node bars, height is just the per-node height (cross axis).
---@param barKey string # The bar key (e.g., "secondary")
---@param barSettings table? # The bar's settings (e.g., settings.comboPoints)
---@param barGroup TRB.Classes.BarGroup? # The bar group (for nodeCount)
---@param drawnWidth number? # Where it matches another bar's or a client frame's
---@return number totalHeight # As configured, or 0 if not applicable
---@return number drawnHeight # In whole screen pixels
function TRB.Functions.Bar:GetMultiNodeBarTotalHeight(barKey, barSettings, barGroup, drawnWidth)
	if not barSettings then
		return 0, 0
	end

	if TRB.Classes.BarTypeRegistry:IsTotemBar(barKey) then
		local height = barSettings.height or 0
		local isWidthMatched = drawnWidth ~= nil or self:GetMatchWidth(barSettings)
		if not self:IsVerticalFill(barSettings.growthDirection) or not isWidthMatched or self:GetMatchHeight(barSettings) then
			return GetSizes(height)
		end
		-- An upright one that matches only a width is that high for each of its slots, shown or not.
		drawnWidth = drawnWidth or self:RoundToPixels(barSettings.width)
		return GetRowLength(nil, TRB.Functions.Totems:GetSlotCount(), height, drawnWidth, self:GetEffectiveSpacing(barSettings), barSettings.border)
	end

	-- Determine if this bar is multi-node
	local isMultiNode = false
	local maxNodes = 1
	if barKey == "secondary" then
		isMultiNode = true
		maxNodes = TRB.Data.character.maxResource2 or 5
	else
		local registry = TRB.Classes.BarTypeRegistry:GetInstance()
		if registry then
			local barTypeDef = registry:Get(barKey)
			if barTypeDef and barTypeDef.isMultiNode and (barTypeDef.maxNodes or 1) > 1 then
				isMultiNode = true
				maxNodes = barTypeDef.maxNodes
			end
		end
	end

	if not isMultiNode then
		return GetSizes(barSettings.height or 0)
	end

	-- For horizontal growth, the height is just the per-node height (cross axis)
	local growthDirection = barSettings.growthDirection
	if growthDirection ~= "topBottom" and growthDirection ~= "bottomTop" then
		return GetSizes(barSettings.height or 0)
	end

	-- Vertical growth: totalHeight = nodeCount * nodeHeight + spacing
	local nodeCount = maxNodes
	if barGroup and barGroup.lastRebuildNodeCount then
		nodeCount = barGroup.lastRebuildNodeCount
	elseif barGroup and barGroup.nodeCount and barGroup.nodeCount > 0 then
		nodeCount = barGroup.nodeCount
	end
	drawnWidth = drawnWidth or self:RoundToPixels(barSettings.width)
	return GetRowLength(barGroup, nodeCount, barSettings.height or 10, drawnWidth, self:GetEffectiveSpacing(barSettings), barSettings.border)
end

---Computes the absolute min/max values for the bar
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@return table
function TRB.Functions.Bar:GetSanityCheckValues(settings)
	local sc = {}
	if settings ~= nil then
		if settings.bar ~= nil then
			local isVertical = self:IsVerticalFill(settings.bar.fillDirection)
			local minBorder = math.ceil(settings.bar.border * 2)
			sc.barMaxWidth = math.floor(GetScreenWidth())
			sc.barMaxHeight = math.floor(GetScreenHeight())
			if isVertical then
				-- Vertical: width is cross-axis (thin), height is main-axis (long)
				sc.barMinWidth = math.max(minBorder, 1)
				sc.barMinHeight = math.max(minBorder, 120)
			else
				-- Horizontal: width is main-axis (long), height is cross-axis (thin)
				sc.barMinWidth = math.max(minBorder, 120)
				sc.barMinHeight = math.max(minBorder, 1)
			end
		end

		if settings.comboPoints ~= nil then
			sc.comboPointsMaxWidth = math.floor(GetScreenWidth() / 10) -- This should really be based on the maximum Combo Points for a specialization. Enhancement Shaman would be max (10), Devourer Demon Hunter would be min (1)
			sc.comboPointsMinWidth = math.max(math.ceil(settings.comboPoints.border * 2), 1)
			sc.comboPointsMaxHeight = math.floor(GetScreenHeight())
			sc.comboPointsMinHeight = math.max(math.ceil(settings.comboPoints.border * 2), 1)
		end
	end
	return sc
end

---Updates absolute min/max values for the bar
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
function TRB.Functions.Bar:UpdateSanityCheckValues(settings)
	local sc = TRB.Functions.Bar:GetSanityCheckValues(settings)
	if settings ~= nil and settings.bar ~= nil then
		TRB.Data.sanityCheckValues.barMaxWidth = sc.barMaxWidth
		TRB.Data.sanityCheckValues.barMinWidth = sc.barMinWidth
		TRB.Data.sanityCheckValues.barMaxHeight = sc.barMaxHeight
		TRB.Data.sanityCheckValues.barMinHeight = sc.barMinHeight
	end
end

---Shows the resource bar by ensuring event registration and then delegating to HideResourceBar for visibility evaluation
function TRB.Functions.Bar:ShowResourceBar()
	if TRB.Details.addonData.registered == false then
		TRB.Functions.Class:EventRegistration()
	end

	if self:IsRenderTransitionActive() then
		return
	end

	-- Do NOT pre-set isTracking here.  ProcessBars (called via HideResourceBar)
	-- detects hidden→visible transitions by comparing the PREVIOUS isTracking
	-- value (wasTracking) to the newly computed anyShowing.  Pre-setting
	-- isTracking = true would make wasTracking = true, preventing the transition
	-- from being detected and suppressing the lookupDirty / memoization
	-- invalidation that forces bar text to refresh.  The combat handler's
	-- MarkDirty() ensures ProcessBars re-evaluates conditions correctly.
	TRB.Functions.Bar:HideResourceBar()
end

---Returns whether a render transition is currently active (bars are hidden during spec switch or initialization)
---@return boolean
function TRB.Functions.Bar:IsRenderTransitionActive()
	return renderTransitionState.active
end

---Queues a render transition that hides all bars and bar text for a duration, preventing visual flicker during spec switches or bar reconstruction
---@param reason string A label describing why the transition was queued (e.g., "specSwitch", "construct")
---@param delaySeconds number? Optional delay in seconds before the transition ends; defaults to renderTransitionState.defaultDelay
function TRB.Functions.Bar:QueueRenderTransition(reason, delaySeconds)
	local delay = delaySeconds or renderTransitionState.defaultDelay
	if delay < 0 then
		delay = 0
	end

	renderTransitionState.active = true
	TRB.Functions.BarVisibility:Unsettle()
	renderTransitionState.reason = reason
	renderTransitionState.token = renderTransitionState.token + 1
	local token = renderTransitionState.token
	
	-- Force immediate hide
	HideAllBarGroupsAndBarText()
	SetBarGroupsAlpha(0)

	C_Timer.After(delay, function()
		if renderTransitionState.active and renderTransitionState.token == token then
			TRB.Functions.Bar:EndRenderTransition("timer")
		end
	end)
end

---Extends an already-active render transition by resetting its timer and re-hiding bars to prevent flicker during ongoing construction
---@param delaySeconds number? Optional delay in seconds before the transition ends; defaults to renderTransitionState.defaultDelay
function TRB.Functions.Bar:TouchRenderTransition(delaySeconds)
	if not renderTransitionState.active then
		return
	end

	local delay = delaySeconds or renderTransitionState.defaultDelay
	if delay < 0 then
		delay = 0
	end

	renderTransitionState.token = renderTransitionState.token + 1
	local token = renderTransitionState.token
	
	-- Re-enforce hide
	HideAllBarGroupsAndBarText()
	SetBarGroupsAlpha(0)

	C_Timer.After(delay, function()
		if renderTransitionState.active and renderTransitionState.token == token then
			TRB.Functions.Bar:EndRenderTransition("activity")
		end
	end)
end

---Ends the active render transition, restores bar alpha, marks visibility as dirty, and triggers a full resource bar update
---@param reason string A label describing why the transition ended (e.g., "timer", "activity", "init:timeout")
function TRB.Functions.Bar:EndRenderTransition(reason)
	if not renderTransitionState.active then
		return
	end

	renderTransitionState.active = false
	renderTransitionState.reason = reason

	-- Guard: if the WoW-reported spec no longer matches our stored specId, a spec switch is
	-- still in progress (LoadFromSpecializationCache may not have run yet). Bail out — the
	-- pending SwitchSpec will queue its own render transition and handle the update.
	local currentSpec = TRB.Flavor.GetSpecializationIndex()
	if currentSpec and TRB.Data.character and TRB.Data.character.specId ~= currentSpec then
		-- Spec still reconciling; mark dirty so the next tick re-evaluates visibility
		-- conditions instead of leaving all non-"never" bars revealed indefinitely.
		TRB.Functions.BarVisibility:MarkDirty()
		SetBarGroupsAlpha(1)
		return
	end

	-- Clear the transition's forced alpha-0 first, then let the visibility logic run last so
	-- ProcessBars sets the authoritative per-bar alpha. Forcing alpha to 1 afterward would
	-- override partial-transparency bars (e.g. inactiveAlpha 25%) back to full opacity.
	SetBarGroupsAlpha(1)
	TRB.Functions.BarVisibility:MarkDirty()
	TRB.Functions.Bar:HideResourceBar()
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Evaluates bar visibility and shows or hides the resource bar based on combat state, configured hide conditions, Edit Mode, and spec support
---@param force boolean? When true, forces the bar to hide regardless of other conditions
function TRB.Functions.Bar:HideResourceBar(force)
	local visibility = TRB.Functions.BarVisibility
	if visibility.settled and not force then
		return
	end
	visibility.settled = false
	force = force or false

	-- If spec is not supported (disabled), hide all bars immediately and skip all other logic
	if not TRB.Data.specSupported then
		HideAllBarGroupsAndBarText()
		return
	end

	if self:IsRenderTransitionActive() then
		HideAllBarGroupsAndBarText()
		return
	end

	-- Edit Mode and Preview Mode show every bar for repositioning, except one set to Never Show.
	if TRB.Functions.EditMode:IsShowingAllBars() then
		local barGroups = TRB.Frames.barGroups
		local displayBar = nil
		local specSettings = nil
		if TRB.Data.specCache and TRB.Data.character.compositeKey then
			specSettings = TRB.Data.specCache[TRB.Data.character.compositeKey]
			if specSettings and specSettings.settings then
				displayBar = specSettings.settings.displayBar
			end
		end

		if barGroups then
			-- Build Edit Mode entries using the visibility engine
			local editContext = TRB.Classes.BarVisibilityContext:New({
				force = false, specSupported = true, inCombat = false, inVehicle = true, hasTarget = true, targetIsFriendly = false,
			})
			local entries = TRB.Functions.BarVisibility:BuildEditModeEntries(
				barGroups, displayBar, TRB.Data.character.maxResource2
			)
			local snapshotData = TRB.Data.snapshotData or TRB.Classes.SnapshotData:New()
			TRB.Functions.BarVisibility:ProcessBars(
				editContext, entries, snapshotData,
				(specSettings and specSettings.settings) or nil
			)
			self:ApplyEditModeIconPreviews((specSettings and specSettings.settings) or nil, barGroups)
			TRB.Functions.Bar:RefreshWrapperPositioning()
		end
		return
	end

	TRB.Functions.Class:HideResourceBar(force)
	if not force then
		visibility:Settle()
	end
end

---Applies a sinusoidal pulsing alpha animation to a frame, used for overcap or threshold warning effects
---@param frame Frame The UI frame to animate
---@param alphaOffset number Minimum alpha floor (0-1); higher values reduce pulse intensity
---@param flashPeriod number Duration in seconds of one full pulse cycle; clamped to minimum 0.5 if <= 0
---@param maxAlpha number? Maximum alpha ceiling (defaults to 1.0)
function TRB.Functions.Bar:PulseFrame(frame, alphaOffset, flashPeriod, maxAlpha)
	maxAlpha = maxAlpha or 1.0
	if alphaOffset > 1.0 then
		alphaOffset = 1.0
	elseif alphaOffset < 0 then
		alphaOffset = 0
	end

	if flashPeriod <= 0 then
		flashPeriod = 0.5
	end
	
	frame:SetAlpha(maxAlpha * (((1.0 - alphaOffset) * math.abs(math.sin(2 * (GetTime() / flashPeriod)))) + alphaOffset))
end

---Pulses the primary bar's node. Its container's alpha belongs to visibility (fade or threshold curve), so the
---pulse sits one frame down and the two multiply, matching the old container pulse capped at the fade alpha.
---@param barGroups table<string, TRB.Classes.BarGroup>
---@param barColors table # The spec's colors.bar (flashAlpha, flashPeriod)
function TRB.Functions.Bar:PulsePrimaryBar(barGroups, barColors)
	local group = barGroups and barGroups.primary
	local node = group and group:GetNode(1)
	if node == nil then
		return
	end
	self:PulseFrame(node:GetFrame(), barColors.flashAlpha, barColors.flashPeriod)
	group.isPulsing = true
end

---Ends a primary bar pulse, returning its node to full alpha. Writes only when a pulse moved it.
---@param barGroups table<string, TRB.Classes.BarGroup>
function TRB.Functions.Bar:ClearPrimaryPulse(barGroups)
	local group = barGroups and barGroups.primary
	if group == nil or not group.isPulsing then
		return
	end
	group.isPulsing = false
	local node = group:GetNode(1)
	if node ~= nil then
		node:SetAlpha(1)
	end
end

---Dumps every bar group's live render state and the anchor forest to chat (/trb bars).
function TRB.Functions.Bar:PrintDiagnostics()
	local barGroups = TRB.Frames.barGroups
	local settings = TRB.Functions.Class:GetActiveDisplaySettings()
	print(string.format("|cFFFF8800TRB Bars:|r spec=%s form=%s (id %s, live %s) specSupported=%s transition=%s editMode=%s preview=%s dirty=%s", tostring(TRB.Data.character and TRB.Data.character.compositeKey), tostring(TRB.Data.character and TRB.Data.character.currentShapeshiftForm),
		tostring(TRB.Data.character and TRB.Data.character.currentShapeshiftFormId), tostring(GetShapeshiftFormID and GetShapeshiftFormID()),
		tostring(TRB.Data.specSupported), tostring((self:IsRenderTransitionActive())), tostring((TRB.Functions.EditMode:IsInEditMode())), tostring((TRB.Functions.Preview:IsActive())), tostring((TRB.Functions.BarVisibility:IsDirty(false)))))
	if barGroups == nil or settings == nil then
		print("  no bar groups or settings")
		return
	end
	settings = self:ResolveFormIndependentBarSettings(settings)
	local forest = self:BuildAnchorForest(settings, barGroups, false, true)
	local barKeyToRoot = BuildBarKeyToRootMap(forest)
	local keys = {}
	for barKey in pairs(barGroups) do
		if type(barGroups[barKey]) == "table" and barGroups[barKey].containerFrame ~= nil then
			table.insert(keys, barKey)
		end
	end
	table.sort(keys)
	for _, barKey in ipairs(keys) do
		local group = barGroups[barKey]
		local container = group.containerFrame
		local parent = container:GetParent()
		local anchor = self:GetBarAnchor(settings, barKey)
		local visibility = settings.displayBar and settings.displayBar[barKey]
		local rootKey = barKeyToRoot[barKey]
		local wrapper = TRB.Functions.EditMode:GetWrapperFrame(rootKey)
		local shownNodes = 0
		for i = 1, group.nodeCount or 0 do
			local node = group:GetNode(i)
			if node ~= nil and node.isVisible then
				shownNodes = shownNodes + 1
			end
		end
		print(string.format("  %-14s isVisible=%s shown=%s visible=%s alpha=%.2f cur=%.2f tgt=%.2f size=%.0fx%.0f nodes=%d/%d parent=%s anchor=%s root=%s wrapperShown=%s never=%s always=%s",
			barKey, tostring(group.isVisible), tostring((container:IsShown())), tostring((container:IsVisible())), container:GetAlpha() or -1, group.currentAlpha or -1, group.targetAlpha or -1, container:GetWidth() or -1, container:GetHeight() or -1,
			shownNodes, group.nodeCount or 0, tostring(parent and (parent:GetName() or parent)), tostring(anchor and anchor.barKey), tostring(rootKey), tostring(wrapper ~= nil and (wrapper:IsShown())),
			tostring(visibility and visibility.neverShow), tostring(visibility and visibility.alwaysShow)))
	end
end

---Sets the bar position by updating the horizontal and vertical offset sliders in the options UI, clamping values to screen bounds
---@param xOfs number Horizontal offset from screen center in pixels
---@param yOfs number Vertical offset from screen center in pixels
function TRB.Functions.Bar:SetPositionXY(xOfs, yOfs)
	if TRB.Functions.Number:IsNumeric(xOfs) and TRB.Functions.Number:IsNumeric(yOfs) then
		if xOfs < math.ceil(-TRB.Data.sanityCheckValues.barMaxWidth / 2) then
			xOfs = math.ceil(-TRB.Data.sanityCheckValues.barMaxWidth / 2)
		elseif xOfs > math.floor(TRB.Data.sanityCheckValues.barMaxWidth / 2) then
			xOfs = math.floor(TRB.Data.sanityCheckValues.barMaxWidth / 2)
		end

		if yOfs < math.ceil(-TRB.Data.sanityCheckValues.barMaxHeight / 2) then
			yOfs = math.ceil(-TRB.Data.sanityCheckValues.barMaxHeight / 2)
		elseif yOfs > math.floor(TRB.Data.sanityCheckValues.barMaxHeight / 2) then
			yOfs = math.floor(TRB.Data.sanityCheckValues.barMaxHeight / 2)
		end

		local controls = TRB.Frames.interfaceSettingsFrameContainer and TRB.Frames.interfaceSettingsFrameContainer.controls
		if TRB.Data.settings.core.global[TRB.Data.character.className][TRB.Data.character.specName].bar then
			if controls and controls["global"] then
				controls["global"].horizontal:SetValue(xOfs)
				controls["global"].horizontal.EditBox:SetText(TRB.Functions.Number:RoundTo(xOfs, 0, nil, true))
				controls["global"].vertical:SetValue(yOfs)
				controls["global"].vertical.EditBox:SetText(TRB.Functions.Number:RoundTo(yOfs, 0, nil, true))
			end
		else
			local key = TRB.Data.character.compositeKey
			if controls and controls[key] then
				controls[key].horizontal:SetValue(xOfs)
				controls[key].horizontal.EditBox:SetText(TRB.Functions.Number:RoundTo(xOfs, 0, nil, true))
				controls[key].vertical:SetValue(yOfs)
				controls[key].vertical.EditBox:SetText(TRB.Functions.Number:RoundTo(yOfs, 0, nil, true))
			end
		end
	end
end

---Reads the current on-screen position of the bar's wrapper or container frame and updates the options UI position sliders to reflect it
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
function TRB.Functions.Bar:GetPosition(settings)
	-- Use wrapper frame if available (for proper position in wrapper-based system)
	-- Fall back to BarGroups primary container if no wrapper
	local containerFrame
	
	-- Try to get the wrapper frame first (it's the parent of all bars and what moves)
	local wrapperFrame = TRB.Functions.EditMode:GetWrapperFrame()
	if wrapperFrame then
		containerFrame = wrapperFrame
	elseif TRB.Frames.barGroups and TRB.Frames.barGroups.primary then
		containerFrame = TRB.Frames.barGroups.primary:GetContainerFrame()
	end

	if not containerFrame then
		return
	end

	local _, _, relativePoint, xOfs, yOfs = containerFrame:GetPoint()

	if relativePoint == "CENTER" then
		--No action needed.
	elseif relativePoint == "TOP" then
		yOfs = ((TRB.Data.sanityCheckValues.barMaxHeight / 2) + yOfs - (settings.bar.height / 2))
	elseif relativePoint == "TOPRIGHT" then
		xOfs = ((TRB.Data.sanityCheckValues.barMaxWidth / 2) + xOfs - (settings.bar.width / 2))
		yOfs = ((TRB.Data.sanityCheckValues.barMaxHeight / 2) + yOfs - (settings.bar.height / 2))
	elseif relativePoint == "RIGHT" then
		xOfs = ((TRB.Data.sanityCheckValues.barMaxWidth / 2) + xOfs - (settings.bar.width / 2))
	elseif relativePoint == "BOTTOMRIGHT" then
		xOfs = ((TRB.Data.sanityCheckValues.barMaxWidth / 2) + xOfs - (settings.bar.width / 2))
		yOfs = -((TRB.Data.sanityCheckValues.barMaxHeight / 2) - yOfs - (settings.bar.height / 2))
	elseif relativePoint == "BOTTOM" then
		yOfs = -((TRB.Data.sanityCheckValues.barMaxHeight / 2) - yOfs - (settings.bar.height / 2))
	elseif relativePoint == "BOTTOMLEFT" then
		xOfs = -((TRB.Data.sanityCheckValues.barMaxWidth / 2) - xOfs - (settings.bar.width / 2))
		yOfs = -((TRB.Data.sanityCheckValues.barMaxHeight / 2) - yOfs - (settings.bar.height / 2))
	elseif relativePoint == "LEFT" then
		xOfs = -((TRB.Data.sanityCheckValues.barMaxWidth / 2) - xOfs - (settings.bar.width / 2))
	elseif relativePoint == "TOPLEFT" then
		xOfs = -((TRB.Data.sanityCheckValues.barMaxWidth / 2) - xOfs - (settings.bar.width / 2))
		yOfs = ((TRB.Data.sanityCheckValues.barMaxHeight / 2) + yOfs - (settings.bar.height / 2))
	end

	TRB.Functions.Bar:SetPositionXY(xOfs, yOfs)
end



---Sets the position of the bar system
---In the new BarGroups architecture, this positions the WRAPPER frame, not the container
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param containerFrame frame # Deprecated parameter, kept for API compatibility. The wrapper frame is used instead.
function TRB.Functions.Bar:SetPosition(settings, containerFrame)
	if settings == nil then
		return
	end

	-- In the new BarGroups architecture, position is applied to the WRAPPER frame.
	-- The primary container is a CHILD of the wrapper at CENTER/0,0.
	-- Setting position on the container would cause a multiplicative offset bug.
	local wrapperFrame = TRB.Functions.EditMode:GetWrapperFrame()
	local targetFrame = wrapperFrame or containerFrame
	
	-- Check if Edit Mode layout is enabled
	local editModeLayoutEnabled = TRB.Functions.EditMode:IsLayoutEnabled()
	
	-- Check anchor frame - if anchor frame is set, don't override position here
	-- Anchor positioning is handled by ApplyBarGroupsLayout and ApplyAnchorFramePositioning
	local anchorFrameKey = TRB.Functions.EditMode:GetAnchorFrameKey()
	if editModeLayoutEnabled and anchorFrameKey ~= "none" then
		local customFrameName = TRB.Functions.EditMode:GetCustomFrameName()
		if TRB.Functions.EditMode:IsAnchorFrameAvailable(anchorFrameKey, customFrameName) then
			-- Anchor positioning is active - position is controlled by ApplyBarGroupsLayout
			-- Just redraw thresholds and return
			TRB.Functions.Threshold:RedrawThresholdLines()
			return
		end
	end
	
	-- Check if Edit Mode should control positioning (free position mode)
	local editModePosition = TRB.Functions.EditMode:GetActivePosition()
	if editModePosition and editModePosition.point then
		-- Edit Mode position: Use the saved Edit Mode position
		targetFrame:ClearAllPoints()
		targetFrame:SetPoint(editModePosition.point, editModePosition.x, editModePosition.y)
	else
		-- Legacy position: Uses CENTER anchor with xPos/yPos offset
		local xPos = settings.bar.xPos or 0
		local yPos = settings.bar.yPos or -200
		targetFrame:ClearAllPoints()
		targetFrame:SetPoint("CENTER", UIParent, "CENTER", xPos, yPos)
	end

	TRB.Functions.Threshold:RedrawThresholdLines()
end


--[[
	New OOP-based Bar System
	These functions work with TRB.Classes.BarGroup and TRB.Classes.BarNode
	to provide a parallel, object-oriented bar construction system.
]]

-- Initialize parallel storage for new bar system
TRB.Frames.barGroups = TRB.Frames.barGroups or {}

---Castbar is an all-spec bar not created by any class's CreateForSpec, so it is created lazily at the
---layout entry points; every path that lays out bars guarantees the group exists first.
---@param barGroups table<string, TRB.Classes.BarGroup>
local function EnsureCastbarBarGroup(barGroups)
	if barGroups.castbar == nil then
		barGroups.castbar = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame_Castbar", 1, false)
	end
end

---Target/Focus Cast Bars are all-spec, standalone (screen-anchored) bars not created by any class's
---CreateForSpec; guarantee their groups exist wherever the castbar group is ensured.
---@param barGroups table<string, TRB.Classes.BarGroup>
local function EnsureTargetCastbarBarGroups(barGroups)
	if barGroups.targetCastbar == nil then
		barGroups.targetCastbar = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame_TargetCastbar", 1, false)
	end
	if barGroups.focusCastbar == nil then
		barGroups.focusCastbar = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame_FocusCastbar", 1, false)
	end
end

---Other Bars (the GCD bar and the Fatigue/Breath/Feign Death mirror timers) are all-spec bars not
---created by any class's CreateForSpec; guarantee their groups exist wherever the castbar group is
---ensured. Only bars the spec actually has settings for get a group -- Feign Death exists on Hunter
---specs only, and a group with no settings would join the anchor forest as a zero-size node.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
local function EnsureOtherBarGroups(settings, barGroups)
	for _, key in ipairs(TRB.Classes.BarTypeRegistry.otherBarKeys) do
		if barGroups[key] == nil and settings.bars ~= nil and settings.bars[key] ~= nil then
			local frameName = "TwintopResourceBarFrame_" .. key:gsub("^%l", string.upper)
			barGroups[key] = TRB.Classes.BarGroup:New(UIParent, frameName, 1, false)
		end
	end
end

---Guarantees the Skyriding bars' groups wherever the castbar group is ensured, and has them redraw in full after the
---pass. A charge bar's tracker is enabled up front, since the layout pass is what positions it.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
local function EnsureSkyridingBarGroups(settings, barGroups)
	TRB.Functions.Skyriding:InvalidateRender()
	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	for _, key in ipairs(TRB.Classes.BarTypeRegistry.skyridingBarKeys) do
		if barGroups[key] == nil and settings.bars ~= nil and settings.bars[key] ~= nil then
			local definition = registry:Get(key)
			local frameName = "TwintopResourceBarFrame_" .. key:gsub("^%l", string.upper)
			barGroups[key] = TRB.Classes.BarGroup:New(UIParent, frameName, definition.maxNodes, false)
			if definition.isMultiNode then
				barGroups[key]:EnableChargeTracker()
			end
		end
	end
end

---Guarantees the pet bars' groups wherever the castbar group is ensured, on the active spec only when it
---has a pet: a group it can't use would join the anchor forest as a zero-size node.
---@param barGroups table<string, TRB.Classes.BarGroup>
local function EnsurePetBarGroups(barGroups)
	local character = TRB.Data.character
	for _, key in ipairs(TRB.Classes.BarTypeRegistry.petScopeKeys) do
		if barGroups[key] == nil and TRB.Classes.BarTypeRegistry:IsBarInScope(key, character.classId, character.specId) then
			local frameName = "TwintopResourceBarFrame_" .. key:gsub("^%l", string.upper)
			barGroups[key] = TRB.Classes.BarGroup:New(UIParent, frameName, 1, false)
		end
	end
end

---Guarantees the Totems bar's group wherever the castbar group is ensured, on the active spec only when it has totems.
---@param barGroups table<string, TRB.Classes.BarGroup>
local function EnsureTotemBarGroups(barGroups)
	local character = TRB.Data.character
	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	for _, key in ipairs(TRB.Classes.BarTypeRegistry.totemBarKeys) do
		if barGroups[key] == nil and TRB.Classes.BarTypeRegistry:IsBarInScope(key, character.classId, character.specId) then
			local frameName = "TwintopResourceBarFrame_" .. key:gsub("^%l", string.upper)
			barGroups[key] = TRB.Classes.BarGroup:New(UIParent, frameName, registry:Get(key).maxNodes, false)
		end
	end
end

---Guarantees a group for each bar the user added to the displayed spec, rebuilt when its node count changed, and
---drops the group of a bar that was deleted or belongs to a spec no longer displayed.
---@param barGroups table<string, TRB.Classes.BarGroup>
local function EnsureUserBarGroups(barGroups)
	local live = {}
	local runtime = TRB.Functions.CustomBars:GetRuntime()
	TRB.Functions.CustomBars:GroupsBuilt()
	for _, entry in ipairs(runtime) do
		local key = entry.key
		local maxNodes = entry.definition.maxNodes
		live[key] = true
		if barGroups[key] ~= nil and barGroups[key].maxNodes ~= maxNodes then
			barGroups[key]:Destroy()
			barGroups[key] = nil
		end
		if barGroups[key] == nil then
			local frameName = "TwintopResourceBarFrame_" .. key:gsub("^%l", string.upper)
			barGroups[key] = TRB.Classes.BarGroup:New(UIParent, frameName, maxNodes, false)
		end
		-- Ahead of the layout pass, which is what positions the tracker.
		if entry.definition.fillsRecharge then
			barGroups[key]:EnableChargeTracker()
		end
	end
	for key, group in pairs(barGroups) do
		if not live[key] and TRB.Classes.BarTypeRegistry:IsUserBar(key) then
			group:Destroy()
			barGroups[key] = nil
		end
	end
end

---Destroys existing bar groups before creating new ones
---Call this when switching specs to prevent orphaned frames
function TRB.Functions.Bar:DestroyBarGroups()
	-- Clear the Edit Mode registered frame reference since the frame is being destroyed
	TRB.Functions.EditMode:ClearRegisteredFrame()

	if TRB.Frames.barGroups then
		for key, group in pairs(TRB.Frames.barGroups) do
			-- Only destroy BarGroup objects (skip numeric properties like effectiveWidth)
			if type(group) == "table" and group.Destroy then
				group:Destroy()
			end
		end
		TRB.Frames.barGroups = nil
	end
end

---Constructs bar groups using the new OOP system
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
function TRB.Functions.Bar:ConstructBarGroups(settings, barGroups)
	if settings == nil or settings.bar == nil or barGroups == nil then
		return
	end

	-- Pre-emptive hide before doing anything else
	if self:IsRenderTransitionActive() then
		SetBarGroupsAlpha(0)
	end
	
	self:TouchRenderTransition(0.35)

	-- Don't construct bars if spec is not supported (disabled in settings)
	if not TRB.Data.specSupported then
		return
	end

	-- ApplyCustomBarGroups* handle the castbar generically like any other registered custom bar.
	EnsureCastbarBarGroup(barGroups)
	EnsureTargetCastbarBarGroups(barGroups)
	EnsureOtherBarGroups(settings, barGroups)
	EnsurePetBarGroups(barGroups)
	EnsureTotemBarGroups(barGroups)
	EnsureSkyridingBarGroups(settings, barGroups)
	EnsureUserBarGroups(barGroups)

	-- Clear color caches to ensure fresh application on bar construction
	TRB.Functions.Color:MarkPaintStale()
	wipe(TRB.Data.cache.colors.border)
	wipe(TRB.Data.cache.colors.backdrop)

	-- Initialize Edit Mode if not yet done (safe to call multiple times)
	TRB.Functions.EditMode:Initialize()

	self:ApplyBarGroupsLayout(settings, barGroups)
	self:ApplyBarGroupsAppearance(settings, barGroups)

	-- Create bar text frames (essential for bar text display)
	TRB.Functions.BarText:CreateBarTextFrames()
	TRB.Functions.BarText:Hide(settings)
	TRB.Functions.BarVisibility:MarkDirty()
	TRB.Functions.Class:HideResourceBar()

	if self:IsRenderTransitionActive() then
		SetBarGroupsAlpha(0)
	end
end

---Applies size/position/layout updates to existing bar groups (OOP system only).
---This is safe to call from Options UI sliders for live updates.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups TRB.Classes.BarGroups
function TRB.Functions.Bar:ApplyBarGroupsLayout(settings, barGroups)
	if settings == nil or settings.bar == nil or barGroups == nil then
		return
	end

	self:TouchRenderTransition(0.35)

	-- If render transition is active, force alpha 0 to prevent flicker
	if self:IsRenderTransitionActive() then
		SetBarGroupsAlpha(0)
	end

	-- Don't apply layout if spec is not supported (disabled in settings)
	if not TRB.Data.specSupported then
		return
	end

	RefreshPixelsPerUnit()

	-- Some setup paths (EventRegistration re-enable, load-screen races) lay out without ever passing
	-- through ConstructBarGroups; guarantee the castbar group exists before the forest is built.
	EnsureCastbarBarGroup(barGroups)
	EnsureTargetCastbarBarGroups(barGroups)
	EnsureOtherBarGroups(settings, barGroups)
	EnsurePetBarGroups(barGroups)
	EnsureTotemBarGroups(barGroups)
	EnsureSkyridingBarGroups(settings, barGroups)
	EnsureUserBarGroups(barGroups)

	local strata = TRB.Data.settings.core.strata.level

	-- ========================
	-- A spec whose secondary bar borrows another spec's combo point settings (descriptor
	-- `secondary.sharedFrom`, e.g. non-Feral Druids using Feral's) lays out with those settings
	-- (anchor, dimensions, textures, colors). This must happen BEFORE building the anchor forest
	-- so the correct anchor config (e.g., barKey="screen" for CDM binding) is used for tree
	-- construction.
	-- ========================
	local layoutSettings = settings
	if barGroups.secondary then
		layoutSettings = self:ResolveSharedSecondarySettings(settings, false)
	end
	layoutSettings = self:ResolveFormIndependentBarSettings(layoutSettings)

	-- ========================
	-- Build the anchor forest and per-root metadata
	-- ========================
	-- Include hidden bars in the tree (no collapsing) so they serve as invisible
	-- positioning scaffolds. Children of hidden bars keep their relative anchors
	-- intact and are not promoted to roots (which would stack them on top of each
	-- other). HideResourceBar handles the actual show/hide of individual bars.
	local forest = self:BuildAnchorForest(layoutSettings, barGroups, false, true)
	local barKeyToRoot = BuildBarKeyToRootMap(forest)
	local effectiveParentOf = BuildEffectiveParentMap(forest)
	-- Preview Mode drags read which stack a bar belongs to, and save into the settings its root was placed from.
	barGroups.barKeyToRoot = barKeyToRoot
	barGroups.layoutSettings = layoutSettings
	-- Anchor depth drives frame level, so recompute it here: this is the one place the anchor
	-- topology changes. GetBarFrameLevel reads the cached map for every bar's level.
	barGroups.barDepths = BuildBarDepthMap(forest)

	-- Per-root data: wrappers, anchor settings, effectiveWidth/effectiveHeight
	local rootMetadata = {}
	for rootBarKey, _ in pairs(forest) do
		local wrapper = TRB.Functions.EditMode:GetOrCreateWrapperFrame(rootBarKey)
		local rootWidthMatch = TRB.Functions.EditMode:IsWidthMatchingEnabled(nil, rootBarKey)
		local rootHeightMatch = TRB.Functions.EditMode:IsHeightMatchingEnabled(nil, rootBarKey)

		-- Resolve anchor frame settings
		local anchorFrameKey = TRB.Functions.EditMode:GetAnchorFrameKey(nil, rootBarKey)
		local customFrameName = TRB.Functions.EditMode:GetCustomFrameName(nil, rootBarKey)
		local anchorFrame = TRB.Functions.EditMode:GetAnchorFrame(anchorFrameKey, customFrameName)
		local useAnchorFrame = TRB.Functions.EditMode:IsLayoutEnabled(nil, rootBarKey)
			and anchorFrameKey ~= "none"
			and anchorFrame ~= nil

		-- Not rounded, as the bar's ends would then miss that frame's. Read first, as a row's length also goes by its other side.
		local targetWidth = rootWidthMatch and useAnchorFrame and TRB.Functions.EditMode:GetAnchorFrameWidth(anchorFrameKey, customFrameName) or nil
		local targetHeight = rootHeightMatch and useAnchorFrame and TRB.Functions.EditMode:GetAnchorFrameHeight(anchorFrameKey, customFrameName) or nil

		-- As configured and as drawn
		local rootWidth, rootEffWidth
		if rootBarKey == "primary" then
			rootWidth, rootEffWidth = GetSizes(settings.bar.width)
		else
			local rootBarSettings = self:GetBarSettings(layoutSettings, rootBarKey)
			-- For multi-node bars (e.g., secondary/combo points), barSettings.width is
			-- per-node width. The total rendered width is nodeCount * nodeWidth + spacing.
			-- Without this, the root effective width would be just one node's width.
			local rootGroup = barGroups[rootBarKey]
			rootWidth, rootEffWidth = self:GetMultiNodeBarTotalWidth(rootBarKey, rootBarSettings, rootGroup, targetHeight)
			if rootWidth == 0 then
				rootWidth, rootEffWidth = GetSizes((rootBarSettings and rootBarSettings.width) or settings.bar.width)
			end
		end

		if targetWidth then rootWidth, rootEffWidth = targetWidth, targetWidth end

		-- Resolve root effective height: use the bar's OWN settings height, not settings.bar.height.
		-- For primary, that IS settings.bar.height; for non-primary roots (mana, stagger, etc.)
		-- it must be the bar's own barSettings.height, otherwise the wrapper uses the wrong base
		-- height when height matching is disabled.
		local rootHeight, rootEffHeight
		if rootBarKey == "primary" then
			rootHeight, rootEffHeight = GetSizes(settings.bar.height)
		else
			local rootBarSettings = self:GetBarSettings(layoutSettings, rootBarKey)
			local rootGroup = barGroups[rootBarKey]
			rootHeight, rootEffHeight = self:GetMultiNodeBarTotalHeight(rootBarKey, rootBarSettings, rootGroup, targetWidth)
			if rootHeight == 0 then
				rootHeight, rootEffHeight = GetSizes((rootBarSettings and rootBarSettings.height) or settings.bar.height)
			end
		end
		if targetHeight then rootHeight, rootEffHeight = targetHeight, targetHeight end

		rootMetadata[rootBarKey] = {
			wrapper = wrapper,
			effectiveWidth = rootEffWidth,
			effectiveHeight = rootEffHeight,
			configuredWidth = rootWidth,
			configuredHeight = rootHeight,
			editModeEnabled = TRB.Functions.EditMode:IsLayoutEnabled(nil, rootBarKey),
			anchorFrameKey = anchorFrameKey,
			customFrameName = customFrameName,
			anchorFrame = anchorFrame,
			anchorPoint = TRB.Functions.EditMode:GetAnchorPoint(nil, rootBarKey),
			attachPoint = TRB.Functions.EditMode:GetAttachPoint(nil, rootBarKey),
			xOffset = TRB.Functions.EditMode:GetHorizontalOffset(nil, rootBarKey),
			yOffset = TRB.Functions.EditMode:GetVerticalOffset(nil, rootBarKey),
			useAnchorFrame = useAnchorFrame,
			-- Backward compat: synthesized anchorMode/anchorOffset for callers that still use them
			anchorMode = TRB.Functions.EditMode:GetAnchorMode(nil, rootBarKey),
			anchorOffset = TRB.Functions.EditMode:GetVerticalOffset(nil, rootBarKey),
			useCdm = useAnchorFrame,  -- backward compat alias
		}
	end

	-- Primary root's effectiveWidth is the canonical one for secondary bar width matching
	local primaryRootKey = barKeyToRoot["primary"] or "primary"
	local primaryRootMeta = rootMetadata[primaryRootKey]
	local configuredWidth, effectiveWidth = GetSizes(settings.bar.width)
	if primaryRootMeta then
		configuredWidth, effectiveWidth = primaryRootMeta.configuredWidth, primaryRootMeta.effectiveWidth
	end
	barGroups.configuredWidth, barGroups.effectiveWidth = configuredWidth, effectiveWidth

	-- Store per-root sizes for ResolveBarWidth
	barGroups.rootConfiguredWidths, barGroups.rootEffectiveWidths = {}, {}
	-- Store per-root sizes for height matching
	barGroups.rootConfiguredHeights, barGroups.rootEffectiveHeights = {}, {}
	for rootBarKey, meta in pairs(rootMetadata) do
		barGroups.rootConfiguredWidths[rootBarKey], barGroups.rootEffectiveWidths[rootBarKey] = meta.configuredWidth, meta.effectiveWidth
		barGroups.rootConfiguredHeights[rootBarKey], barGroups.rootEffectiveHeights[rootBarKey] = meta.configuredHeight, meta.effectiveHeight
	end

	-- Parent each tree root's bar to its tree's wrapper frame
	for rootBarKey, meta in pairs(rootMetadata) do
		local rootGroup = barGroups[rootBarKey]
		if rootGroup and meta.wrapper then
			if rootGroup.containerFrame:GetParent() ~= meta.wrapper then
				rootGroup.containerFrame:SetParent(meta.wrapper)
			end
			rootGroup.containerFrame:ClearAllPoints()
			self:AnchorRootContainer(rootGroup.containerFrame, meta.editModeEnabled and "TOP" or "CENTER", meta.wrapper)
		end
	end

	-- Re-parent non-root bars to their root's wrapper frame.
	-- This is critical when a bar transitions from root to non-root: its containerFrame
	-- was parented to its own wrapper (which gets hidden), so it must be re-parented
	-- to the new root's wrapper to remain visible.
	for barKey, rootBarKey in pairs(barKeyToRoot) do
		if barKey ~= rootBarKey then
			local barGroup = barGroups[barKey]
			local rootMeta = rootMetadata[rootBarKey]
			if barGroup and rootMeta and rootMeta.wrapper then
				if barGroup.containerFrame:GetParent() ~= rootMeta.wrapper then
					barGroup.containerFrame:SetParent(rootMeta.wrapper)
				end
			end
		end
	end

	-- Configure the primary bar group
	if barGroups.primary then
		local primary = barGroups.primary
		local primaryNode = primary:GetNode(1)
		local primaryIsRoot = (primaryRootKey == "primary")

		-- If primary is NOT the root (it's a child bar in another root's tree),
		-- parent it to its root's wrapper and position via anchor
		if not primaryIsRoot then
			local rootWrapper = primaryRootMeta and primaryRootMeta.wrapper
			if rootWrapper and primary.containerFrame:GetParent() ~= rootWrapper then
				primary.containerFrame:SetParent(rootWrapper)
			end
			local primaryAnchor = self:GetBarAnchor(settings, "primary")
			if primaryAnchor and primaryAnchor.barKey and primaryAnchor.barKey ~= "screen" then
				local anchorGroup = barGroups[primaryAnchor.barKey]
				if anchorGroup then
					local ap = primaryAnchor.anchorPoint or "BOTTOM"
					local att = primaryAnchor.attachPoint or "TOP"
					local xo, yo = GetDrawnOffsets(layoutSettings, "primary", primaryAnchor)
					primary.layoutXOffset, primary.layoutYOffset = xo, yo
					primary.containerFrame:ClearAllPoints()
					primary.containerFrame:SetPoint(att, anchorGroup:GetAnchorFrame(), ap, xo, yo)
				end
			end
		end
		-- If primary IS the root, it was already parented and positioned by the per-root loop above.

		-- Primary bar width: always use effectiveWidth.
		-- effectiveWidth already accounts for CDM width matching.
		local primaryWidth = effectiveWidth

		-- Primary bar height: use effectiveHeight from root metadata if available
		-- (accounts for anchor frame height matching), otherwise fall back to settings.
		local primaryHeight = (primaryRootMeta and primaryRootMeta.effectiveHeight) or self:RoundToPixels(settings.bar.height)

		-- Primary group container matches the node's outer dimensions
		primary.containerFrame:SetWidth(primaryWidth)
		primary.containerFrame:SetHeight(primaryHeight)
		primary.layoutHeight = primaryHeight -- Store layout height for collapse/expand by ProcessBars
		primary.layoutWidth = primaryWidth -- Store layout width for collapse/expand by ProcessBars

		if primaryNode then
			-- Set frame strata
			primary:SetFrameStrata(strata)

			-- Set dimensions (outer dimensions including border)
			primaryNode:SetDimensions(primaryWidth, primaryHeight, settings.bar.border)

			-- Set frame level. Container first: SetFrameLevel on a parent shifts its children by
			-- the same delta, so levelling the node first would have it dragged off that level.
			local primaryLevel = self:GetBarFrameLevel("primary")
			primary.containerFrame:SetFrameLevel(primaryLevel)
			primaryNode:SetFrameLevel(primaryLevel)

			-- Apply fill direction from settings
			primaryNode:SetFillDirection(settings.bar.fillDirection)

			-- Primary node should fill the primary group container
			local primaryNodeFrame = primaryNode:GetFrame()
			if primaryNodeFrame then
				primaryNodeFrame:ClearAllPoints()
				primaryNodeFrame:SetAllPoints(primary.containerFrame)
			end

			-- Set min/max values
			local max = TRB.Data.character.maxResource or effectiveWidth
			if settings.maxResource ~= nil and settings.maxResource.enabled == true and settings.maxResource.value > 0 then
				max = math.min(settings.maxResource.value * TRB.Data.resourceFactor, TRB.Data.character.maxResource or max)
			end
			primaryNode:SetMinMax(0, max)

			primary:SetDragAndDrop(false, settings)

			-- Show the primary bar (now parented directly to UIParent)
			primary:Show()
			primaryNode:Show()

			-- If render transition is active, keep it hidden (alpha 0) despite the Show() call
			if self:IsRenderTransitionActive() then
				SetBarGroupsAlpha(0)
			end
		end
	end


	-- Configure secondary bar groups (combo points, arcane charges, runes, etc.)
	-- DRUID SPECIAL CASE: layoutSettings already has Feral's comboPoints merged in
	-- (done above, before BuildAnchorForest) so we can use it directly.
	local hasComboPointSettings = layoutSettings.comboPoints ~= nil

	if barGroups.secondary and hasComboPointSettings then
		-- Resolve anchor group for secondary bar from settings
		local secondaryAnchorKey
		if forest["secondary"] ~= nil then
			secondaryAnchorKey = "screen"
		else
			local secondaryAnchor = self:GetBarAnchor(layoutSettings, "secondary")
			secondaryAnchorKey = effectiveParentOf["secondary"] or ((secondaryAnchor and secondaryAnchor.barKey) or "primary")
		end
		local secondaryAnchorGroup
		if secondaryAnchorKey ~= "screen" then
			secondaryAnchorGroup = barGroups[secondaryAnchorKey] or barGroups.primary
		end
		-- secondaryAnchorGroup may be nil if barKey="screen"; ConstructAnchoredBarGroup handles this
		-- Some secondary resources use stepped min/max (i-1, i) instead of discrete (0, 1); the spec's
		-- descriptor says which.
		local secondaryMinMaxMode = self:GetSecondaryMinMaxMode()
		self:ConstructSecondaryBarGroup(layoutSettings, secondaryAnchorGroup, barGroups.secondary, false, secondaryMinMaxMode == "stepped" and "stepped" or nil)
		-- A "resource" secondary (a true 0..max bar whose values may be secret) keeps node 1 in that
		-- range so SetValue() works without scaling/clamping.
		if secondaryMinMaxMode == "resource" then
			local sfNode = barGroups.secondary:GetNode(1)
			if sfNode then
				self:ApplySecondaryNodeMinMax(sfNode, 1, secondaryMinMaxMode)
			end
		end

	elseif barGroups.secondary then
		-- No combo point settings for this spec/configuration - hide the secondary bar
		barGroups.secondary:Hide()
	end

	-- Clear RGBA memoization cache so AdjustThresholdDisplay recalculates colors correctly
	-- This fixes a bug where moving the bar caused threshold colors to reset and stay wrong
	if TRB.Data.cache and TRB.Data.cache.values then
		TRB.Functions.Character:ResetColorCaches()
	end

	-- Configure health bar group (apply appearance immediately to ensure textures are set)
	if barGroups.health and settings.healthBar then
		-- Resolve anchor group for health bar from settings
		local healthAnchorKey
		if forest["health"] ~= nil then
			healthAnchorKey = "screen"
		else
			local healthAnchor = self:GetBarAnchor(layoutSettings, "health")
			healthAnchorKey = effectiveParentOf["health"] or ((healthAnchor and healthAnchor.barKey) or "primary")
		end
		local healthAnchorGroup
		if healthAnchorKey ~= "screen" then
			healthAnchorGroup = barGroups[healthAnchorKey] or barGroups.primary
		end
		-- healthAnchorGroup may be nil if barKey="screen"; ConstructAnchoredBarGroup handles this
		self:ConstructHealthBarGroup(layoutSettings, healthAnchorGroup, barGroups.health, true)
	end

	-- Configure custom bar groups from the registry (stagger, defensives, mana, etc.)
	self:ApplyCustomBarGroupsLayout(layoutSettings, barGroups)
	-- Re-apply anchored groups in tree order so every descendant measures its anchor
	-- after that anchor has been resized in this layout pass.
	self:ApplyAnchoredBarGroupsLayoutInTreeOrder(layoutSettings, barGroups, forest)

	-- Driven off the groups themselves so a new bar's Smooth checkbox works without being listed here.
	-- Self-driven bars (cast bars, GCD, mirror timers) fill from their own updaters.
	if settings.displayBar then
		for barKey, barGroup in pairs(barGroups) do
			local barDisplaySettings = settings.displayBar[barKey]
			if barDisplaySettings ~= nil and type(barGroup) == "table" and barGroup.SetSmooth ~= nil and
				not TRB.Classes.BarTypeRegistry:IsSelfDriven(barKey) then
				-- A timer-driven fill has no Smooth option, and a preset or copied entry may still carry one.
				local barDef = TRB.Classes.BarTypeRegistry:GetInstance():Get(barKey)
				barGroup:SetSmooth(barDisplaySettings.smooth == true and not (barDef ~= nil and barDef.timerDrivenFill == true))
			end
		end
	end

	-- ========================
	-- Collapse settings-based hidden bars' container frames to 0 dimensions.
	-- Hidden bars are still in the tree as positioning scaffolds (SetPoint anchors
	-- remain valid), but with 0 height/width their anchor points converge, so children
	-- anchored to them slide together instead of leaving a blank gap.
	-- Both dimensions are collapsed to support all stacking orientations:
	-- height=0 for vertical stacking (TOP/BOTTOM anchors), width=0 for horizontal stacking.
	-- Uses IsBarVisible (settings-only) rather than IsBarVisibleForLayout (form-aware)
	-- because at construction time the Druid's current shapeshift form may not be
	-- known yet. Runtime form-based collapse is handled by ProcessBars after
	-- HideResourceBar determines the correct visibility per form.
	-- Also consults IsBarTalentGatedHidden so talent-gated bars (e.g., Holy Priest's
	-- Lightweaver) collapse at layout time — talents are known at construction time.
	-- ========================
	for barKey, _ in pairs(barKeyToRoot) do
		if not self:IsBarVisible(layoutSettings, barKey, false) or self:IsBarTalentGatedHidden(barKey) then
			local barGroup = barGroups[barKey]
			if barGroup and barGroup.containerFrame then
				barGroup.containerFrame:SetHeight(0.001)
				barGroup.containerFrame:SetWidth(0.001)
			end
		end
	end

	-- ========================
	-- Per-root wrapper positioning (replaces single-wrapper positioning)
	-- Each root bar tree gets its own wrapper with independent anchor settings
	-- ========================
	for rootBarKey, meta in pairs(rootMetadata) do
		local wrapperFrame = meta.wrapper
		wrapperFrame:ClearAllPoints()

		if meta.useAnchorFrame then
			-- Anchored to another frame: set point using anchor/attach points + offsets
			local targetFrame = meta.anchorFrame
			if targetFrame then
				wrapperFrame:SetPoint(meta.attachPoint, targetFrame, meta.anchorPoint, meta.xOffset, meta.yOffset)
			else
				-- Frame not available (shouldn't reach here due to useAnchorFrame check)
				wrapperFrame:SetPoint("CENTER", UIParent, "CENTER", 0, -200)
			end
		elseif meta.editModeEnabled then
			-- Edit Mode enabled + Free Position
			local editModePosition = TRB.Functions.EditMode:GetActivePosition(rootBarKey)
			if editModePosition and editModePosition.point then
				wrapperFrame:SetPoint(editModePosition.point, editModePosition.x, editModePosition.y)
			else
				-- No saved Edit Mode position yet; use root bar's screen position as default
				local rootAnchor = self:GetBarAnchor(layoutSettings, rootBarKey)
				local xPos = (rootAnchor and rootAnchor.barKey == "screen" and rootAnchor.xOffset) or settings.bar.xPos or 0
				local yPos = (rootAnchor and rootAnchor.barKey == "screen" and rootAnchor.yOffset) or settings.bar.yPos or -200
				wrapperFrame:SetPoint("CENTER", UIParent, "CENTER", xPos, yPos)
			end
		else
			-- Edit Mode disabled - use root bar's screen position
			local rootAnchor = self:GetBarAnchor(layoutSettings, rootBarKey)
			local xPos = (rootAnchor and rootAnchor.barKey == "screen" and rootAnchor.xOffset) or settings.bar.xPos or 0
			local yPos = (rootAnchor and rootAnchor.barKey == "screen" and rootAnchor.yOffset) or settings.bar.yPos or -200
			wrapperFrame:SetPoint("CENTER", UIParent, "CENTER", xPos, yPos)
			-- Legacy mode: wrapper matches root bar dimensions
			wrapperFrame:SetSize(meta.effectiveWidth, meta.effectiveHeight)
		end
	end

	-- Re-register tree roots BEFORE sizing so stale wrapper frames (from bars that
	-- changed from root to non-root) are hidden and new roots are registered.
	-- This must happen before CDM anchoring/UpdateWrapperSize because RegisterTreeRoot
	-- calls UpdateWrapperSize internally, and we want the explicit sizing below to
	-- be the final authority on wrapper dimensions.
	TRB.Functions.EditMode:RegisterAllTreeRoots()

	-- Re-show wrappers for ALL current layout roots (including bars promoted to roots
	-- because their parent was hidden). RegisterAllTreeRoots uses includeHidden=true
	-- (for Edit Mode), so it doesn't see promoted roots and hides their wrappers.
	for rootBarKey, meta in pairs(rootMetadata) do
		if meta.wrapper then
			meta.wrapper:Show()
		end
	end

	-- Per-root anchor frame positioning / wrapper sizing (must be done after all bars are laid out)
	for rootBarKey, meta in pairs(rootMetadata) do
		if meta.useAnchorFrame then
			self:ApplyAnchorFramePositioning(barGroups, meta, layoutSettings, rootBarKey)
		else
			TRB.Functions.EditMode:UpdateWrapperSize(layoutSettings, rootBarKey)
		end
	end

	-- There may be class-specific updates needed after layout changes. Only run this if we're not looping.
	TRB.Functions.Class:CheckCharacter()

	-- Construction re-shows every settings-visible group, so runtime-hidden bars (form, combat) need a
	-- fresh ProcessBars pass or they stay revealed until the next unrelated dirty mark.
	TRB.Functions.BarVisibility:MarkDirty()
	self:HideResourceBar()
	TRB.Functions.Preview:Refresh()
end

---Applies anchor frame positioning to the bar groups wrapper.
---Updates wrapper size to encompass all bars, then anchors using 9-point system.
---@param barGroups table<string, TRB.Classes.BarGroup>
---@param meta table # Root metadata from ApplyBarGroupsLayout (includes anchorFrame, anchorPoint, attachPoint, etc.)
---@param settings table? # Settings for dimension calculations
---@param rootBarKey string # The root bar key for this tree
function TRB.Functions.Bar:ApplyAnchorFramePositioning(barGroups, meta, settings, rootBarKey)
	if not barGroups then
		return
	end

	local targetFrame = meta.anchorFrame
	if not targetFrame then
		return
	end

	rootBarKey = rootBarKey or "primary"
	local wrapperFrame = TRB.Functions.EditMode:GetWrapperFrame(rootBarKey)
	if not wrapperFrame then
		return
	end

	-- CRITICAL: In Edit Mode, include ALL bars (even hidden ones) in wrapper calculations.
	local includeHidden = TRB.Functions.EditMode:IsShowingAllBars()

	-- Calculate wrapper layout for this specific root's tree
	local totalWidth, totalHeight, extendAbove, extendBelow, baseOffsetX = TRB.Functions.EditMode:CalculateWrapperLayout(settings, includeHidden, rootBarKey)

	-- Update wrapper frame size to encompass all bars in this tree.
	-- Match the free-position wrapper path: the wrapper uses the calculated bounds,
	-- while the root bar is offset inside it according to the tree extents.
	wrapperFrame:SetWidth(totalWidth)
	wrapperFrame:SetHeight(totalHeight)

	-- Reposition the root bar within the wrapper.
	local rootGroup = barGroups[rootBarKey]
	if rootGroup then
		rootGroup.containerFrame:ClearAllPoints()
		self:AnchorRootContainer(rootGroup.containerFrame, "TOP", wrapperFrame, baseOffsetX, -extendAbove)
	end

	-- Anchor the wrapper to the target frame using the 9-point system
	wrapperFrame:ClearAllPoints()
	wrapperFrame:SetPoint(meta.attachPoint, targetFrame, meta.anchorPoint, meta.xOffset, meta.yOffset)
end

---@deprecated Use ApplyAnchorFramePositioning instead.
---Applies Cooldown Manager anchoring to the bar groups (backward compat wrapper)
---@param barGroups table<string, TRB.Classes.BarGroup>
---@param anchorMode string # "above" or "below"
---@param anchorOffset number # Vertical offset in pixels
---@param effectiveWidth number # The width being used (may be CDM-matched)
---@param settings table? # Settings for dimension calculations
---@param rootBarKey string # The root bar key for this tree
function TRB.Functions.Bar:ApplyCooldownManagerAnchoring(barGroups, anchorMode, anchorOffset, effectiveWidth, settings, rootBarKey)
	local cdmFrame = TRB.Functions.EditMode:GetCooldownManagerFrame()
	if not cdmFrame then
		return
	end

	-- Build a synthetic meta table for the new function
	local attachPoint, anchorPoint, yOff
	if anchorMode == "above" then
		attachPoint = "BOTTOM"
		anchorPoint = "TOP"
		yOff = anchorOffset
	else
		attachPoint = "TOP"
		anchorPoint = "BOTTOM"
		yOff = -anchorOffset
	end

	local meta = {
		anchorFrame = cdmFrame,
		anchorPoint = anchorPoint,
		attachPoint = attachPoint,
		xOffset = 0,
		yOffset = yOff,
		effectiveWidth = effectiveWidth,
	}

	self:ApplyAnchorFramePositioning(barGroups, meta, settings, rootBarKey)
end


---Lightweight wrapper refresh that recalculates wrapper/CDM positioning without
---triggering a full bar reconstruction or render transition.
---Called when the visible set of bars changes (e.g., Druid form switch) so that
---the wrapper size, root bar offset, and CDM anchor are updated to match.
function TRB.Functions.Bar:RefreshWrapperPositioning()
	local barGroups = TRB.Frames.barGroups
	if not barGroups or not barGroups.primary then
		return
	end

	-- Get current spec settings. Use the class-resolved display settings so form-aware
	-- classes (Druid) use the form-spec settings here. Falls back to the active
	-- compositeKey for all other classes.
	local settings
	settings = TRB.Functions.Class:GetActiveDisplaySettings()
	if not settings and TRB.Data.specCache and TRB.Data.character.compositeKey then
		local specCache = TRB.Data.specCache[TRB.Data.character.compositeKey]
		if specCache then
			settings = specCache.settings
		end
	end
	if not settings then
		return
	end

	local editModeLayoutEnabled = TRB.Functions.EditMode:IsLayoutEnabled()

	-- A spec borrowing another spec's combo point settings (descriptor `secondary.sharedFrom`) builds
	-- its forest with those dimensions.
	local layoutSettings = settings
	if barGroups.secondary then
		layoutSettings = self:ResolveSharedSecondarySettings(settings, true)
	end
	layoutSettings = self:ResolveFormIndependentBarSettings(layoutSettings)

	-- Build forest to iterate per-root (include hidden bars as scaffolds)
	local forest = self:BuildAnchorForest(layoutSettings, barGroups, false, true)

	for rootBarKey, _ in pairs(forest) do
		local anchorFrameKey = TRB.Functions.EditMode:GetAnchorFrameKey(nil, rootBarKey)
		local customFrameName = TRB.Functions.EditMode:GetCustomFrameName(nil, rootBarKey)
		local anchorFrame = TRB.Functions.EditMode:GetAnchorFrame(anchorFrameKey, customFrameName)
		local rootEditEnabled = TRB.Functions.EditMode:IsLayoutEnabled(nil, rootBarKey)
		local useAnchorFrame = rootEditEnabled and anchorFrameKey ~= "none" and anchorFrame ~= nil

		if useAnchorFrame then
			local rootEffWidth = (barGroups.rootEffectiveWidths and barGroups.rootEffectiveWidths[rootBarKey]) or barGroups.effectiveWidth or settings.bar.width
			local meta = {
				anchorFrame = anchorFrame,
				anchorPoint = TRB.Functions.EditMode:GetAnchorPoint(nil, rootBarKey),
				attachPoint = TRB.Functions.EditMode:GetAttachPoint(nil, rootBarKey),
				xOffset = TRB.Functions.EditMode:GetHorizontalOffset(nil, rootBarKey),
				yOffset = TRB.Functions.EditMode:GetVerticalOffset(nil, rootBarKey),
				effectiveWidth = rootEffWidth,
			}
			self:ApplyAnchorFramePositioning(barGroups, meta, layoutSettings, rootBarKey)
		else
			TRB.Functions.EditMode:UpdateWrapperSize(layoutSettings, rootBarKey)
		end
	end

	-- Druid form-switch: hide/show wrappers for form-dependent tree roots (e.g., combo
	-- points hidden when not in cat form, mana hidden when not in moonkin form).
	TRB.Functions.EditMode:RefreshFormWrapperVisibility(layoutSettings, forest)
end


---Applies textures/colors to existing bar groups (OOP system only).
---This is intentionally separate from layout so moving/resizing doesn't inadvertently reset bar colors.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
function TRB.Functions.Bar:ApplyBarGroupsAppearance(settings, barGroups)
	if settings == nil or settings.bar == nil or barGroups == nil then
		return
	end

	local function GetActiveCastingOverlayFullHeight(slot, castingSettings, spendingSettings)
		if slot and slot.insetClipFrame and slot.insetClipFrame:IsShown() and spendingSettings and spendingSettings.enabled then
			return spendingSettings.fullHeight == true
		end
		return castingSettings and castingSettings.fullHeight == true
	end

	self:TouchRenderTransition(0.35)

	-- If render transition is active, force alpha 0 to prevent flicker
	if self:IsRenderTransitionActive() then
		SetBarGroupsAlpha(0)
	end

	-- Clear color caches to ensure colors are re-applied after ApplyBackdrop resets frames
	TRB.Functions.Color:MarkPaintStale()
	wipe(TRB.Data.cache.colors.border)
	wipe(TRB.Data.cache.colors.backdrop)

	local secondaryCastingSettings
	local secondarySpendingSettings
	local secondaryCastingTexture
	if settings.colors and settings.colors.comboPoints and (settings.colors.comboPoints.casting or settings.colors.comboPoints.spending) then
		secondaryCastingSettings = settings.colors.comboPoints.casting
		secondarySpendingSettings = settings.colors.comboPoints.spending
		secondaryCastingTexture = settings.textures.comboPointsCastingBar or settings.textures.castingBar or settings.textures.resourceBar
	else
		secondaryCastingSettings = settings.colors and settings.colors.bar and settings.colors.bar.casting
		secondarySpendingSettings = settings.colors and settings.colors.bar and settings.colors.bar.spending
		secondaryCastingTexture = settings.textures.castingBar or settings.textures.resourceBar
	end

	if barGroups.primary then
		local primaryNode = barGroups.primary:GetNode(1)
		if primaryNode then
			primaryNode:SetTextures(
				settings.textures.resourceBar,
				settings.textures.border,
				settings.textures.background
			)
			primaryNode:ApplyEndCap(settings.colors.bar.endCap, settings.colors.bar.border.color)
			TRB.Functions.Color:ApplyFillColor(primaryNode, settings.colors.bar.base)
			primaryNode:SetBorderColor(settings.colors.bar.border.color)
			primaryNode:SetBackgroundColorFromString(settings.colors.bar.background.color)
			primaryNode:SetFrameLevel(self:GetBarFrameLevel("primary"))

			-- Apply casting overlay appearance via named slot (if it exists)
			local castingSlot = primaryNode:GetOverlaySlot("casting")
			if castingSlot then
				local castingTexture = settings.textures.castingBar or settings.textures.resourceBar
				local castingColor = settings.colors.bar.casting
				local spendingSettings = settings.colors.bar.spending
				castingSlot.texture = castingTexture
				castingSlot:SetFullHeight(GetActiveCastingOverlayFullHeight(castingSlot, castingColor, spendingSettings))
				if castingColor then
					castingSlot.color = castingColor
				end
				-- Resolve spending color for inset overlay
				local spendingColor = castingColor
				if spendingSettings and spendingSettings.enabled and spendingSettings.color then
					spendingColor = spendingSettings
				end
				castingSlot.spendingColor = spendingColor
				castingSlot:RefreshAppearance()
			end
		end
	end

	-- Apply casting overlay appearance on secondary bar nodes (if they exist)
	if barGroups.secondary then
		for i = 1, barGroups.secondary:GetNodeCount() do
			local secondaryNode = barGroups.secondary:GetNode(i)
			if secondaryNode then
				local secCastingSlot = secondaryNode:GetOverlaySlot("casting")
				if secCastingSlot then
					secCastingSlot.texture = secondaryCastingTexture
					secCastingSlot:SetFullHeight(GetActiveCastingOverlayFullHeight(secCastingSlot, secondaryCastingSettings, secondarySpendingSettings))
					if secondaryCastingSettings then
						secCastingSlot.color = secondaryCastingSettings
					end
					local secSpendingColor = secondaryCastingSettings
					if secondarySpendingSettings and secondarySpendingSettings.enabled and secondarySpendingSettings.color then
						secSpendingColor = secondarySpendingSettings
					end
					secCastingSlot.spendingColor = secSpendingColor
					secCastingSlot:RefreshAppearance()
				end
			end
		end
	end

	-- A spec whose secondary bar borrows another spec's combo point settings (descriptor
	-- `secondary.sharedFrom`, e.g. non-Feral Druids: no comboPoints of their own, but a secondary bar
	-- group for combo points in cat form) needs that spec's COMPLETE combo point data (dimensions AND
	-- colors) before the secondary bar can be styled. If any piece is missing (e.g. during early
	-- initialization before the other spec's FillSpecializationCacheSettings has run), or the borrowing
	-- is switched off for this spec, skip combo point appearance.
	local hasComboPointSettings = settings.comboPoints ~= nil and settings.colors ~= nil and settings.colors.comboPoints ~= nil
	local effectiveSettings = settings
	local activeDescriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	local secondaryColorsBarKey = activeDescriptor and activeDescriptor.secondary and activeDescriptor.secondary.colorsBarKey
	if activeDescriptor and activeDescriptor.secondary and activeDescriptor.secondary.sharedFrom then
		local resolved, borrowed, sharedSettings = self:ResolveSharedSecondarySettings(settings, false)
		if borrowed and sharedSettings and sharedSettings.colors and sharedSettings.colors.comboPoints then
			hasComboPointSettings = true
			effectiveSettings = resolved
		else
			hasComboPointSettings = false
		end
	end

	if barGroups.secondary and hasComboPointSettings then
		local secondaryMinMaxMode = self:GetSecondaryMinMaxMode()
		for i = 1, barGroups.secondary.maxNodes do
			local node = barGroups.secondary:GetNode(i)
			if node then
				node:SetTextures(
					effectiveSettings.textures.comboPointsBar,
					effectiveSettings.textures.comboPointsBorder,
					effectiveSettings.textures.comboPointsBackground
				)

				-- Secondary node min/max belongs with appearance (initial construct / appearance updates),
				-- not with layout (move/resize), to avoid clamping current values.
				self:ApplySecondaryNodeMinMax(node, i, secondaryMinMaxMode)
				if secondaryMinMaxMode == "stepped" then
					-- Stepped secret counts: the highest progressed node is unknowable, so no end cap
					node:ApplyEndCap(nil)
				else
					node:ApplyEndCap(effectiveSettings.colors.comboPoints.endCap, effectiveSettings.colors.comboPoints.border.color)
				end
				node:SetBorderColor(effectiveSettings.colors.comboPoints.border.color)
				node:SetBackgroundColorFromString(effectiveSettings.colors.comboPoints.background.color)
				TRB.Functions.Color:ApplyFillColor(node, effectiveSettings.colors.comboPoints.base)
				node:SetFrameLevel(self:GetBarFrameLevel("secondary"))
			end
		end
	elseif barGroups.secondary and not hasComboPointSettings and secondaryColorsBarKey ~= nil
		and settings.colors and settings.colors.bars and settings.colors.bars[secondaryColorsBarKey]
		and settings.textures then
		-- A secondary bar drawn with a custom bar's colors gets them here, so options changes reach its nodes.
		local barColors = settings.colors.bars[secondaryColorsBarKey]
		local firstNodeKey = TRB.Classes.BarTypeRegistry:GetInstance():Get(secondaryColorsBarKey).nodeColors[1].key
		for i = 1, barGroups.secondary.maxNodes do
			local node = barGroups.secondary:GetNode(i)
			if node then
				node:SetTextures(
					settings.textures.comboPointsBar,
					settings.textures.comboPointsBorder,
					settings.textures.comboPointsBackground
				)
				node:SetMinMax(0, 1)
				node:ApplyEndCap(barColors.endCap, barColors.border.color)
				node:SetBorderColor(barColors.border.color)
				node:SetBackgroundColorFromString(barColors.background.color)
				TRB.Functions.Color:ApplyFillColor(node, barColors.nodeColors[firstNodeKey])
				node:SetFrameLevel(self:GetBarFrameLevel("secondary"))
			end
		end
	end

	-- Apply health bar appearance
	if barGroups.health and settings.healthBar and settings.colors.healthBar then
		local healthNode = barGroups.health:GetNode(1)
		if healthNode then
			healthNode:SetTextures(
				settings.textures.healthBar,
				settings.textures.healthBorder,
				settings.textures.healthBackground
			)
			healthNode:ApplyEndCap(settings.colors.healthBar.endCap, settings.colors.healthBar.border.color)
			healthNode:SetBorderColor(settings.colors.healthBar.border.color)
			healthNode:SetBackgroundColorFromString(settings.colors.healthBar.background.color)
			-- SetTextures may reset the fill, which only the health curve colors, so reapply its last result.
			local snapshotData = TRB.Data.snapshotData
			if snapshotData ~= nil then
				TRB.Functions.Character:FlushHealthValues()
				healthNode:SetColorCurve(snapshotData.attributes.healthColor)
			end
			healthNode:SetFrameLevel(self:GetBarFrameLevel("health"))

			-- Apply absorb overlay appearance via named slot (if it exists)
			local absorbSlot = healthNode:GetOverlaySlot("absorb")
			if absorbSlot then
				absorbSlot.texture = settings.textures.absorbBar
				if settings.colors.healthBar.absorb then
					absorbSlot.color = settings.colors.healthBar.absorb
					absorbSlot:SetFullHeight(settings.colors.healthBar.absorb.fullHeight == true)
				end
				absorbSlot:RefreshAppearance()
			end

			-- Apply incoming heal overlay appearance via named slot (if it exists)
			local incomingHealSlot = healthNode:GetOverlaySlot("incomingHeal")
			if incomingHealSlot then
				incomingHealSlot.texture = settings.textures.incomingHealBar
				if settings.colors.healthBar.incomingHeal then
					incomingHealSlot.color = settings.colors.healthBar.incomingHeal
					incomingHealSlot:SetFullHeight(settings.colors.healthBar.incomingHeal.fullHeight == true)
				end
				incomingHealSlot:RefreshAppearance()
			end

			-- Apply heal absorb overlay appearance via named slot (if it exists)
			local healAbsorbSlot = healthNode:GetOverlaySlot("healAbsorb")
			if healAbsorbSlot then
				healAbsorbSlot.texture = settings.textures.healAbsorbBar
				if settings.colors.healthBar.healAbsorb then
					healAbsorbSlot.color = settings.colors.healthBar.healAbsorb
					healAbsorbSlot:SetFullHeight(settings.colors.healthBar.healAbsorb.fullHeight == true)
				end
				healAbsorbSlot:RefreshAppearance()
			end
		end
	end

	-- Apply custom bar group appearances from the registry (stagger, defensives, mana, etc.)
	self:ApplyCustomBarGroupsAppearance(settings, barGroups)

	-- Note: TriggerResourceBarUpdates is NOT called here because this function may be called
	-- from EventRegistration before talents/spells are set up. The caller is responsible for
	-- triggering updates after all setup is complete.
end

---Whether a health overlay's inputs all match its last update, recording them when they don't. Health
---values can be secret, so they compare by healthValuesVersion; every setting the overlay reads compares directly.
---@param slot TRB.Classes.OverlaySlot
---@param colorEntry table?
---@param texture string?
---@param healthNode TRB.Classes.BarNode
---@return boolean
local function HealthOverlayUnchanged(slot, colorEntry, texture, healthNode)
	local version = TRB.Functions.Character.healthValuesVersion
	local enabled = colorEntry ~= nil and colorEntry.enabled == true
	local mode = colorEntry and colorEntry.mode
	local fullHeight = colorEntry and colorEntry.fullHeight == true
	local color = colorEntry and colorEntry.color
	local record = slot.healthInputs
	if record == nil then
		record = {}
		slot.healthInputs = record
	elseif record.version == version and record.hasEntry == (colorEntry ~= nil) and record.enabled == enabled
		and record.mode == mode and record.fullHeight == fullHeight and record.color == color and record.texture == texture
		and record.width == healthNode.width and record.height == healthNode.height and record.fillDirection == healthNode.fillDirection then
		return true
	end
	record.version = version
	record.hasEntry = colorEntry ~= nil
	record.enabled = enabled
	record.mode = mode
	record.fullHeight = fullHeight
	record.color = color
	record.texture = texture
	record.width = healthNode.width
	record.height = healthNode.height
	record.fillDirection = healthNode.fillDirection
	return false
end

---Updates the absorb shield overlay on the health bar node.
---Lazily creates the overlay, sets min/max/value, applies texture and color, and shows/hides.
---Supports four display modes:
---  "overlay" (default): fills from the left edge of the bar up to the absorb amount.
---  "appended": visually appends the absorb region to the right of the current health fill,
---              using a clip frame so it never extends past the bar's right boundary.
---  "appendedOverflow": appended mode that can scale beyond the bar width when the absorb exceeds max health.
---  "inset": reverse-fill absorb bar RIGHT-anchored to the health fill's RIGHT edge,
---           filling leftward to show absorb "eating into" visible health.
---@param healthNode TRB.Classes.BarNode # The health bar node
---@param snapshotData TRB.Classes.SnapshotData # The current snapshot data
---@param settings table # The spec cache settings (specCacheSettings)
function TRB.Functions.Bar:UpdateHealthBarAbsorbOverlay(healthNode, snapshotData, settings)
	if not healthNode then return end

	local absorbSlot = healthNode:GetOrCreateOverlaySlot("absorb")

	local absorbColorEntry = settings.colors.healthBar and settings.colors.healthBar.absorb
	if HealthOverlayUnchanged(absorbSlot, absorbColorEntry, settings.textures.absorbBar, healthNode) then
		return
	end
	if absorbColorEntry then
		absorbSlot:SetFullHeight(absorbColorEntry.fullHeight == true)
	end
	if not absorbColorEntry or not absorbColorEntry.enabled then
		absorbSlot:HideAll()
		return
	end

	local absorbMode = absorbColorEntry.mode or "overlay"
	local healthMax = snapshotData.attributes.healthMax or 1
	local absorbAmount = snapshotData.attributes.absorb or 0
	local hasAbsorb = issecretvalue(absorbAmount) or absorbAmount > 0

	-- Store for RefreshAppearance
	absorbSlot.texture = settings.textures.absorbBar
	absorbSlot.color = absorbColorEntry

	if absorbMode == "appended" or absorbMode == "appendedOverflow" then
		-- Appended mode: absorb bar anchored to health fill's leading edge, inside a clip frame
		-- Overflow variant disables clipping and scales the overlay bar when absorb exceeds max health
		absorbSlot:HideOverlay()
		absorbSlot:HideInsetOverlay()
		absorbSlot:CreateAppendedOverlay()

		-- Compute the fill-axis inner dimension (width for horizontal fills, height for vertical fills)
		local isVerticalFill = self:IsVerticalFill(healthNode.fillDirection)
		-- Use the FULL bar dimension (not border-subtracted): the primary StatusBar fill spans the
		-- whole frame with the border drawn over its edge, so the overlay must match that full scale.
		local innerFillDim = math.max(1, (isVerticalFill and (healthNode.height or 1) or (healthNode.width or 1)))

		if absorbMode == "appendedOverflow" then
			absorbSlot:SetAppendedOverlayClipping(false)
			local healthMaxNum = (not issecretvalue(healthMax)) and healthMax or 1
			local absorbNum = (not issecretvalue(absorbAmount)) and absorbAmount or 0
			if absorbNum > healthMaxNum and healthMaxNum > 0 then
				local overflowDim = innerFillDim * (absorbNum / healthMaxNum)
				absorbSlot:SetAppendedOverlayWidth(overflowDim)
				absorbSlot:SetAppendedOverlayMinMax(0, absorbAmount)
			else
				absorbSlot:SetAppendedOverlayWidth(innerFillDim)
				absorbSlot:SetAppendedOverlayMinMax(0, healthMax)
			end
		else
			absorbSlot:SetAppendedOverlayClipping(true)
			absorbSlot:SetAppendedOverlayWidth(innerFillDim)
			absorbSlot:SetAppendedOverlayMinMax(0, healthMax)
		end
		absorbSlot:SetAppendedOverlayValue(absorbAmount)
		absorbSlot:SetAppendedOverlayTexture(settings.textures.absorbBar)

		if settings.colors.healthBar and settings.colors.healthBar.absorb then
			absorbSlot:SetAppendedOverlayColor(settings.colors.healthBar.absorb.color)
		end

		if hasAbsorb then
			absorbSlot:ShowAppendedOverlay()
		else
			absorbSlot:HideAppendedOverlay()
		end
	elseif absorbMode == "inset" then
		-- Inset mode: reverse-fill absorb bar RIGHT anchored to health fill's RIGHT,
		-- fills leftward to show absorb "eating into" the visible health.
		absorbSlot:HideOverlay()
		absorbSlot:HideAppendedOverlay()
		absorbSlot:CreateInsetOverlay()

		absorbSlot:SetInsetOverlayMinMax(0, healthMax)
		absorbSlot:SetInsetOverlayValue(absorbAmount)
		absorbSlot:SetInsetOverlayTexture(settings.textures.absorbBar)

		if settings.colors.healthBar and settings.colors.healthBar.absorb then
			absorbSlot:SetInsetOverlayColor(settings.colors.healthBar.absorb.color)
		end

		if hasAbsorb then
			absorbSlot:ShowInsetOverlay()
		else
			absorbSlot:HideInsetOverlay()
		end
	else
		-- Overlay mode (default): fills from left edge
		absorbSlot:HideAppendedOverlay()
		absorbSlot:HideInsetOverlay()
		absorbSlot:CreateOverlay()

		absorbSlot:SetOverlayMinMax(0, healthMax)
		absorbSlot:SetOverlayValue(absorbAmount)
		absorbSlot:SetOverlayTexture(settings.textures.absorbBar)

		if settings.colors.healthBar and settings.colors.healthBar.absorb then
			absorbSlot:SetOverlayColor(settings.colors.healthBar.absorb.color)
		end

		if hasAbsorb then
			absorbSlot:ShowOverlay()
		else
			absorbSlot:HideOverlay()
		end
	end
end

---Updates the incoming heal overlay on the health bar node.
---Lazily creates the overlay, sets min/max/value, applies texture and color, and shows/hides.
---Supports four display modes:
---  "overlay" (default): fills from the left edge of the bar up to the incoming heal amount.
---  "appended": visually appends the incoming heal region to the right of the current health fill,
---              using a clip frame so it never extends past the bar's right boundary.
---  "appendedOverflow": appended mode that can scale beyond the bar width when the heal exceeds max health.
---  "inset": reverse-fill incoming heal bar RIGHT-anchored to the health fill's RIGHT edge,
---           filling leftward to show incoming heals "eating into" visible health.
---@param healthNode TRB.Classes.BarNode # The health bar node
---@param snapshotData TRB.Classes.SnapshotData # The current snapshot data
---@param settings table # The spec cache settings (specCacheSettings)
function TRB.Functions.Bar:UpdateHealthBarIncomingHealOverlay(healthNode, snapshotData, settings)
	if not healthNode then return end

	local incomingHealSlot = healthNode:GetOrCreateOverlaySlot("incomingHeal")

	local incomingHealColorEntry = settings.colors.healthBar and settings.colors.healthBar.incomingHeal
	if HealthOverlayUnchanged(incomingHealSlot, incomingHealColorEntry, settings.textures.incomingHealBar, healthNode) then
		return
	end
	if incomingHealColorEntry then
		incomingHealSlot:SetFullHeight(incomingHealColorEntry.fullHeight == true)
	end
	if not incomingHealColorEntry or not incomingHealColorEntry.enabled then
		incomingHealSlot:HideAll()
		return
	end

	local incomingHealMode = incomingHealColorEntry.mode or "overlay"
	local healthMax = snapshotData.attributes.healthMax or 1
	local incomingHealAmount = snapshotData.attributes.incomingHeal or 0
	local hasIncomingHeal = issecretvalue(incomingHealAmount) or incomingHealAmount > 0

	-- Store for RefreshAppearance
	incomingHealSlot.texture = settings.textures.incomingHealBar
	incomingHealSlot.color = incomingHealColorEntry

	if incomingHealMode == "appended" or incomingHealMode == "appendedOverflow" then
		-- Appended mode: incoming heal bar anchored to health fill's leading edge, inside a clip frame
		-- Overflow variant disables clipping and scales the overlay bar when incoming heals exceed max health
		incomingHealSlot:HideOverlay()
		incomingHealSlot:HideInsetOverlay()
		incomingHealSlot:CreateAppendedOverlay()

		-- Compute the fill-axis inner dimension (width for horizontal fills, height for vertical fills)
		local isVerticalFill = self:IsVerticalFill(healthNode.fillDirection)
		-- Use the FULL bar dimension (not border-subtracted): the primary StatusBar fill spans the
		-- whole frame with the border drawn over its edge, so the overlay must match that full scale.
		local innerFillDim = math.max(1, (isVerticalFill and (healthNode.height or 1) or (healthNode.width or 1)))

		if incomingHealMode == "appendedOverflow" then
			incomingHealSlot:SetAppendedOverlayClipping(false)
			local healthMaxNum = (not issecretvalue(healthMax)) and healthMax or 1
			local healNum = (not issecretvalue(incomingHealAmount)) and incomingHealAmount or 0
			if healNum > healthMaxNum and healthMaxNum > 0 then
				local overflowDim = innerFillDim * (healNum / healthMaxNum)
				incomingHealSlot:SetAppendedOverlayWidth(overflowDim)
				incomingHealSlot:SetAppendedOverlayMinMax(0, incomingHealAmount)
			else
				incomingHealSlot:SetAppendedOverlayWidth(innerFillDim)
				incomingHealSlot:SetAppendedOverlayMinMax(0, healthMax)
			end
		else
			incomingHealSlot:SetAppendedOverlayClipping(true)
			incomingHealSlot:SetAppendedOverlayWidth(innerFillDim)
			incomingHealSlot:SetAppendedOverlayMinMax(0, healthMax)
		end
		incomingHealSlot:SetAppendedOverlayValue(incomingHealAmount)
		incomingHealSlot:SetAppendedOverlayTexture(settings.textures.incomingHealBar)

		if settings.colors.healthBar and settings.colors.healthBar.incomingHeal then
			incomingHealSlot:SetAppendedOverlayColor(settings.colors.healthBar.incomingHeal.color)
		end

		if hasIncomingHeal then
			incomingHealSlot:ShowAppendedOverlay()
		else
			incomingHealSlot:HideAppendedOverlay()
		end
	elseif incomingHealMode == "inset" then
		-- Inset mode: reverse-fill incoming heal bar RIGHT anchored to health fill's RIGHT,
		-- fills leftward to show incoming heals "eating into" the visible health.
		incomingHealSlot:HideOverlay()
		incomingHealSlot:HideAppendedOverlay()
		incomingHealSlot:CreateInsetOverlay()

		incomingHealSlot:SetInsetOverlayMinMax(0, healthMax)
		incomingHealSlot:SetInsetOverlayValue(incomingHealAmount)
		incomingHealSlot:SetInsetOverlayTexture(settings.textures.incomingHealBar)

		if settings.colors.healthBar and settings.colors.healthBar.incomingHeal then
			incomingHealSlot:SetInsetOverlayColor(settings.colors.healthBar.incomingHeal.color)
		end

		if hasIncomingHeal then
			incomingHealSlot:ShowInsetOverlay()
		else
			incomingHealSlot:HideInsetOverlay()
		end
	else
		-- Overlay mode (default): fills from left edge
		incomingHealSlot:HideAppendedOverlay()
		incomingHealSlot:HideInsetOverlay()
		incomingHealSlot:CreateOverlay()

		incomingHealSlot:SetOverlayMinMax(0, healthMax)
		incomingHealSlot:SetOverlayValue(incomingHealAmount)
		incomingHealSlot:SetOverlayTexture(settings.textures.incomingHealBar)

		if settings.colors.healthBar and settings.colors.healthBar.incomingHeal then
			incomingHealSlot:SetOverlayColor(settings.colors.healthBar.incomingHeal.color)
		end

		if hasIncomingHeal then
			incomingHealSlot:ShowOverlay()
		else
			incomingHealSlot:HideOverlay()
		end
	end
end

---Updates the healing absorb overlay on the health bar node.
---Lazily creates the overlay, sets min/max/value, applies texture and color, and shows/hides.
---Supports four display modes:
---  "overlay" (default): fills from the left edge of the bar up to the healing absorb amount.
---  "appended": visually appends the healing absorb region to the right of the current health fill,
---              using a clip frame so it never extends past the bar's right boundary.
---  "appendedOverflow": appended mode that can scale beyond the bar width when the heal absorb exceeds max health.
---  "inset": reverse-fill heal absorb bar RIGHT-anchored to the health fill's RIGHT edge,
---           filling leftward to show healing absorbs "eating into" visible health.
---@param healthNode TRB.Classes.BarNode # The health bar node
---@param snapshotData TRB.Classes.SnapshotData # The current snapshot data
---@param settings table # The spec cache settings (specCacheSettings)
function TRB.Functions.Bar:UpdateHealthBarHealAbsorbOverlay(healthNode, snapshotData, settings)
	if not healthNode then return end

	local healAbsorbSlot = healthNode:GetOrCreateOverlaySlot("healAbsorb")

	local healAbsorbColorEntry = settings.colors.healthBar and settings.colors.healthBar.healAbsorb
	if HealthOverlayUnchanged(healAbsorbSlot, healAbsorbColorEntry, settings.textures.healAbsorbBar, healthNode) then
		return
	end
	if healAbsorbColorEntry then
		healAbsorbSlot:SetFullHeight(healAbsorbColorEntry.fullHeight == true)
	end
	if not healAbsorbColorEntry or not healAbsorbColorEntry.enabled then
		healAbsorbSlot:HideAll()
		return
	end

	local healAbsorbMode = healAbsorbColorEntry.mode or "inset"
	local healthMax = snapshotData.attributes.healthMax or 1
	local healAbsorbAmount = snapshotData.attributes.healAbsorb or 0
	local hasHealAbsorb = issecretvalue(healAbsorbAmount) or healAbsorbAmount > 0

	-- Store for RefreshAppearance
	healAbsorbSlot.texture = settings.textures.healAbsorbBar
	healAbsorbSlot.color = healAbsorbColorEntry

	if healAbsorbMode == "appended" or healAbsorbMode == "appendedOverflow" then
		-- Appended mode: heal absorb bar anchored to health fill's leading edge, inside a clip frame
		-- Overflow variant disables clipping and scales the overlay bar when heal absorb exceeds max health
		healAbsorbSlot:HideOverlay()
		healAbsorbSlot:HideInsetOverlay()
		healAbsorbSlot:CreateAppendedOverlay()

		-- Compute the fill-axis inner dimension (width for horizontal fills, height for vertical fills)
		local isVerticalFill = self:IsVerticalFill(healthNode.fillDirection)
		-- Use the FULL bar dimension (not border-subtracted): the primary StatusBar fill spans the
		-- whole frame with the border drawn over its edge, so the overlay must match that full scale.
		local innerFillDim = math.max(1, (isVerticalFill and (healthNode.height or 1) or (healthNode.width or 1)))

		if healAbsorbMode == "appendedOverflow" then
			healAbsorbSlot:SetAppendedOverlayClipping(false)
			local healthMaxNum = (not issecretvalue(healthMax)) and healthMax or 1
			local healAbsorbNum = (not issecretvalue(healAbsorbAmount)) and healAbsorbAmount or 0
			if healAbsorbNum > healthMaxNum and healthMaxNum > 0 then
				local overflowDim = innerFillDim * (healAbsorbNum / healthMaxNum)
				healAbsorbSlot:SetAppendedOverlayWidth(overflowDim)
				healAbsorbSlot:SetAppendedOverlayMinMax(0, healAbsorbAmount)
			else
				healAbsorbSlot:SetAppendedOverlayWidth(innerFillDim)
				healAbsorbSlot:SetAppendedOverlayMinMax(0, healthMax)
			end
		else
			healAbsorbSlot:SetAppendedOverlayClipping(true)
			healAbsorbSlot:SetAppendedOverlayWidth(innerFillDim)
			healAbsorbSlot:SetAppendedOverlayMinMax(0, healthMax)
		end
		healAbsorbSlot:SetAppendedOverlayValue(healAbsorbAmount)
		healAbsorbSlot:SetAppendedOverlayTexture(settings.textures.healAbsorbBar)

		if settings.colors.healthBar and settings.colors.healthBar.healAbsorb then
			healAbsorbSlot:SetAppendedOverlayColor(settings.colors.healthBar.healAbsorb.color)
		end

		if hasHealAbsorb then
			healAbsorbSlot:ShowAppendedOverlay()
		else
			healAbsorbSlot:HideAppendedOverlay()
		end
	elseif healAbsorbMode == "inset" then
		-- Inset mode: reverse-fill heal absorb bar RIGHT anchored to health fill's RIGHT,
		-- fills leftward to show healing absorbs "eating into" the visible health.
		healAbsorbSlot:HideOverlay()
		healAbsorbSlot:HideAppendedOverlay()
		healAbsorbSlot:CreateInsetOverlay()

		healAbsorbSlot:SetInsetOverlayMinMax(0, healthMax)
		healAbsorbSlot:SetInsetOverlayValue(healAbsorbAmount)
		healAbsorbSlot:SetInsetOverlayTexture(settings.textures.healAbsorbBar)

		if settings.colors.healthBar and settings.colors.healthBar.healAbsorb then
			healAbsorbSlot:SetInsetOverlayColor(settings.colors.healthBar.healAbsorb.color)
		end

		if hasHealAbsorb then
			healAbsorbSlot:ShowInsetOverlay()
		else
			healAbsorbSlot:HideInsetOverlay()
		end
	else
		-- Overlay mode (default): fills from left edge
		healAbsorbSlot:HideAppendedOverlay()
		healAbsorbSlot:HideInsetOverlay()
		healAbsorbSlot:CreateOverlay()

		healAbsorbSlot:SetOverlayMinMax(0, healthMax)
		healAbsorbSlot:SetOverlayValue(healAbsorbAmount)
		healAbsorbSlot:SetOverlayTexture(settings.textures.healAbsorbBar)

		if settings.colors.healthBar and settings.colors.healthBar.healAbsorb then
			healAbsorbSlot:SetOverlayColor(settings.colors.healthBar.healAbsorb.color)
		end

		if hasHealAbsorb then
			healAbsorbSlot:ShowOverlay()
		else
			healAbsorbSlot:HideOverlay()
		end
	end
end

---Updates all health bar overlays (absorb shield, incoming heals, healing absorbs).
---Wrapper that calls each individual overlay update function.
---@param healthNode TRB.Classes.BarNode # The health bar node
---@param snapshotData TRB.Classes.SnapshotData # The current snapshot data
---@param settings table # The spec cache settings (specCacheSettings)
function TRB.Functions.Bar:UpdateHealthBarOverlays(healthNode, snapshotData, settings)
	self:UpdateHealthBarAbsorbOverlay(healthNode, snapshotData, settings)
	self:UpdateHealthBarIncomingHealOverlay(healthNode, snapshotData, settings)
	self:UpdateHealthBarHealAbsorbOverlay(healthNode, snapshotData, settings)
end

---Whether a shared bar's node still wears the colors, End Cap, and glows PaintSharedNode last gave it from this source.
---@param node TRB.Classes.BarNode
---@param source table # The spec cache colors its own colors come from
---@return boolean
function TRB.Functions.Bar:IsSharedPaintHeld(node, source)
	local painted = node.painted
	return painted.valid and painted.source == source and painted.pass == TRB.Data.resolvedIndicators.passVersion
end

---Paints a node of a bar whose indicator colors live in TRB.Data.resolvedIndicators, such as the Health bar.
---@param node TRB.Classes.BarNode
---@param barKey string # A shared bar's key
---@param source table # The spec cache colors its own colors come from
---@param fill string|table|false # Its fill, any indicator on it already applied; false when something else paints it
---@param border string? # Its own border color
---@param background string? # Its own background color
function TRB.Functions.Bar:PaintSharedNode(node, barKey, source, fill, border, background)
	local Color = TRB.Functions.Color
	local indicators = Color:GetResolvedIndicators(barKey)
	local endCap = nil
	if indicators ~= nil then
		border = indicators.border or border
		background = indicators.background or background
		endCap = indicators.endCap
	end
	local gradients = Color:GetResolvedGradients(barKey)
	local borderGradient = gradients ~= nil and gradients.border ~= nil
	local backgroundGradient = gradients ~= nil and gradients.background ~= nil
	-- A spec bar's flat End Cap is parked elsewhere, so ApplyNodeIndicators is handed this one.
	self:PaintNode(node, barKey, fill, not borderGradient and border or false, not backgroundGradient and background or false,
		"endCap", endCap)
	if borderGradient then
		Color:ApplyResolvedBorderOrBackground(node, barKey, "border", border)
	end
	if backgroundGradient then
		Color:ApplyResolvedBorderOrBackground(node, barKey, "background", background)
	end
	-- A gradient row's color follows the resource, so its bar is painted on every pass.
	if not borderGradient and not backgroundGradient then
		node.painted.source = source
	end
end

---Renders the health bar for this frame: value, fill curve, border/background, and the overlays. The
---border and background honor any indicator targeting them (resolved by Color:ResolveIndicatorPass earlier
---in the same spec update): a flat indicator settles the color, and a gradient indicator can then turn it
---into a resource-threshold curve. The fill is already a health-threshold curve, so it isn't a target.
---Called by every spec's update in place of the health block each one used to carry.
---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param snapshotData TRB.Classes.SnapshotData
---@param settings table # The spec cache settings (specCacheSettings)
function TRB.Functions.Bar:UpdateHealthBar(barGroups, snapshotData, settings)
	local healthNode = barGroups and barGroups.health and barGroups.health:GetNode(1)
	if healthNode == nil then
		return
	end
	-- Health changes only on a read, which bumps the version; any other write to the fill moves the node's stamps.
	local version = TRB.Functions.Character.healthValuesVersion
	local valuesHeld = healthNode.appliedValuesVersion == version and healthNode.appliedValueEpoch == healthNode.valueEpoch
		and healthNode.appliedFillWrites == healthNode.fillWrites
	local paintHeld = self:IsSharedPaintHeld(healthNode, settings.colors)
	-- The overlays read nothing else: a new size or direction drops the paint too.
	if valuesHeld and paintHeld then
		return
	end
	if not valuesHeld then
		healthNode:SetMinMax(0, snapshotData.attributes.healthMax or 1)
		healthNode:SetValue(snapshotData.attributes.health or 0)
		healthNode:SetColorCurve(snapshotData.attributes.healthColor)
		healthNode.appliedValuesVersion = version
		healthNode.appliedValueEpoch = healthNode.valueEpoch
		healthNode.appliedFillWrites = healthNode.fillWrites
	end
	if not paintHeld then
		local healthColors = settings.colors.healthBar
		self:PaintSharedNode(healthNode, "healthBar", settings.colors, false, healthColors.border.color, healthColors.background.color)
	end
	self:UpdateHealthBarOverlays(healthNode, snapshotData, settings)
end

-- Reused each frame for the Pet Resource fill's base colors.
local petPowerColors = {}

---Renders Pet Health and Pet Resource from the cached pet values, as UpdateHealthBar does for the player.
---Does nothing on a spec without a pet.
---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param snapshotData TRB.Classes.SnapshotData
---@param settings table # The spec cache settings (specCacheSettings)
---@return boolean # Whether either pet bar rendered, so its bar text needs refreshing
function TRB.Functions.Bar:UpdatePetBars(barGroups, snapshotData, settings)
	local character = TRB.Data.character
	-- The groups are built only for a pet specialization, but can outlive one.
	if barGroups == nil or (barGroups.petHealth == nil and barGroups.petPower == nil)
		or not TRB.Classes.BarTypeRegistry:SpecHasPet(character.classId, character.specId) then
		return false
	end
	local attributes = snapshotData.attributes
	local rendered = false
	-- Pet values change only on a read, which bumps the version; any other write to a fill moves its node's stamps.
	local version = TRB.Functions.Character.petValuesVersion

	local healthNode = barGroups.petHealth and barGroups.petHealth:GetNode(1)
	if healthNode ~= nil and not settings.displayBar.petHealth.neverShow then
		rendered = true
		if healthNode.appliedValuesVersion ~= version or healthNode.appliedValueEpoch ~= healthNode.valueEpoch
			or healthNode.appliedFillWrites ~= healthNode.fillWrites then
			healthNode:SetMinMax(0, attributes.petHealthMax or 1)
			healthNode:SetValue(attributes.petHealth or 0)
			if attributes.petHealthColor ~= nil then
				healthNode:SetColorCurve(attributes.petHealthColor)
			end
			healthNode.appliedValuesVersion = version
			healthNode.appliedValueEpoch = healthNode.valueEpoch
			healthNode.appliedFillWrites = healthNode.fillWrites
		end
		if not self:IsSharedPaintHeld(healthNode, settings.colors) then
			local healthColors = settings.colors.bars.petHealth
			self:PaintSharedNode(healthNode, "petHealthBar", settings.colors, false, healthColors.border.color, healthColors.background.color)
		end
	end

	local powerNode = barGroups.petPower and barGroups.petPower:GetNode(1)
	if powerNode ~= nil and not settings.displayBar.petPower.neverShow then
		rendered = true
		if powerNode.appliedValuesVersion ~= version or powerNode.appliedValueEpoch ~= powerNode.valueEpoch then
			-- A pet with no power gets an empty bar.
			if attributes.petPowerType == nil then
				powerNode:SetMinMax(0, 1)
				powerNode:SetValue(0)
			else
				powerNode:SetMinMax(0, attributes.petPowerMax)
				powerNode:SetValue(attributes.petPower)
			end
			powerNode.appliedValuesVersion = version
			powerNode.appliedValueEpoch = powerNode.valueEpoch
		end
		if not self:IsSharedPaintHeld(powerNode, settings.colors) then
			local Color = TRB.Functions.Color
			local configured = settings.colors.bars.petPower
			local indicators = Color:GetResolvedIndicators("petPowerBar")
			local gradients = Color:GetResolvedGradients("petPowerBar")
			local fill = (indicators and indicators.bar) or configured.bar
			if gradients == nil or next(gradients) == nil then
				self:PaintSharedNode(powerNode, "petPowerBar", settings.colors, fill, configured.border.color, configured.background.color)
			else
				petPowerColors.bar = fill
				petPowerColors.border = (indicators and indicators.border) or configured.border.color
				petPowerColors.background = (indicators and indicators.background) or configured.background.color
				local specSettings = TRB.Data.resolvedIndicators.specSettings
				Color:ApplyNodeGradientColors(powerNode, nil, petPowerColors, gradients, TRB.Data.resource, specSettings and specSettings.overcap)
				-- ApplyNodeIndicators reads only a spec bar's flat end cap; a shared bar's lives with its other resolved colors.
				Color:ApplyResolvedEndCap(powerNode, "petPowerBar")
				TRB.Functions.Glow:ApplyIndicatorGlow(powerNode, "petPowerBar")
			end
		end
	end

	return rendered
end

---Renders the Totems bar from the cached totem slots. Does nothing on a spec without totems.
---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param snapshotData TRB.Classes.SnapshotData
---@param settings table # The spec cache settings (specCacheSettings)
---@return boolean # Whether the Totems bar needs its bar text refreshed
function TRB.Functions.Bar:UpdateTotemBars(barGroups, snapshotData, settings)
	-- Render itself does nothing unless the active specialization's slots are tracked.
	return TRB.Functions.Totems:Render(barGroups, settings)
end

---Applies the per-node Color Indicator effects: Border Glow, and the end cap color (flat or gradient),
---which outranks the cap's useBorderColor follow. Call once per node each frame, after the indicator pass.
---@param node TRB.Classes.BarNode?
---@param barKey string? # The indicator target key for this bar (e.g. "insanityBar", "runesBar")
---@param endCapElement string? # A bar with an End Cap per segment: this node's End Cap target element
---@param endCapColor string? # With endCapElement: the flat color the bar resolved for that element
function TRB.Functions.Bar:ApplyNodeIndicators(node, barKey, endCapElement, endCapColor)
	if node == nil then
		return
	end
	local resolved = TRB.Data.resolvedIndicators
	-- What another specialization resolved reads as nothing resolved.
	local isCurrent = barKey ~= nil and resolved.compositeKey == TRB.Data.character.compositeKey
	local frame = node.frame
	local gradientGlows = isCurrent and resolved.gradientGlows[barKey] or nil
	-- Only a glow claimed for the bar, or one still on the frame, needs the glow pass.
	if frame ~= nil and (frame.trbGlows ~= nil or frame.trbGradientGlowHosts ~= nil
		or (isCurrent and resolved.barGlows[barKey] ~= nil) or (gradientGlows ~= nil and gradientGlows.count > 0)) then
		TRB.Functions.Glow:ApplyIndicatorGlow(node, barKey)
	end

	if node.endCapConfig == nil then
		return
	end
	local Color = TRB.Functions.Color

	local gradients = isCurrent and resolved.gradients[barKey] or nil
	local gradient = gradients and gradients[endCapElement or "endCap"]
	if gradient ~= nil and TRB.Data.resource ~= nil then
		local curve = Color:BuildResolvedGradientCurve(gradient, node.endCapConfig.color)
		if curve ~= nil then
			node:ApplyEndCapIndicator(nil, UnitPowerPercent("player", TRB.Data.resource, true, curve))
			return
		end
	end

	if endCapElement ~= nil then
		node:ApplyEndCapIndicator(endCapColor, nil)
		return
	end
	local barEndCaps = resolved.barEndCaps
	node:ApplyEndCapIndicator(barEndCaps and barEndCaps[barKey] or nil, nil)
end

---Whether a gradient row drives a node's glow or End Cap, which follow the resource and so draw on every pass.
---@param node TRB.Classes.BarNode
---@param barKey string?
---@param endCapElement string?
---@return boolean
local function HasLiveIndicator(node, barKey, endCapElement)
	local resolved = TRB.Data.resolvedIndicators
	if barKey == nil or resolved.compositeKey ~= TRB.Data.character.compositeKey then
		return false
	end
	local glows = resolved.gradientGlows[barKey]
	if glows ~= nil and glows.count > 0 then
		return true
	end
	local gradients = resolved.gradients[barKey]
	return node.endCapConfig ~= nil and gradients ~= nil and gradients[endCapElement or "endCap"] ~= nil
end

---Paints a node's flat colors and its Color Indicator effects, and returns at once while it still wears the same ones.
---Pass false for an element something else paints, such as a curve applied after this call.
---@param node TRB.Classes.BarNode
---@param barKey string? # The indicator target key for this bar; nil applies no indicator effects
---@param fill string|table|false|nil # A color string, or a settings or indicator entry; never a table the caller reuses
---@param border string|false|nil
---@param background string|false|nil
---@param endCapElement string? # As ApplyNodeIndicators takes it
---@param endCapColor string? # As ApplyNodeIndicators takes it
---@return boolean isHeld # Whether nothing had to be drawn
function TRB.Functions.Bar:PaintNode(node, barKey, fill, border, background, endCapElement, endCapColor)
	local painted = node.painted
	local passVersion = TRB.Data.resolvedIndicators.passVersion
	if painted.valid and painted.pass == passVersion and painted.barKey == barKey and painted.fill == fill
		and painted.border == border and painted.background == background and painted.endCapElement == endCapElement
		and painted.endCapColor == endCapColor then
		return true
	end
	if barKey ~= nil then
		self:ApplyNodeIndicators(node, barKey, endCapElement, endCapColor)
	end
	if border ~= false then
		node:SetBorderColor(border)
	end
	if fill ~= false then
		TRB.Functions.Color:ApplyFillColor(node, fill)
	end
	if background ~= false then
		node:SetBackgroundColorFromString(background)
	end
	painted.pass, painted.barKey = passVersion, barKey
	painted.fill, painted.border, painted.background = fill, border, background
	painted.endCapElement, painted.endCapColor = endCapElement, endCapColor
	painted.source = nil
	painted.curved = false
	painted.valid = not HasLiveIndicator(node, barKey, endCapElement)
	return false
end

---PaintNode for a node some of whose elements a curve colors from the player's resource, such as an Overcap gradient.
---A curve is evaluated again only once that resource, the curve, or anything PaintNode draws changes.
---@param node TRB.Classes.BarNode
---@param barKey string?
---@param fill string|table|false|nil # As PaintNode takes them, for the elements no curve colors
---@param border string|false|nil
---@param background string|false|nil
---@param fillCurve LuaColorCurveObject?
---@param borderCurve LuaColorCurveObject?
---@param backgroundCurve LuaColorCurveObject?
---@param powerType Enum.PowerType # The resource the curves follow
function TRB.Functions.Bar:PaintCurvedNode(node, barKey, fill, border, background, fillCurve, borderCurve, backgroundCurve, powerType)
	local isHeld = self:PaintNode(node, barKey, fillCurve == nil and fill, borderCurve == nil and border, backgroundCurve == nil and background)
	if fillCurve == nil and borderCurve == nil and backgroundCurve == nil then
		return
	end
	local painted = node.painted
	local powerVersion = TRB.Functions.CurveMemo.powerVersion
	if isHeld and painted.curved and painted.power == powerVersion and painted.powerType == powerType
		and painted.fillCurve == fillCurve and painted.borderCurve == borderCurve and painted.backgroundCurve == backgroundCurve then
		return
	end
	if borderCurve ~= nil then
		node:SetBorderColorCurve(UnitPowerPercent("player", powerType, true, borderCurve), TRB.Functions.Color:EvaluateEndCapCurve(node, borderCurve, powerType))
	end
	if fillCurve ~= nil then
		node:SetColorCurve(UnitPowerPercent("player", powerType, true, fillCurve))
	end
	if backgroundCurve ~= nil then
		node:SetBackgroundColorCurve(UnitPowerPercent("player", powerType, true, backgroundCurve))
	end
	painted.curved, painted.power, painted.powerType = true, powerVersion, powerType
	painted.fillCurve, painted.borderCurve, painted.backgroundCurve = fillCurve, borderCurve, backgroundCurve
	painted.rowsPass = nil
end

---Whether a multi-node bar still wears the colors HoldGroup recorded, from the same inputs and indicator colors. A no drops
---the record, so whatever draws the bar next has to call HoldGroup again.
---@param group TRB.Classes.BarGroup
---@param max integer # How many nodes the bar draws
---@param count number? # What it draws them from. Leave out a secret value, and a table its owner fills again
---@param a any
---@param b any
---@param c any
---@param d any
---@return boolean
function TRB.Functions.Bar:IsGroupPaintHeld(group, max, count, a, b, c, d)
	local hold = group.hold
	if hold.painted and hold.pass == TRB.Data.resolvedIndicators.passVersion and hold.count == count and hold.max == max
		and hold.a == a and hold.b == b and hold.c == c and hold.d == d
		and (hold.power == nil or hold.power == TRB.Functions.CurveMemo.powerVersion) then
		return true
	end
	hold.painted = false
	return false
end

---Whether every node of a multi-node bar still looks the way it did when HoldGroup recorded it, so nothing has to be drawn.
---Takes the inputs IsGroupPaintHeld does.
---@param group TRB.Classes.BarGroup
---@param max integer
---@param count number?
---@param a any
---@param b any
---@param c any
---@param d any
---@return boolean
function TRB.Functions.Bar:IsGroupHeld(group, max, count, a, b, c, d)
	return self:IsGroupPaintHeld(group, max, count, a, b, c, d) and group.hold.valued
end

---Records that a multi-node bar was just drawn from these inputs. A node that has to be drawn on every pass, such as one
---whose glow follows the resource, leaves nothing to record.
---@param group TRB.Classes.BarGroup
---@param max integer
---@param count number?
---@param a any
---@param b any
---@param c any
---@param d any
function TRB.Functions.Bar:HoldGroup(group, max, count, a, b, c, d)
	local hold = group.hold
	local isCurved = false
	for x = 1, max do
		local node = group.nodes[x]
		if node ~= nil then
			local castingSlot = node.overlaySlots.casting
			-- A casting overlay draws nothing on the frame it is created.
			if not node.painted.valid or (castingSlot ~= nil and castingSlot.drawnAmount == nil) then
				hold.painted = false
				return
			end
			isCurved = isCurved or node.painted.curved == true
		end
	end
	hold.pass, hold.max, hold.count = TRB.Data.resolvedIndicators.passVersion, max, count
	hold.a, hold.b, hold.c, hold.d = a, b, c, d
	hold.power = isCurved and TRB.Functions.CurveMemo.powerVersion or nil
	hold.painted, hold.valued = true, true
end

---Updates the casting resource overlay on the primary resource bar node.
---Lazily creates the overlay, sets min/max/value, applies texture and color, and shows/hides.
---When castingAmount > 0, uses an appended overlay (resource gain, extends rightward)
---and is gated by colors.bar.casting.enabled.
---When castingAmount < 0, uses an inset overlay (resource spend, fills leftward)
---and is gated by colors.bar.spending.enabled when that setting exists.
---If the spec defines a separate spending color (colors.bar.spending) and it is enabled,
---the inset overlay uses that color instead of the casting color.
---@param node TRB.Classes.BarNode # The bar node to apply the overlay on
---@param snapshotData TRB.Classes.SnapshotData # The current snapshot data
---@param settings table # The spec cache settings (specCacheSettings)
---@param castingAmountOverride number|nil # Optional: explicit casting amount (pre-factored). When nil, reads snapshotData.casting.resourceFinal * resourceFactor.
---@param maxResourceOverride number|nil # Optional: explicit max resource. When nil, the bar's own maximum, or TRB.Data.character.maxResource when that isn't known.
---@param castingSettingsOverride table|nil # Optional casting color/settings override.
---@param spendingSettingsOverride table|nil # Optional spending color/settings override.
---@param castingTextureOverride string|nil # Optional casting texture override.
function TRB.Functions.Bar:UpdateCastingResourceOverlay(node, snapshotData, settings, castingAmountOverride, maxResourceOverride, castingSettingsOverride, spendingSettingsOverride, castingTextureOverride)
	if not node then return end

	local castingAmount = castingAmountOverride
	if castingAmount == nil then
		castingAmount = (snapshotData.casting.resourceFinal or 0) * (TRB.Data.resourceFactor or 1)
	end
	local castingSlot = node.overlaySlots.casting
	if castingAmount == 0 and (castingSlot == nil or castingSlot.drawnAmount == 0) then
		return
	end
	castingSlot = castingSlot or node:GetOrCreateOverlaySlot("casting")

	local castingSettings
	local spendingSettings
	if castingSettingsOverride ~= nil or spendingSettingsOverride ~= nil then
		castingSettings = castingSettingsOverride
		spendingSettings = spendingSettingsOverride
	else
		local barColors = settings.colors and settings.colors.bar
		castingSettings = barColors and barColors.casting
		spendingSettings = barColors and barColors.spending
	end
	local maxResource = maxResourceOverride or node.rangeMax or TRB.Data.character.maxResource or 0
	local castingTexture = castingTextureOverride or settings.textures.castingBar or settings.textures.resourceBar
	local passVersion = TRB.Data.resolvedIndicators.passVersion
	-- The same cast over the same settings: only the fill it hangs from can have moved.
	if castingAmount ~= 0 and castingSlot.drawnAmount == castingAmount and castingSlot.drawnMax == maxResource
		and castingSlot.drawnPass == passVersion and castingSlot.drawnCasting == castingSettings
		and castingSlot.drawnSpending == spendingSettings and castingSlot.drawnTexture == castingTexture then
		if castingAmount > 0 then
			castingSlot:ReanchorAppendedOverlay()
		else
			castingSlot:ReanchorInsetOverlay()
		end
		castingSlot:SetCastAmount(castingAmount, maxResource)
		return
	end
	castingSlot.drawnAmount = nil

	local castingEnabled = castingSettings and castingSettings.enabled == true
	local spendingEnabled
	if spendingSettings ~= nil then
		spendingEnabled = spendingSettings.enabled == true
	else
		spendingEnabled = castingEnabled
	end
	if castingAmount == 0 or maxResource <= 0 or (not castingEnabled and not spendingEnabled) then
		-- Zero out any existing overlays but don't create them
		castingSlot:ClearCastAmount()
		castingSlot.drawnAmount = 0
		return
	end

	local castingColor = castingSettings

	-- Resolve spending color: use spending if explicitly defined + enabled, otherwise fall back to casting
	local spendingColor = castingColor
	local castingFullHeight = castingSettings and castingSettings.fullHeight == true or false
	local spendingFullHeight = castingFullHeight
	if spendingSettings and spendingSettings.enabled and spendingSettings.color then
		spendingColor = spendingSettings
		spendingFullHeight = spendingSettings.fullHeight == true
	end

	-- Store for RefreshAppearance
	castingSlot.texture = castingTexture
	castingSlot.color = castingColor
	castingSlot.spendingColor = spendingColor

	if castingAmount > 0 then
		-- Resource gain: appended overlay extends rightward from current fill
		if not castingEnabled then
			castingSlot:ClearCastAmount()
			castingSlot.drawnAmount = 0
			return
		end
		castingSlot:SetFullHeight(castingFullHeight)
		castingSlot:SetInsetOverlayValue(0)
		if not castingSlot.appendedClipFrame then
			castingSlot:CreateAppendedOverlay()
			-- Overlay is off-screen for one frame; skip rendering until reanchored
			return
		end
		if not castingSlot.appendedOverlayReady then
			return
		end
		castingSlot:ReanchorAppendedOverlay()
		castingSlot:SetAppendedOverlayTexture(castingTexture)
		TRB.Functions.Color:ApplyOverlayFillColor(castingSlot, castingColor, "appended")
	else
		-- Resource spend: inset overlay fills leftward from current fill
		if not spendingEnabled then
			castingSlot:ClearCastAmount()
			castingSlot.drawnAmount = 0
			return
		end
		castingSlot:SetFullHeight(spendingFullHeight)
		castingSlot:SetAppendedOverlayValue(0)
		if not castingSlot.insetClipFrame then
			castingSlot:CreateInsetOverlay()
			-- Overlay is off-screen for one frame; skip rendering until reanchored
			return
		end
		if not castingSlot.insetOverlayReady then
			return
		end
		castingSlot:ReanchorInsetOverlay()
		castingSlot:SetInsetOverlayTexture(castingTexture)
		TRB.Functions.Color:ApplyOverlayFillColor(castingSlot, spendingColor, "inset")
	end
	castingSlot:SetCastAmount(castingAmount, maxResource)
	-- The ways out above that left an overlay unfinished keep drawnAmount nil, so the next pass draws in full.
	castingSlot.drawnMax, castingSlot.drawnPass, castingSlot.drawnTexture = maxResource, passVersion, castingTexture
	castingSlot.drawnCasting, castingSlot.drawnSpending = castingSettings, spendingSettings
	castingSlot.drawnAmount = castingAmount
end

-- ============================================================================
-- Anchor Tree System
-- ============================================================================
-- The anchor tree system allows each bar to anchor to any other bar, forming a
-- directed acyclic graph (tree). The "base bar" is the root of the tree and
-- receives absolute positioning (from Edit Mode or legacy xPos/yPos). All other
-- bars position themselves relative to their anchor target using 9-point
-- anchor/attach pairs.

function TRB.Functions.Bar:GetBarSettings(settings, barKey)
	if barKey == "primary" then
		return settings.bar
	elseif barKey == "secondary" then
		if settings.comboPoints then
			return settings.comboPoints
		end

		-- A spec that borrows another spec's combo point settings (descriptor `secondary.sharedFrom`,
		-- e.g. non-Feral Druids) can anchor bars to the combo point bar even when the secondary bar is
		-- not created. Its own settings carry no comboPoints block, so fall back to the shared ones to
		-- preserve the configured anchor chain.
		local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
		local sharedFrom = descriptor and descriptor.secondary and descriptor.secondary.sharedFrom
		if sharedFrom ~= nil then
			local sharedSettings = TRB.Functions.Character:GetSpecSettingsByKey(sharedFrom)
			if sharedSettings and sharedSettings.comboPoints then
				return sharedSettings.comboPoints
			end
		end

		return nil
	elseif barKey == "health" then
		return settings.healthBar
	else
		-- Check custom bars from BarTypeRegistry
		return settings.bars and settings.bars[barKey]
	end
end

---Gets the anchor block for a given bar key, with fallback from legacy fields.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string
---@return TRB.Classes.Settings.BarAnchor?
function TRB.Functions.Bar:GetBarAnchor(settings, barKey)
	local barSettings = self:GetBarSettings(settings, barKey)
	if not barSettings then
		return nil
	end

	-- New anchor system takes priority
	if barSettings.anchor then
		return barSettings.anchor
	end

	-- Fallback: synthesize from legacy fields
	if barSettings.relativeTo then
		local mapping = TRB.Data.constants.relativeToAnchorMap[barSettings.relativeTo]
		if mapping then
			return {
				barKey = "primary",
				anchorPoint = mapping.anchorPoint,
				attachPoint = mapping.attachPoint,
				xOffset = barSettings.xPos or 0,
				yOffset = barSettings.yPos or 0,
				matchWidth = barSettings.fullWidth or false,
				matchHeight = false,
			}
		end
	end

	-- Ultimate fallback: bars with xPos/yPos but no relativeTo (e.g., primary bar) are screen-anchored
	if barSettings.xPos ~= nil then
		return {
			barKey = "screen",
			anchorPoint = "CENTER",
			attachPoint = "CENTER",
			xOffset = barSettings.xPos or 0,
			yOffset = barSettings.yPos or -200,
			matchWidth = false,
			matchHeight = false,
		}
	end

	return nil
end

---Ensures the bar settings table has an anchor block, synthesizing from legacy fields if needed.
---Returns the anchor block (creates it if absent).
---@param barSettings table # A bar dimensions table (e.g., spec.comboPoints, spec.healthBar, barSettings)
---@param barKey string? # The bar key of this bar (e.g., "primary", "secondary", "health"). Used to determine default anchor target.
---@return table anchor # The anchor block
function TRB.Functions.Bar:EnsureAnchorBlock(barSettings, barKey)
	if barSettings.anchor then
		return barSettings.anchor
	end
	-- Primary bar (or no barKey) defaults to "screen"; all others default to "primary"
	local defaultTarget = (barKey == "primary") and "screen" or "primary"
	-- Synthesize from legacy fields
	local anchor = {
		barKey = defaultTarget,
		anchorPoint = "TOP",
		attachPoint = "BOTTOM",
		xOffset = barSettings.xPos or 0,
		yOffset = barSettings.yPos or 0,
		matchWidth = barSettings.fullWidth or false,
	}
	if barKey == "primary" then
		-- Primary bar: screen anchor uses absolute position, default points are CENTER/CENTER
		anchor.anchorPoint = "CENTER"
		anchor.attachPoint = "CENTER"
		anchor.xOffset = barSettings.xPos or 0
		anchor.yOffset = barSettings.yPos or -200
	elseif barSettings.relativeTo then
		local mapping = TRB.Data.constants.relativeToAnchorMap[barSettings.relativeTo]
		if mapping then
			anchor.anchorPoint = mapping.anchorPoint
			anchor.attachPoint = mapping.attachPoint
		end
	end
	barSettings.anchor = anchor
	return anchor
end

---Dual-writes anchor block values back to legacy fields for backward compatibility.
---Call after any change to barSettings.anchor so that legacy readers remain correct.
---@param barSettings table # A bar dimensions table with an anchor block
function TRB.Functions.Bar:DualWriteAnchorToLegacy(barSettings)
	if not barSettings or not barSettings.anchor then return end
	local L = TRB.Localization
	local anchor = barSettings.anchor
	barSettings.xPos = anchor.xOffset or 0
	barSettings.yPos = anchor.yOffset or 0
	barSettings.fullWidth = anchor.matchWidth or false
	-- Best-match relativeTo from anchorPoint (only for bar-anchored bars, not screen-anchored)
	if anchor.barKey and anchor.barKey ~= "screen" then
		local reverseMap = TRB.Data.constants.anchorPointToRelativeToMap
		if reverseMap and anchor.anchorPoint then
			barSettings.relativeTo = reverseMap[anchor.anchorPoint]
			local nameMap = {
				TOPLEFT = L["PositionAboveLeft"],
				TOP = L["PositionAboveMiddle"],
				TOPRIGHT = L["PositionAboveRight"],
				BOTTOMLEFT = L["PositionBelowLeft"],
				BOTTOM = L["PositionBelowMiddle"],
				BOTTOMRIGHT = L["PositionBelowRight"],
			}
			barSettings.relativeToName = nameMap[barSettings.relativeTo] or ""
		end
	else
		-- Screen-anchored: clear stale legacy fields so MigrateBarAnchors
		-- won't incorrectly re-derive a bar-relative anchor from them on import.
		barSettings.relativeTo = nil
		barSettings.relativeToName = nil
	end
end

---Gets the effective matchWidth setting for a bar, reading from anchor with legacy fallback.
---@param barSettings table # The bar's settings table (e.g., settings.comboPoints)
---@return boolean
function TRB.Functions.Bar:GetMatchWidth(barSettings)
	if barSettings and barSettings.anchor then
		return barSettings.anchor.matchWidth or false
	end
	-- Fallback to legacy field
	return barSettings and barSettings.fullWidth or false
end

---Gets the effective matchHeight setting for a bar, reading from anchor.
---@param barSettings table # The bar's settings table (e.g., settings.comboPoints)
---@return boolean
function TRB.Functions.Bar:GetMatchHeight(barSettings)
	if barSettings and barSettings.anchor then
		return barSettings.anchor.matchHeight or false
	end
	return false
end

---Returns the effective width and CDM-forced fullWidth state for a bar group.
---Checks per-root effective widths first (which include CDM width matching when the bar
---is a forest root), then falls back to the primary bar's effective width.
---@param barGroups table? # TRB.Frames.barGroups
---@param settings table # Spec settings containing bar.width as fallback
---@param barKey string # The bar key to resolve width for (e.g., "secondary")
---@return number effectiveWidth # The resolved width, as drawn
---@return boolean cdmForced # Whether CDM width matching is active (caller should force fullWidth)
function TRB.Functions.Bar:GetEffectiveWidthForBarGroup(barGroups, settings, barKey)
	local _, effectiveWidth = self:ResolveBarWidth(settings, barKey)
	local cdmForced = false
	local editMode = TRB.Functions.EditMode
	local anchor = self:GetBarAnchor(settings, barKey)

	-- As drawn, since these can be another specialization's settings than the other bar was laid out with.
	if barGroups and anchor and anchor.matchWidth then
		effectiveWidth = self:GetRenderedBarGroupWidth(barGroups[anchor.barKey]) or effectiveWidth
	end

	-- Check for per-root effective width (handles CDM matching when the bar is its own root)
	if barGroups and barGroups.rootEffectiveWidths and barGroups.rootEffectiveWidths[barKey] then
		effectiveWidth = barGroups.rootEffectiveWidths[barKey]
		-- Check if CDM width matching is active for this root
		cdmForced = editMode:IsWidthMatchingEnabled(nil, barKey)
	elseif editMode:IsWidthMatchingEnabled(nil, barKey) then
		cdmForced = true
		local anchorFrameKey = editMode:GetAnchorFrameKey(nil, barKey)
		local customFrameName = editMode:GetCustomFrameName(nil, barKey)
		local anchorFrameWidth = editMode:GetAnchorFrameWidth(anchorFrameKey, customFrameName)
		if anchorFrameWidth and anchorFrameWidth > 0 then
			effectiveWidth = anchorFrameWidth
		end
	end

	return effectiveWidth, cdmForced
end

---Gets the effective height to use when applying layout to a bar group.
---Handles custom display mode height matching when a bar is either a root or matched to an anchor.
---@param barGroups table? # TRB.Frames.barGroups
---@param settings table # Spec settings containing bar.height as fallback
---@param barKey string # The bar key to resolve height for (e.g., "secondary")
---@return number effectiveHeight # The resolved height, as drawn
---@return boolean cdmForced # Whether CDM height matching is active (caller should force fullWidth for vertical growth)
function TRB.Functions.Bar:GetEffectiveHeightForBarGroup(barGroups, settings, barKey)
	local _, effectiveHeight = self:ResolveBarHeight(settings, barKey)
	local cdmForced = false
	local editMode = TRB.Functions.EditMode
	local anchor = self:GetBarAnchor(settings, barKey)

	-- As drawn, since these can be another specialization's settings than the other bar was laid out with.
	if barGroups and anchor and anchor.matchHeight then
		effectiveHeight = self:GetRenderedBarGroupHeight(barGroups[anchor.barKey]) or effectiveHeight
	end

	if barGroups and barGroups.rootEffectiveHeights and barGroups.rootEffectiveHeights[barKey] then
		effectiveHeight = barGroups.rootEffectiveHeights[barKey]
		cdmForced = editMode:IsHeightMatchingEnabled(nil, barKey)
	elseif editMode:IsHeightMatchingEnabled(nil, barKey) then
		cdmForced = true
		local anchorFrameKey = editMode:GetAnchorFrameKey(nil, barKey)
		local customFrameName = editMode:GetCustomFrameName(nil, barKey)
		local anchorFrameHeight = editMode:GetAnchorFrameHeight(anchorFrameKey, customFrameName)
		if anchorFrameHeight and anchorFrameHeight > 0 then
			effectiveHeight = anchorFrameHeight
		end
	end

	return effectiveHeight, cdmForced
end

---Resolves how much space a bar's side ability icon reserves. The icon is always square with its side
---equal to the bar's height. Left/right reserve along the width (the node shrinks inside a
---fixed container); top/bottom reserve along the height (the container grows and the node keeps its size).
---Generic across bar types -- any bar whose settings carry an `icon` block gets the same geometry.
---@param barSettings table? # A bar's settings table
---@param barHeight number # The bar's resolved height, which is also the icon's square side
---@return table? # { side, size, spacing, zoom, widthReserved, heightReserved }, or nil when no icon
function TRB.Functions.Bar:GetBarIconReservation(barSettings, barHeight)
	local icon = barSettings and barSettings.icon
	if icon == nil or not icon.enabled or barHeight == nil or barHeight <= 0 then
		return nil
	end

	local side = icon.side or "left"
	-- collapseBorderWidth overlaps the icon's border with the bar's into a single shared width, exactly
	-- like adjacent nodes in a bar group: the gap becomes the negative border width, ignoring spacing.
	local spacing = self:RoundToPixels(icon.spacing)
	if icon.collapseBorderWidth then
		spacing = -self:GetDrawnBorder(barSettings and barSettings.border, barHeight, barHeight)
	end
	local extent = barHeight + spacing
	local isVertical = side == "top" or side == "bottom"

	return {
		side = side,
		size = barHeight,
		spacing = spacing,
		zoom = icon.zoom or 0,
		widthReserved = isVertical and 0 or extent,
		heightReserved = isVertical and extent or 0
	}
end

-- The only bars whose icon tracks a live spell, and so the only ones with a tooltip to show. Each one's
-- cast model is stored at TRB.Data under the same key.
local iconTooltipBarKeys = {
	castbar = true,
	targetCastbar = true,
	focusCastbar = true,
	petCastbar = true
}

---Resolves the spell id (and its comparison token) for a bar icon's hover tooltip from that bar's cast model.
---@param barKey string
---@return any spellId # May be secret; nil when the bar has no model or nothing is casting
---@return integer? token
function TRB.Functions.Bar:GetBarIconTooltipSpellId(barKey)
	local model = iconTooltipBarKeys[barKey] and TRB.Data[barKey] or nil
	if model == nil then
		return nil, nil
	end
	return model:GetTooltipSpellId()
end

---In Edit Mode, a visible bar that reserves a side icon strip has no live spell to show (cast bars,
---in practice), so its icon box would render blank. Fill it with the default "?" placeholder so the
---reserved strip is obviously an icon. Purely a preview aid: the live render path (Functions/Castbar,
---Functions/TargetCastbar) reasserts the real icon -- or clears it -- outside Edit Mode.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase?
---@param barGroups table<string, TRB.Classes.BarGroup>?
function TRB.Functions.Bar:ApplyEditModeIconPreviews(settings, barGroups)
	if not settings or not barGroups then
		return
	end
	for _, barKey in ipairs(self:GetAllBarKeys(barGroups)) do
		local group = barGroups[barKey]
		local node = group and group.GetNode and group:GetNode(1)
		local barSettings = self:GetBarSettings(settings, barKey)
		if node and barSettings and barSettings.icon and barSettings.icon.enabled
			and group.currentAlpha and group.currentAlpha > 0 then
			node:SetIconTexture(134400) -- inv-misc-questionmark placeholder
			node:SetIconVisible(true)
		end
	end
end

---Gets the rendered width of a bar group when available.
---@param barGroup TRB.Classes.BarGroup?
---@return number?
function TRB.Functions.Bar:GetRenderedBarGroupWidth(barGroup)
	if not barGroup then
		return nil
	end

	if barGroup.layoutWidth and barGroup.layoutWidth > 0 then
		return barGroup.layoutWidth
	end

	local anchorFrame = barGroup.GetAnchorFrame and barGroup:GetAnchorFrame()
	if anchorFrame and anchorFrame.GetWidth then
		local width = anchorFrame:GetWidth()
		if width and width > 0 then
			return width
		end
	end

	return nil
end

---Gets the rendered height of a bar group when available.
---@param barGroup TRB.Classes.BarGroup?
---@return number?
function TRB.Functions.Bar:GetRenderedBarGroupHeight(barGroup)
	if not barGroup then
		return nil
	end

	if barGroup.layoutHeight and barGroup.layoutHeight > 0 then
		return barGroup.layoutHeight
	end

	local anchorFrame = barGroup.GetAnchorFrame and barGroup:GetAnchorFrame()
	if anchorFrame and anchorFrame.GetHeight then
		local height = anchorFrame:GetHeight()
		if height and height > 0 then
			return height
		end
	end

	return nil
end

---Applies a BarGroup layout for multi-node bars using fill/growth direction settings.
---@param settings table # Spec settings
---@param barGroups table? # TRB.Frames.barGroups
---@param barKey string # "secondary" or custom BarTypeRegistry key
---@param targetGroup TRB.Classes.BarGroup? # The group to lay out
---@param groupSettings table? # Settings table for this group
---@param nodeCount number? # Optional visible node count
function TRB.Functions.Bar:ApplyMultiNodeBarGroupLayout(settings, barGroups, barKey, targetGroup, groupSettings, nodeCount)
	if settings == nil or targetGroup == nil or groupSettings == nil then
		return
	end

	if nodeCount ~= nil then
		targetGroup:SetNodeCount(nodeCount)
	end

	local growthDirection = groupSettings.growthDirection or "leftRight"
	local isVerticalGrowth = growthDirection == "topBottom" or growthDirection == "bottomTop"
	local effectiveWidth, cdmWidthForced = self:GetEffectiveWidthForBarGroup(barGroups, settings, barKey)
	local effectiveHeight, cdmHeightForced = self:GetEffectiveHeightForBarGroup(barGroups, settings, barKey)
	local matchWidth = self:GetMatchWidth(groupSettings)
	local matchHeight = self:GetMatchHeight(groupSettings)
	local fullWidth = matchWidth or cdmWidthForced
	if isVerticalGrowth then
		fullWidth = matchHeight or cdmHeightForced
	end

	targetGroup:SetLayout(self:GetEffectiveSpacing(groupSettings), fullWidth, "HORIZONTAL", growthDirection)

	if isVerticalGrowth then
		targetGroup:ApplyLayout(effectiveHeight, groupSettings.height, effectiveWidth, groupSettings.border)
	else
		targetGroup:ApplyLayout(effectiveWidth, groupSettings.width, effectiveHeight, groupSettings.border)
	end

	targetGroup:SetAllNodeFillDirections(groupSettings.fillDirection)
end

---Applies layout to the standard secondary combo-point-style bar group.
---@param settings table # Spec settings
---@param barGroups table? # TRB.Frames.barGroups
---@param nodeCount number? # Optional visible node count
function TRB.Functions.Bar:ApplySecondaryBarGroupLayout(settings, barGroups, nodeCount)
	local secondaryGroup = barGroups and barGroups.secondary
	self:ApplyMultiNodeBarGroupLayout(settings, barGroups, "secondary", secondaryGroup, settings and settings.comboPoints, nodeCount)
end

---Whether a bar can take the height or width of the bar that it hangs on. A Totems bar can only along its row.
---@param barKey string
---@param barSettings table
---@param isVertical boolean
---@return boolean
local function CanMatchSize(barKey, barSettings, isVertical)
	return not TRB.Classes.BarTypeRegistry:IsTotemBar(barKey) or TRB.Functions.Bar:IsVerticalFill(barSettings.growthDirection) == isVertical
end

---Adds the strip that an icon above or below a bar takes. The icon is as high as the bar.
---@param barSettings table?
---@param height number # As configured
---@param drawnHeight number
---@return number height
---@return number drawnHeight
local function AddIconHeight(barSettings, height, drawnHeight)
	local icon = barSettings and barSettings.icon
	-- An upright row has them beside its segments.
	if barSettings == nil or icon == nil or not icon.enabled or icon.side ~= "top" and icon.side ~= "bottom" or TRB.Functions.Bar:IsVerticalFill(barSettings.growthDirection) then
		return height, drawnHeight
	end
	local spacing = icon.collapseBorderWidth and -(barSettings.border or 0) or icon.spacing or 0
	return 2 * height + spacing, 2 * drawnHeight + TRB.Functions.Bar:GetDrawnSpacing(spacing, drawnHeight, drawnHeight)
end

---Resolves the actual width for a bar, following the matchWidth chain if necessary.
---This handles bars that match their anchor's width, which may itself match another bar's width.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string # "primary", "secondary", "health", "screen", or a BarTypeRegistry key
---@param visited table? # Internal: tracks visited bars to detect cycles
---@return number width # The resolved width for this bar, as configured
---@return number drawnWidth # In whole screen pixels, or as measured where the bar matches the width of a Blizzard frame
function TRB.Functions.Bar:ResolveBarWidth(settings, barKey, visited)
	visited = visited or {}
	if visited[barKey] then
		-- Cycle detected, fall back to primary bar width
		return GetSizes(settings.bar.width)
	end
	visited[barKey] = true

	local barGroups = TRB.Frames.barGroups

	if barKey == "primary" then
		-- Primary bar uses effectiveWidth (accounts for CDM width matching)
		if barGroups and barGroups.effectiveWidth then
			return barGroups.configuredWidth, barGroups.effectiveWidth
		end
		return GetSizes(settings.bar.width)
	elseif barKey == "screen" then
		-- Screen-anchored bars don't have a reference width to match
		return GetSizes(settings.bar.width)
	end

	-- Check if this barKey has a per-root effective width override (e.g., CDM matching on a non-primary root)
	if barGroups and barGroups.rootEffectiveWidths and barGroups.rootEffectiveWidths[barKey] then
		-- This bar IS a root with its own effective width; check if it's a screen-rooted root
		local anchor = self:GetBarAnchor(settings, barKey)
		if not anchor or not anchor.barKey or anchor.barKey == "screen" then
			return barGroups.rootConfiguredWidths[barKey], barGroups.rootEffectiveWidths[barKey]
		end
	end

	local barSettings = self:GetBarSettings(settings, barKey)
	if not barSettings then
		return GetSizes(settings.bar.width)
	end

	local anchor = self:GetBarAnchor(settings, barKey)
	if anchor and anchor.matchWidth and anchor.barKey ~= "screen" and CanMatchSize(barKey, barSettings, false) then
		-- matchWidth checked: match anchor's width, recursively resolve
		return self:ResolveBarWidth(settings, anchor.barKey, visited)
	end


	-- For multi-node bars with horizontal growth, calculate total group width.
	-- `barSettings.width` is a per-node width, so chained matchWidth anchors need
	-- the full rendered extent of the anchor group instead. That goes by the height too, as the nodes
	-- of a thin row share a thinner border.
	local matchedHeight = anchor and anchor.matchHeight and anchor.barKey ~= "screen" and select(2, self:ResolveBarHeight(settings, anchor.barKey, visited)) or nil
	local totalWidth, drawnWidth = self:GetMultiNodeBarTotalWidth(barKey, barSettings, barGroups and barGroups[barKey], matchedHeight)
	if totalWidth and totalWidth > 0 then
		return totalWidth, drawnWidth
	end

	return GetSizes(barSettings.width or settings.bar.width)
end

---Resolves the actual height for a bar, following the matchHeight chain.
---When a bar has matchHeight checked, it matches the anchor's height.
---For multi-node bars with vertical growth, height = nodeCount * nodeHeight + spacing.
---The strip of an icon above or below the bar counts.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string # "primary", "secondary", "health", "screen", or a BarTypeRegistry key
---@param visited table? # Internal: tracks visited bars to detect cycles
---@return number height # The resolved height for this bar, as configured
---@return number drawnHeight # In whole screen pixels, or as measured where the bar matches the height of a Blizzard frame
function TRB.Functions.Bar:ResolveBarHeight(settings, barKey, visited)
	visited = visited or {}
	if visited[barKey] then
		-- Cycle detected, fall back to primary bar height
		return GetSizes(settings.bar.height)
	end
	visited[barKey] = true

	local barGroups = TRB.Frames.barGroups

	if barKey == "primary" then
		-- Primary bar uses effectiveHeight if available (accounts for anchor frame height matching)
		if barGroups and barGroups.rootEffectiveHeights and barGroups.rootEffectiveHeights["primary"] then
			return barGroups.rootConfiguredHeights["primary"], barGroups.rootEffectiveHeights["primary"]
		end
		return GetSizes(settings.bar.height)
	elseif barKey == "screen" then
		-- Screen-anchored bars don't have a reference height to match
		return GetSizes(settings.bar.height)
	end

	-- Check if this barKey has a per-root effective height override
	if barGroups and barGroups.rootEffectiveHeights and barGroups.rootEffectiveHeights[barKey] then
		local anchor = self:GetBarAnchor(settings, barKey)
		if not anchor or not anchor.barKey or anchor.barKey == "screen" then
			return AddIconHeight(self:GetBarSettings(settings, barKey), barGroups.rootConfiguredHeights[barKey], barGroups.rootEffectiveHeights[barKey])
		end
	end

	local barSettings = self:GetBarSettings(settings, barKey)
	if not barSettings then
		return GetSizes(settings.bar.height)
	end

	local anchor = self:GetBarAnchor(settings, barKey)
	if anchor and anchor.matchHeight and anchor.barKey ~= "screen" and CanMatchSize(barKey, barSettings, true) then
		-- matchHeight checked: match anchor's height, recursively resolve
		return AddIconHeight(barSettings, self:ResolveBarHeight(settings, anchor.barKey, visited))
	end

	-- For multi-node bars with vertical growth, calculate total group height.
	local matchedWidth = anchor and anchor.matchWidth and anchor.barKey ~= "screen" and select(2, self:ResolveBarWidth(settings, anchor.barKey, visited)) or nil
	local totalHeight, drawnHeight = self:GetMultiNodeBarTotalHeight(barKey, barSettings, barGroups and barGroups[barKey], matchedWidth)
	if totalHeight and totalHeight > 0 then
		return AddIconHeight(barSettings, totalHeight, drawnHeight)
	end

	return GetSizes(barSettings.height or settings.bar.height)
end

---Maps a settings key to its runtime bar key.
---@param settingKey string
---@return string barKey
function TRB.Functions.Bar:GetBarKeyFromSettingsKey(settingKey)
	if settingKey == "bar" then
		return "primary"
	elseif settingKey == "comboPoints" then
		return "secondary"
	elseif settingKey == "healthBar" then
		return "health"
	end
	return settingKey
end

---Maps a runtime bar key to its top-level settings key when one exists.
---@param barKey string
---@return string settingKey
function TRB.Functions.Bar:GetSettingsKeyFromBarKey(barKey)
	if barKey == "primary" then
		return "bar"
	elseif barKey == "secondary" then
		return "comboPoints"
	elseif barKey == "health" then
		return "healthBar"
	end
	return barKey
end

---Gets the visibility key for a bar key (maps bar keys to displayBar sub-keys).
---@param barKey string
---@return string
function TRB.Functions.Bar:GetVisibilityKey(barKey)
	if barKey == "primary" then
		return "primary"
	elseif barKey == "secondary" then
		return "secondary"
	elseif barKey == "health" then
		return "health"
	else
		-- Custom bars use their BarTypeRegistry visibilityKey, which defaults to barKey
		local registry = TRB.Classes.BarTypeRegistry:GetInstance()
		if registry then
			local barTypeDef = registry:Get(barKey)
			if barTypeDef then
				return barTypeDef.visibilityKey or barKey
			end
		end
		return barKey
	end
end

---Checks if a bar is visible for layout purposes, considering both settings-based
---visibility (neverShow, maxResource2) and runtime state (Druid form-based visibility).
---This is used by the layout collapse code and bounding-box calculation so hidden bars
---don't reserve space in the layout.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string
---@param includeHidden boolean?
---@return boolean
function TRB.Functions.Bar:IsBarVisibleForLayout(settings, barKey, includeHidden)
	if not self:IsBarVisible(settings, barKey, includeHidden) then
		return false
	end

	-- Talent-gated bars are treated as hidden for layout purposes so that wrapper
	-- bounding-box calculations (CalculateWrapperLayout) collapse their height to 0
	-- and no gap is reserved when the gating talent is not selected.
	-- includeHidden=true (Edit Mode) keeps talent-gated bars visible for previewing.
	if not includeHidden and self:IsBarTalentGatedHidden(barKey) then
		return false
	end

	-- Cast bars are runtime-driven, so IsBarVisible special-cases them to true to keep them in the anchor
	-- tree as scaffolds. But one set to "Never Show" (or with no show condition checked) can never appear,
	-- so -- exactly like the talent-gated bars above -- treat it as hidden for layout. This collapses its
	-- reserved height in CalculateWrapperLayout's bounding box so the wrapper (and the whole anchored stack)
	-- doesn't hold a gap for a cast bar that never shows. includeHidden=true (Edit Mode) still previews it.
	if not includeHidden then
		local displayBar = settings and settings.displayBar
		if barKey == "castbar" then
			if not TRB.Functions.Castbar:IsEnabled(displayBar and displayBar.castbar) then
				return false
			end
		elseif barKey == "petCastbar" then
			if not TRB.Functions.PetCastbar:IsEnabled(displayBar and displayBar.petCastbar) then
				return false
			end
		elseif barKey == "targetCastbar" or barKey == "focusCastbar" then
			if not TRB.Functions.TargetCastbar:IsEnabled(displayBar and displayBar[barKey]) then
				return false
			end
		elseif TRB.Classes.BarTypeRegistry:IsSkyridingBar(barKey) then
			if not TRB.Functions.Skyriding:IsEnabled(displayBar and displayBar[barKey]) then
				return false
			end
		elseif TRB.Classes.BarTypeRegistry:IsSelfDriven(barKey) then
			-- Other Bars follow the same rule as the cast bars above, plus the swing bars' weapon checks.
			if not TRB.Functions.OtherBars:IsEnabledForLayout(barKey, displayBar and displayBar[barKey]) then
				return false
			end
		end
	end

	-- Form-based visibility: for a class whose display follows shapeshift forms (descriptor `forms`),
	-- bars such as the secondary (combo points) and mana bars are eligible or not depending on the
	-- current form and the spec's options. The class module decides; the flags it reads
	-- (enableFormSwitching, showComboPoints) live on the ACTIVE spec's saved settings, not on the
	-- form-resolved layoutSettings passed in here, because when the active spec differs from the
	-- displayed spec (e.g., Guardian in travel form -> layoutSettings is Restoration's) `settings`
	-- would be the wrong spec's checkboxes.
	local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	if descriptor and descriptor.forms and descriptor.forms.IsBarEligibleForLayout then
		local eligible = descriptor.forms.IsBarEligibleForLayout(barKey, TRB.Functions.Character:GetActiveRawSpecSettings())
		if eligible ~= nil then
			return eligible
		end
	end

	return true
end

---Checks if a bar is visible (not set to "never" visibility).
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string
---@param includeHidden boolean?
---@return boolean
function TRB.Functions.Bar:IsBarVisible(settings, barKey, includeHidden)
	if includeHidden then return true end
	-- Self-driven bars (the cast bars, the GCD bar and the mirror timers) have runtime-driven visibility;
	-- at layout they always count as visible so the container is never collapsed and layout space stays
	-- reserved.
	if TRB.Classes.BarTypeRegistry:IsSelfDriven(barKey) then return true end
	-- A secondary bar with 0 resource nodes is never visible (e.g., all Holy Word enables unchecked)
	if barKey == "secondary" and (TRB.Data.character.maxResource2 or 0) == 0 then
		return false
	end
	local visKey = self:GetVisibilityKey(barKey)
	local visibilitySetting = settings.displayBar and settings.displayBar[visKey]
	if not visibilitySetting then return true end
	-- Support both new (neverShow) and legacy (visibility) formats
	if visibilitySetting.neverShow ~= nil then
		return not visibilitySetting.neverShow
	end
	return visibilitySetting.visibility ~= "never"
end

---Returns true when a bar's visibility is set to "Never Show". Unlike IsBarVisible, this
---honors neverShow even for the runtime-driven cast bars and ignores includeHidden, so it
---is the criterion Edit Mode uses to decide whether a bar (or a whole tree) is previewed.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barKey string
---@return boolean
function TRB.Functions.Bar:IsBarNeverShow(settings, barKey)
	local visKey = self:GetVisibilityKey(barKey)
	local visibilitySetting = settings and settings.displayBar and settings.displayBar[visKey]
	if not visibilitySetting then return false end
	-- Support both new (neverShow) and legacy (visibility) formats
	if visibilitySetting.neverShow ~= nil then
		return visibilitySetting.neverShow == true
	end
	return visibilitySetting.visibility == "never"
end

---Resolves the settings that drive the secondary bar when the active spec borrows another spec's
---secondary configuration (declared through its descriptor's `secondary.sharedFrom`, e.g. Druid
---non-Feral specs borrowing Feral's combo points). Returns a shallow copy of `settings` with the
---borrowed comboPoints dimensions swapped in -- plus textures and colors unless `layoutOnly` -- or
---`settings` itself when nothing is borrowed.
---@param settings table
---@param layoutOnly boolean? # Swap only the comboPoints dimensions (anchor forests, wrapper sizing)
---@param ignorePredicate boolean? # Borrow even when the descriptor's IsSharedActive says the borrowing is off (tree traversal needs the dimensions regardless)
---@return table effectiveSettings
---@return boolean borrowed
---@return table? sharedSettings # The settings borrowed from, when borrowed
function TRB.Functions.Bar:ResolveSharedSecondarySettings(settings, layoutOnly, ignorePredicate)
	local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	local secondary = descriptor and descriptor.secondary
	if secondary == nil or secondary.sharedFrom == nil then
		return settings, false, nil
	end
	if not ignorePredicate and secondary.IsSharedActive ~= nil and not secondary.IsSharedActive(TRB.Functions.Character:GetActiveRawSpecSettings()) then
		return settings, false, nil
	end
	local sharedSettings = TRB.Functions.Character:GetSpecSettingsByKey(secondary.sharedFrom)
	if sharedSettings == nil or sharedSettings.comboPoints == nil then
		return settings, false, nil
	end

	local effective = TRB.Functions.Table:ShallowCopy(settings)
	effective.comboPoints = sharedSettings.comboPoints
	if not layoutOnly then
		-- New nested tables, not shared references, so the active spec's own textures/colors stay untouched.
		if sharedSettings.textures then
			local newTextures = {}
			if settings.textures then
				for k, v in pairs(settings.textures) do
					newTextures[k] = v
				end
			end
			newTextures.comboPointsBar = sharedSettings.textures.comboPointsBar
			newTextures.comboPointsBorder = sharedSettings.textures.comboPointsBorder
			newTextures.comboPointsBackground = sharedSettings.textures.comboPointsBackground
			effective.textures = newTextures
		end
		if sharedSettings.colors and sharedSettings.colors.comboPoints then
			local newColors = {}
			if settings.colors then
				for k, v in pairs(settings.colors) do
					newColors[k] = v
				end
			end
			newColors.comboPoints = sharedSettings.colors.comboPoints
			effective.colors = newColors
		end
	end
	return effective, true, sharedSettings
end

---Returns `settings` with the active spec's own layout and visibility swapped in for each descriptor
---`formIndependentBars` key, as when a Druid form lays out with another spec's settings.
---@param settings table
---@return table effectiveSettings
function TRB.Functions.Bar:ResolveFormIndependentBarSettings(settings)
	local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	local barKeys = descriptor and descriptor.formIndependentBars
	-- A bar the user added lays out with its own spec's settings, and a form's pass can be given another's.
	local userBars = TRB.Functions.CustomBars:GetRuntime()
	local userBarSettings = #userBars > 0 and TRB.Functions.CustomBars:GetDisplayedSettings() or nil
	if userBarSettings == settings then
		userBarSettings = nil
	end
	if barKeys == nil and userBarSettings == nil then
		return settings
	end

	local effective
	---@param barKey string
	---@param source table? # The settings the bar keeps
	local function Keep(barKey, source)
		local sourceBar = source ~= nil and source.bars ~= nil and source.bars[barKey] or nil
		if source ~= nil and sourceBar ~= nil and (settings.bars == nil or settings.bars[barKey] ~= sourceBar) then
			if effective == nil then
				-- New nested tables, not shared references, so the form spec's own settings stay untouched.
				effective = {}
				for k, v in pairs(settings) do
					effective[k] = v
				end
				-- Layer, don't copy: spec-cache bars are OverlayOn proxies, and pairs() misses every layered bar.
				effective.bars = setmetatable({}, { __index = settings.bars })
				effective.displayBar = {}
				for k, v in pairs(settings.displayBar or {}) do
					effective.displayBar[k] = v
				end
			end
			effective.bars[barKey] = sourceBar
			effective.displayBar[barKey] = source.displayBar and source.displayBar[barKey]
		end
	end
	if barKeys ~= nil then
		local ownSettings = TRB.Functions.Character:GetSpecSettingsByKey(TRB.Data.character.compositeKey)
		for _, barKey in ipairs(barKeys) do
			Keep(barKey, ownSettings)
		end
	end
	if userBarSettings ~= nil then
		for _, entry in ipairs(userBars) do
			Keep(entry.key, userBarSettings)
		end
	end
	return effective or settings
end

---How the active spec's secondary bar nodes are ranged, from its descriptor: "discrete" (each node
---0..1, the default), "stepped" (node i spans i-1..i) or "resource" (node 1 is a true 0..max bar).
---@return "discrete"|"stepped"|"resource"
function TRB.Functions.Bar:GetSecondaryMinMaxMode()
	local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	local secondary = descriptor and descriptor.secondary
	return (secondary and secondary.minMaxMode) or "discrete"
end

---Applies the min/max range a secondary bar node gets under the active spec's minMaxMode.
---@param node TRB.Classes.BarNode
---@param index integer
---@param minMaxMode "discrete"|"stepped"|"resource"
function TRB.Functions.Bar:ApplySecondaryNodeMinMax(node, index, minMaxMode)
	if minMaxMode == "stepped" then
		-- Stepped min/max: node 1 = (0,1), node 2 = (1,2), etc. All nodes receive the same raw
		-- (possibly secret) value; StatusBar clamping handles the fill.
		node:SetMinMax(index - 1, index)
	elseif minMaxMode == "resource" and index == 1 then
		-- A true 0..max bar whose values may be secret: keep the node in that range so SetValue()
		-- works without scaling or clamping.
		node:SetMinMax(0, TRB.Data.character.maxResource2Value or 50)
	else
		node:SetMinMax(0, 1)
	end
end

---Returns true when a bar is permanently hidden at layout time because a class/spec-specific
---gate (e.g., a required talent) is not satisfied. This is consulted alongside IsBarVisible
---by construction-time collapse code so that talent-gated bars (such as Holy Priest's
---Lightweaver) do not keep their full height or leave their nodes visible after
---ApplyBarGroupsLayout / ApplyCustomBarGroupsLayout rebuilds layout.
---
---Runtime visibility (ProcessBars) independently enforces the same gate via the entry's
---enabled flag; this function exists so layout changes between ProcessBars passes do not
---briefly resurface the bar.
---
---The gates themselves come from the active spec's descriptor (`talentGatedBars`: bar key ->
---spell key whose talent must be active, or that must be learned when it is no talent).
---@param barKey string
---@return boolean
function TRB.Functions.Bar:IsBarTalentGatedHidden(barKey)
	local character = TRB.Data.character
	if not character then return false end

	local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	local gates = descriptor and descriptor.talentGatedBars
	local spellKey = gates and gates[barKey]
	if spellKey == nil then return false end

	local compositeKey = character.compositeKey
	local specCache = compositeKey and TRB.Data.specCache and TRB.Data.specCache[compositeKey]
	local talents = specCache and specCache.talents
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells
	if not talents or not spells then return false end

	local spell = spells[spellKey]
	if spell == nil then
		return false
	end
	-- A spell that is no talent gates on being learned.
	if not spell.isTalent then
		return not spell:IsKnown()
	end
	return not talents:IsTalentActive(spell)
end

---Enumerates all bar keys present for the current bar groups.
---@param barGroups table<string, TRB.Classes.BarGroup>
---@return string[] # List of bar keys
function TRB.Functions.Bar:GetAllBarKeys(barGroups)
	local keys = {}
	if barGroups.primary then table.insert(keys, "primary") end
	if barGroups.secondary then table.insert(keys, "secondary") end
	if barGroups.health then table.insert(keys, "health") end

	-- Custom bars from BarTypeRegistry
	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	if registry then
		local allBarTypes = registry:GetAll()
		for barKey, _ in pairs(allBarTypes) do
			if barGroups[barKey] then
				table.insert(keys, barKey)
			end
		end
	end

	return keys
end

---Enumerates all bar keys that a settings table defines, independent of live barGroups.
---This is used by the Options UI to determine valid anchor targets for a specific spec's
---configuration, even when a different spec is currently active (e.g., Druid forms).
---@param settings table # The spec's settings table (e.g., TRB.Data.settings.druid.feral)
---@param classId integer? # With specId, skips the bars that spec can't have; nil (the Global panel) keeps every bar
---@param specId integer?
---@return string[] # List of bar keys this settings table defines
function TRB.Functions.Bar:GetAllBarKeysFromSettings(settings, classId, specId)
	local keys = {}
	if settings.bar then table.insert(keys, "primary") end
	if settings.comboPoints then
		table.insert(keys, "secondary")
	elseif settings.displayBar and settings.displayBar.enableFormSwitching ~= nil then
		-- Druid: non-Feral specs don't have comboPoints in their settings (they inherit
		-- Feral's at runtime), but "secondary" must still be available as an anchor target
		-- so users can anchor other bars to combo points.
		table.insert(keys, "secondary")
	end
	if settings.healthBar then table.insert(keys, "health") end

	-- Custom bars from BarTypeRegistry that have settings
	if settings.bars then
		local registry = TRB.Classes.BarTypeRegistry:GetInstance()
		if registry then
			local allBarTypes = registry:GetAll()
			for barKey, _ in pairs(allBarTypes) do
				if settings.bars[barKey] and (classId == nil or TRB.Classes.BarTypeRegistry:IsBarInScope(barKey, classId, specId)) then
					table.insert(keys, barKey)
				end
			end
		end
	end

	return keys
end

-- Bar-target list order; unlisted keys are spec bars (3), Other Bars (9), or Skyriding bars (12), each sorted by name.
local barTargetRanks = { screen = 0, primary = 1, secondary = 2, health = 4, castbar = 5, targetCastbar = 6, focusCastbar = 7, petCastbar = 8, petPower = 10, petHealth = 11 }

---Where a bar sorts in every bar-target list: Screen, primary, secondary, spec bars, health, the four cast
---bars, Other Bars, Pet Resource and Pet Health, then the Skyriding bars.
---@param barKey string
---@return integer
function TRB.Functions.Bar:GetBarTargetRank(barKey)
	local rank = barTargetRanks[barKey]
	if rank ~= nil then
		return rank
	end
	for _, otherBarKey in ipairs(TRB.Classes.BarTypeRegistry.otherBarKeys) do
		if otherBarKey == barKey then
			return 9
		end
	end
	if TRB.Classes.BarTypeRegistry:IsSkyridingBar(barKey) then
		return 12
	end
	return 3
end

-- A bar with no section of its own, and every Totems bar, lists under Built-in.
TRB.Functions.Bar.builtInBarSection = "builtIn"

---@type { key: string, label: string }[]?
local barTargetSections = nil

---The sections every bar picker lists its bars under, in order.
---@return { key: string, label: string }[]
function TRB.Functions.Bar:GetBarTargetSections()
	if barTargetSections == nil then
		local L = TRB.Localization
		barTargetSections = {
			{ key = self.builtInBarSection, label = L["BarSectionBuiltIn"] },
			{ key = "castBars", label = L["TabCastbars"] },
			{ key = "otherBars", label = L["TabOtherBars"] },
			{ key = "petBars", label = L["TabPetBars"] },
			{ key = "skyriding", label = L["TabSkyriding"] },
			{ key = "customBars", label = L["TabCustomBars"] },
		}
	end
	return barTargetSections
end

---The section a bar picker lists a bar under, or nil for the screen, which leads the list untitled.
---@param barKey string
---@param classId integer?
---@param specId integer?
---@return string?
function TRB.Functions.Bar:GetBarTargetSection(barKey, classId, specId)
	if barKey == "screen" then
		return nil
	end
	local registry = TRB.Classes.BarTypeRegistry
	-- Totems is Built-in for every spec, whichever tab its options sit on.
	if registry:IsTotemBar(barKey) then
		return self.builtInBarSection
	end
	local group = registry:GetBarGroup(barKey, classId, specId)
	if group == "castbar" then
		return "castBars"
	elseif group == "spec" then
		return self.builtInBarSection
	end
	return group
end

---Sorts bar-target entries by rank, then group name; entries sharing a group keep their given order.
---@param entries any[] # Distinct values: tables, or bar key strings
---@param getSortKey fun(entry: any): string, string # Returns the bar key to rank by and the group's name
function TRB.Functions.Bar:SortBarTargets(entries, getSortKey)
	local sortKeys = {}
	for index, entry in ipairs(entries) do
		local barKey, name = getSortKey(entry)
		sortKeys[entry] = { rank = self:GetBarTargetRank(barKey), name = name, index = index }
	end
	table.sort(entries, function(a, b)
		local keyA, keyB = sortKeys[a], sortKeys[b]
		if keyA.rank ~= keyB.rank then
			return keyA.rank < keyB.rank
		end
		if keyA.name ~= keyB.name then
			return keyA.name < keyB.name
		end
		return keyA.index < keyB.index
	end)
end

---Names a bar after a resource type, e.g. "Insanity Bar", or nil for an unknown type.
---@param resourceType string?
---@return string?
function TRB.Functions.Bar:GetResourceBarName(resourceType)
	local resourceName = TRB.Functions.Character:GetResourceTypeName(resourceType)
	if resourceName == nil then
		return nil
	end
	return string.format(TRB.Localization["ResourceBarName"], resourceName)
end

---The primary or secondary bar named after its spec's resource, or nil without a spec or for a form-switched bar.
---@param barKey string
---@param classId integer?
---@param specId integer?
---@return string?
function TRB.Functions.Bar:GetSpecResourceBarName(barKey, classId, specId)
	if barKey ~= "primary" and barKey ~= "secondary" then
		return nil
	end
	local config = TRB.Functions.Character:GetSpecBarGroupConfig(classId, specId)
	local barConfig = config and config[barKey]
	-- A form-switched bar shows a different resource per form, so no one name fits it.
	if barConfig == nil or barConfig.subTargetsRequireFormSwitching == true then
		return nil
	end
	return self:GetResourceBarName(barConfig.resourceType)
end

---Gets a human-readable display name for a bar key (for Options UI dropdowns).
---@param barKey string
---@param classId integer? # With specId, names the primary and secondary bars after the spec's resources
---@param specId integer?
---@return string
function TRB.Functions.Bar:GetBarDisplayName(barKey, classId, specId)
	local L = TRB.Localization
	local resourceBarName = self:GetSpecResourceBarName(barKey, classId, specId)
	if resourceBarName ~= nil then
		return resourceBarName
	elseif barKey == "screen" then
		return L["AnchorBarScreen"]
	elseif barKey == "primary" then
		return L["AnchorBarPrimary"]
	elseif barKey == "secondary" then
		return L["AnchorBarSecondary"]
	elseif barKey == "health" then
		return L["AnchorBarHealth"]
	else
		local registry = TRB.Classes.BarTypeRegistry:GetInstance()
		if registry then
			local barTypeDef = registry:Get(barKey)
			if barTypeDef and barTypeDef.displayName then
				return barTypeDef.displayName
			end
		end
		return barKey
	end
end

---Validates that an anchor configuration does not create a cycle.
---The tree is a forest: bars with barKey="screen" are roots (anchored to UIParent).
---A valid tree means every bar can reach either "screen" or "primary" by
---following parent links without revisiting a node.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param testBarKey string? # If provided, validates with this bar's anchor changed
---@param testAnchorBarKey string? # If provided, the new anchor target for testBarKey
---@param barKeys string[]? # If provided, use these bar keys instead of deriving from barGroups
---@return boolean # true if valid (no cycles)
---@return string? # Error message if invalid
function TRB.Functions.Bar:ValidateAnchorTree(settings, barGroups, testBarKey, testAnchorBarKey, barKeys)
	local allKeys = barKeys or self:GetAllBarKeys(barGroups)

	-- Build adjacency: child -> parent
	-- Bars with barKey="screen" are roots (parentOf entry is nil)
	local parentOf = {}
	for _, barKey in ipairs(allKeys) do
		local anchor
		if testBarKey and barKey == testBarKey then
			-- Use the proposed test anchor instead of the real one
			anchor = { barKey = testAnchorBarKey }
		else
			anchor = self:GetBarAnchor(settings, barKey)
		end
		if anchor and anchor.barKey and anchor.barKey ~= "screen" then
			parentOf[barKey] = anchor.barKey
		end
		-- barKey="screen" → no parent (root)
	end

	-- Walk from each node to a root; detect cycles via revisit
	for _, barKey in ipairs(allKeys) do
		if parentOf[barKey] then
			local visited = {}
			local current = barKey
			while current and parentOf[current] do
				if visited[current] then
					local L = TRB.Localization
					return false, string.format(L["AnchorCycleError"], self:GetBarDisplayName(testAnchorBarKey or ""))
				end
				visited[current] = true
				current = parentOf[current]
			end
			-- current is now either a root (no parent, i.e. screen-anchored) or nil
			-- If current is nil, the parent chain referenced a non-existent bar — treat as invalid
			if current == nil then
				local L = TRB.Localization
				return false, string.format(L["AnchorCycleError"], self:GetBarDisplayName(testAnchorBarKey or ""))
			end
		end
	end

	return true, nil
end

---Whether a bar key is one of the pet-scoped bars, the Pet Cast Bar included.
---@param barKey string
---@return boolean
local function IsPetScopeKey(barKey)
	for _, key in ipairs(TRB.Classes.BarTypeRegistry.petScopeKeys) do
		if key == barKey then
			return true
		end
	end
	return false
end

---Returns the list of bar keys that the specified bar can anchor to without creating a cycle.
---Always includes "screen" as a valid target (anchoring to screen never creates a cycle).
---@param thisBarKey string
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param barKeys string[]? # If provided, use these bar keys instead of deriving from barGroups
---@param classId integer? # With specId, sorts by the same names the dropdown shows
---@param specId integer?
---@return string[] # List of valid anchor target bar keys (includes "screen"), in bar-target order
function TRB.Functions.Bar:GetAvailableAnchorTargets(thisBarKey, settings, barGroups, barKeys, classId, specId)
	local valid = { "screen" }
	local allKeys = barKeys or self:GetAllBarKeys(barGroups)
	-- On the Global panel a bar every spec has can't hang off a pet bar, which most specs lack.
	local skipPetTargets = classId == nil and not IsPetScopeKey(thisBarKey)
	for _, candidate in ipairs(allKeys) do
		if candidate ~= thisBarKey and not (skipPetTargets and IsPetScopeKey(candidate)) then
			local ok = self:ValidateAnchorTree(settings, barGroups, thisBarKey, candidate, allKeys)
			if ok then
				table.insert(valid, candidate)
			end
		end
	end
	self:SortBarTargets(valid, function(barKey)
		return barKey, self:GetBarDisplayName(barKey, classId, specId)
	end)
	return valid
end

---@deprecated Use BuildAnchorForest() instead. Retained as fallback for CalculateWrapperLayout edge cases.
---Builds the anchor tree from settings, returning the root node of the "primary" bar's tree.
---The tree is a forest: bars with barKey="screen" are independent roots.
---This function finds the root that contains "primary" and builds only that sub-tree.
---Hidden bars are optionally collapsed: their children re-parent to the hidden bar's parent.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
---@param collapseHidden boolean? # If true, skip hidden bars and re-parent their children
---@param includeHidden boolean? # If true, include bars with visibility="never" in the tree
---@return TRB.Classes.Settings.AnchorTreeNode? # Root node, or nil if tree cannot be built
function TRB.Functions.Bar:BuildAnchorTree(settings, barGroups, collapseHidden, includeHidden)
	if not settings or not barGroups then
		return nil
	end

	local allKeys = self:GetAllBarKeys(barGroups)

	-- Build all nodes; bars with barKey="screen" or no anchor are roots (anchor = nil)
	---@type table<string, TRB.Classes.Settings.AnchorTreeNode>
	local nodes = {}
	---@type table<string, string> # child -> parent adjacency
	local parentOf = {}
	for _, barKey in ipairs(allKeys) do
		local barSettings = self:GetBarSettings(settings, barKey)
		local barGroup = barGroups[barKey]
		local anchor = self:GetBarAnchor(settings, barKey)
		local isRoot = (not anchor) or (not anchor.barKey) or (anchor.barKey == "screen")
		nodes[barKey] = {
			barKey = barKey,
			anchor = isRoot and nil or anchor,
			children = {},
			barGroup = barGroup,
			barSettings = barSettings,
			width = barSettings and barSettings.width or 0,
			height = barSettings and barSettings.height or 0,
		}
		if not isRoot and anchor then
			parentOf[barKey] = anchor.barKey
		end
	end

	-- Find the root of the "primary" bar's tree by walking up the parent chain
	local rootKey = "primary"
	local visited = {}
	while parentOf[rootKey] and not visited[rootKey] do
		visited[rootKey] = true
		local parentKey = parentOf[rootKey]
		if nodes[parentKey] then
			rootKey = parentKey
		else
			break -- parent doesn't exist in barGroups; current node is effectively a root
		end
	end

	-- Ensure the root node exists
	if not nodes[rootKey] then
		return nil
	end

	-- Determine which bars belong to this tree (reachable from rootKey via parent chain)
	local inTree = { [rootKey] = true }
	for _, barKey in ipairs(allKeys) do
		if barKey ~= rootKey and not inTree[barKey] then
			-- Walk up from barKey; if we reach a node already known to be in the tree, mark the whole chain
			local chain = {}
			local current = barKey
			local reached = false
			local seen = {}
			while current do
				if inTree[current] then reached = true; break end
				if seen[current] then break end -- cycle
				seen[current] = true
				table.insert(chain, current)
				current = parentOf[current]
			end
			if reached then
				for _, k in ipairs(chain) do
					inTree[k] = true
				end
			end
		end
	end

	-- Build parent-child relationships for bars in this tree
	for _, barKey in ipairs(allKeys) do
		if barKey ~= rootKey and inTree[barKey] then
			local node = nodes[barKey]
			local parentKey = parentOf[barKey] or rootKey

			if collapseHidden then
				-- Walk up the parent chain to find the first visible parent within the tree
				local effectiveParentKey = parentKey
				while effectiveParentKey ~= rootKey and
					  not self:IsBarVisible(settings, effectiveParentKey, includeHidden) do
					effectiveParentKey = parentOf[effectiveParentKey] or rootKey
				end
				parentKey = effectiveParentKey
			end

			-- Only add visible bars (or all bars if includeHidden)
			if self:IsBarVisible(settings, barKey, includeHidden) then
				if nodes[parentKey] then
					table.insert(nodes[parentKey].children, node)
				end
			end
		end
	end

	return nodes[rootKey]
end

---Builds all anchor trees (the anchor forest).
---Each screen-rooted bar is a root of its own tree. Returns a map from rootBarKey -> rootNode.
---Orphaned bars (anchor target not present in barGroups) become new roots.
---Hidden bars are optionally collapsed: their children re-parent to the hidden bar's parent.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
---@param collapseHidden boolean? # If true, skip hidden bars and re-parent their children
---@param includeHidden boolean? # If true, include bars with visibility="never" in the tree
---@return table<string, TRB.Classes.Settings.AnchorTreeNode> # Map of rootBarKey -> rootNode
function TRB.Functions.Bar:BuildAnchorForest(settings, barGroups, collapseHidden, includeHidden)
	if not settings or not barGroups then
		return {}
	end

	local allKeys = self:GetAllBarKeys(barGroups)

	-- Build all nodes; bars with barKey="screen" or no anchor are roots
	---@type table<string, TRB.Classes.Settings.AnchorTreeNode>
	local nodes = {}
	---@type table<string, string> # child -> parent adjacency
	local parentOf = {}
	for _, barKey in ipairs(allKeys) do
		local barSettings = self:GetBarSettings(settings, barKey)
		local barGroup = barGroups[barKey]
		local anchor = self:GetBarAnchor(settings, barKey)
		local isRoot = (not anchor) or (not anchor.barKey) or (anchor.barKey == "screen")

		-- Orphan check: if the anchor target doesn't exist in barGroups, walk up
		-- the settings-based anchor chain to find the nearest valid ancestor.
		-- This handles cases where an intermediate bar wasn't created (e.g., Druid
		-- secondary bar not created when form switching and showComboPoints are both
		-- disabled, but the mana bar is anchored to "secondary" which normally
		-- anchors to "primary"). Only promote to root if no valid ancestor is found.
		if not isRoot and anchor and not barGroups[anchor.barKey] then
			local resolvedAnchorKey = nil
			local visited = {}
			local walkKey = anchor.barKey --[[@as string?]]
			while walkKey and not barGroups[walkKey] do
				if visited[walkKey] then break end
				visited[walkKey] = true
				local walkAnchor = self:GetBarAnchor(settings, walkKey)
				if walkAnchor and walkAnchor.barKey and walkAnchor.barKey ~= "screen" then
					walkKey = walkAnchor.barKey
				else
					walkKey = nil
				end
			end
			if walkKey and barGroups[walkKey] then
				-- Found a valid ancestor: re-anchor to it, preserving the
				-- original anchor's attach/anchor points and offsets.
				resolvedAnchorKey = walkKey
				anchor = {
					barKey = resolvedAnchorKey,
					anchorPoint = anchor.anchorPoint,
					attachPoint = anchor.attachPoint,
					xOffset = anchor.xOffset,
					yOffset = anchor.yOffset,
					matchWidth = anchor.matchWidth,
					matchHeight = anchor.matchHeight or false,
				}
			else
				isRoot = true
			end
		end

		nodes[barKey] = {
			barKey = barKey,
			anchor = isRoot and nil or anchor,
			children = {},
			barGroup = barGroup,
			barSettings = barSettings,
			width = barSettings and barSettings.width or 0,
			height = barSettings and barSettings.height or 0,
		}
		if not isRoot and anchor then
			parentOf[barKey] = anchor.barKey
		end
	end

	-- Identify roots: nodes that have no parent entry
	local roots = {}
	for _, barKey in ipairs(allKeys) do
		if not parentOf[barKey] then
			roots[barKey] = nodes[barKey]
		end
	end

	-- Assign each non-root bar to its root's tree by walking up the parent chain
	-- Build parent-child relationships
	for _, barKey in ipairs(allKeys) do
		if parentOf[barKey] then
			local parentKey = parentOf[barKey]

			if collapseHidden then
				-- Walk up the parent chain to find the first visible parent.
				-- If all ancestors are hidden, parentKey becomes nil and this bar is promoted to a root.
				local effectiveParentKey = parentKey
				local visited = {}
				while effectiveParentKey and not self:IsBarVisible(settings, effectiveParentKey, includeHidden) do
					if visited[effectiveParentKey] then break end
					visited[effectiveParentKey] = true
					effectiveParentKey = parentOf[effectiveParentKey]
				end
				parentKey = effectiveParentKey
			end

			-- Only add visible bars (or all bars if includeHidden)
			if self:IsBarVisible(settings, barKey, includeHidden) then
				if parentKey and nodes[parentKey] then
					table.insert(nodes[parentKey].children, nodes[barKey])
				else
					-- Parent chain collapsed to nil (all ancestors hidden), so this node becomes a root.
					roots[barKey] = nodes[barKey]
					nodes[barKey].anchor = nil
				end
			end
		end
	end

	return roots
end

---Calculates the pixel position of an anchor point on a rectangle.
---Origin is at bottom-left of the rectangle (WoW convention).
---@param width number
---@param height number
---@param point string # One of the 9 anchor points
---@return number x
---@return number y
function TRB.Functions.Bar:CalculateAnchorPointOffset(width, height, point)
	local x, y = 0, 0
	if point == "TOPLEFT" then
		x, y = 0, height
	elseif point == "TOP" then
		x, y = width / 2, height
	elseif point == "TOPRIGHT" then
		x, y = width, height
	elseif point == "LEFT" then
		x, y = 0, height / 2
	elseif point == "CENTER" then
		x, y = width / 2, height / 2
	elseif point == "RIGHT" then
		x, y = width, height / 2
	elseif point == "BOTTOMLEFT" then
		x, y = 0, 0
	elseif point == "BOTTOM" then
		x, y = width / 2, 0
	elseif point == "BOTTOMRIGHT" then
		x, y = width, 0
	end
	return x, y
end

-- ============================================================================
-- End Anchor Tree System
-- ============================================================================

---Configuration for constructing an anchored bar group
---@class TRB.Classes.AnchoredBarGroupConfig
---@field public barKey string # The bar's key in barGroups ("secondary", "health", or a BarTypeRegistry key). Used to resolve the bar's frame level from its anchor depth.
---@field public settingsKey string? # Key to read from settings (e.g., "comboPoints", "healthBar"). Ignored if settingsTable is provided.
---@field public settingsTable table? # Direct settings table to use instead of looking up via settingsKey
---@field public colorsKey string? # Key to read from settings.colors (e.g., "comboPoints", "healthBar"). Ignored if colorsTable is provided.
---@field public colorsTable table? # Direct colors table to use instead of looking up via colorsKey
---@field public nodeCount integer? # Fixed node count, or nil to use TRB.Data.character.maxResource2
---@field public useApplyLayout boolean # If true, use group:ApplyLayout(); if false, size single node directly
---@field public defaultAnchorAbove boolean # If true, default anchor is TOP; if false, default is BOTTOM
---@field public textures { bar: string, border: string, background: string } # Texture setting keys
---@field public colors { border: string, background: string, bar: string } # Color setting keys within the colorsKey table
---@field public minMaxMode string # "discrete" (0-1), "stepped" (i-1,i), "health" (0-maxHealth), or "custom"
---@field public nodeBounds number[]? # "stepped" only: the value at each node edge, for nodes spanning uneven ranges
---@field public rootEffectiveWidth number? # Effective width of the bar's root, from the layout pass
---@field public rootEffectiveHeight number? # Effective height of the bar's root, from the layout pass
---@field public cdmWidthMatched boolean? # If true, CDM width matching is active and multi-node bars should force fullWidth
---@field public cdmHeightMatched boolean? # If true, Edit Mode anchor-frame height matching is active and vertical multi-node bars should force fullWidth
---@field public shouldInitiallyShow boolean? # If false, construction keeps the bar hidden and avoids calling Show() before runtime visibility logic runs

---Constructs an anchored bar group (combo points, health bar, etc.)
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param anchorGroup TRB.Classes.BarGroup # The group to anchor to (usually primary)
---@param targetGroup TRB.Classes.BarGroup # The group being constructed
---@param config TRB.Classes.AnchoredBarGroupConfig # Configuration for this bar group type
---@param applyAppearance boolean?
function TRB.Functions.Bar:ConstructAnchoredBarGroup(settings, anchorGroup, targetGroup, config, applyAppearance)
	-- Allow direct settings table OR lookup by key
	local groupSettings = config.settingsTable or (config.settingsKey and settings[config.settingsKey])
	if groupSettings == nil then
		return
	end

	if applyAppearance == nil then
		applyAppearance = true
	end

	-- Verify the target group has valid nodes (not destroyed)
	if targetGroup.nodes == nil or targetGroup:GetNode(1) == nil then
		return
	end

	-- Get effective width (may be CDM-matched) from barGroups or fall back to settings
	local barGroups = TRB.Frames.barGroups
	local effectiveWidth = (barGroups and barGroups.effectiveWidth) or settings.bar.width

	local strata = TRB.Data.settings.core.strata.level
	local frameLevel = self:GetBarFrameLevel(config.barKey)

	-- Determine node count
	-- Priority: 1) config.nodeCount (explicit), 2) lastRebuildNodeCount (from RebuildNodes, respects compressed view), 3) maxResource2
	local nodes
	if config.nodeCount ~= nil then
		nodes = config.nodeCount
	elseif targetGroup.lastRebuildNodeCount ~= nil then
		-- Use the node count from the last RebuildNodes call (respects compressed view)
		nodes = targetGroup.lastRebuildNodeCount
	else
		nodes = TRB.Data.character.maxResource2
		if nodes == nil or nodes == 0 then
			nodes = targetGroup.maxNodes or 1
		end
		nodes = math.min(nodes, targetGroup.maxNodes or nodes)
	end

	-- Set node count
	targetGroup:SetNodeCount(nodes)
	targetGroup.nodeBounds = config.minMaxMode == "stepped" and config.nodeBounds or nil

	-- Set layout parameters
	-- fullWidth stretches nodes to fill the growth axis. After dimension swap,
	-- width = growth axis for both horizontal and vertical orientations, so
	-- matchWidth controls fullWidth for horizontal growth and matchHeight for vertical.
	local matchWidth = self:GetMatchWidth(groupSettings) or config.cdmWidthMatched
	local matchHeight = self:GetMatchHeight(groupSettings) or config.cdmHeightMatched
	local growthDir = groupSettings.growthDirection or "leftRight"
	local isVertGrowth = (growthDir == "topBottom" or growthDir == "bottomTop")
	-- Also set for an upright row that matches only its width, as an upright Totems bar goes by that.
	local fullWidth = isVertGrowth and matchHeight or matchWidth
	targetGroup:SetLayout(self:GetEffectiveSpacing(groupSettings), fullWidth, "HORIZONTAL", groupSettings.growthDirection)

	-- Set frame strata
	targetGroup:SetFrameStrata(strata)

	-- Resolve anchor: new system with legacy fallback
	local anchor = groupSettings.anchor
	if not anchor then
		-- Fallback: synthesize from legacy fields
		if groupSettings.relativeTo then
			local mapping = TRB.Data.constants.relativeToAnchorMap[groupSettings.relativeTo]
			if mapping then
				anchor = {
					barKey = "primary",
					anchorPoint = mapping.anchorPoint,
					attachPoint = mapping.attachPoint,
					xOffset = groupSettings.xPos or 0,
					yOffset = groupSettings.yPos or 0,
					matchWidth = groupSettings.fullWidth or false,
					matchHeight = false,
				}
			end
		end
		-- Ultimate fallback
		if not anchor then
			if config.defaultAnchorAbove then
				anchor = { barKey = "primary", anchorPoint = "TOP", attachPoint = "BOTTOM", xOffset = 0, yOffset = 0, matchWidth = true, matchHeight = false }
			else
				anchor = { barKey = "primary", anchorPoint = "BOTTOM", attachPoint = "TOP", xOffset = 0, yOffset = 0, matchWidth = true, matchHeight = false }
			end
		end
	end

	-- Resolve the actual anchor frame
	-- Use GetAnchorFrame() which returns the border frame for single-node bars
	-- and the container frame for multi-node bars, giving us the full visual extent.
	local anchorContainer
	local isScreenRoot = false
	if anchor.barKey == "screen" then
		-- Screen-anchored bar: check if it's a tree root with a wrapper frame.
		-- ApplyBarGroupsLayout parents root bar containers to their wrapper frame.
		-- If the container has been parented to a wrapper, position relative to the wrapper,
		-- NOT UIParent. The wrapper handles CDM/EditMode positioning.
		local currentParent = targetGroup.containerFrame:GetParent() --[[@as TRB.Classes.EditModeWrapper?]]
		if currentParent and currentParent ~= UIParent and currentParent.trbRootBarKey then
			-- Container is parented to a TRB wrapper frame — position inside it
			anchorContainer = currentParent
			isScreenRoot = true
		else
			anchorContainer = UIParent
		end
	elseif anchorGroup and anchorGroup.GetAnchorFrame then
		-- Bar anchor: position relative to anchorGroup's visual extent (border)
		anchorContainer = anchorGroup:GetAnchorFrame()
	else
		-- Fallback: anchorGroup is nil. This happens when a bar was promoted to a
		-- forest root because its anchor target was hidden (e.g., primary has neverShow).
		-- Check if the container is already parented to a TRB wrapper frame; if so,
		-- treat it as a screen root so it positions inside its wrapper rather than
		-- being placed off-screen via the original anchor points against UIParent.
		local currentParent = targetGroup.containerFrame:GetParent() --[[@as TRB.Classes.EditModeWrapper?]]
		if currentParent and currentParent ~= UIParent and currentParent.trbRootBarKey then
			anchorContainer = currentParent
			isScreenRoot = true
		else
			anchorContainer = UIParent
		end
	end

	-- Calculate dimensions
	local groupWidth = self:RoundToPixels(groupSettings.width)
	local groupHeight = self:RoundToPixels(groupSettings.height)
	local groupBorder = groupSettings.border

	-- Determine SetPoint values from the anchor
	local attachPoint = anchor.attachPoint
	local anchorPoint = anchor.anchorPoint
	local xPos, yPos = GetDrawnOffsets(settings, config.barKey, anchor)

	local isVerticalFill = self:IsVerticalFill(groupSettings.fillDirection)

	-- Match Width: match the anchor's width while preserving anchor/attach points.
	if anchor.matchWidth and anchor.barKey ~= "screen" then
		groupWidth = self:GetRenderedBarGroupWidth(anchorGroup) or select(2, self:ResolveBarWidth(settings, anchor.barKey))
	end

	-- Match Height: match the anchor's height while preserving anchor/attach points.
	if anchor.matchHeight and anchor.barKey ~= "screen" then
		groupHeight = self:GetRenderedBarGroupHeight(anchorGroup) or select(2, self:ResolveBarHeight(settings, anchor.barKey))
	end

	if not anchor.matchWidth and not anchor.matchHeight and anchor.barKey == "screen" and config.rootEffectiveWidth then
		-- Screen-anchored root bar: use the root's effective width (accounts for CDM width matching)
		groupWidth = config.rootEffectiveWidth
	end

	-- CDM width matching override: when Edit Mode has CDM width matching active for this
	-- bar's root, the CDM width should take precedence over the resolved groupWidth.
	-- This handles the case where the bar's own anchor is "primary" with matchWidth=true
	-- (resolved above to primary's width), but Edit Mode has positioned the wrapper at CDM
	-- with a wider CDM width.
	if config.cdmWidthMatched and config.rootEffectiveWidth then
		groupWidth = config.rootEffectiveWidth
	end

	-- Height matching override: when Edit Mode has anchor frame height matching active,
	-- use the anchor frame's height instead of settings height.
	if config.cdmHeightMatched and config.rootEffectiveHeight then
		groupHeight = config.rootEffectiveHeight
	end

	-- Inside Anchor Border: shrink the matched sides and nudge off the anchored edges by the anchor bar's border.
	if groupSettings.insideAnchorBorder and anchor.barKey ~= "screen" and anchorGroup ~= nil and anchorGroup.GetNode ~= nil then
		local anchorNode = anchorGroup:GetNode(1)
		local inset = anchorNode ~= nil and anchorNode.border or 0
		if inset > 0 then
			if anchor.matchWidth then
				groupWidth = groupWidth - (inset * 2)
			end
			if anchor.matchHeight then
				groupHeight = groupHeight - (inset * 2)
			end
			if string.find(anchorPoint, "LEFT", 1, true) then
				xPos = xPos + inset
			elseif string.find(anchorPoint, "RIGHT", 1, true) then
				xPos = xPos - inset
			end
			if string.find(anchorPoint, "BOTTOM", 1, true) then
				yPos = yPos + inset
			elseif string.find(anchorPoint, "TOP", 1, true) then
				yPos = yPos - inset
			end
		end
	end

	-- Position the target container using the new anchor system
	targetGroup.containerFrame:ClearAllPoints()
	if isScreenRoot then
		-- Screen-anchored tree root: position relative to wrapper frame.
		-- The wrapper handles CDM/EditMode positioning; the container just sits at its top.
		self:AnchorRootContainer(targetGroup.containerFrame, "TOP", anchorContainer)
	else
		targetGroup.layoutXOffset, targetGroup.layoutYOffset = xPos, yPos
		targetGroup.containerFrame:SetPoint(attachPoint, anchorContainer, anchorPoint, xPos, yPos)
	end
	-- Container first: SetFrameLevel on a parent shifts its children by the same delta, so the
	-- nodes below have to be levelled after their container, not before.
	targetGroup.containerFrame:SetFrameLevel(frameLevel)

	-- Apply layout or size directly based on config
	if config.useApplyLayout then
		-- Multi-node layout (combo points, runes, etc.)
		-- Use groupWidth for totalWidth: it has been resolved for matchWidth (parent's width)
		-- or screen-anchored root (rootEffectiveWidth/CDM). Otherwise the row adds up from its nodes.

		-- ApplyLayout expects parameters pre-rotated for vertical growth:
		--   totalWidth = extent along growth axis (height for vertical)
		--   nodeWidth  = per-node extent along growth axis
		--   nodeHeight = cross dimension (width for vertical)
		if isVertGrowth then
			targetGroup:ApplyLayout(
				matchHeight and groupHeight or nil,
				groupSettings.height,
				groupWidth,
				groupSettings.border
			)
		else
			targetGroup:ApplyLayout(
				matchWidth and groupWidth or nil,
				groupSettings.width,
				groupHeight,
				groupSettings.border
			)
		end

		-- Apply fill direction to all nodes in the group
		targetGroup:SetAllNodeFillDirections(groupSettings.fillDirection)

		-- Set min/max for multi-node bars.
		-- ApplyLayout does not set min/max, and StatusBar frames default to (0,0),
		-- which causes all SetValue() calls to scale to 0 (empty).
		if config.minMaxMode == "discrete" then
			-- The secondary bar may declare a "resource" first node through the spec descriptor.
			local secondaryMinMaxMode = config.settingsKey == "comboPoints" and self:GetSecondaryMinMaxMode() or "discrete"
			for i = 1, nodes do
				local multiNode = targetGroup:GetNode(i)
				if multiNode then
					if secondaryMinMaxMode == "resource" then
						self:ApplySecondaryNodeMinMax(multiNode, i, secondaryMinMaxMode)
					else
						multiNode:SetMinMax(0, 1)
					end
				end
			end
		elseif config.minMaxMode == "stepped" then
			for i = 1, nodes do
				local multiNode = targetGroup:GetNode(i)
				if multiNode then
					multiNode:SetMinMax(targetGroup:GetSteppedNodeRange(i))
				end
			end
		end
	else
		-- Single-node direct sizing (health bar, castbar, etc.)
		-- A side ability icon claims a strip of the footprint: left/right shrink the node inside a
		-- container that keeps its width, top/bottom grow the container and leave the node alone.
		local iconReservation = self:GetBarIconReservation(groupSettings, groupHeight)
		local containerWidth = groupWidth
		local containerHeight = groupHeight
		local nodeWidth = groupWidth
		local nodeHeight = groupHeight
		if iconReservation then
			containerHeight = groupHeight + iconReservation.heightReserved
			nodeWidth = math.max(groupWidth - iconReservation.widthReserved, self:RoundToPixels(1))
		end
		targetGroup.iconReserved = iconReservation ~= nil

		targetGroup.containerFrame:SetWidth(containerWidth)
		targetGroup.containerFrame:SetHeight(containerHeight)
		targetGroup.layoutHeight = containerHeight -- Store layout height for collapse/expand by ProcessBars
		targetGroup.layoutWidth = containerWidth -- Store layout width for collapse/expand by ProcessBars

		local singleNode = targetGroup:GetNode(1)
		if singleNode then
			singleNode:SetDimensions(nodeWidth, nodeHeight, groupBorder)
			singleNode:SetFillDirection(groupSettings.fillDirection)
			singleNode:SetFrameLevel(frameLevel)

			-- Position node within container
			local nodeFrame = singleNode:GetFrame()
			if nodeFrame then
				nodeFrame:ClearAllPoints()
				if iconReservation then
					-- Pin the node to the container corner away from the icon's strip; its explicit
					-- size from SetDimensions then leaves exactly that strip free.
					local side = iconReservation.side
					local nodePoint = "TOPLEFT"
					if side == "left" then
						nodePoint = "TOPRIGHT"
					elseif side == "top" then
						nodePoint = "BOTTOMLEFT"
					end
					nodeFrame:SetPoint(nodePoint, targetGroup.containerFrame, nodePoint, 0, 0)
					-- groupBorder, not an icon-specific setting: the icon border matches the bar's
					singleNode:ApplyIconLayout(side, iconReservation.size, iconReservation.spacing, groupBorder, iconReservation.zoom)
					-- Seed the icon border with the bar's base color so it starts matching the bar instead of
					-- the BackdropTemplate default (white). The cache the icon normally follows isn't populated
					-- until the first appearance/render pass, which for cast bars only happens on an actual cast.
					local iconColorSettings = config.colorsTable or (config.colorsKey and settings.colors[config.colorsKey])
					local iconBorderColor = config.colors and config.colors.border and iconColorSettings and iconColorSettings[config.colors.border]
					if type(iconBorderColor) == "table" then
						iconBorderColor = iconBorderColor.color
					end
					if iconBorderColor then
						singleNode:SetIconBorderColorString(iconBorderColor)
					end
					-- Same for the background an empty (placeholder) icon shows.
					local iconBackgroundColor = config.colors and config.colors.background and iconColorSettings and iconColorSettings[config.colors.background]
					if type(iconBackgroundColor) == "table" then
						iconBackgroundColor = iconBackgroundColor.color
					end
					if iconBackgroundColor then
						singleNode:SetIconBackgroundColorString(iconBackgroundColor)
					end
					-- The strip is reserved either way, so show the frame: with art when something has assigned
					-- it, else empty, which the render path then keeps asserting between casts.
					if singleNode.iconTexture ~= nil then
						singleNode:SetIconVisible(true)
					else
						singleNode:ShowIconPlaceholder()
					end
					-- Hover tooltip for the spell the icon is showing. Opt-in, since a hoverable icon blocks
					-- world mouseover over its square.
					local tooltipBarKey = config.barKey
					if groupSettings.icon.showTooltip and tooltipBarKey ~= nil then
						singleNode:SetIconTooltipProvider(function()
							return TRB.Functions.Bar:GetBarIconTooltipSpellId(tooltipBarKey)
						end)
					else
						singleNode:SetIconTooltipProvider(nil)
					end
				else
					nodeFrame:SetAllPoints(targetGroup.containerFrame)
					singleNode:SetIconVisible(false)
					singleNode:SetIconTooltipProvider(nil)
				end
				-- Uninterruptible shield: cast-bar-only, a bar-level setting (sibling of icon). Laid out
				-- regardless of the icon being enabled -- a bar-targeted shield shows with the icon off. Size
				-- and anchor are geometry (safe here); alpha/visibility is driven per cast by the render path.
				local shield = groupSettings and groupSettings.uninterruptibleShield
				if shield then
					singleNode:ApplyShieldLayout(shield.mode or "behind", shield.target or "icon", shield.sizePercent or 175, shield.anchor or "CENTER")
				end
			end

			-- Set min/max based on mode
			if config.minMaxMode == "health" then
				local healthMax = TRB.Data.snapshotData and TRB.Data.snapshotData.attributes.healthMax or UnitHealthMax("player")
				singleNode:SetMinMax(0, healthMax)
			elseif config.minMaxMode == "mana" then
				local manaMax = UnitPowerMax("player", Enum.PowerType.Mana) or 1
				singleNode:SetMinMax(0, manaMax)
			elseif config.minMaxMode == "discrete" then
				singleNode:SetMinMax(0, 1)
			end
			-- "custom" mode leaves min/max to be set externally
		end
	end

	-- Apply appearance only when requested
	if applyAppearance then
		-- Allow direct colors table OR lookup by key
		local colorSettings = config.colorsTable or (config.colorsKey and settings.colors[config.colorsKey])
		if colorSettings then
			for i = 1, nodes do
				local node = targetGroup:GetNode(i)
				if node then
					-- Clear cached colors for this node before setting textures.
					-- SetTextures() calls ApplyBackdrop() which resets border color to white.
					-- Without clearing the cache, SetBorderColor() may skip the update
					-- if it thinks the cached color matches the desired color.
					TRB.Data.cache.colors.border[node.borderKey] = nil
					TRB.Data.cache.colors.backdrop[node.backgroundKey] = nil

					node:SetTextures(
						settings.textures[config.textures.bar],
						settings.textures[config.textures.border],
						settings.textures[config.textures.background]
					)

					-- Set min/max for multi-node layouts
					if config.useApplyLayout then
						if config.minMaxMode == "stepped" then
							node:SetMinMax(targetGroup:GetSteppedNodeRange(i))
						elseif config.settingsKey == "comboPoints" and self:GetSecondaryMinMaxMode() == "resource" then
							self:ApplySecondaryNodeMinMax(node, i, "resource")
						else
							node:SetMinMax(0, 1)
						end
					end

					node:SetFrameLevel(frameLevel)

					-- Handle color values that may be strings or tables with .color property
					local borderColor = colorSettings[config.colors.border]
					if type(borderColor) == "table" then
						borderColor = borderColor.color
					end
					node:SetBorderColor(borderColor)

					local backgroundColor = colorSettings[config.colors.background]
					if type(backgroundColor) == "table" then
						backgroundColor = backgroundColor.color
					end
					node:SetBackgroundColorFromString(backgroundColor)

					local barColorEntry = colorSettings[config.colors.bar]
					TRB.Functions.Color:ApplyFillColor(node, barColorEntry)
				end
			end
		end
	end

	-- Show the group and active nodes only if spec is supported (enabled)
	-- This prevents health bars and other anchored bars from showing when the spec is disabled
	if TRB.Data.specSupported then
		if config.shouldInitiallyShow == false then
			targetGroup:Hide()
			targetGroup:HideAllNodes()
		else
			targetGroup:Show()
			targetGroup:ShowNodes(nodes)

			-- If render transition is active, keep it hidden (alpha 0) despite the Show() call
			if self:IsRenderTransitionActive() then
				SetBarGroupsAlpha(0)
			end
		end
	else
		targetGroup:Hide()
	end
end

---Constructs a secondary bar group (combo points, arcane charges, etc.)
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param primaryGroup TRB.Classes.BarGroup
---@param secondaryGroup TRB.Classes.BarGroup
---@param applyAppearance boolean?
function TRB.Functions.Bar:ConstructSecondaryBarGroup(settings, primaryGroup, secondaryGroup, applyAppearance, minMaxModeOverride)
	local barGroups = TRB.Frames.barGroups
	local widthMatched = TRB.Functions.EditMode:IsWidthMatchingEnabled(nil, "secondary")
	local heightMatched = TRB.Functions.EditMode:IsHeightMatchingEnabled(nil, "secondary")

	-- Determine the effective root dimensions for secondary.
	-- Priority: rootEffective* (if secondary is a forest root) > anchor frame dimensions > nil
	local rootEffWidth = barGroups and barGroups.rootEffectiveWidths and barGroups.rootEffectiveWidths["secondary"]
	if not rootEffWidth and widthMatched then
		-- Secondary is a child of primary in the forest, but Edit Mode has width
		-- matching enabled for it. Get the anchor frame width directly.
		local anchorFrameKey = TRB.Functions.EditMode:GetAnchorFrameKey(nil, "secondary")
		local customFrameName = TRB.Functions.EditMode:GetCustomFrameName(nil, "secondary")
		rootEffWidth = TRB.Functions.EditMode:GetAnchorFrameWidth(anchorFrameKey, customFrameName)
	end
	local rootEffHeight = barGroups and barGroups.rootEffectiveHeights and barGroups.rootEffectiveHeights["secondary"]
	if not rootEffHeight and heightMatched then
		local anchorFrameKey = TRB.Functions.EditMode:GetAnchorFrameKey(nil, "secondary")
		local customFrameName = TRB.Functions.EditMode:GetCustomFrameName(nil, "secondary")
		rootEffHeight = TRB.Functions.EditMode:GetAnchorFrameHeight(anchorFrameKey, customFrameName)
	end

	---@type TRB.Classes.AnchoredBarGroupConfig
	local config = {
		barKey = "secondary",
		settingsKey = "comboPoints",
		colorsKey = "comboPoints",
		nodeCount = nil, -- Dynamic based on maxResource2
		useApplyLayout = true,
		defaultAnchorAbove = true,
		rootEffectiveWidth = rootEffWidth,
		rootEffectiveHeight = rootEffHeight,
		cdmWidthMatched = widthMatched,
		cdmHeightMatched = heightMatched,
		textures = {
			bar = "comboPointsBar",
			border = "comboPointsBorder",
			background = "comboPointsBackground"
		},
		colors = {
			border = "border",
			background = "background",
			bar = "base"
		},
		minMaxMode = minMaxModeOverride or "discrete"
	}

	self:ConstructAnchoredBarGroup(settings, primaryGroup, secondaryGroup, config, applyAppearance)
end

---Constructs a health bar group
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param primaryGroup TRB.Classes.BarGroup
---@param healthGroup TRB.Classes.BarGroup
---@param applyAppearance boolean?
function TRB.Functions.Bar:ConstructHealthBarGroup(settings, primaryGroup, healthGroup, applyAppearance)
	---@type TRB.Classes.AnchoredBarGroupConfig
	local config = {
		barKey = "health",
		settingsKey = "healthBar",
		colorsKey = "healthBar",
		nodeCount = 1, -- Health bar always has 1 node
		useApplyLayout = false,
		defaultAnchorAbove = false,
		textures = {
			bar = "healthBar",
			border = "healthBorder",
			background = "healthBackground"
		},
		colors = {
			border = "border",
			background = "background",
			bar = "bar"
		},
		minMaxMode = "health"
	}

	self:ConstructAnchoredBarGroup(settings, primaryGroup, healthGroup, config, applyAppearance)
end

---Applies layout to one non-primary anchored bar group.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
---@param barKey string
---@param anchorGroup TRB.Classes.BarGroup?
---@param applyAppearance boolean?
function TRB.Functions.Bar:ApplyAnchoredBarGroupLayout(settings, barGroups, barKey, anchorGroup, applyAppearance)
	if settings == nil or barGroups == nil or barKey == nil or barKey == "primary" then
		return
	end

	local barGroup = barGroups[barKey]
	if barGroup == nil then
		return
	end

	if barKey == "secondary" then
		local secondaryMinMaxMode = self:GetSecondaryMinMaxMode()
		self:ConstructSecondaryBarGroup(settings, anchorGroup, barGroup, applyAppearance, secondaryMinMaxMode == "stepped" and "stepped" or nil)

		if secondaryMinMaxMode == "resource" then
			local sfNode = barGroup:GetNode(1)
			if sfNode then
				self:ApplySecondaryNodeMinMax(sfNode, 1, secondaryMinMaxMode)
			end
		end
		return
	end

	if barKey == "health" then
		self:ConstructHealthBarGroup(settings, anchorGroup, barGroup, applyAppearance)
		return
	end

	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	local barTypeDef = registry:Get(barKey)
	if barTypeDef == nil then
		return
	end

	local barSettings = settings.bars and settings.bars[barKey]
	local defaultSettings = nil
	if not barSettings then
		defaultSettings = barTypeDef:GetDefaultDimensions()
	end
	local effectiveSettings = barSettings or defaultSettings or {}
	effectiveSettings.width = effectiveSettings.width
	effectiveSettings.height = effectiveSettings.height
	effectiveSettings.border = effectiveSettings.border
	effectiveSettings.spacing = effectiveSettings.spacing
	effectiveSettings.fullWidth = effectiveSettings.fullWidth
	effectiveSettings.relativeTo = effectiveSettings.relativeTo
	effectiveSettings.xPos = effectiveSettings.xPos
	effectiveSettings.yPos = effectiveSettings.yPos
	effectiveSettings.fillDirection = effectiveSettings.fillDirection or (defaultSettings and defaultSettings.fillDirection) or barTypeDef.fillDirection or "leftRight"
	effectiveSettings.growthDirection = effectiveSettings.growthDirection or (defaultSettings and defaultSettings.growthDirection) or barTypeDef.growthDirection or "leftRight"

	local colorSettings = settings.colors and settings.colors.bars and settings.colors.bars[barKey]
	local widthMatched = TRB.Functions.EditMode:IsWidthMatchingEnabled(nil, barKey)
	local heightMatched = TRB.Functions.EditMode:IsHeightMatchingEnabled(nil, barKey)
	local rootEffWidth = barGroups.rootEffectiveWidths and barGroups.rootEffectiveWidths[barKey]
	local rootEffHeight = barGroups.rootEffectiveHeights and barGroups.rootEffectiveHeights[barKey]
	if not rootEffWidth and widthMatched then
		local anchorFrameKey = TRB.Functions.EditMode:GetAnchorFrameKey(nil, barKey)
		local customFrameName = TRB.Functions.EditMode:GetCustomFrameName(nil, barKey)
		rootEffWidth = TRB.Functions.EditMode:GetAnchorFrameWidth(anchorFrameKey, customFrameName)
	end
	if not rootEffHeight and heightMatched then
		local anchorFrameKey = TRB.Functions.EditMode:GetAnchorFrameKey(nil, barKey)
		local customFrameName = TRB.Functions.EditMode:GetCustomFrameName(nil, barKey)
		rootEffHeight = TRB.Functions.EditMode:GetAnchorFrameHeight(anchorFrameKey, customFrameName)
	end

	local effectiveNodeCount = barTypeDef.maxNodes or 1
	if barTypeDef.nodeColors and colorSettings then
		local enabledCount = barTypeDef:GetEnabledNodeCount(colorSettings)
		if enabledCount > 0 then
			effectiveNodeCount = enabledCount
		end
	end
	if barTypeDef.liveNodeCountFunc ~= nil then
		local liveCount = barTypeDef.liveNodeCountFunc()
		if liveCount ~= nil and liveCount > 0 then
			effectiveNodeCount = math.min(liveCount, effectiveNodeCount)
		end
	end
	local nodeBounds = nil
	if barTypeDef.nodeBoundsFunc ~= nil then
		nodeBounds = barTypeDef.nodeBoundsFunc(effectiveSettings)
		if nodeBounds ~= nil and #nodeBounds > 1 then
			effectiveNodeCount = math.min(#nodeBounds - 1, effectiveNodeCount)
		else
			nodeBounds = nil
		end
	end

	---@type TRB.Classes.AnchoredBarGroupConfig
	local config = {
		barKey = barKey,
		settingsTable = effectiveSettings,
		colorsTable = colorSettings,
		nodeCount = effectiveNodeCount,
		useApplyLayout = barTypeDef.isMultiNode and effectiveNodeCount > 1,
		defaultAnchorAbove = true,
		textures = {
			bar = barKey .. "Bar",
			border = barKey .. "Border",
			background = barKey .. "Background"
		},
		colors = {
			border = "border",
			background = "background",
			bar = "bar"
		},
		minMaxMode = barTypeDef.minMaxMode or "custom",
		nodeBounds = nodeBounds,
		rootEffectiveWidth = rootEffWidth,
		rootEffectiveHeight = rootEffHeight,
		cdmWidthMatched = widthMatched,
		cdmHeightMatched = heightMatched,
	}

	local inEditMode = TRB.Functions.EditMode:IsShowingAllBars()
	local barIsVisible = self:IsBarVisible(settings, barKey, inEditMode) and not self:IsBarTalentGatedHidden(barKey)
	-- Edit Mode previews everything except bars set to "Never Show", which stay collapsed.
	if inEditMode and self:IsBarNeverShow(settings, barKey) then
		barIsVisible = false
	end
	local shouldInitiallyShow = barIsVisible
	-- Castbar's on-screen visibility is driven entirely by active cast state (Functions/Castbar.lua),
	-- so always construct it hidden outside Edit Mode. IsBarVisible special-cases the castbar to true
	-- (runtime-driven visibility) so barIsVisible stays true and its layout space is still reserved
	-- normally below, keeping anchored bars stable whether or not a cast is currently in progress.
	if TRB.Classes.BarTypeRegistry:IsSelfDriven(barKey) and not inEditMode then
		shouldInitiallyShow = false
	end
	config.shouldInitiallyShow = shouldInitiallyShow

	self:ConstructAnchoredBarGroup(settings, anchorGroup, barGroup, config, applyAppearance)
	if barTypeDef.onLayout ~= nil then
		barTypeDef.onLayout(barGroup, effectiveSettings, colorSettings)
	end

	if not barIsVisible then
		barGroup:Hide()
		barGroup:HideAllNodes()
		if barGroup.containerFrame then
			barGroup.containerFrame:SetHeight(0.001)
			barGroup.containerFrame:SetWidth(0.001)
		end
	end

	-- Cast bars keep barIsVisible=true (runtime-driven visibility), so the collapse above is skipped and
	-- their layout space stays reserved -- correct while enabled, since the bar can still appear on a cast.
	-- But one set to "Never Show" (or with no show condition checked) can never appear, so that reserved
	-- strip is just a gap that pushes anchored bars around. Collapse it here so anchored bars slide
	-- together, mirroring how ProcessBars collapses its own permanently-hidden bars. Edit Mode previews
	-- these normally (they are ProcessBars entries there), so this is live-only.
	if not inEditMode and barGroup.containerFrame then
		local visibility = settings.displayBar and settings.displayBar[barKey]
		local disabled = false
		if barKey == "castbar" then
			disabled = not TRB.Functions.Castbar:IsEnabled(visibility)
		elseif barKey == "petCastbar" then
			disabled = not TRB.Functions.PetCastbar:IsEnabled(visibility)
		elseif barKey == "targetCastbar" or barKey == "focusCastbar" then
			disabled = not TRB.Functions.TargetCastbar:IsEnabled(visibility)
		elseif TRB.Classes.BarTypeRegistry:IsSkyridingBar(barKey) then
			disabled = not TRB.Functions.Skyriding:IsEnabled(visibility)
		elseif TRB.Classes.BarTypeRegistry:IsSelfDriven(barKey) then
			disabled = not TRB.Functions.OtherBars:IsEnabledForLayout(barKey, visibility)
		end
		if disabled then
			barGroup.containerFrame:SetHeight(0.001)
			barGroup.containerFrame:SetWidth(0.001)
		end
	end
end

---Applies non-primary bar group layout in anchor-tree order.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
---@param forest table<string, TRB.Classes.Settings.AnchorTreeNode>
function TRB.Functions.Bar:ApplyAnchoredBarGroupsLayoutInTreeOrder(settings, barGroups, forest)
	if settings == nil or barGroups == nil or forest == nil then
		return
	end

	local function layoutNode(node)
		if node.barKey ~= "primary" then
			local anchorGroup
			if node.anchor and node.anchor.barKey and node.anchor.barKey ~= "screen" then
				anchorGroup = barGroups[node.anchor.barKey]
			end
			self:ApplyAnchoredBarGroupLayout(settings, barGroups, node.barKey, anchorGroup, false)
		end

		for _, child in ipairs(node.children or {}) do
			layoutNode(child)
		end
	end

	for _, rootNode in pairs(forest) do
		layoutNode(rootNode)
	end
end

---Applies layout to all custom bar groups registered in the BarTypeRegistry
---Uses ConstructAnchoredBarGroup for consistent positioning with health bar and combo points
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
function TRB.Functions.Bar:ApplyCustomBarGroupsLayout(settings, barGroups)
	if settings == nil or barGroups == nil or barGroups.primary == nil then
		return
	end
	
	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	local allBarTypes = registry:GetAll()
	
	for key, barTypeDef in pairs(allBarTypes) do
		local barGroup = barGroups[key]
		
		-- Apply layout if bar group exists
		if barGroup then
			-- Resolve the correct anchor group from settings
			local anchor = self:GetBarAnchor(settings, key)
			local anchorBarKey = (anchor and anchor.barKey) or "primary"
			local anchorGroup
			if anchorBarKey ~= "screen" then
				anchorGroup = barGroups[anchorBarKey] or barGroups.primary
			end
			-- anchorGroup may be nil if barKey="screen"; ConstructAnchoredBarGroup handles this

			-- Layout only; appearance is handled by ApplyCustomBarGroupsAppearance.
			self:ApplyAnchoredBarGroupLayout(settings, barGroups, key, anchorGroup, false)
		end
	end
end

---Applies appearance (textures/colors) to all custom bar groups registered in the BarTypeRegistry
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
---@param userBarsOnly boolean? # Only the bars the user added
function TRB.Functions.Bar:ApplyCustomBarGroupsAppearance(settings, barGroups, userBarsOnly)
	-- Mirror ApplyCustomBarGroupsLayout's primary guard: without primary the custom bars are never
	-- laid out, so texturing an unsized node throws "TexCoord out of range" in Blizzard's ApplyBackdrop.
	if settings == nil or barGroups == nil or barGroups.primary == nil then
		return
	end
	
	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	local allBarTypes = registry:GetAll()
	-- A bar the user added draws with its own spec's settings, whichever spec's this pass was given.
	local userBarSettings = TRB.Functions.CustomBars:GetDisplayedSettings() or settings
	local passSettings = settings

	for key, barTypeDef in pairs(allBarTypes) do
		local barGroup = barGroups[key]
		settings = barTypeDef.isUserBar and userBarSettings or passSettings

		-- Apply appearance if bar group exists, even if barSettings is missing (use fallbacks)
		if barGroup and (not userBarsOnly or barTypeDef.isUserBar) then
			-- Under a texture lock the main bar's textures win: a panel only syncs the per-bar keys it built
			-- dropdowns for, and the global panel builds none for class-specific bars.
			local textures = settings.textures
			local barTexture = textures and ((not textures.lockBar and textures[key .. "Bar"]) or textures.resourceBar)
			local borderTexture = textures and ((not textures.lockBorder and textures[key .. "Border"]) or textures.border)
			local backgroundTexture = textures and ((not textures.lockBackground and textures[key .. "Background"]) or textures.background)

			-- Get colors from nested structure, falling back to registry defaults for
			-- newly-added or partially-migrated custom bars.
			local defaultBarColors = barTypeDef:GetDefaultColors() or {}
			local barColors = settings.colors and settings.colors.bars and settings.colors.bars[key] or {}

			-- Propagate the definition's end cap policy to the group for the visibility sweep
			if barTypeDef.endCapMode then
				barGroup.endCapMode = barTypeDef.endCapMode
			end

			-- Apply to all nodes (use enabled count for multi-node bars with per-node enable)
			local nodeCount = barTypeDef.maxNodes or 1
			if barTypeDef.nodeColors and barColors then
				local enabledCount = barTypeDef:GetEnabledNodeCount(barColors)
				if enabledCount > 0 then
					nodeCount = enabledCount
				end
			end
			for i = 1, nodeCount do
				local node = barGroup:GetNode(i)
				if node then
					-- Set textures
					if barTexture and borderTexture and backgroundTexture then
						node:SetTextures(barTexture, borderTexture, backgroundTexture)
					end
					
					-- Get colors (handle both raw string and { color = "..." } objects)
					local borderColor = barColors.border or defaultBarColors.border
					if type(borderColor) == "table" then borderColor = borderColor.color end
					local backgroundColor = barColors.background or defaultBarColors.background
					if type(backgroundColor) == "table" then backgroundColor = backgroundColor.color end
						
					-- Get bar color entry - could be simple or threshold-based
					local barColorEntry = nil
					if barTypeDef.colorCurveType then
						-- Threshold-based - use the "low" color entry as default
						barColorEntry = barColors.low or defaultBarColors.low
					else
						-- Simple bar color entry
						barColorEntry = barColors.bar or defaultBarColors.bar
					end
				
					-- Only multi-node secret bars lose the end cap, where which node is highest is
					-- unknowable. A single node caps its own fill edge regardless of secrecy.
					if barTypeDef.usesSecretValue and barTypeDef.isMultiNode then
						node:ApplyEndCap(nil)
					else
						node:ApplyEndCap(barColors.endCap or defaultBarColors.endCap, borderColor)
					end

					-- Apply colors with fallbacks
					node:SetBorderColor(borderColor)
					node:SetBackgroundColorFromString(backgroundColor)
					if barColorEntry then
						TRB.Functions.Color:ApplyFillColor(node, barColorEntry)
					end

					node:SetFrameLevel(self:GetBarFrameLevel(key))
				end
			end
		end
	end
	-- The Skyriding bars draw their own colors, which the pass above just replaced.
	if not userBarsOnly then
		TRB.Functions.Skyriding:InvalidateRender()
	end
end

---Shows the end cap on the highest node with any fill in first..last and hides the rest of that run's caps.
---A secret value makes the answer unknowable, so the run shows no cap.
---@param group TRB.Classes.BarGroup
---@param first integer
---@param last integer
local function ShowHighestEndCapInRun(group, first, last)
	local highest = 0
	for i = last, first, -1 do
		local groupNode = group.nodes[i]
		if groupNode then
			local value = groupNode.frame:GetValue()
			if issecretvalue(value) then
				highest = 0
				break
			end
			if value ~= nil and value > 0 then
				highest = i
				break
			end
		end
	end

	for i = first, last do
		local groupNode = group.nodes[i]
		local slot = groupNode and groupNode.overlaySlots and groupNode.overlaySlots.endCap
		if slot then
			slot:SetEndCapShown(i == highest)
		end
	end
end

---Updates a multi-node group's end caps after a value change: "highest" caps the highest node with fill,
---"segments" does so within each of endCapSegmentEnds' runs, and "all" leaves empty nodes to self-hide.
---@param node TRB.Classes.BarNode
local function UpdateGroupEndCapVisibility(node)
	local group = node.group
	if group == nil or group.maxNodes <= 1 or node.endCapConfig == nil then
		return
	end
	local mode = group.endCapMode or "highest"
	if mode == "segments" then
		local first = 1
		if group.endCapSegmentEnds ~= nil then
			for _, last in ipairs(group.endCapSegmentEnds) do
				ShowHighestEndCapInRun(group, first, math.min(last, group.maxNodes))
				first = last + 1
			end
		end
		if first <= group.maxNodes then
			ShowHighestEndCapInRun(group, first, group.maxNodes)
		end
		return
	elseif mode ~= "highest" then
		return
	end

	-- Highest node with any fill; a secret value makes the answer unknowable, so hide every cap
	local highest = 0
	for i = group.nodeCount, 1, -1 do
		local groupNode = group.nodes[i]
		if groupNode then
			local value = groupNode.frame:GetValue()
			if issecretvalue(value) then
				highest = 0
				break
			end
			if value ~= nil and value > 0 then
				highest = i
				break
			end
		end
	end

	for i = 1, group.maxNodes do
		local groupNode = group.nodes[i]
		local slot = groupNode and groupNode.overlaySlots and groupNode.overlaySlots.endCap
		if slot then
			slot:SetEndCapShown(i == highest)
		end
	end
end

---Updates the value on a BarNode using the standard caching mechanism
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param key string
---@param node TRB.Classes.BarNode
---@param value number
---@param maxResource number?
function TRB.Functions.Bar:SetBarNodeValue(settings, key, node, value, maxResource)
	local barCache = TRB.Data.cache.values.bar
	local cache = barCache[key]
	if cache == nil then
		cache = {}
		barCache[key] = cache
	end
	local valueIsSecret = issecretvalue(value)
	local maxResourceIsSecret = maxResource and issecretvalue(maxResource) or false
	local inputsArePlain = not valueIsSecret and not maxResourceIsSecret

	-- The same plain inputs skip while nothing else has written the frame since (BarNode.valueEpoch).
	-- The cache holds the inputs as passed, and nil after a secret, so no compare touches a secret.
	if inputsArePlain and node ~= nil and cache.epoch == node.valueEpoch and cache.value == value
		and cache.maxResource == maxResource then
		return
	end

	if settings ~= nil and settings.bar ~= nil and node ~= nil then
		local max = node.rangeMax
		if max == nil then
			local _
			_, max = node:GetMinMax()
		end
		local barMaxValueIsSecret = issecretvalue(max)
		local inputValue, inputMaxResource = value, maxResource

		if barMaxValueIsSecret or valueIsSecret or maxResourceIsSecret then
			node:SetValue(value)
		else
			maxResource = maxResource or 1
			value = value or 0

			local factor = max / maxResource

			if maxResource == 0 then
				factor = max / 1
			end

			local scaledValue = value * factor
			if factor ~= math.huge and max ~= math.huge then
				node:SetValue(math.min(scaledValue, max))
			end
		end

		if inputsArePlain then
			cache.value = inputValue
			cache.maxResource = inputMaxResource
			cache.epoch = node.valueEpoch
		else
			cache.value = nil
			cache.maxResource = nil
			cache.epoch = nil
		end

		UpdateGroupEndCapVisibility(node)
	end
end

---IsGroupHeld for a stepped bar, whose nodes all take the same count and show it within their own ranges. The count may be
---secret, and one that is can't be compared, so the nodes are given it again whenever that is all that can have changed.
---@param group TRB.Classes.BarGroup
---@param max integer # How many nodes the bar draws
---@param count number
---@param a any
---@param b any
---@param c any
---@param d any
---@return boolean isHeld # Whether nothing is left to draw
function TRB.Functions.Bar:RefreshHeldCount(group, max, count, a, b, c, d)
	if not issecretvalue(count) then
		return self:IsGroupHeld(group, max, count, a, b, c, d)
	end
	if not self:IsGroupPaintHeld(group, max, nil, a, b, c, d) then
		return false
	end
	local nodes = group.nodes
	for x = 1, max do
		local node = nodes[x]
		if node ~= nil then
			node:SetValue(count)
		end
	end
	if nodes[1] ~= nil then
		UpdateGroupEndCapVisibility(nodes[1])
	end
	return true
end

---HoldGroup for a stepped bar, as RefreshHeldCount reads it back.
---@param group TRB.Classes.BarGroup
---@param max integer
---@param count number
---@param a any
---@param b any
---@param c any
---@param d any
function TRB.Functions.Bar:HoldCount(group, max, count, a, b, c, d)
	if issecretvalue(count) then
		self:HoldGroup(group, max, nil, a, b, c, d)
	else
		self:HoldGroup(group, max, count, a, b, c, d)
	end
end

---Writes one node of a held bar, such as the charge that is recharging, and leaves the bar held.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param key string
---@param node TRB.Classes.BarNode?
---@param value number
---@param maxResource number
function TRB.Functions.Bar:SetHeldNodeValue(settings, key, node, value, maxResource)
	if node ~= nil then
		self:SetBarNodeValue(settings, key, node, value, maxResource)
		node.hold.valued = true
	end
end

---Sets a BarNode's value using a DurationObject for secret-safe animation.
---Uses StatusBar:SetTimerDuration() to let WoW natively animate the bar progress.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param key string
---@param node TRB.Classes.BarNode
---@param durationObject any # A DurationObject from C_Spell.GetSpellChargeDuration() or similar
function TRB.Functions.Bar:SetBarNodeTimerDuration(settings, key, node, durationObject)
	if settings == nil or settings.bar == nil or node == nil or durationObject == nil then
		return
	end

	-- Invalidate the value cache for this key so future SetBarNodeValue calls don't skip
	TRB.Data.cache.values.bar[key] = TRB.Data.cache.values.bar[key] or {}
	TRB.Data.cache.values.bar[key].value = nil
	TRB.Data.cache.values.bar[key].maxResource = nil

	node:SetTimerDuration(durationObject, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime)
end

---Applies a custom bar's opt-in maximum value override, clamped to the bar's true maximum.
---Mirrors the primary bar's `settings.maxResource` behaviour, scoped to `settings.bars[barKey]`.
---@param barSettings TRB.Classes.Settings.SecondaryBar? # The bar's entry in `settings.bars`
---@param defaultMax number # The bar's true maximum when no override is enabled
---@return number
function TRB.Functions.Bar:GetCustomBarMaxValue(barSettings, defaultMax)
	local override = barSettings ~= nil and barSettings.maxResource or nil
	if override ~= nil and override.enabled == true and type(override.value) == "number" and override.value > 0 then
		return math.min(override.value, defaultMax)
	end

	return defaultMax
end

---Sets the primary value on a BarNode
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param key string
---@param node TRB.Classes.BarNode
---@param value number
function TRB.Functions.Bar:SetBarNodePrimaryValue(settings, key, node, value)
	local maxResource = TRB.Data.character.maxResource
	if maxResource ~= nil and maxResource > 0 then
		if settings.maxResource ~= nil and settings.maxResource.enabled == true and settings.maxResource.value > 0 then
			maxResource = math.min(settings.maxResource.value * TRB.Data.resourceFactor, maxResource)
		end
		-- Layout ranges the node once, so a max that changes afterward must re-range it here.
		if node ~= nil then
			local nodeMax = node.rangeMax
			if nodeMax == nil then
				local _
				_, nodeMax = node:GetMinMax()
			end
			if not issecretvalue(nodeMax) and nodeMax ~= maxResource then
				node:SetMinMax(0, maxResource)
			end
		end
		TRB.Functions.Bar:SetBarNodeValue(settings, key, node, value, maxResource)
	end
end

