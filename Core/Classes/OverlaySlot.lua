local _, TRB = ...
TRB.Classes = TRB.Classes or {}

--[[
	OverlaySlot: A named overlay attachment on a BarNode.
	Each slot manages up to three overlay frame types (overlay, appended, inset)
	independently. Multiple slots can coexist on the same BarNode (e.g., "casting"
	on the primary bar, "absorb" on the health bar).
]]

---@class TRB.Classes.OverlaySlot
---@field public slotName string # Unique name for this slot (e.g., "casting", "absorb")
---@field public parentNode TRB.Classes.BarNode # Back-reference to the owning BarNode
---@field public texture string? # Last-applied texture path (for RefreshAppearance)
---@field public color string|TRB.Classes.Settings.ColorEntry|TRB.Classes.Settings.ColorGradientEntry? # Last-applied color entry (for RefreshAppearance)
---@field public spendingColor string|TRB.Classes.Settings.ColorGradientEntry? # Last-applied spending color entry (for inset overlay on spend)
---@field public fullHeight boolean? # When true, the overlay extends through the bar's border area vertically
---@field public healthInputs table? # Inputs of the last health overlay update (Bar.lua HealthOverlayUnchanged)
---@field public drawnAmount number? # Casting amount the overlays last finished drawing, 0 with both empty; nil forces the next draw
---@field public drawnMax number? # The rest of what that draw read (Bar.lua UpdateCastingResourceOverlay)
---@field public drawnPass integer?
---@field public drawnCasting table?
---@field public drawnSpending table?
---@field public drawnTexture string?
---@field public overlayFrame StatusBar? # Full-bar overlay StatusBar
---@field private _overlayTexturePath string? # Last overlay texture applied, so repeat writes are skipped
---@field private _overlayColor TRB.Classes.OverlaySlot.ColorRecord # Last overlay fill applied, so repeat writes are skipped
---@field private _overlayGradientActive boolean?
---@field public appendedClipFrame Frame? # Clip container for the appended overlay
---@field public appendedOverlayFrame StatusBar? # StatusBar inside clip, anchored to fill's RIGHT edge
---@field public appendedOverlayReady boolean? # One-frame readiness guard for appended overlay
---@field private _appendedAnchored boolean? # Whether the _ap* fields hold the geometry the appended clip was anchored with
---@field private _appendedValue number? # The appended overlay's plain value as last written
---@field private _appendedMin number?
---@field private _appendedMax number?
---@field private _appendedTexturePath string?
---@field private _appendedColor TRB.Classes.OverlaySlot.ColorRecord
---@field private _appendedGradientActive boolean?
---@field public insetClipFrame Frame? # Clip container for the inset overlay
---@field public insetOverlayFrame StatusBar? # Reverse-fill StatusBar inside clip
---@field public insetOverlayReady boolean? # One-frame readiness guard for inset overlay
---@field private _insetAnchored boolean? # Whether the _in* fields hold the geometry the inset clip was anchored with
---@field private _insetValue number? # The inset overlay's plain value as last written
---@field private _insetMin number?
---@field private _insetMax number?
---@field private _endCapShownClip Frame? # The end cap clip _endCapShown was written to
---@field private _endCapShown boolean?
---@field private _insetTexturePath string?
---@field private _insetColor TRB.Classes.OverlaySlot.ColorRecord
---@field private _insetGradientActive boolean?
---@field public castProbeFrame StatusBar? # Invisible twin of the parent bar, filled as far as the parent will be once the cast is done
---@field public gainClipFrame Frame? # Clip inside appendedClipFrame that ends where the probe's fill does
---@field public costClipFrame Frame? # Clip inside insetClipFrame that starts there, or covers the bar for a cost that empties it
---@field private _castAmount number? # Cast amount and maximum the probe's range was last set for
---@field private _castMax number?
---@field private _castEmptiesBar boolean? # Whether the cost last drawn leaves nothing
---@field public rangeBoundsClipFrame Frame? # Outer clip trimming the range overlays to the inner bar
---@field public rangeClipFrame Frame? # Clip container tracking the fill edge for the range overlays
---@field public rangeShutterFrames Frame[]? # Clip container per range, holding that range's gate open only while the next range's gate is shut
---@field public rangeProbeFrames StatusBar[]? # Invisible fixed-width twin of each gate, whose fill edge anchors the shutter below it
---@field public rangeOverlayFrames StatusBar[]? # Gate StatusBars inside the range clip, one per range, plus index 0 for the baseline
---@field public rangeActiveCount integer? # Number of ranges currently in use, which sets where the shutter chain ends
---@field public rangeOverlayReady boolean? # One-frame readiness guard for range overlays
---@field public rangeTexture string? # Last-applied range gate texture path (for RefreshAppearance)
---@field public rangeColors table<integer, string|TRB.Classes.Settings.ColorGradientEntry> # Last-applied color entry per range gate
---@field private _rangeAnchorSig string? # Geometry the range clip was anchored with
---@field private _rangeTexturePaths table<integer, string> # Last texture per range gate
---@field private _rangeColorRecords table<integer, TRB.Classes.OverlaySlot.ColorRecord> # Last fill per range gate
---@field private _rangeGradientActive table<integer, boolean>
---@field private _rangeThresholds table<integer, number> # Threshold last written per range gate
---@field private _rangeShown table<integer, boolean> # Shown state last written per range gate
---@field private _parentFillHidden boolean? # Parent fill state last written by SetParentFillHidden
---@field private _parentFillVersion integer? # The parent's appearanceVersion at that write
---@field public endCapClipFrame Frame? # Clip container for the end cap band
---@field public endCapFrame TRB.Classes.OverlaySlot.EndCapBand? # Fixed-width band anchored to the fill's leading edge
---@field public endCapPinnedClipFrame Frame? # Clip ending where endCapFrame starts, inside endCapClipFrame
---@field public endCapPinnedFrame TRB.Classes.OverlaySlot.EndCapBand? # Band pinned to the inner bar end, the cap's front once the fill reaches the border
---@field public endCapReady boolean? # One-frame readiness guard for the end cap
---@field public endCapWidth number? # Configured fill-axis width of the end cap in pixels
---@field private _endCapColor string? # Last end cap color applied
---@field private _endCapColorFlat boolean? # Whether _endCapColor is current, since nil is a valid color
---@field public fillTintBoundsFrame Frame? # Outer clip trimming the fill tint to the inner bar
---@field public fillTintClipFrame Frame? # Clip container tracking the fill edge for the fill tint
---@field public fillTintFrame StatusBar? # Always-full copy of the parent's fill inside the clip
---@field public fillTintTexture Texture? # The fill tint's own fill texture, which takes the tint
---@field public fillTintReady boolean? # Whether the fill tint is anchored, so it may show
---@field private _fillTintTexturePath string|integer? # Last texture copied from the parent
---@field private _fillTintShown boolean? # Shown state last written, so repeat writes are skipped
TRB.Classes.OverlaySlot = {}
TRB.Classes.OverlaySlot.__index = TRB.Classes.OverlaySlot

---@class TRB.Classes.OverlaySlot.ColorRecord
---@field public set boolean? # False or nil forces the next write
---@field public gradient boolean?
---@field public color1 string?
---@field public color2 string?
---@field public direction string?

---Records the fill an overlay is given, returning true when it already has exactly that fill.
---@param record TRB.Classes.OverlaySlot.ColorRecord
---@param gradient boolean
---@param color1 string?
---@param color2 string?
---@param direction string?
---@return boolean
local function ColorUnchanged(record, gradient, color1, color2, direction)
	if record.set and record.gradient == gradient and record.color1 == color1 and record.color2 == color2
		and record.direction == direction then
		return true
	end
	record.set, record.gradient, record.color1, record.color2, record.direction = true, gradient, color1, color2, direction
	return false
end

---Returns a range gate's fill record, creating it on first use.
---@private
---@param index integer
---@return TRB.Classes.OverlaySlot.ColorRecord
function TRB.Classes.OverlaySlot:GetRangeColorRecord(index)
	local record = self._rangeColorRecords[index]
	if record == nil then
		record = {}
		self._rangeColorRecords[index] = record
	end
	return record
end

---Creates a new OverlaySlot. No frames are created until explicitly requested.
---@param parentNode TRB.Classes.BarNode # The BarNode this slot belongs to
---@param slotName string # Unique identifier for this slot
---@return TRB.Classes.OverlaySlot
function TRB.Classes.OverlaySlot:New(parentNode, slotName)
	local self = {}
	setmetatable(self, TRB.Classes.OverlaySlot)

	self.slotName = slotName
	self.parentNode = parentNode
	self.texture = nil
	self.color = nil
	self.spendingColor = nil
	self.fullHeight = false
	self.overlayFrame = nil
	self._overlayColor = {}
	self._appendedColor = {}
	self._insetColor = {}
	self.appendedClipFrame = nil
	self.appendedOverlayFrame = nil
	self.appendedOverlayReady = nil
	self.insetClipFrame = nil
	self.insetOverlayFrame = nil
	self.insetOverlayReady = nil
	self.rangeBoundsClipFrame = nil
	self.rangeClipFrame = nil
	self.rangeShutterFrames = nil
	self.rangeProbeFrames = nil
	self.rangeOverlayFrames = nil
	self.rangeActiveCount = nil
	self.rangeOverlayReady = nil
	self.rangeTexture = nil
	self.rangeColors = {}
	self._rangeTexturePaths = {}
	self._rangeColorRecords = {}
	self._rangeGradientActive = {}
	self._rangeThresholds = {}
	self._rangeShown = {}
	self.endCapClipFrame = nil
	self.endCapFrame = nil
	self.endCapPinnedClipFrame = nil
	self.endCapPinnedFrame = nil
	self.endCapReady = nil
	self.endCapWidth = nil
	self.fillTintBoundsFrame = nil
	self.fillTintClipFrame = nil
	self.fillTintFrame = nil
	self.fillTintTexture = nil
	self.fillTintReady = nil

	return self
end

---Sets whether this overlay should extend vertically through the bar border area.
---@param fullHeight boolean?
function TRB.Classes.OverlaySlot:SetFullHeight(fullHeight)
	fullHeight = fullHeight == true
	if self.fullHeight ~= fullHeight then
		self.fullHeight = fullHeight
		self:Reanchor()
	end
end

---Gets the TOPLEFT/BOTTOMRIGHT corner offsets for anchoring an overlay (or its clip frame) to the
---parent bar, honoring fill orientation and the fullHeight option. The FILL axis is always inset by
---the border so the overlay is trimmed to the inner bar (matching the visible primary fill). The
---CROSS axis (perpendicular to the fill) is inset by the border normally, or 0 when fullHeight is set,
---so the overlay overlaps the borders in the orientation opposite its fill.
---@param fillDirection trbFillDirection?
---@return number leftXOffset
---@return number topYOffset
---@return number rightXOffset
---@return number bottomYOffset
function TRB.Classes.OverlaySlot:GetAnchorInsets(fillDirection)
	local parent = self.parentNode
	local border = parent and parent.border or 0
	local crossInset = self.fullHeight and 0 or border
	fillDirection = fillDirection or (parent and parent.fillDirection) or "leftRight"
	if TRB.Functions.Bar:IsVerticalFill(fillDirection) then
		-- Fill axis vertical (top/bottom = border); cross axis horizontal (left/right = crossInset)
		return crossInset, -border, -crossInset, border
	end
	-- Fill axis horizontal (left/right = border); cross axis vertical (top/bottom = crossInset)
	return border, -crossInset, -border, crossInset
end

---Gets the corner offsets for an appended/inset/range clip frame, the same inner-bar trim as GetAnchorInsets.
---Overlays draw above the border, so an untrimmed cross axis rounds a pixel onto it at a fractional scale.
---@param fillDirection trbFillDirection?
---@return number leftXOffset
---@return number topYOffset
---@return number rightXOffset
---@return number bottomYOffset
function TRB.Classes.OverlaySlot:GetClipInsets(fillDirection)
	return self:GetAnchorInsets(fillDirection)
end

---Gets the parent's current fill ratio without leaking secret values into layout math.
---@return number?
function TRB.Classes.OverlaySlot:GetParentFillRatio()
	local frame = self.parentNode and self.parentNode.frame
	if frame == nil or frame.GetMinMaxValues == nil or frame.GetValue == nil then
		return nil
	end

	-- The value first: where it is secret, that settles the answer in one read.
	local value = frame:GetValue()
	if value == nil or issecretvalue(value) then
		return nil
	end
	local minValue, maxValue = frame:GetMinMaxValues()
	if minValue == nil or maxValue == nil or issecretvalue(minValue) or issecretvalue(maxValue) or maxValue == minValue then
		return nil
	end

	return math.max(0, math.min(1, (value - minValue) / (maxValue - minValue)))
end

-- ============================================================================
-- Generic Overlay (full-bar fill from left)
-- ============================================================================

---Creates a generic overlay StatusBar on top of the parent node's primary fill.
---The overlay is anchored within the border insets and draws above the primary fill.
---Idempotent: calling this multiple times is safe.
function TRB.Classes.OverlaySlot:CreateOverlay()
	if self.overlayFrame then
		return
	end

	local parent = self.parentNode
	local frameName = parent.name .. "_" .. self.slotName .. "_Overlay"
	local overlay = CreateFrame("StatusBar", frameName, parent.frame)
	overlay:SetFrameLevel(parent.frame:GetFrameLevel() + 1)
	local lX, tY, rX, bY = self:GetAnchorInsets(parent.fillDirection)
	overlay:SetPoint("TOPLEFT", parent.frame, "TOPLEFT", lX, tY)
	overlay:SetPoint("BOTTOMRIGHT", parent.frame, "BOTTOMRIGHT", rX, bY)
	overlay:Hide()

	self.overlayFrame = overlay
	-- Reset memoized state so the freshly-created frame re-applies texture/color.
	self._overlayTexturePath = nil
	self._overlayColor.set = false
end

---Sets the overlay StatusBar value. No-op if overlay has not been created.
---@param value number # The current value
function TRB.Classes.OverlaySlot:SetOverlayValue(value)
	if not self.overlayFrame then return end
	self.overlayFrame:SetValue(value)
end

---Sets the overlay StatusBar min/max values. No-op if overlay has not been created.
---@param min number
---@param max number
function TRB.Classes.OverlaySlot:SetOverlayMinMax(min, max)
	if not self.overlayFrame then return end
	self.overlayFrame:SetMinMaxValues(min, max)
end

---Sets the overlay StatusBar fill texture. No-op if overlay has not been created.
---@param texture string # Path to the texture
function TRB.Classes.OverlaySlot:SetOverlayTexture(texture)
	if not self.overlayFrame then return end
	if self._overlayTexturePath == texture then return end
	self._overlayTexturePath = texture
	-- Changing the texture resets the fill texture's vertex color, so force color re-apply.
	self._overlayColor.set = false
	self.overlayFrame:SetStatusBarTexture(texture)
	local fillTexture = self.overlayFrame:GetStatusBarTexture()
	if fillTexture then
		fillTexture:SetDrawLayer("ARTWORK", 0)
	end
end

---Sets the overlay StatusBar fill color from an AARRGGBB hex string. No-op if overlay has not been created.
---@param colorString string # ARGB hex color string (e.g., "66FFFFFF" for semi-transparent white)
function TRB.Classes.OverlaySlot:SetOverlayColor(colorString)
	if not self.overlayFrame then return end
	if ColorUnchanged(self._overlayColor, false, colorString) then return end
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(colorString, true)
	local fillTexture = self.overlayFrame:GetStatusBarTexture()
	if fillTexture then
		-- Clear any active gradient before applying flat color
		if self._overlayGradientActive then
			local white = CreateColor(1, 1, 1, 1)
			fillTexture:SetGradient("HORIZONTAL", white, white)
			self._overlayGradientActive = false
		end
		fillTexture:SetVertexColor(r, g, b, a)
	end
end

---Applies a two-color gradient to the overlay StatusBar fill texture. No-op if overlay has not been created.
---@param color1String string # ARGB hex color string for the start color
---@param color2String string # ARGB hex color string for the end color
---@param direction string # "horizontal" or "vertical"
function TRB.Classes.OverlaySlot:SetOverlayColorGradient(color1String, color2String, direction)
	if not self.overlayFrame then return end
	if ColorUnchanged(self._overlayColor, true, color1String, color2String, direction) then return end
	local Color = TRB.Functions.Color
	local r1, g1, b1, a1 = Color:GetRGBAFromString(color1String, true)
	local r2, g2, b2, a2 = Color:GetRGBAFromString(color2String, true)
	self.overlayFrame:SetStatusBarColor(1, 1, 1, 1)
	local fillTexture = self.overlayFrame:GetStatusBarTexture()
	if fillTexture then
		local apiDirection = direction == "vertical" and "VERTICAL" or "HORIZONTAL"
		local minColor = CreateColor(r1, g1, b1, a1)
		local maxColor = CreateColor(r2, g2, b2, a2)
		if apiDirection == "VERTICAL" then
			minColor, maxColor = maxColor, minColor
		end
		fillTexture:SetGradient(apiDirection, minColor, maxColor)
	end
	self._overlayGradientActive = true
end

---Shows the overlay StatusBar. No-op if overlay has not been created.
function TRB.Classes.OverlaySlot:ShowOverlay()
	if not self.overlayFrame then return end
	self.overlayFrame:Show()
end

---Hides the overlay StatusBar. No-op if overlay has not been created.
function TRB.Classes.OverlaySlot:HideOverlay()
	if not self.overlayFrame then return end
	self.overlayFrame:Hide()
end

---Returns the overlay frame, or nil if not created.
---@return StatusBar?
function TRB.Classes.OverlaySlot:GetOverlayFrame()
	return self.overlayFrame
end

-- ============================================================================
-- Appended Overlay (clip-frame approach)
-- ============================================================================
-- The appended overlay anchors a child StatusBar's LEFT edge to the primary
-- fill texture's RIGHT edge, inside a clip container that prevents the
-- overlay region from extending past the bar's right boundary.

---Re-anchors the appended overlay clip frame and its child StatusBar.
---Called when border, fill texture, or fill direction changes on the parent node.
---@param force boolean? # When true, always re-anchors. When false/nil, skips when no geometry-relevant input changed.
function TRB.Classes.OverlaySlot:ReanchorAppendedOverlay(force)
	if not self.appendedClipFrame then return end

	local parent = self.parentNode
	local fillDirection = parent.fillDirection or "leftRight"
	local Bar = TRB.Functions.Bar
	local isVertical = Bar:IsVerticalFill(fillDirection)

	-- Skip redundant re-anchoring when no geometry-relevant input has changed.
	-- The overlay bar is anchored to the primary fill texture's leading edge, so it
	-- already tracks the fill automatically each frame without re-anchoring. Re-anchoring
	-- every frame against a live (and possibly interpolating) StatusBar fill texture causes
	-- visible flicker, so only re-anchor when the geometry, fill texture object, or the
	-- empty/non-empty fill state actually changes.
	local fillTexture = parent.frame:GetStatusBarTexture()
	local fillRatio = self:GetParentFillRatio()
	local isEmpty = fillRatio ~= nil and fillRatio <= 0
	local border, width, height, fullHeight = parent.border, parent.width, parent.height, self.fullHeight
	if force ~= true and self.appendedOverlayReady and self._appendedAnchored
		and self._apBorder == border and self._apWidth == width and self._apHeight == height
		and self._apDirection == fillDirection and self._apFullHeight == fullHeight
		and self._apTexture == fillTexture and self._apEmpty == isEmpty then
		return
	end
	self._appendedAnchored = true
	self._apBorder, self._apWidth, self._apHeight = border, width, height
	self._apDirection, self._apFullHeight, self._apTexture, self._apEmpty = fillDirection, fullHeight, fillTexture, isEmpty

	-- The clip trims to the inner bar on both axes (cross axis only without fullHeight).
	self.appendedClipFrame:ClearAllPoints()
	local clipLX, clipTY, clipRX, clipBY = self:GetClipInsets(fillDirection)
	self.appendedClipFrame:SetPoint("TOPLEFT", parent.frame, "TOPLEFT", clipLX, clipTY)
	self.appendedClipFrame:SetPoint("BOTTOMRIGHT", parent.frame, "BOTTOMRIGHT", clipRX, clipBY)
	self.appendedOverlayReady = true

	-- Re-anchor the overlay bar to the current fill texture's leading edge. A SINGLE edge anchor (not
	-- two corners) is used so the explicit size set below is honored and the overlay is cross-centered.
	if self.appendedOverlayFrame then
		-- Set orientation to match the parent bar
		self.appendedOverlayFrame:SetOrientation(Bar:GetOrientationFromFillDirection(fillDirection))
		self.appendedOverlayFrame:SetReverseFill(Bar:GetReverseFillFromFillDirection(fillDirection))
		self.appendedOverlayFrame:SetRotatesTexture(isVertical)

		if fillRatio ~= nil and fillRatio <= 0 then
			-- Empty fill: anchor to the bar's own start, as the client can round the fill's edge half a unit past it.
			self.appendedOverlayFrame:ClearAllPoints()
			if fillDirection == "rightLeft" then
				self.appendedOverlayFrame:SetPoint("RIGHT", parent.frame, "RIGHT", 0, 0)
			elseif fillDirection == "bottomTop" then
				self.appendedOverlayFrame:SetPoint("BOTTOM", parent.frame, "BOTTOM", 0, 0)
			elseif fillDirection == "topBottom" then
				self.appendedOverlayFrame:SetPoint("TOP", parent.frame, "TOP", 0, 0)
			else -- leftRight
				self.appendedOverlayFrame:SetPoint("LEFT", parent.frame, "LEFT", 0, 0)
			end
		elseif fillTexture then
			self.appendedOverlayFrame:ClearAllPoints()
			if fillDirection == "rightLeft" then
				self.appendedOverlayFrame:SetPoint("RIGHT", fillTexture, "LEFT", 0, 0)
			elseif fillDirection == "bottomTop" then
				self.appendedOverlayFrame:SetPoint("BOTTOM", fillTexture, "TOP", 0, 0)
			elseif fillDirection == "topBottom" then
				self.appendedOverlayFrame:SetPoint("TOP", fillTexture, "BOTTOM", 0, 0)
			else -- leftRight
				self.appendedOverlayFrame:SetPoint("LEFT", fillTexture, "RIGHT", 0, 0)
			end
		end

		-- Fill axis = FULL bar dimension (the primary StatusBar fill spans the whole frame, with the
		-- border drawn over its edge). CROSS axis subtracts the border on both sides (border * 2) so the
		-- overlay sits inside the side borders -- unless fullHeight, which extends it through them.
		local crossInset = self.fullHeight and 0 or (2 * parent.border)
		if isVertical then
			self.appendedOverlayFrame:SetWidth(math.max(1, parent.width - crossInset))
		else
			self.appendedOverlayFrame:SetHeight(math.max(1, parent.height - crossInset))
		end
		self:SetAppendedOverlayWidth(isVertical and parent.height or parent.width)
	end
end

---Creates the appended overlay system: a clip container + child StatusBar.
---The child StatusBar is anchored to the primary fill texture's leading edge,
---extending in the same direction as the fill.
---Idempotent: calling this multiple times is safe.
function TRB.Classes.OverlaySlot:CreateAppendedOverlay()
	if self.appendedClipFrame then
		return
	end

	local parent = self.parentNode
	local clipName = parent.name .. "_" .. self.slotName .. "_AppendedClip"

	-- Create clip container off-screen so any initial flash is invisible to the user.
	-- It will be reanchored to the correct position after one frame.
	local clip = CreateFrame("Frame", clipName, parent.frame)
	clip:SetFrameLevel(parent.frame:GetFrameLevel() + 1)
	clip:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 10000)
	clip:SetSize(1, 1)
	clip:SetClipsChildren(true)

	-- Create overlay StatusBar inside the clip frame
	local overlayBarName = parent.name .. "_" .. self.slotName .. "_AppendedOverlay"
	local overlayBar = CreateFrame("StatusBar", overlayBarName, clip)
	overlayBar:SetFrameLevel(clip:GetFrameLevel() + 1)
	overlayBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	overlayBar:SetMinMaxValues(0, 1)
	overlayBar:SetValue(0)

	-- Set orientation to match parent bar
	local fillDirection = parent.fillDirection or "leftRight"
	local Bar = TRB.Functions.Bar
	local isVertical = Bar:IsVerticalFill(fillDirection)
	overlayBar:SetOrientation(Bar:GetOrientationFromFillDirection(fillDirection))
	overlayBar:SetReverseFill(Bar:GetReverseFillFromFillDirection(fillDirection))
	overlayBar:SetRotatesTexture(isVertical)

	-- Anchor a SINGLE edge to the fill texture's leading edge, so the explicit size set below is honored
	-- and the overlay is centered on the cross axis.
	local fillTexture = parent.frame:GetStatusBarTexture()
	if fillTexture then
		if fillDirection == "rightLeft" then
			overlayBar:SetPoint("RIGHT", fillTexture, "LEFT", 0, 0)
		elseif fillDirection == "bottomTop" then
			overlayBar:SetPoint("BOTTOM", fillTexture, "TOP", 0, 0)
		elseif fillDirection == "topBottom" then
			overlayBar:SetPoint("TOP", fillTexture, "BOTTOM", 0, 0)
		else -- leftRight
			overlayBar:SetPoint("LEFT", fillTexture, "RIGHT", 0, 0)
		end
	end

	-- Fill axis = FULL bar dimension (the primary StatusBar fill spans the whole frame, with the border
	-- drawn over its edge). CROSS axis subtracts the border on both sides (border * 2) so the overlay
	-- sits inside the side borders -- unless fullHeight, which extends it through them.
	local crossInset = self.fullHeight and 0 or (2 * parent.border)
	if isVertical then
		overlayBar:SetHeight(math.max(1, parent.height))
		overlayBar:SetWidth(math.max(1, parent.width - crossInset))
	else
		overlayBar:SetWidth(math.max(1, parent.width))
		overlayBar:SetHeight(math.max(1, parent.height - crossInset))
	end

	self.appendedClipFrame = clip
	self.appendedOverlayFrame = overlayBar
	self.appendedOverlayReady = false
	-- Reset memoized state so the freshly-created frame re-applies anchor/texture/color/value.
	self._appendedAnchored = nil
	self._appendedValue, self._appendedMin, self._appendedMax = nil, nil, nil
	self._appendedTexturePath = nil
	self._appendedColor.set = false

	-- After one frame, reanchor the clip to the correct position on the bar.
	-- Any flash from initial geometry happens off-screen during this frame.
	local slot = self
	C_Timer.After(0, function()
		if slot.appendedClipFrame then
			slot:ReanchorAppendedOverlay(true)
		end
	end)
end

---Sets the appended overlay StatusBar value. No-op if not created.
---@param value number
function TRB.Classes.OverlaySlot:SetAppendedOverlayValue(value)
	if not self.appendedOverlayFrame then return end
	-- Callers resend the same value every tick; a plain repeat skips the write.
	if issecretvalue(value) then
		self._appendedValue = nil
	elseif self._appendedValue == value then
		return
	else
		self._appendedValue = value
	end
	self.appendedOverlayFrame:SetValue(value)
end

---Sets the appended overlay StatusBar min/max values. No-op if not created.
---@param min number
---@param max number
function TRB.Classes.OverlaySlot:SetAppendedOverlayMinMax(min, max)
	if not self.appendedOverlayFrame then return end
	if issecretvalue(min) or issecretvalue(max) then
		self._appendedMin, self._appendedMax = nil, nil
	elseif self._appendedMin == min and self._appendedMax == max then
		return
	else
		self._appendedMin, self._appendedMax = min, max
	end
	self.appendedOverlayFrame:SetMinMaxValues(min, max)
	-- A new range can clamp the value, so the next value write must go through.
	self._appendedValue = nil
end

---Enables or disables clipping on the appended overlay's clip frame.
---When clipping is disabled, the overlay can visually extend past the bar's right boundary.
---@param clip boolean # true to clip (default behavior), false to allow overflow
function TRB.Classes.OverlaySlot:SetAppendedOverlayClipping(clip)
	if not self.appendedClipFrame then return end
	self.appendedClipFrame:SetClipsChildren(clip)
end

---Sets the fill-axis dimension of the appended overlay StatusBar.
---For horizontal fill (leftRight/rightLeft), sets width. For vertical fill (bottomTop/topBottom), sets height.
---Used by overflow mode to dynamically scale the overlay bar when the overlay value exceeds max health.
---@param size number # The desired fill-axis dimension in pixels
function TRB.Classes.OverlaySlot:SetAppendedOverlayWidth(size)
	if not self.appendedOverlayFrame then return end
	if not self._apEmpty then
		-- Whole units, as the client rounds both bars' empty parts to them, or a gain that fills the bar can end short of it.
		size = math.ceil(size - 0.01)
	end
	local isVertical = TRB.Functions.Bar:IsVerticalFill(self.parentNode.fillDirection)
	if isVertical then
		self.appendedOverlayFrame:SetHeight(math.max(1, size))
	else
		self.appendedOverlayFrame:SetWidth(math.max(1, size))
	end
end

---Sets the appended overlay StatusBar fill texture. No-op if not created.
---@param texture string
function TRB.Classes.OverlaySlot:SetAppendedOverlayTexture(texture)
	if not self.appendedOverlayFrame then return end
	if self._appendedTexturePath == texture then return end
	self._appendedTexturePath = texture
	-- Changing the texture resets the fill texture's vertex color, so force color re-apply.
	self._appendedColor.set = false
	self.appendedOverlayFrame:SetStatusBarTexture(texture)
	local fillTexture = self.appendedOverlayFrame:GetStatusBarTexture()
	if fillTexture then
		fillTexture:SetDrawLayer("ARTWORK", 0)
	end
end

---Sets the appended overlay StatusBar fill color from an AARRGGBB hex string. No-op if not created.
---@param colorString string
function TRB.Classes.OverlaySlot:SetAppendedOverlayColor(colorString)
	if not self.appendedOverlayFrame then return end
	if ColorUnchanged(self._appendedColor, false, colorString) then return end
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(colorString, true)
	local fillTexture = self.appendedOverlayFrame:GetStatusBarTexture()
	if fillTexture then
		-- Clear any active gradient before applying flat color
		if self._appendedGradientActive then
			local white = CreateColor(1, 1, 1, 1)
			fillTexture:SetGradient("HORIZONTAL", white, white)
			self._appendedGradientActive = false
		end
		fillTexture:SetVertexColor(r, g, b, a)
	end
end

---Applies a two-color gradient to the appended overlay fill texture. No-op if not created.
---@param color1String string # ARGB hex color string for the start color
---@param color2String string # ARGB hex color string for the end color
---@param direction string # "horizontal" or "vertical"
function TRB.Classes.OverlaySlot:SetAppendedOverlayColorGradient(color1String, color2String, direction)
	if not self.appendedOverlayFrame then return end
	if ColorUnchanged(self._appendedColor, true, color1String, color2String, direction) then return end
	local Color = TRB.Functions.Color
	local r1, g1, b1, a1 = Color:GetRGBAFromString(color1String, true)
	local r2, g2, b2, a2 = Color:GetRGBAFromString(color2String, true)
	self.appendedOverlayFrame:SetStatusBarColor(1, 1, 1, 1)
	local fillTexture = self.appendedOverlayFrame:GetStatusBarTexture()
	if fillTexture then
		local apiDirection = direction == "vertical" and "VERTICAL" or "HORIZONTAL"
		local minColor = CreateColor(r1, g1, b1, a1)
		local maxColor = CreateColor(r2, g2, b2, a2)
		if apiDirection == "VERTICAL" then
			minColor, maxColor = maxColor, minColor
		end
		fillTexture:SetGradient(apiDirection, minColor, maxColor)
	end
	self._appendedGradientActive = true
end

---Shows the appended overlay. No-op if not created.
function TRB.Classes.OverlaySlot:ShowAppendedOverlay()
	if not self.appendedClipFrame then return end
	self.appendedClipFrame:Show()
end

---Hides the appended overlay. No-op if not created.
function TRB.Classes.OverlaySlot:HideAppendedOverlay()
	if not self.appendedClipFrame then return end
	self.appendedClipFrame:Hide()
end

---Returns the appended overlay frame, or nil if not created.
---@return StatusBar?
function TRB.Classes.OverlaySlot:GetAppendedOverlayFrame()
	return self.appendedOverlayFrame
end

-- ============================================================================
-- Inset Overlay (reverse-fill clip-frame approach)
-- ============================================================================
-- The inset overlay anchors a reverse-fill child StatusBar's RIGHT edge to the
-- primary fill texture's RIGHT edge, inside a clip container. The reverse fill
-- goes leftward from the fill position, showing the overlay "eating into" the fill.

---Re-anchors the inset overlay clip frame and its child StatusBar.
---Called when border, fill texture, or fill direction changes on the parent node.
---@param force boolean? # When true, always re-anchors. When false/nil, skips when no geometry-relevant input changed.
function TRB.Classes.OverlaySlot:ReanchorInsetOverlay(force)
	if not self.insetClipFrame then return end

	local parent = self.parentNode
	-- Same forbidden fill texture as the end cap: nothing of ours may anchor to an engine-driven edge.
	if parent:IsEngineDriven() then
		self.insetClipFrame:Hide()
		self.insetOverlayReady = false
		self._insetAnchored = nil
		return
	end

	local fillDirection = parent.fillDirection or "leftRight"
	local Bar = TRB.Functions.Bar
	local isVertical = Bar:IsVerticalFill(fillDirection)

	-- Skip redundant re-anchoring when no geometry-relevant input has changed. The inset
	-- overlay tracks the fill texture's leading edge automatically once anchored, so only
	-- re-anchor when the geometry or the fill texture object actually changes. Re-anchoring
	-- every frame against a live, interpolating fill texture causes visible flicker.
	local fillTexture = parent.frame:GetStatusBarTexture()
	local border, width, height, fullHeight = parent.border, parent.width, parent.height, self.fullHeight
	if force ~= true and self.insetOverlayReady and self._insetAnchored
		and self._inBorder == border and self._inWidth == width and self._inHeight == height
		and self._inDirection == fillDirection and self._inFullHeight == fullHeight
		and self._inTexture == fillTexture then
		return
	end
	self._insetAnchored = true
	self._inBorder, self._inWidth, self._inHeight = border, width, height
	self._inDirection, self._inFullHeight, self._inTexture = fillDirection, fullHeight, fillTexture

	-- The clip trims to the inner bar on both axes (cross axis only without fullHeight).
	self.insetClipFrame:ClearAllPoints()
	local clipLX, clipTY, clipRX, clipBY = self:GetClipInsets(fillDirection)
	self.insetClipFrame:SetPoint("TOPLEFT", parent.frame, "TOPLEFT", clipLX, clipTY)
	self.insetClipFrame:SetPoint("BOTTOMRIGHT", parent.frame, "BOTTOMRIGHT", clipRX, clipBY)
	self.insetOverlayReady = true

	-- Re-anchor the overlay bar with reverse-fill relative to the primary fill direction
	if self.insetOverlayFrame then
		-- The inset overlay fills OPPOSITE to the primary bar's direction
		self.insetOverlayFrame:SetOrientation(Bar:GetOrientationFromFillDirection(fillDirection))
		-- Reverse fill is the OPPOSITE of the parent's reverse fill
		self.insetOverlayFrame:SetReverseFill(not Bar:GetReverseFillFromFillDirection(fillDirection))
		self.insetOverlayFrame:SetRotatesTexture(isVertical)

		if fillTexture then
			self.insetOverlayFrame:ClearAllPoints()
			-- Anchor a SINGLE edge (not two corners) to the fill's leading edge, so the explicit size set
			-- below is honored and the overlay is centered on the cross axis.
			if fillDirection == "rightLeft" then
				-- Primary fills right→left, inset eats from LEFT edge of fill
				self.insetOverlayFrame:SetPoint("LEFT", fillTexture, "LEFT", 0, 0)
			elseif fillDirection == "bottomTop" then
				-- Primary fills bottom→top, inset eats from TOP edge of fill
				self.insetOverlayFrame:SetPoint("TOP", fillTexture, "TOP", 0, 0)
			elseif fillDirection == "topBottom" then
				-- Primary fills top→bottom, inset eats from BOTTOM edge of fill
				self.insetOverlayFrame:SetPoint("BOTTOM", fillTexture, "BOTTOM", 0, 0)
			else -- leftRight
				-- Primary fills left→right, inset eats from RIGHT edge of fill
				self.insetOverlayFrame:SetPoint("RIGHT", fillTexture, "RIGHT", 0, 0)
			end

			-- Fill axis = FULL bar dimension (the primary StatusBar fill spans the whole frame, with the
			-- border drawn over its edge). CROSS axis subtracts the border on both sides (border * 2) so the
			-- overlay sits inside the side borders -- unless fullHeight, which extends it through them.
			local crossInset = self.fullHeight and 0 or (2 * parent.border)
			if isVertical then
				self.insetOverlayFrame:SetHeight(math.max(1, parent.height))
				self.insetOverlayFrame:SetWidth(math.max(1, parent.width - crossInset))
			else
				self.insetOverlayFrame:SetWidth(math.max(1, parent.width))
				self.insetOverlayFrame:SetHeight(math.max(1, parent.height - crossInset))
			end
		end
	end
end

---Creates the inset overlay system: a clip container + reverse-fill child StatusBar.
---The child StatusBar fills in the opposite direction of the parent bar, starting from
---the fill's leading edge and "eating into" the primary fill.
---Idempotent: calling this multiple times is safe.
function TRB.Classes.OverlaySlot:CreateInsetOverlay()
	if self.insetClipFrame then
		return
	end

	local parent = self.parentNode
	local fillDirection = parent.fillDirection or "leftRight"
	local Bar = TRB.Functions.Bar
	local isVertical = Bar:IsVerticalFill(fillDirection)
	local clipName = parent.name .. "_" .. self.slotName .. "_InsetClip"

	-- Create clip container off-screen so any initial flash is invisible to the user.
	-- It will be reanchored to the correct position after one frame.
	local clip = CreateFrame("Frame", clipName, parent.frame)
	clip:SetFrameLevel(parent.frame:GetFrameLevel() + 1)
	clip:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 10000)
	clip:SetSize(1, 1)
	clip:SetClipsChildren(true)

	-- Create overlay StatusBar inside the clip frame with reverse fill relative to parent
	local overlayBarName = parent.name .. "_" .. self.slotName .. "_InsetOverlay"
	local overlayBar = CreateFrame("StatusBar", overlayBarName, clip)
	overlayBar:SetFrameLevel(clip:GetFrameLevel() + 1)
	overlayBar:SetOrientation(Bar:GetOrientationFromFillDirection(fillDirection))
	overlayBar:SetReverseFill(not Bar:GetReverseFillFromFillDirection(fillDirection))
	overlayBar:SetRotatesTexture(isVertical)
	overlayBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	overlayBar:SetMinMaxValues(0, 1)
	overlayBar:SetValue(0)

	-- Anchor a SINGLE edge to the fill texture's leading edge (opposite side from the appended overlay),
	-- so the explicit size set below is honored and the overlay is centered on the cross axis.
	local fillTexture = parent.frame:GetStatusBarTexture()
	if fillTexture then
		if fillDirection == "rightLeft" then
			overlayBar:SetPoint("LEFT", fillTexture, "LEFT", 0, 0)
		elseif fillDirection == "bottomTop" then
			overlayBar:SetPoint("TOP", fillTexture, "TOP", 0, 0)
		elseif fillDirection == "topBottom" then
			overlayBar:SetPoint("BOTTOM", fillTexture, "BOTTOM", 0, 0)
		else -- leftRight
			overlayBar:SetPoint("RIGHT", fillTexture, "RIGHT", 0, 0)
		end
	end

	-- Fill axis = FULL bar dimension (the primary StatusBar fill spans the whole frame, with the border
	-- drawn over its edge). CROSS axis subtracts the border on both sides (border * 2) so the overlay
	-- sits inside the side borders -- unless fullHeight, which extends it through them.
	local crossInset = self.fullHeight and 0 or (2 * parent.border)
	if isVertical then
		overlayBar:SetHeight(math.max(1, parent.height))
		overlayBar:SetWidth(math.max(1, parent.width - crossInset))
	else
		overlayBar:SetWidth(math.max(1, parent.width))
		overlayBar:SetHeight(math.max(1, parent.height - crossInset))
	end

	self.insetClipFrame = clip
	self.insetOverlayFrame = overlayBar
	self.insetOverlayReady = false
	-- Reset memoized state so the freshly-created frame re-applies anchor/texture/color/value.
	self._insetAnchored = nil
	self._insetValue, self._insetMin, self._insetMax = nil, nil, nil
	self._insetTexturePath = nil
	self._insetColor.set = false

	-- After one frame, reanchor the clip to the correct position on the bar.
	-- Any flash from initial geometry happens off-screen during this frame.
	local slot = self
	C_Timer.After(0, function()
		if slot.insetClipFrame then
			slot.insetClipFrame:ClearAllPoints()
			local clipLX, clipTY, clipRX, clipBY = slot:GetClipInsets(slot.parentNode.fillDirection)
			slot.insetClipFrame:SetPoint("TOPLEFT", slot.parentNode.frame, "TOPLEFT", clipLX, clipTY)
			slot.insetClipFrame:SetPoint("BOTTOMRIGHT", slot.parentNode.frame, "BOTTOMRIGHT", clipRX, clipBY)
			slot.insetOverlayReady = true
		end
	end)
end

---Sets the inset overlay StatusBar value. No-op if not created.
---@param value number
function TRB.Classes.OverlaySlot:SetInsetOverlayValue(value)
	if not self.insetOverlayFrame then return end
	-- Callers resend the same value every tick; a plain repeat skips the write.
	if issecretvalue(value) then
		self._insetValue = nil
	elseif self._insetValue == value then
		return
	else
		self._insetValue = value
	end
	self.insetOverlayFrame:SetValue(value)
end

---Sets the inset overlay StatusBar min/max values. No-op if not created.
---@param min number
---@param max number
function TRB.Classes.OverlaySlot:SetInsetOverlayMinMax(min, max)
	if not self.insetOverlayFrame then return end
	if issecretvalue(min) or issecretvalue(max) then
		self._insetMin, self._insetMax = nil, nil
	elseif self._insetMin == min and self._insetMax == max then
		return
	else
		self._insetMin, self._insetMax = min, max
	end
	self.insetOverlayFrame:SetMinMaxValues(min, max)
	-- A new range can clamp the value, so the next value write must go through.
	self._insetValue = nil
end

---Sets the inset overlay StatusBar fill texture. No-op if not created.
---@param texture string
function TRB.Classes.OverlaySlot:SetInsetOverlayTexture(texture)
	if not self.insetOverlayFrame then return end
	if self._insetTexturePath == texture then return end
	self._insetTexturePath = texture
	-- Changing the texture resets the fill texture's vertex color, so force color re-apply.
	self._insetColor.set = false
	self.insetOverlayFrame:SetStatusBarTexture(texture)
	local fillTexture = self.insetOverlayFrame:GetStatusBarTexture()
	if fillTexture then
		fillTexture:SetDrawLayer("ARTWORK", 0)
	end
end

---Sets the inset overlay StatusBar fill color from an AARRGGBB hex string. No-op if not created.
---@param colorString string
function TRB.Classes.OverlaySlot:SetInsetOverlayColor(colorString)
	if not self.insetOverlayFrame then return end
	if ColorUnchanged(self._insetColor, false, colorString) then return end
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(colorString, true)
	local fillTexture = self.insetOverlayFrame:GetStatusBarTexture()
	if fillTexture then
		-- Clear any active gradient before applying flat color
		if self._insetGradientActive then
			local white = CreateColor(1, 1, 1, 1)
			fillTexture:SetGradient("HORIZONTAL", white, white)
			self._insetGradientActive = false
		end
		fillTexture:SetVertexColor(r, g, b, a)
	end
end

---Applies a two-color gradient to the inset overlay fill texture. No-op if not created.
---@param color1String string # ARGB hex color string for the start color
---@param color2String string # ARGB hex color string for the end color
---@param direction string # "horizontal" or "vertical"
function TRB.Classes.OverlaySlot:SetInsetOverlayColorGradient(color1String, color2String, direction)
	if not self.insetOverlayFrame then return end
	if ColorUnchanged(self._insetColor, true, color1String, color2String, direction) then return end
	local Color = TRB.Functions.Color
	local r1, g1, b1, a1 = Color:GetRGBAFromString(color1String, true)
	local r2, g2, b2, a2 = Color:GetRGBAFromString(color2String, true)
	self.insetOverlayFrame:SetStatusBarColor(1, 1, 1, 1)
	local fillTexture = self.insetOverlayFrame:GetStatusBarTexture()
	if fillTexture then
		local apiDirection = direction == "vertical" and "VERTICAL" or "HORIZONTAL"
		local minColor = CreateColor(r1, g1, b1, a1)
		local maxColor = CreateColor(r2, g2, b2, a2)
		if apiDirection == "VERTICAL" then
			minColor, maxColor = maxColor, minColor
		end
		fillTexture:SetGradient(apiDirection, minColor, maxColor)
	end
	self._insetGradientActive = true
end

---Shows the inset overlay. No-op if not created.
function TRB.Classes.OverlaySlot:ShowInsetOverlay()
	if not self.insetClipFrame then return end
	self.insetClipFrame:Show()
end

---Hides the inset overlay. No-op if not created.
function TRB.Classes.OverlaySlot:HideInsetOverlay()
	if not self.insetClipFrame then return end
	self.insetClipFrame:Hide()
end

---Returns the inset overlay frame, or nil if not created.
---@return StatusBar?
function TRB.Classes.OverlaySlot:GetInsetOverlayFrame()
	return self.insetOverlayFrame
end

---Anchors a clip to what a fill leaves empty of a frame.
---@param clip Frame
---@param frame Frame # One that ends where the fill's bar does
---@param fillTexture Texture
---@param fillDirection string
local function AnchorPastFill(clip, frame, fillTexture, fillDirection)
	clip:ClearAllPoints()
	if fillDirection == "rightLeft" then
		clip:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		clip:SetPoint("BOTTOMRIGHT", fillTexture, "BOTTOMLEFT", 0, 0)
	elseif fillDirection == "bottomTop" then
		clip:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		clip:SetPoint("BOTTOMRIGHT", fillTexture, "TOPRIGHT", 0, 0)
	elseif fillDirection == "topBottom" then
		clip:SetPoint("TOPLEFT", fillTexture, "BOTTOMLEFT", 0, 0)
		clip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	else -- leftRight
		clip:SetPoint("TOPLEFT", fillTexture, "TOPRIGHT", 0, 0)
		clip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	end
end

-- ============================================================================
-- Cast Amount (an appended or inset overlay that ends where the fill will after a cast)
-- ============================================================================
-- The client rounds each status bar on its own, so the overlay ends at the edge of a probe that is as full as the bar will be.

---Moves an overlay into a clip of its own, inside the one that trims it to the inner bar.
---@param bounds Frame
---@param overlay StatusBar
---@return Frame
local function CreateCastClip(bounds, overlay)
	local clip = CreateFrame("Frame", nil, bounds)
	clip:SetFrameLevel(bounds:GetFrameLevel())
	clip:SetClipsChildren(true)
	overlay:SetParent(clip)
	overlay:SetFrameLevel(bounds:GetFrameLevel() + 1)
	return clip
end

---Anchors the clip on a cast's cost: what the probe's fill leaves empty, or the whole bar for a cost that leaves nothing, as
---an empty fill's edge can sit up to half a unit into the bar.
---@private
function TRB.Classes.OverlaySlot:AnchorCostClip()
	local parent = self.parentNode
	if self._castEmptiesBar then
		self.costClipFrame:ClearAllPoints()
		self.costClipFrame:SetAllPoints(parent.frame)
	else
		AnchorPastFill(self.costClipFrame, parent.frame, self.castProbeFrame:GetStatusBarTexture(), parent.fillDirection or "leftRight")
	end
end

---Turns the cast probe and its clips the way the parent fills. Called on geometry changes only; once anchored, they follow its value.
function TRB.Classes.OverlaySlot:ReanchorCastProbe()
	local probe = self.castProbeFrame
	if probe == nil then return end
	TRB.Functions.Bar:SetProbeDirection(probe, self.parentNode.fillDirection)
	if self.costClipFrame ~= nil then
		self:AnchorCostClip()
	end
end

---Draws what a cast adds to the fill or takes from it, exactly as far as the fill will move. The overlay for it must be ready.
---@param amount number # Negative for a cost, never 0
---@param max number # The parent's maximum
function TRB.Classes.OverlaySlot:SetCastAmount(amount, max)
	local parent = self.parentNode
	local probe = self.castProbeFrame
	if probe == nil then
		probe = TRB.Functions.Bar:CreateProbe(parent.name .. "_" .. self.slotName .. "_CastProbe", parent.frame)
		probe:SetAllPoints(parent.frame)
		self.castProbeFrame = probe
		self:ReanchorCastProbe()
	end

	-- Drawn two units longer than the amount, more than the rounding can take off, for the clip to cut.
	local size = TRB.Functions.Bar:IsVerticalFill(parent.fillDirection) and parent.height or parent.width
	local drawn = math.abs(amount) + 2 * max / size
	if amount > 0 then
		if self.gainClipFrame == nil then
			self.gainClipFrame = CreateCastClip(self.appendedClipFrame, self.appendedOverlayFrame)
			self.gainClipFrame:SetAllPoints(probe:GetStatusBarTexture())
		end
		self:SetAppendedOverlayMinMax(0, max)
		self:SetAppendedOverlayValue(drawn)
	else
		local value = parent.value
		local emptiesBar = not issecretvalue(value) and value + amount <= max * 1e-6
		if self.costClipFrame == nil or self._castEmptiesBar ~= emptiesBar then
			self._castEmptiesBar = emptiesBar
			self.costClipFrame = self.costClipFrame or CreateCastClip(self.insetClipFrame, self.insetOverlayFrame)
			self:AnchorCostClip()
		end
		self:SetInsetOverlayMinMax(0, max)
		self:SetInsetOverlayValue(drawn)
	end

	if parent.castProbe ~= probe or self._castAmount ~= amount or self._castMax ~= max then
		self._castAmount, self._castMax = amount, max
		probe:SetMinMaxValues(-amount, max - amount)
		probe:SetValue(parent.value, Enum.StatusBarInterpolation.Immediate)
		parent.castProbe = probe
	end
end

---Empties both of a cast's overlays, and lets their probe rest.
function TRB.Classes.OverlaySlot:ClearCastAmount()
	self:SetAppendedOverlayValue(0)
	self:SetInsetOverlayValue(0)
	self.parentNode.castProbe = nil
end

-- ============================================================================
-- Range Overlays (gated whole-fill recolor)
-- ============================================================================
-- The gate window and the fill-edge clip stand in for a threshold comparison, which is what lets
-- this recolor a SECRET count.

-- Half a step below the threshold: these bars count whole stacks, so the window can never catch a
-- value part-way and never lands within float slop of the threshold or of the bar's own maximum.
local RANGE_GATE_EPSILON = 0.5
-- Parent-relative frame level of the clip. Gates take clip + (index - 1) capped at +3, keeping the
-- whole stack above the casting/spending overlays (+1, +2) and below the end cap (+8).
local RANGE_CLIP_LEVEL_OFFSET = 4
local RANGE_MAX_LEVEL_SPREAD = 3
-- Gate 0 paints the bar's own fill color, so the range system owns every layer and the node's fill
-- texture can be left transparent rather than bleeding through a range color that has alpha.
local RANGE_BASELINE_INDEX = 0

---Anchors an outer clip to the inner bar and, inside it, a clip spanning exactly the visible fill.
---@param slot TRB.Classes.OverlaySlot
---@param bounds Frame # The outer clip
---@param clip Frame # The clip tracking the fill edge
---@param fillTexture Texture # The parent's fill texture
---@param fillDirection string
local function AnchorFillEdgeClips(slot, bounds, clip, fillTexture, fillDirection)
	local parent = slot.parentNode
	local border = parent.border or 0
	local crossInset = slot.fullHeight and 0 or border

	bounds:ClearAllPoints()
	local boundsLX, boundsTY, boundsRX, boundsBY = slot:GetClipInsets(fillDirection)
	bounds:SetPoint("TOPLEFT", parent.frame, "TOPLEFT", boundsLX, boundsTY)
	bounds:SetPoint("BOTTOMRIGHT", parent.frame, "BOTTOMRIGHT", boundsRX, boundsBY)

	-- The fill texture spans the whole frame across the fill, under the border, so its corner takes the cross inset too.
	clip:ClearAllPoints()
	if fillDirection == "rightLeft" then
		clip:SetPoint("TOPLEFT", fillTexture, "TOPLEFT", 0, -crossInset)
		clip:SetPoint("BOTTOMRIGHT", parent.frame, "BOTTOMRIGHT", -border, crossInset)
	elseif fillDirection == "bottomTop" then
		clip:SetPoint("TOPLEFT", fillTexture, "TOPLEFT", crossInset, 0)
		clip:SetPoint("BOTTOMRIGHT", parent.frame, "BOTTOMRIGHT", -crossInset, border)
	elseif fillDirection == "topBottom" then
		clip:SetPoint("TOPLEFT", parent.frame, "TOPLEFT", crossInset, -border)
		clip:SetPoint("BOTTOMRIGHT", fillTexture, "BOTTOMRIGHT", -crossInset, 0)
	else -- leftRight
		clip:SetPoint("TOPLEFT", parent.frame, "TOPLEFT", border, -crossInset)
		clip:SetPoint("BOTTOMRIGHT", fillTexture, "BOTTOMRIGHT", 0, crossInset)
	end
end

---Re-anchors the range overlay clip frame and its gate StatusBars.
---Called when border, fill texture, or fill direction changes on the parent node.
---@param force boolean? # When true, always re-anchors. When false/nil, skips when no geometry-relevant input changed.
function TRB.Classes.OverlaySlot:ReanchorRangeOverlays(force)
	if not self.rangeClipFrame then return end

	local parent = self.parentNode
	-- The engine's fill texture is forbidden: SetPoint against it errors.
	if parent:IsEngineDriven() then
		self.rangeBoundsClipFrame:Hide()
		self.rangeOverlayReady = false
		self._rangeAnchorSig = nil
		return
	end

	local fillDirection = parent.fillDirection or "leftRight"
	local Bar = TRB.Functions.Bar
	local isVertical = Bar:IsVerticalFill(fillDirection)
	local fillTexture = parent.frame:GetStatusBarTexture()

	-- The clip is anchored to the fill texture object, which resizes itself as the value changes, so
	-- it tracks the fill edge every frame with no re-anchoring. Only geometry changes need a pass.
	local sig = string.format("%s|%s|%s|%s|%s|%s|%s",
		tostring(parent.border), tostring(parent.width), tostring(parent.height),
		fillDirection, tostring(self.fullHeight), tostring(fillTexture),
		tostring(self.rangeActiveCount))
	if force ~= true and self.rangeOverlayReady and self._rangeAnchorSig == sig then
		return
	end
	self._rangeAnchorSig = sig

	if fillTexture == nil then
		return
	end

	AnchorFillEdgeClips(self, self.rangeBoundsClipFrame, self.rangeClipFrame, fillTexture, fillDirection)
	self.rangeBoundsClipFrame:Show()
	self.rangeClipFrame:Show()
	self.rangeOverlayReady = true

	-- Covering the clip exactly means an open gate paints the whole fill and nothing more, with no
	-- dependence on the node's own width bookkeeping.
	local orientation = Bar:GetOrientationFromFillDirection(fillDirection)
	local reverseFill = Bar:GetReverseFillFromFillDirection(fillDirection)
	local activeCount = self.rangeActiveCount or #self.rangeOverlayFrames
	local bounds = self.rangeBoundsClipFrame
	for index = RANGE_BASELINE_INDEX, #self.rangeOverlayFrames do
		local gate = self.rangeOverlayFrames[index]
		gate:SetOrientation(orientation)
		gate:SetReverseFill(reverseFill)
		gate:SetRotatesTexture(isVertical)
		gate:ClearAllPoints()
		gate:SetAllPoints(self.rangeClipFrame)

		local probe = self.rangeProbeFrames[index]
		if probe ~= nil then
			-- The client rounds a bar's empty part to a whole unit, so an empty probe starts one early to end under the border.
			-- With no border, the first has to end where the bar's own empty fill does, or an empty bar shows a strip of the baseline.
			local outset = (parent.border > 0 or index > 1) and 1 or 0
			Bar:SetProbeDirection(probe, fillDirection)
			probe:ClearAllPoints()
			probe:SetPoint("TOPLEFT", bounds, "TOPLEFT", fillDirection == "leftRight" and -outset or 0, fillDirection == "topBottom" and outset or 0)
			probe:SetPoint("BOTTOMRIGHT", bounds, "BOTTOMRIGHT", fillDirection == "rightLeft" and outset or 0, fillDirection == "bottomTop" and -outset or 0)
		end

		-- A shutter spans what the next range's probe does NOT cover, so only the highest open gate
		-- paints. Both corners come from non-animating frames: a shut fill edge is (right - width).
		local shutter = self.rangeShutterFrames[index]
		local higher = index + 1 <= activeCount and self.rangeProbeFrames[index + 1] or nil
		local higherFill = higher and higher:GetStatusBarTexture() or nil
		if higherFill == nil then
			shutter:ClearAllPoints()
			shutter:SetAllPoints(bounds)
		else
			AnchorPastFill(shutter, bounds, higherFill, fillDirection)
		end
		shutter:Show()
	end
end

---Creates one shutter/gate pair inside an existing range clip.
---@private
---@param index integer # Range index, or RANGE_BASELINE_INDEX for the baseline gate
---@param fillDirection string
function TRB.Classes.OverlaySlot:_CreateRangeGate(index, fillDirection)
	local Bar = TRB.Functions.Bar
	local isBaseline = index == RANGE_BASELINE_INDEX
	local prefix = self.parentNode.name .. "_" .. self.slotName .. "_Range"
	local suffix = isBaseline and "Baseline" or tostring(index)

	local shutter = CreateFrame("Frame", prefix .. "Shutter" .. suffix, self.rangeClipFrame)
	shutter:SetFrameLevel(self.rangeClipFrame:GetFrameLevel())
	shutter:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 10000)
	shutter:SetSize(1, 1)
	shutter:SetClipsChildren(true)
	self.rangeShutterFrames[index] = shutter

	-- The baseline is never the anchor for a shutter below it, so it needs no probe.
	if not isBaseline then
		local probe = Bar:CreateProbe(prefix .. "Probe" .. suffix, self.rangeBoundsClipFrame)
		probe:SetFrameLevel(self.rangeClipFrame:GetFrameLevel())
		Bar:SetProbeDirection(probe, fillDirection)
		self.rangeProbeFrames[index] = probe
	end

	local gate = CreateFrame("StatusBar", prefix .. suffix, shutter)
	-- Capped so five ranges still clear the end cap. The shutters make only one gate paint, so the
	-- ascending order only decides ties.
	gate:SetFrameLevel(self.rangeClipFrame:GetFrameLevel() + math.min(index, RANGE_MAX_LEVEL_SPREAD))
	gate:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	gate:SetOrientation(Bar:GetOrientationFromFillDirection(fillDirection))
	gate:SetReverseFill(Bar:GetReverseFillFromFillDirection(fillDirection))
	gate:SetRotatesTexture(Bar:IsVerticalFill(fillDirection))
	-- The baseline has no threshold: it is always full, and only its shutter decides whether it shows.
	gate:SetMinMaxValues(0, 1)
	gate:SetValue(isBaseline and 1 or 0, Enum.StatusBarInterpolation.Immediate)
	gate:Hide()
	self.rangeOverlayFrames[index] = gate
	self._rangeTexturePaths[index] = nil
	self:GetRangeColorRecord(index).set = false
	self._rangeGradientActive[index] = false
	self._rangeThresholds[index] = nil
	self._rangeShown[index] = false
end

---Creates the range overlay system: one clip container, the baseline gate, plus `count` gate
---StatusBars. Idempotent for a given count; a larger count adds only the missing gates.
---@param count integer # Number of gated ranges this bar can show
function TRB.Classes.OverlaySlot:CreateRangeOverlays(count)
	local parent = self.parentNode

	if not self.rangeClipFrame then
		-- Outer clip trims the fill axis to the inner bar. The raw fill texture spans the whole frame
		-- with the border drawn over it, so near full the inner clip overshoots into the border zone.
		local outerName = parent.name .. "_" .. self.slotName .. "_RangeBoundsClip"
		local outer = CreateFrame("Frame", outerName, parent.frame)
		outer:SetFrameLevel(parent.frame:GetFrameLevel() + RANGE_CLIP_LEVEL_OFFSET)
		outer:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 10000)
		outer:SetSize(1, 1)
		outer:SetClipsChildren(true)

		local clipName = parent.name .. "_" .. self.slotName .. "_RangeClip"
		-- Created off-screen so any initial flash is invisible; the timer below anchors it.
		local clip = CreateFrame("Frame", clipName, outer)
		clip:SetFrameLevel(outer:GetFrameLevel())
		clip:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 10000)
		clip:SetSize(1, 1)
		clip:SetClipsChildren(true)

		self.rangeBoundsClipFrame = outer
		self.rangeClipFrame = clip
		self.rangeShutterFrames = {}
		self.rangeProbeFrames = {}
		self.rangeOverlayFrames = {}
		self.rangeActiveCount = nil
		self.rangeOverlayReady = false
		self._rangeAnchorSig = nil
	end

	-- The shutter chain ends at the last range in use, so the count is anchor-relevant.
	local countChanged = self.rangeActiveCount ~= count
	self.rangeActiveCount = count

	local fillDirection = parent.fillDirection or "leftRight"
	local created = false
	if self.rangeOverlayFrames[RANGE_BASELINE_INDEX] == nil then
		self:_CreateRangeGate(RANGE_BASELINE_INDEX, fillDirection)
		created = true
	end
	for index = #self.rangeOverlayFrames + 1, count do
		self:_CreateRangeGate(index, fillDirection)
		created = true
	end

	if not self.rangeOverlayReady then
		local slot = self
		C_Timer.After(0, function()
			if slot.rangeClipFrame then
				slot:ReanchorRangeOverlays(true)
			end
		end)
	elseif created or countChanged then
		-- A gate added after the first pass has no anchor or size, and a changed count moves the end
		-- of the shutter chain. Neither shows up in the geometry signature.
		self:ReanchorRangeOverlays(true)
	end
end

---Sets the value at which a range gate opens. Below it the gate's fill is zero-width; at or above it
---the gate fills the whole bar and the clip trims it to the current fill. No-op if not created.
---@param index integer
---@param threshold number # The plain range start value, on the parent bar's own scale. Assumed to be a whole step.
function TRB.Classes.OverlaySlot:SetRangeOverlayThreshold(index, threshold)
	local gate = self.rangeOverlayFrames and self.rangeOverlayFrames[index]
	if not gate or self._rangeThresholds[index] == threshold then return end
	self._rangeThresholds[index] = threshold
	gate:SetMinMaxValues(threshold - RANGE_GATE_EPSILON, threshold)
	local probe = self.rangeProbeFrames and self.rangeProbeFrames[index]
	if probe then
		probe:SetMinMaxValues(threshold - RANGE_GATE_EPSILON, threshold)
	end
end

---Sets a range gate's value. Accepts a secret: the StatusBar clamps it against the gate window.
---@param index integer
---@param value number
function TRB.Classes.OverlaySlot:SetRangeOverlayValue(index, value)
	local gate = self.rangeOverlayFrames and self.rangeOverlayFrames[index]
	if not gate then return end
	-- A gate is a threshold test, not a fill: easing it would slide the shutter boundary across the
	-- bar, which reads as the fill growing from the 0 end.
	gate:SetValue(value, Enum.StatusBarInterpolation.Immediate)
	local probe = self.rangeProbeFrames and self.rangeProbeFrames[index]
	if probe then
		probe:SetValue(value, Enum.StatusBarInterpolation.Immediate)
	end
end

---Gives every range gate showing the same new value, for a pass where nothing else about the gates changed.
---@param value number
function TRB.Classes.OverlaySlot:SetShownRangeOverlayValues(value)
	if not self.rangeOverlayFrames then return end
	for index = 1, #self.rangeOverlayFrames do
		if self._rangeShown[index] then
			self:SetRangeOverlayValue(index, value)
		end
	end
end

---Sets a range gate's fill texture. No-op if not created.
---@param index integer
---@param texture string # Path to the texture
function TRB.Classes.OverlaySlot:SetRangeOverlayTexture(index, texture)
	local gate = self.rangeOverlayFrames and self.rangeOverlayFrames[index]
	if not gate then return end
	self.rangeTexture = texture
	if self._rangeTexturePaths[index] == texture then return end
	self._rangeTexturePaths[index] = texture
	-- Changing the texture resets the fill texture's vertex color, so force color re-apply.
	self:GetRangeColorRecord(index).set = false
	gate:SetStatusBarTexture(texture)
	local fillTexture = gate:GetStatusBarTexture()
	if fillTexture then
		fillTexture:SetDrawLayer("ARTWORK", 0)
	end
	-- Places new gates in this same draw; CreateRangeOverlays alone would leave them off-screen until the next frame.
	self:ReanchorRangeOverlays(true)
end

---Sets a range gate's fill color from an AARRGGBB hex string. No-op if not created.
---@param index integer
---@param colorString string # ARGB hex color string
function TRB.Classes.OverlaySlot:SetRangeOverlayColor(index, colorString)
	local gate = self.rangeOverlayFrames and self.rangeOverlayFrames[index]
	if not gate then return end
	if ColorUnchanged(self:GetRangeColorRecord(index), false, colorString) then return end
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(colorString, true)
	local fillTexture = gate:GetStatusBarTexture()
	if fillTexture then
		if self._rangeGradientActive[index] then
			local white = CreateColor(1, 1, 1, 1)
			fillTexture:SetGradient("HORIZONTAL", white, white)
			self._rangeGradientActive[index] = false
		end
		fillTexture:SetVertexColor(r, g, b, a)
	end
end

---Applies a two-color gradient to a range gate's fill texture. No-op if not created.
---@param index integer
---@param color1String string # ARGB hex color string for the start color
---@param color2String string # ARGB hex color string for the end color
---@param direction string # "horizontal" or "vertical"
function TRB.Classes.OverlaySlot:SetRangeOverlayColorGradient(index, color1String, color2String, direction)
	local gate = self.rangeOverlayFrames and self.rangeOverlayFrames[index]
	if not gate then return end
	if ColorUnchanged(self:GetRangeColorRecord(index), true, color1String, color2String, direction) then return end
	local Color = TRB.Functions.Color
	local r1, g1, b1, a1 = Color:GetRGBAFromString(color1String, true)
	local r2, g2, b2, a2 = Color:GetRGBAFromString(color2String, true)
	gate:SetStatusBarColor(1, 1, 1, 1)
	local fillTexture = gate:GetStatusBarTexture()
	if fillTexture then
		local apiDirection = direction == "vertical" and "VERTICAL" or "HORIZONTAL"
		local minColor = CreateColor(r1, g1, b1, a1)
		local maxColor = CreateColor(r2, g2, b2, a2)
		if apiDirection == "VERTICAL" then
			minColor, maxColor = maxColor, minColor
		end
		fillTexture:SetGradient(apiDirection, minColor, maxColor)
	end
	self._rangeGradientActive[index] = true
end

---Shows a range gate. No-op if not created.
---@param index integer
function TRB.Classes.OverlaySlot:ShowRangeOverlay(index)
	local gate = self.rangeOverlayFrames and self.rangeOverlayFrames[index]
	if not gate or self._rangeShown[index] then return end
	self._rangeShown[index] = true
	gate:Show()
end

---Hides a range gate. No-op if not created.
---@param index integer
function TRB.Classes.OverlaySlot:HideRangeOverlay(index)
	local gate = self.rangeOverlayFrames and self.rangeOverlayFrames[index]
	if not gate or not self._rangeShown[index] then return end
	self._rangeShown[index] = false
	gate:Hide()
end

---Hides every range gate on this slot.
function TRB.Classes.OverlaySlot:HideRangeOverlays()
	if not self.rangeOverlayFrames then return end
	for index = RANGE_BASELINE_INDEX, #self.rangeOverlayFrames do
		self:HideRangeOverlay(index)
	end
end

---Returns the gate StatusBar at the given index, or nil if not created.
---@param index integer
---@return StatusBar?
function TRB.Classes.OverlaySlot:GetRangeOverlayFrame(index)
	return self.rangeOverlayFrames and self.rangeOverlayFrames[index]
end

---Returns the index of the baseline gate, which paints the bar's own fill color.
---@return integer
function TRB.Classes.OverlaySlot:GetRangeBaselineIndex()
	return RANGE_BASELINE_INDEX
end

---Hides or restores the parent node's own fill texture. The baseline gate repaints it, so leaving it
---visible would show it through any range color that has alpha.
---@param hidden boolean
function TRB.Classes.OverlaySlot:SetParentFillHidden(hidden)
	local parent = self.parentNode
	-- Written again after any fill change on the parent, since a texture swap could reset the alpha.
	if parent == nil or (self._parentFillHidden == hidden and self._parentFillVersion == parent.appearanceVersion) then return end
	local frame = parent.frame
	local fillTexture = frame and frame.GetStatusBarTexture and frame:GetStatusBarTexture()
	if fillTexture == nil then return end
	fillTexture:SetAlpha(hidden and 0 or 1)
	self._parentFillHidden = hidden
	self._parentFillVersion = parent.appearanceVersion
end

-- ============================================================================
-- Fill Tint (a recolor drawn over the fill, leaving the fill's own colors alone)
-- ============================================================================

-- Above the casting and spending overlays (+1, +2), below the range overlays (+4) and the end cap (+8).
local FILL_TINT_LEVEL_OFFSET = 3
local FILL_TINT_DEFAULT_TEXTURE = "Interface\\Buttons\\WHITE8X8"

---Re-anchors the fill tint and copies the parent's fill texture. Geometry and texture changes only; the clip follows the fill.
function TRB.Classes.OverlaySlot:ReanchorFillTint()
	local bounds, clip, tint = self.fillTintBoundsFrame, self.fillTintClipFrame, self.fillTintFrame
	if bounds == nil or clip == nil or tint == nil then return end

	local parent = self.parentNode
	-- The engine's fill texture is forbidden: SetPoint against it errors.
	if parent:IsEngineDriven() then
		self.fillTintReady = false
		self:SetFillTintShown(false)
		return
	end
	local fillTexture = parent.frame:GetStatusBarTexture()
	if fillTexture == nil then return end

	local fillDirection = parent.fillDirection or "leftRight"
	AnchorFillEdgeClips(self, bounds, clip, fillTexture, fillDirection)
	self.fillTintReady = true

	local Bar = TRB.Functions.Bar
	tint:SetOrientation(Bar:GetOrientationFromFillDirection(fillDirection))
	tint:SetReverseFill(Bar:GetReverseFillFromFillDirection(fillDirection))
	tint:SetRotatesTexture(Bar:IsVerticalFill(fillDirection))
	-- The whole frame, which the parent's fill texture spans when full, so the two textures line up.
	tint:ClearAllPoints()
	tint:SetAllPoints(parent.frame)

	local texturePath = parent.resourceTexture
	if texturePath ~= nil and texturePath ~= self._fillTintTexturePath then
		self._fillTintTexturePath = texturePath
		tint:SetStatusBarTexture(texturePath)
		-- A new texture resets its vertex color, so it stays clear until the next tint.
		local texture = tint:GetStatusBarTexture()
		texture:SetVertexColor(0, 0, 0, 0)
		self.fillTintTexture = texture
	end
end

---Creates the fill tint: a full copy of the parent's fill, clipped on both axes to the visible fill, that takes a
---color result without touching the fill's own color or gradient. Starts hidden. Idempotent.
function TRB.Classes.OverlaySlot:CreateFillTint()
	if self.fillTintBoundsFrame then return end

	local parent = self.parentNode
	local prefix = parent.name .. "_" .. self.slotName .. "_FillTint"
	local bounds = CreateFrame("Frame", prefix .. "Bounds", parent.frame)
	bounds:SetFrameLevel(parent.frame:GetFrameLevel() + FILL_TINT_LEVEL_OFFSET)
	bounds:SetClipsChildren(true)
	bounds:Hide()

	local clip = CreateFrame("Frame", prefix .. "Clip", bounds)
	clip:SetFrameLevel(bounds:GetFrameLevel())
	clip:SetClipsChildren(true)

	local tint = CreateFrame("StatusBar", prefix, clip)
	tint:SetFrameLevel(bounds:GetFrameLevel())
	tint:SetStatusBarTexture(FILL_TINT_DEFAULT_TEXTURE)
	tint:SetMinMaxValues(0, 1)
	tint:SetValue(1, Enum.StatusBarInterpolation.Immediate)
	local texture = tint:GetStatusBarTexture()
	texture:SetVertexColor(0, 0, 0, 0)

	self.fillTintBoundsFrame = bounds
	self.fillTintClipFrame = clip
	self.fillTintFrame = tint
	self.fillTintTexture = texture
	self.fillTintReady = false
	self._fillTintTexturePath = FILL_TINT_DEFAULT_TEXTURE
	self._fillTintShown = false
	self:ReanchorFillTint()
end

---Tints the fill from a ColorCurve result, which may hold secrets. No-op if not created.
---@param colorResult LuaCurveEvaluatedResult
function TRB.Classes.OverlaySlot:SetFillTintColorResult(colorResult)
	local texture = self.fillTintTexture
	if texture == nil then return end
	texture:SetVertexColor(colorResult:GetRGBA())
end

---Shows or hides the fill tint; it shows only once anchored. No-op if not created.
---@param shown boolean
function TRB.Classes.OverlaySlot:SetFillTintShown(shown)
	local bounds = self.fillTintBoundsFrame
	if bounds == nil then return end
	shown = shown and self.fillTintReady == true
	if self._fillTintShown == shown then return end
	self._fillTintShown = shown
	bounds:SetShown(shown)
end

-- ============================================================================
-- End Cap (fixed-width band at the fill's leading edge, growing inward)
-- ============================================================================
-- The end cap anchors a fixed-width colored band's leading edge to the primary
-- fill texture's leading edge, extending backward into the fill, inside a clip
-- container. The clip trims the band at the bar start, so a fill narrower than
-- the cap shows a proportionally shrunken cap and an empty fill shows none.
-- Past the inner bar end, a band pinned there shows what the clip trims off the riding band's front.

---Re-anchors the end cap's clips and bands. Called on geometry changes only; once anchored, the bands follow the fill.
function TRB.Classes.OverlaySlot:ReanchorEndCap()
	local clip = self.endCapClipFrame
	if clip == nil then return end

	local parent = self.parentNode
	-- The engine's fill texture is forbidden: SetPoint against it errors. A cap on an engine-driven
	-- bar would have to be a region the engine's own button owns.
	if parent:IsEngineDriven() then
		self:HideEndCap()
		self.endCapReady = false
		return
	end

	local fillDirection = parent.fillDirection or "leftRight"
	local isVertical = TRB.Functions.Bar:IsVerticalFill(fillDirection)
	local fillTexture = parent.frame:GetStatusBarTexture()

	-- Both axes trim to the inner bar: the cap draws above the backdrop edge, so its sub-pixel spill
	-- would otherwise land on the border and read as a taller cap.
	clip:ClearAllPoints()
	local clipLX, clipTY, clipRX, clipBY = self:GetAnchorInsets(fillDirection)
	-- The edge of an empty fill, which the cap hangs on, sits up to half a unit into the bar. Without a border that would show.
	local size = isVertical and parent.height or parent.width
	local emptyEdge = math.max(size - math.floor(size + 0.499), parent.border)
	if fillDirection == "rightLeft" then
		clipRX = -emptyEdge
	elseif fillDirection == "bottomTop" then
		clipBY = emptyEdge
	elseif fillDirection == "topBottom" then
		clipTY = -emptyEdge
	else
		clipLX = emptyEdge
	end
	clip:SetPoint("TOPLEFT", parent.frame, "TOPLEFT", clipLX, clipTY)
	clip:SetPoint("BOTTOMRIGHT", parent.frame, "BOTTOMRIGHT", clipRX, clipBY)
	self.endCapReady = true

	local band = self.endCapFrame
	local pinnedClip = self.endCapPinnedClipFrame
	local pinnedBand = self.endCapPinnedFrame
	if band == nil or pinnedClip == nil or pinnedBand == nil then
		return
	end

	-- The cross axis stays inside the side borders unless fullHeight extends the bands through them.
	local crossInset = self.fullHeight and 0 or (2 * parent.border)
	local capWidth = TRB.Functions.Bar:RoundToPixels(math.max(1, self.endCapWidth or 1))
	local crossSize = math.max(1, (isVertical and parent.width or parent.height) - crossInset)
	if isVertical then
		band:SetSize(crossSize, capWidth)
		pinnedBand:SetSize(crossSize, capWidth)
	else
		band:SetSize(capWidth, crossSize)
		pinnedBand:SetSize(capWidth, crossSize)
	end

	-- edgeNudge closes the seam fractional-scale rounding leaves between the fill edge and the band. An empty fill's edge
	-- sits up to half a unit into the bar, and with the nudge it must stay under the border, so a thin one or none has less.
	-- The pinned clip ends at the riding band's trailing edge, so the two bands never overlap.
	local edgeNudge = math.max(0, math.min(0.5, parent.border - 0.5))
	band:ClearAllPoints()
	pinnedClip:ClearAllPoints()
	pinnedBand:ClearAllPoints()
	if fillDirection == "rightLeft" then
		band:SetPoint("LEFT", fillTexture, "LEFT", -edgeNudge, 0)
		pinnedClip:SetPoint("TOPRIGHT", parent.frame, "TOPRIGHT")
		pinnedClip:SetPoint("BOTTOMLEFT", fillTexture, "BOTTOMLEFT", capWidth - edgeNudge, 0)
		pinnedBand:SetPoint("LEFT", clip, "LEFT")
	elseif fillDirection == "bottomTop" then
		band:SetPoint("TOP", fillTexture, "TOP", 0, edgeNudge)
		pinnedClip:SetPoint("BOTTOMLEFT", parent.frame, "BOTTOMLEFT")
		pinnedClip:SetPoint("TOPRIGHT", fillTexture, "TOPRIGHT", 0, edgeNudge - capWidth)
		pinnedBand:SetPoint("TOP", clip, "TOP")
	elseif fillDirection == "topBottom" then
		band:SetPoint("BOTTOM", fillTexture, "BOTTOM", 0, -edgeNudge)
		pinnedClip:SetPoint("TOPLEFT", parent.frame, "TOPLEFT")
		pinnedClip:SetPoint("BOTTOMRIGHT", fillTexture, "BOTTOMRIGHT", 0, capWidth - edgeNudge)
		pinnedBand:SetPoint("BOTTOM", clip, "BOTTOM")
	else -- leftRight
		band:SetPoint("RIGHT", fillTexture, "RIGHT", edgeNudge, 0)
		pinnedClip:SetPoint("TOPLEFT", parent.frame, "TOPLEFT")
		pinnedClip:SetPoint("BOTTOMRIGHT", fillTexture, "BOTTOMRIGHT", edgeNudge - capWidth, 0)
		pinnedBand:SetPoint("RIGHT", clip, "RIGHT")
	end
end

---Creates the end cap system: a clip container, the band riding the fill edge, and the band pinned to the inner bar end.
---Idempotent: calling this multiple times is safe.
function TRB.Classes.OverlaySlot:CreateEndCap()
	if self.endCapClipFrame then
		return
	end

	local parent = self.parentNode
	local clipName = parent.name .. "_" .. self.slotName .. "_EndCapClip"

	-- Create clip container off-screen so any initial flash is invisible to the user.
	-- It will be reanchored to the correct position after one frame.
	local clip = CreateFrame("Frame", clipName, parent.frame)
	-- Above the casting/spending and range overlays; the band shares this level so +9 stays free for markers.
	clip:SetFrameLevel(parent.frame:GetFrameLevel() + 8)
	clip:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10000, 10000)
	clip:SetSize(1, 1)
	clip:SetClipsChildren(true)

	local bandName = parent.name .. "_" .. self.slotName .. "_EndCap"
	---@class TRB.Classes.OverlaySlot.EndCapBand : Frame
	local band = CreateFrame("Frame", bandName, clip)
	band:SetFrameLevel(clip:GetFrameLevel())
	band.texture = band:CreateTexture(nil, "ARTWORK")
	band.texture:SetAllPoints(band)
	band.texture:SetTexture("Interface\\Buttons\\WHITE8X8")

	-- Nested in the cap's clip, so it also stays inside the inner bar.
	local pinnedClip = CreateFrame("Frame", clipName .. "Pinned", clip)
	pinnedClip:SetFrameLevel(clip:GetFrameLevel())
	pinnedClip:SetClipsChildren(true)

	---@type TRB.Classes.OverlaySlot.EndCapBand
	local pinnedBand = CreateFrame("Frame", bandName .. "Pinned", pinnedClip)
	pinnedBand:SetFrameLevel(clip:GetFrameLevel())
	pinnedBand.texture = pinnedBand:CreateTexture(nil, "ARTWORK")
	pinnedBand.texture:SetAllPoints(pinnedBand)
	pinnedBand.texture:SetTexture("Interface\\Buttons\\WHITE8X8")

	self.endCapClipFrame = clip
	self.endCapFrame = band
	self.endCapPinnedClipFrame = pinnedClip
	self.endCapPinnedFrame = pinnedBand
	self.endCapReady = false
	-- Reset memoized state so the freshly-created frame re-applies its color.
	self._endCapColorFlat = false

	-- After one frame, reanchor the clip to the correct position on the bar.
	-- Any flash from initial geometry happens off-screen during this frame.
	local slot = self
	C_Timer.After(0, function()
		if slot.endCapClipFrame then
			slot:ReanchorEndCap()
		end
	end)
end

---Sets the fill-axis width of the end cap band. No-op if not created.
---@param width number # The desired fill-axis width in pixels
function TRB.Classes.OverlaySlot:SetEndCapWidth(width)
	if self.endCapWidth == width then return end
	self.endCapWidth = width
	-- Before the first (off-screen) anchor pass, the creation timer applies the width instead
	if self.endCapReady then
		self:ReanchorEndCap()
	end
end

---Sets the end cap band color from an AARRGGBB hex string. No-op if not created.
---@param colorString string
function TRB.Classes.OverlaySlot:SetEndCapColor(colorString)
	local band, pinnedBand = self.endCapFrame, self.endCapPinnedFrame
	if band == nil or pinnedBand == nil then return end
	-- A flag beside the string, so a nil color still counts as applied without building a signature.
	if self._endCapColorFlat and self._endCapColor == colorString then return end
	self._endCapColorFlat = true
	self._endCapColor = colorString
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(colorString, true)
	band.texture:SetVertexColor(r, g, b, a)
	pinnedBand.texture:SetVertexColor(r, g, b, a)
end

---Sets the end cap band color from a ColorCurve result (secret-safe; bypasses the color cache).
---@param colorResult LuaCurveEvaluatedResult
function TRB.Classes.OverlaySlot:SetEndCapColorResult(colorResult)
	local band, pinnedBand = self.endCapFrame, self.endCapPinnedFrame
	if band == nil or pinnedBand == nil then return end
	if colorResult == nil or type(colorResult.GetRGBA) ~= "function" then
		return
	end
	self._endCapColorFlat = false
	band.texture:SetVertexColor(colorResult:GetRGBA())
	pinnedBand.texture:SetVertexColor(colorResult:GetRGBA())
end

---Shows or hides the end cap. No-op if not created.
---@param shown boolean
function TRB.Classes.OverlaySlot:SetEndCapShown(shown)
	local clip = self.endCapClipFrame
	if not clip then return end
	-- The group pass re-asserts every cap on each value write; skip a repeat on the same frame.
	if self._endCapShownClip == clip and self._endCapShown == shown then return end
	clip:SetShown(shown)
	self._endCapShownClip = clip
	self._endCapShown = shown
end

---Shows the end cap. No-op if not created.
function TRB.Classes.OverlaySlot:ShowEndCap()
	self:SetEndCapShown(true)
end

---Hides the end cap. No-op if not created.
function TRB.Classes.OverlaySlot:HideEndCap()
	if not self.endCapClipFrame then return end
	self.endCapClipFrame:Hide()
	self._endCapShownClip = self.endCapClipFrame
	self._endCapShown = false
end

---Returns the end cap band frame, or nil if not created.
---@return Frame?
function TRB.Classes.OverlaySlot:GetEndCapFrame()
	return self.endCapFrame
end

-- ============================================================================
-- Aggregate Operations
-- ============================================================================

---Re-anchors all existing overlay frame types on this slot.
---Called from BarNode:SetDimensions() and BarNode:SetTextures().
function TRB.Classes.OverlaySlot:Reanchor()
	local parent = self.parentNode

	-- Re-anchor generic overlay if it exists
	if self.overlayFrame then
		self.overlayFrame:ClearAllPoints()
		local lX, tY, rX, bY = self:GetAnchorInsets(parent.fillDirection)
		self.overlayFrame:SetPoint("TOPLEFT", parent.frame, "TOPLEFT", lX, tY)
		self.overlayFrame:SetPoint("BOTTOMRIGHT", parent.frame, "BOTTOMRIGHT", rX, bY)
	end

	-- Re-anchor appended overlay if it exists
	self:ReanchorAppendedOverlay(true)

	-- Re-anchor inset overlay if it exists
	self:ReanchorInsetOverlay(true)

	self:ReanchorCastProbe()

	-- Re-anchor range overlays if they exist
	self:ReanchorRangeOverlays(true)

	self:ReanchorFillTint()

	-- Re-anchor end cap if it exists
	self:ReanchorEndCap()
end

---Reapplies the stored texture and color to all existing overlay frame types.
---Does NOT call Show/Hide — purely cosmetic refresh.
---Called from ApplyBarGroupsAppearance when textures/colors change in options.
function TRB.Classes.OverlaySlot:RefreshAppearance()
	local Color = TRB.Functions.Color

	if self.texture then
		if self.overlayFrame then
			self:SetOverlayTexture(self.texture)
		end
		if self.appendedOverlayFrame then
			self:SetAppendedOverlayTexture(self.texture)
		end
		if self.insetOverlayFrame then
			self:SetInsetOverlayTexture(self.texture)
		end
	end

	if self.color then
		if self.overlayFrame then
			Color:ApplyOverlayFillColor(self, self.color)
		end
		if self.appendedOverlayFrame then
			Color:ApplyOverlayFillColor(self, self.color, "appended")
		end
	end

	if self.insetOverlayFrame and (self.spendingColor or self.color) then
		Color:ApplyOverlayFillColor(self, self.spendingColor or self.color, "inset")
		end

	if self.rangeOverlayFrames then
		for index = RANGE_BASELINE_INDEX, #self.rangeOverlayFrames do
			if self.rangeTexture then
				self:SetRangeOverlayTexture(index, self.rangeTexture)
			end
			local rangeColor = self.rangeColors[index]
			if rangeColor then
				Color:ApplyRangeOverlayFillColor(self, index, rangeColor)
			end
		end
	end
end

---Hides all overlay frame types on this slot.
function TRB.Classes.OverlaySlot:HideAll()
	self:HideOverlay()
	self:HideAppendedOverlay()
	self:HideInsetOverlay()
	self:HideRangeOverlays()
	self:SetFillTintShown(false)
	self:HideEndCap()
end
