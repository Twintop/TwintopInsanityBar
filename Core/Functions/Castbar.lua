local _, TRB = ...
TRB.Functions = TRB.Functions or {}

--[[
	Functions.Castbar: the render + event bridge for the player's and the pet's cast bars, one renderer each.
	Each drives its unit's TRB.Classes.Castbar model from UNIT_SPELLCAST_* events (the player's fed by
	Functions/SpellCast.lua), places the static overlays/threshold lines (latency, pushback,
	channel ticks, empower stages) once per cast, and runs a dedicated per-frame updater for a
	smooth fill and the show/hide fade. Bar text values are exposed separately by Functions/BarText.
	Also hooks the C_TradeSkillUI craft calls to merge bulk crafting into one channel-style bar.
]]

---@class TRB.Functions.CastbarRenderer
---@field public unit string # "player" or "pet"
---@field public barKey string # The bar's group, settings, visibility, model, and indicator key
---@field public isPlayer boolean
---@field public isRunning boolean # Whether the updater frame is shown and ticking
---@field public visibilitySinceLastUpdate number # Seconds since the last throttled visibility pass
---@field public fadeOutStart number? # GetTime() of the cast end a fade-out is running from
---@field public fillComplete { from: number, to: number, remaining: number }? # Natural-finish fill animation; nil when none is running
---@field public frame Frame # Updater frame whose OnUpdate drives the fill
---@field private _cachedBarSettings TRB.Classes.Settings.CastbarBar? # Settings resolved by the last visibility pass
---@field private _cachedColors table?
---@field private _cachedVisibility trbBarVisibilitySetting?
---@field private _cachedEnabled boolean? # IsEnabled from the last visibility pass
---@field private _cachedForceHidden boolean? # IsForceHidden from the last visibility pass
---@field private _cachedIdleAlpha number? # Resting alpha from the last idle visibility pass
---@field private _castForceHidden boolean? # Whether the last visibility pass hid the bar
---@field private _renderedFrame StatusBar? # Node frame the current cast was drawn on, so a rebuilt group redraws
---@field private _renderedIndicatorVersion integer?
---@field private _renderedTargetColor string?
---@field private _renderedDurationVersion integer?
---@field private _renderedSegmented boolean? # Whether the current cast was set up with the segmented empower fill
---@field private _renderedHideVersion integer? # Group hideVersion when the icon and shield were last asserted
---@field private _renderedBarSettings table? # Settings the icon and shield were last asserted from
---@field private _renderedActiveAlpha number?
---@field private _nextStageTime number? # GetTime() a single-color empower next changes stage color
---@field private _steadyGroup TRB.Classes.BarGroup? # The group on screen while frames between ticks have nothing to do; see SetSteady
---@field private _steadyUntil number # GetTime() until which that holds
---@field private _restingEpoch integer? # The node's valueEpoch when the idle bar was last put to rest
---@field private _restingHideVersion integer? # Group hideVersion then
---@field private _restingAlpha number?
---@field private _restingIcon boolean?
local CastbarRenderer = {}
CastbarRenderer.__index = CastbarRenderer

-- Seconds between two looks at the settings, conditions, and colors, as for every other bar. A cast event doesn't wait for one.
local VISIBILITY_THROTTLE = 0.05

-- Seconds past its end a cast stays up waiting for its own STOP event before the updater ends it.
local MISSED_STOP_GRACE = 0.25

---Creates the renderer for one unit's cast bar. Its updater frame drives the fill and self-healing
---visibility while the bar is on screen, and parks once idle.
---@param unit string # "player" or "pet"
---@param barKey string # The bar's group, settings, visibility, model, and indicator key
---@return TRB.Functions.CastbarRenderer
function CastbarRenderer:New(unit, barKey)
	local renderer = setmetatable({}, CastbarRenderer)
	renderer.unit = unit
	renderer.barKey = barKey
	renderer.isPlayer = unit == "player"
	renderer.isRunning = false
	-- Forces a full pass on the very first frame.
	renderer.visibilitySinceLastUpdate = VISIBILITY_THROTTLE
	-- GetTime() of the most recent cast end while a fade-out (fadeDelay/fadeDuration) is in progress.
	renderer.fadeOutStart = nil
	-- Latency makes the server fire the natural end-of-cast STOP a beat before GetTime() reaches endTime
	-- (the "safe to queue" window shown as the latency zone), so the fill would otherwise freeze a few
	-- percent short and fade from there. On a natural finish we keep advancing the fill to done across the
	-- fade instead. { from, to, remaining }; nil when no completion is animating. See CaptureCompletion.
	renderer.fillComplete = nil
	renderer.frame = CreateFrame("Frame")
	renderer.frame:Hide()
	renderer.frame:SetScript("OnUpdate", function(_, sinceLastUpdate)
		renderer:OnFrameUpdate(sinceLastUpdate)
	end)
	return renderer
end

---The cast model this bar renders.
---@return TRB.Classes.Castbar?
function CastbarRenderer:GetModel()
	return TRB.Data[self.barKey]
end
-- Whether the re-assert hooks (OnShow, SetParent) have been installed on PlayerCastingBarFrame.
local blizzardCastbarHookInstalled = false
-- Permanently-hidden holder frame the Blizzard cast bar gets reparented under, and its original
-- parent for restoring. Reparenting is taint-safe (C-side only, no Blizzard Lua runs), unlike SetUnit.
local blizzardCastbarHolder = nil
local blizzardCastbarOriginalParent = nil
-- Set while we drive SetParent ourselves, so the SetParent hook ignores our own calls.
local blizzardCastbarReparenting = false

-- Bulk crafting: the queued craft count (numCasts, argument 2 of every C_TradeSkillUI craft call) is
-- captured here and consumed by the next tradeskill UNIT_SPELLCAST_START. Timestamped so a queue whose
-- cast never starts (e.g. missing reagents) can't leak onto a later, unrelated craft.
local pendingCraftCount = nil
local pendingCraftTime = 0
local PENDING_CRAFT_WINDOW = 5.0

local function OnCraftQueued(_, numCasts)
	local count = tonumber(numCasts)
	pendingCraftCount = (count ~= nil and count > 0) and math.floor(count) or nil
	pendingCraftTime = GetTime()
end

for _, craftFunction in ipairs({ "CraftRecipe", "CraftSalvage", "CraftEnchant" }) do
	if type(C_TradeSkillUI[craftFunction]) == "function" then
		hooksecurefunc(C_TradeSkillUI, craftFunction, OnCraftQueued)
	end
end

---Takes (and clears) the pending bulk-craft count, if still fresh.
---@return integer?
local function ConsumePendingCraftCount()
	local count = pendingCraftCount
	pendingCraftCount = nil
	if count ~= nil and GetTime() - pendingCraftTime <= PENDING_CRAFT_WINDOW then
		return count
	end
	return nil
end

---Whether the player's active cast is a tradeskill (profession craft) cast.
---@return boolean
local function IsTradeskillCast()
	local isTradeSkill = select(6, UnitCastingInfo("player"))
	return not issecretvalue(isTradeSkill) and isTradeSkill == true
end

---Returns the form-resolved display settings (on Druid the form's spec, per GetActiveDisplayCompositeKey),
---the castbar bar settings, and castbar colors (or nils).
---@return table? settings, table? barSettings, table? colors
function CastbarRenderer:GetActiveSettings()
	local settings = TRB.Functions.Class:GetActiveDisplaySettings()
	if settings == nil then
		return nil, nil, nil
	end
	local barSettings = settings.bars and settings.bars[self.barKey]
	local colors = settings.colors and settings.colors.bars and settings.colors.bars[self.barKey]
	return settings, barSettings, colors
end

---Returns this bar's visibility entry (displayBar[barKey]) from the given (or active) composed settings.
---@param settings table?
---@return table?
function CastbarRenderer:GetVisibilitySettings(settings)
	if settings == nil then
		settings = TRB.Functions.Class:GetActiveDisplaySettings()
	end
	return settings and settings.displayBar and settings.displayBar[self.barKey]
end

---Whether the castbar is enabled at all: "Never Show" -- or no show options checked at all (not Always
---Show, no cast-type conditions) -- fully disables castbar processing: the model stays idle, no events are
---tracked, and the Blizzard cast bar is not suppressed. Exactly like the old opt-in checkbox being unchecked.
---@param visibility table?
---@return boolean
function CastbarRenderer:IsEnabled(visibility)
	if not self:IsAvailable() then
		return false
	end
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
	return conditions.casting == true or conditions.channeling == true or conditions.empowered == true
end

---Whether this bar's unit can have one on the active spec: the player always, and the pet only on a spec
---with one whose granting talent, if any, is picked.
---@return boolean
function CastbarRenderer:IsAvailable()
	if self.isPlayer then
		return true
	end
	local character = TRB.Data.character
	return TRB.Classes.BarTypeRegistry:SpecHasPet(character.classId, character.specId)
		and not TRB.Functions.Bar:IsBarTalentGatedHidden(self.barKey)
end

---Whether another addon already manages/hides the Blizzard cast bar: unit cleared (SetUnit(nil)),
---cast events unregistered (UnregisterAllEvents), or parked under a foreign hidden parent. Leave
---such a bar alone -- suppressing it would start an ownership fight over the frame.
---@return boolean
local function IsBlizzardCastbarExternallyManaged()
	if PlayerCastingBarFrame.unit == nil then
		return true
	end
	if not PlayerCastingBarFrame:IsEventRegistered("UNIT_SPELLCAST_START") then
		return true
	end
	local parent = PlayerCastingBarFrame:GetParent()
	if parent == nil or parent == blizzardCastbarHolder then
		return false
	end
	-- A Blizzard parent is legitimately hidden at times (vehicle, Edit Mode relayout, early login), so only an
	-- anonymous hidden parent -- what another addon's holder frame looks like -- counts as foreign ownership.
	return parent:GetName() == nil and not parent:IsVisible()
end

---Hides or restores the default Blizzard cast bar per the active spec's settings: hidden while
---`bars.castbar.disableBlizzardCastbar` is set and the addon castbar is enabled (see IsEnabled).
---Checked on load/spec/talent changes, option toggles, and the Blizzard bar's own OnShow/SetParent.
---@param settings table? # Composed spec settings to evaluate; defaults to the active display settings (pass explicitly during spec activation, before the composite key is stamped)
function CastbarRenderer:UpdateBlizzardCastbarVisibility(settings)
	if not self.isPlayer or PlayerCastingBarFrame == nil then
		return
	end
	if settings == nil then
		settings = TRB.Functions.Class:GetActiveDisplaySettings()
	end
	local barSettings = settings and settings.bars and settings.bars[self.barKey]
	local visibility = self:GetVisibilitySettings(settings)
	local shouldDisable = barSettings ~= nil and barSettings.disableBlizzardCastbar == true and self:IsEnabled(visibility)
	-- Blizzard re-parents the cast bar back to UIParent on spec/talent changes (Edit Mode relayout),
	-- so compare actual parentage rather than a cached flag.
	local currentlyDisabled = blizzardCastbarHolder ~= nil and PlayerCastingBarFrame:GetParent() == blizzardCastbarHolder
	if shouldDisable == currentlyDisabled then
		return
	end
	if shouldDisable then
		-- Another addon already manages the Blizzard bar: don't fight it for the frame.
		if IsBlizzardCastbarExternallyManaged() then
			return
		end
		if blizzardCastbarHolder == nil then
			blizzardCastbarHolder = CreateFrame("Frame")
			blizzardCastbarHolder:Hide()
		end
		blizzardCastbarOriginalParent = PlayerCastingBarFrame:GetParent()
		blizzardCastbarReparenting = true
		PlayerCastingBarFrame:SetParent(blizzardCastbarHolder)
		blizzardCastbarReparenting = false
		if not blizzardCastbarHookInstalled then
			blizzardCastbarHookInstalled = true
			-- Backstop for a bar that becomes visible without a re-parent.
			PlayerCastingBarFrame:HookScript("OnShow", function()
				TRB.Functions.Castbar:UpdateBlizzardCastbarVisibility()
			end)
			-- Blizzard re-parents the bar back on its own (Edit Mode relayout, player-frame re-attach), which
			-- reveals it until something re-hides it. Re-park in the same call, before it can render a frame.
			hooksecurefunc(PlayerCastingBarFrame, "SetParent", function()
				if blizzardCastbarReparenting or blizzardCastbarHolder == nil
					or PlayerCastingBarFrame:GetParent() == blizzardCastbarHolder then
					return
				end
				TRB.Functions.Castbar:UpdateBlizzardCastbarVisibility()
			end)
		end
	else
		blizzardCastbarReparenting = true
		PlayerCastingBarFrame:SetParent(blizzardCastbarOriginalParent or UIParent)
		blizzardCastbarReparenting = false
	end
end

---Applies an enabled-state change from recomposed settings: tears down any active render when the
---castbar is now disabled, then re-evaluates Blizzard cast bar suppression. Idempotent.
---@param settings table? # Composed spec settings; defaults to the form-resolved display settings
function CastbarRenderer:SyncEnabledState(settings)
	if settings == nil then
		settings = TRB.Functions.Class:GetActiveDisplaySettings()
	end
	if not self:IsEnabled(self:GetVisibilitySettings(settings)) then
		local model = self:GetModel()
		if model ~= nil and model:IsActive() then
			model:Stop()
		end
		self:EndRender()
	else
		-- Settings may have changed while a cast is still on screen: force the updater's next frame to be a
		-- full throttle tick so it re-resolves the new settings/visibility instead of the cached ones.
		self.visibilitySinceLastUpdate = VISIBILITY_THROTTLE
	end
	self:UpdateBlizzardCastbarVisibility(settings)
end

---Whether the given cast state ("cast"/"channel"/"empower") may show per the visibility conditions.
---@param visibility table?
---@param state string
---@return boolean
function CastbarRenderer:IsCastTypeAllowed(visibility, state)
	if visibility == nil or visibility.neverShow == true then
		return false
	end
	if visibility.alwaysShow then
		return true
	end
	local conditions = visibility.conditions
	if conditions == nil then
		return true
	end
	if state == "channel" then
		return conditions.channeling == true
	elseif state == "empower" then
		return conditions.empowered == true
	end
	return conditions.casting == true
end

---Whether a hard-hide condition (In Vehicle, Dead) currently suppresses the castbar display. The model keeps
---tracking while force-hidden so the bar reappears mid-cast when the condition clears.
---@param visibility table?
---@return boolean
function CastbarRenderer:IsForceHidden(visibility)
	local hideConditions = visibility and visibility.hideConditions
	if hideConditions == nil then
		return false
	end
	if hideConditions.inVehicle == true and UnitInVehicle("player") == true then
		return true
	end
	if hideConditions.isDead == true and UnitIsDeadOrGhost("player") == true then
		return true
	end
	return false
end

---Container alpha to rest at while no cast is active: activeAlpha when Always Show, else inactiveAlpha.
---0 whenever the castbar is disabled (Never Show / nothing checked).
---@param visibility table?
---@return number # 0..1
function CastbarRenderer:GetIdleAlpha(visibility)
	if visibility == nil or not self:IsEnabled(visibility) then
		return 0
	end
	-- With no pet out there is nothing for the pet's bar to rest on.
	if not self.isPlayer and not UnitExists(self.unit) then
		return 0
	end
	if visibility.alwaysShow then
		return (visibility.activeAlpha or 100) / 100
	end
	return (visibility.inactiveAlpha or 0) / 100
end

---Whether the castbar has anything on screen: active cast, fade-out, or idle at a visible alpha. Broader
---than the model's IsActive(), which drops the instant a cast stops; ProcessBars gates bar text on this.
---@return boolean
function CastbarRenderer:IsRendering()
	local model = self:GetModel()
	if model ~= nil and model:IsActive() then
		return true
	end
	if self.fadeOutStart ~= nil then
		return true
	end
	return self:GetIdleAlpha(self:GetVisibilitySettings(nil)) > 0
end

---Whether a finished cast is still on screen working through its fade. Bar text anchored to the castbar
---holds its last frame while this is true, rather than blanking the tick the cast ends.
---@return boolean
function CastbarRenderer:IsFadingOut()
	return self.fadeOutStart ~= nil
end

---Returns the castbar BarGroup, or nil if not constructed.
---@return TRB.Classes.BarGroup?
function CastbarRenderer:GetGroup()
	local barGroups = TRB.Frames.barGroups
	return barGroups and barGroups[self.barKey] or nil
end

---Returns the castbar's single node, or nil.
---@return TRB.Classes.BarNode?
function CastbarRenderer:GetNode()
	local group = self:GetGroup()
	return group and group:GetNode(1) or nil
end

-- Built-in tick profiles are static code data (the global set plus the active spec's registered set),
-- resolved from code -- NOT persisted -- so edits to the definitions always take effect on reload. Each
-- spec's resolved table is cached after the first lookup (keyed by compositeKey, like tickModifiersCache).
---@type table<string, table<integer, TRB.Classes.Settings.CastbarTickProfile>>
local tickProfilesCache = {}

---Returns the active spec's built-in tick profiles keyed by spellId (global profiles overlaid with the
---spec's own, spec winning on collision), or nil when no character/spec context is available.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>?
local function GetBuiltInTickProfiles()
	local character = TRB.Data.character
	local key = character and character.compositeKey
	if key == nil then
		return nil
	end
	local profiles = tickProfilesCache[key]
	if profiles == nil then
		profiles = TRB.Flavor.DefaultCastbarTickProfiles()
		local registry = TRB.Data.castbarTickProfilesRegistry
		local getter = registry and registry[key]
		if type(getter) == "function" then
			TRB.Functions.Table:Merge(profiles, getter())
		end
		tickProfilesCache[key] = profiles
	end
	return profiles
end

---Resolves a channel tick profile for a spellId from the active spec's built-in code data.
---@param barSettings table?
---@param spellId integer?
---@return table?
function CastbarRenderer:GetTickProfile(barSettings, spellId)
	if barSettings == nil or spellId == nil or issecretvalue(spellId) then
		return nil
	end
	local profiles = GetBuiltInTickProfiles()
	if profiles == nil then
		return nil
	end
	return profiles[spellId]
end

---A talent/set/buff-conditional tick rule for a channeled spell, registered per spec in
---TRB.Data.castbarTickModifiersRegistry (code data, not settings; keyed "class_spec" like the profiles
---registry). bonusTicks: a number is a flat bonus whenever the rule's conditions hold; a table is the TOTAL
---bonus keyed by talent rank (unmapped ranks resolve to 0). tickMultiplier scales the count instead of
---adding to it (e.g. Double Tap's 80% more shots). Every rule's flat bonus lands before any multiplier, so
---a multiplier scales the count the other talents already built. Rules only apply to fixedCount profiles.
---bonusDuration shortens/lengthens the channel alongside its tick change (e.g. Cenarius' Guidance takes
---Convoke to 3s/12 ticks); it only feeds the reconstructed duration, since authoritative channel timing
---already reflects the talent.
---A rule may be gated by any combination of talent, set bonus and buff; all of the conditions it sets must
---hold. Rank-keyed bonus tables only make sense on a talent-gated rule -- without a talentId every rule
---evaluates at rank 1.
---@class TRB.Classes.CastbarTickModifier
---@field public talentId integer? # Talent (definition spellId) gating this rule, checked via the TRB.Data.talents cache
---@field public setBonus string? # When set, the player must have setBonusPieces of this class set (a TRB.Data.itemSetRegistry key) equipped
---@field public setBonusPieces integer? # Pieces the setBonus rule requires, defaults to 2
---@field public buffId integer? # When set, the player must also have this buff when the channel starts (checked against the spec's tracked snapshot when one exists, else a live aura scan)
---@field public bonusTicks (number|table<integer, number>)? # Flat bonus ticks (may be negative); omit on a multiplier-only rule
---@field public bonusDuration (number|table<integer, number>)? # Flat unhasted seconds added to baseDuration (may be negative); a table is the TOTAL bonus keyed by talent rank
---@field public tickMultiplier number? # Multiplies the tick count (post-bonus), rounded to a whole tick

-- Modifier rules are static code data; each spec's getter result is cached after the first lookup
-- (false = spec has no registered modifiers).
---@type table<string, table<integer, TRB.Classes.CastbarTickModifier[]>|false>
local tickModifiersCache = {}

---Returns the active spec's tick modifier rules for a spellId, or nil when none are registered.
---@param spellId integer
---@return TRB.Classes.CastbarTickModifier[]?
local function GetTickModifiers(spellId)
	local character = TRB.Data.character
	local key = character and character.compositeKey
	if key == nil then
		return nil
	end
	local rules = tickModifiersCache[key]
	if rules == nil then
		local registry = TRB.Data.castbarTickModifiersRegistry
		local getter = registry and registry[key]
		rules = type(getter) == "function" and getter() or false
		tickModifiersCache[key] = rules
	end
	return rules and rules[spellId] or nil
end

---Evaluates one modifier rule against live talent/gear/buff state.
---@param rule TRB.Classes.CastbarTickModifier
---@return number # Flat bonus ticks this rule contributes (0 when its conditions aren't met)
---@return number # Tick count multiplier this rule contributes (1 when its conditions aren't met)
---@return number # Flat bonus duration in seconds this rule contributes (0 when its conditions aren't met)
local function EvaluateTickModifier(rule)
	local rank = 1
	if rule.talentId ~= nil then
		local talents = TRB.Data.talents
		local talent = talents and talents.talents and talents.talents[rule.talentId] or nil
		if talent == nil or not talent:IsActive() then
			return 0, 1, 0
		end
		rank = talent.currentRank
	end
	if rule.setBonus ~= nil and not TRB.Functions.Item:HasSetBonus(rule.setBonus, rule.setBonusPieces) then
		return 0, 1, 0
	end
	if rule.buffId ~= nil then
		-- Prefer the spec's tracked snapshot (handles secret aura data via instance-id binding);
		-- fall back to a live aura scan for buffs no spec module tracks.
		local snapshotData = TRB.Data.snapshotData
		local snapshot = snapshotData and snapshotData.snapshots and snapshotData.snapshots[rule.buffId]
		if snapshot ~= nil then
			if not snapshot.buff.isActive then
				return 0, 1, 0
			end
		elseif TRB.Functions.Aura:FindBuffById(rule.buffId) == nil then
			return 0, 1, 0
		end
	end
	local bonus = rule.bonusTicks
	if type(bonus) == "table" then
		bonus = bonus[rank] or 0
	end
	local bonusDuration = rule.bonusDuration
	if type(bonusDuration) == "table" then
		bonusDuration = bonusDuration[rank] or 0
	end
	return bonus or 0, rule.tickMultiplier or 1, bonusDuration or 0
end

-- Supercharged (charged) combo point slots, tracked because a finisher's charged point is already gone
-- from GetUnitChargedPowerPoints by the time UNIT_SPELLCAST_CHANNEL_START fires: with two supercharged
-- points the API reports the one left over, with one it reports none at all. Keeping the previous set (and
-- when it last changed) lets a channel start tell "this cast just consumed one" apart from "there were
-- none", which the live reading alone cannot do.
---@type integer[]
local chargedPoints = {}
---@type integer[]
local previousChargedPoints = {}
local chargedPointsChangedAt = 0

-- How recently the charged set must have changed for that change to be attributable to the cast starting
-- now. The consuming update and CHANNEL_START arrive together; a GCD separates them from any earlier cast.
local CHARGED_POINT_CONSUME_GRACE = 0.5

-- Not every client has charged combo points, and registering an event the client doesn't know errors.
local hasChargedPoints = C_EventUtils.IsEventValid("UNIT_POWER_POINT_CHARGE") == true

---Reads the player's charged combo point slot indices, dropping any the game hides.
---@return integer[]
local function ReadChargedPoints()
	local indices = {}
	if not hasChargedPoints then
		return indices
	end
	local read = GetUnitChargedPowerPoints("player")
	if read ~= nil then
		for i = 1, #read do
			local index = read[i]
			if index ~= nil and not issecretvalue(index) then
				indices[#indices + 1] = index
			end
		end
	end
	return indices
end

local chargedPointsFrame = CreateFrame("Frame")
if hasChargedPoints then
	chargedPointsFrame:RegisterUnitEvent("UNIT_POWER_POINT_CHARGE", "player")
	chargedPointsFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
end
chargedPointsFrame:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then
		-- Charge events only fire on a change, so seed from the live state: a reload mid-charge would
		-- otherwise leave the tracker blind until the next charge came along.
		chargedPoints = ReadChargedPoints()
		previousChargedPoints = chargedPoints
		return
	end
	previousChargedPoints = chargedPoints
	chargedPoints = ReadChargedPoints()
	chargedPointsChangedAt = GetTime()
end)

---Counts charged slots that are filled by (and so spendable from) the given combo point count.
---@param indices integer[]
---@param comboPoints integer
---@return integer
local function CountSpendableChargedPoints(indices, comboPoints)
	local count = 0
	for i = 1, #indices do
		if indices[i] <= comboPoints then
			count = count + 1
		end
	end
	return count
end

---Whether the finisher starting now spends a supercharged combo point. The live set answers this whenever
---a charged point survives the cast; when it comes back empty, the previous set does -- but only if it
---changed just now, which is what tells a point consumed by this cast apart from one spent long ago.
---@param comboPoints integer
---@return boolean
local function SpendsChargedPoint(comboPoints)
	if CountSpendableChargedPoints(ReadChargedPoints(), comboPoints) > 0 then
		return true
	end
	if (GetTime() - chargedPointsChangedAt) > CHARGED_POINT_CONSUME_GRACE then
		return false
	end
	return CountSpendableChargedPoints(previousChargedPoints, comboPoints) > 0
end

---Resolves a per-cast tick count for a profile whose count varies (tickCountSource) rather than being a
---static tickCount. Read at channel start from the cached combo points, which still hold what the finisher is about to spend.
---@param profile table
---@return integer? # Tick count for this cast, nil when the resource can't be read
local function ResolveDynamicTickCount(profile)
	if profile.tickCountSource ~= "comboPointsSpent" or TRB.Data.resource2 ~= Enum.PowerType.ComboPoints then
		return nil
	end
	local comboPoints = TRB.Data.snapshotData.attributes.resource2
	if comboPoints == nil or issecretvalue(comboPoints) or comboPoints <= 0 then
		return nil
	end
	-- A finisher consumes a single supercharged combo point, spending it as more than one point and so
	-- ticking more than once, no matter how many are charged.
	local bonusPerCharged = profile.bonusTicksPerChargedPoint or 0
	if bonusPerCharged > 0 and SpendsChargedPoint(comboPoints) then
		return comboPoints + bonusPerCharged
	end
	return comboPoints
end

---Resolves the effective tick profile for a channel start: the baseline profile with its per-cast tick
---count resolved (when it has one) and any registered talent/set/buff-conditional bonus ticks applied.
---Returns a copy when either applies -- the built-in profile is never mutated. Call once per channel start
---and reuse via model.profile: the combo points a dynamic count reads, and buff-gated bonuses (e.g. a buff
---consumed by this very cast), are both gone by the time the channel is underway.
---@param barSettings table?
---@param spellId integer?
---@return table?
function CastbarRenderer:ResolveTickProfile(barSettings, spellId)
	local profile = self:GetTickProfile(barSettings, spellId)
	if profile == nil then
		return nil
	end

	-- An unreadable dynamic count leaves nothing to lay out: render the channel without tick marks.
	local dynamicCount
	if profile.tickCountSource ~= nil then
		dynamicCount = ResolveDynamicTickCount(profile)
		if dynamicCount == nil then
			return nil
		end
	end

	local baseCount = dynamicCount or profile.tickCount or 0
	local bonus = 0
	local multiplier = 1
	local durationBonus = 0
	local rules = GetTickModifiers(spellId)
	if rules ~= nil and profile.mode == "fixedCount" and baseCount > 0 then
		for _, rule in ipairs(rules) do
			local ruleBonus, ruleMultiplier, ruleDuration = EvaluateTickModifier(rule)
			bonus = bonus + ruleBonus
			multiplier = multiplier * ruleMultiplier
			durationBonus = durationBonus + ruleDuration
		end
	end
	if dynamicCount == nil and bonus == 0 and multiplier == 1 and durationBonus == 0 then
		return profile
	end

	local effective = {}
	for k, v in pairs(profile) do
		effective[k] = v
	end
	-- Flat bonuses land first: a multiplier (e.g. Double Tap) scales the count the talents already built.
	effective.tickCount = math.floor(((baseCount + bonus) * multiplier) + 0.5)
	if dynamicCount ~= nil then
		-- Only used to reconstruct the channel when the game reports secret times; the tick spacing itself
		-- comes from the authoritative duration.
		effective.baseDuration = (profile.baseTickRate or 0) * effective.tickCount
	elseif durationBonus ~= 0 and profile.baseDuration ~= nil then
		-- Talents that shorten the channel along with its ticks (e.g. Cenarius' Guidance). Only reached on a
		-- reconstructed channel; authoritative timing already reflects the talent.
		effective.baseDuration = math.max(profile.baseDuration + durationBonus, 0)
	end
	return effective
end

---Whether a pet channel's ticks can be placed exactly: a fixed count spread over the game's own channel
---timing. Any other mode, or a rebuilt duration, would lean on the player's haste instead of the pet's.
---@param unit string
---@param profile table
---@return boolean
local function HasReadablePetChannelTiming(unit, profile)
	if profile.mode ~= "fixedCount" then
		return false
	end
	local _, _, _, startMS, endMS = UnitChannelInfo(unit)
	return startMS ~= nil and endMS ~= nil and not issecretvalue(startMS) and not issecretvalue(endMS)
end

-- ============================================================================
-- Overlay / threshold-line texture pool (fraction-positioned against the node frame)
-- ============================================================================

---Lazily builds (and returns) the castbar overlay texture pool bound to the current node frame.
---Rebuilt if the node frame changed (e.g., bar groups were reconstructed).
---@param node TRB.Classes.BarNode
---@return table
local function GetOverlayPool(node)
	local frame = node.frame
	local pool = frame.trbCastbarOverlays
	if pool and pool.frame == frame then
		return pool
	end
	pool = { frame = frame, ticks = {}, empower = {}, segments = {} }
	-- Above the segment clip, so latency and pushback still draw over the empower fills.
	pool.zoneFrame = CreateFrame("Frame", nil, frame)
	pool.zoneFrame:SetAllPoints(frame)
	pool.zoneFrame:SetFrameLevel(frame:GetFrameLevel() + 2)
	pool.latency = pool.zoneFrame:CreateTexture(nil, "OVERLAY")
	pool.latency:SetColorTexture(1, 0, 0, 0.5)
	pool.latency:Hide()
	pool.pushback = pool.zoneFrame:CreateTexture(nil, "OVERLAY")
	pool.pushback:SetColorTexture(1, 0, 1, 0.5)
	pool.pushback:Hide()
	frame.trbCastbarOverlays = pool
	return pool
end

---Places a vertical (horizontal bar) or horizontal (vertical bar) line at a timeline fraction.
---@param tex table # Texture
---@param node TRB.Classes.BarNode
---@param frac number # Timeline fraction 0..1 (0 = fill start)
---@param isVertical boolean # True when the bar fills vertically
---@param thickness number # Configured thickness
local function PlaceLine(tex, node, frac, isVertical, thickness)
	thickness = TRB.Functions.Bar:RoundToPixels(thickness)
	local border = node.border or 0
	local w, h = node.width, node.height
	local innerW = math.max(1, w - 2 * border)
	local innerH = math.max(1, h - 2 * border)
	local fillDirection = node.fillDirection or "leftRight"
	-- At least half a line from either end, so none of it covers a border.
	local reach = thickness / 2 / (isVertical and innerH or innerW)
	frac = math.max(reach, math.min(frac, 1 - reach))
	tex:ClearAllPoints()
	if isVertical then
		local yFromBottom
		if fillDirection == "topBottom" then
			yFromBottom = border + (1 - frac) * innerH
		else
			yFromBottom = border + frac * innerH
		end
		tex:SetPoint("BOTTOMLEFT", node.frame, "BOTTOMLEFT", border, yFromBottom - thickness / 2)
		tex:SetSize(innerW, thickness)
	else
		local xFromLeft
		if fillDirection == "rightLeft" then
			xFromLeft = border + (1 - frac) * innerW
		else
			xFromLeft = border + frac * innerW
		end
		tex:SetPoint("BOTTOMLEFT", node.frame, "BOTTOMLEFT", xFromLeft - thickness / 2, border)
		tex:SetSize(thickness, innerH)
	end
end

---Places a filled region spanning timeline fractions [fA, fB] (fA < fB).
---@param tex table # Texture
---@param node TRB.Classes.BarNode
---@param fA number
---@param fB number
---@param isVertical boolean
local function PlaceRegion(tex, node, fA, fB, isVertical)
	local border = node.border or 0
	local w, h = node.width, node.height
	local innerW = math.max(1, w - 2 * border)
	local innerH = math.max(1, h - 2 * border)
	local fillDirection = node.fillDirection or "leftRight"
	if fA > fB then fA, fB = fB, fA end
	-- At least a pixel, kept off the border at the end, where a channel's first mark has no length of its own.
	local shortest = TRB.Functions.Bar:RoundToPixels(1) / (isVertical and innerH or innerW)
	fB = math.min(math.max(fB, fA + shortest), 1)
	fA = math.min(fA, fB - shortest)
	tex:ClearAllPoints()
	if isVertical then
		local y1, y2
		if fillDirection == "topBottom" then
			y1 = border + (1 - fB) * innerH
			y2 = border + (1 - fA) * innerH
		else
			y1 = border + fA * innerH
			y2 = border + fB * innerH
		end
		tex:SetPoint("BOTTOMLEFT", node.frame, "BOTTOMLEFT", border, y1)
		tex:SetSize(innerW, y2 - y1)
	else
		local x1, x2
		if fillDirection == "rightLeft" then
			x1 = border + (1 - fB) * innerW
			x2 = border + (1 - fA) * innerW
		else
			x1 = border + fA * innerW
			x2 = border + fB * innerW
		end
		tex:SetPoint("BOTTOMLEFT", node.frame, "BOTTOMLEFT", x1, border)
		tex:SetSize(x2 - x1, innerH)
	end
end

---Returns a pooled tick line texture at index i, creating it on demand.
local function GetTickTexture(pool, node, i)
	if pool.ticks[i] == nil then
		local t = node:GetMarkerFrame():CreateTexture(nil, "OVERLAY")
		t:SetDrawLayer("OVERLAY", 2)
		pool.ticks[i] = t
	end
	return pool.ticks[i]
end

---Returns a pooled empower stage line texture at index i, creating it on demand.
local function GetEmpowerTexture(pool, node, i)
	if pool.empower[i] == nil then
		local t = node:GetMarkerFrame():CreateTexture(nil, "OVERLAY")
		t:SetDrawLayer("OVERLAY", 3)
		pool.empower[i] = t
	end
	return pool.empower[i]
end

---@class TRB.Classes.CastbarSegmentTexture : Texture
---@field public trbColor string? # Hex color last painted, so a repaint is skipped while it holds

-- Empower stage color keys by level, so a stage lookup builds no string.
local EMPOWER_LEVEL_KEYS = { "level1", "level2", "level3", "level4" }

---Returns the frame that reveals the empower segments, creating it on first use. It spans the fill texture,
---the rect the end cap anchors to, so the segments show exactly as far as the bar has filled.
---@param pool table
---@return Frame
local function GetSegmentClip(pool)
	if pool.segmentClip == nil then
		local frame = pool.frame
		local clip = CreateFrame("Frame", nil, frame)
		clip:SetFrameLevel(frame:GetFrameLevel() + 1)
		clip:SetClipsChildren(true)
		clip:Hide()
		-- The segments sit on a child frame, the end cap's clip-to-band layout.
		local holder = CreateFrame("Frame", nil, clip)
		holder:SetAllPoints(frame)
		holder:SetFrameLevel(clip:GetFrameLevel())
		pool.segmentClip = clip
		pool.segmentHolder = holder
	end
	return pool.segmentClip
end

---Returns a pooled empower segment-fill texture at index i, creating it on demand. Lives in the segment clip,
---under the latency/pushback zone frame and the marker lines.
---@return TRB.Classes.CastbarSegmentTexture
local function GetSegmentTexture(pool, i)
	if pool.segments[i] == nil then
		local t = pool.segmentHolder:CreateTexture(nil, "ARTWORK")
		t:SetDrawLayer("ARTWORK", 1)
		pool.segments[i] = t
	end
	return pool.segments[i]
end

---Hides all pooled overlay textures.
local function HideOverlays(pool)
	if pool == nil then return end
	if pool.latency then pool.latency:Hide() end
	if pool.pushback then pool.pushback:Hide() end
	if pool.segmentClip then pool.segmentClip:Hide() end
	for _, t in ipairs(pool.ticks) do t:Hide() end
	for _, t in ipairs(pool.empower) do t:Hide() end
	for _, t in ipairs(pool.segments) do t:Hide() end
end

-- ============================================================================
-- Per-state fill color
-- ============================================================================

---Whether PvP is currently "enabled" for the target-class-color PvP-only sub-option: player flagged,
---War Mode desired, or inside a battleground/arena instance. Mirrors the visibility system's PvP rules.
---@return boolean
local function IsPvpEnabled()
	if UnitIsPVP("player") or C_PvP.IsWarModeDesired() then
		return true
	end
	local instanceType = TRB.Data.character.instanceType
	return instanceType == "pvp" or instanceType == "arena"
end

---Resolves the current target's class color as an AARRGGBB hex string when the "color cast bar by target
---class" option applies: the target is a player, hostile (or friendly when the friendly sub-option is set),
---and PvP is enabled when the PvP-only sub-option is set. Returns nil to fall through to the configured
---cast colors. Called every frame while a cast is on screen, so the checks are ordered cheapest-first.
---@param barSettings table?
---@return string?
local function GetTargetClassColor(barSettings)
	if barSettings == nil or barSettings.targetClassColor ~= true then
		return nil
	end
	if not UnitExists("target") or not UnitIsPlayer("target") then
		return nil
	end
	-- Enemy players by default; friendly targets only recolor when the friendly sub-option opts them in.
	if UnitIsFriend("player", "target") and barSettings.targetClassColorFriendly ~= true then
		return nil
	end
	if barSettings.targetClassColorPvpOnly == true and not IsPvpEnabled() then
		return nil
	end
	local _, classFilename = UnitClass("target")
	if classFilename == nil or issecretvalue(classFilename) then
		return nil
	end
	return select(4, GetClassColor(classFilename))
end

---Shows or hides the segmented empower fill; a class color replaces it with one fill color.
---@param pool table
---@param shown boolean
local function SetEmpowerSegmentsShown(pool, shown)
	if pool.segmentClip then
		pool.segmentClip:SetShown(shown)
	end
end

---The one color an empowered cast fills with in place of its level colors: the target's class color, then the player's.
---@param colors table?
---@param targetColor string? # From GetTargetClassColor
---@return string?
local function GetEmpowerClassColor(colors, targetColor)
	if targetColor ~= nil then
		return targetColor
	end
	local stageColors = colors and colors.empowerStages
	if stageColors ~= nil and stageColors.useClassColor == true then
		return TRB.Functions.Color:GetPlayerClassColor()
	end
	return nil
end

---Applies the fill color for the current cast state (and empower stage), honoring uninterruptible.
---An indicator claiming the fill outranks the uninterruptible color: the uninterruptible border still
---marks the cast, so nothing is lost by letting the indicator through.
---@param node TRB.Classes.BarNode
---@param colors table
---@param model TRB.Classes.Castbar
---@param barSettings table? # Castbar settings; when empowerSegmentedFill is set the empower fill is blanked
local function ApplyStateFillColor(node, colors, model, barSettings, indicatorKey)
	local Color = TRB.Functions.Color
	if colors == nil then return end

	-- Color the fill by the current target's class color (PvP identification aid). It replaces the
	-- configured per-state colors -- including the empower stage colors and the uninterruptible color --
	-- but sits just below an active fill indicator, which still wins (resolved in the cast/channel path).
	local classColor = GetTargetClassColor(barSettings)

	-- Empowered casts always use the empower stage colors, even when uninterruptible: stage progression
	-- is the point of the bar, so it should never be flattened to a plain "can't interrupt" color. For the
	-- same reason indicators don't claim the empower fill either.
	if model.state == "empower" then
		-- A class color overrides the stage colors entirely; the segment clip hides so it shows alone.
		local empowerClassColor = GetEmpowerClassColor(colors, classColor)
		if empowerClassColor ~= nil then
			Color:ApplyFillColor(node, empowerClassColor)
			return
		end
		-- Segmented fill: blank the fill. Its texture still carries the edge the segment clip and the end cap follow.
		if barSettings and barSettings.empowerSegmentedFill then
			Color:ApplyFillColor(node, "00000000")
			return
		end
		local stageColors = colors.empowerStages
		-- GetCurrentEmpowerStage returns the absolute empower level reached: 0 while charging toward Level I,
		-- then 1..N as each level threshold is crossed. Color maps directly: stage 0 -> base, stage N ->
		-- levelN (clamped to the game's max of 4 empower levels).
		local stage = model:GetCurrentEmpowerStage()
		local entry
		if stageColors then
			if stage <= 0 then
				entry = stageColors.base
			else
				entry = stageColors[EMPOWER_LEVEL_KEYS[math.min(stage, 4)]]
			end
		end
		Color:ApplyFillColor(node, entry or colors.bar)
		return
	end

	local isChannel = model.state == "channel"
	local indicators = Color:GetResolvedIndicators(indicatorKey)
	local entry = indicators and indicators[isChannel and "channel" or "bar"]
	-- Target class color sits below an active indicator but above the uninterruptible/configured colors.
	if entry == nil and classColor ~= nil then
		entry = classColor
	end
	-- Like the target class color, the player's class color also replaces the uninterruptible color.
	if entry == nil and colors.useClassColor == true then
		entry = Color:GetPlayerClassColor()
	end
	if entry == nil and model.notInterruptible then
		entry = colors.uninterruptible
	end
	if entry == nil then
		entry = isChannel and (colors.channel or colors.bar) or colors.bar
	end
	Color:ApplyFillColor(node, entry)
end

---Applies the border and background colors, End Cap, and glows for the current cast, or returns at once while the bar
---still wears them. An indicator on the border wins over the uninterruptible border, and that over the configured one.
---@param node TRB.Classes.BarNode
---@param colors table?
---@param model TRB.Classes.Castbar? # Omitted for the idle bar, which is never uninterruptible
---@param indicatorKey string
local function ApplyBorderAndBackgroundColor(node, colors, model, indicatorKey)
	if colors == nil then return end
	local isUninterruptible = model ~= nil and model.notInterruptible and model.state ~= "empower"
	local Bar = TRB.Functions.Bar
	if node.paintedUninterruptible == isUninterruptible and Bar:IsSharedPaintHeld(node, colors) then
		return
	end
	node.paintedUninterruptible = isUninterruptible

	local border = nil
	if isUninterruptible and colors.uninterruptibleBorder then
		border = colors.uninterruptibleBorder.color
	end
	if border == nil and colors.border then
		border = colors.border.color
	end
	Bar:PaintSharedNode(node, indicatorKey, colors, false, border, colors.background and colors.background.color)
end

---Paints each empower level's segment across its whole stage span, between the lines PlaceLine draws. The
---clip spans the fill texture, so the colored edge is the fill edge the end cap rides.
---@param pool table
---@param node TRB.Classes.BarNode
---@param colors table?
---@param model TRB.Classes.Castbar
local function LayoutEmpowerSegments(pool, node, colors, model)
	local clip = GetSegmentClip(pool)
	pool.segmentFillWrites = node.fillWrites
	pool.segmentColors = colors
	pool.segmentWidth = node.width
	pool.segmentHeight = node.height
	pool.segmentBorder = node.border
	pool.segmentFillDirection = node.fillDirection
	local fillTexture = node.frame:GetStatusBarTexture()
	local stageColors = colors and colors.empowerStages
	local fractions = model.empowerStageFractions
	local n = fractions and #fractions or 0
	local drawn = 0
	if fillTexture ~= nil and stageColors ~= nil and n > 0 then
		local isVertical = TRB.Functions.Bar:IsVerticalFill(node.fillDirection)
		-- N+1 segments (k = 0..n): [0,f1], [f1,f2], ..., [fn,1.0].
		for k = 0, n do
			local a = (k == 0) and 0 or fractions[k]
			local b = (k == n) and 1 or fractions[k + 1]
			local entry = (k == 0) and stageColors.base or stageColors[EMPOWER_LEVEL_KEYS[math.min(k, 4)]]
			local color = (type(entry) == "table" and entry.color) or entry
			if b > a and color then
				drawn = drawn + 1
				local t = GetSegmentTexture(pool, drawn)
				-- A re-layout skips the repaint while the color holds.
				if t.trbColor ~= color then
					t.trbColor = color
					t:SetColorTexture(TRB.Functions.Color:GetRGBAFromString(color, true))
				end
				PlaceRegion(t, node, a, b, isVertical)
				t:Show()
			end
		end
		-- Trimmed to the inner bar across the fill like the end cap's clip, so segment rounding can't spill onto the border.
		local crossX, crossY = 0, node.border or 0
		if isVertical then
			crossX, crossY = crossY, 0
		end
		clip:ClearAllPoints()
		clip:SetPoint("TOPLEFT", fillTexture, "TOPLEFT", crossX, -crossY)
		clip:SetPoint("BOTTOMRIGHT", fillTexture, "BOTTOMRIGHT", -crossX, crossY)
	end
	for i = drawn + 1, #pool.segments do
		pool.segments[i]:Hide()
	end
end

-- ============================================================================
-- Setup (once per cast) and teardown
-- ============================================================================

---The latency window as a share of a cast bar's length, in whole pixels, so its zone and a mark that wide match.
---@param model TRB.Classes.Castbar
---@param node TRB.Classes.BarNode
---@return number # 0 without latency
local function GetDrawnLatencyFraction(model, node)
	local fraction = model:GetLatencyFraction() or 0
	if fraction <= 0 then
		return 0
	end
	local extent = TRB.Functions.Bar:IsVerticalFill(node.fillDirection) and node.height or node.width
	extent = math.max(1, extent - 2 * (node.border or 0))
	-- In whole units first, as RoundToPixels keeps each size it is asked for.
	return math.min(1, TRB.Functions.Bar:RoundToPixels(math.max(1, math.floor(fraction * extent + 0.5))) / extent)
end

---Returns the latency overlay fraction actually shown for the current cast/channel (0 when disabled by
---settings or when latency is zero). SetupOverlays draws the zone on the bar's ending side (high-fraction
---end for casts/empowers, low-fraction end for depleting channels). Also feeds cast pushback placement so
---the pushback region sits flush against the latency zone.
---@param model TRB.Classes.Castbar
---@param node TRB.Classes.BarNode
---@param barSettings table?
---@param colors table?
---@return number
local function GetShownLatencyFraction(model, node, barSettings, colors)
	if not (colors and colors.latency and colors.latency.enabled and barSettings and barSettings.showLatency ~= false) then
		return 0
	end
	return GetDrawnLatencyFraction(model, node)
end

---Places the static overlays and threshold lines for the freshly-started cast/channel/empower.
---@param model TRB.Classes.Castbar
function CastbarRenderer:SetupOverlays(model)
	local node = self:GetNode()
	if node == nil then return end
	local _, barSettings, colors = self:GetActiveSettings()
	local pool = GetOverlayPool(node)
	HideOverlays(pool)

	local isVertical = TRB.Functions.Bar:IsVerticalFill(node.fillDirection)
	local tickThickness = (barSettings and barSettings.tickWidth) or 1

	-- Latency zone: the final `latency` window (safe-to-queue region), drawn on the bar's ending side. A
	-- cast/empower grows L->R and ends at fraction 1, so its zone is [1-latFrac, 1]; a channel depletes
	-- toward fraction 0, so its ending-side zone is [0, latFrac].
	local latFrac = GetShownLatencyFraction(model, node, barSettings, colors)
	-- latFrac > 0 already implies colors.latency exists (see GetShownLatencyFraction).
	local latencyColor = colors ~= nil and colors.latency or nil
	if latFrac > 0 and latencyColor ~= nil then
		local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(latencyColor.color, true)
		pool.latency:SetColorTexture(r, g, b, a)
		if model.state == "channel" then
			PlaceRegion(pool.latency, node, 0, latFrac, isVertical)
		else
			PlaceRegion(pool.latency, node, 1 - latFrac, 1, isVertical)
		end
		pool.latency:Show()
	end

	-- Channel ticks sit at each tick's bar fraction (see ComputeChannelTicks, which mirrors fixedRate for depletion).
	if colors and colors.tick and colors.tick.enabled ~= false and barSettings and barSettings.showTicks ~= false
		and model.state == "channel" and model.ticks then
		-- The empower stage lines below deliberately keep the configured tick color: the indicator target is
		-- scoped to channel ticks, and empower lines only borrow that color for want of one of their own.
		local indicators = TRB.Functions.Color:GetResolvedIndicators(self.barKey)
		local r, g, b, a = TRB.Functions.Color:GetRGBAFromString((indicators and indicators.tick) or colors.tick.color, true)
		-- Latency-sized ticks (spell channels only): each mark spans one latency window toward the higher-time end.
		local tickLatFrac = 0
		if barSettings.tickLatencyWidth == true and not model.tradeskill then
			tickLatFrac = GetDrawnLatencyFraction(model, node)
			-- Regions that would merge into a solid fill (latency window >= tick interval) degrade to plain lines.
			local spacing = (model.tickInterval ~= nil and model.duration ~= nil and model.duration > 0) and (model.tickInterval / model.duration) or 0
			if spacing <= 0 or tickLatFrac >= spacing then
				tickLatFrac = 0
			end
		end
		for i, tick in ipairs(model.ticks) do
			if tick.fraction >= -0.0001 and tick.fraction < 1.0001 then
				local t = GetTickTexture(pool, node, i)
				t:SetColorTexture(r, g, b, a)
				if tickLatFrac > 0 then
					-- Ticks are stored in decreasing-fraction order; cap at the neighbor so a carried
					-- partial tick's shortened gap can't overlap the region next to it.
					local cap = (i > 1 and model.ticks[i - 1].fraction) or 1
					PlaceRegion(t, node, tick.fraction, math.min(tick.fraction + tickLatFrac, cap, 1), isVertical)
				else
					PlaceLine(t, node, tick.fraction, isVertical, tickThickness)
				end
				t:Show()
			end
		end
	end

	-- Empower stage boundary lines.
	if barSettings and barSettings.showEmpowerStages ~= false and model.state == "empower"
		and model.empowerStageFractions then
		local lineColor = (colors and colors.tick and colors.tick.color) or "FFFFFFFF"
		local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(lineColor, true)
		for i, frac in ipairs(model.empowerStageFractions) do
			-- Skip the final boundary at ~1.0 (the bar end needs no line).
			if frac > 0.0001 and frac < 0.9999 then
				local t = GetEmpowerTexture(pool, node, i)
				t:SetColorTexture(r, g, b, a)
				PlaceLine(t, node, frac, isVertical, tickThickness)
				t:Show()
			end
		end
	end

	-- Laid out once per setup; the fill texture's clip reveals it as the cast charges.
	if model.state == "empower" and barSettings and barSettings.empowerSegmentedFill then
		LayoutEmpowerSegments(pool, node, colors, model)
		SetEmpowerSegmentsShown(pool, GetEmpowerClassColor(colors, GetTargetClassColor(barSettings)) == nil)
	end
end

---Repositions the pushback overlay to reflect the current accumulated pushback (called on delay events).
---@param model TRB.Classes.Castbar
function CastbarRenderer:UpdatePushbackOverlay(model)
	local node = self:GetNode()
	if node == nil then return end
	local _, barSettings, colors = self:GetActiveSettings()
	local pool = GetOverlayPool(node)
	pool.pushback:Hide()
	if colors == nil or colors.pushback == nil or colors.pushback.enabled == false then return end
	if barSettings and barSettings.showPushback == false then return end
	local pbFrac = model:GetPushbackFraction()
	if pbFrac == nil then return end
	local isVertical = TRB.Functions.Bar:IsVerticalFill(node.fillDirection)
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(colors.pushback.color, true)
	pool.pushback:SetColorTexture(r, g, b, a)
	-- Pushback sits flush against the inner edge of the latency zone (or the bar end when no latency
	-- overlay is shown), since latency always occupies the final stretch of the timeline.
	local outer = 1 - GetShownLatencyFraction(model, node, barSettings, colors)
	PlaceRegion(pool.pushback, node, math.max(0, outer - pbFrac), outer, isVertical)
	pool.pushback:Show()
end

---Applies the full visible render state (dimensions, fill color, overlays, alpha, Show) onto the
---castbar group/node. Idempotent and cheap to call every frame; the expensive overlay/color setup is
---only re-run when the node's frame changes (i.e., bar groups were reconstructed out from under us).
---Deliberately bypasses the BarGroup fade system: render transitions and HideResourceBar zero every
---group's alpha AND hide it, but the castbar isn't part of BarVisibility:ProcessBars so nothing ever
---restores it. Re-asserting alpha/visibility directly here each frame makes the castbar self-heal.
---@param group TRB.Classes.BarGroup
---@param node TRB.Classes.BarNode
---@param colors table?
---@param model TRB.Classes.Castbar
---@param barSettings table?
---@param visibility table? # The bar's displayBar entry; supplies activeAlpha
function CastbarRenderer:ApplyVisibleState(group, node, colors, model, barSettings, visibility)
	-- The fill color and the overlay textures are only worth rebuilding when something they depend on moves:
	-- a new node frame, or an indicator flipping mid-cast (which the version stamp reports).
	local indicatorVersion = TRB.Functions.Color:GetResolvedIndicatorVersion()
	local targetColor = GetTargetClassColor(barSettings)
	-- Segmented empower is laid out once per setup, so switching it mid-cast takes the full rebuild.
	local segmented = model.state == "empower" and barSettings ~= nil and barSettings.empowerSegmentedFill == true
	local frameChanged = self._renderedFrame ~= node.frame
	-- The icon and shield only change with a new cast, a rebuilt frame, settings, or a layout pass hiding the group.
	local steady = not frameChanged and self._renderedHideVersion == group.hideVersion and self._renderedBarSettings == barSettings
	if frameChanged or self._renderedIndicatorVersion ~= indicatorVersion or self._renderedSegmented ~= segmented then
		self._renderedFrame = node.frame
		self._renderedIndicatorVersion = indicatorVersion
		self._renderedTargetColor = targetColor
		self._renderedSegmented = segmented
		node:SetMinMax(0, 1)
		ApplyStateFillColor(node, colors, model, barSettings, self.barKey)
		self:SetupOverlays(model)
		-- SetMinMax/overlay re-setup here disturbs the native SetTimerDuration binding (the fill freezes
		-- where it was). The old code masked this by re-running SetValue every frame; now that the fill is
		-- native, force the timer to re-bind below so it resumes animating after an indicator flip.
		self._renderedDurationVersion = nil
	elseif segmented then
		-- The segmented fill has no per-frame pass, so its upkeep runs on this 20Hz tick.
		local pool = GetOverlayPool(node)
		-- Appearance passes (fillWrites), recomposed colors, and layout-only resizes each invalidate the layout.
		if pool.segmentFillWrites ~= node.fillWrites or pool.segmentColors ~= colors or pool.segmentWidth ~= node.width
			or pool.segmentHeight ~= node.height or pool.segmentBorder ~= node.border or pool.segmentFillDirection ~= node.fillDirection then
			LayoutEmpowerSegments(pool, node, colors, model)
		end
		if self._renderedTargetColor ~= targetColor then
			self._renderedTargetColor = targetColor
			SetEmpowerSegmentsShown(pool, GetEmpowerClassColor(colors, targetColor) == nil)
		end
		-- Re-asserts the blank, or the class color, after an appearance pass repaints the fill.
		ApplyStateFillColor(node, colors, model, barSettings, self.barKey)
	elseif model.state == "empower" then
		-- Re-asserts the stage color after a target change, an options change, or an appearance pass repaints the fill.
		self._renderedTargetColor = targetColor
		ApplyStateFillColor(node, colors, model, barSettings, self.barKey)
	elseif self._renderedTargetColor ~= targetColor then
		-- Target (and so its class color) changed mid-cast: re-apply just the fill.
		self._renderedTargetColor = targetColor
		ApplyStateFillColor(node, colors, model, barSettings, self.barKey)
	end
	-- Between ticks the updater recolors a single-color empower only once this time passes.
	if model.state == "empower" and not segmented then
		self._nextStageTime = model:GetNextEmpowerStageTime()
	else
		self._nextStageTime = nil
	end
	-- Native fill: bind the DurationObject to the StatusBar so WoW animates the fill C-side, replacing the
	-- per-frame GetProgress + SetValue the updater used to run. Re-bound only when the node frame changed
	-- (a fresh frame doesn't carry the timer) or the model's span actually moved (start, pushback, channel
	-- update, tradeskill advance) -- re-binding every frame would reset the animation to the start. When no
	-- DurationObject exists (C_DurationUtil missing) the updater's per-frame manual fill covers the bar.
	if model.durationObject ~= nil and node.SetTimerDuration ~= nil
		and (frameChanged or self._renderedDurationVersion ~= model.durationObjectVersion) then
		self._renderedDurationVersion = model.durationObjectVersion
		node:SetTimerDuration(model.durationObject, Enum.StatusBarInterpolation.Immediate, model:GetTimerDirection())
	end
	ApplyBorderAndBackgroundColor(node, colors, model, self.barKey)
	-- A secret spell id never resolves, so its cast texture goes through the raw setter, which skips the ~= memo.
	if not steady and barSettings ~= nil and barSettings.icon ~= nil and barSettings.icon.enabled then
		if model.spell ~= nil then
			node:SetIconTexture(model.spell.iconId)
			node:SetIconVisible(true)
		elseif model.state ~= "none" and model.castTexture ~= nil then
			node:SetIconTextureRaw(model.castTexture)
			node:SetIconVisible(true)
		else
			-- No art to show, but the layout still reserves the strip: keep the empty frame in it.
			node:ShowIconPlaceholder()
		end
	end
	-- Uninterruptible shield. A bar-level setting, independent of the icon (a bar-targeted shield shows with
	-- the icon off). Player notInterruptible is a plain boolean, so branch directly. Not shown for empower
	-- (always self-interruptible) or when no spell is casting.
	if barSettings ~= nil then
		local shield = barSettings.uninterruptibleShield
		local showShield = shield ~= nil and shield.mode ~= "hide" and model.spell ~= nil
			and model.notInterruptible and model.state ~= "empower"
		if showShield then
			-- Resolve the tint (nil = untinted). Final alpha = opacity slider, times the custom color's own
			-- alpha (bar-color sources contribute RGB only, so their alpha is dropped).
			local tintHex = TRB.Functions.Color:ResolveShieldColor(shield, colors)
			local alpha = (shield.opacity or 100) / 100
			local r, g, b
			if tintHex ~= nil then
				local ta
				r, g, b, ta = TRB.Functions.Color:GetRGBAFromString(tintHex, true)
				if shield.colorSource == "custom" then
					alpha = alpha * ta
				end
			end
			node:SetShieldVisible(true, r, g, b, alpha)
		elseif not steady then
			node:SetShieldVisible(false)
		end
	end
	local activeAlpha = ((visibility and visibility.activeAlpha) or 100) / 100
	-- Only after a new cast, something hid the group or a node or set its alpha, or the alpha setting moved.
	if frameChanged or group.healedHideVersion ~= group.hideVersion or self._renderedActiveAlpha ~= activeAlpha then
		-- The container alpha is set directly, not through UpdateFade; the fade fields only stay in sync.
		group.targetAlpha = activeAlpha
		group.currentAlpha = activeAlpha
		if not group.isVisible then
			group:Show()
			-- Hidden to visible: the next ProcessBars runs BarText:Show for this bar's anchored text.
			TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
		end
		node:Show()
		group.containerFrame:SetAlpha(activeAlpha)
		group.healedHideVersion = group.hideVersion
		self._renderedActiveAlpha = activeAlpha
	end
	self._renderedHideVersion = group.hideVersion
	self._renderedBarSettings = barSettings
end

---Shows an active cast's bar again on the first frame after something hid or faded it, such as a render transition,
---which brings back only the bars ProcessBars places. The last tick has to have found the cast visible.
---@param group TRB.Classes.BarGroup
---@param node TRB.Classes.BarNode
---@param visibility table? # The bar's displayBar entry; supplies activeAlpha
function CastbarRenderer:ReassertVisibility(group, node, visibility)
	-- Nothing has hidden the group or a node, or set its alpha, since the last assert.
	if group.healedHideVersion == group.hideVersion then
		return
	end
	local activeAlpha = ((visibility and visibility.activeAlpha) or 100) / 100
	group.targetAlpha = activeAlpha
	group.currentAlpha = activeAlpha
	if not group.isVisible then
		group:Show()
		TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
	end
	node:Show()
	group.containerFrame:SetAlpha(activeAlpha)
	group.healedHideVersion = group.hideVersion
end

---Applies the fully-hidden state (alpha 0 + Hide) without touching the model.
---@param group TRB.Classes.BarGroup
local function ApplyHiddenState(group)
	group.targetAlpha = 0
	group.currentAlpha = 0
	if group.isVisible then
		group:Hide()
	end
	group.containerFrame:SetAlpha(0)
end

---Rests the idle bar at idleAlpha: an empty fill and no overlays, its border and background still colored by their
---indicators. Runs on every tick, so it heals after a render transition.
---@param group TRB.Classes.BarGroup
---@param node TRB.Classes.BarNode
---@param idleAlpha number # 0..1
---@param colors table?
---@param barSettings table? # Castbar settings; decides whether the icon strip shows its placeholder
function CastbarRenderer:ApplyIdleState(group, node, idleAlpha, colors, barSettings)
	local hasIcon = barSettings ~= nil and barSettings.icon ~= nil and barSettings.icon.enabled == true
	-- Nothing has written to the fill, hidden the bar, or set its alpha since it was put to rest.
	if self._restingEpoch == node.valueEpoch and self._restingHideVersion == group.hideVersion
		and self._restingAlpha == idleAlpha and self._restingIcon == hasIcon then
		ApplyBorderAndBackgroundColor(node, colors, nil, self.barKey)
		return
	end
	if self._renderedFrame ~= nil then
		self._renderedFrame = nil
		self._renderedIndicatorVersion = nil
		self._renderedTargetColor = nil
		self._renderedSegmented = nil
		self._renderedDurationVersion = nil
		HideOverlays(node.frame.trbCastbarOverlays)
	end
	node:SetMinMax(0, 1)
	-- Release any native cast timer still bound (e.g. an interrupt that never ran CaptureCompletion) so the
	-- manual SetValue(0) below actually rests the bar empty rather than being overridden by a stale timer.
	if node.ClearTimerDuration ~= nil then
		node:ClearTimerDuration()
	end
	node:SetValue(0)
	-- No art to show, but the strip stays claimed by the layout: fill it with the empty frame rather than
	-- leaving a hole. Clearing the texture also stops a layout rebuild resurrecting the last cast's icon.
	if hasIcon then
		node:ShowIconPlaceholder()
	else
		node:SetIconTexture(nil)
	end
	-- An idle bar is never uninterruptible, so the shield never shows.
	node:SetShieldVisible(false)
	-- No model: an idle bar is never uninterruptible, so only the indicator/configured colors apply.
	ApplyBorderAndBackgroundColor(node, colors, nil, self.barKey)
	group.targetAlpha = idleAlpha
	group.currentAlpha = idleAlpha
	if not group.isVisible then
		group:Show()
		TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
	end
	node:Show()
	group.containerFrame:SetAlpha(idleAlpha)
	group.healedHideVersion = group.hideVersion
	self._restingEpoch, self._restingHideVersion = node.valueEpoch, group.hideVersion
	self._restingAlpha, self._restingIcon = idleAlpha, hasIcon
end

---Begins showing the castbar for a freshly-started cast: sizes the node, applies color/overlays, shows
---it at the active alpha, and starts the per-frame updater. No-op if the castbar is disabled (Never Show).
function CastbarRenderer:BeginRender()
	local settings, barSettings, colors = self:GetActiveSettings()
	local visibility = self:GetVisibilitySettings(settings)
	if not self:IsEnabled(visibility) then
		return
	end
	local group = self:GetGroup()
	local node = self:GetNode()
	if group == nil or node == nil then
		return
	end
	local model = self:GetModel()
	self.fadeOutStart = nil
	self.fillComplete = nil

	node:SetValue(0)
	-- Force ApplyVisibleState to (re)place the colors and overlays for this fresh cast
	self._renderedFrame = nil
	self._renderedIndicatorVersion = nil
	self._renderedTargetColor = nil
	self._renderedSegmented = nil
	self._renderedDurationVersion = nil
	-- Seed the updater's throttle cache with this cast's freshly-resolved settings, and force its first
	-- frame to be a full throttle tick so it never runs against a previous cast's stale cache.
	self._cachedBarSettings = barSettings
	self._cachedColors = colors
	self._cachedVisibility = visibility
	self.visibilitySinceLastUpdate = VISIBILITY_THROTTLE
	if self:IsForceHidden(visibility) then
		-- Hard-hide condition active (e.g. In Vehicle): keep tracking but stay hidden; the per-frame
		-- updater reveals the bar mid-cast if the condition clears.
		self._castForceHidden = true
		ApplyHiddenState(group)
	else
		self._castForceHidden = false
		self:ApplyVisibleState(group, node, colors, model, barSettings, visibility)
	end

	-- Mark visibility dirty so the next ProcessBars pass re-evaluates and (via its castbar-active check)
	-- keeps isTracking true — that's what makes the shared, class-driven UpdateResourceBarText keep
	-- rendering this castbar's anchored bar text for the duration of the cast. Bar text is NOT rendered
	-- from the per-frame updater; it flows through that single existing path (no double updates).
	TRB.Functions.BarVisibility:MarkSelfDrivenDirty()

	self.isRunning = true
	self.frame:Show()

	-- Casts start mid-tick; render that path now so the text lands with the bar, not a tick later.
	TRB.Functions.BarText:RenderNow()
end

---Ends the castbar render, hiding instantly and clearing overlays. Used for disable (Never Show) and
---other immediate teardowns; natural cast ends go through BeginFadeOut instead.
---@param castEnded boolean? # Whether a cast ended, rather than the bar's settings turning it off
function CastbarRenderer:EndRender(castEnded)
	local group = self:GetGroup()
	local node = self:GetNode()
	self._renderedFrame = nil
	self._renderedIndicatorVersion = nil
	self._renderedTargetColor = nil
	self._renderedSegmented = nil
	self._renderedDurationVersion = nil
	self.fadeOutStart = nil
	self.fillComplete = nil
	if node then
		HideOverlays(node.frame.trbCastbarOverlays)
		node:SetIconTexture(nil)
	end
	if group then
		ApplyHiddenState(group)
	end
	-- Re-evaluate visibility now the cast is over: isTracking / bar text can revert to whatever the
	-- standard bars dictate (e.g. hide out of combat), and the castbar-anchored text stops updating.
	if castEnded then
		TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
	else
		TRB.Functions.BarVisibility:MarkDirty()
	end
	self.isRunning = false
	self.frame:Hide()
end

---Captures a fill-completion animation for a natural cast/channel finish, so the fade-out advances the
---fill the rest of the way to "done" (cast/tradeskill -> full, channel -> empty) instead of freezing it
---a few percent short. Latency makes the STOP event land inside the timeline's ending latency window, so
---only a stop within that window (plus jitter margin) counts as a finish -- a cast aborted well before
---the end (interrupt/cancel) fails the check and keeps its frozen fill. Empower is excluded: its release
---is deliberate and the fill at release reflects the stage reached, so it must not snap to full. Call
---with the model still active, before Stop(). Returns true when a completion was captured (and the fill
---frozen); false when this stop isn't a natural finish, so the caller freezes the fill in place instead.
---@param model TRB.Classes.Castbar
---@return boolean # true when a completion animation was captured and the fill frozen
function CastbarRenderer:CaptureCompletion(model)
	self.fillComplete = nil
	if model.state ~= "cast" and model.state ~= "channel" then
		return false
	end
	local _, remaining, _, fill = model:GetProgress()
	-- A genuine finish lands within the end-of-timeline latency window; anything with more time left was
	-- cut short. The margin covers latency jitter between cast start (when model.latency was sampled) and now.
	if remaining > (model.latency or 0) + 0.2 then
		return false
	end
	self.fillComplete = {
		from = fill,
		to = (model.state == "channel") and 0 or 1,
		remaining = remaining
	}
	-- The native timer is about to lose its model (Stop() follows), and the fade branch drives the fill by
	-- hand from here. Hand the fill back to manual control so the fillComplete animation isn't fighting a
	-- still-bound DurationObject.
	self:FreezeFill(fill)
	return true
end

---Freezes the bar fill in place by unbinding the native timer and pinning the StatusBar at `fill`. Used
---whenever a cast ends and the C-side SetTimerDuration animation must stop advancing on its own: a natural
---finish (seeds the completion fill, animated to done by the fade branch) and -- critically -- an abnormal
---end (interrupt, cancel, early empower release), where the fill must hold exactly where it was, NOT drain
---to empty. ClearTimerDuration resets the value to 0, so we immediately re-set it to `fill`; without the
---re-set the bar would jump partial->empty, which looks awful under a fade-out. Also freezes the end cap,
---which tracks the fill texture's leading edge. Pass the model's GetProgress fill (its clamped timeline
---position at the stop instant). Forces the next cast to re-bind the timer.
---@param fill number # 0..1 fill fraction to hold the bar at
function CastbarRenderer:FreezeFill(fill)
	local node = self:GetNode()
	if node == nil then
		return
	end
	if node.ClearTimerDuration ~= nil then
		node:ClearTimerDuration()
	end
	node:SetValue(fill)
	-- Force the next cast's ApplyVisibleState to re-bind the native timer (the timer is now cleared).
	self._renderedDurationVersion = nil
end

---Begins the post-cast fade-out honoring fadeDelay/fadeDuration, resting at the idle alpha (Always Show /
---inactive alpha) when done. Falls back to an instant EndRender when no fade is configured and nothing
---rests visible.
function CastbarRenderer:BeginFadeOut()
	local settings = TRB.Functions.Class:GetActiveDisplaySettings()
	local visibility = self:GetVisibilitySettings(settings)
	local group = self:GetGroup()
	local delay = (visibility and visibility.fadeDelay) or 0
	local duration = (visibility and visibility.fadeDuration) or 0
	if group == nil or not self:IsEnabled(visibility) or self:IsForceHidden(visibility)
		or (delay <= 0 and duration <= 0 and self:GetIdleAlpha(visibility) <= 0) then
		self:EndRender(true)
		return
	end
	-- The per-frame updater's idle branch drives the hold, fade, and final resting state.
	self.fadeOutStart = GetTime()
	-- Its first frame re-reads the conditions the idle branch caches.
	self.visibilitySinceLastUpdate = VISIBILITY_THROTTLE
	self.isRunning = true
	self.frame:Show()
	-- The cast is over: re-evaluate isTracking (and with it bar text) against the post-cast state.
	TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
end

---Ensures the idle Always Show / inactive-alpha display is running when no cast is active. Cheap and
---safe to call every tick (ProcessBars does); starts the per-frame updater when the resting alpha is
---non-zero so the idle bar renders and self-heals.
---@param settings table? # The composed active display settings, read here unless passed in
function CastbarRenderer:EnsureIdleState(settings)
	if self.isRunning then
		return
	end
	local model = self:GetModel()
	if model ~= nil and model:IsActive() then
		return
	end
	local visibility = self:GetVisibilitySettings(settings)
	if self:GetIdleAlpha(visibility) > 0 then
		-- The cached conditions may be from long ago; re-read them on the first frame.
		self.visibilitySinceLastUpdate = VISIBILITY_THROTTLE
		self.isRunning = true
		self.frame:Show()
	end
end

-- ============================================================================
-- Per-frame updater
-- ============================================================================

---Lets the frames until the next tick return at once, up to the moment something is next due for the cast.
---A cast event ends this, and a hidden, faded, or rebuilt bar has its next frame run in full.
---@param group TRB.Classes.BarGroup
---@param model TRB.Classes.Castbar? # The active cast; nil for the idle bar, which has nothing due
function CastbarRenderer:SetSteady(group, model)
	local steadyUntil = math.huge
	if model ~= nil then
		if model.endTime ~= nil then
			steadyUntil = model.endTime + MISSED_STOP_GRACE
		end
		local waitUntil, stageTime = model.tradeskillWaitUntil, self._nextStageTime
		if waitUntil ~= nil and waitUntil < steadyUntil then
			steadyUntil = waitUntil
		end
		if stageTime ~= nil and stageTime < steadyUntil then
			steadyUntil = stageTime
		end
	end
	self._steadyGroup, self._steadyUntil = group, steadyUntil
end

---Runs one frame of the bar's updater.
---@param sinceLastUpdate number
function CastbarRenderer:OnFrameUpdate(sinceLastUpdate)
	-- Settings and the show/hide conditions resolve at 20Hz; frames between ticks, active or idle, read the cache.
	local sinceTick = self.visibilitySinceLastUpdate + (sinceLastUpdate or 0)
	local throttleTick = sinceTick >= VISIBILITY_THROTTLE
	local steadyGroup = self._steadyGroup
	if steadyGroup ~= nil then
		local barGroups = TRB.Frames.barGroups
		if not throttleTick and steadyGroup.healedHideVersion == steadyGroup.hideVersion and barGroups ~= nil
			and barGroups[self.barKey] == steadyGroup and GetTime() < self._steadyUntil then
			self.visibilitySinceLastUpdate = sinceTick
			return
		end
		self._steadyGroup = nil
	end

	local model = self:GetModel()
	local group = self:GetGroup()
	if group == nil then
		self.isRunning = false
		self.frame:Hide()
		return
	end
	local node = group:GetNode(1)

	self.visibilitySinceLastUpdate = sinceTick
	if throttleTick then
		self.visibilitySinceLastUpdate = 0
		local settings, barSettings, colors = self:GetActiveSettings()
		local tickVisibility = self:GetVisibilitySettings(settings)
		self._cachedBarSettings = barSettings
		self._cachedColors = colors
		self._cachedVisibility = tickVisibility
		self._cachedEnabled = self:IsEnabled(tickVisibility)
		self._cachedForceHidden = self:IsForceHidden(tickVisibility)
	end
	local barSettings = self._cachedBarSettings
	local colors = self._cachedColors
	local visibility = self._cachedVisibility

	if model and model:IsActive() and node then
		local now = GetTime()

		-- Safety: if events were missed and the timeline elapsed, tear down. Freeze the fill (unbind the
		-- native timer) first so it holds at the end rather than the timer animating on through the fade.
		if model.endTime and now > model.endTime + MISSED_STOP_GRACE then
			local _, _, _, fill = model:GetProgress(now)
			self:FreezeFill(fill)
			model:Stop()
			self:BeginFadeOut()
			return
		end

		-- Bulk crafting halted early (no next craft within the grace window after a craft completed:
		-- out of reagents, profession window closed, crafting stopped): end the merged bar. Freeze at the
		-- current fill so the merged bar holds where crafting stopped instead of draining to empty.
		if model.tradeskillWaitUntil ~= nil and now > model.tradeskillWaitUntil then
			local _, _, _, fill = model:GetProgress(now)
			self:FreezeFill(fill)
			model:Stop()
			self:BeginFadeOut()
			return
		end

		-- Yield to an active render transition: it deliberately hides ALL bars briefly during a
		-- reconstruction. We simply re-assert on the next frame after it ends, so the castbar isn't
		-- left permanently hidden (which is exactly what happened before: the transition hides + zeroes
		-- the castbar's alpha, ProcessBars restores every OTHER bar afterward, but never the castbar).
		if not TRB.Functions.Bar:IsRenderTransitionActive() then
			if throttleTick then
				-- 20Hz: full visibility re-evaluation (conditions) + color/overlay/icon re-assert.
				if not self._cachedEnabled then
					-- Never Show flipped mid-cast: stop tracking entirely.
					model:Stop()
					self:EndRender()
					return
				end
				if self._cachedForceHidden then
					self._castForceHidden = true
					ApplyHiddenState(group)
				else
					self._castForceHidden = false
					-- The bar fill now animates natively via SetTimerDuration (bound once per timing change inside
					-- ApplyVisibleState), so the per-frame GetProgress + SetValue is gone -- the big CPU win here.
					self:ApplyVisibleState(group, node, colors, model, barSettings, visibility)
				end
			elseif not self._castForceHidden then
				-- Between throttle ticks: cheap alpha/visibility self-heal only (no settings/condition work).
				-- The last tick decided this cast is visible; keep it visible against render transitions.
				self:ReassertVisibility(group, node, visibility)
			end

			if not self._castForceHidden then
				-- Fallback only: with no DurationObject to bind (C_DurationUtil unavailable), keep the old
				-- per-frame manual fill so the bar still animates. The native path skips this entirely.
				if model.durationObject == nil then
					local _, _, _, fill = model:GetProgress(now)
					node:SetValue(fill)
				end

				-- Single-color empower recolors the fill as each stage is reached; the segmented fill's clip follows the native fill.
				local nextStageTime = self._nextStageTime
				if nextStageTime ~= nil and now >= nextStageTime and model.state == "empower" and not self._renderedSegmented then
					ApplyStateFillColor(node, colors, model, barSettings, self.barKey)
					self._nextStageTime = model:GetNextEmpowerStageTime(now)
				end
				if model.durationObject ~= nil then
					self:SetSteady(group, model)
				end
			end
		end
	elseif node then
		-- Idle: hold/fade out after a cast ends, then rest at the idle alpha (Always Show / inactive
		-- alpha) or fully hide and stop the updater until the next cast.
		if throttleTick then
			self._cachedIdleAlpha = self._cachedForceHidden and 0 or self:GetIdleAlpha(visibility)
		end
		local idleAlpha = self._cachedIdleAlpha or 0
		if self._cachedForceHidden then
			self.fadeOutStart = nil
			self.fillComplete = nil
		end

		if self.fadeOutStart ~= nil and self._cachedEnabled then
			local delay = (visibility and visibility.fadeDelay) or 0
			local duration = (visibility and visibility.fadeDuration) or 0
			local elapsed = GetTime() - self.fadeOutStart
			local activeAlpha = ((visibility and visibility.activeAlpha) or 100) / 100
			local fadeAlpha
			if elapsed < delay then
				-- Hold the finished bar at active alpha for the fade delay.
				fadeAlpha = activeAlpha
			elseif duration > 0 and elapsed < delay + duration then
				fadeAlpha = activeAlpha + (idleAlpha - activeAlpha) * ((elapsed - delay) / duration)
			end
			if fadeAlpha ~= nil then
				-- Self-heal like the active render: transitions/HideResourceBar hide every group and only
				-- ProcessBars entries get restored, so re-assert visibility each frame while fading.
				if not TRB.Functions.Bar:IsRenderTransitionActive() then
					-- Keep advancing the fill to done across the hold/fade so a latency-early STOP doesn't
					-- leave it frozen short. Move at the cast's own pace (remaining time) when the visible
					-- window allows; otherwise compress into that window so it still reaches the end on screen.
					if self.fillComplete ~= nil then
						local window = delay + duration
						local span = self.fillComplete.remaining
						if window > 0 and window < span then span = window end
						local ct = (span > 0) and math.min(1, elapsed / span) or 1
						node:SetValue(self.fillComplete.from + (self.fillComplete.to - self.fillComplete.from) * ct)
					end
					group.targetAlpha = fadeAlpha
					group.currentAlpha = fadeAlpha
					if not group.isVisible then
						group:Show()
						TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
					end
					node:Show()
					group.containerFrame:SetAlpha(fadeAlpha)
					-- The fade's alpha isn't the resting one, so the idle heal must run once the fade ends.
					group.healedHideVersion = nil
				end
				return
			end
			self.fadeOutStart = nil
			self.fillComplete = nil
		end

		if idleAlpha > 0 then
			-- Keep running: the idle display must self-heal against render transitions. The full re-assert
			-- (color/indicator resolution) runs on the 20Hz tick; between ticks a cheap alpha/visibility
			-- re-show keeps the resting Always-Show bar healed against transitions without the color work.
			if not TRB.Functions.Bar:IsRenderTransitionActive() then
				if throttleTick then
					self:ApplyIdleState(group, node, idleAlpha, colors, barSettings)
				elseif group.healedHideVersion ~= group.hideVersion then
					group.targetAlpha = idleAlpha
					group.currentAlpha = idleAlpha
					if not group.isVisible then
						group:Show()
						TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
					end
					node:Show()
					group.containerFrame:SetAlpha(idleAlpha)
					group.healedHideVersion = group.hideVersion
				end
				self:SetSteady(group, nil)
			end
		else
			self._renderedFrame = nil
			self._renderedIndicatorVersion = nil
			self._renderedTargetColor = nil
			self._renderedSegmented = nil
			self._renderedDurationVersion = nil
			-- ApplyIdleState only clears overlays for a rendered frame, so a later idle show would bring these back.
			HideOverlays(node.frame.trbCastbarOverlays)
			ApplyHiddenState(group)
			self.isRunning = false
			self.frame:Hide()
			-- Off screen for good: isTracking must stop counting this bar so its anchored text hides too.
			TRB.Functions.BarVisibility:MarkSelfDrivenDirty()
		end
	end
end

-- ============================================================================
-- Event bridge (called from Functions/SpellCast.lua)
-- ============================================================================

-- TEMPORARY DIAGNOSTIC (/trb castname), remove once the "Opening - No Text" display is settled: echoes what
-- UnitCastingInfo/UnitChannelInfo report at cast start next to the spell record's name and the model's pick.
local echoCastNames = false
local function DescribeValue(v)
	if issecretvalue(v) then
		return "<secret " .. type(v) .. ">"
	end
	if v == nil then
		return "nil"
	end
	return '"' .. tostring(v) .. '"'
end
local function EchoCastName(event, spellId, model)
	if not echoCastNames or model.unit ~= "player" then
		return
	end
	local name, text, infoId
	if event == "UNIT_SPELLCAST_START" then
		name, text, _, _, _, _, _, _, infoId = UnitCastingInfo("player")
	else
		name, text, _, _, _, _, _, infoId = UnitChannelInfo("player")
	end
	local recordId = (spellId ~= nil and spellId ~= 0 and not issecretvalue(spellId)) and spellId or infoId
	local record = (recordId ~= nil and not issecretvalue(recordId)) and C_Spell.GetSpellInfo(recordId) or nil
	print(string.format("|cFFFF8800TRB Castbar:|r %s event id=%s | info name=%s text=%s id=%s | GetSpellInfo name=%s | model spell=%s displayName=%s",
		event, DescribeValue(spellId), DescribeValue(name), DescribeValue(text), DescribeValue(infoId), DescribeValue(record and record.name),
		DescribeValue(model.spell and model.spell.name), DescribeValue(model.displayName)))
end
function CastbarRenderer:ToggleCastNameEcho()
	echoCastNames = not echoCastNames
	print("|cFFFF8800TRB Castbar:|r cast name echo " .. (echoCastNames and "ON: open a chest or cast something, then paste the lines it prints" or "OFF"))
end

---Handles a player UNIT_SPELLCAST_* event for the castbar model + render.
---@param event trbSpellCastType|string
---@param spellId integer?
function CastbarRenderer:OnSpellCastEvent(event, spellId)
	local model = self:GetModel()
	if model == nil then
		return
	end
	self._steadyGroup = nil
	local settings, barSettings = self:GetActiveSettings()
	local visibility = self:GetVisibilitySettings(settings)

	-- Only track when the castbar is enabled for this spec ("Never Show" disables it). Keeping the model
	-- idle otherwise ensures IsActive() (which ProcessBars' isTracking and UpdateResourceBarText's
	-- early-out consult) is only ever true when the castbar is actually in use.
	if not self:IsEnabled(visibility) then
		if model:IsActive() then
			model:Stop()
			self:EndRender()
		end
		return
	end

	---Stops tracking a start event whose cast type is deselected in the Show Bar When conditions.
	---@param state string
	---@return boolean # true when the event should be ignored
	local function RejectDisallowedType(state)
		if self:IsCastTypeAllowed(visibility, state) then
			return false
		end
		-- A tracked cast may chain into a disallowed type (e.g. cast into channel): end the old render.
		if model:IsActive() then
			model:Stop()
			self:BeginFadeOut()
		end
		return true
	end

	if event == "UNIT_SPELLCAST_START" then
		-- Bulk crafting: merge the run of individual craft casts into one channel-style bar whose total
		-- time is queued items * single craft cast time (self-correcting as each craft starts).
		if self.isPlayer and barSettings and barSettings.mergeTradeskill ~= false and IsTradeskillCast() then
			local queued = ConsumePendingCraftCount()
			-- Same-recipe check: a different craft started during the grace gap must not be absorbed
			-- into the old merge (unknown/secret ids pass, favoring continuation).
			local sameRecipe = model.spellId == nil or spellId == nil or issecretvalue(spellId) or spellId == model.spellId
			if queued == nil and model.tradeskill and sameRecipe then
				-- Next craft of the active merge: advance the shared timeline and re-place the overlays
				-- (boundary ticks + latency zone) for the re-extrapolated duration.
				model:ContinueTradeskill()
				if self.isRunning then self:SetupOverlays(model) end
				return
			end
			if queued ~= nil and queued > 1 then
				if RejectDisallowedType("channel") then return end
				model:StartTradeskill(spellId, queued)
				self:BeginRender()
				return
			end
			-- Single craft (queued 1/unknown): fall through to the standard cast path.
		end
		if RejectDisallowedType("cast") then return end
		model:StartCast(spellId)
		EchoCastName(event, spellId, model)
		self:BeginRender()
	elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
		if RejectDisallowedType("channel") then return end
		-- Resolve the channel spellId (event arg may be secret) before the profile lookup.
		local channelId = spellId
		if channelId == nil or issecretvalue(channelId) then
			channelId = select(8, UnitChannelInfo(self.unit))
			if issecretvalue(channelId) then channelId = nil end
		end
		local profile = self:ResolveTickProfile(barSettings, channelId)
		if profile ~= nil and not self.isPlayer and not HasReadablePetChannelTiming(self.unit, profile) then
			profile = nil
		end
		model:StartChannel(channelId, profile)
		EchoCastName(event, spellId, model)
		self:BeginRender()
	elseif event == "UNIT_SPELLCAST_EMPOWER_START" then
		if RejectDisallowedType("empower") then return end
		model:StartEmpower(spellId)
		self:BeginRender()
	elseif event == "UNIT_SPELLCAST_DELAYED" then
		model:Delayed()
		if self.isRunning then self:UpdatePushbackOverlay(model) end
	elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
		model:ChannelUpdate()
		if self.isRunning then
			-- Channel end shifted (e.g. a chain): recompute ticks from the profile resolved at channel
			-- start (buff-gated bonuses must not re-evaluate mid-channel -- the buff may have been consumed
			-- by this very cast), then re-place overlays so the latency zone reflects the new duration.
			if model.profile then
				model:ComputeChannelTicks(model.profile, model:GetHasteMultiplier())
			end
			self:SetupOverlays(model)
		end
	elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP"
		or event == "UNIT_SPELLCAST_EMPOWER_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" then
		-- Nothing tracked for this cast (type disallowed at start): there is no render to fade out.
		if not model:IsActive() then
			return
		end
		-- One craft of a bulk-crafting merge finished with more queued: keep the merged bar running
		-- through the inter-cast gap (an INTERRUPTED cancels the whole merge like any other cast).
		if event == "UNIT_SPELLCAST_STOP" and model.tradeskill and model:TradeskillCastStopped() then
			return
		end
		-- A natural finish (not an interrupt) advances the fill to done across the fade; capture it
		-- from the still-active model before Stop() wipes the timeline. INTERRUPTED keeps its frozen fill.
		-- CaptureCompletion freezes the fill (unbinds the native timer) for the cast/channel finishes it
		-- accepts; every other stop -- interrupt, cancel, early empower release -- must also freeze, or the
		-- native SetTimerDuration animation keeps advancing the fill (and the end cap) on its own through the
		-- fade-out. Freeze at the model's current fill so it holds where it stopped rather than draining empty.
		local captured = false
		if event ~= "UNIT_SPELLCAST_INTERRUPTED" then
			captured = self:CaptureCompletion(model)
		end
		if not captured then
			local _, _, _, fill = model:GetProgress()
			self:FreezeFill(fill)
		end
		-- Chain carry (when eligible) is banked inside Stop from state the model already tracks.
		model:Stop()
		self:BeginFadeOut()
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		-- A successful instant cast produces no bar; only tear down if the tracked cast finished.
		-- START/CHANNEL_START/STOP drive the visible lifecycle, so nothing to do here.
	end
end

---The player's renderer, plus the charged combo points it tracks.
---@class TRB.Functions.PlayerCastbarRenderer : TRB.Functions.CastbarRenderer
TRB.Functions.Castbar = CastbarRenderer:New("player", "castbar")

---The player's charged combo point slots as the last charge event left them, with hidden slots dropped. A charge
---event replaces the table, so read it again each tick, and never modify it.
---@return integer[]
function TRB.Functions.Castbar:GetChargedPoints()
	return chargedPoints
end

---The pet's renderer, plus the event plumbing the player's gets from Functions/SpellCast.lua.
---@class TRB.Functions.PetCastbarRenderer : TRB.Functions.CastbarRenderer
TRB.Functions.PetCastbar = CastbarRenderer:New("pet", "petCastbar")

-- The pet's casts, which Functions/SpellCast.lua (the player's alone) never sees. Pets don't empower.
local PET_CAST_EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_SUCCEEDED",
	"UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTED" }
local petEventFrame = CreateFrame("Frame")

---Picks up whatever the pet is casting right now, or ends a cast it no longer is: a new pet, or a loading
---screen that swallowed its cast events, otherwise leaves the bar out of step.
function TRB.Functions.PetCastbar:Resync()
	local model = self:GetModel()
	if model == nil then
		return
	end
	if UnitCastingInfo(self.unit) ~= nil then
		self:OnSpellCastEvent("UNIT_SPELLCAST_START", nil)
	elseif UnitChannelInfo(self.unit) ~= nil then
		self:OnSpellCastEvent("UNIT_SPELLCAST_CHANNEL_START", nil)
	elseif model:IsActive() then
		self:OnSpellCastEvent("UNIT_SPELLCAST_STOP", nil)
	end
	self:EnsureIdleState()
end

---Re-resolves the bar after a spec or talent change can have opened or closed its talent gate.
function TRB.Functions.PetCastbar:RefreshAvailability()
	self:SyncEnabledState()
	self:EnsureIdleState()
end

petEventFrame:SetScript("OnEvent", function(_, event, _, _, spellId)
	local renderer = TRB.Functions.PetCastbar
	if event == "UNIT_PET" or event == "PLAYER_ENTERING_WORLD" or event == "LOADING_SCREEN_DISABLED" then
		renderer:Resync()
	elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "TRAIT_CONFIG_UPDATED" then
		renderer:RefreshAvailability()
		-- The talent gate reads a talent cache rebuilt a moment after these events.
		C_Timer.After(0.5, function()
			renderer:RefreshAvailability()
		end)
	else
		renderer:OnSpellCastEvent(event, spellId)
	end
end)

---Registers the pet's cast events and picks up a cast already under way.
function TRB.Functions.PetCastbar:Enable()
	for _, e in ipairs(PET_CAST_EVENTS) do
		petEventFrame:RegisterUnitEvent(e, self.unit)
	end
	petEventFrame:RegisterUnitEvent("UNIT_PET", "player")
	petEventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
	petEventFrame:RegisterEvent("LOADING_SCREEN_DISABLED")
	petEventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
	petEventFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
	self:Resync()
end

---Unregisters the pet's events and ends any cast on screen.
function TRB.Functions.PetCastbar:Disable()
	petEventFrame:UnregisterAllEvents()
	local model = self:GetModel()
	if model ~= nil and model:IsActive() then
		model:Stop()
	end
	self:EndRender()
end
