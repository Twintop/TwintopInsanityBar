local _, TRB = ...
TRB.Classes = TRB.Classes or {}

-- Monotonic counter for globally unique BarNode frame names.
-- Prevents WoW's CreateFrame from returning a stale frame when called with a
-- global name that still exists in _G from a previous BarNode:Destroy() cycle.
local barNodeCounter = 0

--[[
	BarNode: The atomic unit of the bar system.
	Represents a single StatusBar with its container frame, border frame, resource frame, and thresholds.
	This is the building block for both primary bars (N=1) and secondary "combo point" bars (N>1).
]]

---A bar's side ability icon: a bordered backdrop frame wrapping a single texture.
---@class TRB.Classes.BarNode.Icon : Frame, BackdropTemplate
---@field public texture Texture
---@field public tooltipProvider fun():any, integer?|nil # Supplies the hovered value and its invalidation token; nil disables the tooltip
---@field public tooltipSetter (fun(tooltip: GameTooltip, value: any))? # Fills the tooltip from the value; the spell by id when nil
---@field public tooltipToken integer? # Token the currently-shown tooltip was built from
---@field public tooltipElapsed number? # Throttle accumulator for the hover refresh

---The uninterruptible shield: a dedicated frame wrapping a single texture. It gets its own frame (not just
---a texture) so its frame level can be set per-mode -- above the bar's tick lines (but under the icon) to
---draw over the bar, below the bar to peek out behind. Draw layers alone can't order across separate frames.
---@class TRB.Classes.BarNode.Shield : Frame
---@field public texture Texture
---@field public mode trbCastBarIconShieldMode? # Last mode applied by ApplyShieldLayout, so the setters can re-assert the frame level each show

---A threshold line's spell icon with its cooldown swipe.
---@class TRB.Classes.ThresholdFrame.Icon : Frame, BackdropTemplate
---@field public texture TRB.Classes.ThresholdFrame.IconTexture
---@field public cooldown TRB.Classes.ThresholdFrame.Cooldown
---@field public borderColorCache number[]? # Last border color written, as { r, g, b, a }

---@class TRB.Classes.ThresholdFrame.IconTexture : Texture
---@field public trbVertexWhite boolean? # Whether the last vertex color written was white, so repeat writes are skipped
---@field public trbDesaturated boolean? # Desaturation last written, so repeat writes are skipped

---@class TRB.Classes.ThresholdFrame.Cooldown : Cooldown
---@field public trbStart number? # Swipe last written, so repeat writes are skipped
---@field public trbDuration number?
---@field public trbDrawSwipe boolean? # The template's swipe, edge, and countdown text settings, recorded before the first style change
---@field public trbDrawEdge boolean?
---@field public trbHideNumbers boolean?
---@field public noCooldownCount boolean? # Read by cooldown text addons such as OmniCC

---@class TRB.Classes.ThresholdFrame.LineTexture : Texture
---@field public trbAlpha number? # Alpha last written, so repeat writes are skipped
---@field public trbExtendLow number? # Extension toward the icon last anchored; nil forces the next write
---@field public trbExtendHigh number?
---@field public trbExtendVertical boolean?

---A threshold line registered on a node. Functions/Threshold.lua's Reset functions create its pieces.
---@class TRB.Classes.ThresholdFrame : Frame
---@field public texture TRB.Classes.ThresholdFrame.LineTexture
---@field public hasIcon boolean
---@field public icon TRB.Classes.ThresholdFrame.Icon? # Only on thresholds that show an icon
---@field public lineThickness number?
---@field public trbWidth number? # Size last written, so repeat writes are skipped
---@field public trbHeight number?
---@field public trbColor string? # Hex SetThresholdColor last painted
---@field public trbColorNormalized boolean? # Its normalize flag
---@field public trbColorIcon boolean? # Whether the icon border was painted with it; nil forces the next write
---@field public trbIconLayout table? # Its icon's entry in the parent's overlap layout
---@field public trbProbe StatusBar? # What a thin line hangs on where its bar's fill can end half a unit either way (Threshold.lua PlaceLine)
---@field public trbGateCurve LuaColorCurveObject? # The cooldown gate that wrote its alpha, so the alpha is restored once the gate lifts
---@field public trbShown boolean? # Its own shown state last written, so repeat writes are skipped; nil forces the next write
---@field public trbInactive boolean? # Whether a custom line that no longer applies was put away, until its next draw
---@field public trbCurveLevel integer? # Level a color curve last wrote, so repeat writes are skipped; nil forces the next write
---@field public trbCurveIconLevel integer? # Overlap layout level that curve write used for the icon

---The node's StatusBar, plus what other modules hang on it.
---@class TRB.Classes.BarNode.Frame : StatusBar, BackdropTemplate, TRB.Classes.GlowTarget
---@field public backdropInfo backdropInfo?
---@field public thresholds TRB.Classes.ThresholdFrame[] # Mirror of the node's thresholds
---@field public trbCastbarOverlays table? # Castbar overlay texture pool, rebuilt when the frame changes
---@field public trbTargetStageLines table? # Target cast bar empower stage line pool

---What Bar:PaintNode last drew on a node. false for a color means something else paints that element.
---@class TRB.Classes.BarNode.Painted
---@field public valid boolean # Whether the node still wears it
---@field public pass integer? # resolvedIndicators.passVersion it was drawn under
---@field public barKey string?
---@field public fill string|table|false|nil
---@field public border string|false|nil
---@field public background string|false|nil
---@field public endCapElement string?
---@field public endCapColor string?
---@field public source table? # The settings a shared bar's colors came from, nil while a gradient row colors its border or background
---@field public curved boolean? # Whether the node still wears the curve colors below, over the elements recorded as false above
---@field public power integer? # CurveMemo.powerVersion they were drawn at
---@field public powerType Enum.PowerType?
---@field public fillCurve LuaColorCurveObject?
---@field public borderCurve LuaColorCurveObject?
---@field public backgroundCurve LuaColorCurveObject?
---@field public rowsPass integer? # resolvedIndicators.passVersion those curves were made under, from the rows, colors, and maximum below; nil when other curves were drawn since
---@field public fillRow table? # The gradient row on each element
---@field public borderRow table?
---@field public backgroundRow table?
---@field public baseFill string|table? # The color each curve starts from, and the fill, border, or background no curve colors
---@field public baseBorder string?
---@field public baseBackground string?
---@field public curveMax number? # The maximum of the resource the curves follow

---What a multi-node bar was last drawn from as a whole, shared by the group and its nodes. Only Bar:HoldGroup and
---Bar:SetHeldNodeValue set the flags.
---@class TRB.Classes.BarGroup.Hold
---@field public valueEpoch integer # The newest valueEpoch among its nodes
---@field public painted boolean # Whether every node still wears the colors it was drawn in
---@field public valued boolean # Whether every node still has the value it was drawn at
---@field public pass integer? # resolvedIndicators.passVersion it was drawn under
---@field public power integer? # CurveMemo.powerVersion it was drawn at; nil when no curve colors a node
---@field public max integer? # How many nodes were drawn
---@field public count number? # What it was drawn from, as the caller passed it
---@field public a any
---@field public b any
---@field public c any
---@field public d any

---@class TRB.Classes.BarNode
---@field public frame TRB.Classes.BarNode.Frame # The single consolidated StatusBar frame
---@field public resourceKey string # Color cache keys for this node's fill, border, background, and gradient
---@field public borderKey string
---@field public backgroundKey string
---@field public gradientKey string
---@field public overlaySlots table<string, TRB.Classes.OverlaySlot> # Named overlay slots keyed by slot name
---@field public thresholds TRB.Classes.ThresholdFrame[]
---@field public spellLines TRB.Classes.ThresholdLineList? # Its built-in threshold lines, as UpdateSpellThresholds last listed them
---@field public index integer
---@field public name string
---@field public width number
---@field public height number
---@field public border number # As drawn: in UI units, rounded to whole screen pixels
---@field public isVisible boolean
---@field public smooth boolean?
---@field public resourceTexture string? # Stored fill texture path, which a fill tint copies
---@field public borderTexture string? # Stored border texture path for toggling edge visibility
---@field public backgroundTexture string? # Stored background texture path, reused for the side ability icon's backdrop
---@field public gradientActive boolean? # Whether a gradient is currently applied to the fill texture
---@field public fillDirection trbFillDirection? # Current fill direction for this node
---@field public group TRB.Classes.BarGroup? # Back-reference to the owning BarGroup
---@field public engineDriven boolean? # True while the aura engine owns this node's fill; nil when the node fills itself
---@field public hasTimerDuration boolean? # True while a bound DurationObject animates the fill C-side, which leaves GetValue meaningless
---@field public endCapConfig table? # Active end cap config: { color, width, useBorderColor, useBorderColorExceptDefault, defaultBorderColor }; nil when disabled
---@field public endCapIndicatorActive boolean? # Whether a Color Indicator owned the end cap color last frame (so it reverts cleanly when the indicator drops)
---@field public icon TRB.Classes.BarNode.Icon? # Side ability icon frame (lazily created by EnsureIcon); nil when the bar has no icon
---@field public iconTexture string|integer? # Last texture applied to the icon, so repeat sets are skipped
---@field private _iconBorder number? # Border thickness the icon's backdrop was laid out with, so it can be rebuilt
---@field private _iconBorderR number? # Last icon border color written, so repeat writes are skipped
---@field private _iconBorderG number?
---@field private _iconBorderB number?
---@field private _iconBorderA number?
---@field private _iconBackgroundR number? # Last icon background color written, so repeat writes are skipped
---@field private _iconBackgroundG number?
---@field private _iconBackgroundB number?
---@field private _iconBackgroundA number?
---@field private _ecEnabled boolean? # End cap inputs last applied, so ApplyEndCap skips unchanged calls
---@field private _ecColor string?
---@field private _ecWidth number?
---@field private _ecUseBC boolean?
---@field private _ecUseBCED boolean?
---@field private _ecDefaultBorder string?
---@field public shield TRB.Classes.BarNode.Shield? # Uninterruptible shield (lazily created by EnsureShield); its own frame so its level can order above the icon or below the bar
---@field public markerFrame Frame? # Topmost overlay frame for tick and stage lines (lazily created by GetMarkerFrame)
---@field public fillWrites integer # Bumped by fill writes that leave no color cache entry (curve, gradient, texture)
---@field public borderWrites integer # Bumped by border writes that leave no color cache entry (curve, texture, border size)
---@field public appearanceVersion integer # Bumped by writes to the fill's texture, direction, flat color, gradient, or border width
---@field public appliedValuesVersion integer? # Health or pet values version its fill was last drawn from
---@field public appliedValueEpoch integer? # valueEpoch right after that draw
---@field public appliedFillWrites integer? # fillWrites right after that draw
---@field public valueEpoch integer # A fresh number on every write to the frame's value, range, timer, or texture
---@field public value number # What SetValue last gave the fill, which may be secret, and more than the fill can show
---@field public easedValue number? # Where a smoothed SetValue sent the fill, which may still be on its way; nil after any other
---@field public castProbe StatusBar? # The casting slot's probe while a cast is drawn, given every value the fill is
---@field public rangeMax number? # The frame's max as last set when plain; nil when secret or unknown
---@field public painted TRB.Classes.BarNode.Painted # What Bar:PaintNode last drew; any other write to a color, size, texture, End Cap, or icon drops it
---@field public hold TRB.Classes.BarGroup.Hold # Its group's
---@field public paintedUninterruptible boolean? # Whether a cast bar's node was last painted for a cast that can't be interrupted
TRB.Classes.BarNode = {}
TRB.Classes.BarNode.__index = TRB.Classes.BarNode

-- Shared across nodes, so an epoch read from one node never matches another's.
local valueEpochCounter = 0
---Records a write to a node's value, range, timer, or texture.
---@param node TRB.Classes.BarNode
local function StampValue(node)
	valueEpochCounter = valueEpochCounter + 1
	node.valueEpoch = valueEpochCounter
	local hold = node.hold
	hold.valued, hold.valueEpoch = false, valueEpochCounter
end

---Drops the record of a node's look, and with it its group's, before something else changes that look.
---@param node TRB.Classes.BarNode
local function DropPaint(node)
	node.painted.valid = false
	node.hold.painted = false
end

---Creates a new BarNode
---@param parent Frame # The parent frame to attach this node to
---@param name string # Base name for the frame
---@param index integer # Index of this node within its group (1-based)
---@param hold TRB.Classes.BarGroup.Hold? # Its group's
---@return TRB.Classes.BarNode
function TRB.Classes.BarNode:New(parent, name, index, hold)
	local self = {}
	setmetatable(self, TRB.Classes.BarNode)

	self.index = index or 1
	self.name = name or "TwintopResourceBarFrame"

	-- Include index in name for unique cache keys when index > 0
	if index and index > 0 then
		self.name = self.name .. "_" .. index
	end
	-- Color cache keys, built once: the name never changes after construction.
	self.resourceKey = self.name .. "_resource"
	self.borderKey = self.name .. "_border"
	self.backgroundKey = self.name .. "_background"
	self.gradientKey = self.name .. "_gradient"
	self.fillWrites = 0
	self.borderWrites = 0
	self.appearanceVersion = 0

	-- Append a monotonic counter to guarantee a globally unique frame name.
	-- Without this, CreateFrame can return a stale frame object from _G when
	-- a previous BarNode with the same base name was destroyed but its global
	-- name entry was not cleared (WoW does not remove _G entries on SetParent(nil)).
	barNodeCounter = barNodeCounter + 1
	local uniqueFrameName = self.name .. "_v" .. barNodeCounter

	self.thresholds = {}
	self.width = 100
	self.height = 20
	self.border = 2
	self.isVisible = false
	self.smooth = nil
	self.value = 0
	self.borderTexture = nil
	self.fillDirection = "leftRight"
	self.overlaySlots = {}

	-- Create a single consolidated StatusBar frame
	self.frame = CreateFrame("StatusBar", uniqueFrameName, parent, "BackdropTemplate")
	self.frame:SetFrameStrata("BACKGROUND")
	-- Hide by default - nodes should only be shown explicitly
	self.frame:Hide()

	-- Initialize the frame's thresholds array for compatibility
	self.frame.thresholds = self.thresholds
	self.hold = hold or { painted = false, valued = false }
	self.painted = { valid = false }
	StampValue(self)

	return self
end

---Writes the side icon's border color unless it already holds it.
---@private
function TRB.Classes.BarNode:_SetIconBorderColor(r, g, b, a)
	if self._iconBorderR == r and self._iconBorderG == g and self._iconBorderB == b and self._iconBorderA == a then
		return
	end
	self._iconBorderR, self._iconBorderG, self._iconBorderB, self._iconBorderA = r, g, b, a
	self.icon:SetBackdropBorderColor(r, g, b, a)
end

---Writes the side icon's background color unless it already holds it.
---@private
function TRB.Classes.BarNode:_SetIconBackgroundColor(r, g, b, a)
	if self._iconBackgroundR == r and self._iconBackgroundG == g and self._iconBackgroundB == b and self._iconBackgroundA == a then
		return
	end
	self._iconBackgroundR, self._iconBackgroundG, self._iconBackgroundB, self._iconBackgroundA = r, g, b, a
	self.icon:SetBackdropColor(r, g, b, a)
end

---Sets the value of the StatusBar
---@param value number # The current value
---@param smooth boolean? # Whether to use smooth animation (default: uses node's smooth setting)
function TRB.Classes.BarNode:SetValue(value, smooth)
	if smooth == nil then
		smooth = self.smooth or false
	end

	local interpolation = smooth and Enum.StatusBarInterpolation.ExponentialEaseOut or Enum.StatusBarInterpolation.Immediate
	self.frame:SetValue(value, interpolation)
	self.value = value
	if smooth then
		self.easedValue = value
	else
		self.easedValue = nil
	end
	if self.castProbe ~= nil then
		self.castProbe:SetValue(value, interpolation)
	end
	StampValue(self)
end

---Records a write to the frame's value or range made without these methods.
function TRB.Classes.BarNode:MarkFrameWritten()
	StampValue(self)
	self.rangeMax = nil
end

---True while the aura engine owns this node's fill. Its fill texture is a forbidden object, so
---anything that would anchor to the fill edge has to sit the frame out rather than follow it.
---@return boolean
function TRB.Classes.BarNode:IsEngineDriven()
	return self.engineDriven == true
end

---Sets the StatusBar value using a DurationObject for secret-safe animation.
---The StatusBar will automatically animate based on the DurationObject's internal timing.
---@param durationObject any # A DurationObject from C_Spell.GetSpellChargeDuration() or similar
---@param interpolation any? # Enum.StatusBarInterpolation value (default: Immediate)
---@param direction any? # Enum.StatusBarTimerDirection value (default: ElapsedTime)
function TRB.Classes.BarNode:SetTimerDuration(durationObject, interpolation, direction)
	if durationObject == nil then return end
	interpolation = interpolation or Enum.StatusBarInterpolation.Immediate
	direction = direction or Enum.StatusBarTimerDirection.ElapsedTime
	self.frame:SetTimerDuration(durationObject, interpolation, direction)
	self.hasTimerDuration = true
	self:MarkFrameWritten()
end

---Clears any active DurationObject-driven animation, restoring normal SetValue behavior.
---Hides and re-shows the StatusBar to force WoW to drop the timer binding.
function TRB.Classes.BarNode:ClearTimerDuration()
	if self.hasTimerDuration then
		local shouldRestoreVisibility = self.isVisible
		self.frame:Hide()
		self.frame:SetMinMaxValues(0, 1)
		self.frame:SetValue(0)
		if shouldRestoreVisibility then
			self.frame:Show()
		end
		self.hasTimerDuration = false
		self.value = 0
		self.easedValue = nil
		StampValue(self)
		self.rangeMax = 1
	end
end

---Sets the minimum and maximum values for the StatusBar
---@param min number
---@param max number
function TRB.Classes.BarNode:SetMinMax(min, max)
	self.frame:SetMinMaxValues(min, max)
	StampValue(self)
	if issecretvalue(min) or issecretvalue(max) then
		self.rangeMax = nil
	else
		self.rangeMax = max
	end
end

---Gets the current min/max values
---@return number min
---@return number max
function TRB.Classes.BarNode:GetMinMax()
	return self.frame:GetMinMaxValues()
end

---Sets the color of the resource bar (flat color). Clears any active gradient.
---@param colorString string # ARGB hex color string (e.g., "FFFF0000" for red)
function TRB.Classes.BarNode:SetColor(colorString)
	if self.gradientActive then
		self:ClearGradient()
	end
	-- The setter's own cache check, inlined: an unchanged color, the usual per-tick case, makes no call.
	local cached = TRB.Data.cache.colors.bar[self.resourceKey]
	if cached ~= nil and colorString ~= nil and cached.source == colorString then
		return
	end
	DropPaint(self)
	TRB.Functions.Color:SetStatusBarColorFromRGBAString(self.frame, self.resourceKey, colorString)
	self.appearanceVersion = self.appearanceVersion + 1
end

---Sets the color of the resource bar from a ColorCurve result. Clears any active gradient.
---@param colorResult LuaCurveEvaluatedResult
function TRB.Classes.BarNode:SetColorCurve(colorResult)
	if colorResult == nil or type(colorResult.GetRGBA) ~= "function" then
		return
	end
	-- A curve painting over its own element leaves the rest of the node's record standing.
	local painted = self.painted
	self.hold.painted = false
	if painted.fill ~= false then
		painted.valid = false
	elseif painted.fillCurve ~= nil then
		painted.curved = false
	end
	self:ClearGradient()
	TRB.Data.cache.colors.bar[self.resourceKey] = nil
	self.fillWrites = self.fillWrites + 1
	local texture = self.frame:GetStatusBarTexture()
	if texture then
		texture:SetVertexColor(colorResult:GetRGBA())
	end
end

---Applies a two-color gradient to the bar fill texture.
---Sets vertex color to white so the gradient colors render faithfully.
---@param color1String string # ARGB hex color string for the start color
---@param color2String string # ARGB hex color string for the end color
---@param direction string # "horizontal" or "vertical"
function TRB.Classes.BarNode:SetColorGradient(color1String, color2String, direction)
	local cacheKey = self.gradientKey
	local cache = TRB.Data.cache.colors.gradient
	local cached = cache[cacheKey]
	if cached and cached.color1 == color1String and cached.color2 == color2String and cached.direction == direction then
		return
	end
	DropPaint(self)

	local Color = TRB.Functions.Color
	local r1, g1, b1, a1 = Color:GetRGBAFromString(color1String, true)
	local r2, g2, b2, a2 = Color:GetRGBAFromString(color2String, true)

	-- Set vertex color to white so gradient colors are not tinted
	TRB.Data.cache.colors.bar[self.resourceKey] = nil
	self.fillWrites = self.fillWrites + 1
	self.appearanceVersion = self.appearanceVersion + 1
	self.frame:SetStatusBarColor(1, 1, 1, 1)

	local texture = self.frame:GetStatusBarTexture()
	if texture then
		local apiDirection = direction == "vertical" and "VERTICAL" or "HORIZONTAL"
		local minColor = CreateColor(r1, g1, b1, a1)
		local maxColor = CreateColor(r2, g2, b2, a2)
		-- VERTICAL: min=bottom, max=top. Swap so color1 appears at top and color2 at bottom.
		if apiDirection == "VERTICAL" then
			minColor, maxColor = maxColor, minColor
		end
		texture:SetGradient(apiDirection, minColor, maxColor)
	end

	self.gradientActive = true
	cache[cacheKey] = { color1 = color1String, color2 = color2String, direction = direction }
end

---Clears any active gradient on the bar fill texture, resetting it to a neutral white-to-white gradient.
function TRB.Classes.BarNode:ClearGradient()
	if not self.gradientActive then return end
	DropPaint(self)
	local texture = self.frame:GetStatusBarTexture()
	if texture then
		local white = CreateColor(1, 1, 1, 1)
		texture:SetGradient("HORIZONTAL", white, white)
	end
	self.gradientActive = false
	TRB.Data.cache.colors.gradient[self.gradientKey] = nil
	self.appearanceVersion = self.appearanceVersion + 1
end

---Points a useBorderColor end cap at a border color, or at its own color for the configured default when
---useBorderColorExceptDefault asks to keep it.
---@param node TRB.Classes.BarNode
---@param config table # The node's endCapConfig
---@param colorString string? # ARGB hex color string
local function FollowBorderOnEndCap(node, config, colorString)
	local endCapSlot = node.overlaySlots.endCap
	if endCapSlot then
		if config.useBorderColorExceptDefault and colorString == config.defaultBorderColor then
			endCapSlot:SetEndCapColor(config.color)
		else
			endCapSlot:SetEndCapColor(colorString)
		end
	end
end

---Sets the border color
---@param colorString string # ARGB hex color string
function TRB.Classes.BarNode:SetBorderColor(colorString)
	-- The setter's own cache check, inlined: an unchanged color, the usual per-tick case, makes no call.
	local cached = TRB.Data.cache.colors.border[self.borderKey]
	if cached == nil or colorString == nil or cached.source ~= colorString then
		DropPaint(self)
		TRB.Functions.Color:SetBackdropBorderColorFromRGBAString(self.frame, self.borderKey, colorString)
	end

	-- The side ability icon's border is part of the same bar, so it tracks every border recolor
	if self.icon ~= nil then
		self:ApplyIconBorderColor()
	end

	-- End cap border-follow: track the live border color, except when it is at the
	-- configured default and useBorderColorExceptDefault asks to keep the cap's own color.
	-- Skipped while a Color Indicator owns the cap this frame (that takes priority).
	local config = self.endCapConfig
	if config and config.useBorderColor and not self.endCapIndicatorActive then
		FollowBorderOnEndCap(self, config, colorString)
	end
end

---Sets the border color from a curve result
---@param colorResult LuaCurveEvaluatedResult
---@param endCapColorResult any? # Companion result from TRB.Functions.Color:EvaluateEndCapCurve, for useBorderColorExceptDefault
function TRB.Classes.BarNode:SetBorderColorCurve(colorResult, endCapColorResult)
	if colorResult == nil or type(colorResult.GetRGBA) ~= "function" then
		return
	end
	local painted = self.painted
	self.hold.painted = false
	if painted.border ~= false then
		painted.valid = false
	elseif painted.borderCurve ~= nil then
		painted.curved = false
	end
	TRB.Data.cache.colors.border[self.borderKey] = nil
	self.borderWrites = self.borderWrites + 1
	self.frame:SetBackdropBorderColor(colorResult:GetRGBA())
	-- Curve results are secret-safe to pass straight through; the icon border follows the same curve
	if self.icon ~= nil then
		self.icon:SetBackdropBorderColor(colorResult:GetRGBA())
		self._iconBorderR = nil
	end

	-- Curve-driven borders are built with the DEFAULT border color as their base, and the secret
	-- result can't be compared. useBorderColorExceptDefault therefore needs the companion curve
	-- result (same thresholds, based at the cap's own color); without one the cap keeps its own
	-- color. Plain useBorderColor follows the border's curve directly.
	-- Skipped while a Color Indicator owns the cap this frame (that takes priority).
	local config = self.endCapConfig
	if config and config.useBorderColor and not self.endCapIndicatorActive then
		local endCapSlot = self.overlaySlots.endCap
		if endCapSlot then
			if config.useBorderColorExceptDefault then
				if endCapColorResult ~= nil then
					endCapSlot:SetEndCapColorResult(endCapColorResult)
				else
					endCapSlot:SetEndCapColor(config.color)
				end
			else
				endCapSlot:SetEndCapColorResult(colorResult)
			end
		end
	end
end

---Sets the background color
---@param r number # Red (0-1)
---@param g number # Green (0-1)
---@param b number # Blue (0-1)
---@param a number # Alpha (0-1)
function TRB.Classes.BarNode:SetBackgroundColor(r, g, b, a)
	DropPaint(self)
	TRB.Functions.Color:SetBackdropColor(self.frame, self.backgroundKey, r, g, b, a)

	-- The side ability icon's background is part of the same bar, so it tracks every background recolor
	self:ApplyIconBackgroundColor()
end

---Sets the background color from a curve result (bypasses cache comparison for tainted secret values)
---@param colorResult LuaCurveEvaluatedResult
function TRB.Classes.BarNode:SetBackgroundColorCurve(colorResult)
	if colorResult == nil or type(colorResult.GetRGBA) ~= "function" then
		return
	end
	local painted = self.painted
	self.hold.painted = false
	if painted.background ~= false then
		painted.valid = false
	elseif painted.backgroundCurve ~= nil then
		painted.curved = false
	end
	TRB.Data.cache.colors.backdrop[self.backgroundKey] = nil
	self.frame:SetBackdropColor(colorResult:GetRGBA())
	-- Curve results are secret-safe to pass straight through; the icon background follows the same curve
	if self.icon ~= nil then
		self.icon:SetBackdropColor(colorResult:GetRGBA())
		self._iconBackgroundR = nil
	end
end

---Sets the background color from a color string
---@param colorString string # ARGB hex color string
function TRB.Classes.BarNode:SetBackgroundColorFromString(colorString)
	local cached = TRB.Data.cache.colors.backdrop[self.backgroundKey]
	if cached ~= nil and colorString ~= nil and cached.source == colorString then
		if self.icon ~= nil then
			self:ApplyIconBackgroundColor()
		end
		return
	end
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(colorString, true)
	self:SetBackgroundColor(r, g, b, a)
	TRB.Data.cache.colors.backdrop[self.backgroundKey].source = colorString
end

---Sets the dimensions of the node
---@param width number # Outer width (including border), as drawn
---@param height number # Outer height (including border)
---@param border number? # Configured size
---@param sharedBorder number? # The one that the nodes of its row share, as drawn; a node too narrow for it has its own, thinner one
function TRB.Classes.BarNode:SetDimensions(width, height, border, sharedBorder)
	self.width = width
	self.height = height
	DropPaint(self)
	local drawnBorder = self.border
	if border ~= nil then
		drawnBorder = math.min(TRB.Functions.Bar:GetDrawnBorder(border, width, height), sharedBorder or math.huge)
	end
	local borderChanged = drawnBorder ~= self.border
	self.border = drawnBorder
	if borderChanged then
		self.appearanceVersion = self.appearanceVersion + 1
	end

	-- Single frame uses outer dimensions
	self.frame:SetWidth(width)
	self.frame:SetHeight(height)

	-- Re-anchor all overlay slots
	for _, slot in pairs(self.overlaySlots) do
		slot:Reanchor()
	end

	-- Update the backdrop edgeSize when border changes
	if borderChanged and self.frame.backdropInfo then
		if self.border <= 0 then
			-- No border: remove edge from backdrop entirely
			self.frame.backdropInfo.edgeFile = nil
			self.frame.backdropInfo.edgeSize = 0
		else
			-- Restore edge with stored texture path
			self.frame.backdropInfo.edgeFile = self.borderTexture
			self.frame.backdropInfo.edgeSize = self.border
		end
		self.frame.backdropInfo.insets = { left = self.border, right = self.border, top = self.border, bottom = self.border }
		-- Its colors come from the frame, as a layout pass empties the color cache.
		TRB.Functions.Bar:ReapplyBackdrop(self.frame)
		self.borderWrites = self.borderWrites + 1
	end
end

---Sets the border size
---@param size number
function TRB.Classes.BarNode:SetBorderSize(size)
	if self.border ~= size then
		self.appearanceVersion = self.appearanceVersion + 1
	end
	self.border = size
	self:SetDimensions(self.width, self.height, size)
end

---Sets the fill direction for this node's StatusBar.
---Translates a trbFillDirection string into the appropriate WoW API calls:
---SetOrientation (HORIZONTAL/VERTICAL), SetReverseFill (true for rightLeft/topBottom),
---and SetRotatesTexture (true for vertical so the texture rotates 90°).
---@param fillDirection trbFillDirection? # The fill direction to apply
function TRB.Classes.BarNode:SetFillDirection(fillDirection)
	fillDirection = fillDirection or "leftRight"
	if self.fillDirection == fillDirection then
		return
	end
	self.fillDirection = fillDirection
	self.appearanceVersion = self.appearanceVersion + 1
	DropPaint(self)

	local Bar = TRB.Functions.Bar
	local orientation = Bar:GetOrientationFromFillDirection(fillDirection)
	local reverseFill = Bar:GetReverseFillFromFillDirection(fillDirection)
	local isVertical = Bar:IsVerticalFill(fillDirection)

	self.frame:SetOrientation(orientation)
	self.frame:SetReverseFill(reverseFill)
	self.frame:SetRotatesTexture(isVertical)

	-- Re-anchor all overlay slots since their positioning depends on fill direction
	for _, slot in pairs(self.overlaySlots) do
		slot:Reanchor()
	end
end

---Sets the textures for all frame components
---@param resourceTexture string # Path to the resource bar texture
---@param borderTexture string # Path to the border texture
---@param backgroundTexture string # Path to the background texture
function TRB.Classes.BarNode:SetTextures(resourceTexture, borderTexture, backgroundTexture)
	self.resourceTexture = resourceTexture
	-- Store border texture for later use in SetDimensions when toggling border
	self.borderTexture = borderTexture
	-- Store background texture so the icon's placeholder backdrop can match the bar's
	self.backgroundTexture = backgroundTexture

	-- Set resource bar (StatusBar fill) texture
	self.frame:SetStatusBarTexture(resourceTexture)
	StampValue(self)
	self.fillWrites = self.fillWrites + 1
	self.borderWrites = self.borderWrites + 1
	self.appearanceVersion = self.appearanceVersion + 1
	DropPaint(self)
	-- Lower the fill texture to BORDER,-1 so it draws above the backdrop background
	-- (BACKGROUND,0) but below the backdrop edge/border (BORDER,0).
	local fillTexture = self.frame:GetStatusBarTexture()
	if fillTexture then
		fillTexture:SetDrawLayer("BORDER", -1)
	end

	-- Configure unified backdrop: bgFile for background, edgeFile for border
	local edgeFile = nil
	local edgeSize = 0
	if self.border > 0 then
		edgeFile = borderTexture
		edgeSize = self.border
	end

	self.frame.backdropInfo = {
		bgFile = backgroundTexture,
		edgeFile = edgeFile,
		tile = true,
		tileSize = self.width,
		edgeSize = edgeSize,
		insets = { left = self.border, right = self.border, top = self.border, bottom = self.border }
	}
	self.frame:ApplyBackdrop()

	-- ApplyBackdrop resets border/background colors to white, and SetStatusBarTexture may
	-- reset the fill vertex color. Invalidate color caches so the next SetColor/SetBorderColor/
	-- SetBackgroundColor calls aren't skipped as no-ops.
	TRB.Data.cache.colors.bar[self.resourceKey] = nil
	TRB.Data.cache.colors.border[self.borderKey] = nil
	TRB.Data.cache.colors.backdrop[self.backgroundKey] = nil
	TRB.Data.cache.colors.gradient[self.gradientKey] = nil
	self.gradientActive = false

	-- The icon's backdrop is built from these same textures, and layout may have run before them
	self:ApplyIconBackdrop()

	-- Re-anchor all overlay slots (border insets and fill texture reference may have changed)
	for _, slot in pairs(self.overlaySlots) do
		slot:Reanchor()
	end
end

---Returns the OverlaySlot for the given name, creating it if it doesn't exist.
---@param slotName string # The unique name of the overlay slot (e.g., "casting", "absorb")
---@return TRB.Classes.OverlaySlot
function TRB.Classes.BarNode:GetOrCreateOverlaySlot(slotName)
	if not self.overlaySlots[slotName] then
		self.overlaySlots[slotName] = TRB.Classes.OverlaySlot:New(self, slotName)
	end
	return self.overlaySlots[slotName]
end

---Returns the OverlaySlot for the given name, or nil if it doesn't exist.
---@param slotName string
---@return TRB.Classes.OverlaySlot?
function TRB.Classes.BarNode:GetOverlaySlot(slotName)
	return self.overlaySlots[slotName]
end

---Applies end cap settings to this node's "endCap" overlay slot, creating it on first enable.
---Safe to call every frame: a field-value guard skips the work when nothing changed, so Druid can
---re-apply the current form's cap config per frame (the primary bar switches which form's settings it
---uses on shapeshift, and the cap config must follow) without per-frame churn. The guard compares field
---values, not the table reference, so live options edits (which mutate the entry in place) still apply.
---@param endCapEntry TRB.Classes.Settings.EndCapColorEntry? # The bar's end cap settings entry
---@param defaultBorderColor string? # The bar's configured base border color, for useBorderColorExceptDefault comparisons
function TRB.Classes.BarNode:ApplyEndCap(endCapEntry, defaultBorderColor)
	local enabled = endCapEntry ~= nil and endCapEntry.enabled == true
	local entryColor = endCapEntry and endCapEntry.color
	local entryWidth = endCapEntry and endCapEntry.width
	local entryUseBC = endCapEntry and endCapEntry.useBorderColor == true
	local entryUseBCED = endCapEntry and endCapEntry.useBorderColorExceptDefault == true
	if self._ecEnabled == enabled and self._ecColor == entryColor and self._ecWidth == entryWidth
		and self._ecUseBC == entryUseBC and self._ecUseBCED == entryUseBCED and self._ecDefaultBorder == defaultBorderColor then
		return
	end
	self._ecEnabled = enabled
	self._ecColor = entryColor
	self._ecWidth = entryWidth
	self._ecUseBC = entryUseBC
	self._ecUseBCED = entryUseBCED
	self._ecDefaultBorder = defaultBorderColor
	DropPaint(self)

	if not enabled then
		self.endCapConfig = nil
		local slot = self:GetOverlaySlot("endCap")
		if slot then
			slot:HideEndCap()
		end
		return
	end

	self.endCapConfig = {
		color = entryColor,
		width = entryWidth,
		useBorderColor = entryUseBC,
		useBorderColorExceptDefault = entryUseBCED,
		defaultBorderColor = defaultBorderColor
	}

	local slot = self:GetOrCreateOverlaySlot("endCap")
	slot:CreateEndCap()
	slot:SetEndCapWidth(entryWidth or 2)
	slot:SetEndCapColor(entryColor)
	slot:ShowEndCap()
end

---Applies an indicator-owned color to this node's end cap for the current frame. Color Indicator targets
---on the end cap take priority over the useBorderColor follow (and the cap's own color). Pass both nil when
---no indicator targets the cap this frame: the cap reverts to its own color, or with useBorderColor on, to the
---border's current one, since a border repainted while the indicator held the cap skipped the follow.
---@param flatColor string? # Flat indicator color (ARGB hex), or nil
---@param gradientResult any? # Evaluated gradient ColorCurve result, or nil
function TRB.Classes.BarNode:ApplyEndCapIndicator(flatColor, gradientResult)
	local config = self.endCapConfig
	if config == nil then
		return
	end
	local slot = self.overlaySlots.endCap
	if slot == nil then
		return
	end

	if gradientResult ~= nil then
		DropPaint(self)
		slot:SetEndCapColorResult(gradientResult)
		self.endCapIndicatorActive = true
	elseif flatColor ~= nil then
		DropPaint(self)
		slot:SetEndCapColor(flatColor)
		self.endCapIndicatorActive = true
	elseif self.endCapIndicatorActive then
		DropPaint(self)
		self.endCapIndicatorActive = false
		if not config.useBorderColor then
			slot:SetEndCapColor(config.color)
		else
			-- A curve-driven border leaves no plain color cached, and its own setter colors the cap.
			local cached = TRB.Data.cache.colors.border[self.borderKey]
			if cached ~= nil and cached.source ~= nil then
				FollowBorderOnEndCap(self, config, cached.source)
			end
		end
	end
end

---Sets the frame level for the node
---@param level integer
function TRB.Classes.BarNode:SetFrameLevel(level)
	self.frame:SetFrameLevel(level)
end

---Returns the frame that tick and stage lines draw on, creating it on first use.
---@return Frame
function TRB.Classes.BarNode:GetMarkerFrame()
	if self.markerFrame == nil then
		local marker = CreateFrame("Frame", nil, self.frame)
		marker:SetAllPoints(self.frame)
		-- Above the end cap at +8; the shield and icon stack at +10/+11 over it.
		marker:SetFrameLevel(self.frame:GetFrameLevel() + 9)
		self.markerFrame = marker
	end
	return self.markerFrame
end

---Sets the frame strata for the node
---@param strata string
function TRB.Classes.BarNode:SetFrameStrata(strata)
	self.frame:SetFrameStrata(strata)
end

---Sets the node's alpha transparency
---@param alpha number
function TRB.Classes.BarNode:SetAlpha(alpha)
	self.frame:SetAlpha(alpha)
end

---Shows the node. Alpha is managed by the parent BarGroup's visibility/fade system.
function TRB.Classes.BarNode:Show()
	self.frame:Show()
	if not self.isVisible then
		self.isVisible = true
		TRB.Classes.BarGroup.visibilityVersion = TRB.Classes.BarGroup.visibilityVersion + 1
	end
end

---Hides the node
function TRB.Classes.BarNode:Hide()
	self.frame:Hide()
	if self.isVisible then
		self.isVisible = false
		TRB.Classes.BarGroup.visibilityVersion = TRB.Classes.BarGroup.visibilityVersion + 1
	end
	if self.group ~= nil then
		self.group.hideVersion = self.group.hideVersion + 1
	end
end

---Destroys the node by hiding all frames and clearing references
---Call this before discarding the node to ensure frames are cleaned up
function TRB.Classes.BarNode:Destroy()
	self:Hide()
	self:ClearThresholds()
	-- Before the frame is orphaned: the engine's container is parented to it.
	TRB.Functions.AuraEngine:Detach(self)
	-- And the glow frame, which would otherwise never make it back to the library's pool.
	TRB.Functions.Glow:ReleaseNode(self)
	if self.icon ~= nil then
		-- Release a tooltip this icon still owns; the frame is about to be orphaned and can never hide it.
		if GameTooltip:IsOwned(self.icon) then
			GameTooltip:Hide()
		end
		self.icon.tooltipProvider = nil
		self.icon.tooltipSetter = nil
		self.icon:Hide()
		self.icon:SetParent(nil)
		self.icon:ClearAllPoints()
		self.icon = nil
		self.iconTexture = nil
	end
	-- Clear the global name reference so CreateFrame won't return this stale frame
	local frameName = self.frame:GetName()
	if frameName and _G[frameName] == self.frame then
		_G[frameName] = nil
	end
	self.frame:SetParent(nil)
	self.frame:ClearAllPoints()
end

---Returns the frame (resource, container, and border are all the same frame now)
---@return TRB.Classes.BarNode.Frame
function TRB.Classes.BarNode:GetFrame()
	return self.frame
end

---Returns the side ability icon frame, or nil if this node has no icon (icon feature disabled).
---@return TRB.Classes.BarNode.Icon?
function TRB.Classes.BarNode:GetIconFrame()
	return self.icon
end

---Creates the side ability icon frame on first use. Parented to the node's parent (the group container)
---rather than the node, since the icon sits in the strip the node was inset out of.
---@return TRB.Classes.BarNode.Icon
function TRB.Classes.BarNode:EnsureIcon()
	if self.icon == nil then
		local icon = CreateFrame("Frame", nil, self.frame:GetParent(), "BackdropTemplate") --[[@as TRB.Classes.BarNode.Icon]]
		icon.texture = icon:CreateTexture(nil, "ARTWORK")
		icon.texture:SetAllPoints(icon)
		icon:Hide()
		self.icon = icon
		self._iconBorderR = nil
		self._iconBackgroundR = nil
		DropPaint(self)
	end
	return self.icon
end

---Creates the uninterruptible shield frame on first use. Its own frame (parented to the group container,
---like the icon) rather than a texture on the bar, so ApplyShieldLayout can set its frame level per-mode --
---above the bar's tick lines to draw over the bar, below the bar to peek out behind. Survives with the icon
---disabled. Starts hidden; the
---render path drives its alpha per cast (plain bool on the player bar, secret-safe curve on target/focus).
---@return TRB.Classes.BarNode.Shield
function TRB.Classes.BarNode:EnsureShield()
	if self.shield == nil then
		local shield = CreateFrame("Frame", nil, self.frame:GetParent()) --[[@as TRB.Classes.BarNode.Shield]]
		shield.texture = shield:CreateTexture(nil, "ARTWORK")
		shield.texture:SetAllPoints(shield)
		-- useAtlasSize=false so the shield stretches to the size ApplyShieldLayout sets rather than snapping
		-- to the atlas's native pixel dimensions.
		shield.texture:SetAtlas("UI-CastingBar-Shield", false)
		shield:Hide()
		self.shield = shield
	end
	return self.shield
end

---Positions, sizes, and borders the side ability icon against this node's edge. The icon is square with
---side `size` (see `length`) and hangs off the node's opposite edge by `spacing`, so it works identically whether the
---node was inset (left/right) or the container grew (top/bottom). The border matches the bar's own, and
---`zoom` crops the art inward to cut the stock spell border baked into the icon texture.
---@param side trbBarIconSide
---@param size number # Side length in pixels
---@param spacing number # Gap between icon and bar
---@param border number # Configured border thickness, matching the bar's border (0 = none)
---@param zoom number? # Percent cropped from each edge of the art (0 = untouched)
---@param length number? # Of the side along the bar's edge, where its slot isn't whole pixels long
function TRB.Classes.BarNode:ApplyIconLayout(side, size, spacing, border, zoom, length)
	local icon = self:EnsureIcon()
	length = length or size
	border = TRB.Functions.Bar:GetDrawnBorder(border, size, size)

	-- Anchor the icon's inner edge to the node's matching outer edge, offset by the gap
	local point, relativePoint, xOffset, yOffset
	if side == "right" then
		point, relativePoint, xOffset, yOffset = "LEFT", "RIGHT", spacing, 0
	elseif side == "top" then
		point, relativePoint, xOffset, yOffset = "BOTTOM", "TOP", 0, spacing
	elseif side == "bottom" then
		point, relativePoint, xOffset, yOffset = "TOP", "BOTTOM", 0, -spacing
	else
		point, relativePoint, xOffset, yOffset = "RIGHT", "LEFT", -spacing, 0
	end

	icon:ClearAllPoints()
	icon:SetPoint(point, self.frame, relativePoint, xOffset, yOffset)
	if side == "top" or side == "bottom" then
		icon:SetSize(length, size)
	else
		icon:SetSize(size, length)
	end
	icon:SetFrameStrata(self.frame:GetFrameStrata())
	icon:SetFrameLevel(self.frame:GetFrameLevel() + 1)

	-- Backdrop must come after ClearAllPoints/SetSize: those invalidate BackdropTemplate rendering
	self._iconBorder = border
	self:ApplyIconBackdrop()

	-- Inset the texture so it never draws under the border
	icon.texture:ClearAllPoints()
	icon.texture:SetPoint("TOPLEFT", icon, "TOPLEFT", border, -border)
	icon.texture:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -border, border)

	-- Crop the art inward so the stock border baked into the spell icon falls outside the visible area
	local crop = math.min(math.max((zoom or 0) / 100, 0), 0.45)
	icon.texture:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
end

---Sizes, anchors, and layers the uninterruptible shield against either the ability icon or the bar itself
---(`target`). The shield is square with a side of `sizePercent`% of the target's reference length -- the
---icon width when targeting the icon, the bar height when targeting the bar -- so >100% overhangs. Its
---center sits at `anchor`'s 9-point on the target. `mode` picks the shield frame's level relative to the
---bar: "over" puts it above the bar and its tick lines but under the icon, "behind" below (peeks out
---around). Draw layers can't order across separate frames, so the frame level stacks it. Visibility/alpha is driven
---separately per cast by the shield setters. Cast-bar only. Hides the shield when the icon target is chosen
---but no icon frame exists.
---@param mode trbCastBarIconShieldMode
---@param target string # "icon" or "bar" -- which frame the shield anchors to and sizes against
---@param sizePercent number # Square side as a percent of the target's reference length
---@param anchor string # 9-point anchor constant the shield centers on
function TRB.Classes.BarNode:ApplyShieldLayout(mode, target, sizePercent, anchor)
	if mode == "hide" then
		if self.shield ~= nil then
			self.shield:Hide()
		end
		return
	end
	-- Icon target with no icon frame: nothing to anchor to, so keep the shield hidden.
	local anchorFrame = (target == "bar") and self.frame or self.icon
	if anchorFrame == nil then
		if self.shield ~= nil then
			self.shield:Hide()
		end
		return
	end
	local shield = self:EnsureShield()
	-- Reference length: icon is square (width), bar's square shield keys off its height.
	local reference = (target == "bar") and (self.frame:GetHeight() or 0) or (anchorFrame:GetWidth() or 0)
	local side = reference * (math.max(sizePercent or 100, 1) / 100)
	shield:SetSize(side, side)
	-- Center the shield on the target's `anchor` point: CENTER->CENTER, TOPLEFT->TOPLEFT, etc. The atlas art
	-- sits slightly high within its own bounds, so nudge it down by a fixed fraction of its height (scales
	-- with size%) to visually center the target inside the shield.
	anchor = anchor or "CENTER"
	local yNudge = -side * 0.09
	shield:ClearAllPoints()
	shield:SetPoint("CENTER", anchorFrame, anchor, 0, yNudge)
	-- Stored so the setters can re-level on every show; the bar can be re-leveled after this layout.
	shield:SetFrameStrata(self.frame:GetFrameStrata())
	shield.mode = mode
	self:_ReassertShieldLevel()
end

---Re-levels the shield from the bar's current level: "over" sits above the marker frame (+9) with the icon
---lifted above it, "behind" drops below the bar.
---@private
function TRB.Classes.BarNode:_ReassertShieldLevel()
	local shield = self.shield
	if shield == nil or shield.mode == nil then
		return
	end
	shield:SetFrameStrata(self.frame:GetFrameStrata())
	local barLevel = self.frame:GetFrameLevel()
	if shield.mode == "over" then
		shield:SetFrameLevel(barLevel + 10)
		if self.icon ~= nil then
			-- ApplyIconLayout resets the icon to +1 each layout pass, so "behind" needs no reset.
			self.icon:SetFrameLevel(barLevel + 11)
		end
	else
		shield:SetFrameLevel(math.max(barLevel - 1, 0))
	end
end

---Shows or hides the uninterruptible shield, tinting it to the given RGB and alpha. Used by the player cast
---bar, whose notInterruptible is a plain boolean. The caller resolves the color source to r,g,b (nil = the
---untinted default, i.e. white) and the final alpha (opacity slider, times the custom color's alpha).
---@param visible boolean
---@param r number? # Tint red 0-1; nil for untinted (white)
---@param g number? # Tint green 0-1
---@param b number? # Tint blue 0-1
---@param alpha number? # Final alpha 0-1; defaults to 1
function TRB.Classes.BarNode:SetShieldVisible(visible, r, g, b, alpha)
	if self.shield == nil then
		return
	end
	if visible then
		self.shield.texture:SetVertexColor(r or 1, g or 1, b or 1, 1)
		self.shield:SetAlpha(math.min(math.max(alpha or 1, 0), 1))
		self:_ReassertShieldLevel()
		self.shield:Show()
	else
		self.shield:Hide()
	end
end

---Drives the uninterruptible shield's alpha from a secret-boolean curve result. Used by the target/focus
---cast bar, whose notInterruptible is a SECRET value that can't be branched on: the caller evaluates a
---curve (uninterruptible -> visible color, interruptible -> transparent) and passes the result here, which
---feeds straight into SetVertexColor so no secret is ever compared. The shield stays Show()n; the curve's
---alpha alone hides it when interruptible.
---@param colorResult LuaCurveEvaluatedResult?
function TRB.Classes.BarNode:SetShieldCurve(colorResult)
	if self.shield == nil then
		return
	end
	if colorResult == nil or type(colorResult.GetRGBA) ~= "function" then
		self.shield:Hide()
		return
	end
	-- SetVertexColor is a texture method (the shield is now a frame wrapping a texture); the curve's alpha
	-- carries the show/hide, so the frame stays Show()n and the texture's alpha does the work.
	self.shield.texture:SetVertexColor(colorResult:GetRGBA())
	self:_ReassertShieldLevel()
	self.shield:Show()
end

---Rebuilds the side ability icon's backdrop from the bar's own border size and background texture, so an
---empty icon fills its reserved strip instead of leaving a hole. Re-applied from SetTextures.
function TRB.Classes.BarNode:ApplyIconBackdrop()
	local icon = self.icon
	if icon == nil then
		return
	end
	local border = self._iconBorder or 0
	---@type backdropInfo
	local backdrop = {
		bgFile = self.backgroundTexture,
		tile = true,
		-- Tile at the icon's own side length, as the bar tiles at its width, so a patterned background
		-- lands at the same scale on both.
		tileSize = math.max(icon:GetWidth() or 0, 1),
		insets = { left = 0, right = 0, top = 0, bottom = 0 }
	}
	if border > 0 then
		backdrop.edgeFile = "Interface\\Buttons\\WHITE8X8"
		backdrop.edgeSize = border
	end
	icon:SetBackdrop(backdrop)
	self.borderWrites = self.borderWrites + 1
	DropPaint(self)
	self._iconBorderR = nil
	self._iconBackgroundR = nil
	-- SetBackdrop resets both colors to white; restore whatever the bar is currently at so the icon keeps
	-- tracking it (including uninterruptible / indicator recolors)
	self:ApplyIconBorderColor()
	self:ApplyIconBackgroundColor()
end

---Applies the node's current border color to the side ability icon, so the icon border always tracks the
---bar's. Falls back to the bar's cached border color; leaves the icon alone when nothing is cached yet.
function TRB.Classes.BarNode:ApplyIconBorderColor()
	if self.icon == nil then
		return
	end
	local cached = TRB.Data.cache.colors.border[self.borderKey]
	if cached then
		self:_SetIconBorderColor(cached.r, cached.g, cached.b, cached.a)
	end
end

---Sets the side ability icon's border color directly from an ARGB string, independent of the node's
---border cache. Used at construction to seed the icon with the bar's base border color so it doesn't
---show the BackdropTemplate default (white) before any render/appearance pass populates the cache.
---@param colorString string? # ARGB hex color string; nil leaves the icon alone
function TRB.Classes.BarNode:SetIconBorderColorString(colorString)
	if self.icon == nil or colorString == nil then
		return
	end
	DropPaint(self)
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(colorString, true)
	self:_SetIconBorderColor(r, g, b, a)
end

---Applies the node's current background color to the side ability icon, so an empty icon matches the bar
---it sits against. Falls back to the bar's cached color; leaves the icon alone when nothing is cached yet.
function TRB.Classes.BarNode:ApplyIconBackgroundColor()
	if self.icon == nil then
		return
	end
	local cached = TRB.Data.cache.colors.backdrop[self.backgroundKey]
	if cached then
		self:_SetIconBackgroundColor(cached.r, cached.g, cached.b, cached.a)
	end
end

---Sets the side ability icon's background color directly from an ARGB string, independent of the node's
---backdrop cache. Seeds the icon at construction, like SetIconBorderColorString.
---@param colorString string? # ARGB hex color string; nil leaves the icon alone
function TRB.Classes.BarNode:SetIconBackgroundColorString(colorString)
	if self.icon == nil or colorString == nil then
		return
	end
	DropPaint(self)
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(colorString, true)
	self:_SetIconBackgroundColor(r, g, b, a)
end

---Sets the side ability icon's texture. Passing nil hides the icon.
---@param texture string|integer? # Texture path or fileID
function TRB.Classes.BarNode:SetIconTexture(texture)
	if texture == nil then
		self.iconTexture = nil
		self:SetIconVisible(false)
		return
	end
	local icon = self:EnsureIcon()
	if self.iconTexture ~= texture then
		icon.texture:SetTexture(texture)
		self.iconTexture = texture
	end
end

---Sets the side ability icon's texture WITHOUT the memoized comparison SetIconTexture does, so a SECRET
---texture id (which cannot be compared with ~=) still applies. Used for the cast texture that survives a
---secret spell id. Passing nil hides the icon.
---@param texture any # Texture path/fileID (may be secret); nil hides the icon
function TRB.Classes.BarNode:SetIconTextureRaw(texture)
	if texture == nil then
		self.iconTexture = nil
		self:SetIconVisible(false)
		return
	end
	local icon = self:EnsureIcon()
	icon.texture:SetTexture(texture)
	-- Leave iconTexture unset: a secret can't be stored for comparison, and the next plain SetIconTexture
	-- must not short-circuit against a stale value.
	self.iconTexture = nil
end

---Shows the side ability icon as an empty placeholder: art cleared, backdrop (border + bar background) still
---drawn, so an idle bar fills the reserved strip. No-op until a layout has reserved that strip.
function TRB.Classes.BarNode:ShowIconPlaceholder()
	local icon = self.icon
	if icon == nil then
		return
	end
	icon.texture:SetTexture(nil)
	self.iconTexture = nil
	icon:Show()
end

---Shows or hides the side ability icon without discarding its layout or texture.
---@param visible boolean
function TRB.Classes.BarNode:SetIconVisible(visible)
	if self.icon == nil then
		return
	end
	if visible then
		self.icon:Show()
	else
		self.icon:Hide()
	end
end

-- Seconds between hover-tooltip re-evaluations, so a cast ending (or swapping spells) under a stationary
-- cursor updates the tooltip without rebuilding it every frame.
local ICON_TOOLTIP_REFRESH_INTERVAL = 0.1

---Rebuilds, keeps, or hides the icon's tooltip against what its provider currently reports.
---@param icon TRB.Classes.BarNode.Icon
local function RefreshIconTooltip(icon)
	local provider = icon.tooltipProvider
	local value, token
	if provider ~= nil then
		value, token = provider()
	end
	if value == nil then
		if GameTooltip:IsOwned(icon) then
			GameTooltip:Hide()
		end
		icon.tooltipToken = nil
		return
	end
	-- No token means the value is secret or changes as it shows; rebuild every refresh rather than go stale.
	if token ~= nil and token == icon.tooltipToken and GameTooltip:IsOwned(icon) then
		return
	end
	GameTooltip:SetOwner(icon, "ANCHOR_RIGHT")
	if icon.tooltipSetter ~= nil then
		icon.tooltipSetter(GameTooltip, value)
	else
		-- The id may be secret. SetSpellByID is a terminal display sink, so it renders one all the same.
		GameTooltip:SetSpellByID(value)
	end
	icon.tooltipToken = token
end

---Clears any tooltip the icon currently owns.
---@param icon TRB.Classes.BarNode.Icon
local function HideIconTooltip(icon)
	if GameTooltip:IsOwned(icon) then
		GameTooltip:Hide()
	end
	icon.tooltipToken = nil
end

---Throttled hover poll, installed only while the cursor is on the icon.
---@param icon TRB.Classes.BarNode.Icon
---@param elapsed number
local function IconTooltipOnUpdate(icon, elapsed)
	icon.tooltipElapsed = (icon.tooltipElapsed or 0) + elapsed
	if icon.tooltipElapsed < ICON_TOOLTIP_REFRESH_INTERVAL then
		return
	end
	icon.tooltipElapsed = 0
	RefreshIconTooltip(icon)
end

---Wires the hover tooltip on the side ability icon, or removes it when `provider` is nil. The icon takes
---mouse motion but not clicks, so clicks still pass through to whatever sits beneath the bar.
---@param provider fun():any, integer?|nil # Returns the value to show and a plain token; nil disables the tooltip
---@param setTooltip (fun(tooltip: GameTooltip, value: any))? # Fills the tooltip from the value; the spell by id when nil
function TRB.Classes.BarNode:SetIconTooltipProvider(provider, setTooltip)
	local icon = (provider ~= nil) and self:EnsureIcon() or self.icon
	if icon == nil then
		return
	end

	icon.tooltipProvider = provider
	icon.tooltipSetter = setTooltip
	if provider == nil then
		HideIconTooltip(icon)
		icon:SetScript("OnEnter", nil)
		icon:SetScript("OnLeave", nil)
		icon:SetScript("OnUpdate", nil)
		icon:SetMouseMotionEnabled(false)
		return
	end

	icon:SetMouseClickEnabled(false)
	icon:SetMouseMotionEnabled(true)
	icon:SetScript("OnEnter", function(frame)
		frame.tooltipElapsed = 0
		RefreshIconTooltip(frame)
		-- Poll only while hovered: a cast can start, swap spell, or end under a stationary cursor.
		frame:SetScript("OnUpdate", IconTooltipOnUpdate)
	end)
	icon:SetScript("OnLeave", function(frame)
		frame:SetScript("OnUpdate", nil)
		HideIconTooltip(frame)
	end)
end

---Registers a threshold frame with this node, or creates one at the specified index
---@param thresholdFrameOrIndex TRB.Classes.ThresholdFrame|integer # Either a Frame to register, or an index to create a new threshold at
---@return TRB.Classes.ThresholdFrame # The registered or created threshold frame
function TRB.Classes.BarNode:RegisterThreshold(thresholdFrameOrIndex)
	local thresholdFrame
	local index

	if type(thresholdFrameOrIndex) == "number" then
		-- Create a new threshold frame at the specified index
		index = thresholdFrameOrIndex
		if self.thresholds[index] then
			return self.thresholds[index]
		end
		thresholdFrame = CreateFrame("Frame", nil, self.frame)
	else
		-- Use the provided frame
		thresholdFrame = thresholdFrameOrIndex
		index = #self.thresholds + 1
	end

	self.thresholds[index] = thresholdFrame
	-- Keep frame.thresholds in sync for compatibility
	self.frame.thresholds = self.thresholds
	return thresholdFrame
end

---Clears all registered thresholds
function TRB.Classes.BarNode:ClearThresholds()
	for i, threshold in pairs(self.thresholds) do
		if threshold and type(threshold) ~= "number" and threshold.Hide then
			threshold:Hide()
			threshold.trbShown = false
		end
	end
	self.thresholds = {}
	self.frame.thresholds = self.thresholds
end

---Gets all registered thresholds
---@return TRB.Classes.ThresholdFrame[]
function TRB.Classes.BarNode:GetThresholds()
	return self.thresholds
end

--[[
	BarGroup: A container for 1 or more BarNode instances.
	Manages layout, positioning, and bulk operations across all nodes.
	
	For a primary resource bar, this would contain 1 node.
	For combo points/arcane charges, this would contain N nodes (e.g., 4 for Arcane Charges).
]]

---Every bar group by bar key (TRB.Frames.barGroups), plus the root sizes the layout pass stores. An effective one is as drawn.
---@class TRB.Classes.BarGroups
---@field public configuredWidth number? # The primary root's width
---@field public effectiveWidth number?
---@field public rootConfiguredWidths table<string, number>? # Width per root bar key
---@field public rootEffectiveWidths table<string, number>?
---@field public rootConfiguredHeights table<string, number>? # Height per root bar key
---@field public rootEffectiveHeights table<string, number>?
---@field public barDepths table<string, integer>? # Anchor tree depth per bar key, which sets frame levels
---@field [string] TRB.Classes.BarGroup

---@class TRB.Classes.BarGroup
---@field public containerFrame Frame
---@field public isPulsing boolean? # Whether the flash pulse last moved the first node's alpha (primary bar only)
---@field public nodes TRB.Classes.BarNode[]
---@field public nodeCount integer
---@field public maxNodes integer
---@field public name string
---@field public spacing number
---@field public fullWidth boolean
---@field public orientation string
---@field public growthDirection trbFillDirection # Direction nodes grow within the group
---@field public isVisible boolean
---@field public isPrimary boolean
---@field public targetAlpha number # Target alpha from visibility system (0.0–1.0)
---@field public currentAlpha number # Current interpolated alpha (0.0–1.0)
---@field public lastAlphaTime number # GetTime() of last fade interpolation step
---@field public hideVersion integer # Bumped by every write that can hide the group or a node or change its alpha
---@field public healedHideVersion integer? # hideVersion when a self-driven bar last asserted its own display
---@field public layoutVersion integer # Moves each time a layout sizes the container
---@field public layoutXOffset number? # How far from its anchor point the last layout hung it
---@field public layoutYOffset number?
---@field public fadeDuration number # Seconds for fade transition (0 = instant)
---@field public fadeStartAlpha number # Alpha at the moment a fade began (used for normalized progress)
---@field public fadeDelayUntil number # GetTime() timestamp when the fade delay expires (0 = no delay active)
---@field public chargeTracker table? # Fill-edge tracker for a secret count; see EnableChargeTracker
---@field public endCapMode string? # Multi-node end cap policy: "highest" (default; only the highest progressed node), "segments" (the highest per run of endCapSegmentEnds), or "all" (independent nodes, e.g. DK runes)
---@field public endCapSegmentEnds integer[]? # "segments" mode: the last node index of each run, in order
---@field public iconReserved boolean? # Whether a side ability icon currently reserves space, so GetAnchorFrame returns the container
---@field public nodeBounds number[]? # Uneven node ranges: node i spans nodeBounds[i] to nodeBounds[i + 1] and is sized by that span. nil for one step per node
---@field public hold TRB.Classes.BarGroup.Hold # What Bar:HoldGroup last recorded it was drawn from
TRB.Classes.BarGroup = {}
TRB.Classes.BarGroup.__index = TRB.Classes.BarGroup
-- Bumped whenever a group, a node, or a refilling charge's fill shows or hides, so bar text asks what shows only then.
TRB.Classes.BarGroup.visibilityVersion = 0

---Creates a new BarGroup
---@param parent Frame # The parent frame
---@param name string # Base name for the group and its nodes
---@param maxNodes integer # Maximum number of nodes this group can have
---@param isPrimary boolean? # Whether this is the primary (main) bar group
---@return TRB.Classes.BarGroup
function TRB.Classes.BarGroup:New(parent, name, maxNodes, isPrimary)
	local self = {}
	setmetatable(self, TRB.Classes.BarGroup)

	self.name = name or "TwintopResourceBarFrame"
	self.maxNodes = maxNodes or 1
	self.nodeCount = self.maxNodes
	self.nodes = {}
	self.spacing = 0
	self.fullWidth = false
	self.orientation = "HORIZONTAL"
	self.growthDirection = "leftRight"
	self.isVisible = false
	self.isPrimary = isPrimary or false
	self.smooth = nil
	self.targetAlpha = 0
	self.currentAlpha = 0
	self.hideVersion = 0
	self.layoutVersion = 0
	self.lastAlphaTime = GetTime()
	self.fadeDuration = 0
	self.fadeStartAlpha = 0
	self.fadeDelayUntil = 0
	self.hold = { painted = false, valued = false }

	-- Create container frame for the group
	local containerName = self.name
	if not isPrimary then
		containerName = self.name .. "_Group"
	end
	self.containerFrame = CreateFrame("Frame", containerName, parent, "BackdropTemplate")
	self.containerFrame:SetFrameStrata("BACKGROUND")
	self.strata = "BACKGROUND"
	-- Hide the container by default - bars should only be shown explicitly
	self.containerFrame:Hide()

	-- Create all nodes upfront
	for i = 1, self.maxNodes do
		local nodeName = self.name
		if self.maxNodes > 1 then
			-- For multi-node groups, use indexed naming
			nodeName = self.name .. "_Node"
		end
		self.nodes[i] = TRB.Classes.BarNode:New(self.containerFrame, nodeName, self.maxNodes > 1 and i or 0, self.hold)
		self.nodes[i].group = self
	end

	return self
end

---Has the next pass draw every node again, for a pass that draws something Bar:HoldGroup doesn't record.
function TRB.Classes.BarGroup:DropHold()
	self.hold.painted = false
end

---Sets how many nodes should be active/visible
---@param count integer
function TRB.Classes.BarGroup:SetNodeCount(count)
	local nodeCount = math.min(count, self.maxNodes)
	if self.nodeCount ~= nodeCount then
		self.nodeCount = nodeCount
		-- Which node shows the End Cap depends on it.
		self:DropHold()
	end
end

---The value range a "stepped" node spans: its nodeBounds edges, or one step per node without them.
---@param index integer
---@return number min
---@return number max
function TRB.Classes.BarGroup:GetSteppedNodeRange(index)
	local bounds = self.nodeBounds
	if bounds ~= nil and bounds[index + 1] ~= nil then
		return bounds[index], bounds[index + 1]
	end
	return index - 1, index
end

---How many widest-node lengths the shown nodes span: the node count, or less when nodeBounds narrows some.
---@return number units
---@return number? maxSpan # The widest node's span, set only when nodeBounds sizes the nodes
function TRB.Classes.BarGroup:GetExtentUnits()
	local bounds = self.nodeBounds
	local count = self.nodeCount
	if bounds == nil or bounds[count + 1] == nil then
		return count, nil
	end
	local maxSpan = 0
	for i = 1, count do
		maxSpan = math.max(maxSpan, bounds[i + 1] - bounds[i])
	end
	if maxSpan <= 0 then
		return count, nil
	end
	return (bounds[count + 1] - bounds[1]) / maxSpan, maxSpan
end

---Returns how the shown nodes are drawn along the growth axis.
---@param length number? # Of the whole row, as drawn, if they share it
---@param size number # Configured size of the widest node, if they don't
---@param spacing number # Configured size; negative to overlap
---@param cross number # Their size across the growth axis, as drawn
---@param border number? # Configured size
---@return number drawnSpacing
---@return number[] extents # Of each node
---@return number drawnLength # Of the whole row
---@return number? sharedBorder # The border that they overlap by, as drawn, if they share one
function TRB.Classes.BarGroup:GetDrawnNodes(length, size, spacing, cross, border)
	local Bar = TRB.Functions.Bar
	local bounds, count = self.nodeBounds, self.nodeCount
	-- Uneven ranges size each node by its span, so the widest node gets the full per-node extent.
	local extentUnits, maxSpan = self:GetExtentUnits()
	local drawnSpacing, fullExtent, sharedBorder = Bar:GetDrawnSegments(length, size, spacing, count - 1, extentUnits, cross, border)
	local extents, drawnLength = {}, (count - 1) * drawnSpacing
	for i = 1, count do
		local extent = fullExtent
		if maxSpan ~= nil and bounds ~= nil then
			extent = extent * (bounds[i + 1] - bounds[i]) / maxSpan
			if length == nil then
				extent = Bar:RoundToPixels(extent)
			end
		end
		extents[i] = extent
		drawnLength = drawnLength + extent
	end
	return drawnSpacing, extents, length or drawnLength, sharedBorder
end

---Dynamically adjusts the maximum number of nodes in the group.
---Creates new nodes if needed, hides extras if shrinking.
---@param newMaxNodes integer # The new maximum number of nodes
function TRB.Classes.BarGroup:SetMaxNodes(newMaxNodes)
	if newMaxNodes == self.maxNodes then
		return
	end

	if newMaxNodes > self.maxNodes then
		-- Create additional nodes
		for i = self.maxNodes + 1, newMaxNodes do
			local nodeName = self.name
			if newMaxNodes > 1 then
				nodeName = self.name .. "_Node"
			end
			self.nodes[i] = TRB.Classes.BarNode:New(self.containerFrame, nodeName, i, self.hold)
			self.nodes[i].group = self
			-- Propagate smooth setting to newly created nodes
			if self.smooth ~= nil then
				self.nodes[i].smooth = self.smooth
			end
			-- Propagate current strata to newly created nodes
			if self.strata then
				self.nodes[i]:SetFrameStrata(self.strata)
			end
		end
	else
		-- Hide and optionally destroy extra nodes
		for i = newMaxNodes + 1, self.maxNodes do
			if self.nodes[i] then
				self.nodes[i]:Hide()
			end
		end
	end

	self.maxNodes = newMaxNodes
	self:DropHold()
	-- Adjust nodeCount if it exceeds the new max
	if self.nodeCount > self.maxNodes then
		self.nodeCount = self.maxNodes
	end
end

---Sets the smooth animation setting for all nodes in this group
---@param smooth boolean # Whether to use smooth animation
function TRB.Classes.BarGroup:SetSmooth(smooth)
	self.smooth = smooth
	for _, node in ipairs(self.nodes) do
		node.smooth = smooth
	end
end

---Gets a node by index
---@param index integer
---@return TRB.Classes.BarNode?
function TRB.Classes.BarGroup:GetNode(index)
	return self.nodes[index]
end

---Gets the current node count
---@return integer
function TRB.Classes.BarGroup:GetNodeCount()
	return self.nodeCount
end


---Gets the frame that other bars should anchor to.
---For single-node groups (primary, health, etc.), returns the node's frame,
---which represents the full visual extent including borders.
---For multi-node groups (combo points, defensives, etc.), returns the group container,
---which already encompasses all nodes at full visual extent.
---When a side ability icon reserves space, the node no longer spans the full footprint, so the container
---is the correct anchor -- otherwise child bars would align to the shrunken node and sit offset.
---@return Frame
function TRB.Classes.BarGroup:GetAnchorFrame()
	if self.maxNodes == 1 and not self.iconReserved then
		local node = self.nodes[1]
		if node then
			return node:GetFrame()
		end
	end
	return self.containerFrame
end

---Sets the alpha of the group container and all nodes
---@param alpha number
function TRB.Classes.BarGroup:SetAlpha(alpha)
	self.hideVersion = self.hideVersion + 1
	self.containerFrame:SetAlpha(alpha)
	for i = 1, self.maxNodes do
		if self.nodes[i] then
			self.nodes[i]:SetAlpha(alpha)
		end
	end
end

---Gets all nodes
---@return TRB.Classes.BarNode[]
function TRB.Classes.BarGroup:GetNodes()
	return self.nodes
end

---Sets the position of the group container
---@param xPos number
---@param yPos number
---@param relativeTo Frame?
---@param relativePoint string?
function TRB.Classes.BarGroup:SetPosition(xPos, yPos, relativeTo, relativePoint)
	self.containerFrame:ClearAllPoints()
	if relativeTo then
		self.containerFrame:SetPoint(relativePoint or "CENTER", relativeTo, relativePoint or "CENTER", xPos, yPos)
	else
		self.containerFrame:SetPoint("CENTER", UIParent, "CENTER", xPos, yPos)
	end
end

---Sets the layout parameters for multi-node groups
---@param spacing number # Space between nodes
---@param fullWidth boolean # Whether nodes should stretch to fill the width
---@param orientation string? # "HORIZONTAL" or "VERTICAL"
---@param growthDirection trbFillDirection? # Direction nodes grow within the group
function TRB.Classes.BarGroup:SetLayout(spacing, fullWidth, orientation, growthDirection)
	self.spacing = spacing or 0
	self.fullWidth = fullWidth or false
	self.orientation = orientation or "HORIZONTAL"
	self.growthDirection = growthDirection or "leftRight"
end

---Sets dimensions for all nodes in the group
---@param width number
---@param height number
---@param border number?
function TRB.Classes.BarGroup:SetDimensions(width, height, border)
	for i = 1, self.maxNodes do
		if self.nodes[i] then
			self.nodes[i]:SetDimensions(width, height, border)
		end
	end
end

---Sets the same textures for all nodes
---@param barTexture string
---@param borderTexture string
---@param bgTexture string
function TRB.Classes.BarGroup:SetAllNodeTextures(barTexture, borderTexture, bgTexture)
	for i = 1, self.maxNodes do
		if self.nodes[i] then
			self.nodes[i]:SetTextures(barTexture, borderTexture, bgTexture)
		end
	end
end

---Sets the fill direction for all nodes in this group.
---@param fillDirection trbFillDirection? # The fill direction to apply to each node
function TRB.Classes.BarGroup:SetAllNodeFillDirections(fillDirection)
	for i = 1, self.maxNodes do
		if self.nodes[i] then
			self.nodes[i]:SetFillDirection(fillDirection)
		end
	end
	self:ApplyChargeRechargeFillDirection()
end

---Sets frame strata for all nodes
---@param strata string
function TRB.Classes.BarGroup:SetFrameStrata(strata)
	self.strata = strata
	self.containerFrame:SetFrameStrata(strata)
	for i = 1, self.maxNodes do
		if self.nodes[i] then
			self.nodes[i]:SetFrameStrata(strata)
		end
	end
end

---Shows nodes up to the specified count
---@param count integer?
function TRB.Classes.BarGroup:ShowNodes(count)
	count = count or self.nodeCount
	-- Never show past nodeCount: ApplyLayout only positions those nodes, so extras would render stacked at the container origin.
	count = math.min(count, self.nodeCount)

	for i = 1, self.maxNodes do
		if self.nodes[i] then
			if i <= count then
				self.nodes[i]:Show()
			else
				self.nodes[i]:Hide()
			end
		end
	end
end

---Rebuilds the bar group with a specific number of display nodes.
---Handles node count, layout, textures, and visibility in one call.
---@param displayNodes integer # Number of nodes to display
---@param settings table # Settings table containing bar, comboPoints, textures, and colors subtables
function TRB.Classes.BarGroup:RebuildNodes(displayNodes, settings)
	if settings == nil or settings.comboPoints == nil or settings.bar == nil then
		return
	end

	-- Store the display node count so ApplyBarGroupsLayout respects compressed view
	-- when it runs from delayed timers
	self.lastRebuildNodeCount = displayNodes

	-- Set node count and apply layout
	self:SetNodeCount(displayNodes)
	TRB.Functions.Bar:ApplySecondaryBarGroupLayout(settings, TRB.Frames.barGroups, displayNodes)
	self:Show()

	-- Show/hide nodes and set up textures
	local frameLevel = TRB.Functions.Bar:GetBarFrameLevel("secondary")
	for i = 1, displayNodes do
		local node = self:GetNode(i)
		if node then
			-- Clear cached colors for this node before setting textures.
			-- SetTextures() calls ApplyBackdrop() which resets border color to white.
			-- Without clearing the cache, SetBorderColor() may skip the update
			-- if it thinks the cached color matches the desired color.
			local borderCacheKey = node.name .. "_border"
			local backdropCacheKey = node.name .. "_background"
			TRB.Data.cache.colors.border[borderCacheKey] = nil
			TRB.Data.cache.colors.backdrop[backdropCacheKey] = nil

			node:SetTextures(
				settings.textures.comboPointsBar,
				settings.textures.comboPointsBorder,
				settings.textures.comboPointsBackground
			)
			node:SetMinMax(0, 1)
			node:ApplyEndCap(settings.colors.comboPoints.endCap, settings.colors.comboPoints.border.color)
			node:SetBorderColor(settings.colors.comboPoints.border.color)
			node:SetBackgroundColorFromString(settings.colors.comboPoints.background.color)
			node:SetColor(settings.colors.comboPoints.base.color)
			node:SetFrameLevel(frameLevel)
			node:Show()
		end
	end

	-- Hide any extra nodes beyond displayNodes
	for i = displayNodes + 1, self.maxNodes do
		local node = self:GetNode(i)
		if node then
			node:Hide()
		end
	end
end

---Hides all nodes
function TRB.Classes.BarGroup:HideAllNodes()
	for i = 1, self.maxNodes do
		if self.nodes[i] then
			self.nodes[i]:Hide()
		end
	end
end

---Shows the group container. Alpha is managed by the visibility/fade system, not here.
function TRB.Classes.BarGroup:Show()
	self.containerFrame:Show()
	if not self.isVisible then
		self.isVisible = true
		TRB.Classes.BarGroup.visibilityVersion = TRB.Classes.BarGroup.visibilityVersion + 1
	end
end

---Hides the group container (fully hidden, alpha irrelevant)
function TRB.Classes.BarGroup:Hide()
	self.containerFrame:Hide()
	if self.isVisible then
		self.isVisible = false
		TRB.Classes.BarGroup.visibilityVersion = TRB.Classes.BarGroup.visibilityVersion + 1
	end
	self.hideVersion = self.hideVersion + 1
end

---Sets the target alpha and fade duration for the visibility fade system.
---@param target number # Target alpha (0.0–1.0)
---@param duration number # Seconds for the fade transition (0 = instant snap)
---@param delay number? # Seconds to wait before starting the fade (default 0)
function TRB.Classes.BarGroup:SetTargetAlpha(target, duration, delay)
	if self.targetAlpha == target then
		return
	end
	self.targetAlpha = target
	self.fadeDuration = duration or 0
	self.fadeStartAlpha = self.currentAlpha
	local now = GetTime()
	local fadeDelay = delay or 0
	if fadeDelay > 0 then
		self.fadeDelayUntil = now + fadeDelay
	else
		self.fadeDelayUntil = 0
	end
	self.lastAlphaTime = now
end

---Interpolates currentAlpha toward targetAlpha based on elapsed time.
---Respects fadeDelayUntil: while the current time is before that timestamp,
---the fade has not yet started but we report as still fading (in-progress).
---@return number currentAlpha # The current interpolated alpha
---@return boolean fading # true if the fade is still in progress
function TRB.Classes.BarGroup:UpdateFade()
	if self.currentAlpha == self.targetAlpha then
		return self.currentAlpha, false
	end

	local now = GetTime()

	-- Respect fade delay: don't start fading until delay expires
	if self.fadeDelayUntil > 0 and now < self.fadeDelayUntil then
		self.lastAlphaTime = now
		return self.currentAlpha, true -- still "fading" (waiting)
	end
	-- Clear the delay once expired
	if self.fadeDelayUntil > 0 then
		self.fadeDelayUntil = 0
	end

	local duration = self.fadeDuration or 0

	if duration <= 0 then
		-- Instant snap
		self.currentAlpha = self.targetAlpha
		self.lastAlphaTime = now
		return self.currentAlpha, false
	end

	local elapsed = now - self.lastAlphaTime

	if elapsed <= 0 then
		return self.currentAlpha, true
	end

	-- Normalized linear interpolation: progress is elapsed / duration over the
	-- start→target range, so fadeDuration is always the total transition time
	-- regardless of the alpha delta (e.g. 1.0→0.5 takes the same time as 1.0→0.0).
	local progress = math.min(elapsed / duration, 1.0)
	self.currentAlpha = self.fadeStartAlpha + (self.targetAlpha - self.fadeStartAlpha) * progress

	if progress >= 1.0 then
		self.currentAlpha = self.targetAlpha
	end

	return self.currentAlpha, (self.currentAlpha ~= self.targetAlpha)
end

---Destroys the group and all its nodes
---Call this before discarding the group to ensure all frames are cleaned up
function TRB.Classes.BarGroup:Destroy()
	self:Hide()
	self:HideAllNodes()
	for i = 1, self.maxNodes do
		if self.nodes[i] then
			self.nodes[i]:Destroy()
			self.nodes[i] = nil
		end
	end
	-- Clear the global name reference for the container frame
	local containerName = self.containerFrame:GetName()
	if containerName and _G[containerName] == self.containerFrame then
		_G[containerName] = nil
	end
	self.containerFrame:SetParent(nil)
	self.containerFrame:ClearAllPoints()
end

---Gets the container frame
---@return Frame
function TRB.Classes.BarGroup:GetContainerFrame()
	return self.containerFrame
end

---Applies layout to position nodes within the group (for multi-node groups).
---Supports four growth directions: leftRight, rightLeft, topBottom, bottomTop.
---Horizontal growth: nodes are placed side by side; `totalExtent` is width.
---Vertical growth: nodes are stacked; `totalExtent` is height.
---@param totalWidth number? # Total extent available along the growth axis, as drawn (ignored if fullWidth is false)
---@param nodeWidth number # Configured per-node dimension along the growth axis, which the row adds up from without a total
---@param nodeHeight number # Per-node dimension along the cross axis, as drawn
---@param border number
function TRB.Classes.BarGroup:ApplyLayout(totalWidth, nodeWidth, nodeHeight, border)
	if self.nodeCount == 0 then
		return
	end

	local growthDirection = self.growthDirection or "leftRight"
	local isVerticalGrowth = (growthDirection == "topBottom" or growthDirection == "bottomTop")

	-- For vertical growth, swap the axis meanings:
	-- totalWidth becomes totalHeight, nodeWidth becomes per-node height, nodeHeight becomes per-node width
	local totalExtent = totalWidth
	local nodeExtent = nodeWidth
	local nodeCross = nodeHeight
	if isVerticalGrowth then
		-- When growing vertically, the "extent" dimension is height and "cross" is width.
		-- totalWidth parameter is still the available extent along the growth axis.
		totalExtent = totalWidth
		nodeExtent = nodeWidth
		nodeCross = nodeHeight
	end

	-- Set container dimensions
	local nodeSpacing, extents, groupExtent, sharedBorder = self:GetDrawnNodes(self.fullWidth and totalExtent or nil, nodeExtent, self.spacing, nodeCross, border)

	if isVerticalGrowth then
		self.containerFrame:SetWidth(nodeCross)
		self.containerFrame:SetHeight(groupExtent)
		self.layoutHeight = groupExtent
		self.layoutWidth = nodeCross
	else
		self.containerFrame:SetWidth(groupExtent)
		self.containerFrame:SetHeight(nodeCross)
		self.layoutHeight = nodeCross
		self.layoutWidth = groupExtent
	end
	self.layoutVersion = self.layoutVersion + 1

	-- Determine anchor points and chaining based on growth direction
	local firstAnchor, chainFrom, chainTo
	if growthDirection == "leftRight" then
		firstAnchor = "TOPLEFT"
		chainFrom = "LEFT"
		chainTo = "RIGHT"
	elseif growthDirection == "rightLeft" then
		firstAnchor = "TOPRIGHT"
		chainFrom = "RIGHT"
		chainTo = "LEFT"
	elseif growthDirection == "topBottom" then
		firstAnchor = "TOPLEFT"
		chainFrom = "TOP"
		chainTo = "BOTTOM"
	elseif growthDirection == "bottomTop" then
		firstAnchor = "BOTTOMLEFT"
		chainFrom = "BOTTOM"
		chainTo = "TOP"
	else
		-- Default fallback
		firstAnchor = "TOPLEFT"
		chainFrom = "LEFT"
		chainTo = "RIGHT"
	end

	-- Position each node
	for i = 1, self.maxNodes do
		local node = self.nodes[i]
		if node then
			if i <= self.nodeCount then
				if isVerticalGrowth then
					node:SetDimensions(nodeCross, extents[i], border, sharedBorder)
				else
					node:SetDimensions(extents[i], nodeCross, border, sharedBorder)
				end

				node.frame:ClearAllPoints()
				if i == 1 then
					node.frame:SetPoint(firstAnchor, self.containerFrame, firstAnchor, 0, 0)
				else
					local prevNode = self.nodes[i-1]
					if prevNode then
						-- Reversed growth directions (rightLeft, topBottom) anchor node N's trailing edge
						-- to node N-1's leading edge. A positive spacing offset moves TOWARD the previous
						-- node in these cases (creating overlap instead of gap), so negate the spacing.
						local isReversed = (growthDirection == "rightLeft" or growthDirection == "topBottom")
						local effectiveSpacing = isReversed and -nodeSpacing or nodeSpacing
						node.frame:SetPoint(chainFrom, prevNode.frame, chainTo, isVerticalGrowth and 0 or effectiveSpacing, isVerticalGrowth and effectiveSpacing or 0)
					end
				end
				node:Show()
			else
				node:Hide()
			end
		end
	end

	local firstNode = self.nodes[1]
	self:LayoutChargeTracker(extents[1], nodeCross, nodeSpacing, firstNode and firstNode.border or 0)
end

---Creates the charge tracker on demand: an invisible group-spanning StatusBar fed the live count,
---plus a one-node window anchored to its fill edge. The window clips one recharge fill per node, so
---only the refilling node's fill, in that charge's own color, is visible.
---@return table
function TRB.Classes.BarGroup:EnableChargeTracker()
	if self.chargeTracker ~= nil then
		return self.chargeTracker
	end

	local trackerFrame = CreateFrame("StatusBar", self.name .. "_ChargeTracker", self.containerFrame)
	trackerFrame:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
	trackerFrame:SetAlpha(0)
	trackerFrame:Show()
	local trackerTexture = trackerFrame:GetStatusBarTexture()
	trackerTexture:SetSnapToPixelGrid(false)
	trackerTexture:SetTexelSnappingBias(0)

	-- Bar text parents itself to the window, so the clipping lives on a child instead.
	local rechargeFrame = CreateFrame("Frame", self.name .. "_ChargeRecharge", self.containerFrame)
	rechargeFrame:Hide()

	local rechargeClip = CreateFrame("Frame", nil, rechargeFrame)
	rechargeClip:SetAllPoints(rechargeFrame)
	rechargeClip:SetClipsChildren(true)

	self.chargeTracker = {
		frame = trackerFrame,
		texture = trackerTexture,
		recharge = rechargeFrame,
		clip = rechargeClip,
		fills = {},
		endCaps = {},
	}

	return self.chargeTracker
end

---Draws the tracker's end cap at one recharge fill's leading edge. The window clips away every cap but the
---refilling charge's.
---@param barGroup TRB.Classes.BarGroup
---@param index integer
local function ApplyChargeRechargeEndCap(barGroup, index)
	local tracker = barGroup.chargeTracker
	if tracker == nil or tracker.fills[index] == nil then
		return
	end

	local fill = tracker.fills[index]
	local config = tracker.endCap
	local band = tracker.endCaps[index]
	-- Without a fill texture yet, a nil anchor would pin the cap to the fill frame's edge.
	local texture = fill:GetStatusBarTexture()
	if config == nil or texture == nil then
		if band ~= nil then
			band:Hide()
		end
		return
	end
	if band == nil then
		band = fill:CreateTexture(nil, "OVERLAY")
		band:SetTexture("Interface\\Buttons\\WHITE8X8")
		tracker.endCaps[index] = band
	end
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(config.color, true)
	band:SetVertexColor(r, g, b, a)

	-- A half-unit nudge toward the leading edge, closing the sub-pixel seam.
	local edgeNudge = 0.5
	local capWidth = TRB.Functions.Bar:RoundToPixels(config.width)
	local fillDirection = (barGroup.nodes[1] and barGroup.nodes[1].fillDirection) or "leftRight"
	band:ClearAllPoints()
	if fillDirection == "rightLeft" then
		band:SetPoint("TOPLEFT", texture, "TOPLEFT", -edgeNudge, 0)
		band:SetPoint("BOTTOMLEFT", texture, "BOTTOMLEFT", -edgeNudge, 0)
		band:SetWidth(capWidth)
	elseif fillDirection == "bottomTop" then
		band:SetPoint("TOPLEFT", texture, "TOPLEFT", 0, edgeNudge)
		band:SetPoint("TOPRIGHT", texture, "TOPRIGHT", 0, edgeNudge)
		band:SetHeight(capWidth)
	elseif fillDirection == "topBottom" then
		band:SetPoint("BOTTOMLEFT", texture, "BOTTOMLEFT", 0, -edgeNudge)
		band:SetPoint("BOTTOMRIGHT", texture, "BOTTOMRIGHT", 0, -edgeNudge)
		band:SetHeight(capWidth)
	else
		band:SetPoint("TOPRIGHT", texture, "TOPRIGHT", edgeNudge, 0)
		band:SetPoint("BOTTOMRIGHT", texture, "BOTTOMRIGHT", edgeNudge, 0)
		band:SetWidth(capWidth)
	end
	band:Show()
end

---Applies the stored texture and this charge's color to one recharge fill.
---@param barGroup TRB.Classes.BarGroup
---@param index integer
local function ApplyChargeRechargeFillAppearance(barGroup, index)
	local tracker = barGroup.chargeTracker
	if tracker == nil then
		return
	end

	local fill = tracker.fills[index]
	if fill == nil then
		return
	end

	local key = fill.colorKey
	if tracker.texturePath ~= nil and fill.texturePath ~= tracker.texturePath then
		fill.texturePath = tracker.texturePath
		fill:SetStatusBarTexture(tracker.texturePath)
		local texture = fill:GetStatusBarTexture()
		if texture then
			texture:SetSnapToPixelGrid(false)
			texture:SetTexelSnappingBias(0)
		end
		-- A texture swap resets the fill's vertex color, so force the color back on.
		TRB.Data.cache.colors.bar[key] = nil
		-- Rebind the timer after a swap rather than rely on the swap keeping it.
		fill.boundDuration = nil
		ApplyChargeRechargeEndCap(barGroup, index)
	end

	local colorEntry = tracker.colorEntries and tracker.colorEntries[index]
	if colorEntry ~= nil then
		TRB.Functions.Color:ApplyFillColorToStatusBar(fill, key, colorEntry)
	end
end

---Positions the tracker and the recharge bar that rides its fill edge. No-op until enabled.
---@param nodeExtent number # Per-node size along the growth axis
---@param nodeCross number # Per-node size across the growth axis
---@param nodeSpacing number
---@param border number
function TRB.Classes.BarGroup:LayoutChargeTracker(nodeExtent, nodeCross, nodeSpacing, border)
	local tracker = self.chargeTracker
	if tracker == nil or self.nodeCount == 0 then
		return
	end

	local growthDirection = self.growthDirection or "leftRight"
	local isVerticalGrowth = growthDirection == "topBottom" or growthDirection == "bottomTop"
	-- The client rounds a bar's empty part to whole units of its own, so the tracker's scale makes one node pitch a whole number.
	local pitch = math.max(nodeExtent + nodeSpacing, 0.01)
	local pitchUnits = math.ceil(pitch)
	local trackerScale = pitch / pitchUnits
	-- One spacing unit longer than the group, so the fill advances exactly one node pitch per count.
	local trackerExtent = self.nodeCount * pitchUnits
	local innerExtent = math.max(nodeExtent - (border * 2), 1)
	local innerCross = math.max(nodeCross - (border * 2), 1)

	local anchor, edgeFrom, edgeTo, reverseFill, xOffset, yOffset
	if growthDirection == "rightLeft" then
		anchor, edgeFrom, edgeTo, reverseFill = "TOPRIGHT", "RIGHT", "LEFT", true
		xOffset, yOffset = -border, 0
	elseif growthDirection == "topBottom" then
		anchor, edgeFrom, edgeTo, reverseFill = "TOPLEFT", "TOP", "BOTTOM", true
		xOffset, yOffset = 0, -border
	elseif growthDirection == "bottomTop" then
		anchor, edgeFrom, edgeTo, reverseFill = "BOTTOMLEFT", "BOTTOM", "TOP", false
		xOffset, yOffset = 0, border
	else
		anchor, edgeFrom, edgeTo, reverseFill = "TOPLEFT", "LEFT", "RIGHT", false
		xOffset, yOffset = border, 0
	end

	tracker.frame:ClearAllPoints()
	tracker.frame:SetPoint(anchor, self.containerFrame, anchor, 0, 0)
	tracker.frame:SetOrientation(isVerticalGrowth and "VERTICAL" or "HORIZONTAL")
	tracker.frame:SetReverseFill(reverseFill)
	tracker.frame:SetMinMaxValues(0, self.nodeCount)
	tracker.frame:SetScale(trackerScale)

	tracker.recharge:ClearAllPoints()

	if isVerticalGrowth then
		tracker.frame:SetSize(nodeCross / trackerScale, trackerExtent)
		tracker.recharge:SetSize(innerCross, innerExtent)
	else
		tracker.frame:SetSize(trackerExtent, nodeCross / trackerScale)
		tracker.recharge:SetSize(innerExtent, innerCross)
	end

	tracker.recharge:SetPoint(edgeFrom, tracker.texture, edgeTo, xOffset, yOffset)

	for i = 1, self.maxNodes do
		local node = self.nodes[i]
		local fill = tracker.fills[i]
		if node ~= nil and i <= self.nodeCount then
			if fill == nil then
				fill = CreateFrame("StatusBar", self.name .. "_ChargeRecharge" .. i, tracker.clip)
				fill.colorKey = self.name .. "_chargeRecharge" .. i
				tracker.fills[i] = fill
				tracker.frameLevel = nil
				ApplyChargeRechargeFillAppearance(self, i)
			end
			fill:ClearAllPoints()
			if isVerticalGrowth then
				fill:SetSize(innerCross, innerExtent)
			else
				fill:SetSize(innerExtent, innerCross)
			end
			fill:SetPoint(edgeFrom, node.frame, edgeFrom, xOffset, yOffset)
			fill:Show()
		elseif fill ~= nil then
			fill:Hide()
		end
	end

	self:ApplyChargeRechargeFillDirection()
	self:SyncChargeRechargeFrameLevel()
	-- The fill direction may have changed, which moves each cap to another edge.
	for i = 1, #tracker.fills do
		ApplyChargeRechargeEndCap(self, i)
	end
end

---Keeps the recharge bar above the nodes it slides across. Node levels are assigned after the
---layout pass, so this has to be re-checked rather than set once.
function TRB.Classes.BarGroup:SyncChargeRechargeFrameLevel()
	local tracker = self.chargeTracker
	if tracker == nil then
		return
	end

	local baseNode = self.nodes[1]
	local level = (baseNode and baseNode.frame:GetFrameLevel() or self.containerFrame:GetFrameLevel()) + 2
	if tracker.frameLevel ~= level then
		tracker.frameLevel = level
		tracker.recharge:SetFrameLevel(level)
		tracker.clip:SetFrameLevel(level)
		for _, fill in ipairs(tracker.fills) do
			fill:SetFrameLevel(level)
		end
	end
end

---Gets the recharge window, which sits on whichever node is currently refilling. Bar text anchored
---to it rides along, so the node never has to be named.
---@return Frame?
function TRB.Classes.BarGroup:GetChargeRechargeFrame()
	return self.chargeTracker and self.chargeTracker.recharge or nil
end

---Points the recharge bar's own fill along the nodes' fill direction, not the group's growth axis.
function TRB.Classes.BarGroup:ApplyChargeRechargeFillDirection()
	local tracker = self.chargeTracker
	if tracker == nil then
		return
	end

	local Bar = TRB.Functions.Bar
	local fillDirection = (self.nodes[1] and self.nodes[1].fillDirection) or "leftRight"
	local orientation = Bar:GetOrientationFromFillDirection(fillDirection)
	local reverseFill = Bar:GetReverseFillFromFillDirection(fillDirection)
	for _, fill in ipairs(tracker.fills) do
		fill:SetOrientation(orientation)
		fill:SetReverseFill(reverseFill)
	end
end

---Feeds the tracker the live count. The value may be secret; it is only ever handed to the widget.
---@param value number
function TRB.Classes.BarGroup:SetChargeTrackerValue(value)
	local tracker = self.chargeTracker
	if tracker == nil then
		return
	end
	tracker.frame:SetValue(value, Enum.StatusBarInterpolation.Immediate)
end

---Sets the recharge fills' texture and per-charge colors.
---@param texture string?
---@param colorEntries table? # Color entries keyed by charge number. Held by reference, so the caller must not reuse a wiped table.
function TRB.Classes.BarGroup:SetChargeRechargeAppearance(texture, colorEntries)
	local tracker = self.chargeTracker
	if tracker == nil then
		return
	end

	tracker.texturePath = texture or tracker.texturePath
	tracker.colorEntries = colorEntries or tracker.colorEntries

	for i = 1, #tracker.fills do
		ApplyChargeRechargeFillAppearance(self, i)
	end

	self:SyncChargeRechargeFrameLevel()
end

---Sets the end cap that rides the refilling charge's fill edge. A border-following cap takes the border color
---the same way a node's does.
---@param endCapEntry TRB.Classes.Settings.EndCapColorEntry? # nil or disabled hides it
---@param borderColor string? # The bar's current border color
---@param defaultBorderColor string? # The bar's configured border color
function TRB.Classes.BarGroup:SetChargeRechargeEndCap(endCapEntry, borderColor, defaultBorderColor)
	local tracker = self.chargeTracker
	if tracker == nil then
		return
	end

	local color, width = nil, nil
	if endCapEntry ~= nil and endCapEntry.enabled == true then
		color = endCapEntry.color
		if endCapEntry.useBorderColor and borderColor ~= nil
			and not (endCapEntry.useBorderColorExceptDefault and borderColor == defaultBorderColor) then
			color = borderColor
		end
		width = math.max(1, endCapEntry.width or 1)
	end
	local current = tracker.endCap
	if (current == nil and width == nil) or (current ~= nil and current.color == color and current.width == width) then
		return
	end
	tracker.endCap = width ~= nil and { color = color, width = width } or nil
	for i = 1, #tracker.fills do
		ApplyChargeRechargeEndCap(self, i)
	end
end

---Shows the recharge bar running the given duration, or hides it when there is nothing refilling.
---@param durationObject any? # A DurationObject, or nil to hide
function TRB.Classes.BarGroup:SetChargeRechargeDuration(durationObject)
	local tracker = self.chargeTracker
	if tracker == nil then
		return
	end

	local shouldShow = durationObject ~= nil
	if shouldShow then
		-- A bound object keeps animating its fill, so only a new one needs binding.
		for _, fill in ipairs(tracker.fills) do
			if fill.boundDuration ~= durationObject then
				fill:SetTimerDuration(durationObject, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime)
				fill.boundDuration = durationObject
			end
		end
		tracker.recharge:Show()
	else
		tracker.recharge:Hide()
	end

	-- Bar text anchored here is shown by the visibility pass, which only runs while dirty. Nothing
	-- else marks it when this frame appears, so the text would stay hidden until an unrelated event did.
	if tracker.shown ~= shouldShow then
		tracker.shown = shouldShow
		TRB.Classes.BarGroup.visibilityVersion = TRB.Classes.BarGroup.visibilityVersion + 1
		if not shouldShow then
			for _, fill in ipairs(tracker.fills) do
				fill.boundDuration = nil
			end
		end
		TRB.Functions.BarVisibility:MarkDirty()
	end
end

---Enables or disables drag and drop for the group (primary bars only)
---@param enabled boolean
---@param settings table? # Settings table for position saving
function TRB.Classes.BarGroup:SetDragAndDrop(enabled, settings)
	if not self.isPrimary then
		return
	end

	-- Don't enable drag-and-drop if Edit Mode is active and layout is enabled
	if enabled then
		if TRB.Functions.EditMode:IsInEditMode() then
			enabled = false
		elseif TRB.Functions.EditMode:IsLayoutEnabled() then
			-- When Edit Mode is enabled for this layout, disable legacy drag-and-drop
			-- since Edit Mode will handle positioning
			enabled = false
		end
	end

	-- When using the wrapper frame system, make the wrapper movable instead of the container
	-- The wrapper is the parent of all bars, so moving it moves everything
	local wrapperFrame = TRB.Functions.EditMode:GetWrapperFrame()
	local targetFrame = wrapperFrame or self.containerFrame

	targetFrame:SetMovable(enabled)
	targetFrame:EnableMouse(enabled)

	-- Also disable mouse on container if using wrapper (so clicks pass through to wrapper)
	if wrapperFrame then
		self.containerFrame:EnableMouse(false)
	end

	if enabled and settings then
		targetFrame:SetScript("OnMouseDown", function(frame, button)
			if button == "LeftButton" and not frame.isMoving then
				frame:StartMoving()
				frame.isMoving = true
			end
		end)

		targetFrame:SetScript("OnMouseUp", function(frame, button)
			if button == "LeftButton" and frame.isMoving then
				frame:StopMovingOrSizing()
				-- Save position of the wrapper/bar
				TRB.Functions.Bar:GetPosition(settings)
				frame.isMoving = false
			end
		end)

		targetFrame:SetScript("OnHide", function(frame)
			if frame.isMoving then
				frame:StopMovingOrSizing()
				TRB.Functions.Bar:GetPosition(settings)
				frame.isMoving = false
			end
		end)
	else
		targetFrame:SetScript("OnMouseDown", nil)
		targetFrame:SetScript("OnMouseUp", nil)
		targetFrame:SetScript("OnHide", nil)
	end
end

--[[
	BarTypeDefinition: Metadata describing a custom bar type.
	Used by the bar system to configure construction, options UI, and IO.
	Custom bars are stored under settings.bars.<key>, colors under settings.colors.bars.<key>,
	and textures under flat keys like settings.textures.<key>Bar, settings.textures.<key>Border, settings.textures.<key>Background.
]]

---@class TRB.Classes.BarTypeDefinition.ThresholdLevel
---@field public key string # The data key in colorSettings (e.g., "low", "medium", "high", "heavy")
---@field public colorLabel string # Localized string for the color picker label
---@field public sliderLabel string? # Localized string for the threshold slider label (nil for first level which has no slider)
---@field public sliderTooltip string? # Localized string for the threshold slider tooltip

---@class TRB.Classes.BarTypeDefinition.NodeColorEntry
---@field public key string # Unique identifier for this node (e.g., "ignorePain", "shieldBlock")
---@field public displayName string # Localized label shown on the enable checkbox (e.g., "Enable Ignore Pain")
---@field public colorLabel string? # Localized label shown on the color swatch (e.g., "Ignore Pain"). Falls back to displayName if nil.
---@field public tooltip string? # Localized tooltip body text for the enable checkbox. Falls back to displayName if nil.
---@field public hasEnabled boolean? # True if this node can be independently enabled/disabled by the user
---@field public thresholdMax number? # Optional custom-threshold slider max for this sub-target (and runtime value scale, e.g. Shield Block 8.0s). Defaults to the node-run count.
---@field public thresholdMin number? # Optional custom-threshold slider min for this sub-target. Defaults to 0.
---@field public thresholdDecimals integer? # Optional decimal precision for this sub-target's value slider. Defaults to 0.
---@field public thresholdRechargeFunc (fun(): integer?, number?, number?)? # For a charge recharge run: returns the recharging node's index within the run, seconds elapsed, and the recharge length. Custom thresholds then sit on that node in seconds; a nil index (every charge up) means the run's last node.
---@field public cdm TRB.CdmDependency? # Declared Cooldown Manager reliance for this node alone (e.g. Ignore Pain's absorb pool but not its timer). Options-panel badge only.

---@class TRB.Classes.BarTypeDefinition
---@field public key string # Unique key for this bar type (e.g., "stagger", "mana", "defensives")
---@field public displayName string # Localized display name for UI. A class module may rename a shared bar after its own use of it
---@field public globalDisplayName string # The name Global Options and the Source column use, which a class module's rename of displayName does not change
---@field public settingsPath string # Path to settings (always "bars.<key>")
---@field public colorsPath string # Path to colors (always "colors.bars.<key>")
---@field public texturePrefix string # Prefix for texture keys (e.g., "stagger" -> "staggerBar", "staggerBorder", "staggerBackground")
---@field public isMultiNode boolean # True if bar has multiple nodes (like combo points), false for single node
---@field public maxNodes integer # Maximum number of nodes (1 for single-node bars)
---@field public minMaxMode string # "discrete" (0-1), "stepped" (i-1,i per node), "health", "mana", "percentage", or "custom"
---@field public thresholdScaleFromLiveMax boolean? # When true, the custom-threshold value SLIDER uses thresholdMin/Max, but runtime positioning AND over/under compare against the bar's LIVE max, not thresholdMax. It needs a plain live max, which neither a CDM-fed timer bar nor a secret-valued bar has.
---@field public thresholdRuntimeMaxFunc (fun(): number?)? # Returns a plain live max for positioning custom threshold lines, for bars whose frame min/max reads secret. The value SLIDER still uses thresholdMin/Max.
---@field public thresholdActiveAttribute string? # Optional snapshot attribute name that must be truthy for this bar's custom threshold lines to render. nil = always render. Unset by every bar today.
---@field public hasSpacing boolean # True if bar supports spacing option (multi-node only)
---@field public hasThresholds boolean # True if bar supports threshold lines
---@field public powerType integer? # Enum.PowerType shown by a custom bar whose fill is a player power (Rage, Energy); custom thresholds compare through UnitPowerPercent's secret-safe curve. Must be one of the spec's TRB.Data.additionalPowerTokens, whose cached max places the lines.
---@field public colorCurveType string? # nil for simple colors, "step" or "linear" for gradient/threshold colors
---@field public thresholdLevels TRB.Classes.BarTypeDefinition.ThresholdLevel[]? # Required when colorCurveType is "step" or "linear". Ordered array of threshold level definitions.
---@field public colorTypeLabel string? # Localized string for the color type dropdown header
---@field public colorTypeStepLabel string? # Localized string for "step" option
---@field public colorTypeLinearLabel string? # Localized string for "linear" option
---@field public colorTypeNoneLabel string? # Localized string for "none" option
---@field public colorTypeClassColorLabel string? # Localized string for the "classColor" option. When nil, the option isn't offered for this bar type.
---@field public defaultDimensionsFunc function? # Function returning default dimensions (SecondaryBar structure)
---@field public defaultColorsFunc function? # Function returning default colors
---@field public defaultTexturesFunc function? # Function returning default textures
---@field public visibilityKey string # Key in displayBar for visibility setting (e.g., "stagger", "mana")
---@field public nodeColors TRB.Classes.BarTypeDefinition.NodeColorEntry[]? # Per-node color/enable definitions (e.g., Warrior defensives: Ignore Pain + Shield Block)
---@field public hasOrdering boolean # True if node display order can be customized by the user
---@field public definitionNodeOrder string[]? # nodeColors keys in declared order (GetDefinitionNodeOrder)
---@field public definitionNodeKeys table<string, boolean>? # Set of nodeColors keys (GetDefinitionNodeOrder)
---@field public definitionNodeOrderSource TRB.Classes.BarTypeDefinition.NodeColorEntry[]? # nodeColors table the two above were built from
---@field public orderUpTooltip string? # Localized tooltip for the "move up" arrow button
---@field public orderDownTooltip string? # Localized tooltip for the "move down" arrow button
---@field public onChangeCallback function? # Optional callback function to call after color/threshold changes
---@field public getNodeCountForKey (fun(key: string, colorSettings: table): integer)? # Optional callback returning node count per key (for multi-charge nodes like Holy Words). When nil, each enabled key counts as 1 node.
---@field public hasSameColor boolean # True if the "use highest color" checkbox should be shown for this bar's node colors. Defaults to true; set false to hide.
---@field public sameColorNodeKey string? # Key of the nodeColor entry that the sameColor checkbox should be placed next to. Defaults to the last nodeColor entry.
---@field public isAmalgamation boolean # True if this multi-node bar combines distinct ability types (e.g. Holy Words, Warrior Defensives). Custom thresholds expose one sub-target per node type instead of a single bar-wide target. Defaults to false.
---@field public gradientTooltipNote string? # Localized tooltip shown on gradient direction buttons for threshold fill pickers (e.g., stagger bar).
---@field public fillDirection trbFillDirection? # Default fill direction for this bar type
---@field public growthDirection trbFillDirection? # Default growth direction for multi-node bars of this type
---@field public rangeSlots integer? # Number of gated whole-fill recolor slots in `colors.<key>.ranges`. Slot 1 is the base `bar` color at 0; slots 2..N carry a start value, color and enable flag. Set only on bars whose fill recolors by value range.
---@field public usesSecretValue boolean? # True if this bar's live value is a SECRET cast-count (e.g. Bone Shield via GetSpellCastCount, Fire Blast charges via GetSpellCharges). Such bars cannot compare/curve the count in Lua, so custom thresholds on them are forced to the static color mode (and the icon is always full color). Multi-node secret bars also get no end cap (which node is highest is unknowable); single-node ones keep it.
---@field public hasCustomThresholds boolean? # False to drop this bar from the custom threshold system entirely. For bars whose max is secret (e.g. Ebon Might), a line cannot be positioned at all. Defaults to true.
---@field public endCapMode string? # Multi-node end cap policy: "highest" (default), "segments" (one cap per run; the bar sets the runs), or "all" (independent nodes, e.g. Warrior defensives)
---@field public cdm TRB.CdmDependency? # Declared Cooldown Manager reliance for the whole bar. Options-panel badge only; nothing branches on it at runtime.
---@field public isSelfDriven boolean? # True when the bar shows/hides itself from live state (cast bars, GCD, mirror timers) rather than through ProcessBars. Such bars stay in the anchor tree as scaffolds and are never torn down by InvalidateAppliedState.
---@field public timerDrivenFill boolean? # True when the fill is bound to a DurationObject rather than written with SetValue, which leaves the Smooth setting nothing to act on.
---@field public environmentShowConditions boolean? # Self-driven timer bar whose Show Bar When list also offers the standard environment conditions (combat, mounts, group, location, PvP)
---@field public maxThresholdPercent number? # Max percentage for threshold sliders; nil means 100
---@field public thresholdMax number? # Custom-threshold value slider overrides; amalgamation bars set these per node instead
---@field public thresholdMin number?
---@field public thresholdDecimals integer?
---@field public isCastbar boolean # Player, target, or focus cast bar, whose name already ends in "Cast Bar"
---@field public classScoped boolean # Other Bar offered only to classes whose spec descriptors claim it
---@field public globalScope boolean # A class-scoped Other Bar that still has Global Options for its specs to follow
---@field public liveNodeCountFunc (fun(): integer?)? # Self-driven multi-node bar whose node count follows live game data; nil from it keeps maxNodes
---@field public onLayout (fun(group: TRB.Classes.BarGroup, groupSettings: table, colors: table?))? # Runs after each layout pass of the bar, for a bar that positions its own nodes
---@field public nodeBoundsFunc (fun(groupSettings: table): number[]?)? # A "stepped" bar whose nodes can span uneven ranges: the value at each node edge, so it sets the node count, ranges, and sizes. nil from it keeps one step per node
---@field public sizeTitlesFunc (fun(barSettings: table): string?, string?)? # Width and height slider titles for the bar's current settings, when a setting changes what they size; nil keeps the default title
---@field public isUserBar boolean # A bar the user added on a specialization's Custom Bars tab
---@field public ownerClassId integer? # The class of the specialization a custom bar belongs to
---@field public ownerSpecId integer? # The specialization a custom bar belongs to
---@field public fillsRecharge boolean? # A custom charges bar whose recharging charge fills, through the group's charge tracker
TRB.Classes.BarTypeDefinition = {}
TRB.Classes.BarTypeDefinition.__index = TRB.Classes.BarTypeDefinition

---Creates a new BarTypeDefinition
---@param config table # Configuration table with bar type properties
---@return TRB.Classes.BarTypeDefinition
function TRB.Classes.BarTypeDefinition:New(config)
	local self = {}
	setmetatable(self, TRB.Classes.BarTypeDefinition)

	self.key = config.key
	self.displayName = config.displayName or config.key
	self.globalDisplayName = config.globalDisplayName or self.displayName
	self.settingsPath = "bars." .. config.key
	self.colorsPath = "colors.bars." .. config.key
	self.texturePrefix = config.key -- Flat texture keys: staggerBar, staggerBorder, staggerBackground
	self.isMultiNode = config.isMultiNode or false
	self.maxNodes = config.maxNodes or 1
	self.minMaxMode = config.minMaxMode or "discrete"
	self.hasSpacing = config.hasSpacing or config.isMultiNode or false
	self.hasThresholds = config.hasThresholds or false
	self.powerType = config.powerType
	self.colorCurveType = config.colorCurveType -- nil, "step", or "linear"

	-- Threshold color options (required when colorCurveType is "step" or "linear")
	self.thresholdLevels = config.thresholdLevels
	self.maxThresholdPercent = config.maxThresholdPercent -- Max percentage for threshold sliders (default 100 if nil)
	-- Custom-threshold value slider overrides (e.g. Shield Block 0.0-8.0s). Amalgamation bars
	-- usually declare these per-node on nodeColors entries instead.
	self.thresholdMax = config.thresholdMax
	self.thresholdMin = config.thresholdMin
	self.thresholdDecimals = config.thresholdDecimals
	self.thresholdScaleFromLiveMax = config.thresholdScaleFromLiveMax
	self.thresholdRuntimeMaxFunc = config.thresholdRuntimeMaxFunc
	self.thresholdActiveAttribute = config.thresholdActiveAttribute
	self.gradientTooltipNote = config.gradientTooltipNote
	self.colorTypeLabel = config.colorTypeLabel
	self.colorTypeStepLabel = config.colorTypeStepLabel
	self.colorTypeLinearLabel = config.colorTypeLinearLabel
	self.colorTypeNoneLabel = config.colorTypeNoneLabel
	self.colorTypeClassColorLabel = config.colorTypeClassColorLabel
	self.onChangeCallback = config.onChangeCallback

	-- Validate: thresholdLevels is required when colorCurveType is "step" or "linear"
	if (self.colorCurveType == "step" or self.colorCurveType == "linear") then
		assert(self.thresholdLevels and #self.thresholdLevels > 0,
			string.format("BarTypeDefinition '%s': thresholdLevels is required when colorCurveType is '%s'",
				self.key, self.colorCurveType))
	end

	self.defaultDimensionsFunc = config.defaultDimensionsFunc
	self.defaultColorsFunc = config.defaultColorsFunc
	self.defaultTexturesFunc = config.defaultTexturesFunc
	self.visibilityKey = config.visibilityKey or config.key
	self.nodeColors = config.nodeColors -- Array of {key, displayName, hasEnabled} for per-node colors
	self.hasOrdering = config.hasOrdering or false -- Whether node display order can be customized
	self.orderUpTooltip = config.orderUpTooltip -- Localized tooltip for the "move up" arrow button
	self.orderDownTooltip = config.orderDownTooltip -- Localized tooltip for the "move down" arrow button
	self.getNodeCountForKey = config.getNodeCountForKey -- Optional callback: (key, colorSettings) -> integer node count
	self.hasSameColor = config.hasSameColor ~= false -- Defaults to true; set false to hide "use highest" checkbox
	self.sameColorNodeKey = config.sameColorNodeKey -- Key of node that sameColor checkbox sits next to (defaults to last)
	self.isAmalgamation = config.isAmalgamation or false -- Multi-type bar (Holy Words, Defensives); custom thresholds expose per-type sub-targets
	self.fillDirection = config.fillDirection -- Default fill direction override for this bar type
	self.growthDirection = config.growthDirection -- Default growth direction override for multi-node bars
	self.rangeSlots = config.rangeSlots -- Gated whole-fill recolor slots; nil on bars with a single fill color
	self.usesSecretValue = config.usesSecretValue or false -- Secret cast-count bar (e.g. Bone Shield, Fire Blast charges); forces custom thresholds to static color mode
	self.hasCustomThresholds = config.hasCustomThresholds ~= false -- Opt out only; a secret max makes a line unpositionable
	self.cdm = config.cdm -- Declared Cooldown Manager reliance for the whole bar; options-panel badge only, nothing branches on it
	self.isCastbar = config.isCastbar or false -- Player/Target/Focus cast bar; display name already ends in "Cast Bar" so labels drop the redundant trailing "Bar"
	self.isSelfDriven = config.isSelfDriven or false -- Renders itself from live state instead of via ProcessBars
	self.timerDrivenFill = config.timerDrivenFill or false -- Fill comes from a DurationObject, so the Smooth setting has nothing to act on
	self.endCapMode = config.endCapMode -- "all" for independent-node bars; nil/"highest" shows the cap only on the highest progressed node
	self.classScoped = config.classScoped or false -- Other Bar offered only to classes whose spec descriptors claim it (otherBars)
	self.globalScope = config.globalScope or false
	self.environmentShowConditions = config.environmentShowConditions or false
	self.liveNodeCountFunc = config.liveNodeCountFunc
	self.onLayout = config.onLayout
	self.nodeBoundsFunc = config.nodeBoundsFunc
	self.sizeTitlesFunc = config.sizeTitlesFunc
	self.isUserBar = config.isUserBar or false
	self.ownerClassId = config.ownerClassId
	self.ownerSpecId = config.ownerSpecId

	return self
end

---Gets the settings table for this bar type from a spec's settings
---@param specSettings table # The spec's settings table
---@return table? # The bar settings, or nil if not found
function TRB.Classes.BarTypeDefinition:GetSettings(specSettings)
	if specSettings and specSettings.bars then
		return specSettings.bars[self.key]
	end
	return nil
end

---Gets the colors table for this bar type from a spec's settings
---@param specSettings table # The spec's settings table
---@return table? # The bar colors, or nil if not found
function TRB.Classes.BarTypeDefinition:GetColors(specSettings)
	if specSettings and specSettings.colors and specSettings.colors.bars then
		return specSettings.colors.bars[self.key]
	end
	return nil
end

---Gets the textures for this bar type from a spec's settings using flat keys
---@param specSettings table # The spec's settings table
---@return table? # The bar textures as {bar, barName, border, borderName, background, backgroundName}, or nil if not found
function TRB.Classes.BarTypeDefinition:GetTextures(specSettings)
	if specSettings and specSettings.textures then
		local barKey = self.key .. "Bar"
		local borderKey = self.key .. "Border"
		local bgKey = self.key .. "Background"
		if specSettings.textures[barKey] then
			return {
				bar = specSettings.textures[barKey],
				barName = specSettings.textures[barKey .. "Name"],
				border = specSettings.textures[borderKey],
				borderName = specSettings.textures[borderKey .. "Name"],
				background = specSettings.textures[bgKey],
				backgroundName = specSettings.textures[bgKey .. "Name"]
			}
		end
	end
	return nil
end

---Returns the number of enabled nodes based on colorSettings.nodeColors.
---Nodes without hasEnabled are always counted. Returns maxNodes if no nodeColors defined.
---When getNodeCountForKey is set, each enabled key contributes the callback's return value
---instead of a flat 1, allowing multi-charge nodes (e.g., Holy Words with Miracle Worker).
---@param colorSettings table # The bar's color settings (e.g., spec.colors.bars.defensives)
---@return integer
function TRB.Classes.BarTypeDefinition:GetEnabledNodeCount(colorSettings)
	if not self.nodeColors then
		return self.maxNodes or 1
	end
	local count = 0
	for _, nodeConfig in ipairs(self.nodeColors) do
		local isEnabled = true
		if nodeConfig.hasEnabled then
			isEnabled = colorSettings and colorSettings.nodeColors and colorSettings.nodeColors[nodeConfig.key]
				and colorSettings.nodeColors[nodeConfig.key].enabled
		end
		if isEnabled then
			if self.getNodeCountForKey then
				count = count + self.getNodeCountForKey(nodeConfig.key, colorSettings)
			else
				count = count + 1
			end
		end
	end
	return count
end

---Returns the definition's node keys in declared order and as a set, rebuilt only when nodeColors is replaced.
---@return string[] order # Shared; callers must not modify it
---@return table<string, boolean> keys # Shared; callers must not modify it
function TRB.Classes.BarTypeDefinition:GetDefinitionNodeOrder()
	if self.definitionNodeOrder == nil or self.definitionNodeOrderSource ~= self.nodeColors then
		local order = {} ---@type string[]
		local known = {} ---@type table<string, boolean>
		if self.nodeColors then
			for _, nodeConfig in ipairs(self.nodeColors) do
				known[nodeConfig.key] = true
				order[#order + 1] = nodeConfig.key
			end
		end
		self.definitionNodeOrder = order
		self.definitionNodeKeys = known
		self.definitionNodeOrderSource = self.nodeColors
		return order, known
	end
	return self.definitionNodeOrder --[[@as string[] ]], self.definitionNodeKeys --[[@as table<string, boolean>]]
end

---Rewrites colorSettings.nodeOrder without unknown or duplicate keys, appending any definition keys it
---lacks. Settings.SanitizeNodeOrders runs it when settings load or change, so reads need no checks.
---@param colorSettings table # The bar's color settings (may contain nodeOrder)
function TRB.Classes.BarTypeDefinition:SanitizeNodeOrder(colorSettings)
	local nodeOrder = colorSettings.nodeOrder
	if nodeOrder == nil or #nodeOrder == 0 then
		return
	end

	local definitionOrder, knownKeys = self:GetDefinitionNodeOrder()
	local seen = {} ---@type table<string, boolean>
	local sanitized = {} ---@type string[]

	-- Keep only known, non-duplicate keys in their persisted order
	for _, key in ipairs(nodeOrder) do
		if knownKeys[key] and not seen[key] then
			seen[key] = true
			sanitized[#sanitized + 1] = key
		end
	end

	-- Append any definition keys that were missing from the persisted order
	for _, key in ipairs(definitionOrder) do
		if not seen[key] then
			sanitized[#sanitized + 1] = key
		end
	end

	colorSettings.nodeOrder = sanitized
end

---Returns the ordered list of node keys: colorSettings.nodeOrder, kept valid by SanitizeNodeOrder, or
---the definition order when no nodeOrder is stored.
---@param colorSettings table? # The bar's color settings (may contain nodeOrder)
---@return string[] # Ordered array of node keys; callers must not modify it
function TRB.Classes.BarTypeDefinition:GetOrderedNodeKeys(colorSettings)
	local nodeOrder = colorSettings and colorSettings.nodeOrder
	if nodeOrder ~= nil and #nodeOrder > 0 then
		return nodeOrder
	end
	return (self:GetDefinitionNodeOrder())
end

---Sets the settings table for this bar type in a spec's settings
---@param specSettings table # The spec's settings table
---@param barSettings table # The bar settings to set
function TRB.Classes.BarTypeDefinition:SetSettings(specSettings, barSettings)
	if specSettings then
		specSettings.bars = specSettings.bars or {}
		specSettings.bars[self.key] = barSettings
	end
end

---Sets the colors table for this bar type in a spec's settings
---@param specSettings table # The spec's settings table
---@param colorSettings table # The color settings to set
function TRB.Classes.BarTypeDefinition:SetColors(specSettings, colorSettings)
	if specSettings then
		specSettings.colors = specSettings.colors or {}
		specSettings.colors.bars = specSettings.colors.bars or {}
		specSettings.colors.bars[self.key] = colorSettings
	end
end

---Sets the textures for this bar type in a spec's settings using flat keys
---@param specSettings table # The spec's settings table
---@param textureSettings table # The texture settings to set {bar, barName, border, borderName, background, backgroundName}
function TRB.Classes.BarTypeDefinition:SetTextures(specSettings, textureSettings)
	if specSettings then
		specSettings.textures = specSettings.textures or {}
		local barKey = self.key .. "Bar"
		local borderKey = self.key .. "Border"
		local bgKey = self.key .. "Background"
		if textureSettings then
			specSettings.textures[barKey] = textureSettings.bar
			specSettings.textures[barKey .. "Name"] = textureSettings.barName
			specSettings.textures[borderKey] = textureSettings.border
			specSettings.textures[borderKey .. "Name"] = textureSettings.borderName
			specSettings.textures[bgKey] = textureSettings.background
			specSettings.textures[bgKey .. "Name"] = textureSettings.backgroundName
		end
	end
end

---Gets the default dimensions for this bar type
---@param classic boolean?
---@return TRB.Classes.Settings.SecondaryBar?
function TRB.Classes.BarTypeDefinition:GetDefaultDimensions(classic)
	if self.defaultDimensionsFunc then
		return self.defaultDimensionsFunc(classic)
	end
	-- Fall back to generic secondary bar dimensions
	return TRB.Functions.Settings:DefaultComboPointsDimensions(classic)
end

---Gets the default colors for this bar type
---@return table?
function TRB.Classes.BarTypeDefinition:GetDefaultColors()
	if self.defaultColorsFunc then
		return self.defaultColorsFunc()
	end
	-- Fall back to simple bar/border/background structure
	return {
		bar = { color = "FF0000FF" },
		border = { color = "FF000066" },
		background = { color = "66000000" },
		endCap = TRB.Functions.Settings:DefaultEndCapColorEntry()
	}
end

---Gets the default textures for this bar type
---@return table
function TRB.Classes.BarTypeDefinition:GetDefaultTextures()
	if self.defaultTexturesFunc then
		return self.defaultTexturesFunc()
	end
	-- Fall back to standard textures
	local L = TRB.Localization or {}
	return {
		bar = "Interface\\Addons\\TwintopInsanityBar\\StatusBars\\smoother.tga",
		barName = L["LSMStatusBarSmoother"],
		border = "Interface\\Buttons\\WHITE8X8",
		borderName = "1 Pixel",
		background = "Interface\\Tooltips\\UI-Tooltip-Background",
		backgroundName = "Blizzard Tooltip"
	}
end


--[[
	BarTypeRegistry: Central registry of all custom bar type definitions.
	Used to discover what bar types exist and how to configure them.
]]

---@class TRB.Classes.BarTypeRegistry
---@field private definitions table<string, TRB.Classes.BarTypeDefinition>
TRB.Classes.BarTypeRegistry = {}
TRB.Classes.BarTypeRegistry.__index = TRB.Classes.BarTypeRegistry

-- Singleton instance
TRB.Classes.BarTypeRegistry.instance = nil

---Gets the singleton instance of the registry
---@return TRB.Classes.BarTypeRegistry
function TRB.Classes.BarTypeRegistry:GetInstance()
	if not TRB.Classes.BarTypeRegistry.instance then
		local registry = {}
		setmetatable(registry, TRB.Classes.BarTypeRegistry)
		registry.definitions = {}
		TRB.Classes.BarTypeRegistry.instance = registry
	end
	return TRB.Classes.BarTypeRegistry.instance
end

---Registers a bar type definition
---@param definition TRB.Classes.BarTypeDefinition
function TRB.Classes.BarTypeRegistry:Register(definition)
	self.definitions[definition.key] = definition
end

---Removes a bar type definition, for a custom bar the user deleted.
---@param key string
function TRB.Classes.BarTypeRegistry:Unregister(key)
	self.definitions[key] = nil
end

---Gets a bar type definition by key
---@param key string
---@return TRB.Classes.BarTypeDefinition?
function TRB.Classes.BarTypeRegistry:Get(key)
	return self.definitions[key]
end

---Gets all registered bar type definitions
---@return table<string, TRB.Classes.BarTypeDefinition>
function TRB.Classes.BarTypeRegistry:GetAll()
	return self.definitions
end

---Checks if a bar type is registered
---@param key string
---@return boolean
function TRB.Classes.BarTypeRegistry:Has(key)
	return self.definitions[key] ~= nil
end

---Appends the castbar definition to a customBars list if registered and not already present.
---Used by the shared options generators so the all-spec castbar appears everywhere without per-class wiring.
---@param list TRB.Classes.BarTypeDefinition[]
function TRB.Classes.BarTypeRegistry:AppendCastbar(list)
	local def = self.definitions.castbar
	if def == nil then
		return
	end
	for _, d in ipairs(list) do
		if d.key == "castbar" then
			return
		end
	end
	list[#list + 1] = def
end

---Appends the Target and Focus Cast Bar definitions to a customBars list if registered and not already
---present. Mirrors AppendCastbar so the all-spec target/focus bars appear everywhere without per-class wiring.
---@param list TRB.Classes.BarTypeDefinition[]
function TRB.Classes.BarTypeRegistry:AppendTargetFocusCastbars(list)
	for _, key in ipairs({ "targetCastbar", "focusCastbar" }) do
		local def = self.definitions[key]
		if def ~= nil then
			local exists = false
			for _, d in ipairs(list) do
				if d.key == key then
					exists = true
					break
				end
			end
			if not exists then
				list[#list + 1] = def
			end
		end
	end
end

---The all-spec "Other Bars" keys, in tab order. The mirror timers follow Blizzard's own MirrorTimerAtlas
---order (EXHAUSTION, BREATH, FEIGNDEATH), which is also the order they stack in by default. Feign Death
---only ever fires for Hunters, so GetOtherBarKeys filters it out for every other class. Blizzard's fourth
---timer type, DEATH, is deliberately absent: no current content starts it.
TRB.Classes.BarTypeRegistry.otherBarKeys = { "gcd", "fatigue", "breath", "feignDeath" }

---The swing timer bars, in tab order and stacking order. Empty unless the flavor fires PLAYER_SWING.
TRB.Classes.BarTypeRegistry.swingBarKeys = TRB.Flavor.swingTimers and { "mainHandSwing", "offHandSwing", "rangedSwing" } or {}
for index, key in ipairs(TRB.Classes.BarTypeRegistry.swingBarKeys) do
	table.insert(TRB.Classes.BarTypeRegistry.otherBarKeys, index, key)
end
-- Follows the GCD bar: both count down from a cast.
if TRB.Flavor.fiveSecondRule ~= nil then
	for index, key in ipairs(TRB.Classes.BarTypeRegistry.otherBarKeys) do
		if key == "gcd" then
			table.insert(TRB.Classes.BarTypeRegistry.otherBarKeys, index + 1, "fiveSecondRule")
			break
		end
	end
end

---Whether a class claims a class-scoped Other Bar (a spec descriptor lists it under `otherBars`).
---@param classId integer?
---@param key string
---@return boolean
local function ClassClaimsOtherBar(classId, key)
	local classEntry = classId ~= nil and TRB.Data.classRegistryByIds[classId] or nil
	if classEntry == nil then
		return false
	end
	for _, specEntry in ipairs(classEntry.specs) do
		local otherBars = specEntry.descriptor and specEntry.descriptor.otherBars
		if otherBars ~= nil then
			for _, claimed in ipairs(otherBars) do
				if claimed == key then
					return true
				end
			end
		end
	end
	return false
end

---Returns the Other Bars keys that apply to a scope, in tab order. A class-scoped bar (definition
---`classScoped`, e.g. Feign Death) only applies to classes that claim it through a spec descriptor and
---is deliberately absent from the global (nil classId) scope too: with one class able to use it, a
---global copy would just be a setting nobody could reach, so that class's specs own it outright. One flagged
---`globalScope` (Five Second Rule, for every mana class) keeps its global copy.
---@param classId integer? # nil is the global (core) scope
---@return string[]
function TRB.Classes.BarTypeRegistry:GetOtherBarKeys(classId)
	-- Callers reach this through the class table, so resolve the singleton for the definitions.
	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	local keys = {}
	for _, key in ipairs(self.otherBarKeys) do
		local definition = registry:Get(key)
		if definition == nil or not definition.classScoped or ClassClaimsOtherBar(classId, key)
			or (classId == nil and definition.globalScope) then
			keys[#keys + 1] = key
		end
	end
	return keys
end

---Whether a bar key takes part in the global (core) scope: not the class-scoped Other Bars, nor the Totems bar where the
---flavor's specs own it. Callers use this so a stale core entry can never mark a spec-owned bar as globally controlled.
---@param key string?
---@return boolean
function TRB.Classes.BarTypeRegistry:IsGlobalScopeBar(key)
	if key == nil then
		return true
	end
	if self:IsUserBar(key) then
		return false
	end
	if self:IsTotemBar(key) then
		return self:HasGlobalTotems()
	end
	local isOtherBar = false
	for _, otherKey in ipairs(self.otherBarKeys) do
		if otherKey == key then
			isOtherBar = true
			break
		end
	end
	if not isOtherBar then
		return true
	end
	for _, globalKey in ipairs(self:GetOtherBarKeys(nil)) do
		if globalKey == key then
			return true
		end
	end
	return false
end

---Appends the Other Bars definitions to a customBars list if registered and not already present.
---Mirrors AppendTargetFocusCastbars so the all-spec timer bars appear everywhere without per-class wiring.
---@param list TRB.Classes.BarTypeDefinition[]
---@param classId integer? # The scope: a classId includes that class's own bars, nil is the global scope
---@param includeAllScopes boolean? # Ignore the scope and append every Other Bar, for callers that don't
---know which class they are serving and skip anything they have no control for
function TRB.Classes.BarTypeRegistry:AppendOtherBars(list, classId, includeAllScopes)
	local keys = includeAllScopes and self.otherBarKeys or self:GetOtherBarKeys(classId)
	for _, key in ipairs(keys) do
		local def = self.definitions[key]
		if def ~= nil then
			local exists = false
			for _, d in ipairs(list) do
				if d.key == key then
					exists = true
					break
				end
			end
			if not exists then
				list[#list + 1] = def
			end
		end
	end
end

---The Skyriding bars, in tab order. Empty unless the flavor has skyriding. Speed roots their stack.
TRB.Classes.BarTypeRegistry.skyridingBarKeys = TRB.Flavor.skyriding ~= nil and { "skyridingSpeed", "skyridingCharges", "whirlingSurge", "secondWind" } or {}
-- The same keys as a set, since the bar text loop asks per entry.
local skyridingBarKeySet = {}
for _, skyridingKey in ipairs(TRB.Classes.BarTypeRegistry.skyridingBarKeys) do
	skyridingBarKeySet[skyridingKey] = true
end

---Whether a bar key is one of the Skyriding bars.
---@param key string?
---@return boolean
function TRB.Classes.BarTypeRegistry:IsSkyridingBar(key)
	return key ~= nil and skyridingBarKeySet[key] == true
end

---Appends the Skyriding bar definitions to a customBars list if registered and not already present.
---Mirrors AppendOtherBars.
---@param list TRB.Classes.BarTypeDefinition[]
function TRB.Classes.BarTypeRegistry:AppendSkyridingBars(list)
	for _, key in ipairs(self.skyridingBarKeys) do
		local def = self.definitions[key]
		if def ~= nil then
			local exists = false
			for _, d in ipairs(list) do
				if d.key == key then
					exists = true
					break
				end
			end
			if not exists then
				list[#list + 1] = def
			end
		end
	end
end

---The Pet tab's bar keys, in tab order. Pet Resource is the tree root and Pet Health stacks below it,
---mirroring the player's own resource-over-health pair.
TRB.Classes.BarTypeRegistry.petBarKeys = { "petPower", "petHealth" }

---Every bar key scoped to the specs with a pet. The Pet Cast Bar is configured under Cast Bars beside
---the Player/Target/Focus ones, but shares this scoping everywhere else: settings, textures, targets.
TRB.Classes.BarTypeRegistry.petScopeKeys = { "petPower", "petHealth", "petCastbar" }

---The pet a spec declares through its descriptor, or nil for a spec with no permanent pet.
---@param classId integer?
---@param specId integer?
---@return TRB.Classes.SpecDescriptor.Pet?
function TRB.Classes.BarTypeRegistry:GetPetSpecInfo(classId, specId)
	local descriptor = TRB.Classes.SpecDescriptor:Get(classId, specId)
	return descriptor and descriptor.pet or nil
end

---Whether a spec can hold a permanent pet, and so gets the Pet bars at all.
---@param classId integer?
---@param specId integer?
---@return boolean
function TRB.Classes.BarTypeRegistry:SpecHasPet(classId, specId)
	return self:GetPetSpecInfo(classId, specId) ~= nil
end

---Returns the Pet tab's bar keys for a spec, in tab order. Empty for a spec with no permanent pet.
---@param classId integer?
---@param specId integer?
---@return string[]
function TRB.Classes.BarTypeRegistry:GetPetBarKeys(classId, specId)
	if not self:SpecHasPet(classId, specId) then
		return {}
	end
	local keys = {}
	for _, key in ipairs(self.petBarKeys) do
		keys[#keys + 1] = key
	end
	return keys
end

---Returns every pet-scoped bar key for a spec, the Pet Cast Bar included. Empty for a spec with no
---permanent pet.
---@param classId integer?
---@param specId integer?
---@return string[]
function TRB.Classes.BarTypeRegistry:GetPetScopeKeys(classId, specId)
	if not self:SpecHasPet(classId, specId) then
		return {}
	end
	local keys = {}
	for _, key in ipairs(self.petScopeKeys) do
		keys[#keys + 1] = key
	end
	return keys
end

---Whether a bar key is one of the pet bars.
---@param key string?
---@return boolean
function TRB.Classes.BarTypeRegistry:IsPetBar(key)
	if key == nil then
		return false
	end
	for _, petKey in ipairs(self.petBarKeys) do
		if petKey == key then
			return true
		end
	end
	return false
end

---Whether a spec has a bar at all: the pet bars need a spec with a pet, a class-scoped Other Bar needs its
---class's claim, and every other bar is everywhere. A nil classId is the global scope, which holds the pet bars.
---@param barKey string
---@param classId integer?
---@param specId integer?
---@return boolean
function TRB.Classes.BarTypeRegistry:IsBarInScope(barKey, classId, specId)
	for _, key in ipairs(self.petScopeKeys) do
		if key == barKey then
			return classId == nil or self:SpecHasPet(classId, specId)
		end
	end
	if self:IsTotemBar(barKey) then
		if classId == nil then
			return self:HasGlobalTotems()
		end
		return self:SpecHasTotems(classId, specId)
	end
	local definition = TRB.Classes.BarTypeRegistry:GetInstance():Get(barKey)
	if self:IsUserBar(barKey) then
		return definition ~= nil and classId ~= nil and definition.ownerClassId == classId and definition.ownerSpecId == specId
	end
	if definition ~= nil and definition.classScoped then
		return ClassClaimsOtherBar(classId, barKey) or (classId == nil and definition.globalScope)
	end
	return true
end

local castbarGroupKeySet = { castbar = true, targetCastbar = true, focusCastbar = true, petCastbar = true }

TRB.Classes.BarTypeRegistry.userBarKeyPrefix = "custom_"

---Whether a bar key is one the user added on a specialization's Custom Bars tab.
---@param key string?
---@return boolean
function TRB.Classes.BarTypeRegistry:IsUserBar(key)
	return type(key) == "string" and string.sub(key, 1, 7) == self.userBarKeyPrefix
end

---A specialization's custom bar keys that have a definition, ordered by name.
---@param classId integer?
---@param specId integer?
---@return string[]
function TRB.Classes.BarTypeRegistry:GetUserBarKeys(classId, specId)
	local keys = {}
	if classId == nil or specId == nil then
		return keys
	end
	local definitions = TRB.Classes.BarTypeRegistry:GetInstance():GetAll()
	for key, definition in pairs(definitions) do
		if definition.isUserBar and definition.ownerClassId == classId and definition.ownerSpecId == specId then
			keys[#keys + 1] = key
		end
	end
	table.sort(keys, function(a, b)
		local nameA, nameB = definitions[a].displayName, definitions[b].displayName
		if nameA ~= nameB then
			return nameA < nameB
		end
		return a < b
	end)
	return keys
end

---Appends a specialization's custom bar definitions to a customBars list, skipping any already present.
---@param list TRB.Classes.BarTypeDefinition[]
---@param classId integer?
---@param specId integer?
function TRB.Classes.BarTypeRegistry:AppendUserBars(list, classId, specId)
	local registry = TRB.Classes.BarTypeRegistry:GetInstance()
	for _, key in ipairs(self:GetUserBarKeys(classId, specId)) do
		local present = false
		for _, existing in ipairs(list) do
			if existing.key == key then
				present = true
				break
			end
		end
		if not present then
			list[#list + 1] = registry:Get(key)
		end
	end
end

---The grouping a bar's options live under, also the shared grouping's nav section; anything unlisted is the spec's
---own. The Totems bar follows the spec's placement, and Global Options' Totems screen without a spec.
---@param barKey string?
---@param classId integer? # The scope; nil is Global Options
---@param specId integer?
---@return "spec"|"castbar"|"otherBars"|"petBars"|"totems"|"skyriding"|"customBars"
function TRB.Classes.BarTypeRegistry:GetBarGroup(barKey, classId, specId)
	if castbarGroupKeySet[barKey] then
		return "castbar"
	end
	if self:IsUserBar(barKey) then
		return "customBars"
	end
	for _, key in ipairs(self.otherBarKeys) do
		if key == barKey then
			return "otherBars"
		end
	end
	if self:IsPetBar(barKey) then
		return "petBars"
	end
	if self:IsTotemBar(barKey) then
		if classId ~= nil then
			return self:GetTotemPlacement(classId, specId) == "otherBars" and "otherBars" or "spec"
		end
		return "totems"
	end
	if self:IsSkyridingBar(barKey) then
		return "skyriding"
	end
	return "spec"
end

---Whether a bar belongs on an options tab. A shared grouping's tabs list only its own bars; the spec tab lists the
---spec's own bars, plus every grouping's when the include-all box is ticked.
---@param barKey string
---@param groupKey string? # nil or "spec" for the spec tab
---@param includeAllGroups boolean?
---@param classId integer? # The tab's scope; nil is Global Options
---@param specId integer?
---@return boolean
function TRB.Classes.BarTypeRegistry:IsBarInGroupScope(barKey, groupKey, includeAllGroups, classId, specId)
	local barGroup = self:GetBarGroup(barKey, classId, specId)
	if groupKey == nil or groupKey == "spec" then
		return includeAllGroups == true or barGroup == "spec"
	end
	return barGroup == groupKey
end

---Appends the Pet bar definitions to a customBars list if registered and not already present.
---Mirrors AppendOtherBars.
---@param list TRB.Classes.BarTypeDefinition[]
---@param classId integer? # The scope; a spec without a permanent pet appends nothing
---@param specId integer?
---@param includeAllScopes boolean? # Ignore the scope and append every pet bar
function TRB.Classes.BarTypeRegistry:AppendPetBars(list, classId, specId, includeAllScopes)
	local keys = includeAllScopes and self.petScopeKeys or self:GetPetScopeKeys(classId, specId)
	for _, key in ipairs(keys) do
		local def = self.definitions[key]
		if def ~= nil then
			local exists = false
			for _, d in ipairs(list) do
				if d.key == key then
					exists = true
					break
				end
			end
			if not exists then
				list[#list + 1] = def
			end
		end
	end
end

---The Totems bar's keys. One bar, whose nodes are the client's totem slots.
TRB.Classes.BarTypeRegistry.totemBarKeys = { "totems" }

-- Without specOwnedTotems an item or toy can fill any spec's totem slot, so an undeclared spec keeps the bar in Other Bars.
---@type TRB.Classes.SpecDescriptor.Totems
local undeclaredTotemSpecInfo = { placement = "otherBars" }

---The Totems trait a spec declares through its descriptor, the Other Bars default where it declares none and the flavor
---doesn't set specOwnedTotems, or nil for an unknown spec or one without totems.
---@param classId integer?
---@param specId integer?
---@return TRB.Classes.SpecDescriptor.Totems?
function TRB.Classes.BarTypeRegistry:GetTotemSpecInfo(classId, specId)
	local byClass = classId ~= nil and TRB.Data.specRegistryByIds[classId] or nil
	local entry = byClass ~= nil and specId ~= nil and byClass[specId] or nil
	if entry == nil then
		return nil
	end
	---@type TRB.Classes.SpecDescriptor.Totems?
	local declared = entry.descriptor and entry.descriptor.totems or nil
	if declared == nil and not TRB.Flavor.specOwnedTotems then
		return undeclaredTotemSpecInfo
	end
	return declared
end

---Whether a spec gets the Totems bar at all: every known spec, or with specOwnedTotems, only a spec that declares one.
---@param classId integer?
---@param specId integer?
---@return boolean
function TRB.Classes.BarTypeRegistry:SpecHasTotems(classId, specId)
	return self:GetTotemSpecInfo(classId, specId) ~= nil
end

---Where a spec's Totems bar options live: "spec" for a tab in General, "otherBars" for a Timer Bars tab. Nil for a
---spec without totems.
---@param classId integer?
---@param specId integer?
---@return "spec"|"otherBars"|nil
function TRB.Classes.BarTypeRegistry:GetTotemPlacement(classId, specId)
	local info = self:GetTotemSpecInfo(classId, specId)
	return info and info.placement or nil
end

---Whether a spec's Totems bar comes with it: Always Show above the main bar, with no enable prompt.
---@param classId integer?
---@param specId integer?
---@return boolean
function TRB.Classes.BarTypeRegistry:IsTotemBarBuiltIn(classId, specId)
	local info = self:GetTotemSpecInfo(classId, specId)
	return info ~= nil and info.builtIn == true
end

---Whether Global Options has a Totems bar for specs to follow. A flavor whose specs own the bar outright, like Feign
---Death, has none.
---@return boolean
function TRB.Classes.BarTypeRegistry:HasGlobalTotems()
	return not TRB.Flavor.specOwnedTotems
end

---Whether a spec's Totems visibility can follow Global Options. Only a spec where the bar's tab is in General: under Timer
---Bars the spec owns its visibility outright, while its other Totems sections can still follow Global Options.
---@param classId integer?
---@param specId integer?
---@return boolean
function TRB.Classes.BarTypeRegistry:CanTotemVisibilityFollowGlobal(classId, specId)
	return self:HasGlobalTotems() and self:GetTotemPlacement(classId, specId) == "spec"
end

---Returns the Totems bar keys for a spec. Empty for a spec without totems.
---@param classId integer?
---@param specId integer?
---@return string[]
function TRB.Classes.BarTypeRegistry:GetTotemBarKeys(classId, specId)
	if not self:SpecHasTotems(classId, specId) then
		return {}
	end
	local keys = {}
	for _, key in ipairs(self.totemBarKeys) do
		keys[#keys + 1] = key
	end
	return keys
end

---Whether a bar key is the Totems bar.
---@param key string?
---@return boolean
function TRB.Classes.BarTypeRegistry:IsTotemBar(key)
	if key == nil then
		return false
	end
	for _, totemKey in ipairs(self.totemBarKeys) do
		if totemKey == key then
			return true
		end
	end
	return false
end

---Appends the Totems bar definition to a customBars list if registered and not already present.
---Mirrors AppendPetBars.
---@param list TRB.Classes.BarTypeDefinition[]
---@param classId integer? # The scope; a spec without totems appends nothing
---@param specId integer?
---@param includeAllScopes boolean? # Ignore the scope and append the bar
function TRB.Classes.BarTypeRegistry:AppendTotemBars(list, classId, specId, includeAllScopes)
	local keys = includeAllScopes and self.totemBarKeys or self:GetTotemBarKeys(classId, specId)
	for _, key in ipairs(keys) do
		local def = self.definitions[key]
		if def ~= nil then
			local exists = false
			for _, d in ipairs(list) do
				if d.key == key then
					exists = true
					break
				end
			end
			if not exists then
				list[#list + 1] = def
			end
		end
	end
end

---Whether a bar key renders itself from live state (cast bars, GCD, mirror timers) rather than
---through ProcessBars. Such bars stay in the anchor tree as scaffolds even while hidden.
---Resolves the singleton itself, so callers can reach it straight off the class table.
---@param key string?
---@return boolean
function TRB.Classes.BarTypeRegistry:IsSelfDriven(key)
	if key == nil then
		return false
	end
	local def = TRB.Classes.BarTypeRegistry:GetInstance():Get(key)
	return def ~= nil and def.isSelfDriven == true
end

---Gets the bar types that a spec uses based on its GetSpecConfiguration
---@param classId integer
---@param specId integer
---@return table<string, TRB.Classes.BarTypeDefinition> # Map of key -> definition for this spec's custom bars
function TRB.Classes.BarTypeRegistry:GetBarTypesForSpec(classId, specId)
	local result = {}
	local className = TRB.Functions.Character:GetClassModuleName(classId)
	if not className then
		return result
	end
	
	-- Get the factory for this class
	local classModule = TRB.Flavor.GetClassModule(className)
	if not classModule or not classModule.BarGroupsFactory or not classModule.BarGroupsFactory.GetSpecConfiguration then
		return result
	end
	
	-- Get the spec configuration
	local specConfig = classModule.BarGroupsFactory:GetSpecConfiguration(specId)
	if not specConfig then
		return result
	end
	
	-- Check each bar group in the config for custom bar types
	for barGroupKey, barGroupConfig in pairs(specConfig) do
		-- Skip primary, secondary, and health as they use the old system
		if barGroupKey ~= "primary" and barGroupKey ~= "secondary" and barGroupKey ~= "health" then
			-- Check if this is a registered custom bar type
			local definition = self.definitions[barGroupKey]
			if definition then
				result[barGroupKey] = definition
			end
		end
	end

	-- Castbar is available to every spec (not declared per-spec in GetSpecConfiguration), so always
	-- include it when registered.
	if self.definitions.castbar then
		result.castbar = self.definitions.castbar
	end

	-- Pet bars are likewise not declared per-spec; add them for the specs that can hold a pet.
	for _, key in ipairs(self:GetPetScopeKeys(classId, specId)) do
		if self.definitions[key] then
			result[key] = self.definitions[key]
		end
	end

	-- The Totems bar goes with the specs that summon totems.
	for _, key in ipairs(self:GetTotemBarKeys(classId, specId)) do
		if self.definitions[key] then
			result[key] = self.definitions[key]
		end
	end

	-- Every spec has the Skyriding bars.
	for _, key in ipairs(self.skyridingBarKeys) do
		if self.definitions[key] then
			result[key] = self.definitions[key]
		end
	end

	-- The bars the user added to this spec.
	for _, key in ipairs(self:GetUserBarKeys(classId, specId)) do
		result[key] = self.definitions[key]
	end

	return result
end

---Registers the bar types every flavor shares: the mana and utility bars, the cast bars, the global
---cooldown bar and the mirror timers. Class bar types (Stagger, Holy Words, Bone Shield, ...) are
---registered by the owning class module (Flavors\<Flavor>\ClassModules\BarTypes\), which loads after
---Core but before anything constructs bars.
function TRB.Classes.BarTypeRegistry:RegisterBuiltInTypes()
	local L = TRB.Localization or {}

	-- Mana bar (any spec whose primary resource is not mana but that still tracks mana)
	self:Register(TRB.Classes.BarTypeDefinition:New({
		key = "mana",
		displayName = L["ResourceMana"],
		isMultiNode = false,
		maxNodes = 1,
		hasSameColor = false,
		minMaxMode = "mana",
		hasSpacing = false,
		hasThresholds = false,
		colorCurveType = nil, -- Simple bar color
		visibilityKey = "mana",
		defaultDimensionsFunc = function(classic)
			return TRB.Functions.Settings:DefaultManaBarDimensions(classic)
		end,
		defaultColorsFunc = function()
			return TRB.Functions.Settings:DefaultManaBarColors()
		end,
		defaultTexturesFunc = function()
			return TRB.Functions.Settings:DefaultCustomBarTextures()
		end
	}))

	-- Utility bar (generic multi-node discrete bar; class modules override displayName, nodeColors, and defaultColorsFunc)
	self:Register(TRB.Classes.BarTypeDefinition:New({
		key = "utility",
		displayName = L["ResourceUtility"],
		isMultiNode = true,
		maxNodes = 3,
		minMaxMode = "discrete",
		hasSpacing = true,
		hasThresholds = false,
		hasSameColor = false,
		colorCurveType = nil,
		visibilityKey = "utility",
		defaultDimensionsFunc = function(classic)
			return TRB.Functions.Settings:DefaultUtilityBarDimensions(classic)
		end,
		defaultColorsFunc = function()
			return TRB.Functions.Settings:DefaultUtilityBarColors()
		end,
		defaultTexturesFunc = function()
			return TRB.Functions.Settings:DefaultCustomBarTextures()
		end
	}))

	-- Castbar (available to all specs, hidden by default). Timer-driven (cast/channel/empower);
	-- its fill value/min/max and per-state color are managed by the castbar render path, not the
	-- generic snapshot-value path, so minMaxMode is "custom" and colorCurveType is nil.
	self:Register(TRB.Classes.BarTypeDefinition:New({
		key = "castbar",
		displayName = L["ResourcePlayerCastbar"],
		isMultiNode = false,
		maxNodes = 1,
		hasSameColor = false,
		minMaxMode = "custom",
		hasSpacing = false,
		hasThresholds = false,
		colorCurveType = nil,
		visibilityKey = "castbar",
		isCastbar = true,
		isSelfDriven = true,
		defaultDimensionsFunc = function(classic)
			return TRB.Functions.Settings:DefaultCastbarBarDimensions(classic)
		end,
		defaultColorsFunc = function()
			return TRB.Functions.Settings:DefaultCastbarBarColors()
		end,
		defaultTexturesFunc = function()
			return TRB.Functions.Settings:DefaultCustomBarTextures()
		end
	}))

	-- Target and Focus Cast Bars (available to all specs, hidden by default, standalone screen-anchored
	-- roots). Secret-safe timer-driven fill managed by Functions/TargetCastbar; minMaxMode "custom".
	for _, tc in ipairs({
		{ key = "targetCastbar", name = L["ResourceTargetCastbar"] },
		{ key = "focusCastbar", name = L["ResourceFocusCastbar"] },
	}) do
		self:Register(TRB.Classes.BarTypeDefinition:New({
			key = tc.key,
			displayName = tc.name,
			isMultiNode = false,
			maxNodes = 1,
			hasSameColor = false,
			minMaxMode = "custom",
			hasSpacing = false,
			hasThresholds = false,
			colorCurveType = nil,
			visibilityKey = tc.key,
			isCastbar = true,
			isSelfDriven = true,
			defaultDimensionsFunc = function(classic)
				return TRB.Functions.Settings:DefaultTargetCastbarBarSettings(classic, tc.key)
			end,
			defaultColorsFunc = function()
				return TRB.Functions.Settings:DefaultTargetCastbarBarColors()
			end,
			defaultTexturesFunc = function()
				return TRB.Functions.Settings:DefaultCustomBarTextures()
			end
		}))
	end

	-- Global Cooldown bar (all specs, hidden by default). Timer-driven: the fill is bound to the
	-- DurationObject for the flavor's dummy GCD spell (TRB.Flavor.gcdSpellId), so it animates correctly even when the
	-- underlying cooldown values are secret. minMaxMode "custom" -- the generic snapshot-value path
	-- never touches it.
	self:Register(TRB.Classes.BarTypeDefinition:New({
		key = "gcd",
		displayName = L["ResourceGcd"],
		isMultiNode = false,
		maxNodes = 1,
		hasSameColor = false,
		minMaxMode = "custom",
		hasSpacing = false,
		hasThresholds = false,
		colorCurveType = nil,
		visibilityKey = "gcd",
		isSelfDriven = true,
		environmentShowConditions = true,
		defaultDimensionsFunc = function(classic)
			return TRB.Functions.Settings:DefaultGcdBarSettings(classic)
		end,
		defaultColorsFunc = function()
			return TRB.Functions.Settings:DefaultGcdBarColors()
		end,
		defaultTexturesFunc = function()
			return TRB.Functions.Settings:DefaultCustomBarTextures()
		end
	}))

	-- Five Second Rule bar (mana specs on flavors with the rule, hidden by default): the pause in mana regen after a
	-- mana spend, filled by hand from the time of the spend.
	if TRB.Flavor.fiveSecondRule ~= nil then
		self:Register(TRB.Classes.BarTypeDefinition:New({
			key = "fiveSecondRule",
			displayName = L["ResourceFiveSecondRule"],
			isMultiNode = false,
			maxNodes = 1,
			hasSameColor = false,
			minMaxMode = "custom",
			hasSpacing = false,
			hasThresholds = false,
			colorCurveType = nil,
			visibilityKey = "fiveSecondRule",
			isSelfDriven = true,
			environmentShowConditions = true,
			classScoped = true,
			globalScope = true,
			defaultDimensionsFunc = function(classic)
				return TRB.Functions.Settings:DefaultFiveSecondRuleBarSettings(classic)
			end,
			defaultColorsFunc = function()
				return TRB.Functions.Settings:DefaultFiveSecondRuleBarColors()
			end,
			defaultTexturesFunc = function()
				return TRB.Functions.Settings:DefaultCustomBarTextures()
			end
		}))
	end

	-- Mirror timer bars (all specs, hidden by default): the timers Blizzard groups under Edit Mode's
	-- "Duration Bars". Values come from GetMirrorTimerInfo / GetMirrorTimerProgress, which are NOT secret,
	-- so these fill from plain numbers. Fatigue is the tree root and the rest stack below it by default.
	-- Feign Death is class-scoped: only classes whose spec descriptors claim it (otherBars) get it, and
	-- its options tab is only built for those specs.
	for _, mt in ipairs({
		{ key = "fatigue", name = L["ResourceFatigue"] },
		{ key = "breath", name = L["ResourceBreath"] },
		{ key = "feignDeath", name = L["ResourceFeignDeath"], classScoped = true },
	}) do
		self:Register(TRB.Classes.BarTypeDefinition:New({
			key = mt.key,
			displayName = mt.name,
			isMultiNode = false,
			maxNodes = 1,
			hasSameColor = false,
			minMaxMode = "custom",
			hasSpacing = false,
			hasThresholds = false,
			colorCurveType = nil,
			visibilityKey = mt.key,
			isSelfDriven = true,
			classScoped = mt.classScoped,
			defaultDimensionsFunc = function(classic)
				return TRB.Functions.Settings:DefaultMirrorTimerBarSettings(classic, mt.key)
			end,
			defaultColorsFunc = function()
				return TRB.Functions.Settings:DefaultMirrorTimerBarColors(mt.key)
			end,
			defaultTexturesFunc = function()
				return TRB.Functions.Settings:DefaultCustomBarTextures()
			end
		}))
	end

	-- Swing timer bars: every class gets all three; Off Hand and Ranged only show while their slot holds a weapon.
	local swingBarNames = { mainHandSwing = L["ResourceMainHandSwing"], offHandSwing = L["ResourceOffHandSwing"], rangedSwing = L["ResourceRangedSwing"] }
	for _, swingKey in ipairs(TRB.Classes.BarTypeRegistry.swingBarKeys) do
		self:Register(TRB.Classes.BarTypeDefinition:New({
			key = swingKey,
			displayName = swingBarNames[swingKey],
			isMultiNode = false,
			maxNodes = 1,
			hasSameColor = false,
			minMaxMode = "custom",
			hasSpacing = false,
			hasThresholds = false,
			colorCurveType = nil,
			visibilityKey = swingKey,
			isSelfDriven = true,
			environmentShowConditions = true,
			defaultDimensionsFunc = function(classic)
				return TRB.Functions.Settings:DefaultSwingTimerBarSettings(classic, swingKey)
			end,
			defaultColorsFunc = function()
				return TRB.Functions.Settings:DefaultSwingTimerBarColors(swingKey)
			end,
			defaultTexturesFunc = function()
				return TRB.Functions.Settings:DefaultCustomBarTextures()
			end
		}))
	end

	-- Skyriding bars. Charges and Second Wind take one node per charge, sized from the live maximum;
	-- Second Wind's 5 nodes cover the item that raises it from 3.
	local skyridingBars = {
		skyridingSpeed = { name = L["ResourceSkyridingSpeed"] },
		skyridingCharges = { name = L["ResourceSkyridingCharges"], maxNodes = 6 },
		whirlingSurge = { name = L["ResourceWhirlingSurge"], timerDrivenFill = true },
		secondWind = { name = L["ResourceSecondWind"], maxNodes = 5 },
	}
	for _, skyridingKey in ipairs(TRB.Classes.BarTypeRegistry.skyridingBarKeys) do
		local skyridingBar = skyridingBars[skyridingKey]
		local isMultiNode = skyridingBar.maxNodes ~= nil
		self:Register(TRB.Classes.BarTypeDefinition:New({
			key = skyridingKey,
			displayName = skyridingBar.name,
			isMultiNode = isMultiNode,
			maxNodes = skyridingBar.maxNodes or 1,
			hasSameColor = false,
			-- A charge bar's node i spans i-1..i, so every node takes the same count.
			minMaxMode = isMultiNode and "stepped" or "custom",
			hasSpacing = isMultiNode,
			hasThresholds = false,
			hasCustomThresholds = false,
			colorCurveType = nil,
			visibilityKey = skyridingKey,
			isSelfDriven = true,
			-- Smoothing a charge node would fight the duration-driven recharge fill handing off to it.
			timerDrivenFill = isMultiNode or skyridingBar.timerDrivenFill,
			liveNodeCountFunc = isMultiNode and function()
				return TRB.Functions.Skyriding:GetLiveNodeCount(skyridingKey)
			end or nil,
			defaultDimensionsFunc = function(classic)
				return TRB.Functions.Settings:DefaultSkyridingBarSettings(classic, skyridingKey)
			end,
			defaultColorsFunc = function()
				return TRB.Functions.Settings:DefaultSkyridingBarColors(skyridingKey)
			end,
			defaultTexturesFunc = function()
				return TRB.Functions.Settings:DefaultCustomBarTextures()
			end
		}))
	end

	-- Pet Resource bar: the live pet's UnitPowerType, since one spec can field pets on different powers.
	self:Register(TRB.Classes.BarTypeDefinition:New({
		key = "petPower",
		displayName = L["ResourcePetPower"],
		isMultiNode = false,
		maxNodes = 1,
		hasSameColor = false,
		minMaxMode = "percentage",
		hasSpacing = false,
		hasThresholds = false,
		colorCurveType = nil,
		visibilityKey = "petPower",
		usesSecretValue = true,
		defaultDimensionsFunc = function(classic)
			return TRB.Functions.Settings:DefaultPetBarSettings(classic, "petPower")
		end,
		defaultColorsFunc = function()
			return TRB.Functions.Settings:DefaultPetPowerBarColors(TRB.Data.character.classId, TRB.Data.character.specId)
		end,
		defaultTexturesFunc = function()
			return TRB.Functions.Settings:DefaultCustomBarTextures()
		end
	}))

	-- Pet Health bar. UnitHealth("pet") is secret in restricted content, so minMaxMode is "percentage"
	-- (thresholds position against 0-100%) and the fill color comes from a curve, not a Lua comparison.
	self:Register(TRB.Classes.BarTypeDefinition:New({
		key = "petHealth",
		displayName = L["ResourcePetHealth"],
		isMultiNode = false,
		maxNodes = 1,
		hasSameColor = false,
		minMaxMode = "percentage",
		hasSpacing = false,
		hasThresholds = false,
		colorCurveType = "step",
		thresholdLevels = {
			{ key = "low", colorLabel = L["PetBarColorLow"] },
			{ key = "medium", colorLabel = L["PetBarColorMedium"], sliderLabel = L["PetBarThresholdMedium"], sliderTooltip = L["PetBarThresholdMediumTooltip"] },
			{ key = "high", colorLabel = L["PetBarColorHigh"], sliderLabel = L["PetBarThresholdHigh"], sliderTooltip = L["PetBarThresholdHighTooltip"] }
		},
		colorTypeLabel = L["PetBarColorType"],
		colorTypeStepLabel = L["ColorTypeStep"],
		colorTypeLinearLabel = L["ColorTypeLinear"],
		colorTypeNoneLabel = L["ColorTypeNone"],
		colorTypeClassColorLabel = L["HealthBarColorTypeClassColor"],
		visibilityKey = "petHealth",
		usesSecretValue = true,
		defaultDimensionsFunc = function(classic)
			return TRB.Functions.Settings:DefaultPetBarSettings(classic, "petHealth")
		end,
		defaultColorsFunc = function()
			return TRB.Functions.Settings:DefaultPetHealthBarColors()
		end,
		defaultTexturesFunc = function()
			return TRB.Functions.Settings:DefaultCustomBarTextures()
		end
	}))

	-- Pet Cast Bar. The player Cast Bar's model and render on the "pet" unit, whose cast values are plain,
	-- and only offered to the specs that can hold a pet.
	self:Register(TRB.Classes.BarTypeDefinition:New({
		key = "petCastbar",
		displayName = L["ResourcePetCastbar"],
		isMultiNode = false,
		maxNodes = 1,
		hasSameColor = false,
		minMaxMode = "custom",
		hasSpacing = false,
		hasThresholds = false,
		colorCurveType = nil,
		visibilityKey = "petCastbar",
		isCastbar = true,
		isSelfDriven = true,
		defaultDimensionsFunc = function(classic)
			return TRB.Functions.Settings:DefaultPetCastbarBarSettings(classic)
		end,
		defaultColorsFunc = function()
			return TRB.Functions.Settings:DefaultPetCastbarBarColors()
		end,
		defaultTexturesFunc = function()
			return TRB.Functions.Settings:DefaultCustomBarTextures()
		end
	}))

	-- Totems bar: one node per totem slot, filled from the slot's engine duration, which stays drawable while it is
	-- secret. With totemElements, the slots are the four elements, shown in Blizzard's order and reorderable.
	local totemElements = TRB.Flavor.totemElements and {
		{ key = "earth", displayName = L["TotemElementEarth"] },
		{ key = "fire", displayName = L["TotemElementFire"] },
		{ key = "water", displayName = L["TotemElementWater"] },
		{ key = "air", displayName = L["TotemElementAir"] },
	} or nil
	-- Otherwise the client's slots, up to eight. At least four, so the bar always has room for its fewest visible nodes.
	local totemSlots = TRB.Flavor.totemElements and 4 or math.max(math.min(GetNumTotemSlots() or 0, 8), 4)
	self:Register(TRB.Classes.BarTypeDefinition:New({
		key = "totems",
		displayName = L["ResourceTotems"],
		isMultiNode = true,
		maxNodes = totemSlots,
		hasSameColor = false,
		minMaxMode = "custom",
		hasSpacing = true,
		hasThresholds = false,
		hasCustomThresholds = false,
		colorCurveType = nil,
		nodeColors = totemElements,
		hasOrdering = totemElements ~= nil,
		orderUpTooltip = L["TotemElementMoveUp"],
		orderDownTooltip = L["TotemElementMoveDown"],
		visibilityKey = "totems",
		timerDrivenFill = true,
		endCapMode = "all",
		onLayout = function(group, groupSettings, colors)
			TRB.Functions.Totems:LayoutGroup(group, groupSettings, colors)
		end,
		defaultDimensionsFunc = function(classic)
			return TRB.Functions.Settings:DefaultTotemBarSettings(classic)
		end,
		defaultColorsFunc = function()
			return TRB.Functions.Settings:DefaultTotemBarColors()
		end,
		defaultTexturesFunc = function()
			return TRB.Functions.Settings:DefaultCustomBarTextures()
		end
	}))
end
