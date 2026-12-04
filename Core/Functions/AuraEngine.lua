local _, TRB = ...
TRB.Functions = TRB.Functions or {}
TRB.Functions.AuraEngine = {}

local AuraEngine = TRB.Functions.AuraEngine

-- An aura's remaining duration is secret and cannot be read or handed to a timer from addon code. An
-- aura button may hold one, so a bar borrows an invisible button and lets the engine write the fill.
local BUTTON_TEMPLATE = "TwintopAuraEngineButtonTemplate"
local CONTAINER_TEMPLATE = "CustomAuraContainerTemplate"

-- Where the client can't create an aura container in combat, it waits for the next combat drop.
local combatCreateAllowed = TRB.Flavor.auraContainersInCombat

-- A button's art is painted inside its initialize window only, so a changed look needs a new button and
-- therefore a new container. Containers are cached per look and swapped back in when that look returns.
local MAX_CONTAINERS_PER_NODE = 32 -- Frames are never reclaimed, so a churning caller degrades instead of leaking

---@class TRB.AuraEngineAppearance
---@field texture string|integer?
---@field rotates boolean
---@field orientation string
---@field reverse boolean
---@field r number
---@field g number
---@field b number
---@field a number
---@field gradient1 string?
---@field gradient2 string?
---@field gradientDirection string?
---@field border number

---@class TRB.AuraEngineContainer
---@field frame table # The aura container itself
---@field key string # This container's one slot key
---@field signature string
---@field unit string
---@field filter string
---@field appearance TRB.AuraEngineAppearance # The look this container's button was painted with
---@field appearanceVersion integer? # The node's appearanceVersion when that look last matched its fill
---@field active boolean # False while parked: hidden, disabled and filtered to match nothing
---@field fillBar StatusBar? # The button's own bar, set once its initialize window has run
---@field fillTexture Texture? # The engine bar's texture object, needed to paint gradients
---@field wireError string? # Why the initialize window could not bind, e.g. a template that never registered
---@field hasText boolean # Built with a countdown bound; fixed for the container's life
---@field text FontString? # The button's countdown, set once its initialize window has run
---@field textMover Frame? # Ours, which the countdown is anchored to so it can move after the window closes
---@field textVersion integer? # The style version last positioned
---@field styledVersion integer? # The style version last painted; behind textVersion while combat forbids painting
---@field textError string? # Why the countdown could not bind
---@field textPoint string? # The anchor point the countdown was bound with

---@class TRB.AuraEngineRecord
---@field ids table<integer, integer?> # Candidate spell IDs, indices 1..idCount
---@field idCount integer
---@field containers table<string, TRB.AuraEngineContainer> # Cached one per look
---@field containerCount integer
---@field active TRB.AuraEngineContainer?
---@field capped boolean? # Budget spent, so the bar is stuck on the look it last built
---@field textStyle TRB.AuraEngineTextStyle? # The countdown the node wants, nil for none

---The engine-drawn countdown's look. Bump `version` on any change; the engine compares nothing else.
---@class TRB.AuraEngineTextStyle
---@field version integer
---@field source table? # The bar text entry the style was read from, when one was
---@field point string # Anchor point, on both the text and the bar
---@field x number
---@field y number
---@field justifyH string
---@field font string # Font file path
---@field fallbackFont string
---@field size number
---@field flags string
---@field color string # AARRGGBB
---@field shadowColor string? # AARRGGBB, nil for no shadow
---@field shadowX number?
---@field shadowY number?

---@type table<TRB.Classes.BarNode, TRB.AuraEngineRecord>
local records = {}
local slotSequence = 0
local unavailable = false
local addOnRequested = false

-- Read into a shared table every update so the steady-state compare allocates nothing.
local scratchAppearance = {}

---@param node TRB.Classes.BarNode
---@return string|integer|nil
local function SourceTexturePath(node)
	local texture = node.frame:GetStatusBarTexture()
	if texture == nil or texture.GetTexture == nil then
		return nil
	end
	return texture:GetTexture()
end

---The node's current gradient, or nil while its fill is flat.
---@param node TRB.Classes.BarNode
---@return table?
local function SourceGradient(node)
	if not node.gradientActive then
		return nil
	end
	return TRB.Data.cache.colors.gradient[node.gradientKey]
end

---Everything about the node's fill that the engine bakes in when its button is built.
---@param node TRB.Classes.BarNode
---@param into TRB.AuraEngineAppearance
---@return TRB.AuraEngineAppearance
local function ReadAppearance(node, into)
	local frame = node.frame
	local gradient = SourceGradient(node)

	into.texture = SourceTexturePath(node)
	into.rotates = TRB.Functions.Bar:IsVerticalFill(node.fillDirection or "leftRight") and true or false
	into.orientation = frame:GetOrientation()
	into.reverse = frame:GetReverseFill() and true or false
	into.r, into.g, into.b, into.a = frame:GetStatusBarColor()
	into.gradient1 = gradient and gradient.color1 or nil
	into.gradient2 = gradient and gradient.color2 or nil
	into.gradientDirection = gradient and gradient.direction or nil
	into.border = node.border or 0
	return into
end

---@param a TRB.AuraEngineAppearance
---@param b TRB.AuraEngineAppearance
---@return boolean
local function AppearanceEquals(a, b)
	return a.texture == b.texture and a.rotates == b.rotates and a.orientation == b.orientation
		and a.reverse == b.reverse and a.r == b.r and a.g == b.g and a.b == b.b and a.a == b.a
		and a.gradient1 == b.gradient1 and a.gradient2 == b.gradient2
		and a.gradientDirection == b.gradientDirection and a.border == b.border
end

---@param appearance TRB.AuraEngineAppearance
---@return TRB.AuraEngineAppearance
local function CopyAppearance(appearance)
	local copy = {}
	for field, value in pairs(appearance) do
		copy[field] = value
	end
	return copy
end

---Cache key for a container: two nodes wanting the same look can never share one, but one node
---returning to a look it has already built always can.
---@param unit string
---@param filter string
---@param appearance TRB.AuraEngineAppearance
---@return string
---@param hasText boolean
local function SignatureOf(unit, filter, appearance, hasText)
	-- Tilde-separated, not pipe: the signature is printed to chat, where "|H" opens a hyperlink escape.
	return string.format("%s~%s~%s~%s~%s~%s~%.4f~%.4f~%.4f~%.4f~%s~%s~%s~%.2f~%s",
		unit, filter, tostring(appearance.texture), tostring(appearance.rotates),
		tostring(appearance.orientation), tostring(appearance.reverse),
		appearance.r or 1, appearance.g or 1, appearance.b or 1, appearance.a or 1,
		tostring(appearance.gradient1), tostring(appearance.gradient2),
		tostring(appearance.gradientDirection), appearance.border or 0, hasText and "text" or "")
end

---The engine bar's fill texture, needed to paint gradients. Fetched through pcall because the button's
---regions are access-constrained: a blocked read simply costs gradients, not the whole mirror.
---@param entry TRB.AuraEngineContainer
---@param fillBar StatusBar
---@return Texture?
local function EngineFillTexture(entry, fillBar)
	if entry.fillTexture == nil then
		local ok, texture = pcall(fillBar.GetStatusBarTexture, fillBar)
		if ok then
			entry.fillTexture = texture
		end
	end
	return entry.fillTexture
end

---Repaints the engine fill's gradient to match the node's. Mirrors BarNode:SetColorGradient, including
---its vertical swap, so the two bars can never disagree on which end each color sits at.
---@param entry TRB.AuraEngineContainer
---@param fillBar StatusBar
---@param appearance TRB.AuraEngineAppearance
local function MirrorGradient(entry, fillBar, appearance)
	local texture = EngineFillTexture(entry, fillBar)
	if texture == nil then
		return
	end

	local Color = TRB.Functions.Color
	local r1, g1, b1, a1 = Color:GetRGBAFromString(appearance.gradient1, true)
	local r2, g2, b2, a2 = Color:GetRGBAFromString(appearance.gradient2, true)
	local apiDirection = appearance.gradientDirection == "vertical" and "VERTICAL" or "HORIZONTAL"
	local minColor = CreateColor(r1, g1, b1, a1)
	local maxColor = CreateColor(r2, g2, b2, a2)
	if apiDirection == "VERTICAL" then
		minColor, maxColor = maxColor, minColor
	end
	pcall(texture.SetGradient, texture, apiDirection, minColor, maxColor)
end

---Paints the recorded look onto the engine fill. Init-window only: every setter on the button's
---regions is forbidden once it returns, so this is the single chance to paint.
---@param entry TRB.AuraEngineContainer
---@param fillBar StatusBar
local function PaintAppearance(entry, fillBar)
	local appearance = entry.appearance

	if appearance.texture ~= nil then
		fillBar:SetStatusBarTexture(appearance.texture)
	end
	entry.fillTexture = nil

	fillBar:SetRotatesTexture(appearance.rotates)
	fillBar:SetOrientation(appearance.orientation)
	fillBar:SetReverseFill(appearance.reverse)
	fillBar:SetStatusBarColor(appearance.r, appearance.g, appearance.b, appearance.a)

	-- A gradient forces the node's own bar color to white and puts the real colors on its fill texture,
	-- so copying the bar color alone would paint the engine fill white.
	if appearance.gradient1 ~= nil then
		MirrorGradient(entry, fillBar, appearance)
	end
end

---Moves a countdown to its style's spot. The mover is ours, so this is legal in combat.
---@param node TRB.Classes.BarNode
---@param entry TRB.AuraEngineContainer
---@param style TRB.AuraEngineTextStyle
local function PositionText(node, entry, style)
	local mover = entry.textMover
	if mover == nil then
		return
	end
	mover:ClearAllPoints()
	mover:SetPoint(style.point, node.frame, style.point, style.x, style.y)
	entry.textVersion = style.version
end

---@param text FontString
---@param style TRB.AuraEngineTextStyle
local function PaintTextStyle(text, style)
	if not text:SetFont(style.font, style.size, style.flags) then
		text:SetFont(style.fallbackFont, style.size, style.flags)
	end
	text:SetJustifyH(style.justifyH)
	text:SetTextColor(TRB.Functions.Color:GetRGBAFromString(style.color, true))
	if style.shadowColor ~= nil then
		text:SetShadowColor(TRB.Functions.Color:GetRGBAFromString(style.shadowColor, true))
		text:SetShadowOffset(style.shadowX or 1, style.shadowY or -1)
	else
		text:SetShadowColor(0, 0, 0, 0)
		text:SetShadowOffset(0, 0)
	end
end

---Paints a countdown's font and colors. The client forbids this in combat, so a refusal waits for combat to end.
---@param entry TRB.AuraEngineContainer
---@param style TRB.AuraEngineTextStyle
local function StyleText(entry, style)
	if entry.text ~= nil and pcall(PaintTextStyle, entry.text, style) then
		entry.styledVersion = style.version
	end
end

---Binds the button's countdown. Initialize window only, like the fill.
---@param button table
---@param node TRB.Classes.BarNode
---@param entry TRB.AuraEngineContainer
---@param fillBar StatusBar
local function BindText(button, node, entry, fillBar)
	entry.textError = nil
	local holder = button.TextHolder
	local text = holder ~= nil and holder.Text or nil
	if text == nil or button.SetDurationText == nil then
		entry.textError = string.format("Text=%s SetDurationText=%s", tostring(text ~= nil), tostring(button.SetDurationText ~= nil))
		return
	end

	if entry.textMover == nil then
		entry.textMover = CreateFrame("Frame", nil, node.frame)
		entry.textMover:SetSize(1, 1)
	end
	local record = records[node]
	local style = record ~= nil and record.textStyle or nil
	local point = style ~= nil and style.point or "CENTER"
	local ok, err = pcall(function()
		holder:SetFrameLevel(fillBar:GetFrameLevel() + 1)
		text:ClearAllPoints()
		-- To a frame of ours, so the text can move after this window closes.
		text:SetPoint(point, entry.textMover, point, 0, 0)
		button:SetDurationText(text, { textFormatter = TRB.Functions.BarText:GetTimerFormatter() })
	end)
	if not ok then
		entry.textError = tostring(err)
		return
	end
	entry.text = text
	entry.textPoint = point
	entry.styledVersion = nil
	if style ~= nil then
		PositionText(node, entry, style)
		StyleText(entry, style)
	end
end

---Binds the button's own fill bar over the node. Only legal inside the slot's initialize window: the
---button and its regions become access-constrained the moment it returns.
---@param button table
---@param node TRB.Classes.BarNode
---@param entry TRB.AuraEngineContainer
local function WireButton(button, node, entry)
	entry.wireError = nil

	local fillBar = button.FillBar
	if fillBar == nil or button.SetDurationBar == nil then
		-- Almost always a template that failed to register: the engine still builds a button, just
		-- without our regions on it.
		entry.wireError = string.format("FillBar=%s SetDurationBar=%s", tostring(fillBar ~= nil),
			tostring(button.SetDurationBar ~= nil))
		node.engineDriven = nil
		return
	end

	-- Inset by the border instead of spanning the frame like the node's own fill: a child frame draws
	-- over every layer of its parent, so nothing else can keep the backdrop's border visible.
	local border = entry.appearance.border
	button:ClearAllPoints()
	button:SetPoint("TOPLEFT", node.frame, "TOPLEFT", border, -border)
	button:SetPoint("BOTTOMRIGHT", node.frame, "BOTTOMRIGHT", -border, border)
	button:SetFrameLevel(node.frame:GetFrameLevel() + 1)
	button:EnableMouse(false)

	button:SetDurationBar(fillBar, {
		interpolation = Enum.StatusBarInterpolation.Immediate,
		direction = Enum.StatusBarTimerDirection.RemainingTime,
	})

	-- The engine drives the value normalized, so the range is fixed and only the art is ours.
	fillBar:SetMinMaxValues(0, 1)
	fillBar:ClearAllPoints()
	fillBar:SetAllPoints(button)

	entry.fillBar = fillBar
	PaintAppearance(entry, fillBar)
	fillBar:Show()

	if entry.hasText then
		BindText(button, node, entry, fillBar)
	end
end

---@param record TRB.AuraEngineRecord
---@return table
local function BuildSpellIdSet(record)
	local spellIds = {}
	for index = 1, record.idCount do
		local spellId = record.ids[index]
		if spellId ~= nil then
			spellIds[spellId] = true
		end
	end
	return spellIds
end

---@param entry TRB.AuraEngineContainer
---@param spellIds table
local function PushCandidateFilters(entry, spellIds)
	entry.frame:SetAuraSlotCandidateFilters(entry.key, { includeSpellIDs = spellIds })
	if entry.frame.UpdateAllAuras ~= nil then
		entry.frame:UpdateAllAuras()
	end
end

---Parks a container so its button stops drawing. There is no unregister call, so the slot is filtered
---down to a spell ID nothing matches on top of hiding and disabling the container itself.
---@param entry TRB.AuraEngineContainer
local function Deactivate(entry)
	if not entry.active then
		return
	end
	entry.active = false

	PushCandidateFilters(entry, { [0] = true })
	entry.frame:SetEnabled(false)
	entry.frame:Hide()
end

---Brings a container back, pushing the current IDs since they may have moved while it was parked.
---@param record TRB.AuraEngineRecord
---@param entry TRB.AuraEngineContainer
local function Activate(record, entry)
	entry.frame:Show()
	entry.frame:SetEnabled(true)
	entry.active = true

	-- Shown and enabled first so the button is acquired, and its initialize window runs, against a
	-- container that is already live.
	PushCandidateFilters(entry, BuildSpellIdSet(record))
end

---Builds a container and its one slot, parked, for the caller to activate.
---@param node TRB.Classes.BarNode
---@param record TRB.AuraEngineRecord
---@param unit string
---@param filter string
---@param signature string
---@param appearance TRB.AuraEngineAppearance
---@return TRB.AuraEngineContainer?
local function CreateContainer(node, record, unit, filter, signature, appearance, hasText)
	if InCombatLockdown() and not combatCreateAllowed then
		return nil
	end

	if not addOnRequested then
		addOnRequested = true
		if C_AddOns ~= nil and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
			pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
		end
	end

	local created, frame = pcall(CreateFrame, "AuraContainer", nil, node.frame, CONTAINER_TEMPLATE)
	if not created or frame == nil or type(frame.AddAuraSlot) ~= "function" then
		unavailable = true
		return nil
	end

	frame:SetUnit(unit)
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", node.frame, "CENTER", 0, 0)
	frame:SetSize(1, 1)
	-- Parented to the bar so it inherits every hide path the bar has.
	frame:SetEnabled(false)
	frame:Hide()

	slotSequence = slotSequence + 1
	---@type TRB.AuraEngineContainer
	local entry = {
		frame = frame,
		key = "twintopAuraEngine" .. slotSequence,
		signature = signature,
		unit = unit,
		filter = filter,
		appearance = CopyAppearance(appearance),
		active = false,
		hasText = hasText,
	}

	frame:AddAuraSlot(entry.key, filter, {
		candidateFilters = { includeSpellIDs = { [0] = true } },
		templateNames = { BUTTON_TEMPLATE },
		initializeFrame = function(button)
			WireButton(button, node, entry)
		end,
	})

	record.containers[signature] = entry
	record.containerCount = record.containerCount + 1
	return entry
end

---@param record TRB.AuraEngineRecord
---@return boolean
local function SameIds(record, ...)
	local count = select("#", ...)
	if record.idCount ~= count then
		return false
	end
	for index = 1, count do
		if record.ids[index] ~= select(index, ...) then
			return false
		end
	end
	return true
end

---@param record TRB.AuraEngineRecord
local function StoreIds(record, ...)
	local previousCount = record.idCount
	local count = select("#", ...)
	for index = 1, count do
		record.ids[index] = select(index, ...)
	end
	for index = count + 1, previousCount do
		record.ids[index] = nil
	end
	record.idCount = count
end

---False once the aura container intrinsic has been proven missing on this client.
---@return boolean
function AuraEngine:IsAvailable()
	return not unavailable
end

---Hands a bar node's fill to the aura engine, which owns the duration and writes the fill itself.
---Safe to call every frame: an unchanged binding costs a handful of compares and allocates nothing.
---@param node TRB.Classes.BarNode
---@param unit string # Unit the aura lands on
---@param filter string # Aura filter, e.g. "HELPFUL"
---@param ... integer|nil # Candidate spell IDs the aura can land under; nils are skipped
---@return boolean driving # False means the caller must paint the fill itself
function AuraEngine:Attach(node, unit, filter, ...)
	if node == nil or unavailable then
		return false
	end

	local record = records[node]
	if record == nil then
		record = { ids = {}, idCount = 0, containers = {}, containerCount = 0 }
		records[node] = record
	end

	local active = record.active
	local appearance = nil
	local unchanged = false
	local style = record.textStyle
	-- The countdown's anchor point is set in the initialize window, so a new point needs a new button too.
	local hasText = style ~= nil
	if active ~= nil and active.unit == unit and active.filter == filter and active.hasText == hasText
		and (style == nil or active.textPoint == nil or active.textPoint == style.point) then
		-- The node's fill setters bump its version, so a match skips reading the look back off the widgets.
		unchanged = active.appearanceVersion == node.appearanceVersion
		if not unchanged then
			appearance = ReadAppearance(node, scratchAppearance)
			unchanged = AppearanceEquals(active.appearance, appearance)
			if unchanged then
				active.appearanceVersion = node.appearanceVersion
			end
		end
	end

	if unchanged and active ~= nil then
		if not SameIds(record, ...) then
			-- Candidate filters are data-only, so a changed ID set never needs a new container.
			StoreIds(record, ...)
			PushCandidateFilters(active, BuildSpellIdSet(record))
		end
		if style ~= nil then
			if active.textVersion ~= style.version then
				PositionText(node, active, style)
			end
			if active.styledVersion ~= style.version then
				StyleText(active, style)
			end
		end
		return active.wireError == nil
	end

	appearance = appearance or ReadAppearance(node, scratchAppearance)
	StoreIds(record, ...)

	local signature = SignatureOf(unit, filter, appearance, hasText) .. (style ~= nil and style.point or "")
	local entry = record.containers[signature]
	if entry == nil then
		if record.containerCount >= MAX_CONTAINERS_PER_NODE then
			-- Out of budget: keep whatever is drawing rather than leaking frames we cannot reclaim.
			record.capped = true
			return active ~= nil and active.wireError == nil
		end

		entry = CreateContainer(node, record, unit, filter, signature, appearance, hasText)
		if entry == nil then
			-- Combat lockdown on an older build; the mismatch stands so the next update retries.
			return active ~= nil and active.wireError == nil
		end
	end

	if active ~= nil and active ~= entry then
		Deactivate(active)
	end
	record.active = entry
	entry.appearanceVersion = node.appearanceVersion
	node.engineDriven = true
	Activate(record, entry)
	if style ~= nil and entry.text ~= nil then
		PositionText(node, entry, style)
		StyleText(entry, style)
	end

	-- Nothing writes the node's own fill once the engine owns the bar, so empty it here or whatever it
	-- last held shows through while the aura is down.
	node:SetMinMax(0, 1)
	node:SetValue(0)
	-- The engine's fill can't carry the end cap, so this takes it down, or back up after a failed wire.
	local endCapSlot = node.overlaySlots.endCap
	if endCapSlot ~= nil then
		endCapSlot:ReanchorEndCap()
	end
	return entry.wireError == nil
end

---Sets, or with nil removes, the countdown the engine draws on a node. Takes effect at the node's next Attach.
---@param node TRB.Classes.BarNode
---@param style TRB.AuraEngineTextStyle?
function AuraEngine:SetText(node, style)
	local record = records[node]
	if record == nil then
		if style == nil then
			return
		end
		record = { ids = {}, idCount = 0, containers = {}, containerCount = 0 }
		records[node] = record
	end
	record.textStyle = style
end

---True when the node's countdown is bound and drawing.
---@param node TRB.Classes.BarNode
---@return boolean
function AuraEngine:HasText(node)
	local record = records[node]
	local active = record ~= nil and record.active or nil
	return active ~= nil and active.text ~= nil
end

-- Paints the styles combat refused.
local styleFrame = CreateFrame("Frame")
styleFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
styleFrame:SetScript("OnEvent", function()
	for _, record in pairs(records) do
		local active, style = record.active, record.textStyle
		if active ~= nil and style ~= nil and active.styledVersion ~= style.version then
			StyleText(active, style)
		end
	end
end)

---SPIKE (12.2): gives every attached node a countdown at an offset and size, until the options drive SetText.
---@param x number
---@param y number
---@param size number
function AuraEngine:SpikeText(x, y, size)
	local count = 0
	for node, record in pairs(records) do
		count = count + 1
		local version = record.textStyle ~= nil and record.textStyle.version + 1 or 1
		self:SetText(node, {
			version = version,
			point = "CENTER",
			x = x,
			y = y,
			justifyH = "CENTER",
			font = TRB.Data.constants.defaultSettings.fonts.fontFace,
			fallbackFont = TRB.Data.constants.defaultSettings.fonts.fontFace,
			size = size,
			flags = "OUTLINE",
			color = "FFFFCC00",
		})
	end
	print(string.format("|cFFFF8800TRB AuraEngine:|r countdown set on %d nodes at %d, %d, size %d", count, x, y, size))
end

---Re-reads a driven node's look after its fill was repainted, so the engine's fill takes the new color this frame.
---@param node TRB.Classes.BarNode
function AuraEngine:Reattach(node)
	local record = records[node]
	local active = record ~= nil and record.active or nil
	if active == nil or active.appearanceVersion == node.appearanceVersion then
		return
	end
	self:Attach(node, active.unit, active.filter, unpack(record.ids, 1, record.idCount))
end

---Doubles pipes so a texture path can never open an escape sequence. An unterminated "|H" wedges the
---chat renderer on every redraw, and the message survives in history, so the hang outlives a reload.
---@param text string
---@return string
local function EscapeForChat(text)
	return (text:gsub("|", "||"))
end

---Reports each node's binding state. Reached from `/trb auraengine`.
function AuraEngine:PrintDiagnostics()
	local prefix = "|cFFFF8800TRB AuraEngine:|r "
	-- The template is the usual suspect when nothing wires: a malformed XML leaves it unregistered and
	-- the engine hands back a bare button.
	local templateOk, templateInfo = pcall(function()
		return C_XMLUtil ~= nil and C_XMLUtil.GetTemplateInfo ~= nil and C_XMLUtil.GetTemplateInfo(BUTTON_TEMPLATE)
	end)
	print(prefix .. string.format("available=%s template=%s", tostring(not unavailable),
		templateOk and tostring(templateInfo ~= nil and templateInfo ~= false) or "unknown"))

	local count = 0
	for node, record in pairs(records) do
		count = count + 1
		local active = record.active
		print(prefix .. string.format("  %s containers=%d/%d%s wired=%s%s", node.name,
			record.containerCount, MAX_CONTAINERS_PER_NODE,
			record.capped and " CAPPED" or "",
			tostring(active ~= nil and active.fillBar ~= nil),
			active ~= nil and active.wireError ~= nil and (" NOT WIRED(" .. EscapeForChat(active.wireError) .. ")") or ""))
		if active ~= nil then
			print(prefix .. "    look=" .. EscapeForChat(active.signature))
			if active.hasText then
				print(prefix .. string.format("    countdown bound=%s styled=%s%s", tostring(active.text ~= nil),
					tostring(record.textStyle ~= nil and active.styledVersion == record.textStyle.version),
					active.textError ~= nil and (" ERROR(" .. EscapeForChat(active.textError) .. ")") or ""))
			end
		end
	end

	if count == 0 then
		print(prefix .. "No nodes attached.")
	end
end

---Hands a node's fill back to its own writes but keeps its parked containers, so a later Attach reuses them rather
---than building more. For a node that moves between the engine and value writes.
---@param node TRB.Classes.BarNode
function AuraEngine:Park(node)
	local record = records[node]
	if record == nil or record.active == nil then
		return
	end
	Deactivate(record.active)
	record.active = nil
	node.engineDriven = nil
	local endCapSlot = node.overlaySlots.endCap
	if endCapSlot ~= nil then
		endCapSlot:ReanchorEndCap()
	end
end

---Releases the node's binding so its own fill takes over again.
---@param node TRB.Classes.BarNode
function AuraEngine:Detach(node)
	local record = records[node]
	if record == nil then
		return
	end

	for _, entry in pairs(record.containers) do
		Deactivate(entry)
	end

	record.active = nil
	node.engineDriven = nil
	records[node] = nil
	-- Geometry passes skip the cap while the engine owns the node, so its anchors may be stale.
	local endCapSlot = node.overlaySlots.endCap
	if endCapSlot ~= nil then
		endCapSlot:ReanchorEndCap()
	end
end
