local _, TRB = ...
-- Inside the 20Hz tick these reuse player/pet curve results until the next power or health event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent
local UnitHealthPercent = TRB.Functions.CurveMemo.UnitHealthPercent
TRB.Functions = TRB.Functions or {}
TRB.Functions.Threshold = {}
local ICON_OVERLAP_MODES = TRB.Data.constants.thresholdIconOverlapModes


---Returns the anchoring parameters for positioning a threshold line based on fill direction.
---@param fillDirection trbFillDirection? # The fill direction of the bar
---@param effectiveWidth number # The rendered width of the parent frame
---@param effectiveHeight number # The rendered height of the parent frame
---@param value number # The resource value at which to position the threshold
---@param maxResource number # The maximum resource value
---@return string anchorPoint # The anchor point on the threshold line
---@return string parentAnchor # The anchor point on the parent frame
---@return number xOffset # The x-axis offset
---@return number yOffset # The y-axis offset
---@return number effectiveSize # The effective dimension used for factor calculation
local function GetThresholdAnchorInfo(fillDirection, effectiveWidth, effectiveHeight, value, maxResource)
	if fillDirection == "rightLeft" then
		local factor = effectiveWidth / maxResource
		return "RIGHT", "RIGHT", -math.floor(value * factor), 0, effectiveWidth
	elseif fillDirection == "bottomTop" then
		local factor = effectiveHeight / maxResource
		return "BOTTOM", "BOTTOM", 0, math.floor(value * factor), effectiveHeight
	elseif fillDirection == "topBottom" then
		local factor = effectiveHeight / maxResource
		return "TOP", "TOP", 0, -math.floor(value * factor), effectiveHeight
	else -- "leftRight" or nil (default)
		local factor = effectiveWidth / maxResource
		return "LEFT", "LEFT", math.floor(value * factor), 0, effectiveWidth
	end
end

---Returns true if the given fill direction is vertical (bottomTop or topBottom).
---@param fillDirection trbFillDirection? # The fill direction
---@return boolean
local function IsVerticalFillDirection(fillDirection)
	return fillDirection == "bottomTop" or fillDirection == "topBottom"
end

-- Widget writes skip a repeat: recorded values for writes only this file makes, live reads for icon layout levels.

---@param frame TRB.Classes.ThresholdFrame
---@param width number
---@param height number
local function SetThresholdLineSize(frame, width, height)
	if frame.trbWidth ~= width or frame.trbHeight ~= height then
		frame:SetWidth(width)
		frame:SetHeight(height)
		frame.trbWidth = width
		frame.trbHeight = height
	end
end

---@param texture TRB.Classes.ThresholdFrame.LineTexture
---@param alpha number
local function SetThresholdLineAlpha(texture, alpha)
	if texture.trbAlpha ~= alpha then
		texture:SetAlpha(alpha)
		texture.trbAlpha = alpha
	end
end

---Resets an icon texture's vertex color to white unless that was its last write.
---@param texture TRB.Classes.ThresholdFrame.IconTexture
local function SetIconVertexWhite(texture)
	if texture.trbVertexWhite ~= true then
		texture:SetVertexColor(1, 1, 1, 1)
		texture.trbVertexWhite = true
	end
end

---@param texture TRB.Classes.ThresholdFrame.IconTexture
---@param desaturated boolean
local function SetIconDesaturated(texture, desaturated)
	if texture.trbDesaturated ~= desaturated then
		texture:SetDesaturated(desaturated)
		texture.trbDesaturated = desaturated
	end
end

---Shows or hides a line frame itself, recording the state so the per-tick callers skip a repeat.
---@param frame TRB.Classes.ThresholdFrame
---@param shown boolean
local function SetLineShown(frame, shown)
	if frame.trbShown ~= shown then
		if shown then
			frame:Show()
		else
			frame:Hide()
		end
		frame.trbShown = shown
	end
end

---Evaluates a curve against a custom threshold target's secret-safe percent API, or nil when it has none.
---@param targetInfo table
---@param curve table
---@return table?
local function EvaluateTargetCurve(targetInfo, curve)
	if targetInfo.key == "health" then
		return UnitHealthPercent("player", true, curve)
	elseif type(targetInfo.resourceType) == "number" then
		-- String sentinels like "CUSTOM" (Devourer Soul Fragments/Collapsing Star) have no power API.
		return UnitPowerPercent("player", targetInfo.resourceType, true, curve)
	end
	return nil
end

---@param frame Frame
---@param level integer
local function SetLevelIfChanged(frame, level)
	if frame:GetFrameLevel() ~= level then
		frame:SetFrameLevel(level)
	end
end

---Returns a threshold key's display cache, creating it on first use.
---@param key string
---@return table
local function GetThresholdCache(key)
	local thresholdCache = TRB.Data.cache.values.threshold
	local cache = thresholdCache[key]
	if cache == nil then
		cache = {}
		thresholdCache[key] = cache
	end
	return cache
end

---Points a display cache at the frame it records. It records writes to one frame, so a line rebuilt under the same key
---starts clean and gets them all again.
---@param cache table
---@param frame TRB.Classes.ThresholdFrame
local function ClaimThresholdCache(cache, frame)
	if cache.frame ~= nil then
		wipe(cache)
	end
	cache.frame = frame
end

---Starts an icon cooldown swipe unless it already shows this start and duration.
---@param icon TRB.Classes.ThresholdFrame.Icon
---@param startTime number
---@param duration number
local function SetIconCooldown(icon, startTime, duration)
	local cooldown = icon.cooldown
	if issecretvalue(startTime) or issecretvalue(duration)
		or cooldown.trbStart ~= startTime or cooldown.trbDuration ~= duration then
		cooldown:SetCooldown(startTime, duration)
		cooldown.trbStart = startTime
		cooldown.trbDuration = duration
		-- Addons that restyle cooldowns, such as CDM Dark Mode, color the icon under one as it is set.
		if icon.texture.trbDesaturated then
			icon.texture:SetDesaturated(true)
		end
	end
end

---Starts an icon cooldown swipe from a duration object, whose secret times only the widget can read.
---@param cooldown TRB.Classes.ThresholdFrame.Cooldown
---@param durationObject any
local function SetIconCooldownFromDuration(cooldown, durationObject)
	cooldown:SetCooldownFromDurationObject(durationObject)
	-- The plain record no longer matches what is drawn, so the next plain start or clear always applies.
	cooldown.trbStart = nil
	cooldown.trbDuration = nil
end

---Sets how an icon cooldown draws: the swipe, only its edge in the swipe's place, and the countdown text.
---@param cooldown TRB.Classes.ThresholdFrame.Cooldown
---@param showSwipe boolean
---@param edgeOnly boolean
---@param showText boolean
local function SetIconCooldownStyle(cooldown, showSwipe, edgeOnly, showText)
	-- The template's own look, which a shown part returns to.
	if cooldown.trbDrawSwipe == nil then
		cooldown.trbDrawSwipe = cooldown:GetDrawSwipe() == true
		cooldown.trbDrawEdge = cooldown:GetDrawEdge() == true
		cooldown.trbHideNumbers = cooldown:GetHideCountdownNumbers() == true
	end
	cooldown:SetDrawSwipe(showSwipe and not edgeOnly and cooldown.trbDrawSwipe)
	cooldown:SetDrawEdge((showSwipe and edgeOnly) or cooldown.trbDrawEdge)
	cooldown:SetHideCountdownNumbers(not showText or cooldown.trbHideNumbers)
	-- Cooldown text addons such as OmniCC skip a cooldown with this flag.
	cooldown.noCooldownCount = (not showText) or nil
end

---The icon cooldown display a line uses: its own when its icon override is on, otherwise the shared one.
---@param icons TRB.Classes.Settings.ThresholdIcons
---@param iconOverride TRB.Classes.Settings.ThresholdDictionaryIcon?
---@return boolean showSwipe
---@return boolean showText
---@return string rechargeMode
local function ResolveIconCooldownSettings(icons, iconOverride)
	local showSwipe, showText, rechargeMode = icons.showCooldown ~= false, icons.showCooldownText ~= false, icons.rechargeMode or "edge"
	if iconOverride ~= nil and iconOverride.enabled then
		if iconOverride.showCooldown ~= nil then
			showSwipe = iconOverride.showCooldown
		end
		if iconOverride.showCooldownText ~= nil then
			showText = iconOverride.showCooldownText
		end
		if iconOverride.rechargeMode ~= nil then
			rechargeMode = iconOverride.rechargeMode
		end
	end
	return showSwipe, showText, rechargeMode
end

---Resolves a per-threshold color entry to "shared", "override", or "hidden".
---@param colorEntry table?
---@return string
local function GetMode(colorEntry)
	if colorEntry == nil then return "shared" end
	if colorEntry.mode ~= nil then return colorEntry.mode end
	if colorEntry.enabled then return "override" end
	return "shared"
end

---Resolves a per-threshold color entry to "shared", "override", or "hidden", as the line drawing does.
---@param colorEntry table?
---@return string
function TRB.Functions.Threshold:GetColorMode(colorEntry)
	return GetMode(colorEntry)
end

---Like GetMode, but an out-of-range entry with show == false also resolves to "hidden", and one can be "off": out of range changes nothing.
---@param colorEntry table?
---@return string
local function GetOorMode(colorEntry)
	if colorEntry == nil then return "shared" end
	if colorEntry.mode ~= nil then return colorEntry.mode end
	if colorEntry.show == false then return "hidden" end
	if colorEntry.enabled then return "override" end
	return "shared"
end

---@param thresholdLine TRB.Classes.ThresholdFrame
---@param fillDirection trbFillDirection?
---@param effectiveWidth number
---@param effectiveHeight number
---@param lineThickness number
---@param borderSubtraction number
---@return number crossSection # The line's length across the bar
local function SetThresholdLineDimensions(thresholdLine, fillDirection, effectiveWidth, effectiveHeight, lineThickness, borderSubtraction)
	local crossSection = IsVerticalFillDirection(fillDirection) and effectiveWidth or effectiveHeight
	crossSection = math.max((crossSection or 0) - (borderSubtraction or 0), 0)

	-- A width of 0 should make the line effectively invisible. Rather than hiding the
	-- frame or zeroing its alpha (which would also hide child elements like the icon),
	-- render a fully transparent 0.001px-wide line by setting the alpha on the line
	-- texture only, leaving child frames untouched. The sub-pixel width keeps anchored
	-- child elements aligned as if the line had no meaningful footprint.
	local invisible = (lineThickness or 0) <= 0
	if invisible then
		lineThickness = 0.001
		if thresholdLine.texture ~= nil then
			SetThresholdLineAlpha(thresholdLine.texture, 0)
		end
	else
		if thresholdLine.texture ~= nil then
			SetThresholdLineAlpha(thresholdLine.texture, 1)
		end
	end

	if IsVerticalFillDirection(fillDirection) then
		SetThresholdLineSize(thresholdLine, crossSection, lineThickness)
	else
		SetThresholdLineSize(thresholdLine, lineThickness, crossSection)
	end
	return crossSection
end

---Center of a line along its bar axis, measured from the parent's left or bottom edge.
---@param fillDirection trbFillDirection?
---@param effectiveWidth number
---@param effectiveHeight number
---@param xOffset number
---@param yOffset number
---@param lineThickness number?
---@return number
local function GetLineAxisPosition(fillDirection, effectiveWidth, effectiveHeight, xOffset, yOffset, lineThickness)
	local halfThickness = (tonumber(lineThickness) or 0) / 2
	if fillDirection == "rightLeft" then
		return effectiveWidth + xOffset - halfThickness
	elseif fillDirection == "bottomTop" then
		return yOffset + halfThickness
	elseif fillDirection == "topBottom" then
		return effectiveHeight + yOffset - halfThickness
	end
	return xOffset + halfThickness
end

---Returns the icon's anchor point and the line point it attaches to. Vertical bars map Above to LEFT and Below to RIGHT.
---@param relativeTo string?
---@param fillDirection trbFillDirection?
---@return string setPoint
---@return string relativePoint
local function GetIconAnchorPoints(relativeTo, fillDirection)
	if IsVerticalFillDirection(fillDirection) then
		if relativeTo == "TOP" then
			return "RIGHT", "LEFT"
		elseif relativeTo == "CENTER" then
			return "CENTER", "CENTER"
		end
		return "LEFT", "RIGHT"
	end

	if relativeTo == "TOP" then
		return "BOTTOM", "TOP"
	elseif relativeTo == "CENTER" then
		return "CENTER", "CENTER"
	end
	return "TOP", "BOTTOM"
end

---Anchors a threshold icon from its cached geometry plus its overlap-layout shift.
---@param threshold TRB.Classes.ThresholdFrame
---@param cache table
local function AnchorThresholdIcon(threshold, cache)
	local setPoint, relativePoint = GetIconAnchorPoints(cache.iconRelativeTo, cache.iconFillDirection)
	threshold.icon:ClearAllPoints()
	threshold.icon:SetPoint(setPoint, threshold, relativePoint, cache.iconXPos + (cache.iconStaggerX or 0), cache.iconYPos + (cache.iconStaggerY or 0))
	threshold.icon:SetSize(cache.iconWidth, cache.iconHeight)
end

---Applies an icon's border backdrop, restoring the last threshold border color that SetBackdrop resets.
---@param threshold TRB.Classes.ThresholdFrame
---@param border number
local function ApplyThresholdIconBorder(threshold, border)
	if border < 1 then
		threshold.icon:SetBackdrop({
			insets = { left = 0, right = 0, top = 0, bottom = 0 }
		})
	else
		threshold.icon:SetBackdrop({
			edgeFile = "Interface\\Buttons\\WHITE8X8",
			tile = true,
			tileSize = 4,
			edgeSize = border,
			insets = { left = 0, right = 0, top = 0, bottom = 0 }
		})
	end
	threshold.icon:SetBackdropColor(0, 0, 0, 0)
	-- Falls back to black only before the first color pass.
	local bc = threshold.icon.borderColorCache
	if bc ~= nil then
		threshold.icon:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4])
	else
		threshold.icon:SetBackdropBorderColor(0, 0, 0, 1)
	end
end

local hasSecretCheck = type(issecretvalue) == "function"

---@param value any
---@return boolean
local function IsSecretValue(value)
	if value == nil or not hasSecretCheck then
		return false
	end

	return issecretvalue(value)
end

---@param value any
---@param fallback number?
---@return number
local function GetPlainNumber(value, fallback)
	if value == nil or IsSecretValue(value) or type(value) ~= "number" then
		return fallback or 0
	end

	return value
end

---@param value any
---@param fallback number?
---@return number
local function GetPositivePlainNumber(value, fallback)
	local plainFallback = GetPlainNumber(fallback, 100)
	if plainFallback <= 0 then
		plainFallback = 100
	end

	local plainValue = GetPlainNumber(value, plainFallback)
	if plainValue <= 0 then
		return plainFallback
	end

	return plainValue
end

---Returns the primary bar's current maximum resource using the SAME logic as the
---regular threshold rendering path (see the class modules' `maxPrimaryBarResourceUnnormalized`
---computation). The range is `0 - current max`, where the current max comes from the live
---game value and is only capped by the optional `maxResource.value` override when it is enabled.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param fallback number?
---@param fallbackFrame StatusBar? # Read for the fallback only when the live maximum is unknown
---@return number barMax # The shown range, capped by the override
---@return number resourceMax # The live maximum, ignoring the override
local function GetPrimaryBarMaxValue(settings, fallback, fallbackFrame)
	local maxResource = TRB.Data.character and TRB.Data.character.maxResourceUnmodified
	if maxResource == nil or maxResource <= 0 then
		if fallbackFrame ~= nil and type(fallbackFrame.GetMinMaxValues) == "function" then
			local _, frameMax = fallbackFrame:GetMinMaxValues()
			fallback = GetPositivePlainNumber(frameMax, 100)
		end
		maxResource = GetPositivePlainNumber(fallback, 100)
	end
	local resourceMax = GetPositivePlainNumber(maxResource, 100)

	if settings.maxResource ~= nil and settings.maxResource.enabled == true and GetPlainNumber(settings.maxResource.value, 0) > 0 then
		maxResource = math.min(settings.maxResource.value, maxResource)
	end

	return GetPositivePlainNumber(maxResource, 100), resourceMax
end

---Icon bounds before any overlap shift, in its line's parent space with the cross axis centered.
---@param cache table
---@return number left
---@return number right
---@return number bottom
---@return number top
local function GetIconBounds(cache)
	local width = cache.iconWidth
	local height = cache.iconHeight
	local xPos = cache.iconXPos
	local yPos = cache.iconYPos
	local halfCross = (cache.lineCross or 0) / 2
	local relativeTo = cache.iconRelativeTo
	if IsVerticalFillDirection(cache.iconFillDirection) then
		local bottom = (cache.linePos or 0) + yPos - height / 2
		local left
		if relativeTo == "TOP" then
			left = xPos - halfCross - width
		elseif relativeTo == "CENTER" then
			left = xPos - width / 2
		else
			left = xPos + halfCross
		end
		return left, left + width, bottom, bottom + height
	end

	local left = (cache.linePos or 0) + xPos - width / 2
	local bottom
	if relativeTo == "TOP" then
		bottom = yPos + halfCross
	elseif relativeTo == "CENTER" then
		bottom = yPos - height / 2
	else
		bottom = yPos - halfCross - height
	end
	return left, left + width, bottom, bottom + height
end

-- Overlap layout per line parent frame; entries live on their line frames as trbIconLayout.
local iconLayouts = {}
-- Layouts awaiting a solve, so a tick with no changes checks one count.
local dirtyIconLayouts = {}
local iconLayoutOrderScratch = {}
local iconLayoutPlacedScratch = {}

---@param layout table
local function MarkIconLayoutDirty(layout)
	if not layout.dirty then
		layout.dirty = true
		dirtyIconLayouts[#dirtyIconLayouts + 1] = layout
	end
end

---@param parentFrame Frame
---@return table
local function NewIconLayout(parentFrame)
	local layout = { entries = {}, dirty = false }
	iconLayouts[parentFrame] = layout
	return layout
end

---Records whether a line's icon takes part in its parent's overlap layout, dirtying the layout on any change it reads.
---@param threshold TRB.Classes.ThresholdFrame
---@param parentFrame Frame # The frame the line is parented to
---@param key string
---@param drawn boolean
---@param iconSettings TRB.Classes.Settings.ThresholdDictionaryIcon? # The line's per-threshold icon settings
---@param cache table? # The key's display cache, when the caller already has it
local function TrackIconLayout(threshold, parentFrame, key, drawn, iconSettings, cache)
	if threshold.icon == nil then
		return
	end

	local layout = iconLayouts[parentFrame] or NewIconLayout(parentFrame)

	local entry = threshold.trbIconLayout
	if entry == nil then
		entry = { frame = threshold }
		threshold.trbIconLayout = entry
	end

	-- Custom lines re-parent when their target changes.
	if entry.layout ~= layout then
		local previous = entry.layout
		if previous ~= nil then
			local entries = previous.entries
			for i = #entries, 1, -1 do
				if entries[i] == entry then
					table.remove(entries, i)
				end
			end
			MarkIconLayoutDirty(previous)
		end
		layout.entries[#layout.entries + 1] = entry
		entry.layout = layout
		MarkIconLayoutDirty(layout)
	end

	if entry.key ~= key then
		entry.key = key
		MarkIconLayoutDirty(layout)
	end
	-- Edits to these settings redraw, which dirties every layout.
	entry.icon = iconSettings

	cache = cache or GetThresholdCache(key)
	-- The key's live line owns it; a line discarded by ClearThresholds keeps its entry until the next solve prunes it.
	if cache.layoutEntry ~= entry then
		cache.layoutEntry = entry
		MarkIconLayoutDirty(layout)
	end
	drawn = drawn and cache.iconWanted == true and cache.linePos ~= nil and not cache.curveMayHide
	if cache.layoutDrawn ~= drawn then
		cache.layoutDrawn = drawn
		MarkIconLayoutDirty(layout)
	end

	if cache.layoutChanged then
		cache.layoutChanged = nil
		if drawn then
			MarkIconLayoutDirty(layout)
		end
	end
end

---Marks a hidden line's icon as out of the layout.
---@param threshold TRB.Classes.ThresholdFrame
---@param cache table?
local function UntrackIconLayout(threshold, cache)
	local entry = threshold.trbIconLayout
	if entry ~= nil and entry.layout ~= nil and cache ~= nil and cache.layoutDrawn then
		cache.layoutDrawn = false
		MarkIconLayoutDirty(entry.layout)
	end
end

local iconPriorityTiers = {
	high = 1,
	normal = 2,
	low = 3
}

---@param iconSettings TRB.Classes.Settings.ThresholdDictionaryIcon?
---@return integer
local function GetIconPriorityTier(iconSettings)
	return iconSettings ~= nil and iconPriorityTiers[iconSettings.priority] or iconPriorityTiers.normal
end

---Stretches a line's texture past its end to meet its icon, so the line's color reaches the icon too.
---@param threshold TRB.Classes.ThresholdFrame
---@param cache table
local function UpdateLineExtension(threshold, cache)
	local texture = threshold.texture
	if texture == nil then
		return
	end

	-- Extension past the line's low end (below, or left on vertical bars) and its high end.
	local low = 0
	local high = 0
	local isVertical = IsVerticalFillDirection(cache.iconFillDirection)
	if cache.extendLine and cache.iconShown == true and cache.iconWidth ~= nil then
		local left, right, bottom, top = GetIconBounds(cache)
		local nearLow, nearHigh
		if isVertical then
			local shift = cache.iconStaggerX or 0
			nearLow, nearHigh = left + shift, right + shift
		else
			local shift = cache.iconStaggerY or 0
			nearLow, nearHigh = bottom + shift, top + shift
		end
		local halfCross = (cache.lineCross or 0) / 2
		if nearHigh < -halfCross then
			low = -halfCross - nearHigh
		elseif nearLow > halfCross then
			high = nearLow - halfCross
		end
	end

	if texture.trbExtendLow ~= low or texture.trbExtendHigh ~= high or texture.trbExtendVertical ~= isVertical then
		texture:ClearAllPoints()
		if isVertical then
			texture:SetPoint("TOPLEFT", threshold, "TOPLEFT", -low, 0)
			texture:SetPoint("BOTTOMRIGHT", threshold, "BOTTOMRIGHT", high, 0)
		else
			texture:SetPoint("TOPLEFT", threshold, "TOPLEFT", 0, high)
			texture:SetPoint("BOTTOMRIGHT", threshold, "BOTTOMRIGHT", 0, -low)
		end
		texture.trbExtendLow = low
		texture.trbExtendHigh = high
		texture.trbExtendVertical = isVertical
	end
end

---Writes an icon's layout result, re-anchoring or toggling it only when the result changed.
---@param entry table
---@param shiftX number
---@param shiftY number
---@param hidden boolean
local function ApplyIconLayoutResult(entry, shiftX, shiftY, hidden)
	local cache = entry.cache
	local threshold = entry.frame
	local changed = false
	if (cache.iconStaggerX or 0) ~= shiftX or (cache.iconStaggerY or 0) ~= shiftY then
		cache.iconStaggerX = shiftX
		cache.iconStaggerY = shiftY
		changed = true
		if cache.iconWidth ~= nil then
			AnchorThresholdIcon(threshold, cache)
			if cache.iconBorder ~= nil then
				ApplyThresholdIconBorder(threshold, cache.iconBorder)
			end
		end
	end

	if (cache.iconLayoutHidden == true) ~= hidden then
		cache.iconLayoutHidden = hidden
		changed = true
		if cache.iconWanted then
			if hidden then
				threshold.icon:Hide()
			else
				threshold.icon:Show()
			end
			cache.iconShown = not hidden
		end
	end

	if changed then
		UpdateLineExtension(threshold, cache)
	end
end

---Raises a laid-out icon above every line at its rank's level, or hands its level back to the state-bucket writers.
---@param entry table
---@param level integer?
local function ApplyIconLayoutLevel(entry, level)
	local cache = entry.cache
	if cache.iconLayoutLevel == level then
		return
	end

	cache.iconLayoutLevel = level
	-- A color curve on this line re-asserts its levels next pass.
	entry.frame.trbCurveLevel = nil
	if level == nil then
		-- AdjustThresholdDisplay rewrites the bucket levels on its next pass.
		cache.frameLevel = nil
	else
		local icon = entry.frame.icon
		SetLevelIfChanged(icon, level)
		SetLevelIfChanged(icon.cooldown, level + 1)
	end
end

---Takes a line's icon out of its overlap layout when the line's own settings turn the layout off, undoing its shift, hide, and level.
---@param threshold TRB.Classes.ThresholdFrame
local function ReleaseIconLayout(threshold)
	local entry = threshold.trbIconLayout
	if entry == nil or entry.layout == nil then
		return
	end
	local layout = entry.layout

	local entries = layout.entries
	for i = #entries, 1, -1 do
		if entries[i] == entry then
			table.remove(entries, i)
		end
	end
	entry.layout = nil
	MarkIconLayoutDirty(layout)

	local cache = GetThresholdCache(entry.key)
	if cache.layoutEntry == entry then
		cache.layoutEntry = nil
		cache.layoutDrawn = nil
		entry.cache = cache
		ApplyIconLayoutResult(entry, 0, 0, false)
		ApplyIconLayoutLevel(entry, nil)
	end
end

---Places one parent's icons in rank order, each on the nearest row away from the bar that clears every icon placed before it.
---An icon claims the row nearest the bar by usable state first, then icon priority, then lower cost.
---@param layout table
---@param iconSettings TRB.Classes.Settings.ThresholdIcons
local function SolveIconLayout(layout, iconSettings)
	layout.dirty = false
	local maxRows = iconSettings.overlapMode == ICON_OVERLAP_MODES.TOP_ONLY and 1 or math.max(tonumber(iconSettings.overlapMaxRows) or 1, 1)
	local spacing = tonumber(iconSettings.overlapSpacing) or 0
	-- Icons may overlap by this share of their size, so collisions test inset bounds and rows pack tighter.
	local allowance = math.min(math.max((tonumber(iconSettings.overlapAllowance) or 0) / 100, 0), 0.9)
	-- Stacked rows sit exactly `spacing` apart, so the test needs slack against rounding in fractional bounds.
	local padding = spacing - 0.01
	local order = iconLayoutOrderScratch
	local placed = iconLayoutPlacedScratch
	local count = 0
	local normalTier = iconPriorityTiers.normal

	local entries = layout.entries
	for i = #entries, 1, -1 do
		local entry = entries[i]
		if GetThresholdCache(entry.key).layoutEntry ~= entry then
			table.remove(entries, i)
			entry.layout = nil
		end
	end

	for _, entry in ipairs(entries) do
		local cache = GetThresholdCache(entry.key)
		entry.cache = cache
		entry.placed = false
		local icon = entry.icon
		local excluded = icon ~= nil and icon.excludeFromLayout == true
		if cache.layoutDrawn and cache.iconWidth ~= nil and not excluded then
			local left, right, bottom, top = GetIconBounds(cache)
			local insetX = math.floor(cache.iconWidth * allowance / 2 + 0.5)
			local insetY = math.floor(cache.iconHeight * allowance / 2 + 0.5)
			entry.insetX = insetX
			entry.insetY = insetY
			entry.left = left + insetX
			entry.right = right - insetX
			entry.bottom = bottom + insetY
			entry.top = top - insetY
			local level = cache.stateLevel or 0
			local tier = icon ~= nil and iconPriorityTiers[icon.priority] or normalTier
			local value = cache.value or 0
			local key = entry.key
			entry.rankLevel = level
			entry.rankTier = tier
			entry.rankValue = value
			local position = count + 1
			while position > 1 do
				local other = order[position - 1]
				local above
				if level ~= other.rankLevel then
					above = level > other.rankLevel
				elseif tier ~= other.rankTier then
					above = tier < other.rankTier
				elseif value ~= other.rankValue then
					above = value < other.rankValue
				else
					above = key < other.key
				end
				if not above then
					break
				end
				order[position] = other
				position = position - 1
			end
			order[position] = entry
			count = count + 1
		else
			ApplyIconLayoutResult(entry, 0, 0, false)
			ApplyIconLayoutLevel(entry, nil)
		end
	end

	local placedCount = 0
	for i = 1, count do
		local entry = order[i]
		local cache = entry.cache
		local isVertical = IsVerticalFillDirection(cache.iconFillDirection)
		local pitch = (isVertical and cache.iconWidth - 2 * entry.insetX or cache.iconHeight - 2 * entry.insetY) + spacing
		-- Rows grow away from the bar: Above moves up (left on vertical bars), Below and Middle move down (right).
		local direction
		if cache.iconRelativeTo == "TOP" then
			direction = isVertical and -1 or 1
		else
			direction = isVertical and 1 or -1
		end

		local entryLeft, entryRight, entryBottom, entryTop = entry.left, entry.right, entry.bottom, entry.top
		-- The last row tried, which is the row it lands on when placed.
		local shiftX, shiftY = 0, 0
		local left, paddedRight, bottom, paddedTop = 0, 0, 0, 0
		for row = 0, maxRows - 1 do
			local shift = row * pitch * direction
			shiftX = isVertical and shift or 0
			shiftY = isVertical and 0 or shift
			left = entryLeft + shiftX
			paddedRight = entryRight + shiftX + padding
			bottom = entryBottom + shiftY
			paddedTop = entryTop + shiftY + padding
			local collides = false
			for j = 1, placedCount do
				local other = placed[j]
				if left < other.paddedRight and other.shiftedLeft < paddedRight
					and bottom < other.paddedTop and other.shiftedBottom < paddedTop then
					collides = true
					break
				end
			end
			if not collides then
				entry.placed = true
				break
			end
		end
		entry.shiftX = shiftX
		entry.shiftY = shiftY

		if not entry.placed and entry.icon ~= nil and entry.icon.neverHide == true then
			-- Overlaps on the last row instead of hiding.
			entry.placed = true
		end

		if entry.placed then
			entry.shiftedLeft = left
			entry.paddedRight = paddedRight
			entry.shiftedBottom = bottom
			entry.paddedTop = paddedTop
			placedCount = placedCount + 1
			placed[placedCount] = entry
			ApplyIconLayoutResult(entry, shiftX, shiftY, false)
		else
			ApplyIconLayoutResult(entry, 0, 0, true)
		end
		ApplyIconLayoutLevel(entry, TRB.Data.constants.frameLevels.thresholdIconLayout - (i - 1) * 2)
	end

	for i = 1, count do
		order[i] = nil
	end
	for i = 1, placedCount do
		placed[i] = nil
	end
end

---Solves every overlap layout whose icons changed since the last solve.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
local function FlushIconLayouts(settings)
	local dirtyCount = #dirtyIconLayouts
	if dirtyCount == 0 then
		return
	end

	local iconSettings = settings.thresholds.icons
	for i = dirtyCount, 1, -1 do
		local layout = dirtyIconLayouts[i]
		-- A Druid form draws spell lines with its form spec's settings and custom lines with the active spec's.
		SolveIconLayout(layout, layout.iconSettings or iconSettings)
		dirtyIconLayouts[i] = nil
	end
end

---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@return boolean
local function IsIconLayoutActive(settings)
	local mode = settings.thresholds.icons.overlapMode
	return mode == ICON_OVERLAP_MODES.STAGGER or mode == ICON_OVERLAP_MODES.TOP_ONLY
end

-- Spell lines' draw-order offsets within a state bucket, by spec cache settings table, then setting key.
local thresholdIconPairOffsets = {}
-- Custom lines sit at 0 like before priorities existed. They never have a cooldown, so High climbs the 100-level
-- no-cooldown drop to clear the state's cooldown lines; Low stays at half the drop, clear of the next state's High lines.
local customThresholdPairOffsets = {
	-103,
	0,
	48
}

---Rebuilds each spell line's draw-order offset: Normal keeps its list position, High draws above every Normal line, and Low below.
function TRB.Functions.Threshold:RefreshThresholdIconPriorities()
	wipe(thresholdIconPairOffsets)
	local thresholdOffsetNoCooldown = TRB.Data.constants.frameLevels.thresholdOffsetNoCooldown
	local spells = TRB.Data.cache.thresholdSpells
	for _, specCache in pairs(TRB.Data.specCache) do
		local settings = specCache.settings
		-- An unfilled spec cache has no thresholds yet.
		local dictionary = settings ~= nil and settings.thresholds ~= nil and settings.thresholds.thresholdDictionary or nil
		if dictionary ~= nil then
			-- Keyed by bar target, as UpdateSpellThresholds indexes lines per bar.
			local lineCounts = {}
			local highCounts = {}
			for _, spell in ipairs(spells) do
				local target = spell.barTarget
				lineCounts[target] = (lineCounts[target] or 0) + 1
				local dictEntry = dictionary[spell.settingKey]
				if GetIconPriorityTier(dictEntry and dictEntry.icon) == iconPriorityTiers.high then
					highCounts[target] = (highCounts[target] or 0) + 1
				end
			end

			local offsets = {}
			local indexes = {}
			local highSeen = {}
			local lowSeen = {}
			for _, spell in ipairs(spells) do
				local target = spell.barTarget
				local index = (indexes[target] or 0) + 1
				indexes[target] = index
				local dictEntry = dictionary[spell.settingKey]
				local tier = GetIconPriorityTier(dictEntry and dictEntry.icon)
				if tier == iconPriorityTiers.high then
					highSeen[target] = (highSeen[target] or 0) + 1
					-- Cancels the no-cooldown drop so High outranks every Normal line of its state.
					offsets[spell.settingKey] = (highSeen[target] - 1 - highCounts[target]) * 3 - (spell.hasCooldown and 0 or thresholdOffsetNoCooldown)
				elseif tier == iconPriorityTiers.low then
					lowSeen[target] = (lowSeen[target] or 0) + 1
					-- Applies the drop to cooldown lines too, so Low sits under every Normal line of its state.
					offsets[spell.settingKey] = (lineCounts[target] + lowSeen[target] - 1) * 3 + (spell.hasCooldown and thresholdOffsetNoCooldown or 0)
				else
					offsets[spell.settingKey] = (index - 1) * 3
				end
			end
			thresholdIconPairOffsets[settings] = offsets
		end
	end
end


---Configures a threshold icon's anchor point, position, and size based on the spec's threshold icon settings.
---For vertical bars, "Above" (TOP) remaps to LEFT, "Below" (BOTTOM) remaps to RIGHT.
---@param settings table # The spec settings containing thresholds.icons configuration
---@param thresholdLine TRB.Classes.ThresholdFrame # The threshold frame whose .icon child will be repositioned and resized
---@param fillDirection trbFillDirection? # The fill direction of the parent bar (nil defaults to horizontal)
local function SetThresholdIconSizeAndPosition(settings, thresholdLine, fillDirection)
	if thresholdLine.icon ~= nil then
		local setPoint, setPointRelativeTo = GetIconAnchorPoints(settings.thresholds.icons.relativeTo, fillDirection)

		thresholdLine.icon:ClearAllPoints()
		thresholdLine.icon:SetPoint(setPoint, thresholdLine, setPointRelativeTo, settings.thresholds.icons.xPos, settings.thresholds.icons.yPos)
		thresholdLine.icon:SetSize(settings.thresholds.icons.width, settings.thresholds.icons.height)
	end
end

---Repositions a primary resource bar threshold line at the correct pixel offset for the given resource value, using cached values to avoid redundant updates.
---Supports both horizontal and vertical bar orientations via settings.bar.fillDirection.
---@param settings table # The spec settings containing bar and threshold configuration
---@param key string # Cache key identifying this threshold for deduplication
---@param thresholdLine TRB.Classes.ThresholdFrame # The threshold frame to reposition
---@param showThreshold boolean # Whether the threshold should be visible; returns early if false
---@param parentFrame Frame # The parent bar frame used for width calculation and anchoring
---@param value number # The resource value at which to position the threshold
---@param maxResource number? # The maximum resource value (defaults to character's maxResource or 100)
---@param growRight boolean? # Whether the bar grows left-to-right (default true); ignored when fillDirection is present
---@param barSettings table? # Dimension block of the bar hosting the line (a custom bar's `bars.<key>`); defaults to `settings.bar`
---@param parentWidth number? # The parent node's size as SetDimensions last set it, saving the frame reads
---@param parentHeight number?
---@param cache table? # The key's display cache, when the caller already has it
function TRB.Functions.Threshold:RepositionThreshold(settings, key, thresholdLine, showThreshold, parentFrame, value, maxResource, growRight, barSettings, parentWidth, parentHeight, cache)
	if not showThreshold or settings == nil or thresholdLine == nil then
		return
	end
	local bar = barSettings or settings.bar
	if bar == nil then
		return
	end

	if growRight == nil then
		growRight = true
	end

	if maxResource == nil or maxResource == 0 then
		maxResource = TRB.Data.character.maxResource
		if maxResource == 0 then
			maxResource = 100
		end
	end

	local fillDirection = bar.fillDirection
	if fillDirection == nil then
		fillDirection = growRight and "leftRight" or "rightLeft"
	end

	cache = cache or GetThresholdCache(key)

	-- Derive effective dimensions from the parent frame's actual rendered size.
	local effectiveWidth = parentWidth or parentFrame:GetWidth()
	local effectiveHeight = parentHeight or parentFrame:GetHeight()
	local lineThickness = cache.lineThickness or settings.thresholds.properties.width
	local overlapBorder = cache.overlapBorder
	if overlapBorder == nil then
		overlapBorder = settings.thresholds.properties.overlapBorder
	end
	local borderSubtraction = 0
	if not overlapBorder then
		borderSubtraction = bar.border * 2
	end
	local crossSection = SetThresholdLineDimensions(thresholdLine, fillDirection, effectiveWidth, effectiveHeight, lineThickness, borderSubtraction)
	if cache.lineCross ~= crossSection then
		cache.lineCross = crossSection
		cache.layoutChanged = true
		UpdateLineExtension(thresholdLine, cache)
	end

	-- Use the appropriate axis for the cache key
	local effectiveSize = IsVerticalFillDirection(fillDirection) and effectiveHeight or effectiveWidth

	if cache.value ~= value or cache.maxResource ~= maxResource or cache.effectiveSize ~= effectiveSize or cache.fillDirection ~= fillDirection then
		local anchorPoint, parentAnchor, xOffset, yOffset = GetThresholdAnchorInfo(fillDirection, effectiveWidth, effectiveHeight, value, maxResource)

		thresholdLine:ClearAllPoints()
		thresholdLine:SetPoint(anchorPoint, parentFrame, parentAnchor, xOffset, yOffset)
		cache.value = value
		cache.maxResource = maxResource
		cache.effectiveSize = effectiveSize
		cache.fillDirection = fillDirection
		cache.linePos = GetLineAxisPosition(fillDirection, effectiveWidth, effectiveHeight, xOffset, yOffset, lineThickness)
		cache.layoutChanged = true
	end

	if cache.icon ~= thresholdLine.icon then
		SetThresholdIconSizeAndPosition(settings, thresholdLine, fillDirection)
		cache.icon = thresholdLine.icon
	end
end

---Sets the icon for a threshold
---@param spell TRB.Classes.SpellThreshold
---@param key string
---@param threshold TRB.Classes.ThresholdFrame
---@param settings table
---@param thresholdOverrides table? Per-threshold overrides from thresholdDictionary (optional)
---@param barSettings table? # Dimension block of the bar hosting the line; defaults to `settings.bar`
---@param fillDirection trbFillDirection? # The host bar's resolved direction, for lines with no dimension block of their own
---@param cache table? # The key's display cache, when the caller already has it
function TRB.Functions.Threshold:SetThresholdIcon(spell, key, threshold, settings, thresholdOverrides, barSettings, fillDirection, cache)
	if threshold == nil or threshold.icon == nil then
		return
	end
	fillDirection = fillDirection or (barSettings or settings.bar).fillDirection

	cache = cache or GetThresholdCache(key)

	if cache.texture ~= spell.texture then
		threshold.icon.texture:SetTexture(spell.texture)
		threshold.icon.texture.trbVertexWhite = nil
		cache.texture = spell.texture
	end

	-- Determine icon visibility: per-threshold override > global setting
	local iconOverrides = thresholdOverrides and thresholdOverrides.icon
	local showIcon = settings.thresholds.icons.enabled
	if iconOverrides and iconOverrides.enabled then
		showIcon = iconOverrides.show ~= false
	end

	-- The per-threshold "show" flag hides the icon on its own, even when the icon override
	-- section isn't enabled. Both the "Show ability icon?" checkbox and the "No Icon" icon
	-- type write to this flag, so either one (OR) suppresses the icon. Toggling it back on
	-- falls through to the normal show path below, which redraws the icon and border as usual.
	if iconOverrides and iconOverrides.show == false then
		showIcon = false
	end

	-- No texture means no icon to show: covers both "none" source type and item/spell/icon
	-- source types where the ID is 0 (unset) or invalid. Without this, an empty icon frame
	-- would be displayed even though there is nothing to render.
	if spell.texture == nil then
		showIcon = false
	end

	cache.iconWanted = showIcon
	-- The line extension reads the icon's visibility and geometry, so it refreshes only when either changes.
	local extendLine = settings.thresholds.icons.extendLineToIcon == true
	local extensionChanged = false
	if cache.extendLine ~= extendLine then
		cache.extendLine = extendLine
		extensionChanged = true
	end

	if showIcon then
		-- The overlap layout can hide a wanted icon; it still resolves geometry so the layout can place it.
		local visible = cache.iconLayoutHidden ~= true
		if cache.iconShown ~= visible then
			if visible then
				threshold.icon:Show()
			else
				threshold.icon:Hide()
			end
			cache.iconShown = visible
			extensionChanged = true
		end

		-- Determine effective icon size/position: per-threshold override > global
		local activeIconOverrides
		if iconOverrides ~= nil and iconOverrides.enabled and iconOverrides.show ~= false then
			activeIconOverrides = iconOverrides
		end
		local width, height, xPos, yPos
		if activeIconOverrides ~= nil then
			width = activeIconOverrides.width ~= nil and activeIconOverrides.width or settings.thresholds.icons.width
			height = activeIconOverrides.height ~= nil and activeIconOverrides.height or settings.thresholds.icons.height
			xPos = activeIconOverrides.xPos ~= nil and activeIconOverrides.xPos or settings.thresholds.icons.xPos
			yPos = activeIconOverrides.yPos ~= nil and activeIconOverrides.yPos or settings.thresholds.icons.yPos
		else
			width = settings.thresholds.icons.width
			height = settings.thresholds.icons.height
			xPos = settings.thresholds.icons.xPos
			yPos = settings.thresholds.icons.yPos
		end

		-- Determine effective relativeTo: per-threshold override > global
		local effectiveRelativeTo = settings.thresholds.icons.relativeTo
		if activeIconOverrides ~= nil and activeIconOverrides.relativeTo ~= nil then
			effectiveRelativeTo = activeIconOverrides.relativeTo
		end

		if cache.iconWidth ~= width or cache.iconHeight ~= height or cache.iconXPos ~= xPos or cache.iconYPos ~= yPos or cache.iconRelativeTo ~= effectiveRelativeTo or cache.iconFillDirection ~= fillDirection then
			cache.iconWidth = width
			cache.iconHeight = height
			cache.iconXPos = xPos
			cache.iconYPos = yPos
			cache.iconRelativeTo = effectiveRelativeTo
			cache.iconFillDirection = fillDirection
			AnchorThresholdIcon(threshold, cache)
			-- ClearAllPoints/SetSize invalidate BackdropTemplate rendering; force the
			-- border block below to re-call SetBackdrop on this same pass.
			cache.iconBorder = nil
			cache.layoutChanged = true
			extensionChanged = true
		end

		-- Determine effective icon border: per-threshold override > global. The override is
		-- stored as a string (slider/edit-box value), so coerce to a number before any numeric
		-- comparison below; fall back to 0 if it isn't parseable.
		local effectiveBorder = settings.thresholds.icons.border
		if activeIconOverrides ~= nil and activeIconOverrides.border ~= nil then
			effectiveBorder = tonumber(activeIconOverrides.border) or 0
		end

		if cache.iconBorder ~= effectiveBorder then
			ApplyThresholdIconBorder(threshold, effectiveBorder)
			cache.iconBorder = effectiveBorder
		end

		-- Mark that this icon has been fully configured, so RepositionThreshold doesn't reset it
		cache.icon = threshold.icon
	else
		if cache.iconShown ~= false then
			threshold.icon:Hide()
			cache.iconShown = false
			extensionChanged = true
		end
		-- Still mark the icon reference so RepositionThreshold doesn't reconfigure a hidden icon
		cache.icon = threshold.icon
	end

	if extensionChanged then
		UpdateLineExtension(threshold, cache)
	end
end

---Restores a line's alpha once no cooldown gate holds it.
---@param threshold TRB.Classes.ThresholdFrame
local function ClearCooldownGateAlpha(threshold)
	if threshold.trbGateCurve ~= nil then
		threshold.trbGateCurve = nil
		threshold:SetAlpha(1)
	end
end

---Resets a primary bar threshold line to its default size, texture, frame level, and icon configuration, hiding it until repositioned.
---@param threshold TRB.Classes.ThresholdFrame # The threshold frame to reset
---@param settings table # The spec settings containing bar dimensions, threshold properties, icon configuration, and color defaults
---@param hasIcon boolean? # Whether this threshold should have an icon sub-frame created and configured
---@param barSettings table? # Dimension block of the bar hosting the line (a custom bar's `bars.<key>`); defaults to `settings.bar`
function TRB.Functions.Threshold:ResetThresholdLine(threshold, settings, hasIcon, barSettings)
	hasIcon = hasIcon or false
	local bar = barSettings or settings.bar
	--[[
		Threshold frame levels (Init.lua frameLevels). X starts at the line's state: special 2600, over 2200,
		under 2000, unusable 1800, or out of range 1200. Subtract 100 (thresholdOffsetNoCooldown) for a spell
		without a cooldown, then the line's pairOffset, 3 per line ahead of it on the bar. RefreshThresholdIconPriorities
		lifts High lines above every Normal line of their state, cooldown or not, and drops Low lines below them;
		custom thresholds use -103, 0, or 48.
		Line = X-2, icon = X-1, cooldown = X.
		Example: the 4th line, under cost, with a cooldown: X = 2000 - 9 = 1991, so line 1989, icon 1990, cooldown 1991.
		A new line starts at thresholdBase: line 998, icon 999, cooldown 1000.
		While an overlap layout is active, its icons sit at thresholdIconLayout (3000) minus 2 per rank, cooldown +1, above every line.
	]]
	local borderSubtraction = 0

	if not settings.thresholds.properties.overlapBorder then
		borderSubtraction = bar.border * 2
	end

	-- For vertical bars, the threshold is a horizontal stripe (swap width/height)
	SetThresholdLineDimensions(threshold, bar.fillDirection, bar.width, bar.height, settings.thresholds.properties.width, borderSubtraction)
	threshold.texture = threshold.texture or threshold:CreateTexture(nil, "OVERLAY")
	threshold.texture:SetAllPoints(threshold)
	threshold.texture.trbExtendLow = nil
	threshold:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase-TRB.Data.constants.frameLevels.thresholdOffsetLine)
	threshold:Hide()
	threshold.trbShown = false
	threshold.trbCurveLevel = nil
	ClearCooldownGateAlpha(threshold)
	threshold.hasIcon = hasIcon

	if hasIcon == true then
		threshold.icon = threshold.icon or CreateFrame("Frame", nil, threshold, "BackdropTemplate")
		threshold.icon:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase-TRB.Data.constants.frameLevels.thresholdOffsetIcon)
		threshold.icon:SetFrameStrata(TRB.Data.settings.core.strata.level)
		threshold.icon.texture = threshold.icon.texture or threshold.icon:CreateTexture(nil, "BACKGROUND")
		threshold.icon.texture:SetAllPoints(threshold.icon)
		threshold.icon.cooldown = threshold.icon.cooldown or CreateFrame("Cooldown", nil, threshold.icon, "CooldownFrameTemplate")
		threshold.icon.cooldown:SetAllPoints(threshold.icon)
		threshold.icon.cooldown:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase-TRB.Data.constants.frameLevels.thresholdOffsetCooldown)
		threshold.icon.cooldown:SetFrameStrata(TRB.Data.settings.core.strata.level)

		if settings.thresholds.icons.enabled then
			threshold.icon:Show()
			SetThresholdIconSizeAndPosition(settings, threshold, bar.fillDirection)
		else
			threshold.icon:Hide()
		end

		-- Apply backdrop AFTER ClearAllPoints/SetSize: BackdropTemplate rendering is
		-- invalidated by those layout operations, so SetBackdrop must come last.
		if settings.thresholds.icons.border < 1 then
			threshold.icon:SetBackdrop({
				insets = { left = 0, right = 0, top = 0, bottom = 0 }
			})
		else
			threshold.icon:SetBackdrop({
				edgeFile = "Interface\\Buttons\\WHITE8X8",
				tile = true,
				tileSize = 4,
				edgeSize = settings.thresholds.icons.border,
				insets = { left = 0, right = 0, top = 0, bottom = 0 }
			})
		end
		threshold.icon:SetBackdropColor(0, 0, 0, 0)
		threshold.icon:SetBackdropBorderColor(0, 0, 0, 1)
		-- The border was just blacked out, so the color below must repaint even if it matches the last one.
		threshold.trbColorIcon = nil
	end
	TRB.Functions.Color:SetThresholdColor(threshold, settings.colors.threshold.over.color, true)
end



---Resets a combo point (secondary resource) bar threshold line to its default size, texture, frame level, and icon configuration.
---@param threshold TRB.Classes.ThresholdFrame # The threshold frame to reset
---@param settings table # The spec settings containing comboPoints dimensions, threshold properties, icon configuration, and color defaults
---@param hasIcon? boolean # Whether this threshold should have an icon sub-frame created and configured
function TRB.Functions.Threshold:ResetThresholdLineComboPoint(threshold, settings, hasIcon)
	if settings.comboPoints == nil then
		return
	end
	hasIcon = hasIcon or false
	-- Frame levels follow the table in ResetThresholdLine.
	
	-- For vertical growth, the threshold is a horizontal stripe (swap width/height)
	local isVertical = IsVerticalFillDirection(settings.comboPoints.fillDirection)
	if isVertical then
		SetThresholdLineSize(threshold, settings.comboPoints.width, settings.thresholds.properties.width)
	else
		SetThresholdLineSize(threshold, settings.thresholds.properties.width, settings.comboPoints.height)
	end
	threshold.texture = threshold.texture or threshold:CreateTexture(nil, "OVERLAY")
	threshold.texture:SetAllPoints(threshold)
	threshold.texture.trbExtendLow = nil
	threshold:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase-TRB.Data.constants.frameLevels.thresholdOffsetLine)
	threshold:Show()
	threshold.trbShown = true
	ClearCooldownGateAlpha(threshold)
	threshold.hasIcon = hasIcon

	if hasIcon == true then
		threshold.icon = threshold.icon or CreateFrame("Frame", nil, threshold, "BackdropTemplate")
		threshold.icon:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase-TRB.Data.constants.frameLevels.thresholdOffsetIcon)
		threshold.icon:SetFrameStrata(TRB.Data.settings.core.strata.level)
		threshold.icon.texture = threshold.icon.texture or threshold.icon:CreateTexture(nil, "BACKGROUND")
		threshold.icon.texture:SetAllPoints(threshold.icon)
		threshold.icon.cooldown = threshold.icon.cooldown or CreateFrame("Cooldown", nil, threshold.icon, "CooldownFrameTemplate")
		threshold.icon.cooldown:SetAllPoints(threshold.icon)
		threshold.icon.cooldown:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase-TRB.Data.constants.frameLevels.thresholdOffsetCooldown)
		threshold.icon.cooldown:SetFrameStrata(TRB.Data.settings.core.strata.level)

		if settings.thresholds.icons.enabled then
			threshold.icon:Show()
			SetThresholdIconSizeAndPosition(settings, threshold, settings.comboPoints.fillDirection)
		else
			threshold.icon:Hide()
		end

		-- Apply backdrop AFTER ClearAllPoints/SetSize: BackdropTemplate rendering is
		-- invalidated by those layout operations, so SetBackdrop must come last.
		if settings.thresholds.icons.border < 1 then
			threshold.icon:SetBackdrop({
				insets = { left = 0, right = 0, top = 0, bottom = 0 }
			})
		else
			threshold.icon:SetBackdrop({
				edgeFile = "Interface\\Buttons\\WHITE8X8",
				tile = true,
				tileSize = 4,
				edgeSize = settings.thresholds.icons.border,
				insets = { left = 0, right = 0, top = 0, bottom = 0 }
			})
		end
		threshold.icon:SetBackdropColor(0, 0, 0, 0)
		threshold.icon:SetBackdropBorderColor(0, 0, 0, 1)
		-- The border was just blacked out, so the color below must repaint even if it matches the last one.
		threshold.trbColorIcon = nil
	end

	TRB.Functions.Color:SetThresholdColor(threshold, settings.colors.comboPoints.border.color, true)
end

---Resets a threshold line for custom bar groups (stagger, defensives, etc.)
---@param threshold TRB.Classes.ThresholdFrame # The threshold frame to reset
---@param width number # The width of the threshold line
---@param height number # The height of the threshold line
---@param borderColor string # The RGBA hex color string for the threshold
---@param lineThickness? number # The configured threshold line thickness
function TRB.Functions.Threshold:ResetThresholdLineCustomBar(threshold, width, height, borderColor, lineThickness)
	SetThresholdLineSize(threshold, width, height)
	threshold.lineThickness = lineThickness or math.min(width or 1, height or 1)
	threshold.texture = threshold.texture or threshold:CreateTexture(nil, "OVERLAY")
	threshold.texture:SetAllPoints(threshold)
	threshold.texture.trbExtendLow = nil
	threshold:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase-TRB.Data.constants.frameLevels.thresholdOffsetLine)
	threshold:Show()
	threshold.trbShown = true
	threshold.hasIcon = false

	TRB.Functions.Color:SetThresholdColor(threshold, borderColor, true)
end

---Repositions a combo point (secondary resource) bar threshold line at the correct pixel offset, showing or hiding it based on the showThreshold flag.
---Supports both horizontal and vertical bar orientations via settings.comboPoints.fillDirection.
---@param settings table # The spec settings containing comboPoints configuration
---@param key string # Cache key identifying this threshold for deduplication
---@param thresholdLine TRB.Classes.ThresholdFrame # The threshold frame to reposition
---@param showThreshold boolean # Whether the threshold should be visible; hides and returns early if false
---@param parentFrame Frame # The parent combo point frame used for anchoring
---@param value number # The resource value at which to position the threshold
---@param maxResource number? # The maximum resource value (defaults to character's maxResource or 100)
---@param growRight boolean? # Whether the bar grows left-to-right (default true); ignored when fillDirection is present
function TRB.Functions.Threshold:RepositionThresholdComboPoint(settings, key, thresholdLine, showThreshold, parentFrame, value, maxResource, growRight)
	if not showThreshold or settings == nil or settings.comboPoints == nil or thresholdLine == nil then
		-- Hide the threshold line if showThreshold is false
		if thresholdLine and not showThreshold then
			thresholdLine:Hide()
			thresholdLine.trbShown = false
		end
		return
	end

	-- Show the threshold line since showThreshold is true
	thresholdLine:Show()
	thresholdLine.trbShown = true

	if growRight == nil then
		growRight = true
	end

	if maxResource == nil or maxResource == 0 then
		maxResource = TRB.Data.character.maxResource
		if maxResource == 0 then
			maxResource = 100
		end
	end

	local fillDirection = settings.comboPoints.fillDirection
	if fillDirection == nil then
		fillDirection = growRight and "leftRight" or "rightLeft"
	end

	local renderFrame = thresholdLine:GetParent()
	local effectiveWidth = renderFrame and renderFrame:GetWidth() or 0
	local effectiveHeight = renderFrame and renderFrame:GetHeight() or 0
	SetThresholdLineDimensions(thresholdLine, fillDirection, effectiveWidth, effectiveHeight, settings.thresholds.properties.width, 0)
	local effectiveSize = IsVerticalFillDirection(fillDirection) and effectiveHeight or effectiveWidth

	local cache = GetThresholdCache(key)
	if cache.value ~= value or cache.maxResource ~= maxResource or cache.effectiveSize ~= effectiveSize or cache.fillDirection ~= fillDirection then
		local anchorPoint, parentAnchor, xOffset, yOffset = GetThresholdAnchorInfo(fillDirection, effectiveWidth, effectiveHeight, value, maxResource)

		thresholdLine:ClearAllPoints()
		thresholdLine:SetPoint(anchorPoint, renderFrame, parentAnchor, xOffset, yOffset)
		cache.value = value
		cache.maxResource = maxResource
		cache.effectiveSize = effectiveSize
		cache.fillDirection = fillDirection
	end

	if cache.icon ~= thresholdLine.icon then
		SetThresholdIconSizeAndPosition(settings, thresholdLine, fillDirection)
		cache.icon = thresholdLine.icon
	end
end

---Repositions a threshold line for custom bar groups (stagger, defensives, etc.)
---Supports both horizontal and vertical bar orientations via fillDirection parameter.
---@param key string # Cache key for the threshold
---@param thresholdLine TRB.Classes.ThresholdFrame # The threshold frame to reposition
---@param showThreshold boolean # Whether to show the threshold
---@param parentFrame Frame # The parent frame to anchor to
---@param value number # The value at which to position the threshold
---@param maxResource number # The maximum resource value
---@param barWidth number? # Unused; the line sizes to its parent frame
---@param barBorder number # The border size of the bar
---@param growRight boolean? # Whether the bar grows right (default true); ignored when fillDirection is present
---@param fillDirection trbFillDirection? # The fill direction of the bar (nil defaults to leftRight/rightLeft based on growRight)
---@param lineThickness? number # The configured threshold line thickness
---@param overlapBorder? boolean # Whether threshold lines should overlap the bar border
function TRB.Functions.Threshold:RepositionThresholdCustomBar(key, thresholdLine, showThreshold, parentFrame, value, maxResource, barWidth, barBorder, growRight, fillDirection, lineThickness, overlapBorder)
	if not showThreshold or thresholdLine == nil then
		-- Hide the threshold line if showThreshold is false
		if thresholdLine and not showThreshold then
			SetLineShown(thresholdLine, false)
		end
		return
	end

	-- Show the threshold line since showThreshold is true
	SetLineShown(thresholdLine, true)

	if growRight == nil then
		growRight = true
	end

	if fillDirection == nil then
		fillDirection = growRight and "leftRight" or "rightLeft"
	end

	if maxResource == nil or maxResource == 0 then
		maxResource = 100
	end

	local renderFrame = thresholdLine:GetParent()
	local effectiveWidth = renderFrame and renderFrame:GetWidth() or 0
	local effectiveHeight = renderFrame and renderFrame:GetHeight() or 0
	-- Configured widths can be stored as numeric strings in saved settings. The regular
	-- RepositionThreshold path never compares the value (it passes it straight to SetWidth,
	-- which coerces), but this function needs it as a number for its caching logic.
	lineThickness = tonumber(lineThickness)
	-- An explicit configured width of 0 means the line should be invisible. Preserve it
	-- so SetThresholdLineDimensions can render a fully-transparent 1px line instead of
	-- hiding the frame (which would also hide the icon child). Only fall back to a
	-- sensible default when the value is missing or negative.
	if lineThickness ~= 0 then
		if lineThickness == nil or lineThickness < 0 then
			lineThickness = tonumber(thresholdLine.lineThickness)
		end
		if lineThickness == nil or lineThickness <= 0 then
			if IsVerticalFillDirection(fillDirection) then
				lineThickness = thresholdLine:GetHeight()
			else
				lineThickness = thresholdLine:GetWidth()
			end
		end
		if lineThickness == nil or lineThickness <= 0 then
			lineThickness = 1
		end
	end
	thresholdLine.lineThickness = lineThickness
	local borderSubtraction = 0
	if overlapBorder == false then
		borderSubtraction = (tonumber(barBorder) or 0) * 2
	end
	local crossSection = SetThresholdLineDimensions(thresholdLine, fillDirection, effectiveWidth, effectiveHeight, lineThickness, borderSubtraction)
	local effectiveSize = IsVerticalFillDirection(fillDirection) and effectiveHeight or effectiveWidth

	local cache = GetThresholdCache(key)
	if cache.lineCross ~= crossSection then
		cache.lineCross = crossSection
		cache.layoutChanged = true
		UpdateLineExtension(thresholdLine, cache)
	end
	if cache.value ~= value or cache.maxResource ~= maxResource or cache.effectiveSize ~= effectiveSize or cache.fillDirection ~= fillDirection then
		local anchorPoint, parentAnchor, xOffset, yOffset = GetThresholdAnchorInfo(fillDirection, effectiveWidth, effectiveHeight, value, maxResource)

		thresholdLine:ClearAllPoints()
		thresholdLine:SetPoint(anchorPoint, renderFrame, parentAnchor, xOffset, yOffset)
		cache.value = value
		cache.maxResource = maxResource
		cache.effectiveSize = effectiveSize
		cache.fillDirection = fillDirection
		cache.linePos = GetLineAxisPosition(fillDirection, effectiveWidth, effectiveHeight, xOffset, yOffset, lineThickness)
		cache.layoutChanged = true
	end
end

---Current 0-1 fill ratio of a bar node, or nil when it cannot be read as a plain number.
---@param node TRB.Classes.BarNode
---@return number?
local function GetNodeFillRatio(node)
	local frame = node and node.frame
	if frame == nil or frame.GetMinMaxValues == nil or frame.GetValue == nil then
		return nil
	end

	local minValue, maxValue = frame:GetMinMaxValues()
	local value = frame:GetValue()
	if minValue == nil or maxValue == nil or value == nil then
		return nil
	end
	if IsSecretValue(minValue) or IsSecretValue(maxValue) or IsSecretValue(value) then
		return nil
	end
	if maxValue == minValue then
		return nil
	end

	return math.max(0, math.min(1, (value - minValue) / (maxValue - minValue)))
end

---Anchors a threshold line to the fill texture's leading edge, set back by a fixed distance, so it
---rides the fill's native interpolation every frame instead of stepping on the 20Hz tick.
---@param node TRB.Classes.BarNode # Bar node whose fill the line rides
---@param thresholdLine TRB.Classes.ThresholdFrame # The threshold frame to anchor
---@param gapValue number # How far behind the fill's leading edge the line sits, in bar value units
---@param maxResource number # The bar's current maximum
---@param overshoot number # Near-full correction, in pixels, from GetFillEdgeOvershoot
---@param lineThickness number? # Configured threshold line thickness
---@param overlapBorder boolean? # Whether the line draws over the bar's side borders
---@return boolean # False when there is no fill edge to anchor to
function TRB.Functions.Threshold:AnchorThresholdToFillEdge(node, thresholdLine, gapValue, maxResource, overshoot, lineThickness, overlapBorder)
	if node == nil or thresholdLine == nil then
		return false
	end
	-- The aura engine's fill texture is a forbidden object: SetPoint against it errors.
	if node:IsEngineDriven() then
		return false
	end

	local frame = node.frame
	local fillTexture = frame and frame.GetStatusBarTexture and frame:GetStatusBarTexture()
	if fillTexture == nil then
		return false
	end

	local fillDirection = node.fillDirection or "leftRight"
	local effectiveWidth = frame:GetWidth() or node.width or 0
	local effectiveHeight = frame:GetHeight() or node.height or 0
	local extent = IsVerticalFillDirection(fillDirection) and effectiveHeight or effectiveWidth
	if extent <= 0 or maxResource == nil or maxResource <= 0 then
		return false
	end

	lineThickness = tonumber(lineThickness)
	if lineThickness == nil or lineThickness < 0 then
		lineThickness = tonumber(thresholdLine.lineThickness) or 1
	end
	thresholdLine.lineThickness = lineThickness

	-- edgeNudge closes the sub-pixel seam between the fill's leading edge and this frame, the same
	-- fractional-scale correction the end cap band needs.
	local edgeNudge = 0.5
	local setBack = (overshoot or 0) + ((gapValue / maxResource) * extent)

	thresholdLine:ClearAllPoints()
	if fillDirection == "rightLeft" then
		thresholdLine:SetPoint("LEFT", fillTexture, "LEFT", setBack - edgeNudge, 0)
	elseif fillDirection == "bottomTop" then
		thresholdLine:SetPoint("TOP", fillTexture, "TOP", 0, -setBack + edgeNudge)
	elseif fillDirection == "topBottom" then
		thresholdLine:SetPoint("BOTTOM", fillTexture, "BOTTOM", 0, setBack - edgeNudge)
	else -- leftRight
		thresholdLine:SetPoint("RIGHT", fillTexture, "RIGHT", -setBack + edgeNudge, 0)
	end

	local borderSubtraction = 0
	if overlapBorder == false then
		borderSubtraction = (tonumber(node.border) or 0) * 2
	end
	SetThresholdLineDimensions(thresholdLine, fillDirection, effectiveWidth, effectiveHeight, lineThickness, borderSubtraction)
	return true
end

---Pixels the raw fill edge overshoots into the border zone near full, which fill-edge-anchored
---decorations must slide back by to avoid being clipped under the border.
---@param node TRB.Classes.BarNode
---@param fillRatio number? # Explicit 0-1 ratio; required for timer-driven fills, which report none through GetValue
---@return number
function TRB.Functions.Threshold:GetFillEdgeOvershoot(node, fillRatio)
	local border = node and node.border or 0
	if border <= 0 then
		return 0
	end

	fillRatio = fillRatio or GetNodeFillRatio(node)
	if fillRatio == nil then
		return 0
	end

	local frame = node.frame
	local isVertical = IsVerticalFillDirection(node.fillDirection or "leftRight")
	local extent = isVertical and (frame:GetHeight() or node.height or 0) or (frame:GetWidth() or node.width or 0)
	return math.max(0, (fillRatio * extent) - (extent - border))
end

---@param frame Frame|StatusBar?
---@return number currentValue
---@return number maxValue
---@return any rawValue # As read, possibly secret; nil when the frame has no value
---@return any rawMax
local function GetStatusBarValues(frame)
	if frame == nil or type(frame.GetValue) ~= "function" then
		return 0, 100
	end

	local rawValue = frame:GetValue()
	local rawMax = nil
	if type(frame.GetMinMaxValues) == "function" then
		local _, frameMax = frame:GetMinMaxValues()
		rawMax = frameMax
	end

	return GetPlainNumber(rawValue, 0), GetPositivePlainNumber(rawMax, 100), rawValue, rawMax
end

---Returns the registered BarTypeDefinition for a bar key, or nil for non-registry bars.
---@param barKey string
---@return TRB.Classes.BarTypeDefinition?
local function GetBarTypeDefinition(barKey)
	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	return registry and registry:Get(barKey) or nil
end

---Returns the number of nodes a single nodeColors key occupies, honoring getNodeCountForKey
---(multi-charge nodes such as Holy Words) and the per-node enabled flag.
---@param barTypeDef TRB.Classes.BarTypeDefinition
---@param nodeConfig table
---@param colorSettings table?
---@return integer
local function GetNodeCountForKey(barTypeDef, nodeConfig, colorSettings)
	local isEnabled = true
	if nodeConfig.hasEnabled then
		isEnabled = colorSettings and colorSettings.nodeColors and colorSettings.nodeColors[nodeConfig.key]
			and colorSettings.nodeColors[nodeConfig.key].enabled or false
	end
	if not isEnabled then
		return 0
	end
	if barTypeDef.getNodeCountForKey then
		return barTypeDef.getNodeCountForKey(nodeConfig.key, colorSettings) or 0
	end
	return 1
end

---The nodeColors entry an amalgamation sub-target names, or nil.
---@param barTypeDef TRB.Classes.BarTypeDefinition
---@param nodeKey string
---@return TRB.Classes.BarTypeDefinition.NodeColorEntry?
local function GetAmalgamationNodeConfig(barTypeDef, nodeKey)
	if barTypeDef.nodeColors == nil then
		return nil
	end
	for _, nodeConfig in ipairs(barTypeDef.nodeColors) do
		if nodeConfig.key == nodeKey then
			return nodeConfig
		end
	end
	return nil
end

---Computes the contiguous node run (1-based start index and node count) that a given
---amalgamation sub-type occupies within its bar group, respecting node ordering and the
---enabled state of preceding types.
---@param barTypeDef TRB.Classes.BarTypeDefinition
---@param colorSettings table?
---@param nodeKey string
---@return integer? startIndex
---@return integer nodeCount
local function GetAmalgamationNodeRun(barTypeDef, colorSettings, nodeKey)
	if barTypeDef.nodeColors == nil then
		return nil, 0
	end
	local orderedKeys = barTypeDef:GetOrderedNodeKeys(colorSettings)
	-- Index the definitions by key so we can look up enabled/count per ordered key.
	local defByKey = {}
	for _, nodeConfig in ipairs(barTypeDef.nodeColors) do
		defByKey[nodeConfig.key] = nodeConfig
	end
	local index = 1
	for _, key in ipairs(orderedKeys) do
		local nodeConfig = defByKey[key]
		if nodeConfig ~= nil then
			local count = GetNodeCountForKey(barTypeDef, nodeConfig, colorSettings)
			if key == nodeKey then
				if count <= 0 then
					return nil, 0
				end
				return index, count
			end
			index = index + count
		end
	end
	return nil, 0
end

---Resolves the per-target custom-threshold slider overrides (min/max/decimals) declared on the
---bar-type definition, or for amalgamation bars on the specific node entry. Returns nil for any
---value the definition does not override so callers apply their own defaults. The barTarget may
---be a plain bar key ("primary") or an amalgamation sub-target ("defensives:shieldBlock").
---@param barTarget string
---@return number? minOverride
---@return number? maxOverride
---@return integer? decimalsOverride
local function GetCustomThresholdScaleConfig(barTarget)
	if type(barTarget) ~= "string" then
		return nil, nil, nil
	end
	local baseKey, nodeKey = string.match(barTarget, "^([^:]+):(.+)$")
	baseKey = baseKey or barTarget
	local barTypeDef = GetBarTypeDefinition(baseKey)
	if barTypeDef == nil then
		return nil, nil, nil
	end
	if barTypeDef.isAmalgamation and nodeKey ~= nil and barTypeDef.nodeColors ~= nil then
		local nodeConfig = GetAmalgamationNodeConfig(barTypeDef, nodeKey)
		if nodeConfig ~= nil then
			return nodeConfig.thresholdMin, nodeConfig.thresholdMax, nodeConfig.thresholdDecimals
		end
		return nil, nil, nil
	end
	return barTypeDef.thresholdMin, barTypeDef.thresholdMax, barTypeDef.thresholdDecimals
end

---Returns the context sub-target descriptors declared on a bar's GetSpecConfiguration entry, or
---nil. Context sub-targets split one physical bar into several custom-threshold targets, each
---shown only while its game-state context holds (e.g. Devourer secondary: Soul Fragments vs
---Collapsing Star).
---@param classId integer?
---@param specId integer?
---@param barKey string
---@param settings table? # Spec settings, used for any subTargetsRequireFormSwitching gate
---@return table[]?
local function GetBarContextSubTargets(classId, specId, barKey, settings)
	local config = TRB.Functions.Character:GetSpecBarGroupConfig(classId, specId)
	local barConfig = config and config[barKey]
	if barConfig == nil or barConfig.subTargets == nil then
		return nil
	end
	-- Druid primary form sub-targets only make sense when form switching is on; with it off the
	-- bar always shows the spec's native resource, so fall back to the single plain bar target.
	if barConfig.subTargetsRequireFormSwitching == true then
		local fs = settings and settings.displayBar and settings.displayBar.enableFormSwitching
		if fs == false then
			return nil
		end
	end
	return barConfig.subTargets
end

---Finds a single context sub-target descriptor by node key.
---@param classId integer?
---@param specId integer?
---@param baseKey string
---@param nodeKey string?
---@param settings table?
---@return table?
local function FindContextSubTarget(classId, specId, baseKey, nodeKey, settings)
	if nodeKey == nil then
		return nil
	end
	local subTargets = GetBarContextSubTargets(classId, specId, baseKey, settings)
	if subTargets == nil then
		return nil
	end
	for _, sub in ipairs(subTargets) do
		if sub.key == nodeKey then
			return sub
		end
	end
	return nil
end

---Returns whether a context sub-target's required game state currently holds. A sub-target with
---no declared context is always active. The context is read from a non-secret snapshot attribute
---(contextAttribute): matched against contextValues (a set, e.g. Druid form display-spec ids),
---contextValue (a single value), or activeWhen (a boolean, e.g. Devourer Collapsing Star).
---@param sub table?
---@return boolean
local function IsContextSubTargetActive(sub)
	if sub == nil or sub.contextAttribute == nil then
		return true
	end
	local attributes = TRB.Data.snapshotData and TRB.Data.snapshotData.attributes
	local live = attributes and attributes[sub.contextAttribute]
	if sub.contextValues ~= nil then
		for _, v in ipairs(sub.contextValues) do
			if live == v then
				return true
			end
		end
		return false
	end
	if sub.contextValue ~= nil then
		return live == sub.contextValue
	end
	return (live == true) == (sub.activeWhen == true)
end

---Returns the per-target decimal precision allowed on the Threshold Value slider. Most bars
---use whole numbers; bars whose underlying resource has finer granularity than its visible
---node count (e.g. Destruction Warlock Soul Shards, tracked in fragments) allow 1 decimal, as
---do bar definitions that declare thresholdDecimals (e.g. Warrior Shield Block remaining time).
---@param classId integer?
---@param specId integer?
---@param barKey string
---@return integer
local function GetCustomThresholdTargetDecimals(classId, specId, barKey)
	-- A secondary resource with finer granularity than its node count (e.g. Soul Shards tracked in
	-- fragments) declares the decimals its thresholds may target through the spec descriptor.
	if barKey == "secondary" then
		local descriptor = TRB.Functions.Character:GetSpecDescriptor(classId, specId)
		local decimals = descriptor and descriptor.secondary and descriptor.secondary.thresholdDecimals
		if decimals ~= nil then
			return decimals
		end
	end
	local _, _, decimals = GetCustomThresholdScaleConfig(barKey)
	return decimals or 0
end

-- Parsed bar targets by stored string; false records a target with no sub-type key.
local parsedBaseKeys = {}
local parsedNodeKeys = {}

---Splits a stored barTarget into its base bar key and optional amalgamation sub-type key.
---@param barTarget string?
---@return string baseKey
---@return string? nodeKey
local function ParseBarTarget(barTarget)
	if type(barTarget) ~= "string" then
		return "primary", nil
	end
	local baseKey = parsedBaseKeys[barTarget]
	if baseKey ~= nil then
		return baseKey, parsedNodeKeys[barTarget] or nil
	end
	local nodeKey
	baseKey, nodeKey = string.match(barTarget, "^([^:]+):(.+)$")
	if baseKey == nil then
		baseKey = barTarget
	end
	parsedBaseKeys[barTarget] = baseKey
	parsedNodeKeys[barTarget] = nodeKey or false
	return baseKey, nodeKey
end

---Returns true when a bar target's live value is a SECRET cast/charge count (Vengeance DH Soul
---Fragments, Blood DK Bone Shield, Fire Mage Fire Blast Charges) that Lua cannot compare or
---curve-evaluate. Such targets are restricted to the static color mode and have no over/under
---trigger. The flag is declared either on the registry BarTypeDefinition (custom bars like Bone
---Shield) or on the spec's GetSpecConfiguration block (secondary bars like Soul Fragments / Fire
---Blast). A sub-target such as "defensives:ignorePainAbsorb" can carry the flag on its own nodeColors entry.
---@param barTarget string
---@param classId integer?
---@param specId integer?
---@return boolean
function TRB.Functions.Threshold:BarTargetUsesSecretValue(barTarget, classId, specId)
	if barTarget == nil then
		return false
	end
	local baseKey, nodeKey = ParseBarTarget(barTarget)
	local barTypeDef = GetBarTypeDefinition(baseKey)
	if barTypeDef ~= nil then
		if barTypeDef.usesSecretValue == true then
			return true
		end
		for _, nodeEntry in ipairs(nodeKey and barTypeDef.nodeColors or {}) do
			if nodeEntry.key == nodeKey and nodeEntry.usesSecretValue == true then
				return true
			end
		end
	end
	local config = TRB.Functions.Character:GetSpecBarGroupConfig(classId, specId)
	if config ~= nil and config[baseKey] ~= nil and config[baseKey].usesSecretValue == true then
		return true
	end
	return false
end

---Resolves the display name for a custom-threshold bound-bar target: "Insanity Bar" for the primary and
---secondary bars, the resource alone ("Angelic Feather", "Health") for the rest.
---@param classId integer?
---@param specId integer?
---@param barKey string
---@return string
local function GetCustomThresholdBarTargetName(classId, specId, barKey)
	local Character = TRB.Functions.Character
	-- The declared resourceType beats the registry name, e.g. Priest's "utility" is "Angelic Feather", not "Utility".
	local config = Character:GetSpecBarGroupConfig(classId, specId)
	local resourceType = config and config[barKey] and config[barKey].resourceType
	local name
	if barKey == "primary" or barKey == "secondary" then
		name = TRB.Functions.Bar:GetResourceBarName(resourceType)
	else
		name = Character:GetResourceTypeName(resourceType)
	end
	if name ~= nil then
		return name
	end

	return TRB.Functions.Bar:GetBarDisplayName(barKey)
end

---Returns whether a bar target's threshold value is a percentage (0-100%-style fill) rather than
---an absolute/discrete unit. Percentage scales: Health, Mana (primary, dedicated mana bar, and
---percent sub-targets), and Stagger (minMaxMode "percentage"). Raw power resources (Insanity,
---Energy, Rage, Astral Power, etc.) and node counts (combo points, charges) are NOT percentages.
---@param classId integer?
---@param specId integer?
---@param barKey string
---@param barTypeDef table?
---@return boolean
local function IsPercentScaleTarget(classId, specId, barKey, barTypeDef)
	if barKey == "health" then
		return true
	end
	if barTypeDef ~= nil and (barTypeDef.minMaxMode == "percentage" or barTypeDef.minMaxMode == "mana") then
		return true
	end
	if barKey == "primary" then
		local config = TRB.Functions.Character:GetSpecBarGroupConfig(classId, specId)
		local definition = config and config.primary and TRB.Functions.Character:GetResourceTypeDefinition(config.primary.resourceType)
		if definition and definition.percentScale then
			return true
		end
	end
	return false
end

---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param classId integer?
---@param specId integer?
---@return table[] # Each { key, barKey, label, decimals, isPercent }, where barKey is the bar the target is on
function TRB.Functions.Threshold:GetCustomThresholdBarTargets(settings, classId, specId)
	local targets = {}
	if settings == nil then
		return targets
	end

	-- Default to the active character's class/spec when not supplied (runtime callers).
	if classId == nil and TRB.Data.character ~= nil then
		classId = TRB.Data.character.classId
	end
	if specId == nil and TRB.Data.character ~= nil then
		specId = TRB.Data.character.specId
	end

	local keys = TRB.Functions.Bar:GetAllBarKeysFromSettings(settings, classId, specId)

	-- Bars folded into another bar's context sub-target (via altBarKey) are not listed on their
	-- own. Example: Balance's dedicated mana bar is subsumed by the unified primary "Mana" target,
	-- which renders on the mana bar in Moonkin and on the primary bar in Humanoid/Travel.
	local suppressed = {}
	for _, barKey in ipairs(keys) do
		local subs = GetBarContextSubTargets(classId, specId, barKey, settings)
		if subs ~= nil then
			for _, sub in ipairs(subs) do
				if sub.altBarKey ~= nil then
					suppressed[sub.altBarKey] = true
				end
			end
		end
	end

	local config = TRB.Functions.Character:GetSpecBarGroupConfig(classId, specId)
	local sortKeys = {}
	---@param target table
	---@param sortBarKey string
	---@param groupName string
	local function AddTarget(target, sortBarKey, groupName)
		table.insert(targets, target)
		sortKeys[target] = { barKey = sortBarKey, name = groupName }
	end

	for _, barKey in ipairs(keys) do
		local barTypeDef = GetBarTypeDefinition(barKey)
		-- Bars that opted out entirely (secret max, so a line cannot be positioned) are never offered.
		local supportsCustom = barTypeDef == nil or barTypeDef.hasCustomThresholds ~= false
		if barKey ~= "screen" and not suppressed[barKey] and supportsCustom then
			local barName = GetCustomThresholdBarTargetName(classId, specId, barKey)
			if barTypeDef ~= nil and barTypeDef.isAmalgamation and barTypeDef.nodeColors ~= nil then
				-- Amalgamation bars (Holy Words, Defensives) expose one sub-target per node
				-- type (e.g. "Holy Word: Serenity") instead of a single bar-wide target.
				local colorSettings = barTypeDef:GetColors(settings)
				local orderedKeys = barTypeDef:GetOrderedNodeKeys(colorSettings)
				local defByKey = {}
				for _, nodeConfig in ipairs(barTypeDef.nodeColors) do
					defByKey[nodeConfig.key] = nodeConfig
				end
				for _, nodeKey in ipairs(orderedKeys) do
					local nodeConfig = defByKey[nodeKey]
					if nodeConfig ~= nil then
						AddTarget({
							key = barKey .. ":" .. nodeKey,
							barKey = barKey,
							label = nodeConfig.colorLabel or nodeConfig.displayName or nodeKey,
							decimals = nodeConfig.thresholdDecimals or 0,
						}, barKey, barName)
					end
				end
			else
				local subTargets = GetBarContextSubTargets(classId, specId, barKey, settings)
				if subTargets ~= nil then
					-- Context-switched bars (e.g. Devourer secondary) expose one sub-target per context.
					local isResourceBar = barKey == "primary" or barKey == "secondary"
					local isFormSwitched = config[barKey].subTargetsRequireFormSwitching == true
					for _, sub in ipairs(subTargets) do
						local label = isResourceBar and TRB.Functions.Bar:GetResourceBarName(sub.resourceType)
							or (sub.resourceType and TRB.Functions.Character:GetResourceTypeName(sub.resourceType))
							or sub.label or sub.key
						local target = {
							key = barKey .. ":" .. sub.key,
							barKey = barKey,
							label = label,
							decimals = sub.decimals or 0,
							isPercent = sub.scale == "percent",
						}
						-- A form's resource is the bar in that form only, so it sorts with the spec bars by its own name.
						if isFormSwitched then
							AddTarget(target, sub.key, label)
						else
							AddTarget(target, barKey, barName)
						end
					end
				else
					AddTarget({
						key = barKey,
						barKey = barKey,
						label = barName,
						decimals = GetCustomThresholdTargetDecimals(classId, specId, barKey),
						isPercent = IsPercentScaleTarget(classId, specId, barKey, barTypeDef),
					}, barKey, barName)
				end
			end
		end
	end

	TRB.Functions.Bar:SortBarTargets(targets, function(target)
		local sortKey = sortKeys[target]
		return sortKey.barKey, sortKey.name
	end)
	return targets
end

---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param barKey string
---@return TRB.Classes.BarGroup?
local function GetBarGroup(barGroups, barKey)
	if barGroups == nil then
		return nil
	end
	return TRB.Functions.Bar:GetDrawnGroup(barGroups --[[@as TRB.Classes.BarGroups]], barKey)
end

---@param group TRB.Classes.BarGroup?
---@return StatusBar?
local function GetFirstNodeFrame(group)
	if group == nil or type(group.GetNode) ~= "function" then
		return nil
	end

	local node = group:GetNode(1)
	if node ~= nil and type(node.GetFrame) == "function" then
		return node:GetFrame()
	end

	return nil
end

---@param group TRB.Classes.BarGroup?
---@param index integer
---@return TRB.Classes.BarNode.Frame?
local function GetNodeFrame(group, index)
	if group == nil or type(group.GetNode) ~= "function" then
		return nil
	end
	local node = group:GetNode(index)
	if node ~= nil and type(node.GetFrame) == "function" then
		return node:GetFrame()
	end
	return nil
end

---Returns the number of visible nodes in a bar group (live node count, falling back to the
---group's configured maximum).
---@param group TRB.Classes.BarGroup?
---@return integer
local function GetGroupNodeCount(group)
	if group == nil then
		return 0
	end
	return GetPositivePlainNumber(group.nodeCount, GetPositivePlainNumber(group.maxNodes, 1))
end

---A value as a fill from 0 to 1 of its own range.
---@param value number
---@param low number
---@param high number
---@return number
local function GetFillShare(value, low, high)
	if high > low then
		value = (value - low) / (high - low)
	end
	if value < 0 then
		return 0
	end
	return value > 1 and 1 or value
end

---Sums the live fill of a contiguous run of bar-group nodes as a count in node-count units.
---Each node's fill is normalized against its OWN min/max range (0..1 per node), so this works
---for both node fill models: "1 per filled node" bars (Angelic Feather, Holy Words: range 0..1)
---and segmented bars that set every node to the absolute count over a per-node range (Fire Blast
---Charges: node x ranges x-1..x, value = charges). Summing the raw values would over-count the
---latter. Returns the total and whether any node value/range was secret; when secret, the total
---is unreliable and callers should not use it for comparisons.
---@param group TRB.Classes.BarGroup
---@param fromIndex integer
---@param count integer
---@param stopOnSecret boolean? # The caller ignores the total once any node is secret, so the walk ends there
---@return number total
---@return boolean sawSecret
---@return boolean sawPlain
---@return boolean isMoving # Whether a bound timer, or a smoothed SetValue still on its way, moves a node's fill, which no write tells of
local function SumNodeValues(group, fromIndex, count, stopOnSecret)
	local issecretvalue = issecretvalue
	local total = 0
	local sawSecret = false
	local sawPlain = false
	local isMoving = false
	local nodes = group.nodes
	for i = fromIndex, fromIndex + count - 1 do
		local node = nodes[i]
		if node ~= nil then
			local frame = node.frame
			local value = frame:GetValue()
			isMoving = isMoving or node.hasTimerDuration == true
			if issecretvalue(value) then
				sawSecret = true
				if stopOnSecret then
					return total, true, sawPlain, isMoving
				end
			else
				local low, high = frame:GetMinMaxValues()
				if issecretvalue(low) or issecretvalue(high) then
					sawSecret = true
					low, high = 0, 1
				end
				value = GetFillShare(value, low, high)
				local easedValue = node.easedValue
				if easedValue ~= nil and (issecretvalue(easedValue) or GetFillShare(easedValue, low, high) ~= value) then
					isMoving = true
				end
				total = total + value
				sawPlain = true
			end
		end
	end
	return total, sawSecret, sawPlain, isMoving
end

---A single bar's value on another scale, or nil while Lua can't read it.
---@param rawValue any # As GetStatusBarValues read it
---@param rawMax any
---@param maxValue number
---@return number?
local function ScaleBarValue(rawValue, rawMax, maxValue)
	if IsSecretValue(rawValue) or type(rawValue) ~= "number" or IsSecretValue(rawMax) or type(rawMax) ~= "number" or rawMax <= 0 then
		return nil
	end
	return (rawValue / rawMax) * maxValue
end

-- Per bar target, so two targets resolved in one tick never share a list or result.
local nodeListsByTarget = {}
local targetInfoByTarget = {}

-- The settings block a kept target's bar draws from; any other bar's is settings.bars[key].
local barSettingsKeys = { primary = "bar", health = "healthBar", secondary = "comboPoints" }

---Whether a target counted over a run of nodes still sits on them. Counts again once one of them was written.
---@param info table
---@param group TRB.Classes.BarGroup
---@return boolean
local function HoldsNodeCount(info, group)
	local first, count = info.nodeStartIndex, info.nodeCount
	-- A group replaces nodes from its end, so the last one stands for them all.
	if group.nodeCount ~= info.groupNodeCount or group.nodeBounds ~= nil or group.nodes[first + count - 1].frame ~= info.lastNodeFrame then
		return false
	end
	if info.countAttribute ~= nil then
		info.currentValue = GetPlainNumber(TRB.Data.snapshotData.attributes[info.countAttribute], 0)
	elseif info.countsNodes then
		local valueEpoch = group.hold.valueEpoch
		if info.valueEpoch ~= valueEpoch or info.isMoving then
			local total, sawSecret, sawPlain, isMoving = SumNodeValues(group, first, count)
			if (sawPlain or not sawSecret) ~= info.supportsValueComparison then
				return false
			end
			info.valueEpoch, info.currentValue, info.isMoving = valueEpoch, total, isMoving
		end
	end
	return true
end

---Whether a target on a single bar still measures it the same way. Reads the bar again once it was written.
---@param info table
---@param group TRB.Classes.BarGroup
---@return boolean
local function HoldsBarValue(info, group)
	local node = group.nodes[1]
	local valueEpoch = node.valueEpoch
	if info.valueEpoch == valueEpoch and not node.hasTimerDuration then
		return true
	end
	local _, frameMax, rawValue, rawMax = GetStatusBarValues(node.frame)
	if info.scalesWithFrame and frameMax ~= info.frameMax then
		return false
	end
	local value = info.comparesFrame and ScaleBarValue(rawValue, rawMax, info.maxValue) or nil
	if (value ~= nil) ~= info.supportsValueComparison then
		return false
	end
	-- A smoothed fill is read again until it is where its last write sent it.
	local easedValue = node.easedValue
	local isMoving = value ~= nil and easedValue ~= nil and (issecretvalue(easedValue) or easedValue ~= rawValue)
	info.valueEpoch = not isMoving and valueEpoch or nil
	info.currentValue = value or 0
	return true
end

---Whether a target on a resource of the spec's own still has the same maximum, and Lua can still read or not read it.
---@param info table
---@param group TRB.Classes.BarGroup
---@return boolean
local function HoldsResourceCount(info, group)
	local attributes = TRB.Data.snapshotData.attributes
	if GetPositivePlainNumber(attributes.maxResource2, 0) ~= info.countMax then
		return false
	elseif info.usesSecretValue then
		-- Its lines take one color whatever the count.
		return true
	end
	local value = attributes.resource2
	if IsSecretValue(value) or type(value) ~= "number" then
		return not info.comparesCount and HoldsBarValue(info, group)
	end
	info.currentValue = value
	return info.comparesCount
end

---Whether the same node of a target measured in seconds still recharges, and for as long.
---@param info table
---@param group TRB.Classes.BarGroup
---@return boolean
local function HoldsRecharge(info, group)
	local offset, elapsed, duration = info.rechargeFunc()
	local node = group.nodes[info.rechargeIndex]
	if offset ~= info.rechargeOffset or duration ~= info.rechargeDuration or node == nil or node.frame ~= info.parentFrame then
		return false
	end
	info.currentValue = GetPlainNumber(elapsed, info.maxValue)
	return true
end

---Whether a kept target still resolves as it did under the same settings read. Reads its live value again when its lines
---compare one; where a curve or a fixed color paints them, currentValue isn't kept up.
---@param info table
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
---@return boolean
local function IsTargetHeld(info, settings, barGroups)
	local contextAttribute = info.contextAttribute
	if contextAttribute ~= nil then
		if TRB.Data.snapshotData.attributes[contextAttribute] ~= info.contextState then
			return false
		elseif info.contextActive == false then
			return true
		end
	end

	local key, group, standIn = info.keptKey, info.group, barGroups.standIn
	local settingsKey = barSettingsKeys[key]
	---@type table?
	local barSettings
	if settingsKey ~= nil then
		barSettings = settings[settingsKey]
	elseif key == standIn then
		barSettings = barGroups.primary:GetNode(1)
	else
		barSettings = settings.bars[key]
	end
	local drawnGroup
	if standIn == nil then
		drawnGroup = barGroups[key]
	else
		drawnGroup = GetBarGroup(barGroups, key)
	end
	if group ~= drawnGroup or barSettings == nil or barSettings.fillDirection ~= info.fillDirection or barSettings.border ~= info.border then
		return false
	end
	local resourceKey, maxKey = info.resourceKey, info.maxKey
	if (resourceKey ~= nil and TRB.Data[resourceKey] ~= info.liveResource) or (maxKey ~= nil and TRB.Data.character[maxKey] ~= info.liveMax) then
		return false
	end
	local powerToken, runtimeMaxFunc = info.powerToken, info.runtimeMaxFunc
	if (powerToken ~= nil and GetPlainNumber(TRB.Functions.Character:GetAdditionalPowerValues(powerToken).max, 0) ~= info.powerMax)
		or (runtimeMaxFunc ~= nil and GetPlainNumber(runtimeMaxFunc(), 0) ~= info.runtimeMax)
		or (info.learnedVersion ~= nil and TRB.Data.cache.thresholdLearnedVersion ~= info.learnedVersion) then
		return false
	end

	local holdsLive = info.holdsLive
	return holdsLive == nil or holdsLive(info, group)
end

---Returns this target's reused node list, filled with the node frames of a contiguous run.
---@param barTarget string
---@param group TRB.Classes.BarGroup
---@param fromIndex integer
---@param count integer
---@return TRB.Classes.BarNode.Frame[]
local function FillNodeList(barTarget, group, fromIndex, count)
	local nodes = nodeListsByTarget[barTarget]
	if nodes == nil then
		nodes = {}
		nodeListsByTarget[barTarget] = nodes
	else
		wipe(nodes)
	end
	for i = 1, count do
		nodes[i] = GetNodeFrame(group, fromIndex + i - 1)
	end
	return nodes
end

---Converts a value to node-run units (0 to count) across nodes spanning uneven ranges.
---@param bounds number[] # The value at each node edge (BarGroup.nodeBounds)
---@param count integer
---@param value number
---@return number
local function MapValueToNodeBounds(bounds, count, value)
	if value <= bounds[1] then
		return 0
	end
	for i = 1, count do
		if value <= bounds[i + 1] then
			return (i - 1) + (value - bounds[i]) / (bounds[i + 1] - bounds[i])
		end
	end
	return count
end

---@param group TRB.Classes.BarGroup?
---@return Frame?
local function GetGroupContainer(group)
	if group == nil or type(group.GetContainerFrame) ~= "function" then
		return nil
	end

	return group:GetContainerFrame()
end

---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param barTarget string
---@param classId integer?
---@param specId integer?
---@param pass integer? # UpdateCustomThresholdLines' pass, so lines sharing a target resolve it once
---@param version integer? # With pass: the version of the settings read, which a target may be kept for
---@return table?
function TRB.Functions.Threshold:GetCustomThresholdTargetInfo(settings, barGroups, barTarget, classId, specId, pass, version)
	if settings == nil or barGroups == nil or barTarget == nil then
		return nil
	end
	if pass ~= nil then
		local resolved = targetInfoByTarget[barTarget]
		if resolved ~= nil then
			if resolved.pass == pass then
				return resolved
			elseif resolved.heldVersion == version and IsTargetHeld(resolved, settings, barGroups) then
				resolved.pass = pass
				return resolved
			end
		end
	end

	if classId == nil and TRB.Data.character ~= nil then
		classId = TRB.Data.character.classId
	end
	if specId == nil and TRB.Data.character ~= nil then
		specId = TRB.Data.character.specId
	end

	local baseKey, nodeKey = ParseBarTarget(barTarget)
	-- Opted-out bars can still have lines saved from before they opted out; drop them here rather
	-- than positioning against a max that isn't knowable.
	local targetBarTypeDef = GetBarTypeDefinition(baseKey)
	if targetBarTypeDef ~= nil and targetBarTypeDef.hasCustomThresholds == false then
		return nil
	end

	local snapshotData = TRB.Data.snapshotData or {}
	local attributes = snapshotData.attributes or {}
	local group = GetBarGroup(barGroups, baseKey)
	if group == nil then
		return nil
	end

	local parentFrame = GetGroupContainer(group)
	local valueFrame = GetFirstNodeFrame(group)
	if parentFrame == nil or valueFrame == nil then
		return nil
	end

	-- The status bar's own value and max are fallbacks, read only by the branches that use them.
	local currentValue, maxValue = 0, 100
	local rawBarValue, rawBarMax = nil, nil
	local barRead = false
	local fillDirection = group.growthDirection or "leftRight"
	local border = 0
	local resourceType = nil
	local minValue = 0
	local isNodeMapped = false
	local nodes = nil
	local nodeCount = 0
	local nodeStartIndex = 1
	-- The group's node edges, when its nodes span uneven ranges.
	local nodeBounds = nil
	-- The live maximum, which a max override can put above maxValue: offsets resolve from it and the curve measures against it.
	local resourceMaxValue = nil
	-- True only for bars whose live value is a non-secret Lua number summed from node fills
	-- (charge/stack custom bars). Those have no secret-safe percent API, so their over/under
	-- coloring is decided by a direct numeric comparison instead of a ColorCurve.
	local supportsValueComparison = false
	-- nil for normal targets; true/false for a context sub-target whose game-state context is
	-- (in)active. UpdateCustomThresholdLines hides the line when this is false.
	local contextActive = nil
	-- Enhancement compressed Maelstrom Weapon: 5 nodes show 10 stacks (6-10 overlap 1-5).
	local compressedOverlap = false
	local compressedSplit = 0
	local compressedActive = false
	-- An amalgamation sub-target measured in seconds into its recharging node (thresholdRechargeFunc).
	local rechargeScaled = false
	-- The bar a kept target reads and what else IsTargetHeld checks. Without a key, the target resolves on every pass.
	local keptKey, resourceKey, maxKey, contextAttribute, countAttribute = nil, nil, nil, nil, nil
	local countsNodes, holdsLive, lastNodeFrame, learnedVersion = false, nil, nil, nil
	-- What the live value was measured by, where it isn't a count of nodes.
	local scalesWithFrame, frameMax, comparesCount, countMax = false, nil, false, nil
	local rechargeFunc, rechargeIndex, rechargeOffset, rechargeDuration = nil, nil, nil, nil
	local powerToken, powerMax, runtimeMaxFunc, runtimeMax = nil, nil, nil, nil

	local primarySub = baseKey == "primary" and FindContextSubTarget(classId, specId, "primary", nodeKey, settings) or nil
	if primarySub ~= nil then
		-- A Druid form's power type colors by curve; the Mana target sits on the mana bar in Moonkin (altBarKey).
		local sub = primarySub
		contextActive = IsContextSubTargetActive(sub)

		local resolvedKey = "primary"
		if sub.altBarKey ~= nil and sub.contextAttribute ~= nil	and attributes[sub.contextAttribute] == sub.altWhenContextValue then
			resolvedKey = sub.altBarKey
		end
		local resolvedGroup = GetBarGroup(barGroups, resolvedKey) or group
		local resolvedNodeFrame = GetFirstNodeFrame(resolvedGroup)
		if resolvedNodeFrame ~= nil then
			group = resolvedGroup
			valueFrame = resolvedNodeFrame
		end
		parentFrame = valueFrame
		resourceType = sub.powerType

		if sub.scale == "percent" then
			maxValue = GetPositivePlainNumber(sub.max, 100)
		else
			-- Raw units shown to the player are the unmodified max divided by the resource's
			-- display factor (e.g. Rage max 1000 / 10 = 100). The ColorCurve evaluates against
			-- the resource's true fill fraction, so value/maxValue must be that same fraction.
			local factor = sub.factor or 1
			local liveMax = sub.maxField and TRB.Data.character and TRB.Data.character[sub.maxField]
			if type(liveMax) == "number" and liveMax > 0 and factor > 0 then
				maxValue = liveMax / factor
			else
				maxValue = GetPositivePlainNumber(sub.max, 100)
			end
		end
		-- Over/under comes from the power-type ColorCurve; no Lua-side comparison value needed.
		currentValue = 0

		if resolvedKey == "primary" then
			fillDirection = settings.bar and settings.bar.fillDirection or fillDirection
			border = settings.bar and settings.bar.border or 0
		else
			local bs = settings.bars and settings.bars[resolvedKey]
			fillDirection = (bs and bs.fillDirection) or (resolvedGroup and resolvedGroup.growthDirection) or fillDirection
			border = (bs and bs.border) or 0
		end
		keptKey, contextAttribute = resolvedKey, sub.contextAttribute
		maxKey = sub.scale ~= "percent" and sub.maxField or nil
	elseif baseKey == "primary" then
		parentFrame = valueFrame
		-- Mirror the regular threshold path: positions/comparisons use the spec's
		-- display-unit resource value (UnitPower unmodified=false, stored as
		-- attributes.resourceModified) against the current max resource.
		local rawCurrentValue = attributes.resourceModified
		if rawCurrentValue == nil or IsSecretValue(rawCurrentValue) or type(rawCurrentValue) ~= "number" then
			-- resourceModified (display units) was unavailable/secret. Derive a
			-- display-unit value from the raw resource by dividing out the spec's
			-- resourceFactor so currentValue stays on the SAME scale as maxValue.
			-- Falling back to the raw value directly (e.g. 5000 vs a display max of
			-- 100) made currentValue >= value always true, so the threshold rendered
			-- as "over" regardless of the actual resource.
			local rawResource = attributes.resource
			local resourceFactor = TRB.Data.resourceFactor or 1
			if rawResource ~= nil and not IsSecretValue(rawResource) and type(rawResource) == "number" and resourceFactor > 0 then
				rawCurrentValue = rawResource / resourceFactor
			else
				rawCurrentValue = nil
			end
		end
		if rawCurrentValue ~= nil and not IsSecretValue(rawCurrentValue) and type(rawCurrentValue) == "number" then
			currentValue = rawCurrentValue
		else
			currentValue = GetStatusBarValues(valueFrame)
		end
		maxValue, resourceMaxValue = GetPrimaryBarMaxValue(settings, nil, valueFrame)
		fillDirection = settings.bar and settings.bar.fillDirection or fillDirection
		border = settings.bar and settings.bar.border or 0
		resourceType = TRB.Data.resource
		-- With no known maximum, the bar's own stands in.
		if type(resourceType) == "number" and (TRB.Data.character.maxResourceUnmodified or 0) > 0 then
			keptKey, resourceKey, maxKey = "primary", "resource", "maxResourceUnmodified"
		end
		-- A Mana line's value is a percent, since the maximum is too large for a slider. Its curve decides over and under.
		if resourceType == Enum.PowerType.Mana then
			maxValue = 100
			resourceMaxValue = nil
			currentValue = 0
		end
	elseif baseKey == "secondary" then
		local sub = FindContextSubTarget(classId, specId, "secondary", nodeKey, settings)
		if sub ~= nil then
			-- Context sub-target (e.g. Devourer Soul Fragments / Collapsing Star): single-node
			-- percentage bar positioned across the whole node on the sub-target's own scale.
			-- resource2 carries the active context's value, so currentValue is only meaningful
			-- while this sub-target's context is live (gated by contextActive).
			contextActive = IsContextSubTargetActive(sub)
			local liveMax = GetPositivePlainNumber(attributes.maxResource2, 0)
			countMax = liveMax
			if contextActive and liveMax > 0 then
				maxValue = liveMax
			else
				maxValue = GetPositivePlainNumber(sub.max, 100)
			end
			-- These custom resources have no power-type curve API (resource2 == "CUSTOM"), so
			-- decide over/under with a direct comparison when the live count is a usable non-secret
			-- number (e.g. Collapsing Star stacks). Secret values (e.g. Soul Fragments) can't be
			-- compared in Lua and fall back to the static under color.
			local liveResource2 = attributes.resource2
			if liveResource2 ~= nil and not IsSecretValue(liveResource2) and type(liveResource2) == "number" then
				currentValue = liveResource2
				supportsValueComparison = true
				comparesCount = true
			else
				currentValue = GetPlainNumber(liveResource2, 0)
			end
			fillDirection = settings.comboPoints and settings.comboPoints.fillDirection or fillDirection
			border = settings.comboPoints and settings.comboPoints.border or 0
			resourceType = TRB.Data.resource2
			keptKey, resourceKey, contextAttribute, holdsLive = "secondary", "resource2", sub.contextAttribute, HoldsResourceCount
		else
			-- Multi-node secondary bars (combo points, soul shards, etc.) are mapped node-by-node:
			-- the value scale is the visible node count, NOT the raw resource max. This keeps the
			-- displayed position node-accurate even when the underlying resource has finer
			-- granularity than the node count (e.g. Destruction Warlock Soul Shards track 50
			-- fragments across 5 nodes, so a value of 3.5 lands halfway through node 4).
			nodeCount = GetGroupNodeCount(group)
			if GetPlainNumber(nodeCount, 0) > 0 then
				maxValue = nodeCount
			elseif GetPlainNumber(group.maxNodes, 0) > 0 then
				maxValue = group.maxNodes
			else
				local _, barMax = GetStatusBarValues(valueFrame)
				maxValue = barMax
			end
			local liveMax = GetPositivePlainNumber(TRB.Data.character and TRB.Data.character.maxResource2, maxValue)
			local rawResource2 = GetPlainNumber(attributes.resource2, 0)
			if liveMax > 0 then
				currentValue = rawResource2 * maxValue / liveMax
			else
				currentValue = rawResource2
			end
			local secondaryDescriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
			secondaryDescriptor = secondaryDescriptor and secondaryDescriptor.secondary
			local valueAttribute = secondaryDescriptor and secondaryDescriptor.thresholdValueAttribute
			-- compressedView is a per-spec secondary bar option (only specs that offer it carry the setting).
			local compressedView = settings.colors and settings.colors.comboPoints
				and settings.colors.comboPoints.compressedView == true
			if valueAttribute ~= nil then
				-- Nodes that fill fractionally never match the power curve, so compare the spec's plain count.
				currentValue = GetPlainNumber(attributes[valueAttribute], 0)
				supportsValueComparison = true
			elseif compressedView and liveMax > nodeCount then
				-- Compressed View folds stacks past nodeCount onto the nodes, so keep the full stack scale and compare the plain count.
				local stacksAttribute = secondaryDescriptor and secondaryDescriptor.compressedStacksAttribute
				local stacks = GetPlainNumber(stacksAttribute and attributes[stacksAttribute] or nil, rawResource2)
				maxValue = liveMax
				currentValue = stacks
				supportsValueComparison = true
				compressedOverlap = true
				compressedSplit = nodeCount
				compressedActive = stacks >= (nodeCount + 1)
			else
				-- Secondary bars whose live count is stored as non-secret node fills (e.g. Fury Warrior
				-- Whirlwind stacks, 1 per filled node) have no real power-type resource (resource2 is
				-- nil), so the ColorCurve path can't decide over/under. Derive it from the node sum like
				-- the registered multi-node bars. Power-type secondary bars (combo points, soul shards)
				-- report secret node values, so they keep using the ColorCurve path instead.
				local hasPowerCurve = type(TRB.Data.resource2) == "number"
				local nodeSum, sawSecret, sawPlain = SumNodeValues(group, 1, nodeCount, hasPowerCurve)
				if not sawSecret then
					currentValue = nodeSum
					supportsValueComparison = true
				elseif not hasPowerCurve and sawPlain then
					-- Charge bars without a secret-safe power-type curve (e.g. Fire Blast Charges, Icicles)
					-- have a timer-driven recharging node whose value is secret. That node is always < 1
					-- charge, so the plain completed-charge count alone decides integer over/under; use it
					-- instead of falling back to the static under color.
					currentValue = nodeSum
					supportsValueComparison = true
				end
			end
			fillDirection = settings.comboPoints and settings.comboPoints.fillDirection or fillDirection
			border = settings.comboPoints and settings.comboPoints.border or 0
			resourceType = TRB.Data.resource2
			-- Skip the power curve so the plain count above decides over/under.
			if valueAttribute ~= nil then
				resourceType = nil
			end
			if nodeCount > 1 then
				isNodeMapped = true
				nodes = FillNodeList(barTarget, group, 1, nodeCount)
				if not compressedView then
					keptKey, resourceKey, countAttribute, holdsLive = "secondary", "resource2", valueAttribute, HoldsNodeCount
					lastNodeFrame = group.nodeCount == nodeCount and nodes[nodeCount] or nil
					countsNodes = type(resourceType) ~= "number"
				end
			end
		end
	elseif baseKey == "health" then
		parentFrame = valueFrame
		-- Health custom thresholds are percent-based (0-100): positioning uses the percent value,
		-- and over/under coloring uses UnitHealthPercent (secret-safe). The bar fills 0-healthMax,
		-- so a percent threshold lines up with the matching fill fraction.
		currentValue = GetPlainNumber(attributes.healthPercent, 0)
		maxValue = 100
		fillDirection = settings.healthBar and settings.healthBar.fillDirection or fillDirection
		border = settings.healthBar and settings.healthBar.border or 0
		keptKey = "health"
	else
		local barSettings = settings.bars and settings.bars[baseKey]
		-- A bar in the resource bar's place can take that bar's border and fill direction, which its node knows.
		local drawnBar = baseKey == barGroups.standIn and group:GetNode(1) or barSettings
		fillDirection = (drawnBar and drawnBar.fillDirection) or fillDirection
		border = (drawnBar and drawnBar.border) or 0
		currentValue, maxValue, rawBarValue, rawBarMax = GetStatusBarValues(valueFrame)
		barRead = true

		local barTypeDef = GetBarTypeDefinition(baseKey)
		if barTypeDef ~= nil then
			keptKey, holdsLive, scalesWithFrame, frameMax = baseKey, HoldsBarValue, true, maxValue
			if barTypeDef.isAmalgamation and nodeKey ~= nil then
				-- Amalgamation sub-target (e.g. "holyWords:holyWordSerenity"): position the line
				-- onto the contiguous node run that this type occupies. Live count is the node sum
				-- (non-secret), so over/under coloring uses a direct comparison via supportsValueComparison.
				local colorSettings = barTypeDef:GetColors(settings)
				local startIndex, runCount = GetAmalgamationNodeRun(barTypeDef, colorSettings, nodeKey)
				if startIndex == nil or runCount <= 0 then
					return nil
				end
				nodeStartIndex = startIndex
				nodeCount = runCount
				-- Talents decide which nodes a type has.
				learnedVersion = TRB.Data.cache.thresholdLearnedVersion
				local nodeConfig = GetAmalgamationNodeConfig(barTypeDef, nodeKey)
				rechargeFunc = nodeConfig and nodeConfig.thresholdRechargeFunc
				if rechargeFunc ~= nil then
					-- Charge recharge timer (e.g. a Holy Word): the value is seconds into the recharge, so the
					-- line sits on the recharging node alone and compares against its elapsed time.
					local offset, elapsed, duration = rechargeFunc()
					rechargeOffset, rechargeDuration, holdsLive = offset, duration, HoldsRecharge
					offset = math.max(1, math.min(runCount, GetPlainNumber(offset, runCount)))
					rechargeIndex = startIndex + offset - 1
					local nodeFrame = GetNodeFrame(group, rechargeIndex)
					if nodeFrame == nil then
						return nil
					end
					parentFrame = nodeFrame
					maxValue = GetPositivePlainNumber(duration, GetPositivePlainNumber(nodeConfig and nodeConfig.thresholdMax, 1))
					currentValue = GetPlainNumber(elapsed, maxValue)
					supportsValueComparison = true
					rechargeScaled = true
				else
					maxValue = runCount
					-- This type's live count is the sum of its node fill values (non-secret), in the
					-- same node-count units as maxValue, used for the over/under comparison.
					local nodeSum, sawSecret, sawPlain = SumNodeValues(group, startIndex, runCount)
					-- No power-type curve here, so a timer-driven (secret) recharging node must not disable
					-- the comparison: it is always < 1, so the plain completed count decides over/under.
					if not sawSecret or sawPlain then
						currentValue = nodeSum
						supportsValueComparison = true
					end
					isNodeMapped = true
					nodes = FillNodeList(barTarget, group, startIndex, runCount)
					countsNodes, holdsLive, lastNodeFrame = true, HoldsNodeCount, nodes[runCount]
				end
			elseif barTypeDef.isMultiNode then
				nodeCount = GetGroupNodeCount(group)
				maxValue = GetPositivePlainNumber(nodeCount, GetPositivePlainNumber(barTypeDef.maxNodes, maxValue))
				-- Uneven nodes all hold the same raw value, so lines use its units and no node sum counts it.
				local bounds = group.nodeBounds
				if bounds ~= nil and bounds[nodeCount + 1] ~= nil then
					maxValue = bounds[nodeCount + 1]
					nodeBounds = bounds
				end
				-- These bars track charge/stack counts as non-secret node fill values (e.g.
				-- Angelic Feather charges). Sum them so the over/under comparison has the live
				-- count in node-count units. (Power-type bars never reach here.)
				local nodeSum, sawSecret, sawPlain = 0, true, false
				if nodeBounds == nil then
					nodeSum, sawSecret, sawPlain = SumNodeValues(group, 1, nodeCount)
				end
				-- No power-type curve here, so a timer-driven (secret) recharging node must not disable
				-- the comparison: it is always < 1, so the plain completed count decides over/under.
				if not sawSecret or sawPlain then
					currentValue = nodeSum
					supportsValueComparison = true
				end
				if nodeCount > 1 then
					isNodeMapped = true
					nodes = FillNodeList(barTarget, group, 1, nodeCount)
				end
				countsNodes, holdsLive = barTypeDef.powerType == nil, HoldsNodeCount
				lastNodeFrame = group.nodeCount == nodeCount and GetNodeFrame(group, nodeCount) or nil
			elseif barTypeDef.minMaxMode == "percentage" then
				scalesWithFrame = false
				maxValue = GetPositivePlainNumber(barTypeDef.maxThresholdPercent, 100)
				-- Percentage bars with a maxScale (e.g. Brewmaster Stagger displays 0..maxScale*100%)
				-- position thresholds against the LIVE visible scale, not the slider's absolute max.
				local scale = barSettings and barSettings.maxScale
				if scale ~= nil and scale > 0 then
					maxValue = scale * 100
				end
				-- Opt-in per-bar maximum override (e.g. Coagulating Blood): the bar fills at the
				-- configured max, so thresholds position against it, not the absolute max.
				maxValue = TRB.Functions.Bar:GetCustomBarMaxValue(barSettings, maxValue)
			elseif barTypeDef.minMaxMode == "mana" then
				-- Dedicated mana bar (Shadow/Balance/Elemental): percent-based, 0-100. The bar fills
				-- 0-manaMax, so a percent threshold lines up with the matching fill fraction.
				resourceType = Enum.PowerType.Mana
				maxValue = 100
				scalesWithFrame = false
			end

			-- A custom bar filled by a player power compares through that power's secret-safe curve.
			if barTypeDef.powerType ~= nil then
				resourceType = barTypeDef.powerType
				powerToken = TRB.Functions.Character:GetPowerToken(barTypeDef.powerType) --[[@as string]]
				local liveMax = GetPlainNumber(TRB.Functions.Character:GetAdditionalPowerValues(powerToken).max, 0)
				powerMax = liveMax
				if liveMax > 0 then
					scalesWithFrame = false
					resourceMaxValue = liveMax
					maxValue = TRB.Functions.Bar:GetCustomBarMaxValue(barSettings, liveMax)
				end
			end

			-- Explicit per-definition value scale (e.g. Shield Block 0-8s) overrides the node-count max.
			local minOverride, maxOverride = GetCustomThresholdScaleConfig(barTarget)
			-- A recharge-scaled line already measures in the live recharge length; thresholdMax only sizes its slider.
			if maxOverride ~= nil and not rechargeScaled then
				minValue = minOverride or 0
				-- thresholdScaleFromLiveMax bars (e.g. Ebon Might) keep the live frame max for
				-- positioning/over-under so the line tracks the bar's current scaling (the last-known
				-- buff duration). Only the value SLIDER uses thresholdMax (via GetCustomThresholdScaleConfig
				-- in GetCustomThresholdTargetRange); the runtime scale stays the live bar max.
				if not barTypeDef.thresholdScaleFromLiveMax then
					maxValue = maxOverride
					scalesWithFrame = false
				end
			end

			-- Bars whose frame min/max reads secret (the stack count taints it) cannot use
			-- thresholdScaleFromLiveMax, so they hand over a plain live max instead.
			runtimeMaxFunc = barTypeDef.thresholdRuntimeMaxFunc
			if runtimeMaxFunc ~= nil then
				local liveMax = GetPlainNumber(runtimeMaxFunc(), 0)
				runtimeMax = liveMax
				if liveMax > 0 then
					maxValue = liveMax
					scalesWithFrame = false
				end
			end

			-- Gate this bar's custom thresholds on a live "is this mechanic active?" snapshot
			-- attribute (e.g. hide Ebon Might's lines while the buff is down). contextActive == false
			-- makes UpdateCustomThresholdLines hide the line until the attribute is truthy again.
			if barTypeDef.thresholdActiveAttribute ~= nil then
				contextActive = attributes[barTypeDef.thresholdActiveAttribute] == true
				contextAttribute = barTypeDef.thresholdActiveAttribute
			end
		end
	end

	currentValue = GetPlainNumber(currentValue, 0)
	maxValue = GetPositivePlainNumber(maxValue, 100)
	if maxValue < minValue then
		maxValue = minValue
	end

	-- General over/under fallback for single-node bars with no power-type curve API (resourceType
	-- not a real PowerType enum) that haven't already resolved a comparison above (e.g. Ebon Might,
	-- Stagger, and other custom/percentage bars). Compare the live fill FRACTION against the
	-- threshold fraction so it stays correct regardless of how maxValue was rescaled. Only applies
	-- when the bar's live value is a non-secret number; secret-valued bars keep the static under
	-- color, and multi-node/health/power-type bars are handled by their own paths above.
	if not supportsValueComparison and not isNodeMapped and baseKey ~= "health"
		and type(resourceType) ~= "number" and valueFrame ~= nil and type(valueFrame.GetValue) == "function" then
		if not barRead then
			_, _, rawBarValue, rawBarMax = GetStatusBarValues(valueFrame)
		end
		local scaledValue = ScaleBarValue(rawBarValue, rawBarMax, maxValue)
		if scaledValue ~= nil then
			currentValue = scaledValue
			supportsValueComparison = true
		end
	end

	local info = targetInfoByTarget[barTarget]
	if info == nil then
		info = { scale = 0 }
		targetInfoByTarget[barTarget] = info
	end
	if version == nil or info.settingsVersion ~= version then
		info.usesSecretValue = TRB.Functions.Threshold:BarTargetUsesSecretValue(barTarget, classId, specId)
		info.settingsVersion = version
	end
	-- Everything a line's draw reads but the live value. A line drawn on another scale draws again.
	if info.group ~= group or info.parentFrame ~= parentFrame or info.minValue ~= minValue or info.maxValue ~= maxValue
		or info.resourceMaxValue ~= resourceMaxValue or info.fillDirection ~= fillDirection or info.border ~= border
		or info.resourceType ~= resourceType or info.isNodeMapped ~= isNodeMapped or info.nodeCount ~= nodeCount
		or info.nodeStartIndex ~= nodeStartIndex or info.nodeBounds ~= nodeBounds or info.supportsValueComparison ~= supportsValueComparison
		or info.compressedOverlap ~= compressedOverlap or info.compressedSplit ~= compressedSplit or info.compressedActive ~= compressedActive then
		info.scale = info.scale + 1
	end
	info.key = barTarget
	info.baseKey = baseKey
	info.nodeKey = nodeKey
	info.group = group
	info.parentFrame = parentFrame
	info.valueFrame = valueFrame
	info.currentValue = currentValue or 0
	info.minValue = minValue
	info.maxValue = maxValue
	info.resourceMaxValue = resourceMaxValue
	info.fillDirection = fillDirection
	info.border = border
	info.resourceType = resourceType
	info.isNodeMapped = isNodeMapped
	info.nodes = nodes
	info.nodeCount = nodeCount
	info.nodeStartIndex = nodeStartIndex
	info.nodeBounds = nodeBounds
	info.supportsValueComparison = supportsValueComparison
	info.contextActive = contextActive
	info.compressedOverlap = compressedOverlap
	info.compressedSplit = compressedSplit
	info.compressedActive = compressedActive
	info.pass = pass
	info.keptKey = keptKey
	info.resourceKey = resourceKey
	info.liveResource = TRB.Data[resourceKey]
	info.maxKey = maxKey
	info.liveMax = TRB.Data.character[maxKey]
	info.contextAttribute = contextAttribute
	info.contextState = attributes[contextAttribute]
	info.countAttribute = countAttribute
	info.countsNodes = countsNodes and not info.usesSecretValue
	info.groupNodeCount = group.nodeCount
	info.lastNodeFrame = lastNodeFrame
	info.learnedVersion = learnedVersion
	-- A bar a curve or a fixed color paints has nothing to read again, unless its lines go by its own maximum.
	local comparesFrame = type(resourceType) ~= "number"
	if holdsLive == HoldsBarValue and not scalesWithFrame and (info.usesSecretValue or not comparesFrame) then
		holdsLive = nil
	end
	info.scalesWithFrame, info.frameMax = scalesWithFrame, frameMax
	info.comparesFrame = comparesFrame
	info.comparesCount = comparesCount
	info.countMax = countMax
	info.rechargeFunc, info.rechargeIndex, info.rechargeOffset, info.rechargeDuration = rechargeFunc, rechargeIndex, rechargeOffset, rechargeDuration
	info.powerToken, info.powerMax, info.runtimeMaxFunc, info.runtimeMax = powerToken, powerMax, runtimeMaxFunc, runtimeMax
	info.holdsLive = holdsLive
	-- The next pass reads the live value once more, and later ones only after a write.
	info.valueEpoch = nil
	info.heldVersion = keptKey ~= nil and version or nil
	return info
end

---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barTarget string
---@param barGroups table<string, TRB.Classes.BarGroup>?
---@param classId integer?
---@param specId integer?
---@return number minValue
---@return number maxValue
function TRB.Functions.Threshold:GetCustomThresholdTargetRange(settings, barTarget, barGroups, classId, specId)
	if settings == nil or barTarget == nil then
		return 0, 100
	end

	if classId == nil and TRB.Data.character ~= nil then
		classId = TRB.Data.character.classId
	end
	if specId == nil and TRB.Data.character ~= nil then
		specId = TRB.Data.character.specId
	end

	if barGroups ~= nil then
		local targetInfo = TRB.Functions.Threshold:GetCustomThresholdTargetInfo(settings, barGroups, barTarget, classId, specId)
		if targetInfo ~= nil then
			return targetInfo.minValue or 0, targetInfo.maxValue or 100
		end
	end

	local baseKey, nodeKey = ParseBarTarget(barTarget)
	if baseKey == "primary" then
		-- Druid form sub-target: each resource has a fixed display scale (raw 0-max, or 0-100% for Mana).
		local sub = FindContextSubTarget(classId, specId, "primary", nodeKey, settings)
		if sub ~= nil then
			return 0, GetPositivePlainNumber(sub.max, 100)
		end
		-- Mana primary (healer specs) is percent-based, matching the live 0-100 scale.
		if IsPercentScaleTarget(classId, specId, "primary", nil) then
			return 0, 100
		end
		-- Options-panel fallback (no live barGroups): use the spec's DEFINED maximum
		-- resource constant (settings.maxResource.value, e.g. SHADOW_MAX_INSANITY = 150)
		-- so a threshold can be configured up to the spec's maximum possible resource,
		-- independent of the current character's live max. Runtime positioning still
		-- uses the live current max via GetCustomThresholdTargetInfo.
		local definedMax = settings.maxResource and GetPlainNumber(settings.maxResource.value, 0) or 0
		if definedMax <= 0 then
			definedMax = GetPrimaryBarMaxValue(settings, 100)
		end
		return 0, GetPositivePlainNumber(definedMax, 100)
	elseif baseKey == "secondary" then
		local sub = FindContextSubTarget(classId, specId, "secondary", nodeKey, settings)
		if sub ~= nil then
			return 0, GetPositivePlainNumber(sub.max, 100)
		end
		-- Use the VISIBLE node count (one per displayed shard/point), not the raw resource
		-- max which can be fragment-scaled (e.g. Destruction Warlock = 50 fragments / 5 nodes).
		local config = TRB.Functions.Character:GetSpecBarGroupConfig(classId, specId)
		local nodes = config and config.secondary and config.secondary.maxNodes
		if nodes ~= nil then
			return 0, GetPositivePlainNumber(nodes, 5)
		end
		return 0, GetPositivePlainNumber(TRB.Data.character and TRB.Data.character.maxResource2, 5)
	elseif baseKey == "health" then
		return 0, 100
	elseif settings.bars and settings.bars[baseKey] then
		local barTypeDef = GetBarTypeDefinition(baseKey)
		if barTypeDef ~= nil then
			-- Explicit per-definition slider scale (e.g. Shield Block 0-8s) overrides the node-count range.
			local minOverride, maxOverride = GetCustomThresholdScaleConfig(barTarget)
			if maxOverride ~= nil then
				return minOverride or 0, GetPositivePlainNumber(maxOverride, 100)
			end
			if barTypeDef.isAmalgamation and nodeKey ~= nil then
				local colorSettings = barTypeDef:GetColors(settings)
				local _, runCount = GetAmalgamationNodeRun(barTypeDef, colorSettings, nodeKey)
				return 0, GetPositivePlainNumber(runCount, 1)
			elseif barTypeDef.isMultiNode then
				return 0, GetPositivePlainNumber(barTypeDef.maxNodes, 1)
			elseif barTypeDef.minMaxMode == "percentage" then
				local percentMax = GetPositivePlainNumber(barTypeDef.maxThresholdPercent, 100)
				return 0, TRB.Functions.Bar:GetCustomBarMaxValue(settings.bars[baseKey], percentMax)
			end
		end
	end

	return 0, 100
end

---Resolves a custom threshold's stored value to an absolute resource value, honoring valueMode.
---In "offset" mode the stored value is an offset from the bar's maximum (e.g. -10 => max - 10).
---Returns the raw resolved value WITHOUT clamping so callers keep their own range checks.
---@param customThreshold TRB.Classes.Settings.CustomThresholdLine
---@param maxValue number
---@return number
function TRB.Functions.Threshold:GetEffectiveCustomThresholdValue(customThreshold, maxValue)
	local v = customThreshold.value or 0
	if (customThreshold.valueMode or "absolute") == "offset" then
		v = maxValue + v
	end
	return v
end

---@param threshold TRB.Classes.ThresholdFrame
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param targetInfo table
function TRB.Functions.Threshold:ResetCustomThresholdLine(threshold, settings, targetInfo)
	if threshold == nil or settings == nil or targetInfo == nil then
		return
	end

	local effectiveWidth = targetInfo.parentFrame:GetWidth()
	local effectiveHeight = targetInfo.parentFrame:GetHeight()
	local borderSubtraction = 0
	if not settings.thresholds.properties.overlapBorder then
		borderSubtraction = (targetInfo.border or 0) * 2
	end

	SetThresholdLineDimensions(threshold, targetInfo.fillDirection, effectiveWidth, effectiveHeight, settings.thresholds.properties.width, borderSubtraction)
	threshold.lineThickness = settings.thresholds.properties.width
	threshold.texture = threshold.texture or threshold:CreateTexture(nil, "OVERLAY")
	threshold.texture:SetAllPoints(threshold)
	threshold.texture.trbExtendLow = nil
	threshold:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase - TRB.Data.constants.frameLevels.thresholdOffsetLine)
	threshold:SetFrameStrata(TRB.Data.settings.core.strata.level)
	threshold:Hide()
	threshold.trbShown = false
	threshold.hasIcon = true

	threshold.icon = threshold.icon or CreateFrame("Frame", nil, threshold, "BackdropTemplate")
	threshold.icon:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase - TRB.Data.constants.frameLevels.thresholdOffsetIcon)
	threshold.icon:SetFrameStrata(TRB.Data.settings.core.strata.level)
	threshold.icon.texture = threshold.icon.texture or threshold.icon:CreateTexture(nil, "BACKGROUND")
	threshold.icon.texture:SetAllPoints(threshold.icon)
	threshold.icon.cooldown = threshold.icon.cooldown or CreateFrame("Cooldown", nil, threshold.icon, "CooldownFrameTemplate")
	threshold.icon.cooldown:SetAllPoints(threshold.icon)
	threshold.icon.cooldown:SetFrameLevel(TRB.Data.constants.frameLevels.thresholdBase - TRB.Data.constants.frameLevels.thresholdOffsetCooldown)
	threshold.icon.cooldown:SetFrameStrata(TRB.Data.settings.core.strata.level)
	SetIconCooldown(threshold.icon, 0, 0)

	SetThresholdIconSizeAndPosition(settings, threshold, targetInfo.fillDirection)
	TRB.Functions.Color:SetThresholdColor(threshold, settings.colors.threshold.over.color, true)
end

-- inv-misc-questionmark, for a custom line whose icon is unset or doesn't resolve.
local missingIconTexture = 134400

---@param customThreshold TRB.Classes.Settings.CustomThresholdLine
---@return string|number?
function TRB.Functions.Threshold:GetCustomThresholdIconTexture(customThreshold)
	if customThreshold == nil then
		return nil
	end

	-- "none" means the threshold has no icon at all; never resolve a texture.
	if customThreshold.iconSourceType == "none" then
		return nil
	end

	if customThreshold.iconTexture ~= nil then
		return customThreshold.iconTexture
	end

	local sourceId = tonumber(customThreshold.iconSourceId) or 0
	if sourceId <= 0 then
		-- A non-"none" source type with an unset/zero ID still wants an icon shown: fall back to
		-- the "missing icon" question mark rather than hiding it. Only "none" (handled above)
		-- suppresses the icon entirely.
		return missingIconTexture
	end

	local texture = nil
	if customThreshold.iconSourceType == "item" then
		texture = C_Item.GetItemIconByID(sourceId)
	elseif customThreshold.iconSourceType == "icon" then
		-- "icon" uses the ID directly as a texture/file ID.
		texture = sourceId
	else
		texture = C_Spell.GetSpellTexture(sourceId)
	end

	-- A source ID was provided but no texture resolved (e.g. the spell or item matching that
	-- ID doesn't exist). Fall back to the "missing icon" question mark so the user still sees
	-- an icon for an enabled threshold instead of an empty box.
	if texture == nil then
		texture = missingIconTexture
	end

	return texture
end

---Evaluates a custom threshold's value-based ColorCurve against the SECRET resource
---for its target bar and applies the result to the line color and the icon
---desaturation vertex color, using the SAME canonical curve setters that spell
---thresholds use (`SetThresholdColorFromCurve` / `SetIconVertexColorFromCurve`).
---
---This is how the tried-and-true "no easy usable check" thresholds (e.g. Warrior
---`Execute (maximum)`) avoid the secret-value problem: the under/over decision is made
---INSIDE WoW's percent API (`UnitPowerPercent` / `UnitHealthPercent`) against the secret
---resource and baked into the returned color object — Lua never compares the secret, so
---the line color and the icon saturation always agree.
---@param threshold TRB.Classes.ThresholdFrame # The custom threshold frame
---@param targetInfo table # Target info (resourceType / key drive which percent API to use)
---@param thresholdCurve table # The line ColorCurve from BuildThresholdValueCurve (under->over)
---@param iconCurve table? # The icon ColorCurve from BuildThresholdValueCurve (gray->white)
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param thresholdOverrides table? # Per-threshold overrides (for per-threshold desaturated flag)
---@return boolean applied # True if a curve color was applied; false to fall back to static color
function TRB.Functions.Threshold:ApplyCustomThresholdCurveColor(threshold, targetInfo, thresholdCurve, iconCurve, settings, thresholdOverrides)
	if threshold == nil or thresholdCurve == nil or targetInfo == nil then
		return false
	end

	local colorResult = EvaluateTargetCurve(targetInfo, thresholdCurve)
	if colorResult == nil then
		return false
	end

	TRB.Functions.Color:SetThresholdColorFromCurve(threshold, colorResult)

	-- Icon desaturation mimic: the icon vertex color follows a gray->white curve so the
	-- icon "lights up" at exactly the same point the line flips to the over color.
	if threshold.icon ~= nil and threshold.icon.texture ~= nil then
		local effectiveDesaturated = settings.thresholds.icons.desaturated
		if thresholdOverrides and thresholdOverrides.icon and thresholdOverrides.icon.enabled and thresholdOverrides.icon.desaturated ~= nil then
			effectiveDesaturated = thresholdOverrides.icon.desaturated
		end

		-- Never use SetDesaturated for curve-driven thresholds; it can't read secret values.
		SetIconDesaturated(threshold.icon.texture, false)
		if effectiveDesaturated == true and iconCurve ~= nil then
			local iconColorResult = EvaluateTargetCurve(targetInfo, iconCurve)
			if iconColorResult ~= nil then
				TRB.Functions.Color:SetIconVertexColorFromCurve(threshold, iconColorResult)
			else
				SetIconVertexWhite(threshold.icon.texture)
			end
		else
			SetIconVertexWhite(threshold.icon.texture)
		end
	end

	return true
end

local customThresholdSpellShims = {}
local function CustomThresholdAlwaysInRange() return true end
local function CustomThresholdNeverWithoutTarget() return false end

---Builds a lightweight spell-like shim so custom threshold lines can be rendered
---through the SAME canonical threshold functions (`AdjustThresholdDisplay` /
---`SetThresholdIcon` / `ResolveThresholdCurveColors`) that spell thresholds use. This
---guarantees identical over/under color, icon, desaturation, and frame-level behavior
---with zero parallel logic.
---@param customThreshold TRB.Classes.Settings.CustomThresholdLine
---@param settingKey string Dictionary key (e.g. "custom:<guid>") used for override lookup
---@return table
local function BuildCustomThresholdSpellShim(customThreshold, settingKey)
	-- One shim per key, reused on every draw; only the texture can change between calls.
	local shim = customThresholdSpellShims[settingKey]
	if shim == nil then
		shim = {
			settingKey = settingKey,
			hasCooldown = false,
			isSnowflake = false,
			GetIsSpellInRange = CustomThresholdAlwaysInRange,
			HasNoValidTarget = CustomThresholdNeverWithoutTarget,
		}
		customThresholdSpellShims[settingKey] = shim
	end
	-- The options panel edits the line table in place, so its icon fields are the texture's only inputs.
	local sourceType = customThreshold.iconSourceType
	local sourceId = customThreshold.iconSourceId
	local iconTexture = customThreshold.iconTexture
	if shim.textureResolved ~= true or shim.textureSourceType ~= sourceType or shim.textureSourceId ~= sourceId
		or shim.textureOverride ~= iconTexture then
		local texture = TRB.Functions.Threshold:GetCustomThresholdIconTexture(customThreshold)
		shim.texture = texture
		shim.textureSourceType = sourceType
		shim.textureSourceId = sourceId
		shim.textureOverride = iconTexture
		-- For an ID, the question mark may stand in for a texture the client hasn't loaded yet, so it resolves again next tick.
		shim.textureResolved = texture ~= missingIconTexture or iconTexture ~= nil or (tonumber(sourceId) or 0) <= 0
	end
	return shim
end

---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param targetInfo table
---@param guid string
---@param frameKey string? # targetInfo.key .. "_" .. guid, when the caller already has it
---@return TRB.Classes.ThresholdFrame
function TRB.Functions.Threshold:GetOrCreateCustomThresholdFrame(settings, targetInfo, guid, frameKey)
	TRB.Frames.customThresholds = TRB.Frames.customThresholds or {}
	frameKey = frameKey or (targetInfo.key .. "_" .. guid)
	local threshold = TRB.Frames.customThresholds[frameKey]
	-- Only reset the line when the frame is first created or re-parented (target bar
	-- changed). Resetting every frame is wrong: ResetCustomThresholdLine forces the icon
	-- back to GLOBAL size/position/border via SetThresholdIconSizeAndPosition without
	-- touching the cache, so the cache-driven SetThresholdIcon then skips re-applying the
	-- per-threshold icon overrides (cache already equals the override) and the icon is left
	-- stuck at the global values. The canonical threshold path likewise only resets lines
	-- during RedrawThresholdLines, never on per-frame updates.
	local needsReset = false
	if threshold == nil then
		threshold = CreateFrame("Frame", nil, targetInfo.parentFrame, "BackdropTemplate") --[[@as TRB.Classes.ThresholdFrame]]
		TRB.Frames.customThresholds[frameKey] = threshold
		needsReset = true
	elseif threshold:GetParent() ~= targetInfo.parentFrame then
		threshold:SetParent(targetInfo.parentFrame)
		threshold:ClearAllPoints()
		needsReset = true
		-- The reposition cache compares value/maxResource/effectiveSize/fillDirection to skip
		-- redundant SetPoint calls. When the line moves to a different node frame (e.g. a
		-- node-mapped value crossing a node boundary) those numbers can match the previous
		-- node, leaving the freshly re-parented line unanchored. Drop the cache entry so the
		-- next RepositionThresholdCustomBar re-anchors against the new parent.
		if TRB.Data.cache and TRB.Data.cache.values and TRB.Data.cache.values.threshold then
			TRB.Data.cache.values.threshold[frameKey] = nil
		end
	end

	if needsReset then
		TRB.Functions.Threshold:ResetCustomThresholdLine(threshold, settings, targetInfo)
	end
	return threshold
end

---@param activeFrameKeys table<string, boolean>
function TRB.Functions.Threshold:HideInactiveCustomThresholdFrames(activeFrameKeys)
	if TRB.Frames.customThresholds == nil then
		return
	end

	for frameKey, threshold in pairs(TRB.Frames.customThresholds) do
		if not activeFrameKeys[frameKey] and not threshold.trbInactive then
			threshold.trbInactive = true
			SetLineShown(threshold, false)
			if threshold.icon then
				threshold.icon:Hide()
				-- Keep the icon-shown cache in sync with the manual Hide above. Without this,
				-- SetThresholdIcon sees a stale `iconShown == true` when the threshold is
				-- re-enabled and skips re-showing the icon until the cache is invalidated by a
				-- manual icon toggle.
				local cache = TRB.Data.cache.values.threshold[frameKey]
				if cache ~= nil then
					cache.iconShown = false
				end
				UntrackIconLayout(threshold, cache)
			end
		end
	end
end

-- Reused per-tick scratch (HideInactiveCustomThresholdFrames only reads it) and the guid ->
-- namespaced dictionary key memo (guids are stable strings).
local activeFrameKeysScratch = {}
local customThresholdKeyByGuid = {}
-- Stamps each UpdateCustomThresholdLines run, so lines on one target share its resolve.
local customThresholdPass = 0

-- A line's own no-target choice as a number; anything else follows the shared setting.
local noTargetModes = { show = 1, hideCombat = 2, hideAlways = 3 }

---@param dictEntry table?
---@return integer # 0 for the shared setting
local function GetNoTargetMode(dictEntry)
	local lineBehavior = dictEntry ~= nil and dictEntry.behavior or nil
	return lineBehavior ~= nil and noTargetModes[lineBehavior.noTarget] or 0
end

---@param mode integer # From GetNoTargetMode
---@param inCombat boolean
---@param sharedHides boolean # Whether the shared setting hides right now
---@return boolean
local function HidesInNoTargetMode(mode, inCombat, sharedHides)
	if mode == 1 then
		return false
	elseif mode == 2 then
		return inCombat
	elseif mode == 3 then
		return true
	end
	return sharedHides
end

---@param behavior table?
---@param inCombat boolean
---@return boolean
local function SharedHidesWithoutTarget(behavior, inCombat)
	local shared = behavior ~= nil and behavior.hideNoTarget or nil
	return shared ~= nil and shared.enabled == true and (inCombat or shared.outOfCombat == true)
end

---What the lines drawn with one settings table share, kept until a settings edit, a redraw, or combat changes it.
---@class TRB.Classes.ThresholdDisplayPass
---@field public settings TRB.Classes.Settings.SpecializationSettingsBase
---@field public version integer # New with every read, and never the same on two passes
---@field public epoch integer # The settings edit epoch it was read in
---@field public generation integer
---@field public inCombat boolean?
---@field public thresholds table # settings.thresholds and settings.colors as read, which a profile or Use Global change replaces
---@field public colors table
---@field public frameLevels table<string, integer>
---@field public dictionary table<string, table>
---@field public sharedHidesNoTarget boolean
---@field public showsOutOfRange boolean?
---@field public ownOutOfRange boolean? # Whether a line's own Out of Range choice counts while the shared one is off
---@field public lineWidth number
---@field public overlapBorder boolean?
---@field public desaturated boolean?
---@field public layoutActive boolean # Whether When Threshold Icons Overlap moves or hides icons
---@field public overColor string?
---@field public underColor string?
---@field public unusableColor string?

-- By settings table: a form draws with another specialization's.
---@type table<TRB.Classes.Settings.SpecializationSettingsBase, TRB.Classes.ThresholdDisplayPass>
local displayPasses = {}
---@type TRB.Classes.ThresholdDisplayPass?
local displayPass = nil
local passVersion = 0
-- Moved by RedrawThresholdLines, where every threshold edit lands, so one made with the options window closed counts too.
local passGeneration = 0

---Starts a display pass for one settings table, reading what its lines share again only when that can have changed.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@return TRB.Classes.ThresholdDisplayPass
function TRB.Functions.Threshold:BeginDisplayPass(settings)
	local pass = displayPasses[settings]
	if pass == nil then
		---@diagnostic disable-next-line: missing-fields
		pass = {}
		pass.settings = settings
		displayPasses[settings] = pass
	end
	displayPass = pass
	local epoch = TRB.Data.editEpoch or TRB.Functions.Settings:GetEditEpoch()
	local inCombat = TRB.Data.character.inCombat
	local thresholds, colors = settings.thresholds --[[@as table]], settings.colors --[[@as table]]
	if pass.epoch ~= epoch or pass.inCombat ~= inCombat or pass.generation ~= passGeneration
		or pass.thresholds ~= thresholds or pass.colors ~= colors then
		pass.epoch, pass.inCombat, pass.generation = epoch, inCombat, passGeneration
		pass.thresholds, pass.colors = thresholds, colors
		pass.frameLevels = TRB.Data.constants.frameLevels
		pass.dictionary = thresholds.thresholdDictionary
		pass.sharedHidesNoTarget = SharedHidesWithoutTarget(thresholds.behavior, inCombat)
		pass.showsOutOfRange = inCombat and self:ShouldShowOutOfRangeThresholds(settings)
		pass.ownOutOfRange = inCombat and colors.threshold.outOfRange ~= nil
		pass.lineWidth = thresholds.properties.width
		pass.overlapBorder = thresholds.properties.overlapBorder
		pass.desaturated = thresholds.icons.desaturated
		pass.layoutActive = IsIconLayoutActive(settings)
		local over, under, unusable = colors.threshold.over, colors.threshold.under, colors.threshold.unusable
		pass.overColor = over ~= nil and over.color or nil
		pass.underColor = under ~= nil and under.color or nil
		pass.unusableColor = unusable ~= nil and unusable.color or nil
		passVersion = passVersion + 1
		pass.version = passVersion
	end
	return pass
end

---Resolves the answers a line reads from its own settings alone, kept in its display cache until that is wiped.
---@param cache table
---@param pass table
---@param dictEntry table
---@param thresholdOverrides table?
---@return table
local function BuildLinePlan(cache, pass, dictEntry, thresholdOverrides)
	local plan = cache.plan
	if plan == nil then
		plan = {}
		cache.plan = plan
	end
	plan.epoch = pass.epoch
	plan.dictEntry = dictEntry
	plan.overrides = thresholdOverrides

	plan.noTarget = GetNoTargetMode(dictEntry)

	local colorOverrides = nil
	if thresholdOverrides ~= nil then
		colorOverrides = thresholdOverrides.colors
	end
	plan.hasColors = colorOverrides ~= nil
	plan.isStatic = false
	plan.staticColor = nil
	plan.mayHide = false
	plan.unusableHidden, plan.unusableColor = false, nil
	plan.overHidden, plan.overColor = false, nil
	plan.underHidden, plan.underColor = false, nil
	plan.oorMode = "shared"
	plan.oorOverride = nil
	if colorOverrides ~= nil then
		local isStatic = colorOverrides.colorMode == "static"
		plan.isStatic = isStatic
		if isStatic then
			local staticColor = colorOverrides.staticColor
			if staticColor ~= nil and staticColor.color ~= nil then
				plan.staticColor = staticColor.color
			end
		end
		local unusableMode = GetMode(colorOverrides.unusable)
		local overMode = GetMode(colorOverrides.over)
		local underMode = GetMode(colorOverrides.under)
		plan.mayHide = not isStatic and (underMode == "hidden" or overMode == "hidden")
		plan.unusableHidden = unusableMode == "hidden"
		plan.unusableColor = unusableMode == "override" and colorOverrides.unusable and colorOverrides.unusable.color or nil
		plan.overHidden = overMode == "hidden"
		plan.overColor = overMode == "override" and colorOverrides.over and colorOverrides.over.color or nil
		plan.underHidden = underMode == "hidden"
		plan.underColor = underMode == "override" and colorOverrides.under and colorOverrides.under.color or nil
		local outOfRangeOverride = colorOverrides.outOfRange
		if outOfRangeOverride ~= nil then
			plan.oorMode = GetOorMode(outOfRangeOverride)
			plan.oorOverride = outOfRangeOverride
		end
	end

	plan.lineWidth = nil
	plan.hasOverlapBorder = false
	plan.overlapBorder = nil
	plan.hasDesaturated = false
	plan.desaturated = nil
	if thresholdOverrides ~= nil then
		local lineOverride = thresholdOverrides.line
		if lineOverride and lineOverride.enabled then
			plan.lineWidth = lineOverride.width or nil
			if lineOverride.overlapBorder ~= nil then
				plan.hasOverlapBorder = true
				plan.overlapBorder = lineOverride.overlapBorder
			end
		end
		local iconOverride = thresholdOverrides.icon
		if iconOverride and iconOverride.enabled and iconOverride.desaturated ~= nil then
			plan.hasDesaturated = true
			plan.desaturated = iconOverride.desaturated
		end
	end
	return plan
end

---Readies a line that a class places and colors itself: gives it its own width, and reads what decides whether it shows.
---@param spell TRB.Classes.SpellThreshold
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@return boolean # Whether the rule for having no target lets the line show
---@return boolean # Whether it is in Static color mode
---@return string? # The color it always has there
function TRB.Functions.Threshold:PrepareClassLine(spell, settings)
	local pass, key = self:BeginDisplayPass(settings), spell.settingKey
	local dictEntry, cache = pass.dictionary[key], GetThresholdCache(key)
	local plan = cache.plan
	if plan == nil or plan.epoch ~= pass.epoch or plan.dictEntry ~= dictEntry or plan.overrides ~= dictEntry then
		plan = BuildLinePlan(cache, pass, dictEntry, dictEntry)
	end
	cache.lineThickness = plan.lineWidth or pass.lineWidth
	if plan.hasOverlapBorder then
		cache.overlapBorder = plan.overlapBorder
	else
		cache.overlapBorder = pass.overlapBorder
	end
	local isHidden = HidesInNoTargetMode(plan.noTarget, pass.inCombat, pass.sharedHidesNoTarget) and spell:HasNoValidTarget()
	return not isHidden, plan.isStatic, plan.staticColor
end

---What a custom line's last draw read. While all of it holds, the line is left alone.
---@class TRB.Classes.CustomThresholdRecord
---@field public frameKey string
---@field public version integer? # The display pass version it was drawn with; nil when nothing recorded can stand for the draw
---@field public line TRB.Classes.Settings.CustomThresholdLine
---@field public overrides table
---@field public cache table # The line's display cache
---@field public scale integer # The target's scale
---@field public frame TRB.Classes.ThresholdFrame
---@field public nodeIndex integer? # Its node in the target's run, when it sits inside one
---@field public host Frame # The bar or node the line sits on
---@field public width number
---@field public height number
---@field public value number
---@field public isActive boolean # Whether the line falls on a part of its bar that shows right now
---@field public isShown boolean?
---@field public isOver boolean? # Which side of the line its bar's plain value was on; nil when nothing compared them
---@field public isIconMissing boolean # Whether a question mark stands in for an icon the client may still load
---@field public lineCurve LuaColorCurveObject? # Set while a curve colors the line
---@field public iconCurve LuaColorCurveObject?
---@field public curveVersion integer?

-- By target, then by dictionary key.
---@type table<string, table<string, TRB.Classes.CustomThresholdRecord>>
local customLineRecords = {}

---Moves whenever a curve on this target may give another color.
---@param targetInfo table
---@return integer
local function GetTargetCurveVersion(targetInfo)
	local CurveMemo = TRB.Functions.CurveMemo
	return targetInfo.key == "health" and CurveMemo.healthVersion or CurveMemo.powerVersion
end

---Whether a custom line still shows what a new draw would. A line whose resource alone moved only has its curve
---evaluated again.
---@param record TRB.Classes.CustomThresholdRecord
---@param pass TRB.Classes.ThresholdDisplayPass
---@param customThreshold TRB.Classes.Settings.CustomThresholdLine
---@param thresholdOverrides table
---@param targetInfo table
---@return boolean
local function IsCustomLineHeld(record, pass, customThreshold, thresholdOverrides, targetInfo)
	local cache, threshold = record.cache, record.frame
	if record.version ~= pass.version or record.scale ~= targetInfo.scale or record.line ~= customThreshold
		or record.overrides ~= thresholdOverrides or cache ~= TRB.Data.cache.values.threshold[record.frameKey]
		or threshold.trbShown ~= record.isShown then
		return false
	end
	local isOver = record.isOver
	if isOver ~= nil and isOver ~= (targetInfo.currentValue >= record.value) then
		return false
	end
	local nodeIndex, host = record.nodeIndex, record.host
	if nodeIndex ~= nil and targetInfo.nodes[nodeIndex] ~= host then
		return false
	end
	-- The overlap layout hands a line's levels back by clearing frameLevel.
	if record.isShown and (cache.frameLevel == nil or host:GetWidth() ~= record.width or host:GetHeight() ~= record.height) then
		return false
	end
	if record.isIconMissing and TRB.Functions.Threshold:GetCustomThresholdIconTexture(customThreshold) ~= missingIconTexture then
		return false
	end
	if record.lineCurve ~= nil then
		local curveVersion = GetTargetCurveVersion(targetInfo)
		if record.curveVersion ~= curveVersion then
			record.curveVersion = curveVersion
			return TRB.Functions.Threshold:ApplyCustomThresholdCurveColor(threshold, targetInfo, record.lineCurve, record.iconCurve, pass.settings, thresholdOverrides)
		end
	end
	return true
end

---Draws a custom line through the same functions spell thresholds use, and records what the draw read.
---@param record TRB.Classes.CustomThresholdRecord
---@param pass TRB.Classes.ThresholdDisplayPass
---@param customThreshold TRB.Classes.Settings.CustomThresholdLine
---@param customThresholdKey string
---@param thresholdOverrides table
---@param targetInfo table
local function DrawCustomLine(record, pass, customThreshold, customThresholdKey, thresholdOverrides, targetInfo)
	local Threshold = TRB.Functions.Threshold
	local settings = pass.settings
	local frameKey = record.frameKey
	local maxValue = targetInfo.maxValue or 100
	-- Above maxValue when a max override shortens the bar; lines resolved past maxValue stay hidden.
	local resourceMax = targetInfo.resourceMaxValue or maxValue
	local thresholdValue = math.max(targetInfo.minValue or 0, Threshold:GetEffectiveCustomThresholdValue(customThreshold, resourceMax))
	local inRange = thresholdValue <= maxValue
	-- Compressed Maelstrom Weapon: stacks 6-10 share the nodes of 1-5, so only the active layer's lines show.
	if targetInfo.compressedOverlap and (thresholdValue > targetInfo.compressedSplit) ~= targetInfo.compressedActive then
		inRange = false
	end
	-- Other lines on this target share its record, so a node-mapped line restores the parent once done.
	local targetParent = targetInfo.parentFrame

	-- Placed along the whole bar, or inside the node it falls in: 3 is the end of node 3, and 3.5 is halfway through node 4.
	local positionValue = thresholdValue
	local positionMax = maxValue
	record.nodeIndex = nil
	if targetInfo.isNodeMapped and targetInfo.nodes ~= nil and targetInfo.nodeCount > 0 then
		local n = targetInfo.nodeCount
		-- In nodes, from 0 to n: the value itself where one node is one unit.
		local mappedValue = thresholdValue
		if targetInfo.compressedOverlap then
			-- Stacks 6-10 fold back onto nodes 1-5.
			mappedValue = thresholdValue > targetInfo.compressedSplit
				and (thresholdValue - targetInfo.compressedSplit) or thresholdValue
		elseif targetInfo.nodeBounds ~= nil then
			mappedValue = MapValueToNodeBounds(targetInfo.nodeBounds, n, thresholdValue)
		elseif maxValue > 0 then
			mappedValue = (thresholdValue / maxValue) * n
		end
		local floorV = math.floor(mappedValue)
		local nodeIndex, fraction
		if mappedValue <= 0 then
			nodeIndex, fraction = 1, 0
		elseif mappedValue >= n then
			nodeIndex, fraction = n, 1
		elseif mappedValue == floorV then
			nodeIndex, fraction = floorV, 1
		else
			nodeIndex, fraction = floorV + 1, mappedValue - floorV
		end
		local nodeFrame = targetInfo.nodes[nodeIndex]
		if nodeFrame ~= nil then
			record.nodeIndex = nodeIndex
			targetInfo.parentFrame = nodeFrame
			positionValue = fraction
			positionMax = 1
		end
	end
	local host = targetInfo.parentFrame
	local threshold = Threshold:GetOrCreateCustomThresholdFrame(settings, targetInfo, customThresholdKey, frameKey)
	threshold.trbInactive = nil

	local lineThickness = settings.thresholds.properties.width
	local overlapBorder = settings.thresholds.properties.overlapBorder
	if thresholdOverrides.line and thresholdOverrides.line.enabled then
		lineThickness = thresholdOverrides.line.width or lineThickness
		if thresholdOverrides.line.overlapBorder ~= nil then
			overlapBorder = thresholdOverrides.line.overlapBorder
		end
	end

	-- The resource may be secret, so a step curve inside the percent API picks the line's and the icon's color together.
	local spellShim = BuildCustomThresholdSpellShim(customThreshold, customThresholdKey)
	local underColor, overColor = Threshold:ResolveThresholdCurveColors(spellShim, settings)
	-- UnitPowerPercent measures against the live maximum, not the shown range.
	local thresholdCurve = TRB.Functions.Color:BuildThresholdValueCurve(thresholdValue, resourceMax, underColor, overColor)
	local iconCurve = TRB.Functions.Color:BuildThresholdValueCurve(thresholdValue, resourceMax, "FF808080", "FFFFFFFF")
	local curveApplied = Threshold:ApplyCustomThresholdCurveColor(threshold, targetInfo, thresholdCurve, iconCurve, settings, thresholdOverrides)

	-- A nil color leaves the curve's line and icon colors alone. A bar with no percent API compares its plain count instead.
	local thresholdColor = nil
	local isOver = nil
	local frameLevel = TRB.Data.constants.frameLevels.thresholdOver
	if not curveApplied then
		if targetInfo.usesSecretValue then
			-- The count is secret in combat but plain out of it, so these lines always draw as over, or the icon would flip on login.
			thresholdColor = settings.colors.threshold.over.color
		elseif targetInfo.supportsValueComparison then
			if targetInfo.holdsLive == HoldsNodeCount and not targetInfo.countsNodes and targetInfo.countAttribute == nil then
				-- No pass keeps this count up while a curve colors the bar's lines.
				targetInfo.currentValue = SumNodeValues(targetInfo.group, targetInfo.nodeStartIndex, targetInfo.nodeCount)
			end
			isOver = targetInfo.currentValue >= thresholdValue
			frameLevel = isOver and TRB.Data.constants.frameLevels.thresholdOver
				or TRB.Data.constants.frameLevels.thresholdUnder
			thresholdColor = isOver and settings.colors.threshold.over.color
				or settings.colors.threshold.under.color
		else
			thresholdColor = underColor
		end
	end

	local showThreshold = Threshold:AdjustThresholdDisplay(
		spellShim,
		frameKey,
		threshold,
		inRange,
		frameLevel,
		customThresholdPairOffsets[GetIconPriorityTier(thresholdOverrides.icon)],
		thresholdColor,
		nil,
		settings,
		thresholdOverrides,
		nil,
		targetInfo.fillDirection
	)
	Threshold:RepositionThresholdCustomBar(
		frameKey,
		threshold,
		showThreshold,
		host,
		positionValue,
		positionMax,
		nil,
		targetInfo.border,
		true,
		targetInfo.fillDirection,
		lineThickness,
		overlapBorder
	)
	if pass.layoutActive then
		TrackIconLayout(threshold, host, frameKey, showThreshold, thresholdOverrides.icon)
	elseif threshold.trbIconLayout ~= nil then
		ReleaseIconLayout(threshold)
	end
	targetInfo.parentFrame = targetParent

	record.isActive = inRange
	-- A curve that gave no color is asked for again on the next pass, with the bar's count read for it.
	if not curveApplied and (targetInfo.key == "health" or type(targetInfo.resourceType) == "number") then
		record.version = nil
		targetInfo.heldVersion = nil
		return
	end
	record.version, record.scale = pass.version, targetInfo.scale
	record.line, record.overrides = customThreshold, thresholdOverrides
	record.cache, record.frame, record.isShown = GetThresholdCache(frameKey), threshold, threshold.trbShown
	record.host, record.width, record.height = host, host:GetWidth(), host:GetHeight()
	record.value, record.isOver, record.isIconMissing = thresholdValue, isOver, not spellShim.textureResolved
	record.lineCurve = curveApplied and thresholdCurve or nil
	record.iconCurve = iconCurve
	record.curveVersion = GetTargetCurveVersion(targetInfo)
end

---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>?
function TRB.Functions.Threshold:UpdateCustomThresholdLines(settings, barGroups)
	local activeFrameKeys = activeFrameKeysScratch
	wipe(activeFrameKeys)
	customThresholdPass = customThresholdPass + 1
	if settings == nil or settings.thresholds == nil or settings.thresholds.customThresholds == nil or barGroups == nil then
		TRB.Functions.Threshold:HideInactiveCustomThresholdFrames(activeFrameKeys)
		return
	end
	---@type TRB.Classes.ThresholdDisplayPass?
	local pass = nil

	for guid, customThreshold in pairs(settings.thresholds.customThresholds) do
		local rawGuid = customThreshold.guid or guid
		local customThresholdKey = customThresholdKeyByGuid[rawGuid]
		if customThresholdKey == nil then
			customThresholdKey = TRB.Functions.Settings:GetCustomThresholdDictionaryKey(rawGuid)
			customThresholdKeyByGuid[rawGuid] = customThresholdKey
		end
		local thresholdOverrides = settings.thresholds.thresholdDictionary and settings.thresholds.thresholdDictionary[customThresholdKey]
		if thresholdOverrides ~= nil and thresholdOverrides.enabled == true then
			pass = pass or TRB.Functions.Threshold:BeginDisplayPass(settings)
			local targetInfo = TRB.Functions.Threshold:GetCustomThresholdTargetInfo(settings, barGroups, customThreshold.barTarget or "primary", nil, nil, customThresholdPass, pass.version)
			-- contextActive == false: a context sub-target whose game-state context isn't live
			-- right now (e.g. Soul Fragments threshold while Collapsing Star is active). Skip it so
			-- HideInactiveCustomThresholdFrames hides the line until its context returns.
			if targetInfo ~= nil and targetInfo.parentFrame ~= nil and targetInfo.contextActive ~= false then
				local recordsForTarget = customLineRecords[targetInfo.key]
				if recordsForTarget == nil then
					recordsForTarget = {}
					customLineRecords[targetInfo.key] = recordsForTarget
				end
				local record = recordsForTarget[customThresholdKey]
				if record == nil then
					---@diagnostic disable-next-line: missing-fields
					record = {}
					record.frameKey = targetInfo.key .. "_" .. customThresholdKey
					recordsForTarget[customThresholdKey] = record
				end
				if not IsCustomLineHeld(record, pass, customThreshold, thresholdOverrides, targetInfo) then
					DrawCustomLine(record, pass, customThreshold, customThresholdKey, thresholdOverrides, targetInfo)
				end
				if record.isActive then
					activeFrameKeys[record.frameKey] = true
				end
			end
		end
	end

	TRB.Functions.Threshold:HideInactiveCustomThresholdFrames(activeFrameKeys)
	if dirtyIconLayouts[1] ~= nil and IsIconLayoutActive(settings) then
		FlushIconLayouts(settings)
	end
end

---How many spell lines the primary group needs: the resource bar's, or those of a bar drawn in its place that has more.
---@return integer?
function TRB.Functions.Threshold:GetPrimaryLineCount()
	local lineCounts = TRB.Data.cache.thresholdLineCounts
	local count = lineCounts.primary
	local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	local inPlaceBars = descriptor and descriptor.inPlaceBars
	if inPlaceBars ~= nil then
		for _, barKey in pairs(inPlaceBars) do
			local barCount = lineCounts[barKey]
			if barCount ~= nil and (count == nil or barCount > count) then
				count = barCount
			end
		end
	end
	return count
end

---Resets the threshold lines on the primary group for the bar that is drawn there, which hides them until they are placed again.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
local function ResetPrimaryLines(settings, barGroups)
	local primaryNode = barGroups.primary:GetNode(1)
	if primaryNode == nil then
		return
	end
	-- Another bar in the place left its size, border, and fill direction on the node.
	local barSettings = barGroups.standIn ~= nil and primaryNode or nil
	for _, threshold in ipairs(primaryNode:GetThresholds()) do
		TRB.Functions.Threshold:ResetThresholdLine(threshold, settings, true, barSettings)
	end
end

---Starts the lines on the primary group over when another bar takes the resource bar's place. Only the lines of a bar that
---is drawn make a sound.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
function TRB.Functions.Threshold:ResetPlaceLines(settings, barGroups)
	ResetPrimaryLines(settings, barGroups)
	-- A new table, not an emptied one, because the kept line lists compare it.
	TRB.Data.cache.values.threshold = {}
	self:RefreshThresholdAudio()
end

---Redraws all threshold lines across primary and secondary bar groups by resetting their appearance and clearing the threshold position cache.
function TRB.Functions.Threshold:RedrawThresholdLines()
	-- Every threshold color and mode edit lands here, on whichever spec's panel made it.
	passGeneration = passGeneration + 1
	TRB.Functions.Threshold:SyncAllIndicatorColors()
	TRB.Functions.ThresholdCooldowns:Sync()

	if TRB.Data.barConstructedForSpec == nil or TRB.Data.barConstructedForSpec == "" then
		return
	end

	local settings = TRB.Data.specCache[TRB.Data.barConstructedForSpec].settings

	-- Try BarGroups system first (new OOP system)
	local barGroups = TRB.Frames.barGroups --[[@as { [string]: TRB.Classes.BarGroup }]]
	if barGroups then
		-- Redraw primary bar thresholds
		if barGroups.primary then
			ResetPrimaryLines(settings, barGroups)
		end

		-- Redraw secondary bar thresholds (e.g., Stagger for Brewmaster)
		if barGroups.secondary then
			for i = 1, barGroups.secondary.maxNodes do
				local node = barGroups.secondary:GetNode(i)
				if node then
					local thresholds = node:GetThresholds()
					if thresholds and #thresholds > 0 then
						for _, threshold in ipairs(thresholds) do
							TRB.Functions.Threshold:ResetThresholdLineComboPoint(threshold, settings)
						end
					end
				end
			end
		end

		-- Custom bars that host spell threshold lines (hasThresholds) size them from their own dimension block.
		for barKey, barGroup in pairs(barGroups) do
			local barTypeDef = GetBarTypeDefinition(barKey)
			local barSettings = settings.bars and settings.bars[barKey]
			if barTypeDef ~= nil and barTypeDef.hasThresholds and barSettings ~= nil and type(barGroup) == "table" and barGroup.GetNode ~= nil then
				local node = barGroup:GetNode(1)
				local thresholds = node and node:GetThresholds()
				if thresholds then
					for _, threshold in ipairs(thresholds) do
						TRB.Functions.Threshold:ResetThresholdLine(threshold, settings, true, barSettings)
					end
				end
			end
		end
	end

	TRB.Data.cache.values.threshold = {}
	wipe(customThresholdSpellShims)
	TRB.Functions.Threshold:RefreshThresholdIconPriorities()
	TRB.Functions.Threshold:UpdateCustomThresholdLines(settings, barGroups)

	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@return boolean
function TRB.Functions.Threshold:ShouldShowOutOfRangeThresholds(settings)
	-- Some specs don't have this setting because range checks don't apply, e.g. healers
	if settings.colors.threshold.outOfRange == nil then
		return false
	end

	return (
		not settings.colors.threshold.outOfRange.show or
		(settings.colors.threshold.outOfRange.show and settings.colors.threshold.outOfRange.enabled)
	)
end

---Whether any line has its own Out of Range color or hides out of range, which counts with the shared color off too.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@return boolean
function TRB.Functions.Threshold:HasOwnOutOfRangeLine(settings)
	if settings.colors.threshold.outOfRange == nil or settings.thresholds == nil then
		return false
	end
	for _, dictEntry in pairs(settings.thresholds.thresholdDictionary or {}) do
		local oorMode = dictEntry.colors ~= nil and GetOorMode(dictEntry.colors.outOfRange) or "shared"
		if oorMode ~= "shared" and oorMode ~= "off" then
			return true
		end
	end
	return false
end

---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@return boolean
function TRB.Functions.Threshold:ShouldShowUnusableThresholds(settings)
	return (
		not settings.colors.threshold.unusable.show or
		(settings.colors.threshold.unusable.show and settings.colors.threshold.unusable.enabled)
	)
end

---Whether a threshold line follows its ability's cooldown: the line's own choice, or else the shared setting.
---@param behavior TRB.Classes.Settings.ThresholdBehavior? # The shared Threshold Line Behavior settings
---@param dictEntry TRB.Classes.Settings.ThresholdDictionaryEntry?
---@return boolean
function TRB.Functions.Threshold:IsCooldownTracked(behavior, dictEntry)
	local lineBehavior = dictEntry ~= nil and dictEntry.behavior or nil
	local mode = lineBehavior ~= nil and lineBehavior.cooldownTracking or nil
	if mode == "on" then
		return true
	elseif mode == "off" then
		return false
	end
	return behavior == nil or behavior.trackCooldowns ~= false
end

---The window a threshold line shows again in while its ability is on cooldown, or nil when it doesn't hide: the
---line's own choice, or else the shared setting.
---@param behavior TRB.Classes.Settings.ThresholdBehavior? # The shared Threshold Line Behavior settings
---@param dictEntry TRB.Classes.Settings.ThresholdDictionaryEntry?
---@return TRB.Classes.Settings.ThresholdCooldownWindow?
function TRB.Functions.Threshold:GetCooldownHideWindow(behavior, dictEntry)
	local lineBehavior = dictEntry ~= nil and dictEntry.behavior or nil
	local mode = lineBehavior ~= nil and lineBehavior.onCooldown or nil
	local shared = behavior ~= nil and behavior.hideOnCooldown or nil
	if mode == "show" then
		return nil
	elseif mode == "hide" then
		-- A line set to hide before it had a window of its own uses the shared one.
		return lineBehavior ~= nil and lineBehavior.onCooldownWindow or shared
	end
	if shared ~= nil and shared.enabled then
		return shared
	end
	return nil
end

---Whether a threshold line hides while its ability has no valid target, right now: the line's own choice, or else
---the shared setting.
---@param behavior TRB.Classes.Settings.ThresholdBehavior? # The shared Threshold Line Behavior settings
---@param dictEntry TRB.Classes.Settings.ThresholdDictionaryEntry?
---@param inCombat boolean
---@return boolean
function TRB.Functions.Threshold:HidesWithoutTarget(behavior, dictEntry, inCombat)
	return HidesInNoTargetMode(GetNoTargetMode(dictEntry), inCombat, SharedHidesWithoutTarget(behavior, inCombat))
end

---Whether any of a spec's threshold lines can hide while its ability has no valid target, which needs range checks.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@return boolean
function TRB.Functions.Threshold:HidesAnyLineWithoutTarget(settings)
	local thresholds = settings.thresholds
	if thresholds == nil then
		return false
	end
	local shared = thresholds.behavior ~= nil and thresholds.behavior.hideNoTarget or nil
	if shared ~= nil and shared.enabled then
		return true
	end
	for _, dictEntry in pairs(thresholds.thresholdDictionary or {}) do
		local mode = dictEntry.behavior ~= nil and dictEntry.behavior.noTarget or nil
		if mode == "hideCombat" or mode == "hideAlways" then
			return true
		end
	end
	return false
end

---Resolves the effective under/over threshold colors for a ColorCurve, accounting for per-threshold overrides.
---Call this BEFORE BuildThresholdCurve to bake override colors into the curve.
---For static mode, returns the static color for both under and over (curve becomes a flat line).
---For dynamic mode with overrides, returns the override color for the overridden state(s).
---@param spell TRB.Classes.SpellThreshold # The spell threshold being processed
---@param settings TRB.Classes.Settings.SpecializationSettingsBase # The spec settings
---@return string underColor # Effective under color (ARGB hex)
---@return string overColor # Effective over color (ARGB hex)
function TRB.Functions.Threshold:ResolveThresholdCurveColors(spell, settings)
	local underColor = settings.colors.threshold.under.color
	local overColor = settings.colors.threshold.over.color

	local dictEntry = settings.thresholds and settings.thresholds.thresholdDictionary
		and settings.thresholds.thresholdDictionary[spell.settingKey]

	if dictEntry and dictEntry.colors then
		if dictEntry.colors.colorMode == "static" and dictEntry.colors.staticColor and dictEntry.colors.staticColor.color then
			return dictEntry.colors.staticColor.color, dictEntry.colors.staticColor.color
		end

		local underMode = GetMode(dictEntry.colors.under)
		if underMode == "hidden" then
			underColor = "00000000"
		elseif underMode == "override" and dictEntry.colors.under and dictEntry.colors.under.color then
			underColor = dictEntry.colors.under.color
		end

		local overMode = GetMode(dictEntry.colors.over)
		if overMode == "hidden" then
			overColor = "00000000"
		elseif overMode == "override" and dictEntry.colors.over and dictEntry.colors.over.color then
			overColor = dictEntry.colors.over.color
		end
	end

	return underColor, overColor
end

---Applies a ColorCurve-based color to a threshold (e.g., 2x/3x multicast or split-cost min/max).
---Out of range, the line's own or the shared out of range color replaces the curve's, and a Static line keeps its own.
---@param spell TRB.Classes.SpellThreshold # The spell threshold being processed
---@param threshold TRB.Classes.ThresholdFrame # The threshold frame
---@param thresholdCurve table # The ColorCurve created by BuildThresholdCurve
---@param resourceType number? # The resource type (e.g., TRB.Data.resource or Enum.PowerType.*); nil with a durationObject
---@param settings TRB.Classes.Settings.SpecializationSettingsBase # The spec settings
---@param iconCurve table? # Optional icon vertex color curve for desaturation mimicry
---@param currentFrameLevel integer # The frame level for this threshold (thresholdOver, thresholdUnder, etc.)
---@param pairOffset integer # Offset for stacking multiple thresholds
---@param isUsable boolean # Whether the base (1x) threshold is usable (has enough resources)
---@param durationObject any? # Evaluates the curve over this cooldown's remaining time instead of the resource
---@param cache table? # The line's display cache, when the caller already has it
---@return boolean # False when the caller should use normal color handling, as while out of range lines are hidden
---@return boolean? # Whether the curve itself was evaluated, rather than an out of range color drawn in its place
function TRB.Functions.Threshold:ApplyThresholdCurveColor(spell, threshold, thresholdCurve, resourceType, settings, iconCurve, currentFrameLevel, pairOffset, isUsable, durationObject, cache)
	if not threshold or not thresholdCurve then
		return false
	end

	local outOfRange = not spell:GetIsSpellInRange()
	local thresholdColor = nil
	local frameLevel = currentFrameLevel
	local dictEntry = settings.thresholds.thresholdDictionary[spell.settingKey]
	local colors = dictEntry ~= nil and dictEntry.colors or nil
	local isStatic = colors ~= nil and colors.colorMode == "static"
	local oorMode = outOfRange and colors ~= nil and GetOorMode(colors.outOfRange) or nil

	-- Check if we're out of range
	if TRB.Data.character.inCombat and oorMode ~= "off" and (TRB.Functions.Threshold:ShouldShowOutOfRangeThresholds(settings)
		or (settings.colors.threshold.outOfRange ~= nil and oorMode ~= nil and oorMode ~= "shared")) then
		local shared = settings.colors.threshold.outOfRange
		if outOfRange and not shared.show then
			-- The plain draw hides the line, or shows it in its own color with its own Hide and icon choices.
			if threshold.icon and threshold.hasIcon then
				threshold.icon:SetAlpha(1)
				SetIconVertexWhite(threshold.icon.texture)
			end
			return false
		end
		-- The line's own colors go first, as in AdjustThresholdDisplay, which doesn't draw on every pass.
		if outOfRange and not isStatic then
			if colors ~= nil and oorMode == "override" then
				thresholdColor = colors.outOfRange.color or shared.color
				frameLevel = TRB.Data.constants.frameLevels.thresholdOutOfRange
			elseif shared.enabled then
				thresholdColor = shared.color
				frameLevel = TRB.Data.constants.frameLevels.thresholdOutOfRange
			end
		end
	elseif not isStatic then
		outOfRange = false
	end

	-- Apply frame levels, dropping a spell without a cooldown as AdjustThresholdDisplay does so the two writers agree.
	if not spell.hasCooldown then
		frameLevel = frameLevel - TRB.Data.constants.frameLevels.thresholdOffsetNoCooldown
	end
	local effectiveLevel = frameLevel - pairOffset
	local iconLayoutLevel = (cache or GetThresholdCache(spell.settingKey)).iconLayoutLevel
	-- Every other level writer on this line clears the record, so a match means the levels still stand.
	if threshold.trbCurveLevel ~= effectiveLevel or threshold.trbCurveIconLevel ~= iconLayoutLevel then
		local frameLevels = TRB.Data.constants.frameLevels
		threshold:SetFrameLevel(effectiveLevel - frameLevels.thresholdOffsetLine)
		if threshold.icon then
			threshold.icon:SetFrameLevel(iconLayoutLevel or (effectiveLevel - frameLevels.thresholdOffsetIcon))
			if threshold.icon.cooldown then
				threshold.icon.cooldown:SetFrameLevel(iconLayoutLevel and iconLayoutLevel + 1 or (effectiveLevel - frameLevels.thresholdOffsetCooldown))
			end
		end
		threshold.trbCurveLevel = effectiveLevel
		threshold.trbCurveIconLevel = iconLayoutLevel
	end

	-- Handle desaturation and icon vertex color
	-- When base threshold is NOT usable or out of range: use SetDesaturated(true) and reset vertex color to white
	-- When usable and in range: use iconCurve for vertex color (gray->white transition), don't use SetDesaturated
	if threshold.icon and threshold.icon.texture then
		-- The line's own setting goes before the shared one, as in AdjustThresholdDisplay.
		local desaturates = settings.thresholds.icons.desaturated
		local iconOverride = dictEntry ~= nil and dictEntry.icon or nil
		if iconOverride and iconOverride.enabled and iconOverride.desaturated ~= nil then
			desaturates = iconOverride.desaturated
		end
		if not isUsable or outOfRange then
			-- Not usable or out of range - use standard desaturation if enabled, reset vertex color
			SetIconDesaturated(threshold.icon.texture, desaturates == true)
			SetIconVertexWhite(threshold.icon.texture)
		else
			-- Usable and in range - DON'T desaturate, use iconCurve for vertex color
			SetIconDesaturated(threshold.icon.texture, false)
			-- Apply icon vertex color curve if provided (for desaturation mimicry)
			if iconCurve and desaturates then
				local iconColorResult = TRB.Functions.Color:EvaluateThresholdCurve(iconCurve, resourceType)
				if iconColorResult then
					TRB.Functions.Color:SetIconVertexColorFromCurve(threshold, iconColorResult)
				end
			else
				SetIconVertexWhite(threshold.icon.texture)
			end
		end
	end

	-- If we have an out-of-range color, use that instead of the curve
	if thresholdColor ~= nil then
		TRB.Functions.Color:SetThresholdColor(threshold, thresholdColor, true)
		-- Reset icon alpha in case the curve previously set it to 0 (hidden mode)
		if threshold.icon and threshold.hasIcon then
			threshold.icon:SetAlpha(1)
		end
		return true
	end

	-- No out of range color replaces it, so apply the curve color
	local curveColorResult
	if durationObject ~= nil then
		curveColorResult = durationObject:EvaluateRemainingDuration(thresholdCurve)
		-- Only a color object can paint; anything else leaves the caller's plain color.
		local resultType = type(curveColorResult)
		if resultType ~= "table" and resultType ~= "userdata" then
			return false
		end
	else
		curveColorResult = TRB.Functions.Color:EvaluateThresholdCurve(thresholdCurve, resourceType)
	end
	if curveColorResult then
		TRB.Functions.Color:SetThresholdColorFromCurve(threshold, curveColorResult)
	end

	return true, true
end

---@param window TRB.Classes.Settings.ThresholdCooldownWindow
---@return number
local function GetCooldownWindowSeconds(window)
	if window.mode == "time" then
		return window.timeMax
	end
	return window.gcdsMax * TRB.Functions.Character:GetCurrentGCDTime()
end

---Hides a line until its cooldown's secret remaining time reaches the curve's window, by alpha the widget resolves.
---@param threshold TRB.Classes.ThresholdFrame
---@param durationObject any?
---@param curve LuaColorCurveObject
local function ApplyCooldownGateAlpha(threshold, durationObject, curve)
	local result = durationObject ~= nil and durationObject:EvaluateRemainingDuration(curve) or nil
	if result ~= nil and type(result.GetRGBA) == "function" then
		local _, _, _, alpha = result:GetRGBA()
		threshold:SetAlpha(alpha)
	else
		threshold:SetAlpha(1)
	end
	threshold.trbGateCurve = curve
end

---Adjusts the display level, color, and cooldown status of a threshold and its icon. Call BeginDisplayPass first, once
---per pass, or the line draws with the last pass's shared settings and combat state.
---@param spell TRB.Classes.SpellThreshold
---@param key string
---@param threshold TRB.Classes.ThresholdFrame
---@param showThreshold boolean
---@param currentFrameLevel integer
---@param pairOffset integer
---@param thresholdColor string
---@param snapshot TRB.Classes.Snapshot? # nil for custom thresholds, which have no cooldown
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param thresholdOverrides table? Per-threshold overrides from thresholdDictionary (optional)
---@param barSettings table? # Dimension block of the bar hosting the line (a custom bar's `bars.<key>`); defaults to `settings.bar`
---@param fillDirection trbFillDirection? # The host bar's resolved direction, for lines with no dimension block of their own
---@return boolean
function TRB.Functions.Threshold:AdjustThresholdDisplay(spell, key, threshold, showThreshold, currentFrameLevel, pairOffset, thresholdColor, snapshot, settings, thresholdOverrides, barSettings, fillDirection, lineCache)
	local cache = lineCache or GetThresholdCache(key)
	if cache.frame ~= threshold then
		ClaimThresholdCache(cache, threshold)
	end

	-- When thresholdColor is nil, a ColorCurve is managing the visual color externally
	-- (e.g., Shadow Word: Madness x2/x3, Druid form thresholds). The override colors are
	-- already baked into the curve via ResolveThresholdCurveColors, so skip the dynamic
	-- under/over/unusable color override block (which relies on frameLevel, and frameLevel
	-- is unreliable for curve thresholds since isUsable checks the shared base spell ID).
	local curveManagesColor = (thresholdColor == nil)
	if curveManagesColor then
		cache.color = nil
	end

	local pass = displayPass
	if pass == nil or pass.settings ~= settings then
		pass = self:BeginDisplayPass(settings)
	end
	local dictEntry = spell.settingKey and pass.dictionary[spell.settingKey]
	if dictEntry and dictEntry.enabled and showThreshold then
		local plan = cache.plan
		if plan == nil or plan.epoch ~= pass.epoch or plan.dictEntry ~= dictEntry or plan.overrides ~= thresholdOverrides then
			plan = BuildLinePlan(cache, pass, dictEntry, thresholdOverrides)
		end
		local frameLevels = pass.frameLevels

		-- No valid target hides the line before any other rule, in every color mode.
		if HidesInNoTargetMode(plan.noTarget, pass.inCombat, pass.sharedHidesNoTarget) and spell:HasNoValidTarget() then
			self:Hide(key, threshold)
			return false
		end

		-- Hidden on cooldown until its window; with secret times the widget resolves that from an alpha curve, in every color mode.
		local cooldown = spell.hasCooldown and snapshot ~= nil and snapshot.cooldown or nil
		local gateCurve = nil
		local gateDuration = nil
		if cooldown ~= nil then
			-- The window is plain settings, so it goes first and skips the cooldown check for lines that never hide.
			local window = self:GetCooldownHideWindow(settings.thresholds.behavior, dictEntry)
			if window ~= nil and cooldown:IsUnusable() then
				local seconds = GetCooldownWindowSeconds(window)
				if seconds <= 0 or (cooldown:HasPlainTiming() and cooldown.endsAt - GetTime() > seconds) then
					self:Hide(key, threshold)
					return false
				elseif not cooldown:HasPlainTiming() then
					gateCurve = TRB.Functions.Color:BuildRemainingTimeCurve(seconds, "FFFFFFFF", "00FFFFFF")
					gateDuration = cooldown:GetDurationObject()
				end
			end
		end
		local frameLevel = currentFrameLevel
		local outOfRange = not spell:GetIsSpellInRange()
		-- A curve hides a side Lua can't read, so the icon may be invisible; the overlap layout leaves it out.
		cache.curveMayHide = curveManagesColor and plan.mayHide

		-- Per-threshold color overrides: each color type has a mode (shared/override/hidden)
		-- Static color mode: always show with a fixed color, bypass all dynamic color logic
		local isStaticColorMode = plan.isStatic
		if isStaticColorMode then
			if plan.staticColor ~= nil then
				thresholdColor = plan.staticColor
			end
		elseif plan.hasColors and not curveManagesColor then
			local hideThreshold = false

			if frameLevel == frameLevels.thresholdUnusable then
				if plan.unusableHidden then
					hideThreshold = true
				elseif plan.unusableColor then
					thresholdColor = plan.unusableColor
				end
			elseif frameLevel >= frameLevels.thresholdOver then
				if plan.overHidden then
					hideThreshold = true
				elseif plan.overColor then
					thresholdColor = plan.overColor
				end
			else
				if plan.underHidden then
					hideThreshold = true
				elseif plan.underColor then
					thresholdColor = plan.underColor
				end
			end

			if hideThreshold then
				TRB.Functions.Threshold:Hide(key, threshold)
				return false
			end
		end

		-- Dynamic-only checks: OOR and unusable can hide the threshold
		if not isStaticColorMode then

		-- Check if we're out of range
		-- Per-threshold out-of-range overrides take precedence over global settings
		local oorMode = plan.oorMode
		local outOfRangeOverride = plan.oorOverride

		if oorMode ~= "off" and (pass.showsOutOfRange or (pass.ownOutOfRange and oorMode ~= "shared")) then
			if oorMode == "hidden" then
				if outOfRange and threshold then
					TRB.Functions.Threshold:Hide(key, threshold)
					return false
				end
			elseif oorMode == "override" then
				if outOfRange then
					thresholdColor = (outOfRangeOverride and outOfRangeOverride.color) or settings.colors.threshold.outOfRange.color
					frameLevel = frameLevels.thresholdOutOfRange
				end
			else
				-- "shared": use global OOR settings
				if settings.colors.threshold.outOfRange.show then
					if outOfRange and settings.colors.threshold.outOfRange.enabled then
						thresholdColor = settings.colors.threshold.outOfRange.color
						frameLevel = frameLevels.thresholdOutOfRange
					end
				else
					if outOfRange and threshold then
						TRB.Functions.Threshold:Hide(key, threshold)
						return false
					end
				end
			end
		else
			outOfRange = false
		end
		
		-- Check if the threshold is unusable 
		if frameLevel == frameLevels.thresholdUnusable then
			if plan.unusableColor == nil and not TRB.Functions.Threshold:ShouldShowUnusableThresholds(settings) then
				if threshold then
					TRB.Functions.Threshold:Hide(key, threshold)
				end
				return false
			end
		end

		end -- not isStaticColorMode
		
		if threshold ~= nil then
			if threshold.texture == nil or threshold.icon == nil then
				TRB.Functions.Threshold:ResetThresholdLine(threshold, settings, true, barSettings)
			end

			TRB.Functions.Threshold:SetThresholdIcon(spell, key, threshold, settings, thresholdOverrides, barSettings, fillDirection, cache)

			-- Per-threshold line width override (thickness of the line)
			local lineThickness = plan.lineWidth or pass.lineWidth
			if cache.lineThickness ~= lineThickness then
				cache.lineThickness = lineThickness
			end

			-- Per-threshold overlap border override (cross-section dimension)
			local effectiveOverlapBorder = pass.overlapBorder
			if plan.hasOverlapBorder then
				effectiveOverlapBorder = plan.overlapBorder
			end
			if cache.overlapBorder ~= effectiveOverlapBorder then
				cache.overlapBorder = effectiveOverlapBorder
			end

			local thresholdUsable = false

			-- The overlap layout ranks on state alone, so having no cooldown doesn't outrank priority or cost.
			if cache.stateLevel ~= frameLevel then
				cache.stateLevel = frameLevel
				cache.layoutChanged = true
			end

			if not spell.hasCooldown then
				frameLevel = frameLevel - frameLevels.thresholdOffsetNoCooldown
			end
			
			TRB.Functions.Threshold:Show(key, threshold)
			if gateCurve ~= nil then
				ApplyCooldownGateAlpha(threshold, gateDuration, gateCurve)
			else
				ClearCooldownGateAlpha(threshold)
			end

			-- Only check this first one as if one is different then all will be different
			if cache.frameLevel ~= frameLevel then
				local effectiveLevel = frameLevel - pairOffset
				local thresholdFrameLevel = effectiveLevel - frameLevels.thresholdOffsetLine
				local thresholdIconLevel = effectiveLevel - frameLevels.thresholdOffsetIcon
				local thresholdIconCooldownLevel = effectiveLevel - frameLevels.thresholdOffsetCooldown

				-- The overlap layout raises its icons above every line, in rank order.
				local iconLayoutLevel = cache.iconLayoutLevel
				threshold:SetFrameLevel(thresholdFrameLevel)
				threshold.icon:SetFrameLevel(iconLayoutLevel or thresholdIconLevel)
				threshold.icon.cooldown:SetFrameLevel(iconLayoutLevel and iconLayoutLevel + 1 or thresholdIconCooldownLevel)

				cache.frameLevel = frameLevel
				threshold.trbCurveLevel = nil
			end

			-- Only apply color if thresholdColor is provided (nil means color is handled externally via curve)
			if thresholdColor ~= nil and cache.color ~= thresholdColor then
				TRB.Functions.Color:SetThresholdColor(threshold, thresholdColor, true)
				cache.color = thresholdColor
			end

			if currentFrameLevel >= frameLevels.thresholdOver then
				thresholdUsable = true
			end
			
			-- Only apply desaturation if thresholdColor is provided (nil means desaturation is handled externally via curve)
			if thresholdColor ~= nil then
				-- Determine effective desaturated: per-threshold override > global
				local effectiveDesaturated = pass.desaturated
				if plan.hasDesaturated then
					effectiveDesaturated = plan.desaturated
				end

				SetIconDesaturated(threshold.icon.texture, effectiveDesaturated == true and (not thresholdUsable or outOfRange))
			end
			
			-- Redrawn only when the tracked cooldown changes; secret times draw from the duration object.
			local cooldownState = nil
			local swipeVersion = nil
			if spell.hasCooldown and snapshot ~= nil then
				local showSwipe, showText, rechargeMode = ResolveIconCooldownSettings(settings.thresholds.icons, thresholdOverrides and thresholdOverrides.icon)
				if showSwipe or showText then
					cooldownState = snapshot.cooldown
					local edgeOnly = false
					if cooldownState.onCooldown then
						swipeVersion = cooldownState.version
					-- isActive is a charge spell's recharge, here with charges left.
					elseif cooldownState.isActive and rechargeMode ~= "hidden" then
						swipeVersion = cooldownState.version
						edgeOnly = rechargeMode == "edge"
					end
					if swipeVersion ~= nil then
						local style = (showSwipe and 1 or 0) + (edgeOnly and 2 or 0) + (showText and 4 or 0)
						if cache.swipeStyle ~= style then
							cache.swipeStyle = style
							SetIconCooldownStyle(threshold.icon.cooldown, showSwipe, edgeOnly, showText)
							-- Reloaded, so a cooldown text addon sees the new text flag.
							cache.swipeVersion = false
						end
					end
				end
			end
			if cache.swipeVersion ~= swipeVersion then
				cache.swipeVersion = swipeVersion
				if cooldownState == nil or swipeVersion == nil then
					SetIconCooldown(threshold.icon, 0, 0)
				elseif cooldownState.rechargeDurationObject ~= nil then
					-- With no charges left, the recharge is the cooldown too.
					SetIconCooldownFromDuration(threshold.icon.cooldown, cooldownState.rechargeDurationObject)
				elseif cooldownState:HasPlainTiming() then
					SetIconCooldown(threshold.icon, cooldownState.startTime, cooldownState.duration)
				else
					local durationObject = cooldownState:GetDurationObject()
					if durationObject ~= nil then
						SetIconCooldownFromDuration(threshold.icon.cooldown, durationObject)
					end
				end
			end
		end
	else
		TRB.Functions.Threshold:Hide(key, threshold)
		return false
	end
	return true
end

---Hides a threshold frame unless that was its last write.
---@param key string # Cache key for the threshold (reserved for future cache invalidation)
---@param threshold TRB.Classes.ThresholdFrame? # The threshold frame to hide; safely ignored if nil
function TRB.Functions.Threshold:Hide(key, threshold)
	if threshold ~= nil then
		SetLineShown(threshold, false)
	end
end

---Shows a threshold frame unless that was its last write.
---@param key string # Cache key for the threshold (reserved for future cache invalidation)
---@param threshold TRB.Classes.ThresholdFrame # The threshold frame to show
function TRB.Functions.Threshold:Show(key, threshold)
	SetLineShown(threshold, true)
end

---A node's spell lines that can draw, in draw order, with what they were picked from and the scale they last drew on.
---@class TRB.Classes.ThresholdLineList
---@field [integer] TRB.Classes.ThresholdLine
---@field public count integer
---@field public passVersion integer
---@field public spells table[]
---@field public learnedVersion integer?
---@field public frames TRB.Classes.ThresholdFrame[]
---@field public caches table<string, table>
---@field public snapshots table<integer, TRB.Classes.Snapshot>
---@field public bar TRB.Classes.ThresholdBar
---@field public state TRB.Classes.ThresholdState
---@field public data TRB.Classes.ThresholdData
---@field public snowflakes TRB.Classes.ThresholdSnowflakes?
---@field public resourceType Enum.PowerType?
---@field public barSettings table?
---@field public scale integer # Moves with max, width, height, direction, border, and rangeInfo; a line drawn on another scale draws again
---@field public max number?
---@field public width number?
---@field public height number?
---@field public direction trbFillDirection?
---@field public border number?
---@field public rangeInfo table?
---@field public rules integer # Moves with rulesScale, isStealthed, stance, and hasNoComboPoints, which every line's rules share
---@field public rulesScale integer?
---@field public isStealthed boolean?
---@field public stance string?
---@field public hasFinishers boolean # Whether any line has a finisher rule
---@field public hasNoComboPoints boolean?
---@field public hasCooldownColors boolean # Whether any line takes the spec's cooldown color
---@field public timedCount integer # How many lines are held while they follow their cooldown's time left
---@field public timing integer # Moves with either field below, which those lines go by
---@field public gcdTime number?
---@field public colorSeconds number? # The seconds left the spec's cooldown color starts at
---@field public usableGeneration integer? # The SpellBase usability generation its lines last asked in
---@field public usableUntil number # When the first of their usability answers is due to be read again

-- Stands in for the snowflakes of a spec with none.
---@type TRB.Classes.ThresholdSnowflakes
local NO_SNOWFLAKES = {}

---The spec's rule for an attribute the spell has. No spell has two attributes with the same kind of rule.
---@generic T: function
---@param rules table<string, T>?
---@param spell TRB.Classes.SpellThreshold|TRB.Classes.SpellComboPointThreshold
---@return T?
local function GetAttributeRule(rules, spell)
	if rules ~= nil then
		for attribute, rule in pairs(rules) do
			if spell.attributes[attribute] ~= nil then
				return rule
			end
		end
	end
	return nil
end

---Lists the spell lines a node can draw with these settings. The rest are hidden here, and nothing shows them before
---the next build.
---@param node TRB.Classes.BarNode
---@param pass TRB.Classes.ThresholdDisplayPass
---@param bar TRB.Classes.ThresholdBar
---@param state TRB.Classes.ThresholdState
---@param data TRB.Classes.ThresholdData
---@param snowflakes TRB.Classes.ThresholdSnowflakes?
---@return TRB.Classes.ThresholdLineList
local function BuildSpellLines(node, pass, bar, state, data, snowflakes)
	local Threshold = TRB.Functions.Threshold
	-- The options window rebuilds the list on every tick, so its tables are used again.
	local list = node.spellLines
	if list == nil then
		---@diagnostic disable-next-line: missing-fields
		list = { scale = 0, rules = 0, timing = 0 }
	end
	node.spellLines = nil
	local caches = TRB.Data.cache
	local settings = pass.settings
	local behavior = settings.thresholds.behavior
	local snapshots = state.snapshotData.snapshots
	local offsets = thresholdIconPairOffsets[settings]
	local learned = caches.thresholdSpellsByKey
	local rules = snowflakes or NO_SNOWFLAKES
	local handlers, steadyHandlers = rules.spells, rules.steadySpells
	local nodeFrame, frames = node:GetFrame(), node:GetThresholds()
	local index, count = 0, 0
	list.hasFinishers, list.hasCooldownColors, list.timedCount = false, false, 0
	for _, spell in ipairs(data.thresholdSpells) do
		if spell.barTarget == bar.barTarget then
			index = index + 1
			local frame = frames[index]
			if frame == nil then
				frame = CreateFrame("Frame", nil, nodeFrame) --[[@as TRB.Classes.ThresholdFrame]]
				Threshold:ResetThresholdLine(frame, settings, true, bar.barSettings)
				node:RegisterThreshold(frame)
			end

			local key = spell.settingKey
			local cache = GetThresholdCache(key)
			if cache.frame ~= frame then
				ClaimThresholdCache(cache, frame)
				-- The frame may have drawn another spell, whose cooldown and curve-colored icon a line without either never writes over.
				cache.swipeVersion = false
				if frame.icon ~= nil then
					frame.icon:SetAlpha(1)
					SetIconVertexWhite(frame.icon.texture)
				end
			end
			if not pass.layoutActive then
				ReleaseIconLayout(frame)
			end
			local dictEntry = pass.dictionary[key]
			-- Cost and usability can reach the WoW API, so only a line that draws or has an audio cue is listed.
			local hasUse = dictEntry == nil or dictEntry.enabled == true
				or (dictEntry.audio ~= nil and dictEntry.audio.enabled == true and dictEntry.audio.sound ~= nil)
			-- Every other line keeps its frame, so a PvP talent or a form swap never hands it to another spell.
			if hasUse and (not spell.isPvp or learned[key] ~= nil) and (bar.resourceType == nil or spell.primaryResourceType == bar.resourceType) then
				count = count + 1
				local line = list[count]
				if line == nil then
					line = TRB.Classes.ThresholdLine:New()
					list[count] = line
				end
				line.bar, line.state, line.data, line.pass = bar, state, data, pass
				line.spell, line.key, line.frame, line.cache = spell, key, frame, cache
				line.dictEntry, line.canDraw = dictEntry, dictEntry ~= nil and dictEntry.enabled == true
				line.pairOffset = offsets ~= nil and offsets[key] or (index - 1) * 3
				line.snapshot, line.cooldown = snapshots[spell.id], nil
				if spell.hasCooldown and not Threshold:IsCooldownTracked(behavior, dictEntry) then
					-- An untracked line has no snapshot, so no rule, color, or swipe sees its cooldown.
					line.snapshot = nil
				elseif spell.hasCooldown and line.snapshot ~= nil then
					line.cooldown = line.snapshot.cooldown
				end
				local steadyHandler = spell.isSnowflake and steadyHandlers ~= nil and steadyHandlers[key] or nil
				line.handler = steadyHandler or (spell.isSnowflake and handlers ~= nil and handlers[key]) or nil
				line.before = GetAttributeRule(rules.before, spell)
				line.finisher = spell--[[@as TRB.Classes.SpellComboPointThreshold]].comboPoints == true and rules.finisher or nil
				local cooldownColor = rules.cooldownColor ~= nil and line.cooldown ~= nil and spell.attributes.cooldownWindowColor or nil
				if cooldownColor ~= nil and not (line.canDraw and rules.cooldownColor.applies(line)) then
					cooldownColor = nil
				end
				line.cooldownColor = cooldownColor
				list.hasCooldownColors = list.hasCooldownColors or cooldownColor ~= nil
				-- Any other rule of the spec's own can read things nothing here compares.
				line.isSteady = line.before == nil and line.handler == steadyHandler
					and (line.finisher == nil or line.finisher == TRB.Classes.ThresholdLine.UnusableWithoutComboPoints)
				list.hasFinishers = list.hasFinishers or line.finisher ~= nil
				line.isUntaken = spell.isTalent and not spell.isPvp and not data.talents:IsTalentActive(spell)
				line.isGated = line.isUntaken or data.requireKnown or spell.attributes.stealth or spell.attributes.stances ~= nil
				line.costKey = spell:GetCacheKey()
				line.checksRange = spell.rangeCheck == true
				line.rangeId = spell.rankIds == nil and spell.id or nil
				line.hideWindow = line.cooldown ~= nil and Threshold:GetCooldownHideWindow(behavior, dictEntry) or nil
				line.drawnScale, line.heldRules, line.heldTiming = nil, nil, nil
				line.usable, line.known, line.hasCostCurve = nil, nil, nil
				if line.costCurve ~= nil then
					line.costCurve.multiplier = nil
				end
			else
				SetLineShown(frame, false)
				UntrackIconLayout(frame, cache)
			end
		end
	end
	for i = #list, count + 1, -1 do
		list[i] = nil
	end
	-- A talent change can leave the bar with fewer lines than it has frames.
	for i = index + 1, #frames do
		SetLineShown(frames[i], false)
	end
	list.count, list.passVersion, list.usableUntil = count, pass.version, 0
	list.spells, list.learnedVersion = data.thresholdSpells, caches.thresholdLearnedVersion
	list.frames, list.caches, list.snapshots = frames, caches.values.threshold, snapshots
	list.bar, list.state, list.data, list.snowflakes = bar, state, data, snowflakes
	list.resourceType, list.barSettings = bar.resourceType, bar.barSettings
	-- With its last line hidden, there is nothing to update until a talent brings one back.
	node.spellLines = index > 0 and list or nil
	return list
end

---Whether something other than its rule hides a line: stealth, a stance, a talent, or an unlearned rank.
---@param line TRB.Classes.ThresholdLine
---@param state TRB.Classes.ThresholdState
---@param data TRB.Classes.ThresholdData
---@return boolean
local function IsSpellLineGated(line, state, data)
	local attributes = line.spell.attributes
	line.known = nil
	if (attributes.stealth and not state.isStealthed) or (attributes.stances ~= nil and not attributes.stances[state.stance]) or line.isUntaken then
		return true
	elseif not data.requireKnown then
		return false
	end
	-- Asked on every pass: a rank can resolve after the spellbook event that announced it.
	line.known = line.spell:IsKnown()
	return not line.known
end

---A tracked cooldown's state as a line's draw reads it, or nil while the draw also follows its time left.
---@param line TRB.Classes.ThresholdLine
---@param cooldown TRB.Classes.SnapshotCooldown
---@return integer?
local function GetCooldownDrawKey(line, cooldown)
	if line.hideWindow ~= nil and line:IsCooldownUnusable() then
		return nil
	end
	return cooldown:GetStateKey()
end

---Reads what the lines that follow their cooldown's time left go by: the GCD and the spec's own seconds.
---@param list TRB.Classes.ThresholdLineList
---@param state TRB.Classes.ThresholdState
---@return integer # Moves with either
local function ReadCooldownTiming(list, state)
	local gcdTime = TRB.Functions.Character:GetCurrentGCDTime()
	local colorSeconds = list.hasCooldownColors and list.snowflakes.cooldownColor.getSeconds(state) or 0
	if list.gcdTime ~= gcdTime or list.colorSeconds ~= colorSeconds then
		list.gcdTime, list.colorSeconds = gcdTime, colorSeconds
		list.timing = list.timing + 1
	end
	return list.timing
end

---Which side of its cooldown's windows a line is on, from a time left that isn't secret.
---@param line TRB.Classes.ThresholdLine
---@param remaining number
---@return integer
local function GetCooldownSide(line, remaining)
	local hideSeconds, colorSeconds = line.hideSeconds, line.colorSeconds
	return (hideSeconds ~= nil and hideSeconds > 0 and remaining > hideSeconds and 1 or 0)
		+ (colorSeconds ~= nil and remaining > 0 and remaining <= colorSeconds and 2 or 0)
end

---Records what a line that follows its cooldown's time left was drawn by.
---@param line TRB.Classes.ThresholdLine
---@param list TRB.Classes.ThresholdLineList
---@param hides boolean # Whether it goes by its hide window
---@param takesColor boolean # Whether it goes by its cooldown color
---@param currentTime number
local function RecordTimeLeft(line, list, hides, takesColor, currentTime)
	line.hideSeconds = hides and GetCooldownWindowSeconds(line.hideWindow) or nil
	line.colorSeconds = takesColor and list.colorSeconds or nil
	line.timeCurveLevel = line.frame.trbCurveLevel
	local endsAt = line.cooldown.endsAt
	line.heldSide = endsAt ~= nil and GetCooldownSide(line, endsAt - currentTime) or nil
end

---Whether a line that follows its cooldown's time left still stands. What a widget resolves from a secret time is
---written again here, since nothing in Lua sees it change.
---@param line TRB.Classes.ThresholdLine
---@param cooldown TRB.Classes.SnapshotCooldown
---@param currentTime number
---@return boolean
local function HoldsTimeLeft(line, cooldown, currentTime)
	local endsAt = cooldown.endsAt
	if endsAt ~= nil then
		return GetCooldownSide(line, endsAt - currentTime) == line.heldSide
	end
	if not line.isDrawn then
		return true
	end
	local frame, durationObject = line.frame, cooldown:GetDurationObject()
	if line.hasTimeCurve then
		if durationObject == nil or frame.trbCurveLevel ~= line.timeCurveLevel or frame.trbCurveIconLevel ~= line.cache.iconLayoutLevel then
			return false
		end
		if line.timeCurve ~= nil then
			local result = durationObject:EvaluateRemainingDuration(line.timeCurve)
			local resultType = type(result)
			if resultType ~= "table" and resultType ~= "userdata" then
				return false
			end
			TRB.Functions.Color:SetThresholdColorFromCurve(frame, result)
		end
	end
	if frame.trbGateCurve ~= nil then
		ApplyCooldownGateAlpha(frame, durationObject, frame.trbGateCurve)
	end
	return true
end

---Whether a spell is still as usable as the line's rule found it, reading it again when that's due.
---@param line TRB.Classes.ThresholdLine
---@param spell TRB.Classes.SpellThreshold|TRB.Classes.SpellComboPointThreshold
---@return boolean
local function HoldsUsable(line, spell)
	if line.usable == nil then
		-- Only the floor's re-read notices a change that fired no event, so a line no rule asked about keeps it.
		spell:RefreshStaleUsable()
		return true
	end
	return spell:IsUsable() == line.usable
end

---Draws a spell line its rules show, and records what the draw read.
---@param line TRB.Classes.ThresholdLine
---@param nodeFrame Frame
---@param scale integer # The list's scale, or 0 when nothing recorded can stand for this draw
---@param cooldownKey integer|boolean? # From GetCooldownDrawKey, or false for a line following no cooldown
---@param range any # The raw range result
local function DrawSpellLine(line, nodeFrame, scale, cooldownKey, range)
	local Threshold = TRB.Functions.Threshold
	local bar, pass = line.bar, line.pass
	local node, settings = bar.node, pass.settings
	local spell, key, frame, cache = line.spell, line.key, line.frame, line.cache
	local isDrawn = Threshold:AdjustThresholdDisplay(spell, key, frame, true, line.frameLevel, line.pairOffset, line.color, line.snapshot, settings, line.dictEntry, bar.barSettings, nil, cache)
	Threshold:RepositionThreshold(settings, key, frame, isDrawn, nodeFrame, line.resourceAmount, bar.maxResource, nil, bar.barSettings, node.width, node.height, cache)
	if pass.layoutActive then
		TrackIconLayout(frame, nodeFrame, key, isDrawn, line.dictEntry.icon, cache)
	end
	if line.costCurve ~= nil then
		-- The draw can write over what a curve painted, so the next pass applies it again.
		line.costCurve.power = nil
	end
	line.isDrawn = isDrawn
	if cooldownKey == nil or scale == 0 then
		-- This draw goes unrecorded, so no earlier one describes the line.
		line.drawnScale = nil
		return
	end
	line.drawnScale, line.drawnShown = scale, frame.trbShown
	line.drawnColor, line.drawnLevel, line.drawnAmount = line.color, line.frameLevel, line.resourceAmount
	line.drawnCooldown, line.drawnRange = cooldownKey, range
end

---Draws one bar's built-in spell threshold lines. Spell data drives the generic rules; spells flagged
---`isSnowflake`, and rules that go by a spell's attribute, go through the snowflakes the spec passes in.
---@param bar TRB.Classes.ThresholdBar
---@param state TRB.Classes.ThresholdState
---@param data TRB.Classes.ThresholdData
---@param snowflakes TRB.Classes.ThresholdSnowflakes?
function TRB.Functions.Threshold:UpdateSpellThresholds(bar, state, data, snowflakes)
	local settings = state.settings
	local node = bar.node
	local nodeFrame = node:GetFrame()
	local pass = self:BeginDisplayPass(settings)
	local layoutActive = pass.layoutActive
	local caches = TRB.Data.cache
	local list = node.spellLines
	if list == nil or list.passVersion ~= pass.version or list.spells ~= data.thresholdSpells
		or list.learnedVersion ~= caches.thresholdLearnedVersion or list.frames ~= node:GetThresholds()
		or list.caches ~= caches.values.threshold or list.snapshots ~= state.snapshotData.snapshots
		or list.bar ~= bar or list.state ~= state or list.data ~= data or list.snowflakes ~= snowflakes
		or list.resourceType ~= bar.resourceType or list.barSettings ~= bar.barSettings then
		list = BuildSpellLines(node, pass, bar, state, data, snowflakes)
	end

	local count, maxResource = list.count, bar.maxResource
	if count > 0 then
		local ranges, costs = caches.values.range, caches.values.resource
		-- Positioning falls back to the character's maximum without one, which no record follows.
		local scale = 0
		local barBlock = bar.barSettings or settings.bar
		if barBlock ~= nil and maxResource ~= nil and maxResource ~= 0 then
			if list.max ~= maxResource or list.width ~= node.width or list.height ~= node.height
				or list.direction ~= barBlock.fillDirection or list.border ~= barBlock.border or list.rangeInfo ~= caches.values.rangeInfo then
				list.max, list.width, list.height = maxResource, node.width, node.height
				list.direction, list.border, list.rangeInfo = barBlock.fillDirection, barBlock.border, caches.values.rangeInfo
				list.scale = list.scale + 1
			end
			scale = list.scale
		end
		local hasNoComboPoints = list.hasFinishers and (state.snapshotData.attributes.resource2 or 0) == 0
		if list.rulesScale ~= scale or list.isStealthed ~= state.isStealthed or list.stance ~= state.stance or list.hasNoComboPoints ~= hasNoComboPoints then
			list.rulesScale, list.isStealthed, list.stance, list.hasNoComboPoints = scale, state.isStealthed, state.stance, hasNoComboPoints
			list.rules = list.rules + 1
		end
		local rules = list.rules
		local timing = list.timedCount > 0 and ReadCooldownTiming(list, state) or nil
		-- Until an event or the floor calls for a new read, every line's last answer stands.
		local usableGeneration = TRB.Classes.SpellBase.GetUsableGeneration()
		local usableStands = list.usableGeneration == usableGeneration and state.currentTime < list.usableUntil
		local usableUntil = math.huge
		local overColor, overLevel = pass.overColor, pass.frameLevels.thresholdOver

		for i = 1, count do
			local line = list[i]
			local spell, frame, cooldown, heldRange = line.spell, line.frame, line.cooldown, line.heldRange
			-- A line is left alone until something its rules or its last draw read changes.
			if line.heldRules ~= rules
				or (costs[line.costKey] ~= line.heldCost and spell:GetPrimaryResourceCost() ~= line.heldCost)
				or (cooldown ~= nil and cooldown:GetStateKey() ~= line.heldCooldown)
				or (heldRange ~= nil and ranges[line.rangeId] ~= heldRange and spell:GetRangeResult() ~= heldRange)
				or frame.trbShown ~= line.heldShown or (line.heldDrawn and line.cache.frameLevel == nil)
				or (line.known ~= nil and spell:IsKnown() ~= line.known)
				or not (usableStands or HoldsUsable(line, spell))
				or (line.hasCostCurve and not line:HoldsCostCurve())
				or (line.heldTiming ~= nil and (line.heldTiming ~= timing or not HoldsTimeLeft(line, cooldown, state.currentTime))) then
				local cost = spell:GetPrimaryResourceCost()
				line.resourceAmount = cost
				line.usable, line.cooldownUnusable, line.hasCostCurve = nil, nil, nil
				line.hasTimeCurve, line.timeCurve = nil, nil
				line.show = true
				line.color, line.frameLevel = overColor, overLevel

				local before = line.before
				if before == nil or not before(line) then
					local handler = line.handler
					if line.isGated and IsSpellLineGated(line, state, data) then
						line.show = false
					elseif handler ~= nil then
						handler(line)
					elseif line.resourceAmount == 0 then
						line.show = false
					elseif spell.hasCooldown then
						line:ColorByCooldown()
					else
						line:ColorByUsable()
					end
				end

				if line.resourceAmount == nil or line.resourceAmount > maxResource then
					line.show = false
				end

				local finisher = line.finisher
				if finisher ~= nil then
					finisher(line)
				end
				local takesColor = line.show and line.cooldownColor ~= nil and cooldown ~= nil and cooldown.onCooldown
				if takesColor then
					timing = timing or ReadCooldownTiming(list, state)
					line:ColorInCooldownWindow(list.colorSeconds)
				end

				if line.usable == nil and not usableStands then
					-- The floor's re-read, as in HoldsUsable.
					spell:RefreshStaleUsable()
				end

				local cache = line.cache
				local isShowing, range, isRedrawn = line.show and line.canDraw, nil, false
				---@type integer|boolean?
				local cooldownKey = false
				if isShowing then
					if cooldown ~= nil then
						cooldownKey = GetCooldownDrawKey(line, cooldown)
					end
					range = line:GetRange()
					-- An unchanged line's last draw still stands. The overlap layout hands a drawn line's levels back by clearing frameLevel.
					if line.drawnScale ~= scale or line.drawnColor ~= line.color or line.drawnLevel ~= line.frameLevel
						or line.drawnAmount ~= line.resourceAmount or line.drawnCooldown ~= cooldownKey or line.drawnRange ~= range
						or line.drawnShown ~= frame.trbShown or (line.isDrawn and cache.frameLevel == nil) then
						DrawSpellLine(line, nodeFrame, scale, cooldownKey, range)
						isRedrawn = cooldownKey ~= nil
					end
				else
					if line.color == nil then
						-- A curve owned the color, so the next plain one is written again.
						cache.color = nil
					end
					if frame.trbShown ~= false or cache.layoutDrawn then
						SetLineShown(frame, false)
						UntrackIconLayout(frame, cache)
					end
				end

				-- A spell with no known cost is asked again on every pass, and a draw can write over a curve.
				local heldTiming = nil
				if line.isSteady and cost ~= nil and scale ~= 0 and line.hasCostCurve ~= false and line.hasTimeCurve ~= false
					and not (line.hasTimeCurve and (isRedrawn or frame.trbCurveLevel == nil)) then
					line.heldRules, line.heldCost, line.heldRange = rules, cost, range
					line.heldCooldown = cooldown ~= nil and cooldown:GetStateKey() or nil
					line.heldShown, line.heldDrawn = frame.trbShown, isShowing and line.isDrawn
					if isShowing and (takesColor or cooldownKey == nil) then
						timing = timing or ReadCooldownTiming(list, state)
						heldTiming = timing
						RecordTimeLeft(line, list, cooldownKey == nil, takesColor, state.currentTime)
					end
				else
					line.heldRules = nil
				end
				if heldTiming ~= line.heldTiming then
					list.timedCount = list.timedCount + (heldTiming ~= nil and 1 or 0) - (line.heldTiming ~= nil and 1 or 0)
					line.heldTiming = heldTiming
				end
			end

			if not usableStands and spell.usableUntil < usableUntil then
				usableUntil = spell.usableUntil
			end
		end
		if not usableStands then
			list.usableGeneration, list.usableUntil = usableGeneration, usableUntil
		end
	end

	-- The node's spell lines set the layout's settings; custom lines on it follow them, even with no spell line drawn.
	local iconSettings = layoutActive and settings.thresholds.icons or nil
	local layout = iconLayouts[nodeFrame] or (layoutActive and NewIconLayout(nodeFrame)) or nil
	if layout ~= nil and layout.iconSettings ~= iconSettings then
		layout.iconSettings = iconSettings
		MarkIconLayoutDirty(layout)
	end
	if layoutActive then
		FlushIconLayouts(settings)
	end
end

-- Threshold spells whose line has a sound, by spec cache settings table. Rebuilt by RefreshThresholdAudio.
local thresholdAudioSpells = {}

---Rebuilds the threshold spells with a line sound for every cached spec. Call after the threshold spell
---list or any line's sound setting changes.
function TRB.Functions.Threshold:RefreshThresholdAudio()
	wipe(thresholdAudioSpells)
	local barGroups = TRB.Frames.barGroups --[[@as TRB.Classes.BarGroups?]]
	for _, specCache in pairs(TRB.Data.specCache) do
		local settings = specCache.settings
		-- An unfilled spec cache has no thresholds yet.
		local dictionary = settings ~= nil and settings.thresholds ~= nil and settings.thresholds.thresholdDictionary or nil
		if dictionary ~= nil then
			local spells = nil
			for _, spell in ipairs(TRB.Data.cache.thresholdSpells) do
				local dictEntry = dictionary[spell.settingKey]
				local audio = dictEntry and dictEntry.audio
				if spell.canHaveAudioCue == true and audio ~= nil and audio.enabled and audio.sound
					and (barGroups == nil or not TRB.Functions.Bar:IsDisplaced(barGroups, spell.barTarget)) then
					spells = spells or {}
					spells[#spells + 1] = spell
				end
			end
			thresholdAudioSpells[settings] = spells
		end
	end
end

---Plays a threshold line's sound once when `condition` turns true, and re-arms when it turns false.
---@param snapshotData TRB.Classes.SnapshotData
---@param settingKey string
---@param audio table # The line's `thresholdDictionary` audio entry
---@param condition boolean
function TRB.Functions.Threshold:LatchThresholdCue(snapshotData, settingKey, audio, condition)
	local cues = snapshotData.audio.thresholdCues or {}
	snapshotData.audio.thresholdCues = cues
	if condition then
		if not cues[settingKey] then
			-- First evaluation (login, spec change) only records the state, as AudioCues does.
			local isBaseline = cues[settingKey] == nil
			cues[settingKey] = true
			if not isBaseline and (audio.playOutOfCombat ~= false or TRB.Data.character.inCombat) then
				PlaySoundFile(TRB.Functions.LibSharedMedia:ResolveSound(audio.soundName, audio.sound), TRB.Data.settings.core.audio.channel.channel)
			end
		end
	else
		cues[settingKey] = false
	end
end

---Plays the Thresholds tab line sounds. Runs apart from drawing, so a sound plays while its bar is hidden.
---@param settings table # The spec cache settings, or the displayed form's
---@param snapshotData TRB.Classes.SnapshotData
---@param resourceType Enum.PowerType? # When set, spells costing another resource stay silent (Druid forms)
---@param barTarget string? # When set, only spells drawn on this bar; nil covers every bar
function TRB.Functions.Threshold:UpdateSpellThresholdAudio(settings, snapshotData, resourceType, barTarget)
	local spells = thresholdAudioSpells[settings]
	if spells == nil then
		return
	end
	local dictionary = settings.thresholds.thresholdDictionary
	for _, spell in ipairs(spells) do
		local dictEntry = dictionary[spell.settingKey]
		local audio = dictEntry and dictEntry.audio
		-- Re-checked live so a missed refresh can only silence a sound, never play one turned off.
		if audio ~= nil and audio.enabled and audio.sound and (barTarget == nil or spell.barTarget == barTarget)
			and (resourceType == nil or spell.primaryResourceType == resourceType) then
			self:LatchThresholdCue(snapshotData, spell.settingKey, audio, spell:IsUsable())
		end
	end
end

-- Custom Color Indicators that follow a threshold line's state.
TRB.Functions.Threshold.CONDITION_SOURCE = "threshold"

---@enum TRB.ThresholdConditionState
TRB.Functions.Threshold.ConditionState = {
	USABLE = "usable",
	UNUSABLE = "unusable",
	ON_COOLDOWN = "onCooldown",
	OUT_OF_RANGE = "outOfRange",
	IN_RANGE = "inRange",
	STATIC = "static",
}
local ConditionState = TRB.Functions.Threshold.ConditionState

-- Conditions whose line's Color Mode no longer offers their state, judged by SyncIndicatorColors; they stay off.
local colorModeMismatches = setmetatable({}, { __mode = "k" })

-- The `colors.threshold` key each state recolors with; In Range shares Usable's.
local conditionStateColorKeys = {
	[ConditionState.USABLE] = "over",
	[ConditionState.UNUSABLE] = "under",
	[ConditionState.ON_COOLDOWN] = "unusable",
	[ConditionState.OUT_OF_RANGE] = "outOfRange",
	[ConditionState.IN_RANGE] = "over",
}

---Whether a threshold line's state holds right now, from the same reads its line uses, or nil when the line isn't
---learned or its color mode changed. Out of combat a spell is never out of range, as on the line.
---@param condition TRB.CustomIndicatorCondition
---@return boolean?
function TRB.Functions.Threshold:ReadCondition(condition)
	local spell = TRB.Data.cache.thresholdSpellsByKey[condition.settingKey]
	if spell == nil or colorModeMismatches[condition] then
		return nil
	end

	local state = condition.state
	if state == ConditionState.USABLE then
		return spell:IsUsable()
	elseif state == ConditionState.UNUSABLE then
		return not spell:IsUsable()
	elseif state == ConditionState.ON_COOLDOWN then
		local snapshot = TRB.Data.snapshotData.snapshots[spell.id]
		return snapshot ~= nil and snapshot.cooldown:IsUnusable()
	elseif state == ConditionState.STATIC then
		return true
	end

	local outOfRange = TRB.Data.character.inCombat and not spell:GetIsSpellInRange()
	if state == ConditionState.OUT_OF_RANGE then
		return outOfRange
	end
	return state == ConditionState.IN_RANGE and not outOfRange
end

---The color a threshold line shows in a state, after Use Global and the line's own overrides. A state the
---line hides keeps the shared color.
---@param className string
---@param specName string
---@param settingKey string
---@param state string # A ConditionState value
---@return string?
function TRB.Functions.Threshold:GetConditionStateColor(className, specName, settingKey, state)
	local settings = TRB.Data.settings
	local spec = settings[className] ~= nil and settings[className][specName] or nil
	if spec == nil or spec.colors == nil or spec.colors.threshold == nil then
		return nil
	end

	local global = settings.core.global[className] ~= nil and settings.core.global[className][specName] or nil
	local shared = (global ~= nil and global.thresholdColors) and settings.core.colors.threshold or spec.colors.threshold
	local dictionary = spec.thresholds ~= nil and spec.thresholds.thresholdDictionary or nil
	local dictEntry = dictionary ~= nil and dictionary[settingKey] or nil
	local overrides = dictEntry ~= nil and dictEntry.colors or nil

	if state == ConditionState.STATIC then
		-- Until a static color is picked, match the Thresholds tab's static swatch, which shows the spec's own Under color.
		local staticColor = overrides ~= nil and overrides.staticColor or nil
		return (staticColor ~= nil and staticColor.color) or spec.colors.threshold.under.color
	end

	local colorKey = conditionStateColorKeys[state]
	local entry = colorKey ~= nil and shared[colorKey] or nil
	if entry == nil then
		return nil
	end
	local override = overrides ~= nil and overrides[colorKey] or nil
	local mode = colorKey == "outOfRange" and GetOorMode(override) or GetMode(override)
	if mode == "override" and override ~= nil and override.color ~= nil then
		return override.color
	end
	return entry.color
end

---Whether a line is in Static color mode, where it offers only the Static state.
---@param spec table # The spec's raw settings
---@param settingKey string
---@return boolean
function TRB.Functions.Threshold:IsLineStatic(spec, settingKey)
	local dictionary = spec.thresholds ~= nil and spec.thresholds.thresholdDictionary or nil
	local dictEntry = dictionary ~= nil and dictionary[settingKey] or nil
	return dictEntry ~= nil and dictEntry.colors ~= nil and dictEntry.colors.colorMode == "static"
end

---Whether a condition's line changed Color Mode after it was picked, so the line no longer offers its state.
---@param condition TRB.CustomIndicatorCondition
---@return boolean
function TRB.Functions.Threshold:IsColorModeMismatched(condition)
	return colorModeMismatches[condition] == true
end

---Points a spec's threshold Color Indicators at their lines' current state colors, and judges whether each line's
---Color Mode still offers its state. Runs whenever a threshold color, a color mode, or the Use Global choice behind them changes.
---@param className string
---@param specName string
function TRB.Functions.Threshold:SyncIndicatorColors(className, specName)
	local spec = TRB.Data.settings[className] ~= nil and TRB.Data.settings[className][specName] or nil
	if spec == nil or spec.colors == nil or spec.colors.shared == nil or spec.colors.shared.indicatorColors == nil then
		return
	end

	for _, indicator in pairs(spec.colors.shared.indicatorColors) do
		local conditions = type(indicator) == "table" and indicator.custom ~= nil and indicator.custom.conditions or nil
		local condition = conditions ~= nil and conditions[1] or nil
		if condition ~= nil and condition.source == self.CONDITION_SOURCE then
			colorModeMismatches[condition] = (self:IsLineStatic(spec, condition.settingKey) ~= (condition.state == ConditionState.STATIC)) or nil
			local color = self:GetConditionStateColor(className, specName, condition.settingKey, condition.state)
			if color ~= nil then
				if indicator.color ~= color then
					-- This can run with the options window closed.
					TRB.Functions.Color:InvalidateIndicatorPass()
				end
				indicator.color = color
				indicator.color2 = color
			end
			indicator.gradientDirection = "disabled"
		end
	end
end

---SyncIndicatorColors for every spec, for an edit that can reach several of them.
function TRB.Functions.Threshold:SyncAllIndicatorColors()
	for _, entry in pairs(TRB.Data.specRegistry) do
		self:SyncIndicatorColors(entry.className, entry.specName)
	end
end

---Whether a spec has a threshold Color Indicator that needs range checks.
---@param className string
---@param specName string
---@return boolean
function TRB.Functions.Threshold:UsesRangeConditions(className, specName)
	local spec = TRB.Data.settings[className] ~= nil and TRB.Data.settings[className][specName] or nil
	local shared = spec ~= nil and spec.colors ~= nil and spec.colors.shared or nil
	if shared == nil or shared.indicatorColors == nil then
		return false
	end

	for _, indicator in pairs(shared.indicatorColors) do
		local conditions = type(indicator) == "table" and indicator.custom ~= nil and indicator.custom.conditions or nil
		if conditions ~= nil then
			for _, condition in ipairs(conditions) do
				if condition.source == self.CONDITION_SOURCE
					and (condition.state == ConditionState.OUT_OF_RANGE or condition.state == ConditionState.IN_RANGE) then
					return true
				end
			end
		end
	end
	return false
end

---Adds the threshold lines a spec's On Cooldown Color Indicators follow to keys, by setting key.
---@param className string
---@param specName string
---@param keys table<string, boolean>
function TRB.Functions.Threshold:AddCooldownConditionKeys(className, specName, keys)
	local spec = TRB.Data.settings[className] ~= nil and TRB.Data.settings[className][specName] or nil
	local shared = spec ~= nil and spec.colors ~= nil and spec.colors.shared or nil
	if shared == nil or shared.indicatorColors == nil then
		return
	end

	for _, indicator in pairs(shared.indicatorColors) do
		local conditions = type(indicator) == "table" and indicator.custom ~= nil and indicator.custom.conditions or nil
		if conditions ~= nil then
			for _, condition in ipairs(conditions) do
				if condition.source == self.CONDITION_SOURCE and condition.state == ConditionState.ON_COOLDOWN and condition.settingKey ~= nil then
					keys[condition.settingKey] = true
				end
			end
		end
	end
end
