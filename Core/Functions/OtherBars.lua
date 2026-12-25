local _, TRB = ...
TRB.Functions = TRB.Functions or {}
TRB.Functions.OtherBars = {}

--[[
	Functions.OtherBars: render + event bridge for the all-spec timer bars on the "Other Bars" screen.

	Two kinds live here, sharing one updater and one visibility model:

	  * Global Cooldown -- the fill is bound to the DurationObject for Blizzard's dummy GCD spell (TRB.Flavor.gcdSpellId)
	    via StatusBar:SetTimerDuration, so it animates natively even when the cooldown values are secret.
	    The cooldown API is read only on events that start a GCD or end one early; never polled.

	  * Fatigue / Breath / Feign Death -- the three mirror timers Blizzard groups under Edit Mode's
	    "Duration Bars". GetMirrorTimerInfo / GetMirrorTimerProgress are not secret, so these fill from
	    plain numbers. Pause falls out for free: a paused timer stops advancing its progress.

	  * Main Hand / Off Hand / Ranged Swing -- filled by hand from PLAYER_SWING's plain length, or else from the combat
	    log and the player's casts at the weapon's speed. Off Hand and Ranged only show while their slot holds a weapon.

	  * Five Second Rule -- the pause in mana regen after a mana spend, filled by hand. No API reports it, and the
	    player's mana can be secret, so a spend is a finished cast or started channel of a spell that costs mana.

	Like the cast bars these are NOT in BarVisibility:ProcessBars, so the updater re-asserts
	alpha/visibility while a bar is on screen to self-heal after render transitions.
]]

-- Blizzard's dummy GCD spell. Its cooldown is the global cooldown; no real spell's cooldown may be read.
local GCD_SPELL_ID = TRB.Flavor.gcdSpellId

-- Bar key -> kind + (for mirror timers) the timer name GetMirrorTimerInfo reports. The four timer names
-- are the ones in Blizzard's own MirrorTimerAtlas.
local BARS = {
	{ key = "gcd", kind = "gcd" },
	{ key = "fatigue", kind = "mirror", timerName = "EXHAUSTION" },
	{ key = "breath", kind = "mirror", timerName = "BREATH" },
	{ key = "feignDeath", kind = "mirror", timerName = "FEIGNDEATH" },
}
-- Swing bars lead, matching the tab order; `speedIndex` picks the UnitAttackSpeed return. Unarmed swings count.
if TRB.Flavor.swingTimers then
	local swingEntries = {
		{ key = "mainHandSwing", kind = "swing", hand = "MainHand", slot = INVSLOT_MAINHAND, speedIndex = 1 },
		{ key = "offHandSwing", kind = "swing", hand = "OffHand", slot = INVSLOT_OFFHAND, speedIndex = 2, requiresWeapon = true },
		{ key = "rangedSwing", kind = "swing", hand = "Ranged", slot = INVSLOT_RANGED, speedIndex = 3, requiresWeapon = true, heldByMovement = true, ranged = true },
	}
	for index, entry in ipairs(swingEntries) do
		-- PLAYER_SWING names the hand, and Blizzard's bar for it can be hidden, only with Blizzard's swing timer.
		if TRB.Flavor.blizzardSwingTimer then
			entry.swingType = Enum.PlayerSwingType[entry.hand]
			entry.blizzardFrame = "SwingTimer" .. entry.hand .. "Frame"
		end
		table.insert(BARS, index, entry)
	end
end
if TRB.Flavor.fiveSecondRule ~= nil then
	for index, b in ipairs(BARS) do
		if b.key == "gcd" then
			table.insert(BARS, index + 1, { key = "fiveSecondRule", kind = "fiveSecondRule" })
			break
		end
	end
end
local BAR_BY_TIMER_NAME = {}
local BAR_BY_SWING_TYPE = {}
local BAR_BY_KEY = {}
local SWING_SLOTS = {}
for _, b in ipairs(BARS) do
	BAR_BY_KEY[b.key] = b
	if b.timerName ~= nil then
		BAR_BY_TIMER_NAME[b.timerName] = b
	end
	if b.kind == "swing" then
		if b.swingType ~= nil then
			BAR_BY_SWING_TYPE[b.swingType] = b
		end
		SWING_SLOTS[b.slot] = true
	end
end

-- Blizzard exposes three pooled mirror timer frames; GetMirrorTimerInfo indexes the same range.
local MIRROR_TIMER_COUNT = 3

-- Per-bar live state. `active` drives the updater and holds only running timers' keys; mirror bars also carry their scale
-- (max value in seconds) so the node's min/max is set once per timer rather than every frame.
---@type table<string, true?>
local active = {}
local mirrorMax = {}
-- The DurationObject currently bound to the GCD node, or nil.
local gcdDuration = nil
-- GetTime() the running GCD is expected to end. Its length is known at the start, so this is the stop
-- signal -- no per-frame read of the cooldown API.
local gcdExpiry = nil
-- Post-timer fade timers keyed by bar key: GetTime() when the fade began, or nil when not fading.
local fadeStart = {}
-- Bars force-hidden (In Vehicle / Dead) mid-timer, so clearing the condition rebinds the native fill.
local forceHidden = {}
-- Per-bar cache of the last throttle tick's resolved idle alpha, so between-tick frames can self-heal an
-- Always Show bar without re-resolving settings. nil means nothing was resting visible at the last tick.
local cachedIdleAlpha = {}
-- Per-bar cache of the last throttle tick's resolved visibility table, reused by the between-tick frames
-- (fade interpolation, mirror fill) so settings are resolved at 20Hz rather than every frame.
local cachedVisibility = {}
-- Same for the bar settings, which the swing fill reads its direction from between ticks.
local cachedBarSettings = {}
-- Swing bars: GetTime() the running swing started and its length in seconds.
local swingStart = {}
local swingLength = {}
-- Swing bars: whether the bar's slot holds a weapon, or nil until first asked.
local weaponEquipped = {}
-- Ranged shots only fire after standing still this long.
local RANGED_SETTLE_TIME = 0.5
-- Movement state, tracked only while the Ranged Swing bar is enabled.
local isMoving = false
local stoppedMovingAt = nil
-- When the latest ranged swing ends; kept past the swing while movement still holds the shot.
local rangedSwingEnd = nil
-- Whether a late ranged shot keeps its bar up (held colors or the Held by Movement condition), cached when settings change.
local rangedHoldsPastEnd = false
-- Swing bars kept up, emptied, after their swing ended because movement still holds the shot.
local swingHeldPastEnd = {}
-- Five Second Rule: GetTime() the regen pause ends, or nil. The bar only goes active once inside its Show Below window.
local fsrExpiry = nil
-- TEMPORARY DIAGNOSTIC (/trb otherbars): echo every GCD start/stop decision to chat.
local echoGcd = false
local function GcdEcho(fmt, ...)
	if echoGcd then
		print("|cFFFF8800TRB GCD:|r " .. string.format(fmt, ...))
	end
end

local updaterFrame = CreateFrame("Frame")
updaterFrame:Hide()

-- 20Hz throttle for the expensive per-bar work (settings resolution + colors), matching the cast bars.
-- The GCD's native fill animates on its own between ticks; the mirror bars' SetValue runs every frame
-- since GetMirrorTimerProgress is a cheap, non-secret read.
local UPDATER_THROTTLE = 0.05
local updaterSinceLastUpdate = UPDATER_THROTTLE

local function ForceThrottleTick()
	updaterSinceLastUpdate = UPDATER_THROTTLE
end

---Returns the composed active display settings, or nil.
local function GetActiveSettings()
	return TRB.Functions.Class:GetActiveDisplaySettings()
end

---Returns the bar settings / colors / visibility for a bar key from composed settings.
---@param barKey string
---@return table? barSettings, table? colors, table? visibility
local function GetBarConfig(barKey)
	local settings = GetActiveSettings()
	if settings == nil then
		return nil, nil, nil
	end
	local barSettings = settings.bars and settings.bars[barKey]
	local colors = settings.colors and settings.colors.bars and settings.colors.bars[barKey]
	local visibility = settings.displayBar and settings.displayBar[barKey]
	return barSettings, colors, visibility
end

---Whether the bar is enabled at all: not Never Show, and Always Show or some show condition is ticked.
---@param visibility table?
---@return boolean
local function IsEnabled(visibility)
	if visibility == nil or visibility.neverShow == true then
		return false
	end
	if visibility.alwaysShow == true then
		return true
	end
	local conditions = visibility.conditions
	if conditions == nil then
		return true
	end
	for _, ticked in pairs(conditions) do
		if ticked == true then
			return true
		end
	end
	return false
end

---Public wrapper over IsEnabled. Layout consults this to collapse a disabled bar's reserved space.
---@param visibility table?
---@return boolean
function TRB.Functions.OtherBars:IsEnabled(visibility)
	return IsEnabled(visibility)
end

---Whether an inventory slot holds a weapon. Shields, held-in-off-hand items, and relics do not count.
---@param slot integer
---@return boolean
local function SlotHoldsWeapon(slot)
	local itemId = GetInventoryItemID("player", slot)
	if itemId == nil then
		return false
	end
	return select(6, C_Item.GetItemInfoInstant(itemId)) == Enum.ItemClass.Weapon
end

---Whether a swing bar's slot holds a weapon, cached until the equipment changes.
---@param entry table # The BARS entry
---@return boolean
local function HasWeapon(entry)
	if weaponEquipped[entry.key] == nil then
		weaponEquipped[entry.key] = SlotHoldsWeapon(entry.slot)
	end
	return weaponEquipped[entry.key]
end

---Whether a bar can show at all: Off Hand and Ranged need a weapon in their slot, every other bar always can.
---@param barKey string
---@return boolean
local function IsAvailable(barKey)
	local entry = BAR_BY_KEY[barKey]
	if entry == nil or not entry.requiresWeapon then
		return true
	end
	return HasWeapon(entry)
end

---Whether the Item not equipped hide condition holds: ticked, and no weapon in the bar's slot.
---@param barKey string
---@param visibility table?
---@return boolean
local function IsHiddenByMissingItem(barKey, visibility)
	local entry = BAR_BY_KEY[barKey]
	if entry == nil or entry.kind ~= "swing" or visibility == nil or visibility.hideConditions == nil
		or visibility.hideConditions.isItemMissing ~= true then
		return false
	end
	return not HasWeapon(entry)
end

-- Environment snapshot the hide conditions are evaluated against, plus the scratch entry
-- ShouldForceHideBar reads the settings from. Both are reused rather than rebuilt per bar.
local hideContext = setmetatable({}, TRB.Classes.BarVisibilityContext)
local hideContextTime = nil
local hideEntry = {}

---Returns the shared environment snapshot, refilled at most once per frame so every Other Bar shares one
---build. GetTime() is constant within a frame, which makes it an exact cache key.
---@return TRB.Classes.BarVisibilityContext
local function GetHideContext()
	local now = GetTime()
	if hideContextTime ~= now then
		TRB.Classes.BarVisibilityContext:FillFromGameState(hideContext, false)
		hideContextTime = now
	end
	return hideContext
end

---Whether a hard-hide condition currently suppresses the bar. The timer keeps running while
---force-hidden so the bar reappears mid-timer when the condition clears (mirrors the cast bars).
---@param barKey string
---@param visibility table?
---@return boolean
local function IsForceHidden(barKey, visibility)
	if visibility == nil or visibility.hideConditions == nil then
		return false
	end
	if IsHiddenByMissingItem(barKey, visibility) then
		return true
	end
	hideEntry.visibilitySettings = visibility
	return TRB.Functions.BarVisibility:ShouldForceHideBar(GetHideContext(), hideEntry)
end

---Whether Always Show or a ticked environment show condition (In Combat, In Group, ...) holds right now.
---@param visibility table
---@return boolean
local function IsShownByEnvironment(visibility)
	if visibility.alwaysShow then
		return true
	end
	local conditions = visibility.conditions
	return conditions ~= nil and TRB.Functions.BarVisibility:MatchesShowConditions(GetHideContext(), conditions)
end

---Container alpha the bar would rest at while its timer is idle, ignoring hide conditions: activeAlpha
---while Always Show or an environment condition holds, else inactiveAlpha.
---@param visibility table?
---@return number # 0..1
local function GetRestingAlpha(visibility)
	if visibility == nil or not IsEnabled(visibility) then
		return 0
	end
	if IsShownByEnvironment(visibility) then
		return ((visibility.activeAlpha) or 100) / 100
	end
	return ((visibility.inactiveAlpha) or 0) / 100
end

-- The show conditions about a bar's own timer, which the shared check of the environment ones never reads.
local TIMER_CONDITIONS = { whenActive = true, heldByMovement = true }

---Whether a bar could ever rest on screen: GetRestingAlpha is 0 without Always Show, an inactive alpha, or a ticked
---environment condition.
---@param visibility table?
---@return boolean
local function CouldRest(visibility)
	if visibility == nil or not IsEnabled(visibility) then
		return false
	end
	if visibility.alwaysShow or (visibility.inactiveAlpha or 0) > 0 then
		return true
	end
	for condition, ticked in pairs(visibility.conditions or {}) do
		if ticked and not TIMER_CONDITIONS[condition] then
			return true
		end
	end
	return false
end

-- The BARS entries CouldRest holds for, and the composed visibility settings and edit epoch that was found with.
local restingBars = { entries = {}, displayBar = nil, epoch = nil }

---@param displayBar table
---@return table[]
local function GetRestingBars(displayBar)
	local epoch = TRB.Data.editEpoch or TRB.Functions.Settings:GetEditEpoch()
	if restingBars.displayBar ~= displayBar or restingBars.epoch ~= epoch then
		restingBars.displayBar, restingBars.epoch = displayBar, epoch
		local entries = wipe(restingBars.entries)
		for _, entry in ipairs(BARS) do
			if CouldRest(displayBar[entry.key]) then
				entries[#entries + 1] = entry
			end
		end
	end
	return restingBars.entries
end

---Seconds until the ranged shot can fire: the swing's remaining time or the stand-still time, whichever is longer.
---@param now number
---@return number
local function GetRangedReadyRemaining(now)
	if rangedSwingEnd == nil then
		return 0
	end
	local settle = 0
	if isMoving then
		settle = RANGED_SETTLE_TIME
	elseif stoppedMovingAt ~= nil then
		settle = stoppedMovingAt + RANGED_SETTLE_TIME - now
	end
	return math.max(rangedSwingEnd - now, settle, 0)
end

---Whether movement is pushing a running ranged swing's shot past the swing's end.
---@param entry table # The BARS entry
---@return boolean
local function IsHeldByMovement(entry)
	local start = swingStart[entry.key]
	if not entry.heldByMovement or start == nil then
		return false
	end
	local swingEnd = start + swingLength[entry.key]
	if isMoving then
		return GetTime() + RANGED_SETTLE_TIME > swingEnd
	end
	return stoppedMovingAt ~= nil and stoppedMovingAt + RANGED_SETTLE_TIME > swingEnd
end

---Container alpha while the timer runs: activeAlpha when When Active is ticked, or Held by Movement while
---movement delays the shot, else the resting alpha.
---@param barKey string
---@param visibility table?
---@return number # 0..1
local function GetRunningAlpha(barKey, visibility)
	local conditions = visibility ~= nil and visibility.conditions or nil
	if visibility ~= nil and conditions ~= nil and (conditions.whenActive == true
		or (conditions.heldByMovement == true and IsHeldByMovement(BAR_BY_KEY[barKey]))) then
		return ((visibility.activeAlpha) or 100) / 100
	end
	return GetRestingAlpha(visibility)
end

---Whether a running timer's bar is held off screen: a hard-hide condition applies, or nothing shows it.
---@param barKey string
---@param visibility table?
---@return boolean
local function IsHeldHidden(barKey, visibility)
	return IsForceHidden(barKey, visibility) or GetRunningAlpha(barKey, visibility) <= 0
end

---Container alpha to rest at while the timer is idle, 0 while a hide condition applies or the bar is unavailable.
---@param barKey string
---@param visibility table?
---@return number # 0..1
local function GetIdleAlpha(barKey, visibility)
	if not IsAvailable(barKey) or IsForceHidden(barKey, visibility) then
		return 0
	end
	return GetRestingAlpha(visibility)
end

---Returns the bar group + single node for a bar key, or nils.
---@param barKey string
---@return TRB.Classes.BarGroup?, TRB.Classes.BarNode?
local function GetGroupNode(barKey)
	local barGroups = TRB.Frames.barGroups
	local group = barGroups and barGroups[barKey] or nil
	local node = group and group:GetNode(1) or nil
	return group, node
end

-- Bars a Color Indicator row colored or glowed on their last paint, so the paint after the row ends clears it.
local indicated = {}

---Applies the fill, border, background, and end cap colors and the Border Glows: a met Color Indicator row's where one
---targets the bar, else the configured ones.
---@param barKey string
---@param node TRB.Classes.BarNode
---@param colors table?
---@param held boolean? # Movement is delaying the ranged shot, so the held colors apply when shading is on
local function ApplyColors(barKey, node, colors, held)
	if colors == nil then
		return
	end
	local Color = TRB.Functions.Color
	local indicators = Color:GetResolvedIndicators(barKey)
	local gradients = Color:GetResolvedGradients(barKey)
	local gradientGlows = Color:GetResolvedGradientGlows(barKey)
	local isIndicated = (indicators ~= nil and next(indicators) ~= nil) or (gradients ~= nil and next(gradients) ~= nil)
		or Color:GetResolvedGlow(barKey) ~= nil or (gradientGlows ~= nil and gradientGlows.count > 0)
	local shade = held and colors.moving ~= nil and colors.moving.enabled == true
	local fill = colors.bar
	if isIndicated and indicators ~= nil and indicators.bar ~= nil then
		Color:ApplyFillColor(node, indicators.bar)
	elseif shade then
		node:SetColor(colors.moving.color)
	elseif fill ~= nil then
		if fill.gradientDirection ~= nil and fill.gradientDirection ~= "disabled" and fill.color2 ~= nil then
			node:SetColorGradient(fill.color, fill.color2, fill.gradientDirection)
		else
			node:SetColor(fill.color)
		end
	end
	local border = colors.border and colors.border.color
	local background = shade and colors.movingBackground or colors.background
	if isIndicated or indicated[barKey] then
		indicated[barKey] = isIndicated or nil
		Color:ApplyResolvedBorderOrBackground(node, barKey, "border", (indicators and indicators.border) or border)
		Color:ApplyResolvedBorderOrBackground(node, barKey, "background", (indicators and indicators.background) or (background and background.color))
		-- The cap follows the border by comparing it with the configured one, so that is what it is given.
		node:ApplyEndCap(colors.endCap, border)
		Color:ApplyResolvedEndCap(node, barKey)
		TRB.Functions.Glow:ApplyIndicatorGlow(node, barKey)
		return
	end
	if border ~= nil then
		node:SetBorderColor(border)
	end
	if background ~= nil then
		node:SetBackgroundColorFromString(background.color)
	end
	node:ApplyEndCap(colors.endCap, border)
end

---Shows a bar's group/node at the given alpha, marking visibility dirty on a hidden->visible flip.
---@param group TRB.Classes.BarGroup
---@param node TRB.Classes.BarNode?
---@param alpha number
local function ShowAt(group, node, alpha)
	group.targetAlpha = alpha
	group.currentAlpha = alpha
	if not group.isVisible then
		group:Show()
		TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
	end
	if node ~= nil then
		node:Show()
	end
	if group.containerFrame then
		group.containerFrame:SetAlpha(alpha)
	end
	group.healedHideVersion = group.hideVersion
end

---Binds the GCD node's fill to the live DurationObject. "deplete" (the default) drains a full bar as
---the GCD runs down; "fill" grows an empty one left to right.
---@param node TRB.Classes.BarNode
---@param barSettings table?
local function BindGcdFill(node, barSettings)
	node:SetMinMax(0, 1)
	if gcdDuration == nil or node.SetTimerDuration == nil then
		node:SetValue(0)
		return
	end
	local direction = Enum.StatusBarTimerDirection.RemainingTime
	if barSettings ~= nil and barSettings.timerDirection == "fill" then
		direction = Enum.StatusBarTimerDirection.ElapsedTime
	end
	node:SetTimerDuration(gcdDuration, Enum.StatusBarInterpolation.Immediate, direction)
end

---Writes a mirror timer's current progress into its node. Values are plain seconds (the API reports
---milliseconds), so this is ordinary arithmetic -- no secrets involved. A paused timer simply stops
---reporting new progress, which freezes the fill for free.
---@param node TRB.Classes.BarNode
---@param entry table # The BARS entry
local function UpdateMirrorFill(node, entry)
	if mirrorMax[entry.key] == nil then
		return
	end
	local progress = GetMirrorTimerProgress(entry.timerName)
	if progress == nil then
		return
	end
	node:SetValue(progress / 1000)
end

---Writes a swing bar's progress into its node; "fill" grows toward the next swing, "deplete" drains.
---@param node TRB.Classes.BarNode
---@param entry table # The BARS entry
---@param barSettings table?
---@param now number?
local function UpdateSwingFill(node, entry, barSettings, now)
	local length = swingLength[entry.key]
	if length == nil then
		return
	end
	if swingHeldPastEnd[entry.key] then
		node:SetValue(0)
		return
	end
	local elapsed = math.min((now or GetTime()) - swingStart[entry.key], length)
	if barSettings ~= nil and barSettings.timerDirection == "deplete" then
		node:SetValue(length - elapsed)
	else
		node:SetValue(elapsed)
	end
end

---Writes the Five Second Rule's progress into its node, always on the full pause's scale.
---@param node TRB.Classes.BarNode
---@param barSettings table?
---@param now number?
local function UpdateFiveSecondRuleFill(node, barSettings, now)
	local length = TRB.Flavor.fiveSecondRule.duration
	local remaining = fsrExpiry ~= nil and math.max(fsrExpiry - (now or GetTime()), 0) or 0
	if barSettings ~= nil and barSettings.timerDirection == "fill" then
		node:SetValue(length - remaining)
	else
		node:SetValue(remaining)
	end
end

---Advances a bar whose fill is written by hand: a mirror timer, a swing bar, or the Five Second Rule.
---@param node TRB.Classes.BarNode
---@param entry table # The BARS entry
---@param barSettings table?
---@param now number?
local function UpdateManualFill(node, entry, barSettings, now)
	if entry.kind == "swing" then
		UpdateSwingFill(node, entry, barSettings, now)
	elseif entry.kind == "fiveSecondRule" then
		UpdateFiveSecondRuleFill(node, barSettings, now)
	else
		UpdateMirrorFill(node, entry)
	end
end

---Sets the scale a hand-written fill runs on. It holds for the whole timer, so the per-frame fill skips it.
---@param node TRB.Classes.BarNode
---@param entry table # The BARS entry
local function ApplyManualRange(node, entry)
	local max
	if entry.kind == "swing" then
		max = swingLength[entry.key]
	elseif entry.kind == "fiveSecondRule" then
		max = TRB.Flavor.fiveSecondRule.duration
	else
		max = mirrorMax[entry.key]
	end
	if max ~= nil then
		node:SetMinMax(0, max)
	end
end

---Applies the full visible render for a running timer: fill, colors, alpha, Show.
---@param entry table # The BARS entry
local function ApplyVisibleState(entry)
	local group, node = GetGroupNode(entry.key)
	if group == nil or node == nil then
		return
	end
	local barSettings, colors, visibility = GetBarConfig(entry.key)

	if entry.kind == "gcd" then
		BindGcdFill(node, barSettings)
	else
		ApplyManualRange(node, entry)
		UpdateManualFill(node, entry, barSettings)
	end
	ApplyColors(entry.key, node, colors, IsHeldByMovement(entry))

	ShowAt(group, node, GetRunningAlpha(entry.key, visibility))
end

---Re-asserts colors and alpha WITHOUT re-binding the GCD's native timer (re-calling SetTimerDuration
---every tick would restart the fill animation). Mirror bars refresh their value here too.
---@param entry table # The BARS entry
local function ReassertVisibility(entry)
	local group, node = GetGroupNode(entry.key)
	if group == nil or node == nil then
		return
	end
	local barSettings, colors, visibility = GetBarConfig(entry.key)
	if entry.kind ~= "gcd" then
		-- A layout pass rewrites the range, and hides the group until this re-shows it.
		ApplyManualRange(node, entry)
		UpdateManualFill(node, entry, barSettings)
	end
	ApplyColors(entry.key, node, colors, IsHeldByMovement(entry))
	ShowAt(group, node, GetRunningAlpha(entry.key, visibility))
end

---Applies the fully-hidden state for a bar.
---@param barKey string
local function ApplyHiddenState(barKey)
	local group, node = GetGroupNode(barKey)
	if group == nil then
		return
	end
	if node ~= nil and node.ClearTimerDuration ~= nil then
		node:ClearTimerDuration()
	end
	group.targetAlpha = 0
	group.currentAlpha = 0
	if group.isVisible then
		group:Hide()
	end
	if group.containerFrame then
		group.containerFrame:SetAlpha(0)
	end
end

---Rests a bar at its idle display: an empty frame at the idle alpha (Always Show), or fully hidden.
---@param barKey string
local function ApplyInactiveState(barKey)
	local group, node = GetGroupNode(barKey)
	if group == nil or node == nil then
		return
	end
	local _, colors, visibility = GetBarConfig(barKey)
	local idleAlpha = GetIdleAlpha(barKey, visibility)
	if idleAlpha <= 0 then
		ApplyHiddenState(barKey)
		return
	end
	-- Release any native timer still bound so the manual SetValue(0) actually rests the bar empty.
	if node.ClearTimerDuration ~= nil then
		node:ClearTimerDuration()
	end
	node:SetMinMax(0, 1)
	node:SetValue(0)
	ApplyColors(barKey, node, colors)
	ShowAt(group, node, idleAlpha)
end

---Whether any bar still needs the per-frame updater. Deliberately asks GetRestingAlpha rather than
---GetIdleAlpha: a bar that rests visible but is currently force-hidden must keep the updater alive, or
---mounting would shut it down and dismounting would never bring the bar back.
---@param settings table? # The composed active display settings, read here unless passed in
---@return boolean
local function NeedsUpdater(settings)
	-- Edit Mode and Preview Mode show these bars through ProcessBars; a live tick would hide the idle ones.
	if TRB.Functions.EditMode:IsShowingAllBars() then
		return false
	end
	if fsrExpiry ~= nil or next(active) ~= nil or next(fadeStart) ~= nil then
		return true
	end
	settings = settings or GetActiveSettings()
	local displayBar = settings and settings.displayBar
	if displayBar == nil then
		return false
	end
	for _, entry in ipairs(GetRestingBars(displayBar)) do
		if IsAvailable(entry.key) and GetRestingAlpha(displayBar[entry.key]) > 0 then
			return true
		end
	end
	return false
end

local function SyncUpdater()
	if NeedsUpdater() then
		ForceThrottleTick()
		updaterFrame:Show()
	else
		updaterFrame:Hide()
	end
end

---Begins showing a bar for a freshly-started timer.
---@param entry table # The BARS entry
local function BeginRender(entry)
	fadeStart[entry.key] = nil
	local _, _, visibility = GetBarConfig(entry.key)
	if not IsEnabled(visibility) then
		forceHidden[entry.key] = nil
		ApplyInactiveState(entry.key)
		TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
		SyncUpdater()
		return
	end
	if IsHeldHidden(entry.key, visibility) then
		forceHidden[entry.key] = true
		ApplyHiddenState(entry.key)
	else
		forceHidden[entry.key] = nil
		ApplyVisibleState(entry)
	end
	TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
	SyncUpdater()
end

---Begins the post-timer fade-out honoring fadeDelay/fadeDuration, resting at the idle alpha when done.
---@param barKey string
local function BeginFadeOut(barKey)
	forceHidden[barKey] = nil
	local _, _, visibility = GetBarConfig(barKey)
	local delay = (visibility and visibility.fadeDelay) or 0
	local duration = (visibility and visibility.fadeDuration) or 0
	if not IsEnabled(visibility) or IsHeldHidden(barKey, visibility) or (delay <= 0 and duration <= 0 and GetIdleAlpha(barKey, visibility) <= 0) then
		fadeStart[barKey] = nil
		ApplyInactiveState(barKey)
	else
		fadeStart[barKey] = GetTime()
	end
	TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
	SyncUpdater()
end

---Ends a bar's timer and starts its fade-out.
---@param entry table # The BARS entry
local function StopTimer(entry)
	if not active[entry.key] then
		return
	end
	active[entry.key] = nil
	if entry.kind == "gcd" then
		gcdDuration = nil
		gcdExpiry = nil
		-- Release the native fill straight away. An expired ElapsedTime binding rests FULL, so a "grow"
		-- bar would otherwise sit at 100% for the whole fade-out; ClearTimerDuration rests it empty.
		local _, node = GetGroupNode(entry.key)
		if node ~= nil and node.ClearTimerDuration ~= nil then
			node:ClearTimerDuration()
		end
	elseif entry.kind == "swing" then
		-- Rest the fade-out on the swing's end state rather than the last frame's.
		local _, node = GetGroupNode(entry.key)
		if node ~= nil then
			ApplyManualRange(node, entry)
			UpdateSwingFill(node, entry, cachedBarSettings[entry.key])
		end
		swingStart[entry.key] = nil
		swingLength[entry.key] = nil
		swingHeldPastEnd[entry.key] = nil
	elseif entry.kind == "fiveSecondRule" then
		fsrExpiry = nil
		local _, node = GetGroupNode(entry.key)
		if node ~= nil then
			ApplyManualRange(node, entry)
			UpdateFiveSecondRuleFill(node, cachedBarSettings[entry.key])
		end
	else
		mirrorMax[entry.key] = nil
	end
	BeginFadeOut(entry.key)
end

-- ============================================================================
-- Swing timers
-- ============================================================================

---Whether a swing bar's swing is still running, from the start and length recorded by PLAYER_SWING.
---@param barKey string
---@param now number
---@return boolean
local function IsSwingStillRunning(barKey, now)
	local start = swingStart[barKey]
	if start == nil then
		return false
	end
	if now < start + swingLength[barKey] then
		return true
	end
	-- A late ranged shot keeps its bar up, emptied, until it can fire.
	if rangedHoldsPastEnd and BAR_BY_KEY[barKey].heldByMovement and GetRangedReadyRemaining(now) > 0 then
		swingHeldPastEnd[barKey] = true
		return true
	end
	return false
end

---Starts or restarts a swing bar.
---@param entry table # The BARS entry
---@param length number? # Seconds
local function StartSwing(entry, length)
	-- A secret length could not drive a fill written by hand.
	if length == nil or issecretvalue(length) or length <= 0 or not IsAvailable(entry.key) then
		return
	end
	local _, _, visibility = GetBarConfig(entry.key)
	if not IsEnabled(visibility) then
		return
	end
	swingStart[entry.key] = GetTime()
	swingLength[entry.key] = length
	swingHeldPastEnd[entry.key] = nil
	if entry.heldByMovement then
		rangedSwingEnd = swingStart[entry.key] + length
	end
	active[entry.key] = true
	BeginRender(entry)
end

---Re-reads which slots hold a weapon. A bar that needs one drops its swing without it, and the layout re-applies
---only when a slot gains or loses one, so the stack closes up around a missing bar.
local function RefreshWeapons()
	local changed = false
	for _, entry in ipairs(BARS) do
		if entry.kind == "swing" then
			local hasWeapon = SlotHoldsWeapon(entry.slot)
			if weaponEquipped[entry.key] ~= nil and weaponEquipped[entry.key] ~= hasWeapon then
				changed = true
			end
			weaponEquipped[entry.key] = hasWeapon
			if entry.requiresWeapon and not hasWeapon then
				active[entry.key] = nil
				fadeStart[entry.key] = nil
				swingStart[entry.key] = nil
				swingLength[entry.key] = nil
				swingHeldPastEnd[entry.key] = nil
				if entry.heldByMovement then
					rangedSwingEnd = nil
				end
			end
		end
	end
	if changed then
		local settings = GetActiveSettings()
		if settings ~= nil and TRB.Frames.barGroups ~= nil then
			TRB.Functions.Bar:ApplyBarGroupsLayout(settings, TRB.Frames.barGroups)
		end
	end
end

---A swing bar's weapon speed in seconds, or nil without one. Only Blizzard's swing timer clients report the ranged
---speed through UnitAttackSpeed; the others report it through UnitRangedDamage.
---@param entry table # The BARS entry
---@return number?
local function ReadSwingSpeed(entry)
	local speed
	if entry.ranged and not TRB.Flavor.blizzardSwingTimer then
		speed = UnitRangedDamage("player")
	else
		speed = select(entry.speedIndex, UnitAttackSpeed("player"))
	end
	-- Secret while unit stats are restricted.
	if speed == nil or issecretvalue(speed) or speed <= 0 then
		return nil
	end
	return speed
end

---Restarts each running swing from its hand's new weapon speed, as Blizzard's bar does on a weapon swap.
local function RestartSwingsForEquippedWeapons()
	for _, entry in ipairs(BARS) do
		if entry.kind == "swing" and active[entry.key] then
			-- Without a readable speed the running swing stands.
			local speed = ReadSwingSpeed(entry)
			if speed ~= nil then
				swingStart[entry.key] = GetTime()
				swingLength[entry.key] = speed
				BeginRender(entry)
			end
		end
	end
end

-- ============================================================================
-- Combat log swing tracking (no Blizzard swing timer)
-- ============================================================================

local MAIN_HAND = BAR_BY_KEY.mainHandSwing
local OFF_HAND = BAR_BY_KEY.offHandSwing
local RANGED = BAR_BY_KEY.rangedSwing
local MELEE_ENTRIES = { MAIN_HAND, OFF_HAND }
-- Spell ID sets from the flavor's swingSpells.
local meleeResetSpells = {}
local rangedShotSpells = {}
local castKeepsSwingSpells = {}
if TRB.Flavor.swingSpells ~= nil then
	for _, id in ipairs(TRB.Flavor.swingSpells.meleeResets) do meleeResetSpells[id] = true end
	for _, id in ipairs(TRB.Flavor.swingSpells.rangedShots) do rangedShotSpells[id] = true end
	for _, id in ipairs(TRB.Flavor.swingSpells.castsKeepSwing) do castKeepsSwingSpells[id] = true end
end
-- Extra attacks (Windfury, Sword Specialization, Hand of Justice) swing just after their SPELL_EXTRA_ATTACKS without restarting the swing.
local EXTRA_ATTACK_WINDOW = 0.04
local extraAttacks = 0
local extraAttacksAt = 0
-- Auto attack is on, between PLAYER_ENTER_COMBAT and PLAYER_LEAVE_COMBAT; only then does a cast restart the main hand.
local isAutoAttacking = false
-- A cast paused the melee swings; its success restarts the main hand.
local castPausedSwing = false
local playerGuid = nil

---Starts a swing bar at its weapon's speed.
---@param entry table # The BARS entry
local function StartSwingAtSpeed(entry)
	StartSwing(entry, ReadSwingSpeed(entry))
end

---Parrying an attack hurries the main hand: 40% of the swing comes off, but never below 20% of it left.
local function ApplyParryHaste()
	local key = MAIN_HAND.key
	local start = swingStart[key]
	if not active[key] or start == nil then
		return
	end
	local length = swingLength[key]
	local remaining = start + length - GetTime()
	local floor = 0.2 * length
	if remaining > floor then
		swingStart[key] = start - math.min(0.4 * length, remaining - floor)
	end
end

---Rescales the running melee swings to a new attack speed, keeping the share of each swing already done.
local function RescaleMeleeSwings()
	local now = GetTime()
	for _, entry in ipairs(MELEE_ENTRIES) do
		local length = swingLength[entry.key]
		local speed = active[entry.key] and length ~= nil and ReadSwingSpeed(entry) or nil
		if speed ~= nil and speed ~= length then
			local remaining = (swingStart[entry.key] + length - now) * speed / length
			swingStart[entry.key] = now + remaining - speed
			swingLength[entry.key] = speed
			local _, node = GetGroupNode(entry.key)
			if node ~= nil then
				ApplyManualRange(node, entry)
			end
		end
	end
end

---Starts a melee swing from the player's swings in the combat log, and applies parry haste from their parries.
local function OnCombatLogSwing()
	-- The global is a deprecation fallback, defined only while the loadDeprecationFallbacks CVar is on.
	local timestamp, subevent, _, sourceGuid, _, _, _, destGuid, _, _, _, arg12, arg13, _, arg15, _, _, _, _, _, arg21 = C_CombatLog.GetCurrentEventInfo()
	if sourceGuid == playerGuid then
		if subevent == "SWING_DAMAGE" or subevent == "SWING_MISSED" then
			if extraAttacks > 0 and timestamp - extraAttacksAt < EXTRA_ATTACK_WINDOW then
				extraAttacks = extraAttacks - 1
				return
			end
			-- isOffHand is the damage suffix's tenth value and the miss suffix's second.
			local isOffHand = (subevent == "SWING_DAMAGE" and arg21) or (subevent == "SWING_MISSED" and arg13)
			StartSwingAtSpeed(isOffHand and OFF_HAND or MAIN_HAND)
		elseif subevent == "SPELL_EXTRA_ATTACKS" then
			extraAttacks = arg15 or 0
			extraAttacksAt = timestamp
		end
	elseif destGuid == playerGuid and ((subevent == "SWING_MISSED" and arg12 == "PARRY") or (subevent == "SPELL_MISSED" and arg15 == "PARRY")) then
		ApplyParryHaste()
	end
end

local combatLogSwingFrame = CreateFrame("Frame")
combatLogSwingFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "COMBAT_LOG_EVENT_UNFILTERED" then
		OnCombatLogSwing()
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		local spellId = select(3, ...)
		if meleeResetSpells[spellId] or castPausedSwing then
			castPausedSwing = false
			if isAutoAttacking then
				StartSwingAtSpeed(MAIN_HAND)
			end
		end
		if rangedShotSpells[spellId] then
			StartSwingAtSpeed(RANGED)
		end
	elseif event == "UNIT_SPELLCAST_START" then
		if not castKeepsSwingSpells[select(3, ...)] then
			castPausedSwing = true
			StopTimer(MAIN_HAND)
			StopTimer(OFF_HAND)
		end
	elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
		castPausedSwing = false
	elseif event == "UNIT_ATTACK_SPEED" then
		RescaleMeleeSwings()
	elseif event == "PLAYER_ENTER_COMBAT" then
		isAutoAttacking = true
	elseif event == "PLAYER_LEAVE_COMBAT" then
		isAutoAttacking = false
	end
end)

---Registers what the combat log swing tracker reads: the player's casts while any swing bar is enabled, and the
---combat log, attack speed, and auto attack state while a melee one is.
---@param anyEnabled boolean
---@param meleeEnabled boolean
local function SyncCombatLogSwingEvents(anyEnabled, meleeEnabled)
	if anyEnabled then
		combatLogSwingFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	else
		combatLogSwingFrame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	end
	if meleeEnabled == combatLogSwingFrame:IsEventRegistered("COMBAT_LOG_EVENT_UNFILTERED") then
		return
	end
	isAutoAttacking = false
	castPausedSwing = false
	extraAttacks = 0
	if meleeEnabled then
		playerGuid = UnitGUID("player")
		combatLogSwingFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
		combatLogSwingFrame:RegisterEvent("PLAYER_ENTER_COMBAT")
		combatLogSwingFrame:RegisterEvent("PLAYER_LEAVE_COMBAT")
		combatLogSwingFrame:RegisterUnitEvent("UNIT_ATTACK_SPEED", "player")
		combatLogSwingFrame:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
		combatLogSwingFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
		combatLogSwingFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
	else
		combatLogSwingFrame:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
		combatLogSwingFrame:UnregisterEvent("PLAYER_ENTER_COMBAT")
		combatLogSwingFrame:UnregisterEvent("PLAYER_LEAVE_COMBAT")
		combatLogSwingFrame:UnregisterEvent("UNIT_ATTACK_SPEED")
		combatLogSwingFrame:UnregisterEvent("UNIT_SPELLCAST_START")
		combatLogSwingFrame:UnregisterEvent("UNIT_SPELLCAST_INTERRUPTED")
		combatLogSwingFrame:UnregisterEvent("UNIT_SPELLCAST_FAILED")
	end
end

-- ============================================================================
-- Blizzard swing timer suppression
-- ============================================================================

-- Detached like Blizzard's cast bar: reparented under a hidden holder, original parents kept for restoring.
local blizzardSwingHolder = nil
local blizzardSwingOriginalParent = {}
-- Set while we drive SetParent ourselves, so the SetParent hook ignores our own calls.
local blizzardSwingReparenting = false
local blizzardSwingHooked = {}

---Whether another addon already parks this Blizzard swing bar under an anonymous hidden parent of its own.
---@param frame Frame
---@return boolean
local function IsBlizzardSwingFrameExternallyManaged(frame)
	local parent = frame:GetParent()
	if parent == nil or parent == blizzardSwingHolder then
		return false
	end
	return parent:GetName() == nil and not parent:IsVisible()
end

---Whether Blizzard's swing bars should be detached: one switch for all three, stored on Main Hand, while
---any swing bar is enabled.
---@return boolean
local function ShouldDetachBlizzardSwingBars()
	local mainHandSettings = GetBarConfig("mainHandSwing")
	if mainHandSettings == nil or mainHandSettings.disableBlizzardBar ~= true then
		return false
	end
	for _, entry in ipairs(BARS) do
		if entry.kind == "swing" and IsEnabled((select(3, GetBarConfig(entry.key)))) then
			return true
		end
	end
	return false
end

---Detaches or restores Blizzard's three swing bars together.
function TRB.Functions.OtherBars:UpdateBlizzardSwingTimerVisibility()
	if not TRB.Flavor.blizzardSwingTimer then
		return
	end
	local shouldDisable = ShouldDetachBlizzardSwingBars()
	for _, entry in ipairs(BARS) do
		local frame = entry.kind == "swing" and _G[entry.blizzardFrame] or nil
		if frame ~= nil then
			local currentlyDisabled = blizzardSwingHolder ~= nil and frame:GetParent() == blizzardSwingHolder
			if shouldDisable and not currentlyDisabled and not IsBlizzardSwingFrameExternallyManaged(frame) then
				if blizzardSwingHolder == nil then
					blizzardSwingHolder = CreateFrame("Frame")
					blizzardSwingHolder:Hide()
				end
				blizzardSwingOriginalParent[entry.key] = frame:GetParent()
				blizzardSwingReparenting = true
				frame:SetParent(blizzardSwingHolder)
				blizzardSwingReparenting = false
				if not blizzardSwingHooked[entry.key] then
					blizzardSwingHooked[entry.key] = true
					-- Backstop for a bar that becomes visible without a re-parent.
					frame:HookScript("OnShow", function()
						TRB.Functions.OtherBars:UpdateBlizzardSwingTimerVisibility()
					end)
					-- Re-park in the same call if Blizzard re-parents it back, before it can render a frame.
					hooksecurefunc(frame, "SetParent", function(hookedFrame)
						if blizzardSwingReparenting or blizzardSwingHolder == nil or hookedFrame:GetParent() == blizzardSwingHolder then
							return
						end
						TRB.Functions.OtherBars:UpdateBlizzardSwingTimerVisibility()
					end)
				end
			elseif not shouldDisable and currentlyDisabled then
				blizzardSwingReparenting = true
				frame:SetParent(blizzardSwingOriginalParent[entry.key] or UIParent)
				blizzardSwingReparenting = false
			end
		end
	end
end

-- ============================================================================
-- Global Cooldown
-- ============================================================================

---Reads the GCD's DurationObject handle. This is the fill source only: the handle comes back whether or
---not a cooldown is running, and a finished one still animates (an ElapsedTime binding rests FULL), so it
---can never be the signal for whether the bar should be up.
---@return any?
local function ReadGcdDurationObject()
	if C_Spell == nil or C_Spell.GetSpellCooldownDuration == nil then
		return nil
	end
	return C_Spell.GetSpellCooldownDuration(GCD_SPELL_ID)
end

---Whether a global cooldown is running, as far as the readable APIs can say. Same source the snapshot's
---GCD lock uses: plain numbers when they are readable, secret in restricted content.
---@return boolean? # true/false when readable, nil when the values are secret
local function IsGcdRunningReadable()
	if C_Spell == nil or C_Spell.GetSpellCooldown == nil then
		return nil
	end
	local cooldown = C_Spell.GetSpellCooldown(GCD_SPELL_ID)
	if cooldown == nil then
		return false
	end
	local startTime, duration = cooldown.startTime, cooldown.duration
	if issecretvalue(startTime) or issecretvalue(duration) then
		return nil
	end
	if startTime == nil or duration == nil or duration <= 0 then
		return false
	end
	return (startTime + duration) > GetTime()
end

---How long the GCD that just started runs for. Prefers the duration object's own total, which is exact,
---and falls back to the addon's tracked GCD length when that total is secret.
---@param durationObject any?
---@return number
local function ReadGcdLength(durationObject)
	if durationObject ~= nil and durationObject.GetTotalDuration ~= nil then
		local total = durationObject:GetTotalDuration()
		if not issecretvalue(total) and total ~= nil and total > 0 then
			return total
		end
	end
	return TRB.Functions.Character:GetCurrentGCDTime()
end

---Whether the GCD the bar is showing is still running, from the expiry recorded at its start. Runs on the
---updater tick, so it must stay API-free.
---@return boolean
local function IsGcdStillRunning()
	return gcdExpiry ~= nil and GetTime() < gcdExpiry
end

---Picks up a global cooldown that just started. Cheap enough to run on every cast: one API read plus a
---structural check. Re-binds unconditionally, so a fresh GCD from the next cast replaces the one still
---on screen rather than letting the old animation run out.
---@param fromCast boolean? # True when a cast event triggered this, which is itself proof a GCD started
local function CheckGcdStart(fromCast)
	-- SPELL_UPDATE_COOLDOWN fires constantly during a GCD, and nothing can start one while another runs.
	if not fromCast and IsGcdStillRunning() then
		return
	end
	local entry = BAR_BY_KEY.gcd
	local _, _, visibility = GetBarConfig(entry.key)
	if not IsEnabled(visibility) then
		GcdEcho("start(fromCast=%s): bar not enabled", tostring(fromCast))
		return
	end
	local readable = IsGcdRunningReadable()
	if readable == false then
		GcdEcho("start(fromCast=%s): cooldown API says no GCD running", tostring(fromCast))
		return
	end
	-- Secret cooldown values: SPELL_UPDATE_COOLDOWN fires for every cooldown in the game and can't be
	-- read, so only a cast event is evidence that a GCD actually began.
	if readable == nil and not fromCast then
		return
	end
	local duration = ReadGcdDurationObject()
	if duration == nil then
		GcdEcho("start(fromCast=%s): readable=%s, no DurationObject", tostring(fromCast), tostring(readable))
		return
	end
	gcdDuration = duration
	gcdExpiry = GetTime() + ReadGcdLength(duration)
	if echoGcd then
		local _, node = GetGroupNode(entry.key)
		GcdEcho("start(fromCast=%s): readable=%s length=%s node=%s SetTimerDuration=%s", tostring(fromCast), tostring(readable), tostring(gcdExpiry - GetTime()), tostring(node ~= nil), tostring(node ~= nil and node.SetTimerDuration ~= nil))
	end
	active[entry.key] = true
	BeginRender(entry)
end

---Ends the bar early when a failed cast turns out not to have started a GCD. One API read per failure; a
---failure during a real GCD, or a secret cooldown, leaves the expiry to stand.
local function CheckGcdStop()
	local entry = BAR_BY_KEY.gcd
	if not active[entry.key] then
		return
	end
	if IsGcdRunningReadable() == false then
		GcdEcho("stop: cast failed with no GCD running")
		StopTimer(entry)
	end
end

-- ============================================================================
-- Five Second Rule
-- ============================================================================

---Seconds before the pause ends that the bar appears, or nil when Show Below is off and the whole pause shows.
---@param barSettings table?
---@return number?
local function GetFiveSecondRuleWindow(barSettings)
	local showBelow = barSettings ~= nil and barSettings.showBelow or nil
	if showBelow == nil or not showBelow.enabled then
		return nil
	end
	if showBelow.mode == "gcd" then
		return (showBelow.gcdsMax or 0) * TRB.Functions.Character:GetCurrentGCDTime()
	end
	return showBelow.timeMax or 0
end

---Whether the pause is running and inside the bar's Show Below window.
---@param barSettings table?
---@param now number
---@return boolean
local function IsInFiveSecondRuleWindow(barSettings, now)
	if fsrExpiry == nil or now >= fsrExpiry then
		return false
	end
	local window = GetFiveSecondRuleWindow(barSettings)
	return window == nil or fsrExpiry - now <= window
end

---Starts or restarts the pause from a mana spend made just now.
local function StartFiveSecondRule()
	local entry = BAR_BY_KEY.fiveSecondRule
	local barSettings, _, visibility = GetBarConfig(entry.key)
	if not IsEnabled(visibility) then
		return
	end
	local now = GetTime()
	fsrExpiry = now + TRB.Flavor.fiveSecondRule.duration
	if IsInFiveSecondRuleWindow(barSettings, now) then
		active[entry.key] = true
		BeginRender(entry)
		return
	end
	-- A fresh pause outside the window takes a running bar back down until the window opens again.
	if active[entry.key] then
		active[entry.key] = nil
		fadeStart[entry.key] = nil
		forceHidden[entry.key] = nil
		ApplyInactiveState(entry.key)
		TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
	end
	SyncUpdater()
end

---A spell's mana cost from its spell data, which stays readable where the player's mana is secret; 0 when it costs none.
---@param spellId integer?
---@return number
local function GetSpellManaCost(spellId)
	if spellId == nil then
		return 0
	end
	local costs = C_Spell.GetSpellPowerCost(spellId)
	if costs == nil then
		return 0
	end
	for _, info in ipairs(costs) do
		if info.type == Enum.PowerType.Mana and not issecretvalue(info.cost) and info.cost > 0 then
			return info.cost
		end
	end
	return 0
end

-- Its own frame: the GCD bar registers and drops UNIT_SPELLCAST_SUCCEEDED on the shared one.
local fsrFrame = CreateFrame("Frame")
-- A finished cast or a started channel spends the spell's mana.
fsrFrame:SetScript("OnEvent", function(_, _, _, _, spellId)
	if GetSpellManaCost(spellId) > 0 then
		StartFiveSecondRule()
	end
end)

---Registers the player's casts only while the Five Second Rule bar is enabled.
local function SyncFiveSecondRuleEvents()
	if TRB.Flavor.fiveSecondRule == nil then
		return
	end
	local _, _, visibility = GetBarConfig("fiveSecondRule")
	local enable = IsEnabled(visibility)
	if enable == fsrFrame:IsEventRegistered("UNIT_SPELLCAST_SUCCEEDED") then
		return
	end
	if enable then
		fsrFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
		fsrFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
	else
		fsrExpiry = nil
		fsrFrame:UnregisterAllEvents()
	end
end

-- ============================================================================
-- Mirror timers (Fatigue / Breath / Feign Death)
-- ============================================================================

---Starts (or refreshes) a mirror timer bar from event/query values. Values arrive in milliseconds.
---@param timerName string
---@param maxValue number
local function StartMirrorTimer(timerName, maxValue)
	local entry = BAR_BY_TIMER_NAME[timerName]
	if entry == nil then
		return
	end
	mirrorMax[entry.key] = (maxValue or 0) / 1000
	active[entry.key] = true
	BeginRender(entry)
	TRB.Functions.OtherBars:UpdateBlizzardMirrorTimerVisibility()
end

---Picks up any mirror timer already running (zoning in mid-swim, /reload while fatigued), and drops any
---the game has stopped reporting. A STOP event can be missed across a zone change or a death, and a bar
---left active with no timer behind it would sit on screen for the rest of the session.
local function SyncMirrorTimers()
	if GetMirrorTimerInfo == nil then
		return
	end
	local running = {}
	for i = 1, MIRROR_TIMER_COUNT do
		local timerName, _, maxValue = GetMirrorTimerInfo(i)
		if timerName ~= nil and timerName ~= "UNKNOWN" then
			running[timerName] = true
			StartMirrorTimer(timerName, maxValue)
		end
	end
	for _, entry in ipairs(BARS) do
		if entry.kind == "mirror" and active[entry.key] and not running[entry.timerName] then
			StopTimer(entry)
		end
	end
end

-- ============================================================================
-- Blizzard "Duration Bars" suppression
-- ============================================================================

-- Blizzard pools three anonymous MirrorTimer frames and hands whichever is free to whichever timer type
-- fires, so there is no per-type Edit Mode toggle to switch off. Each frame does stamp `.timer` with its
-- type in Setup, though, so post-hooking UpdateShownState lets us suppress only the types we render.
local mirrorHooksInstalled = false

---Whether we are replacing a given mirror timer type right now: the bar is enabled and its
---"hide Blizzard's" option is on.
---@param timerName string?
---@return boolean
local function ShouldSuppressBlizzardTimer(timerName)
	local entry = timerName ~= nil and BAR_BY_TIMER_NAME[timerName] or nil
	if entry == nil then
		return false
	end
	local barSettings, _, visibility = GetBarConfig(entry.key)
	return barSettings ~= nil and barSettings.disableBlizzardBar == true and IsEnabled(visibility)
end

-- A client without MirrorTimerContainer has the globals MirrorTimer1-3, shown through MirrorTimer_Show, with no
-- shown-state check of their own. The types hidden there are kept, so only those are ever re-shown.
local unpooledSuppressedTimers = {}

---Whether a mirror timer type is still running, so a frame hidden for it can come back.
---@param timerName string
---@return boolean
local function IsMirrorTimerRunning(timerName)
	for i = 1, MIRROR_TIMER_COUNT do
		if GetMirrorTimerInfo(i) == timerName then
			return true
		end
	end
	return false
end

---Blizzard's mirror timer frames: MirrorTimerContainer's pooled ones where it exists, else the MirrorTimer1-3 globals.
---@return table[]?
---@return boolean pooled # The frames have their own UpdateShownState
local function GetBlizzardMirrorTimerFrames()
	local container = MirrorTimerContainer
	if container ~= nil and container.mirrorTimers ~= nil then
		return container.mirrorTimers, true
	end
	if MirrorTimer_Show == nil then
		return nil, false
	end
	local frames = {}
	for index = 1, MIRROR_TIMER_COUNT do
		frames[#frames + 1] = _G["MirrorTimer" .. index]
	end
	return frames, false
end

---Hides the unpooled frames showing a type we have taken over.
---@param frames table[]
local function SuppressUnpooledMirrorTimers(frames)
	for _, frame in ipairs(frames) do
		-- Shown only: a hidden frame keeps the type of a timer that has since stopped.
		if frame:IsShown() and frame.timer ~= nil and ShouldSuppressBlizzardTimer(frame.timer) then
			frame:Hide()
			unpooledSuppressedTimers[frame.timer] = true
		end
	end
end

---Re-evaluates every Blizzard mirror timer frame against the current settings. Restoring calls the
---frame's own UpdateShownState so Blizzard stays authoritative over whether it should be up at all.
function TRB.Functions.OtherBars:UpdateBlizzardMirrorTimerVisibility()
	local frames, pooled = GetBlizzardMirrorTimerFrames()
	if frames == nil then
		return
	end
	if not pooled then
		SuppressUnpooledMirrorTimers(frames)
		-- Restored through Blizzard's own show, and only while running: a hidden frame never sees its timer stop.
		for timerName in pairs(unpooledSuppressedTimers) do
			if not ShouldSuppressBlizzardTimer(timerName) then
				unpooledSuppressedTimers[timerName] = nil
				for i = 1, MIRROR_TIMER_COUNT do
					local timer, value, maxValue, scale, paused, label = GetMirrorTimerInfo(i)
					if timer == timerName then
						MirrorTimer_Show(timer, value, maxValue, scale, paused, label)
					end
				end
			elseif not IsMirrorTimerRunning(timerName) then
				unpooledSuppressedTimers[timerName] = nil
			end
		end
		return
	end
	for _, frame in ipairs(frames) do
		if ShouldSuppressBlizzardTimer(frame.timer) then
			frame:Hide()
		elseif frame.UpdateShownState ~= nil then
			frame:UpdateShownState()
		end
	end
end

---Post-hooks each pooled Blizzard mirror timer frame so a type we have taken over stays hidden even
---after Blizzard re-shows it (a new timer starting, an Edit Mode relayout). Without the container, hooks MirrorTimer_Show.
local function InstallMirrorTimerHooks()
	if mirrorHooksInstalled then
		return
	end
	local frames, pooled = GetBlizzardMirrorTimerFrames()
	if frames == nil then
		return
	end
	if not pooled then
		hooksecurefunc("MirrorTimer_Show", function()
			SuppressUnpooledMirrorTimers(frames)
		end)
	else
		for _, frame in ipairs(frames) do
			if frame.UpdateShownState ~= nil then
				hooksecurefunc(frame, "UpdateShownState", function(self)
					if ShouldSuppressBlizzardTimer(self.timer) then
						self:Hide()
					end
				end)
			end
		end
	end
	mirrorHooksInstalled = true
end

-- ============================================================================
-- Per-frame updater
-- ============================================================================
updaterFrame:SetScript("OnUpdate", function(_, sinceLastUpdate)
	if TRB.Functions.EditMode:IsShowingAllBars() then
		updaterFrame:Hide()
		return
	end
	local needsUpdater = false
	local now = GetTime()

	updaterSinceLastUpdate = updaterSinceLastUpdate + (sinceLastUpdate or 0)
	local throttleTick = updaterSinceLastUpdate >= UPDATER_THROTTLE
	if throttleTick then
		updaterSinceLastUpdate = 0
	end

	for _, entry in ipairs(BARS) do
		local barKey = entry.key
		-- Resolving settings is throttle-tick work; between ticks reuse the cached visibility so an
		-- active bar costs only its fill update.
		local visibility
		local colors = nil
		if throttleTick then
			local barSettings
			barSettings, colors, visibility = GetBarConfig(barKey)
			cachedBarSettings[barKey] = barSettings
			cachedVisibility[barKey] = visibility
		else
			visibility = cachedVisibility[barKey]
		end

		-- A pause waiting on its Show Below window keeps the updater up, and starts the bar once inside it.
		if entry.kind == "fiveSecondRule" and fsrExpiry ~= nil and not active[barKey] then
			needsUpdater = true
			if now >= fsrExpiry then
				fsrExpiry = nil
			elseif throttleTick and IsInFiveSecondRuleWindow(cachedBarSettings[barKey], now) then
				active[barKey] = true
				BeginRender(entry)
			end
		end

		if active[barKey] then
			-- Nothing announces the end of a GCD, a swing, or the pause, so they need an expiry check -- a timestamp compare.
			if (throttleTick and entry.kind == "gcd" and not IsGcdStillRunning())
				or (entry.kind == "swing" and not IsSwingStillRunning(barKey, now))
				or (entry.kind == "fiveSecondRule" and (fsrExpiry == nil or now >= fsrExpiry)) then
				StopTimer(entry)
			else
				needsUpdater = true
				if throttleTick and not IsEnabled(visibility) then
					ApplyInactiveState(barKey)
				elseif throttleTick and IsHeldHidden(barKey, visibility) then
					forceHidden[barKey] = true
					ApplyHiddenState(barKey)
				elseif forceHidden[barKey] then
					if throttleTick then
						-- Hold just cleared: rebind the fill that ApplyHiddenState released.
						forceHidden[barKey] = nil
						ApplyVisibleState(entry)
					end
					-- Between ticks while still force-hidden: leave it as the tick left it.
				elseif throttleTick then
					ReassertVisibility(entry)
				elseif entry.kind ~= "gcd" then
					-- Between ticks a mirror or swing bar still advances its own fill; the GCD's is native.
					local _, node = GetGroupNode(barKey)
					if node ~= nil then
						UpdateManualFill(node, entry, cachedBarSettings[barKey], now)
					end
				end
			end
		elseif fadeStart[barKey] ~= nil then
			needsUpdater = true
			local activeAlpha = GetRunningAlpha(barKey, visibility)
			local idleAlpha = GetIdleAlpha(barKey, visibility)
			local delay = (visibility and visibility.fadeDelay) or 0
			local duration = (visibility and visibility.fadeDuration) or 0
			local elapsed = now - fadeStart[barKey]
			if elapsed >= delay + duration then
				fadeStart[barKey] = nil
				ApplyInactiveState(barKey)
			else
				local alpha = activeAlpha
				if elapsed > delay and duration > 0 then
					alpha = activeAlpha + (idleAlpha - activeAlpha) * ((elapsed - delay) / duration)
				end
				local group, node = GetGroupNode(barKey)
				if group ~= nil then
					-- A Color Indicator row can flip while the bar fades.
					if throttleTick and node ~= nil then
						ApplyColors(barKey, node, colors)
					end
					ShowAt(group, node, alpha)
				end
			end
		elseif throttleTick then
			-- Idle Always Show bar: re-assert on the tick so it self-heals after a render transition, and
			-- cache the resolved alpha so between-tick frames needn't re-resolve settings at all. The
			-- re-assert is unconditional because it is also what takes a resting bar off screen the moment
			-- a hide condition starts applying -- mounting up, boarding a taxi, shifting form.
			local idleAlpha = GetIdleAlpha(barKey, visibility)
			ApplyInactiveState(barKey)
			if idleAlpha > 0 then
				needsUpdater = true
				cachedIdleAlpha[barKey] = idleAlpha
			else
				cachedIdleAlpha[barKey] = nil
			end
		elseif cachedIdleAlpha[barKey] ~= nil then
			-- Between ticks with an idle bar resting visible: cheap alpha/visibility self-heal only.
			needsUpdater = true
			local group, node = GetGroupNode(barKey)
			-- Only after something hid the group or a node, or set its alpha, since the last assert.
			if group ~= nil and group.healedHideVersion ~= group.hideVersion then
				ShowAt(group, node, cachedIdleAlpha[barKey])
			end
		end
	end

	-- Re-ask rather than trusting the flag: StopTimer runs INSIDE this loop and can hand a bar over to a
	-- fade-out that no branch has counted yet. Hiding on the stale flag would strand that bar at full
	-- alpha with nothing left running to fade it out -- a bar that shows once and never goes away.
	if not needsUpdater then
		SyncUpdater()
	end
end)

-- ============================================================================
-- Event routing
-- ============================================================================

local eventFrame = CreateFrame("Frame")
-- MIRROR_TIMER_START payload: timer, value, maxvalue, scale, paused, label. Only the type and the max
-- are needed; live progress comes from GetMirrorTimerProgress each frame.
eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "MIRROR_TIMER_START" then
		local timerName, _, maxValue = ...
		StartMirrorTimer(timerName, maxValue)
	elseif event == "MIRROR_TIMER_STOP" then
		local entry = BAR_BY_TIMER_NAME[(...)]
		if entry ~= nil then
			StopTimer(entry)
			TRB.Functions.OtherBars:UpdateBlizzardMirrorTimerVisibility()
		end
	elseif event == "MIRROR_TIMER_PAUSE" then
		-- A paused timer stops advancing GetMirrorTimerProgress on its own, so the fill freezes without
		-- any extra bookkeeping. Nothing to do beyond keeping the bar on screen.
	elseif event == "PLAYER_SWING" then
		local length, swingType = ...
		local entry = BAR_BY_SWING_TYPE[swingType]
		if entry ~= nil then
			StartSwing(entry, length)
		end
	elseif event == "PLAYER_STARTED_MOVING" then
		-- A shot that was clear to fire and didn't means auto-shooting stopped, so nothing is held.
		if rangedSwingEnd ~= nil and GetRangedReadyRemaining(GetTime()) <= 0 then
			rangedSwingEnd = nil
		end
		isMoving = true
		ForceThrottleTick()
	elseif event == "PLAYER_STOPPED_MOVING" then
		isMoving = false
		stoppedMovingAt = GetTime()
		ForceThrottleTick()
	elseif event == "PLAYER_EQUIPMENT_CHANGED" then
		if SWING_SLOTS[(...)] then
			RefreshWeapons()
			TRB.Functions.OtherBars:RefreshVisibility()
		end
	elseif event == "WEAPON_SLOT_CHANGED" then
		RefreshWeapons()
		RestartSwingsForEquippedWeapons()
		TRB.Functions.OtherBars:RefreshVisibility()
	elseif event == "PLAYER_ENTERING_WORLD" then
		InstallMirrorTimerHooks()
		SyncMirrorTimers()
		-- The inventory can read empty before the first load screen ends.
		RefreshWeapons()
		TRB.Functions.OtherBars:RefreshVisibility()
	elseif event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
		TRB.Functions.OtherBars:RefreshVisibility()
	elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_FAILED_QUIET" then
		CheckGcdStop()
	else
		-- SPELL_UPDATE_COOLDOWN / UNIT_SPELLCAST_SUCCEEDED: a global cooldown may have just started.
		CheckGcdStart(event == "UNIT_SPELLCAST_SUCCEEDED")
	end
end)

---Re-resolves the idle/hidden display for every inactive bar after a settings or environment change,
---and re-applies Blizzard Duration Bar and swing timer suppression. Running timers keep their own render.
function TRB.Functions.OtherBars:RefreshVisibility()
	for _, entry in ipairs(BARS) do
		if not active[entry.key] and fadeStart[entry.key] == nil then
			ApplyInactiveState(entry.key)
			TRB.Functions.BarVisibility:MarkDirty()
		end
	end
	self:UpdateBlizzardMirrorTimerVisibility()
	self:SyncEnabledState()
	SyncUpdater()
end

---Registers or drops the movement events, resetting the movement state either way.
---@param enable boolean
local function SyncMovementEvents(enable)
	if enable == eventFrame:IsEventRegistered("PLAYER_STARTED_MOVING") then
		return
	end
	isMoving = false
	stoppedMovingAt = nil
	rangedSwingEnd = nil
	if enable then
		eventFrame:RegisterEvent("PLAYER_STARTED_MOVING")
		eventFrame:RegisterEvent("PLAYER_STOPPED_MOVING")
		-- Secret while unit stats are restricted; the next movement event corrects it.
		local speed = GetUnitSpeed("player")
		isMoving = speed ~= nil and not issecretvalue(speed) and speed > 0
	else
		eventFrame:UnregisterEvent("PLAYER_STARTED_MOVING")
		eventFrame:UnregisterEvent("PLAYER_STOPPED_MOVING")
	end
end

---Registers PLAYER_SWING (or the combat log tracker's events) only while a swing bar is enabled, and the movement
---events only while the Ranged Swing bar is, so nobody else pays for either.
function TRB.Functions.OtherBars:SyncSwingEvents()
	if not TRB.Flavor.swingTimers then
		return
	end
	local anyEnabled = false
	local meleeEnabled = false
	local tracksMovement = false
	rangedHoldsPastEnd = false
	for _, entry in ipairs(BARS) do
		if entry.kind == "swing" then
			local _, colors, visibility = GetBarConfig(entry.key)
			if visibility ~= nil and IsEnabled(visibility) then
				anyEnabled = true
				meleeEnabled = meleeEnabled or not entry.ranged
				if entry.heldByMovement then
					tracksMovement = true
					rangedHoldsPastEnd = (colors ~= nil and colors.moving ~= nil and colors.moving.enabled == true)
						or (visibility.conditions ~= nil and visibility.conditions.heldByMovement == true)
				end
			end
		end
	end
	if not TRB.Flavor.blizzardSwingTimer then
		SyncCombatLogSwingEvents(anyEnabled, meleeEnabled)
	elseif anyEnabled then
		eventFrame:RegisterEvent("PLAYER_SWING")
	else
		eventFrame:UnregisterEvent("PLAYER_SWING")
	end
	SyncMovementEvents(tracksMovement)
end

---Applies an enabled-state change from recomposed settings: the swing and Five Second Rule events, and Blizzard swing bar suppression.
function TRB.Functions.OtherBars:SyncEnabledState()
	self:SyncSwingEvents()
	SyncFiveSecondRuleEvents()
	self:UpdateBlizzardSwingTimerVisibility()
end

-- TEMPORARY DIAGNOSTIC (/trb otherbars), remove once mirror timers render on every client with MirrorTimerContainer: dumps each bar's
-- resolved state and echoes raw MIRROR_TIMER_* payloads to chat until toggled off.
local echoMirrorEvents = false
local echoFrame = CreateFrame("Frame")
echoFrame:SetScript("OnEvent", function(_, event, ...)
	local parts = {}
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		parts[i] = issecretvalue(v) and ("<secret " .. type(v) .. ">") or tostring(v)
	end
	print("|cFFFF8800TRB OtherBars:|r " .. event .. "(" .. table.concat(parts, ", ") .. ")")
end)

function TRB.Functions.OtherBars:PrintDiagnostics()
	local settings = GetActiveSettings()
	print("|cFFFF8800TRB OtherBars:|r settings=" .. tostring(settings ~= nil) .. " compositeKey=" .. tostring(TRB.Data.character and TRB.Data.character.compositeKey) .. " updater=" .. tostring(updaterFrame:IsShown()))
	for _, entry in ipairs(BARS) do
		local barSettings, colors, visibility = GetBarConfig(entry.key)
		local group, node = GetGroupNode(entry.key)
		print(string.format("  %-10s bar=%s colors=%s vis=%s enabled=%s never=%s always=%s whenActive=%s forceHidden=%s group=%s node=%s active=%s max=%s available=%s swingLength=%s",
			entry.key, tostring(barSettings ~= nil), tostring(colors ~= nil), tostring(visibility ~= nil), tostring(IsEnabled(visibility)),
			tostring(visibility and visibility.neverShow), tostring(visibility and visibility.alwaysShow), tostring(visibility and visibility.conditions and visibility.conditions.whenActive),
			tostring(visibility ~= nil and IsForceHidden(entry.key, visibility)), tostring(group ~= nil), tostring(node ~= nil), tostring(active[entry.key]), tostring(mirrorMax[entry.key]),
			tostring(IsAvailable(entry.key)), tostring(swingLength[entry.key])))
	end
	if TRB.Flavor.swingTimers then
		local mainSpeed, offSpeed, rangedSpeed = UnitAttackSpeed("player")
		local secretSpeed = function(v) return issecretvalue(v) and ("<secret " .. type(v) .. ">") or tostring(v) end
		local swingEvent = TRB.Flavor.blizzardSwingTimer and "PLAYER_SWING" or "COMBAT_LOG_EVENT_UNFILTERED"
		local swingEventFrame = TRB.Flavor.blizzardSwingTimer and eventFrame or combatLogSwingFrame
		print(string.format("  UnitAttackSpeed = %s, %s, %s %s registered=%s", secretSpeed(mainSpeed), secretSpeed(offSpeed), secretSpeed(rangedSpeed), swingEvent, tostring(swingEventFrame:IsEventRegistered(swingEvent))))
		for _, entry in ipairs(BARS) do
			if entry.kind == "swing" then
				local itemId = GetInventoryItemID("player", entry.slot)
				local frame = entry.blizzardFrame ~= nil and _G[entry.blizzardFrame] or nil
				print(string.format("  %s slot %d item=%s classID=%s weapon=%s blizzardFrame=%s parentIsHolder=%s shown=%s", entry.key, entry.slot, tostring(itemId),
					tostring(itemId and select(6, C_Item.GetItemInfoInstant(itemId))), tostring(SlotHoldsWeapon(entry.slot)), tostring(frame ~= nil),
					tostring(frame ~= nil and blizzardSwingHolder ~= nil and frame:GetParent() == blizzardSwingHolder), tostring(frame ~= nil and frame:IsShown())))
			end
		end
	end
	if GetMirrorTimerInfo ~= nil then
		for i = 1, MIRROR_TIMER_COUNT do
			local timer, value, maxValue, scale, paused, label = GetMirrorTimerInfo(i)
			print(string.format("  GetMirrorTimerInfo(%d) = %s, %s, %s, %s, %s, %s", i, tostring(timer), tostring(value), tostring(maxValue), tostring(scale), tostring(paused), tostring(label)))
		end
		for _, entry in ipairs(BARS) do
			if entry.timerName ~= nil then
				local progress = GetMirrorTimerProgress(entry.timerName)
				print("  GetMirrorTimerProgress(" .. entry.timerName .. ") = " .. (issecretvalue(progress) and ("<secret " .. type(progress) .. ">") or tostring(progress)))
			end
		end
	end
	local container = MirrorTimerContainer
	print("  MirrorTimerContainer=" .. tostring(container ~= nil) .. " mirrorTimers=" .. tostring(container and container.mirrorTimers ~= nil) .. " MirrorTimer_Show=" .. tostring(MirrorTimer_Show ~= nil) .. " hooks=" .. tostring(mirrorHooksInstalled) .. " registered=" .. tostring(eventFrame:IsEventRegistered("MIRROR_TIMER_START")))
	local function describe(v)
		return issecretvalue(v) and ("<secret " .. type(v) .. ">") or tostring(v)
	end
	print(string.format("  GCD spell %d: DoesSpellExist=%s GetSpellInfo=%s GetSpellCooldownDuration=%s", GCD_SPELL_ID,
		tostring(C_Spell.DoesSpellExist and C_Spell.DoesSpellExist(GCD_SPELL_ID)), tostring(C_Spell.GetSpellInfo(GCD_SPELL_ID) ~= nil), tostring(C_Spell.GetSpellCooldownDuration ~= nil)))
	local cooldown = C_Spell.GetSpellCooldown(GCD_SPELL_ID)
	print(string.format("  GetSpellCooldown: %s startTime=%s duration=%s isEnabled=%s modRate=%s", tostring(cooldown ~= nil),
		describe(cooldown and cooldown.startTime), describe(cooldown and cooldown.duration), describe(cooldown and cooldown.isEnabled), describe(cooldown and cooldown.modRate)))
	local durationObject = ReadGcdDurationObject()
	print(string.format("  DurationObject: %s GetTotalDuration=%s GetRemainingDuration=%s", tostring(durationObject),
		describe(durationObject and durationObject.GetTotalDuration and durationObject:GetTotalDuration()), describe(durationObject and durationObject.GetRemainingDuration and durationObject:GetRemainingDuration())))
	local _, gcdNode = GetGroupNode("gcd")
	print(string.format("  node SetTimerDuration=%s Enum.StatusBarTimerDirection=%s GetCurrentGCDTime=%s events=%s",
		tostring(gcdNode ~= nil and gcdNode.SetTimerDuration ~= nil), tostring(Enum.StatusBarTimerDirection ~= nil), describe(TRB.Functions.Character:GetCurrentGCDTime()), tostring(eventFrame:IsEventRegistered("SPELL_UPDATE_COOLDOWN"))))
	echoMirrorEvents = not echoMirrorEvents
	echoGcd = echoMirrorEvents
	local echoEvents = { "MIRROR_TIMER_START", "MIRROR_TIMER_STOP", "MIRROR_TIMER_PAUSE" }
	if TRB.Flavor.blizzardSwingTimer then
		for _, event in ipairs({ "PLAYER_SWING", "WEAPON_SLOT_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_SWING_RANGE_UPDATE" }) do
			echoEvents[#echoEvents + 1] = event
		end
	end
	for _, event in ipairs(echoEvents) do
		if echoMirrorEvents then
			echoFrame:RegisterEvent(event)
		else
			echoFrame:UnregisterEvent(event)
		end
	end
	print("  MIRROR_TIMER_*, PLAYER_SWING, and GCD echo " .. (echoMirrorEvents and "ON: cast something, swing at something, or swim underwater, then paste the lines it prints" or "OFF"))
end

---Registers the events these bars need, then resolves the initial display. The GCD events are the only
---high-frequency ones, so they are registered only while that bar is enabled.
function TRB.Functions.OtherBars:Enable()
	eventFrame:RegisterEvent("MIRROR_TIMER_START")
	eventFrame:RegisterEvent("MIRROR_TIMER_STOP")
	eventFrame:RegisterEvent("MIRROR_TIMER_PAUSE")
	eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
	eventFrame:RegisterUnitEvent("UNIT_ENTERED_VEHICLE", "player")
	eventFrame:RegisterUnitEvent("UNIT_EXITED_VEHICLE", "player")
	if TRB.Flavor.swingTimers then
		eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
		eventFrame:RegisterEvent("WEAPON_SLOT_CHANGED")
	end
	self:SyncGcdEvents()

	InstallMirrorTimerHooks()
	SyncMirrorTimers()
	self:RefreshVisibility()
end

---Registers or drops the GCD-start events to match whether the GCD bar is enabled, so a user who never
---turns it on pays nothing for SPELL_UPDATE_COOLDOWN.
function TRB.Functions.OtherBars:SyncGcdEvents()
	local _, _, visibility = GetBarConfig("gcd")
	if IsEnabled(visibility) then
		eventFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED_QUIET", "player")
	else
		eventFrame:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_FAILED")
		eventFrame:UnregisterEvent("UNIT_SPELLCAST_FAILED_QUIET")
	end
end

---Unregisters everything and tears down every bar.
function TRB.Functions.OtherBars:Disable()
	eventFrame:UnregisterAllEvents()
	if TRB.Flavor.swingTimers and not TRB.Flavor.blizzardSwingTimer then
		SyncCombatLogSwingEvents(false, false)
	end
	for _, entry in ipairs(BARS) do
		active[entry.key] = nil
		fadeStart[entry.key] = nil
		forceHidden[entry.key] = nil
		mirrorMax[entry.key] = nil
		swingStart[entry.key] = nil
		swingLength[entry.key] = nil
		ApplyHiddenState(entry.key)
	end
	gcdDuration = nil
	gcdExpiry = nil
	fsrFrame:UnregisterAllEvents()
	fsrExpiry = nil
	updaterFrame:Hide()
	self:UpdateBlizzardMirrorTimerVisibility()
	self:UpdateBlizzardSwingTimerVisibility()
end

---The bar keys this module renders, in tab order.
---@return table[]
function TRB.Functions.OtherBars:GetBars()
	return BARS
end

---Whether a given bar's timer is currently running.
---@param barKey string
---@return boolean
function TRB.Functions.OtherBars:IsBarActive(barKey)
	return active[barKey] == true
end

---Whether mana regen is paused by a recent mana spend, whether or not the bar is up yet.
---@return boolean
function TRB.Functions.OtherBars:IsFiveSecondRuleRunning()
	return fsrExpiry ~= nil and GetTime() < fsrExpiry
end

---Whether a bar is fading out after its timer ended.
---@param barKey string
---@return boolean
function TRB.Functions.OtherBars:IsFadingOut(barKey)
	return fadeStart[barKey] ~= nil
end

---Whether any Other Bar is fading out after its timer ended.
---@return boolean
function TRB.Functions.OtherBars:IsAnyFadingOut()
	return next(fadeStart) ~= nil
end

---Wakes the parked updater when a bar should now rest visible: a show condition changing only marks
---visibility dirty, so ProcessBars calls this. Edit Mode previews these bars as ProcessBars entries.
---@param settings table? # The composed active display settings, read here unless passed in
function TRB.Functions.OtherBars:EnsureIdleState(settings)
	if not updaterFrame:IsShown() and NeedsUpdater(settings) then
		ForceThrottleTick()
		updaterFrame:Show()
	end
end

---Whether any Other Bar is on screen, running or resting. Its anchored bar text depends on this.
---@return boolean
function TRB.Functions.OtherBars:IsRendering()
	for _, entry in ipairs(BARS) do
		local group = GetGroupNode(entry.key)
		if group ~= nil and group.isVisible then
			return true
		end
	end
	return false
end

---Whether any Other Bar's timer is running. Bar text uses this to decide whether a per-frame refresh
---is worth doing at all.
---@return boolean
function TRB.Functions.OtherBars:HasActiveTimer()
	return next(active) ~= nil or fsrExpiry ~= nil or (rangedSwingEnd ~= nil and self:IsRangedShotPending())
end

---Seconds until the next ranged shot can fire, counting the stand-still time movement adds. 0 when nothing is pending.
---@return number
function TRB.Functions.OtherBars:GetRangedSwingReadyRemaining()
	return GetRangedReadyRemaining(GetTime())
end

---Whether a ranged shot is still counting down, including one movement holds past its swing's end.
---@return boolean
function TRB.Functions.OtherBars:IsRangedShotPending()
	return rangedSwingEnd ~= nil and GetRangedReadyRemaining(GetTime()) > 0
end

---Returns the live remaining and total seconds for a bar's timer, or nils when it isn't running.
---The mirror timers report plain numbers; the GCD's come from its DurationObject and may be SECRET,
---so callers must only nil-check and string.format them -- never compare or do arithmetic.
---@param barKey string
---@return any? remaining, any? total
function TRB.Functions.OtherBars:GetTimerValues(barKey)
	-- The pause counts down before its Show Below window opens too.
	if barKey == "fiveSecondRule" then
		if fsrExpiry == nil then
			return nil, nil
		end
		return math.max(0, fsrExpiry - GetTime()), TRB.Flavor.fiveSecondRule.duration
	end
	if not active[barKey] then
		return nil, nil
	end
	if barKey == "gcd" then
		if gcdDuration == nil then
			return nil, nil
		end
		return gcdDuration:GetRemainingDuration(), gcdDuration:GetTotalDuration()
	end
	local entry = BAR_BY_KEY[barKey]
	if entry ~= nil and entry.kind == "swing" then
		local length = swingLength[barKey]
		if length == nil then
			return nil, nil
		end
		return math.max(0, swingStart[barKey] + length - GetTime()), length
	end
	if entry == nil or entry.timerName == nil then
		return nil, nil
	end
	local progress = GetMirrorTimerProgress(entry.timerName)
	if progress == nil then
		return nil, mirrorMax[barKey]
	end
	return progress / 1000, mirrorMax[barKey]
end

---Whether a bar holds layout space: enabled, available, and not hidden by Item not equipped.
---@param barKey string
---@param visibility table?
---@return boolean
function TRB.Functions.OtherBars:IsEnabledForLayout(barKey, visibility)
	return IsEnabled(visibility) and IsAvailable(barKey) and not IsHiddenByMissingItem(barKey, visibility)
end
