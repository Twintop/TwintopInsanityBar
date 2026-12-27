local _, TRB = ...
TRB.Functions = TRB.Functions or {}
TRB.Functions.CooldownManager = {}

local CDM = TRB.Functions.CooldownManager
local L = TRB.Localization

---Signals that can be read for a tracked spell.
---@enum TRB.CdmSignal
CDM.Signal = {
	-- Only meaningful on the buff viewers, which override it with real expiry logic. On the icon
	-- viewers it is just "this item has a cooldownID assigned" and is always true, so it must not
	-- be used as a buff-is-up test there. IsLive() picks the right source per kind.
	ACTIVE = "active",
	-- Numeric remaining/total. BuffBar only: it is the one viewer where Blizzard subtracts
	-- expiration from now every frame and leaves the result on the status bar.
	REMAINING = "remaining",
	DURATION = "duration",
	-- Aura or spell cooldown span held on an item's Cooldown frame. Available on the icon viewers,
	-- which is where actively-cast spells and their target auras live. Both halves are secret in
	-- combat and cannot be subtracted, so these drive nothing on their own -- use REMAINING_TEXT.
	COOLDOWN_START = "cooldownStart",
	COOLDOWN_DURATION = "cooldownDuration",
	-- Display-ready remaining time. The one signal that yields a usable countdown for the icon
	-- viewers, because Blizzard has already formatted it into a font string for us.
	REMAINING_TEXT = "remainingText",
	STACKS = "stacks",
	CHARGES = "charges",
	-- Icon file ID, which follows the aura an entry shows. Secret in combat, so display only.
	ICON = "icon",
	-- Straight off the item's cached aura record rather than a widget. STACKS is the display string
	-- and is blank below two applications; APPLICATIONS is the raw number and is present whenever
	-- the aura is. Spells that pack a payload into that count -- Ignore Pain's absorb pool -- are
	-- read here. POINT_n would be the aura's effect values, but they have never once resolved on
	-- the PTR: `points` does not survive being read off the cached record. Kept because `/trb cdm`
	-- probes them, so the day they start answering is visible rather than guessed at.
	APPLICATIONS = "applications",
	POINT_1 = "point1",
	POINT_2 = "point2",
	POINT_3 = "point3",
}

---POINT_n signal to its index in the aura record's `points` array.
local pointSignalIndex = {
	[CDM.Signal.POINT_1] = 1,
	[CDM.Signal.POINT_2] = 2,
	[CDM.Signal.POINT_3] = 3,
}

-- Reads that are expected to fail for most spells: the cached aura record is absent whenever the
-- buff is down, and which effect values it carries varies per spell. A failure here means "this
-- spell has no such data", not "this frame is broken", so it must not cost the frame its other
-- signals the way a widget error does.
local nonQuarantiningSignals = {
	[CDM.Signal.APPLICATIONS] = true,
	[CDM.Signal.POINT_1] = true,
	[CDM.Signal.POINT_2] = true,
	[CDM.Signal.POINT_3] = true,
}

---Which viewer an item frame came from. Only BUFF_BAR yields a live remaining value.
---@enum TRB.CdmSourceKind
CDM.SourceKind = {
	BUFF_BAR = "buffBar",
	BUFF_ICON = "buffIcon",
	ESSENTIAL = "essential",
	UTILITY = "utility",
}

---Which half of the Cooldown Manager to read from. The same spell can sit in a cooldown viewer and
---a buff viewer at once, holding different things in each: the cooldown viewers describe the cast
---(cooldown, charges) while the buff viewers describe the resulting aura (expiry, stacks). Anywhere
---a source may be named, a `TRB.CdmSourceKind` is accepted just as readily for pinning one viewer.
---@enum TRB.CdmSourceGroup
CDM.SourceGroup = {
	ANY = "any",
	BUFF = "buff",
	COOLDOWN = "cooldown",
}

local groupKinds = {
	[CDM.SourceGroup.BUFF] = {
		[CDM.SourceKind.BUFF_BAR] = true,
		[CDM.SourceKind.BUFF_ICON] = true,
	},
	[CDM.SourceGroup.COOLDOWN] = {
		[CDM.SourceKind.ESSENTIAL] = true,
		[CDM.SourceKind.UTILITY] = true,
	},
}

---@param entry table
---@param selector TRB.CdmSourceGroup|TRB.CdmSourceKind
---@return boolean
local function MatchesSelector(entry, selector)
	if selector == CDM.SourceGroup.ANY or entry.kind == selector then
		return true
	end
	local kinds = groupKinds[selector]
	return kinds ~= nil and kinds[entry.kind] == true
end

-- Index order, and therefore the order an unpinned read considers sources in. The buff viewers come
-- first deliberately: they track real aura expiry, whereas a cooldown viewer reports every spell it
-- holds as active whether or not the buff is up.
local viewerDefinitions = {
	{ globalName = "BuffBarCooldownViewer", kind = CDM.SourceKind.BUFF_BAR },
	{ globalName = "BuffIconCooldownViewer", kind = CDM.SourceKind.BUFF_ICON },
	{ globalName = "EssentialCooldownViewer", kind = CDM.SourceKind.ESSENTIAL },
	{ globalName = "UtilityCooldownViewer", kind = CDM.SourceKind.UTILITY },
}

-- spellId -> array of { frame, kind, viewer }, in viewerDefinitions order. A spell placed in both
-- halves of the Cooldown Manager gets an entry per viewer rather than the last one winning.
local sources = {}
local indexDirty = true
local indexBuiltAt = nil

-- frame -> plain spell IDs it last indexed under. Spell IDs go secret in combat and AddSource drops
-- those, so without this a rebuild landing mid-combat loses the frame until the next one.
local frameSpellIds = {}

-- cooldownID -> buff viewer entry; custom indicators key on it because it stays plain in combat.
local cooldownSources = {}

-- Usable state per viewerDefinitions index, as of the last rebuild. An unusable viewer is skipped by
-- RebuildIndex outright, so one appearing or disappearing changes what the index holds without any
-- event announcing it -- the "only in combat" visibility setting flips it on every pull, and the
-- master CVar flips all four at once. Polled rather than subscribed, at most once per frame.
local viewerShown = {}
local shownCheckedAt = nil

-- Time each viewer was last seen shown, stamped by every usability check. Survives rebuilds, since
-- it is the only record of when the grace period below started.
local viewerLastShown = {}

---True while a viewer is worth indexing: shown now, or hidden within the user's grace period. A
---viewer that hides -- dropping combat with "only in combat" set is the common case -- takes every
---value it carries with it, so without the grace those flicker to unknown and straight back.
---@param index integer
---@param viewer table?
---@param now number
---@return boolean
local function IsViewerUsable(index, viewer, now)
	if viewer ~= nil and viewer:IsShown() then
		viewerLastShown[index] = now
		return true
	end

	local lastShown = viewerLastShown[index]
	local grace = TRB.Data.settings.core.cooldownManagerGracePeriod
	return lastShown ~= nil and grace > 0 and (now - lastShown) < grace
end

---@return boolean
local function ShownStateChanged()
	local now = GetTime()
	if shownCheckedAt == now then
		return false
	end
	shownCheckedAt = now

	for index, definition in ipairs(viewerDefinitions) do
		if IsViewerUsable(index, _G[definition.globalName], now) ~= viewerShown[index] then
			return true
		end
	end

	return false
end

-- 12.2 forbids the viewers to addon code at times, and the answer can differ between two calls in one frame.
---@return boolean
local function CanAccessViewers()
	for _, definition in ipairs(viewerDefinitions) do
		local viewer = _G[definition.globalName]
		if viewer ~= nil then
			return (pcall(viewer.IsShown, viewer))
		end
	end
	return true
end

---True while the client forbids reading the Cooldown Manager's viewers.
---@return boolean
function CDM:IsBlocked()
	return not CanAccessViewers()
end

-- Per-frame memo, one record per signal *per selector*, each keyed by spellId. The selector is part
-- of the key because the same spellId and signal legitimately answer differently depending on which
-- viewer the read resolved to. Freshness is a GetTime() stamp rather than a wipe, so a hit is a few
-- table lookups and neither path allocates.
---@class TRB.CdmSignalCache
---@field stamp table<integer, number>
---@field ok table<integer, boolean>
---@field value table<integer, any>
---@field secret table<integer, boolean>

---@type table<string, table<string, TRB.CdmSignalCache>>
local caches = {}

---@param signal TRB.CdmSignal
---@param selector TRB.CdmSourceGroup|TRB.CdmSourceKind
---@return TRB.CdmSignalCache
local function GetCache(signal, selector)
	local bySelector = caches[signal]
	if bySelector == nil then
		bySelector = {}
		caches[signal] = bySelector
	end
	local cache = bySelector[selector]
	if cache == nil then
		cache = { stamp = {}, ok = {}, value = {}, secret = {} }
		bySelector[selector] = cache
	end
	return cache
end

-- A source that throws is dropped, because an error raised inside bar text processing is far worse
-- than a missing value. Keyed by frame, and item frames are pooled and reassigned to different
-- cooldownIDs, so this must be cleared whenever the index is rebuilt or a frame that failed once
-- would stay silently dead after being recycled for an unrelated spell.
local quarantined = {}

---@param frame table
---@return boolean
local function IsQuarantined(frame)
	local untilTime = quarantined[frame]
	return untilTime ~= nil and untilTime > GetTime()
end

---Drops every cached read and the quarantine list. Called on index rebuilds and from the addon's
---established force-purge so CDM state cannot outlive a spec or talent change.
function CDM:ResetCaches()
	wipe(caches)
	wipe(quarantined)
end

---True when the Cooldown Manager addon is loaded and its frames exist.
---@return boolean
function CDM:IsAvailable()
	if not TRB.Flavor.cooldownManager or C_CooldownViewer == nil or C_CooldownViewer.GetCooldownViewerCooldownInfo == nil then
		return false
	end
	return _G["BuffBarCooldownViewer"] ~= nil
end

---Appends an entry to a spell's source list, ignoring a repeat of a frame already listed -- a
---spell whose live and base IDs are the same must not be indexed against itself twice.
---@param spellId any # Rejected unless plain; secret and nil IDs cannot key the index
---@param entry table
---@param recorded table? # Collects the plain IDs accepted for this frame during this rebuild
local function AddSource(spellId, entry, recorded)
	if not TRB.Functions.Number:IsPlainNumber(spellId) then
		return
	end

	local entries = sources[spellId]
	if entries == nil then
		entries = {}
		sources[spellId] = entries
	end

	for _, existing in ipairs(entries) do
		if existing.frame == entry.frame then
			return
		end
	end

	entries[#entries + 1] = entry
	if recorded ~= nil then
		recorded[#recorded + 1] = spellId
	end
end

---An item's cooldownID. 12.2 can forbid the method while the item's aura is secret; the mixin's own field still reads.
---@param frame table
---@return integer?
local function ReadCooldownId(frame)
	local ok, cooldownID = pcall(frame.GetCooldownID, frame)
	if not ok then
		cooldownID = rawget(frame, "cooldownID")
	end
	return TRB.Functions.Number:IsPlainNumber(cooldownID) and cooldownID or nil
end

---Indexes the extra spell IDs an entry declares. An aura is often a different spell from the ability
---applying it (Coagulating Blood rides on Death Strike), reachable only through linkedSpellIDs.
---@param frame table
---@param entry table
---@param recorded table? # Collects the plain IDs accepted for this frame during this rebuild
---@return boolean # True when the entry's metadata was reachable, so the linked IDs are complete
local function IndexLinkedSpellIds(frame, entry, recorded)
	if C_CooldownViewer == nil or C_CooldownViewer.GetCooldownViewerCooldownInfo == nil
		or frame.GetCooldownID == nil then
		return false
	end

	local cooldownID = ReadCooldownId(frame)
	if cooldownID == nil then
		return false
	end

	local okInfo, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cooldownID)
	if not okInfo or type(info) ~= "table" then
		return false
	end

	AddSource(info.spellID, entry, recorded)
	AddSource(info.overrideSpellID, entry, recorded)

	if type(info.linkedSpellIDs) == "table" then
		for _, linkedSpellId in ipairs(info.linkedSpellIDs) do
			AddSource(linkedSpellId, entry, recorded)
		end
	end

	return true
end

---Indexes a spell against an item frame. Both the live and base spell IDs are recorded so a
---talent-overridden spell still resolves from whichever ID the spec data uses, plus every ID the
---entry's metadata links to it.
---@param frame table
---@param kind TRB.CdmSourceKind
---@param viewer table
local function IndexItemFrame(frame, kind, viewer)
	local entry = { frame = frame, kind = kind, viewer = viewer }
	local recorded = {}

	if groupKinds[CDM.SourceGroup.BUFF][kind] and frame.GetCooldownID ~= nil then
		local cooldownID = ReadCooldownId(frame)
		-- Spare pooled frames carry no cooldownID.
		if cooldownID ~= nil and cooldownSources[cooldownID] == nil then
			cooldownSources[cooldownID] = entry
		end
	end

	local okLive, liveSpellId = pcall(frame.GetSpellID, frame)
	if okLive then
		AddSource(liveSpellId, entry, recorded)
	end

	local okBase, baseSpellId = pcall(frame.GetBaseSpellID, frame)
	if okBase then
		AddSource(baseSpellId, entry, recorded)
	end

	local metadataResolved = IndexLinkedSpellIds(frame, entry, recorded)

	-- A complete read is authoritative, and replacing is how a recycled frame corrects itself.
	if metadataResolved and #recorded > 0 then
		frameSpellIds[frame] = recorded
		return
	end

	-- Partial read: what's missing is the linked aura IDs, so union with the remembered set instead
	-- of replacing. AddSource dedupes by frame, so `recorded` ends up holding the union.
	local known = frameSpellIds[frame]
	if known ~= nil then
		for _, spellId in ipairs(known) do
			AddSource(spellId, entry, recorded)
		end
	end

	if #recorded > 0 then
		frameSpellIds[frame] = recorded
	end
end

---A viewer's item frames. In combat 12.2 forbids calling methods on the items, which GetItemFrames does, so the
---pool is walked directly instead.
---@param viewer table
---@param into table[]
---@return boolean ok
local function CollectItemFrames(viewer, into)
	local ok, itemFrames = pcall(viewer.GetItemFrames, viewer)
	if ok and type(itemFrames) == "table" then
		for _, frame in ipairs(itemFrames) do
			into[#into + 1] = frame
		end
		return true
	end

	local pool = viewer.itemFramePool
	if pool == nil or pool.EnumerateActive == nil then
		return false
	end
	local count = #into
	ok = pcall(function()
		for frame in pool:EnumerateActive() do
			into[#into + 1] = frame
		end
	end)
	if not ok then
		for index = #into, count + 1, -1 do
			into[index] = nil
		end
	end
	return ok
end

local rebuildRefusedAt = nil

---Walks every viewer and rebuilds the spellId index. Read-only by design: nothing here calls a
---setter or a refresh method, which would run Blizzard's code under our taint and error.
function CDM:RebuildIndex()
	local now = GetTime()
	if not CanAccessViewers() then
		indexDirty = true
		rebuildRefusedAt = now
		return
	end

	local available = self:IsAvailable()
	local shown = {}
	local framesByViewer = {}
	for index, definition in ipairs(viewerDefinitions) do
		local viewer = _G[definition.globalName]
		shown[index] = IsViewerUsable(index, viewer, now)
		-- A hidden viewer has unregistered its events and is serving stale data, which is exactly
		-- what the grace period trades for: frozen values beat values that vanish and return.
		if available and shown[index] and viewer.GetItemFrames ~= nil then
			local frames = {}
			if not CollectItemFrames(viewer, frames) then
				-- The last index stands until the items can be listed again.
				indexDirty = true
				rebuildRefusedAt = now
				return
			end
			framesByViewer[index] = frames
		end
	end

	wipe(sources)
	wipe(cooldownSources)
	wipe(viewerShown)
	-- A rebuild means frame->spell assignments may have changed, so every memoized read from the old mapping is void.
	self:ResetCaches()
	indexDirty = false
	indexBuiltAt = now
	shownCheckedAt = now

	-- Recorded even when unavailable, so the poll doesn't read an empty table as a change every frame.
	for index, definition in ipairs(viewerDefinitions) do
		viewerShown[index] = shown[index]
		local frames = framesByViewer[index]
		if frames ~= nil then
			local viewer = _G[definition.globalName]
			for _, frame in ipairs(frames) do
				if frame ~= nil and frame.GetSpellID ~= nil then
					IndexItemFrame(frame, definition.kind, viewer)
				end
			end
		end
	end
end

---Marks the index stale; the next read rebuilds it.
function CDM:MarkIndexDirty()
	indexDirty = true
end

---Brings the index up to date where the viewers can be read; otherwise the last index stands and each read
---protects itself.
---@return boolean
local function EnsureIndex()
	local now = GetTime()
	if rebuildRefusedAt == now or (not indexDirty and shownCheckedAt == now) then
		return true
	end
	if CanAccessViewers() and (indexDirty or ShownStateChanged()) then
		CDM:RebuildIndex()
	end
	return true
end

---The single funnel for spellId: every public read reaches the index through here, so this is
---where a caller passing a nil or secret ID is turned away rather than indexing `sources` with it.
---With no selector the first matching source wins, which is the buff viewers where a spell is in
---both -- name a group or a kind to pin the read to the half of the Cooldown Manager you want.
---@param spellId integer
---@param selector TRB.CdmSourceGroup|TRB.CdmSourceKind|nil # Defaults to ANY
---@return table? entry
local function GetSource(spellId, selector)
	if not TRB.Functions.Number:IsPlainNumber(spellId) then
		return nil
	end
	if not EnsureIndex() then
		return nil
	end

	local entries = sources[spellId]
	if entries == nil then
		return nil
	end

	selector = selector or CDM.SourceGroup.ANY
	for _, entry in ipairs(entries) do
		if not IsQuarantined(entry.frame) and MatchesSelector(entry, selector) then
			return entry
		end
	end

	return nil
end

---True when this spell is present in one of the user's visible viewers. Always a plain boolean,
---so it is safe for conditional logic and for deciding whether a variable renders at all.
---@param spellId integer
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return boolean
function CDM:IsTracked(spellId, source)
	return GetSource(spellId, source) ~= nil
end

---Picks the first of several candidate spell IDs the user actually has placed in a viewer. A talent
---and the buff it applies are separate IDs, and which one an item answers to depends on how that
---Cooldown Manager entry was configured, so callers offer every ID the spec data knows and take
---whichever resolves.
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@param ... integer|nil # Candidate spell IDs, in preference order; nils are skipped
---@return integer? # nil when none of them are tracked
function CDM:ResolveTrackedSpellId(source, ...)
	for index = 1, select("#", ...) do
		local spellId = select(index, ...)
		if spellId ~= nil and GetSource(spellId, source) ~= nil then
			return spellId
		end
	end
	return nil
end

---True when this spell resolves to a source that can supply a live remaining time. Pinned to the
---bar viewer, which is the only one where Blizzard leaves a subtracted remaining value behind.
---@param spellId integer
---@return boolean
function CDM:HasLiveDuration(spellId)
	return GetSource(spellId, CDM.SourceKind.BUFF_BAR) ~= nil
end

---Performs the widget read for one signal. Split out so it can be handed to pcall directly
---rather than through a per-call closure.
---@param entry table
---@param signal TRB.CdmSignal
---@return any
local function ReadSignal(entry, signal)
	local frame = entry.frame
	local kind = entry.kind

	if signal == CDM.Signal.ACTIVE then
		local ok, isActive = pcall(frame.IsActive, frame)
		if ok then
			return isActive
		end
		-- The mixin's own field, for when 12.2 forbids the method.
		return rawget(frame, "isActive")
	end

	if signal == CDM.Signal.REMAINING then
		-- Only the bar viewer has Blizzard subtracting expiration from now every frame. The icon
		-- viewers expose start+duration, which we are not permitted to subtract ourselves.
		return frame.Bar:GetValue()
	end

	if signal == CDM.Signal.DURATION then
		local _, maxValue = frame.Bar:GetMinMaxValues()
		return maxValue
	end

	if signal == CDM.Signal.COOLDOWN_START then
		local startTime = frame.Cooldown:GetCooldownTimes()
		return startTime
	end

	if signal == CDM.Signal.COOLDOWN_DURATION then
		local _, cooldownDuration = frame.Cooldown:GetCooldownTimes()
		return cooldownDuration
	end

	if signal == CDM.Signal.REMAINING_TEXT then
		if kind == CDM.SourceKind.BUFF_BAR then
			return frame.Bar.Duration:GetText()
		end
		return frame.Cooldown:GetCountdownFontString():GetText()
	end

	if signal == CDM.Signal.STACKS then
		if kind == CDM.SourceKind.BUFF_BAR then
			return frame.Icon.Applications:GetText()
		end
		return frame.Applications.Applications:GetText()
	end

	if signal == CDM.Signal.CHARGES then
		return frame.ChargeCount.Current:GetText()
	end

	if signal == CDM.Signal.ICON then
		return frame:GetIconTexture():GetTexture()
	end

	if signal == CDM.Signal.APPLICATIONS then
		return frame.auraDataCached.applications
	end

	local pointIndex = pointSignalIndex[signal]
	if pointIndex ~= nil then
		return frame.auraDataCached.points[pointIndex]
	end

	return nil
end

---True when this source kind can supply this signal at all.
---@param entry table
---@param signal TRB.CdmSignal
---@return boolean
local function SupportsSignal(entry, signal)
	local frame = entry.frame
	local kind = entry.kind

	if signal == CDM.Signal.ACTIVE then
		return frame.IsActive ~= nil
	end

	if signal == CDM.Signal.REMAINING or signal == CDM.Signal.DURATION then
		return kind == CDM.SourceKind.BUFF_BAR and frame.Bar ~= nil
	end

	if signal == CDM.Signal.COOLDOWN_START or signal == CDM.Signal.COOLDOWN_DURATION then
		return frame.Cooldown ~= nil
	end

	if signal == CDM.Signal.REMAINING_TEXT then
		if kind == CDM.SourceKind.BUFF_BAR then
			return frame.Bar ~= nil and frame.Bar.Duration ~= nil
		end
		-- The countdown font string only carries text while the user has timers enabled for that
		-- viewer; it exists either way, so an empty read is a settings answer, not an error.
		return frame.Cooldown ~= nil and frame.Cooldown.GetCountdownFontString ~= nil
			and frame.Cooldown:GetCountdownFontString() ~= nil
	end

	if signal == CDM.Signal.STACKS then
		if kind == CDM.SourceKind.BUFF_BAR then
			return frame.Icon ~= nil and frame.Icon.Applications ~= nil
		end
		if kind == CDM.SourceKind.BUFF_ICON then
			return frame.Applications ~= nil and frame.Applications.Applications ~= nil
		end
		return false
	end

	if signal == CDM.Signal.CHARGES then
		return frame.ChargeCount ~= nil and frame.ChargeCount.Current ~= nil
	end

	if signal == CDM.Signal.ICON then
		return frame.GetIconTexture ~= nil
	end

	if signal == CDM.Signal.APPLICATIONS or pointSignalIndex[signal] ~= nil then
		-- Every item kind refreshes an aura instance, so this is not gated on the viewer. The record
		-- is nil while the aura is down, and may itself be a secret table; `~= nil` holds either way.
		return frame.auraDataCached ~= nil
	end

	return false
end

---Reads a signal, memoized for the current frame.
---@param spellId integer
---@param signal TRB.CdmSignal
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil # Which viewer to read from; defaults to ANY
---@return boolean ok # False means "no data"; callers must not substitute a guess
---@return any value
---@return boolean isSecret
function CDM:Read(spellId, signal, source)
	-- spellId is validated by GetSource; signal is guarded here because it keys the memo.
	if signal == nil then
		return false, nil, false
	end
	source = source or CDM.SourceGroup.ANY

	local entry = GetSource(spellId, source)
	if entry == nil then
		return false, nil, false
	end

	local cache = GetCache(signal, source)
	local now = GetTime()
	if cache.stamp[spellId] == now then
		return cache.ok[spellId], cache.value[spellId], cache.secret[spellId]
	end

	cache.stamp[spellId] = now

	local supportOk, supported = pcall(SupportsSignal, entry, signal)
	if not supportOk then
		cache.stamp[spellId] = nil
		return false, nil, false
	end
	if not supported then
		cache.ok[spellId] = false
		cache.value[spellId] = nil
		cache.secret[spellId] = false
		return false, nil, false
	end

	local ok, value = pcall(ReadSignal, entry, signal)
	if not ok then
		-- Not memoized: 12.2 can refuse a read in one call and allow it later in the same frame.
		cache.stamp[spellId] = nil
		return false, nil, false
	end

	local isSecret = issecretvalue(value)
	cache.ok[spellId] = true
	cache.value[spellId] = value
	cache.secret[spellId] = isSecret
	return true, value, isSecret
end

---Returns a signal only when it is a plain (non-secret) value. Logic sinks -- the compiled
---conditional engine and indicator condition maps -- branch on what they are given, so a secret
---reaching them raises. nil means "unknowable", and callers fall back to their own event-driven
---state rather than guessing.
---@param spellId integer
---@param signal TRB.CdmSignal
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return any? # nil when unavailable or secret
function CDM:ReadPlain(spellId, signal, source)
	local ok, value, isSecret = self:Read(spellId, signal, source)
	if not ok or isSecret then
		return nil
	end
	return value
end

---True when a signal read succeeded and carried a value, false when it read as empty, nil when
---there was no data at all. Works even for secret values: `~= nil` is one of the few operations
---permitted on a secret, so this converts "there is a countdown running" into a plain boolean
---without ever observing the number behind it.
---@param spellId integer
---@param signal TRB.CdmSignal
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return boolean? # nil only when unavailable
function CDM:HasSignal(spellId, signal, source)
	local ok, value = self:Read(spellId, signal, source)
	if not ok then
		return nil
	end
	return value ~= nil
end

---True while this spell has a countdown running -- a DoT ticking on the target for an actively
---cast spell, or a cooldown in progress. Plain boolean, safe for logic and indicator conditions.
---@param spellId integer
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return boolean? # nil when unavailable
function CDM:HasTimer(spellId, source)
	return self:HasSignal(spellId, CDM.Signal.REMAINING_TEXT, source)
end

---Boolean form of ReadPlain, for indicator condition maps and `lookupLogic`. Reads the ok flag
---rather than testing the value, because a successful read can legitimately return nil: an item
---whose buff has never been up reports IsActive() as nil, which means "not active", not "no data".
---@param spellId integer
---@param signal TRB.CdmSignal
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return boolean? # nil only when unavailable or secret
function CDM:ReadPlainBoolean(spellId, signal, source)
	local ok, value, isSecret = self:Read(spellId, signal, source)
	if not ok or isSecret then
		return nil
	end
	return value == true
end

---Formats a signal for display. The result may be a secret string, which is legal to hand to
---`FontString:SetText`/`SetFormattedText` and to `TRB.Data.lookup`, but must never reach logic
---or string concatenation.
---@param spellId integer
---@param signal TRB.CdmSignal
---@param format string? # Defaults to "%s"; numeric signals should pass an explicit precision
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return string? # nil when unavailable
---@return boolean isSecret
function CDM:ReadFormatted(spellId, signal, format, source)
	local ok, value = self:Read(spellId, signal, source)
	if not ok or value == nil then
		return nil, false
	end

	-- Stack and charge signals are already strings from the widget; reformatting them only risks
	-- a type mismatch against the caller's format.
	if signal == CDM.Signal.STACKS or signal == CDM.Signal.CHARGES then
		return value, issecretvalue(value)
	end

	local formatOk, formatted = pcall(string.format, format or "%s", value)
	if not formatOk then
		return nil, false
	end
	return formatted, issecretvalue(formatted)
end

---Reads how long a tracked buff has left. Only Tracked Bars leave a number behind; any other viewer has the countdown
---text it formatted, which is empty while its timers are off.
---@param spellId integer
---@return number? remaining # secret in combat
---@return string? remainingText # secret in combat
function CDM:ReadRemaining(spellId)
	local hasNumber, remaining = self:Read(spellId, CDM.Signal.REMAINING, CDM.SourceKind.BUFF_BAR)
	if hasNumber then
		return remaining, nil
	end
	local hasText, remainingText = self:Read(spellId, CDM.Signal.REMAINING_TEXT, CDM.SourceGroup.BUFF)
	if hasText and remainingText ~= nil and (issecretvalue(remainingText) or remainingText ~= "") then
		return nil, remainingText
	end
	return nil, nil
end

---Refreshes the time left in a buff's custom properties, `remaining` or `remainingText`.
---@param buff TRB.Classes.SnapshotBuff
---@param spellId integer? # nil while the buff is down or nothing tracks it
function CDM:RefreshBuffTime(buff, spellId)
	local properties = buff.customProperties
	if spellId ~= nil then
		properties.remaining, properties.remainingText = self:ReadRemaining(spellId)
	else
		properties.remaining, properties.remainingText = nil, nil
	end
end

---Refreshes a buff that an event also shows, such as a glow. While something tracks it, the Cooldown Manager decides
---whether it is up: the event stays silent across refreshes and stack changes, and carries no stacks or time.
---@param buff TRB.Classes.SnapshotBuff
---@param ... integer? # the spell ids its entry may go by
---@return boolean hasEnded # whether the Cooldown Manager saw it end just now
function CDM:RefreshProcBuff(buff, ...)
	-- The buff viewers describe the aura; a cooldown viewer would describe the cast.
	local spellId = self:ResolveTrackedSpellId(CDM.SourceGroup.BUFF, ...)
	local wasActive, isUp, stacks = buff.isActive, false, nil
	if spellId ~= nil then
		-- Blizzard drops the aura's record the moment it ends, so having a count also means the buff is up.
		isUp, stacks = self:Read(spellId, CDM.Signal.APPLICATIONS, CDM.SourceGroup.BUFF)
		if isUp then
			buff:InitializeCustomSimple(true)
		elseif wasActive then
			buff:Reset()
		end
	end
	buff.customProperties.stacks = stacks
	self:RefreshBuffTime(buff, isUp and spellId or nil)
	if wasActive ~= buff.isActive then
		TRB.Data.lookupDirty = true
	end
	return wasActive and not buff.isActive
end

---Refreshes a buff that only the Cooldown Manager sees.
---@param buff TRB.Classes.SnapshotBuff
---@param spellId integer? # nil while nothing tracks it
---@param isUp boolean?
function CDM:RefreshTrackedBuff(buff, spellId, isUp)
	local wasActive = buff.isActive
	if isUp then
		buff:InitializeCustomSimple()
	elseif wasActive then
		buff:Reset()
	end
	self:RefreshBuffTime(buff, isUp and spellId or nil)
	if wasActive ~= buff.isActive then
		TRB.Data.lookupDirty = true
	end
end

---RefreshTrackedBuff for a buff that counts as up while its entry is live, for a class that also shows whether anything
---tracks it: the spell id it is tracked under stays in the buff's custom properties as `trackedId`, nil while nothing does.
---@param buff TRB.Classes.SnapshotBuff
---@param ... integer? # the spell ids its entry may go by
function CDM:RefreshLiveBuff(buff, ...)
	-- The buff viewers describe the aura; a cooldown viewer would describe the cast.
	local spellId, properties = self:ResolveTrackedSpellId(CDM.SourceGroup.BUFF, ...), buff.customProperties
	self:RefreshTrackedBuff(buff, spellId, spellId ~= nil and self:IsLive(spellId, CDM.SourceGroup.BUFF))
	if properties.trackedId ~= spellId then
		properties.trackedId = spellId
		TRB.Data.lookupDirty = true
	end
end

---Writes a display value into the bar text lookup table. Secret-safe: lookup values are consumed
---by string.format in GetReturnText, never concatenated.
---@param lookup table
---@param key string
---@param spellId integer
---@param signal TRB.CdmSignal
---@param format string?
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return boolean written
function CDM:FeedLookup(lookup, key, spellId, signal, format, source)
	local formatted = self:ReadFormatted(spellId, signal, format, source)
	if formatted == nil then
		return false
	end
	lookup[key] = formatted
	return true
end

---Writes a logic value into `lookupLogic` only when it is plain. Returns false when the value was
---unavailable or secret so the caller can seed its own fallback instead.
---@param lookupLogic table
---@param key string
---@param spellId integer
---@param signal TRB.CdmSignal
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return boolean written
function CDM:FeedLogic(lookupLogic, key, spellId, signal, source)
	local value = self:ReadPlain(spellId, signal, source)
	if value == nil then
		return false
	end
	lookupLogic[key] = value
	return true
end

---Writes an indicator condition only when it is a plain boolean, matching FeedLogic's contract.
---@param conditionMap table<string, boolean>
---@param key string
---@param spellId integer
---@param signal TRB.CdmSignal
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return boolean written
function CDM:FeedIndicatorCondition(conditionMap, key, spellId, signal, source)
	local value = self:ReadPlainBoolean(spellId, signal, source)
	if value == nil then
		return false
	end
	conditionMap[key] = value
	return true
end

---Gate for a CDM-backed bar text variable, shaped for a `specValidVars` entry: plain boolean,
---never nil. False suppresses rendering, which is the safe direction when the answer is unknowable.
---Source depends on the viewer: the buff viewers track real expiry through IsActive(), while the
---icon viewers report IsActive() as true for anything assigned, so those are gated on whether a
---countdown is actually running instead.
---@param spellId integer
---@param source TRB.CdmSourceGroup|TRB.CdmSourceKind|nil
---@return boolean
function CDM:IsLive(spellId, source)
	source = source or CDM.SourceGroup.ANY
	local entry = GetSource(spellId, source)
	if entry == nil then
		return false
	end

	-- Which test to apply follows the source the read actually resolved to, not what was asked for,
	-- since a group can land on either half.
	if entry.kind == CDM.SourceKind.BUFF_BAR or entry.kind == CDM.SourceKind.BUFF_ICON then
		local active = self:ReadPlainBoolean(spellId, CDM.Signal.ACTIVE, source)
		if active == nil then
			-- Unreadable or secret. The frame exists and Blizzard is updating it, so fall back to
			-- presence and let the caller's own event-driven state decide.
			return true
		end
		return active
	end

	local hasTimer = self:HasTimer(spellId, source)
	if hasTimer == nil then
		return true
	end
	return hasTimer
end

---Applies min/max and value to a status bar. Module-local so pcall gets a plain function.
---@param frame StatusBar
---@param duration any
---@param remaining any
local function ApplyBarValues(frame, duration, remaining)
	frame:SetMinMaxValues(0, duration)
	frame:SetValue(remaining)
end

---Drives a bar node's fill straight from the CDM, normalised inside the widget so no arithmetic
---touches the secret. Bar viewer only -- icon viewers compute no remaining value; they need the aura engine.
---@param node TRB.Classes.BarNode
---@param spellId integer
---@return boolean applied
function CDM:ApplyToBarNode(node, spellId)
	-- Boundary guard only. BarNode:GetFrame() is declared to return a StatusBar, so the frame and
	-- its setters are taken on trust; the pcall covers the part that is actually uncertain, which
	-- is whether a secret survives being forwarded into the widget.
	if node == nil or not self:HasLiveDuration(spellId) then
		return false
	end

	local durationOk, duration = self:Read(spellId, CDM.Signal.DURATION, CDM.SourceKind.BUFF_BAR)
	local remainingOk, remaining = self:Read(spellId, CDM.Signal.REMAINING, CDM.SourceKind.BUFF_BAR)
	if not durationOk or not remainingOk then
		return false
	end

	local applied = pcall(ApplyBarValues, node:GetFrame(), duration, remaining)
	node:MarkFrameWritten()
	return applied
end

---Fills a bar node with the time a tracked buff has left: by the aura engine, or from its Tracked Bars entry without it.
---Paint the node first, since the engine's fill mirrors its art and would trail a color change by a frame.
---@param node TRB.Classes.BarNode
---@param buff TRB.Classes.SnapshotBuff
---@param trackedId integer? # the spell id it is tracked under; nil while it isn't
---@param ... integer? # the aura's own spell ids
function CDM:DrawBuffTime(node, buff, trackedId, ...)
	if TRB.Functions.AuraEngine:Attach(node, "player", "HELPFUL", ...) then
		return
	end
	if trackedId == nil or not buff.isActive or not self:ApplyToBarNode(node, trackedId) then
		node:SetMinMax(0, 1)
		node:SetValue(0)
	end
end

---True while the aura a buff viewer entry tracks is up, false while it's down, nil when no usable buff
---viewer holds the entry. Only the cached aura record's presence is read, so the answer is always plain.
---@param cooldownID integer
---@return boolean?
function CDM:IsCooldownActive(cooldownID)
	if not TRB.Functions.Number:IsPlainNumber(cooldownID) then
		return nil
	end
	if not EnsureIndex() then
		return nil
	end

	local entry = cooldownSources[cooldownID]
	if entry == nil or IsQuarantined(entry.frame) then
		return nil
	end
	return entry.frame.auraDataCached ~= nil
end

---Whether the aura a cooldown viewer's item tracks for its spell is up, such as a DoT on the target: nil when no
---usable cooldown viewer holds the spell.
---@param spellId integer
---@return boolean?
function CDM:IsSpellAuraActive(spellId)
	local entry = GetSource(spellId, CDM.SourceGroup.COOLDOWN)
	if entry == nil then
		return nil
	end
	return entry.frame.auraDataCached ~= nil
end

---Which buff viewer holds an entry, or nil when no usable one does.
---@param cooldownID integer
---@return TRB.CdmSourceKind?
function CDM:GetCooldownSourceKind(cooldownID)
	if not TRB.Functions.Number:IsPlainNumber(cooldownID) then
		return nil
	end
	if not EnsureIndex() then
		return nil
	end
	local entry = cooldownSources[cooldownID]
	if entry == nil or IsQuarantined(entry.frame) then
		return nil
	end
	return entry.kind
end

---Reads a signal from the buff viewer entry with this cooldownID, which stays plain where a spell ID goes secret.
---@param cooldownID integer
---@param signal TRB.CdmSignal
---@return boolean ok # False means "no data"
---@return any value
---@return boolean isSecret
function CDM:ReadCooldown(cooldownID, signal)
	if signal == nil or not TRB.Functions.Number:IsPlainNumber(cooldownID) then
		return false, nil, false
	end
	if not EnsureIndex() then
		return false, nil, false
	end
	local entry = cooldownSources[cooldownID]
	if entry == nil or IsQuarantined(entry.frame) then
		return false, nil, false
	end
	local supportOk, supported = pcall(SupportsSignal, entry, signal)
	if not supportOk or not supported then
		return false, nil, false
	end
	local ok, value = pcall(ReadSignal, entry, signal)
	if not ok then
		return false, nil, false
	end
	return true, value, issecretvalue(value)
end

---A custom Color Indicator's or Buff Alert's condition: which source it reads and what must hold.
---@class TRB.CustomIndicatorCondition
---@field source string # CDM.CONDITION_SOURCE, Threshold.CONDITION_SOURCE for a threshold line's state, or Aura.CONDITION_SOURCE for a player buff
---@field cooldownID integer? # CDM conditions only
---@field settingKey string? # Threshold conditions only: the line's `thresholdDictionary` key
---@field state string # A CDM.ConditionState, Threshold.ConditionState, or Aura.ConditionState value
---@field name string? # Display name, cached for panels shown while on another spec
---@field spellID integer? # The entry's spell, cached so a renumbered entry can be found again; an aura condition's buff

CDM.CONDITION_SOURCE = "cdm"

---@enum TRB.CdmConditionState
CDM.ConditionState = {
	ACTIVE = "active",
}

---Whether one custom indicator condition holds right now, or nil when the Cooldown Manager can't answer.
---@param condition TRB.CustomIndicatorCondition
---@return boolean?
function CDM:ReadCondition(condition)
	local cooldownID = condition.cooldownID
	if condition.source ~= CDM.CONDITION_SOURCE or condition.state ~= CDM.ConditionState.ACTIVE or cooldownID == nil then
		return false
	end
	local isActive = self:IsCooldownActive(cooldownID)
	-- With no buff viewer showing it, an ability's own aura is followed from its cooldown viewer item.
	if isActive == nil and condition.spellID ~= nil then
		isActive = self:IsSpellAuraActive(condition.spellID)
	end
	return isActive
end

---Whether one custom indicator condition holds right now. Unknown answers count as not met.
---@param condition TRB.CustomIndicatorCondition
---@return boolean
function CDM:IsConditionMet(condition)
	return self:ReadCondition(condition) == true
end

---Whether the user's Cooldown Manager layout can be read and judged right now.
---@enum TRB.CdmLayoutStatus
CDM.LayoutStatus = {
	READY = "ready",
	UNAVAILABLE = "unavailable",
	DISABLED = "disabled",
	NOT_READY = "notReady",
}

---Picker heading for a passive layout entry: whether the character has it, and whether it's displayed.
---@enum TRB.CdmLayoutGroup
CDM.LayoutGroup = {
	DISPLAYED = "displayed",
	INACTIVE = "inactive",
	NOT_DISPLAYED = "notDisplayed",
	INACTIVE_NOT_DISPLAYED = "inactiveNotDisplayed",
}

---Whether a passive layout entry can drive an indicator, and why not.
---@enum TRB.CdmEntryState
CDM.EntryState = {
	TRACKED = "tracked",
	NOT_DISPLAYED = "notDisplayed",
	NOT_LEARNED = "notLearned",
	NO_TRINKET_BUFF = "noTrinketBuff",
	UNAVAILABLE = "unavailable",
}

---One entry of the passive half of the user's layout.
---@class TRB.CdmLayoutEntry
---@field cooldownID integer
---@field group TRB.CdmLayoutGroup
---@field state TRB.CdmEntryState # Not learned (or the like) takes precedence over not displayed
---@field displayed boolean # In Tracked Buffs or Tracked Bars
---@field name string? # nil when the entry's spell ID is secret
---@field icon any
---@field spellID integer? # The entry's own spell, for re-linking; nil for trinkets and consumables
---@field tooltipSpellID integer? # The spell its tooltip shows: the override when there is one
---@field equipSlot integer? # Trinket slot, for an item tooltip
---@field isPotion boolean

-- Trinket slot -> the number players know it by.
local trinketNumberBySlot = { [13] = 1, [14] = 2 }
local COMBAT_POTION_SPELL_CATEGORY = 4

-- Passive category -> displayed; built lazily since Blizzard's Lua adds the Hidden pseudo-categories.
local passiveCategoryDisplayed = nil

---@return table<integer, boolean>?
local function GetPassiveCategories()
	if passiveCategoryDisplayed ~= nil then
		return passiveCategoryDisplayed
	end
	-- Probed by name: the passive categories differ between client builds.
	local categories = Enum.CooldownViewerCategory --[[@as table<string, integer?>]]
	if categories == nil or categories.HiddenPassive == nil then
		return nil
	end

	passiveCategoryDisplayed = {
		[categories.TrackedBuff] = true,
		[categories.TrackedBar] = true,
		[categories.HiddenPassive] = false,
	}
	if categories.SpecAgnosticTracked ~= nil then
		passiveCategoryDisplayed[categories.SpecAgnosticTracked] = false
	end
	if categories.EquipSlotTracked ~= nil then
		passiveCategoryDisplayed[categories.EquipSlotTracked] = false
	end
	return passiveCategoryDisplayed
end

---Blizzard's built layout and its provider. Read in place: the provider's other getters rebuild the
---table, which from our tainted code would taint it.
---@return table? displayData
---@return table? provider
local function GetDisplayData()
	local settings = _G["CooldownViewerSettings"]
	local provider = settings ~= nil and settings.GetDataProvider ~= nil and settings:GetDataProvider() or nil
	if provider == nil or provider.GetDisplayData == nil then
		return nil, nil
	end
	local displayData = provider:GetDisplayData()
	if displayData == nil or type(displayData.orderedCooldownIDs) ~= "table" or type(displayData.cooldownInfoByID) ~= "table" then
		return nil, provider
	end
	return displayData, provider
end

---@return TRB.CdmLayoutStatus
---@return string? # Blizzard's own reason when unavailable
function CDM:GetLayoutStatus()
	local availableApi = TRB.Flavor.cooldownManager and C_CooldownViewer ~= nil and C_CooldownViewer.IsCooldownViewerAvailable or nil
	if availableApi == nil then
		return CDM.LayoutStatus.UNAVAILABLE, nil
	end
	local isAvailable, failureReason = availableApi()
	if not isAvailable then
		return CDM.LayoutStatus.UNAVAILABLE, failureReason
	end
	if not C_CVar.GetCVarBool("cooldownViewerEnabled") then
		return CDM.LayoutStatus.DISABLED, nil
	end

	local displayData, provider = GetDisplayData()
	if displayData == nil or provider == nil or provider.displayDataDirty or GetPassiveCategories() == nil then
		return CDM.LayoutStatus.NOT_READY, nil
	end
	return CDM.LayoutStatus.READY, nil
end

---@param spellId any
---@return string?
---@return any
local function DescribeSpell(spellId)
	if not TRB.Functions.Number:IsPlainNumber(spellId) then
		return nil, nil
	end
	local icon = C_Spell.GetSpellTexture(spellId)
	return C_Spell.GetSpellName(spellId), icon
end

---Builds the entry for a layout record, or nil when it isn't a passive one.
---@param cooldownID integer
---@param info table
---@return TRB.CdmLayoutEntry?
local function DescribeEntry(cooldownID, info)
	local categories = GetPassiveCategories()
	local category = info.category
	if categories == nil or issecretvalue(category) or categories[category] == nil or issecretvalue(info.isKnown) then
		return nil
	end

	local known = info.isKnown == true
	local displayed = categories[category]
	---@type TRB.CdmLayoutEntry
	local entry = { cooldownID = cooldownID, group = CDM.LayoutGroup.DISPLAYED, state = CDM.EntryState.TRACKED, displayed = displayed, isPotion = false }
	local slot = info.equipSlot
	local trinketNumber = not issecretvalue(slot) and trinketNumberBySlot[slot] or nil

	if trinketNumber ~= nil then
		local itemId = GetInventoryItemID("player", slot)
		local itemName = nil
		if itemId == nil then
			itemName = L["CustomIndicatorEmptySlot"]
		else
			-- An uncached item has no name yet, but its inventory link already carries one.
			itemName = C_Item.GetItemNameByID(itemId)
			if itemName == nil then
				local link = GetInventoryItemLink("player", slot)
				itemName = link ~= nil and link:match("%[(.-)%]") or nil
			end
		end
		if itemName ~= nil then
			entry.name = string.format(L["CustomIndicatorTrinketFormat"], trinketNumber, itemName)
			if not issecretvalue(info.buffSlot) and info.buffSlot == 2 then
				entry.name = entry.name .. L["CustomIndicatorSecondBuffSuffix"]
			end
		end
		entry.icon = GetInventoryItemTexture("player", slot)
		entry.equipSlot = slot
	elseif info.spellCategoryID ~= nil then
		-- A consumable's spell follows the potion last used, so it is never cached for re-linking.
		entry.isPotion = not issecretvalue(info.spellCategoryID) and info.spellCategoryID == COMBAT_POTION_SPELL_CATEGORY
		local spellName, icon = DescribeSpell(info.spellID)
		entry.name = entry.isPotion and L["CustomIndicatorCombatPotion"] or spellName
		entry.icon = icon
		if spellName ~= nil then
			entry.tooltipSpellID = info.spellID
		end
	else
		local overrideId = info.overrideSpellID
		local displayId = overrideId
		if displayId == nil then
			displayId = info.spellID
		end
		entry.name, entry.icon = DescribeSpell(displayId)
		if entry.name ~= nil then
			entry.tooltipSpellID = displayId
		end
		if TRB.Functions.Number:IsPlainNumber(info.spellID) and not issecretvalue(overrideId) then
			entry.spellID = info.spellID
		end
	end

	if known then
		entry.group = displayed and CDM.LayoutGroup.DISPLAYED or CDM.LayoutGroup.NOT_DISPLAYED
		if not displayed then
			entry.state = CDM.EntryState.NOT_DISPLAYED
		end
	else
		entry.group = displayed and CDM.LayoutGroup.INACTIVE or CDM.LayoutGroup.INACTIVE_NOT_DISPLAYED
		if trinketNumber ~= nil then
			entry.state = CDM.EntryState.NO_TRINKET_BUFF
		elseif info.spellCategoryID == nil then
			entry.state = CDM.EntryState.NOT_LEARNED
		else
			entry.state = CDM.EntryState.UNAVAILABLE
		end
	end

	return entry
end

---Every passive entry in the user's layout, in layout order, or nil unless the layout is READY.
---@return TRB.CdmLayoutEntry[]?
function CDM:GetLayoutEntries()
	local displayData = GetDisplayData()
	if displayData == nil or self:GetLayoutStatus() ~= CDM.LayoutStatus.READY then
		return nil
	end
	local entries = {}
	for _, cooldownID in ipairs(displayData.orderedCooldownIDs) do
		local info = displayData.cooldownInfoByID[cooldownID]
		local entry = type(info) == "table" and DescribeEntry(cooldownID, info) or nil
		if entry ~= nil then
			entries[#entries + 1] = entry
		end
	end
	return entries
end

---One ability in the user's layout.
---@class TRB.CdmAbilityEntry
---@field cooldownID integer
---@field spellID integer # The entry's own spell, which its cooldown is read by
---@field name string
---@field icon any
---@field known boolean
---@field displayed boolean # In Essential Cooldowns or Utility Cooldowns
---@field hasCharges boolean

---Every ability in the user's layout, in layout order, or nil unless the layout is READY.
---@return TRB.CdmAbilityEntry[]?
function CDM:GetAbilityEntries()
	if self:GetLayoutStatus() ~= CDM.LayoutStatus.READY then
		return nil
	end
	local displayData = GetDisplayData()
	local categories = Enum.CooldownViewerCategory --[[@as table<string, integer?>]]
	if displayData == nil or categories == nil then
		return nil
	end
	local displayedByCategory = {}
	if categories.Essential ~= nil then
		displayedByCategory[categories.Essential] = true
	end
	if Enum.CooldownViewerCategory.Utility ~= nil then
		displayedByCategory[Enum.CooldownViewerCategory.Utility] = true
	end
	if categories.HiddenActive ~= nil then
		displayedByCategory[categories.HiddenActive] = false
	end
	local entries = {}
	for _, cooldownID in ipairs(displayData.orderedCooldownIDs) do
		local info = displayData.cooldownInfoByID[cooldownID]
		local category = type(info) == "table" and info.category or nil
		if category ~= nil and not issecretvalue(category) and displayedByCategory[category] ~= nil and not issecretvalue(info.isKnown)
			and TRB.Functions.Number:IsPlainNumber(info.spellID) then
			local overrideId = info.overrideSpellID
			local name, icon = DescribeSpell(overrideId ~= nil and overrideId or info.spellID)
			if name == nil then
				name, icon = DescribeSpell(info.spellID)
			end
			if name ~= nil then
				entries[#entries + 1] = {
					cooldownID = cooldownID,
					spellID = info.spellID,
					name = name,
					icon = icon,
					known = info.isKnown == true,
					displayed = displayedByCategory[category],
					hasCharges = not issecretvalue(info.charges) and info.charges == true,
				}
			end
		end
	end
	return entries
end

---Whether a passive entry can be followed: it is displayed, or it is the aura of an ability the user displays in a
---cooldown viewer, whose item follows that aura.
---@param entry TRB.CdmLayoutEntry
---@return boolean
function CDM:IsEntryTracked(entry)
	if entry.state == CDM.EntryState.TRACKED then
		return true
	end
	if entry.state ~= CDM.EntryState.NOT_DISPLAYED or entry.spellID == nil then
		return false
	end
	for _, ability in ipairs(self:GetAbilityEntries() or {}) do
		if ability.spellID == entry.spellID and ability.displayed and ability.known then
			return true
		end
	end
	return false
end

---Whether the user's layout puts an entry in Tracked Bars, whether or not that viewer is shown right now.
---@param cooldownID integer
---@return boolean
function CDM:IsInTrackedBars(cooldownID)
	local displayData = GetDisplayData()
	local trackedBar = Enum.CooldownViewerCategory ~= nil and Enum.CooldownViewerCategory.TrackedBar or nil
	if displayData == nil or trackedBar == nil or not TRB.Functions.Number:IsPlainNumber(cooldownID) then
		return false
	end
	local info = displayData.cooldownInfoByID[cooldownID]
	local category = type(info) == "table" and info.category or nil
	return category ~= nil and not issecretvalue(category) and category == trackedBar
end

---The spell IDs an entry's aura can land under, the aura's own first: its linked spells, then its override and its
---spell, which are often the ability applying it (Coagulating Blood rides on Death Strike).
---@param cooldownID integer
---@param spellId integer? # The entry's spell, used when its metadata can't be read
---@return integer[]
function CDM:GetAuraSpellIds(cooldownID, spellId)
	local ids = {}
	local function Add(id)
		if TRB.Functions.Number:IsPlainNumber(id) and id > 0 and not tContains(ids, id) then
			ids[#ids + 1] = id
		end
	end
	local getInfo = C_CooldownViewer ~= nil and C_CooldownViewer.GetCooldownViewerCooldownInfo or nil
	if getInfo ~= nil and TRB.Functions.Number:IsPlainNumber(cooldownID) then
		local ok, info = pcall(getInfo, cooldownID)
		if ok and type(info) == "table" then
			local linked = info.linkedSpellIDs
			if type(linked) == "table" and not issecrettable(linked) then
				for _, linkedSpellId in ipairs(linked) do
					Add(linkedSpellId)
				end
			end
			Add(info.overrideSpellID)
			Add(info.spellID)
		end
	end
	Add(spellId)
	return ids
end

---One passive entry by cooldownID; nil when it isn't in the layout. Callers check GetLayoutStatus first,
---since a layout that isn't READY makes every entry look missing.
---@param cooldownID integer
---@return TRB.CdmLayoutEntry?
function CDM:GetLayoutEntry(cooldownID)
	local displayData = GetDisplayData()
	if displayData == nil or not TRB.Functions.Number:IsPlainNumber(cooldownID) then
		return nil
	end
	local info = displayData.cooldownInfoByID[cooldownID]
	return type(info) == "table" and DescribeEntry(cooldownID, info) or nil
end

---The one passive entry for a spell, so an indicator can follow an entry Blizzard renumbered. Nil when no
---entry or more than one matches.
---@param spellId integer
---@return TRB.CdmLayoutEntry?
function CDM:FindLayoutEntryBySpellId(spellId)
	local entries = TRB.Functions.Number:IsPlainNumber(spellId) and self:GetLayoutEntries() or nil
	if entries == nil then
		return nil
	end
	local match = nil
	for _, entry in ipairs(entries) do
		if entry.spellID == spellId then
			if match ~= nil then
				return nil
			end
			match = entry
		end
	end
	return match
end

---Points a custom indicator condition at a layout entry. Only a pick clears the cached name or spell: a
---refresh that reads them secret keeps them, since re-linking depends on the spell.
---@param condition TRB.CustomIndicatorCondition
---@param entry TRB.CdmLayoutEntry
---@param picked boolean # The user chose this entry, rather than a refresh or re-link
function CDM:PointConditionAt(condition, entry, picked)
	condition.cooldownID = entry.cooldownID
	if picked or entry.spellID ~= nil then
		condition.spellID = entry.spellID
	end
	if picked or entry.name ~= nil then
		condition.name = entry.name
	end
end

---The entry a condition follows, re-linked by its cached spell when Blizzard renumbered it, or nil when
---it has left the layout. Callers check that GetLayoutStatus is READY first.
---@param condition TRB.CustomIndicatorCondition
---@return TRB.CdmLayoutEntry?
function CDM:ResolveCondition(condition)
	local entry = condition.cooldownID ~= nil and self:GetLayoutEntry(condition.cooldownID) or nil
	if entry == nil and condition.spellID ~= nil then
		entry = self:FindLayoutEntryBySpellId(condition.spellID)
	end
	if entry ~= nil then
		self:PointConditionAt(condition, entry, false)
	end
	return entry
end

---@param conditions TRB.CustomIndicatorCondition[]?
local function RelinkConditions(conditions)
	if conditions == nil then
		return
	end
	for _, condition in ipairs(conditions) do
		if condition.source == CDM.CONDITION_SOURCE then
			CDM:ResolveCondition(condition)
		end
	end
end

---Re-links the played spec's custom indicators and Buff Alerts, so a renumbered entry keeps working without
---its options tab being opened. Finds the spec live, since TRB's cached spec names lag a switch or skip a disabled spec.
function CDM:RelinkActiveConditions()
	local character = TRB.Data.character
	local specIndex = TRB.Flavor.GetSpecializationIndex()
	if character == nil or specIndex == nil or TRB.Data.settings == nil then
		return
	end
	local entry = TRB.Functions.Character:GetSpecRegistryEntryFromIds(character.classId, specIndex)
	if entry == nil then
		return
	end
	local classSettings = TRB.Data.settings[entry.className]
	local spec = classSettings ~= nil and classSettings[entry.specName] or nil
	if spec == nil or self:GetLayoutStatus() ~= CDM.LayoutStatus.READY then
		return
	end
	local indicatorColors = spec.colors ~= nil and spec.colors.shared ~= nil and spec.colors.shared.indicatorColors or nil
	if indicatorColors ~= nil then
		for _, indicator in pairs(indicatorColors) do
			RelinkConditions(type(indicator) == "table" and indicator.custom ~= nil and indicator.custom.conditions or nil)
		end
	end
	if spec.audio ~= nil then
		for _, cue in pairs(spec.audio) do
			RelinkConditions(type(cue) == "table" and cue.kind == "buff" and cue.configuration ~= nil and cue.configuration.conditions or nil)
		end
	end
end

local cdmFrame = CreateFrame("Frame")
local function InvalidateIndex()
	CDM:MarkIndexDirty()
	TRB.Data.lookupDirty = true
end

-- Only Blizzard's own layout data changing can renumber an entry; spec changes relink after SwitchSpec.
local relinkEvents = {
	COOLDOWN_VIEWER_DATA_LOADED = true,
	COOLDOWN_VIEWER_TABLE_HOTFIXED = true,
}
local relinkQueued = false

---Invalidates the index and re-links custom indicators a frame later, once Blizzard has rebuilt the layout.
local function InvalidateLayout()
	InvalidateIndex()
	if not relinkQueued then
		relinkQueued = true
		C_Timer.After(0, function()
			relinkQueued = false
			CDM:RelinkActiveConditions()
		end)
	end
end

cdmFrame:SetScript("OnEvent", function(_, event)
	if relinkEvents[event] then
		InvalidateLayout()
	else
		InvalidateIndex()
	end
end)

-- Fires whenever the player edits what the Cooldown Manager tracks: a spell added or removed, a
-- viewer reconfigured, a saved layout applied. Nothing in the ordinary event stream reports that,
-- which is why the index used to stay stale until a reload. Blizzard's own viewers rebuild off this
-- same callback and it dispatches synchronously, so the item frames are settled again well before
-- our next update tick reads them.
local dataChangedEvent = "CooldownViewerSettings.OnDataChanged"

---Starts watching for changes that invalidate the spellId index.
function CDM:Enable()
	if not TRB.Flavor.cooldownManager then
		return
	end
	cdmFrame:RegisterEvent("COOLDOWN_VIEWER_DATA_LOADED")
	cdmFrame:RegisterEvent("COOLDOWN_VIEWER_TABLE_HOTFIXED")
	cdmFrame:RegisterEvent("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED")
	cdmFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
	cdmFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

	-- Registering an event nobody has declared yet is supported, so this does not need to wait on
	-- the Cooldown Manager loading. Callbacks are dispatched through securecallfunction, so our
	-- taint cannot follow the return path back into Blizzard's layout code.
	if EventRegistry ~= nil then
		EventRegistry:RegisterCallback(dataChangedEvent, InvalidateLayout, cdmFrame)
	end

	self:MarkIndexDirty()
end

---Stops watching and drops the index.
function CDM:Disable()
	cdmFrame:UnregisterAllEvents()
	if EventRegistry ~= nil then
		EventRegistry:UnregisterCallback(dataChangedEvent, cdmFrame)
	end
	wipe(sources)
	wipe(cooldownSources)
	wipe(viewerShown)
	wipe(viewerLastShown)
	wipe(frameSpellIds)
	self:ResetCaches()
	indexDirty = true
end

local probeOrder = {
	CDM.Signal.ACTIVE,
	CDM.Signal.REMAINING,
	CDM.Signal.DURATION,
	CDM.Signal.COOLDOWN_START,
	CDM.Signal.COOLDOWN_DURATION,
	CDM.Signal.REMAINING_TEXT,
	CDM.Signal.STACKS,
	CDM.Signal.CHARGES,
	CDM.Signal.ICON,
	CDM.Signal.APPLICATIONS,
	CDM.Signal.POINT_1,
	CDM.Signal.POINT_2,
	CDM.Signal.POINT_3,
}

---Describes one spell ID read off an item frame, without ever observing a secret.
---@param ok boolean
---@param spellId any
---@return string
local function DescribeFrameSpellId(ok, spellId)
	if not ok then
		return "error"
	end
	if spellId == nil then
		return "nil"
	end
	if issecretvalue(spellId) then
		return "SECRET"
	end
	if not TRB.Functions.Number:IsPlainNumber(spellId) then
		return "nonPlain"
	end
	return tostring(spellId)
end

---Reports the item frames the index would NOT record. Such a frame is absent from `sources`, so the
---probe list below cannot show it -- which is what makes "it's in my layout but nothing reads it"
---unanswerable from the probes alone.
---@return table[] skipped
---@return table<string, table> counts # Per viewer: frames walked vs frames recorded
local function CollectSkippedFrames()
	local skipped = {}
	local counts = {}

	for index, definition in ipairs(viewerDefinitions) do
		local viewer = _G[definition.globalName]
		-- Unusable viewers are walked too, unlike in RebuildIndex: "0 frames" would read as empty
		-- when it means "never looked", and what a hidden viewer holds is the whole question.
		local usable = viewerShown[index] == true
		local walked, recorded = 0, 0

		if viewer ~= nil and viewer.GetItemFrames ~= nil then
			local ok, itemFrames = pcall(viewer.GetItemFrames, viewer)
			if ok and type(itemFrames) == "table" then
				for _, frame in ipairs(itemFrames) do
					if frame ~= nil and frame.GetSpellID ~= nil then
						walked = walked + 1

						local okLive, liveSpellId = pcall(frame.GetSpellID, frame)
						local okBase, baseSpellId = pcall(frame.GetBaseSpellID, frame)
						-- A secret read is no longer a skip; having no remembered identity at all is.
						local hasIdentity = frameSpellIds[frame] ~= nil

						local reason
						if not usable then
							reason = "viewerNotUsable"
						elseif IsQuarantined(frame) then
							reason = "quarantined"
						elseif not hasIdentity then
							reason = "noPlainSpellId"
						end

						if reason ~= nil then
							-- Named off whichever ID is plain, falling back to the remembered identity
							-- since both reads are secret in combat.
							local nameId
							if okLive and TRB.Functions.Number:IsPlainNumber(liveSpellId) then
								nameId = liveSpellId
							elseif okBase and TRB.Functions.Number:IsPlainNumber(baseSpellId) then
								nameId = baseSpellId
							else
								local known = frameSpellIds[frame]
								nameId = known and known[1] or nil
							end
							local name = "?"
							if nameId ~= nil then
								local okName, spellName = pcall(C_Spell.GetSpellName, nameId)
								if okName and spellName ~= nil then
									name = spellName
								end
							end

							skipped[#skipped + 1] = {
								kind = definition.kind,
								reason = reason,
								name = name,
								liveSpellId = DescribeFrameSpellId(okLive, liveSpellId),
								baseSpellId = DescribeFrameSpellId(okBase, baseSpellId),
							}
						else
							recorded = recorded + 1
						end
					end
				end
			end
		end

		counts[definition.globalName] = { walked = walked, recorded = recorded }
	end

	return skipped, counts
end

---Diagnostic snapshot, for troubleshooting and for the options panel to explain why a spell has
---no CDM data. One probe **per source**, not per spell: a spell sitting in both halves of the
---Cooldown Manager answers differently in each, and seeing only one of them hides that. Plain
---values are captured, secret ones only recorded as present, since the point of the probe is
---whether a read succeeded at all.
---@return table
function CDM:GetDiagnostics()
	EnsureIndex()

	local viewerStates = {}
	for index, definition in ipairs(viewerDefinitions) do
		local viewer = _G[definition.globalName]
		viewerStates[definition.globalName] = {
			exists = viewer ~= nil,
			shown = viewer ~= nil and viewer:IsShown() or false,
			-- Diverges from `shown` only inside the grace period, which is the one state where a
			-- hidden viewer still supplies data and the probe below would otherwise look impossible.
			usable = viewerShown[index] == true,
		}
	end

	-- Before the probes, which can quarantine a frame themselves and would show up as our own damage.
	local skipped, frameCounts = CollectSkippedFrames()

	local probes = {}
	local trackedCount = 0
	for spellId, entries in pairs(sources) do
		trackedCount = trackedCount + 1

		local okName, spellName = pcall(C_Spell.GetSpellName, spellId)
		for _, entry in ipairs(entries) do
			-- Pinning to the entry's own kind is what makes each source individually legible; it is
			-- also exactly the selector a caller would pass to read from that source.
			local signals = {}
			for _, signal in ipairs(probeOrder) do
				local ok, value, isSecret = self:Read(spellId, signal, entry.kind)
				signals[signal] = {
					ok = ok,
					secret = isSecret,
					-- Only a non-secret value is safe to carry out of here; a secret cannot be
					-- compared, concatenated or tostring'd by whatever renders this.
					value = (ok and not isSecret) and value or nil,
				}
			end

			probes[#probes + 1] = {
				spellId = spellId,
				name = (okName and spellName) or "?",
				kind = entry.kind,
				signals = signals,
			}
		end
	end

	table.sort(probes, function(a, b)
		if a.spellId ~= b.spellId then
			return a.spellId < b.spellId
		end
		return a.kind < b.kind
	end)

	return {
		available = self:IsAvailable(),
		trackedCount = trackedCount,
		sourceCount = #probes,
		indexBuiltAt = indexBuiltAt,
		viewers = viewerStates,
		probes = probes,
		skipped = skipped,
		frameCounts = frameCounts,
	}
end

---Cooldown Manager category enum per viewer kind, for reading the *configured* layout rather than
---the frames built from it.
local categoryByKind = {
	[CDM.SourceKind.ESSENTIAL] = Enum.CooldownViewerCategory and Enum.CooldownViewerCategory.Essential,
	[CDM.SourceKind.UTILITY] = Enum.CooldownViewerCategory and Enum.CooldownViewerCategory.Utility,
	[CDM.SourceKind.BUFF_ICON] = Enum.CooldownViewerCategory and Enum.CooldownViewerCategory.TrackedBuff,
	[CDM.SourceKind.BUFF_BAR] = Enum.CooldownViewerCategory and Enum.CooldownViewerCategory.TrackedBar,
}

---Equality against a plain spell ID, safe on a value that may be secret -- comparing a secret raises
---rather than returning false, so the plainness check has to come first.
---@param candidate any
---@param spellId integer
---@return boolean
local function SpellIdMatches(candidate, spellId)
	return TRB.Functions.Number:IsPlainNumber(candidate) and candidate == spellId
end

---True when a cooldown entry names this spell by any of the IDs it can answer to.
---@param info table
---@param spellId integer
---@return boolean
local function CooldownInfoNamesSpell(info, spellId)
	if SpellIdMatches(info.spellID, spellId) or SpellIdMatches(info.overrideSpellID, spellId) then
		return true
	end
	if type(info.linkedSpellIDs) == "table" then
		for _, linked in ipairs(info.linkedSpellIDs) do
			if SpellIdMatches(linked, spellId) then
				return true
			end
		end
	end
	return false
end

---Everything the Cooldown Manager knows about one spell across all three layers: configured entry,
---item frame, and our index. Reached from `/trb cdm <spellId>`.
---@param spellId integer
function CDM:PrintSpellReport(spellId)
	local prefix = "|cFFFF8800TRB CDM:|r "

	if not TRB.Functions.Number:IsPlainNumber(spellId) then
		print(prefix .. "Usage: /trb cdm <spellId>")
		return
	end

	if self:IsBlocked() then
		print(prefix .. "The client is blocking the Cooldown Manager's frames right now. Run this out of combat.")
		return
	end

	EnsureIndex()

	local okName, spellName = pcall(C_Spell.GetSpellName, spellId)
	print(prefix .. string.format("Report for %d %s", spellId, (okName and spellName) or "?"))

	-- Layer 1: our index.
	local entries = sources[spellId]
	if entries == nil then
		print(prefix .. "  index: NOT INDEXED")
	else
		for _, entry in ipairs(entries) do
			print(prefix .. string.format("  index: indexed from [%s]%s", entry.kind,
				IsQuarantined(entry.frame) and " (QUARANTINED)" or ""))
		end
	end

	-- Layer 2: item frames that exist right now, including in viewers we are not indexing.
	local foundFrame = false
	for index, definition in ipairs(viewerDefinitions) do
		local viewer = _G[definition.globalName]
		if viewer ~= nil and viewer.GetItemFrames ~= nil then
			local ok, itemFrames = pcall(viewer.GetItemFrames, viewer)
			if ok and type(itemFrames) == "table" then
				for _, frame in ipairs(itemFrames) do
					if frame ~= nil and frame.GetSpellID ~= nil then
						local okLive, liveSpellId = pcall(frame.GetSpellID, frame)
						local okBase, baseSpellId = pcall(frame.GetBaseSpellID, frame)
						-- SpellIdMatches screens for plainness; both go secret in combat.
						if (okLive and SpellIdMatches(liveSpellId, spellId))
							or (okBase and SpellIdMatches(baseSpellId, spellId)) then
							foundFrame = true
							print(prefix .. string.format("  frame: exists in %s (viewerUsable=%s)",
								definition.globalName, tostring(viewerShown[index] == true)))
						end
					end
				end
			end
		end
	end
	if not foundFrame then
		print(prefix .. "  frame: NO ITEM FRAME in any viewer")
	end

	-- Layer 3: the configured layout. A spell present here but absent above is one Blizzard declined
	-- to build a frame for, and these fields are the reasons it would.
	if C_CooldownViewer == nil or C_CooldownViewer.GetCooldownViewerCategorySet == nil then
		print(prefix .. "  config: C_CooldownViewer unavailable")
		return
	end

	local foundConfig = false
	for _, definition in ipairs(viewerDefinitions) do
		local category = categoryByKind[definition.kind]
		if category ~= nil then
			local okSet, cooldownIDs = pcall(C_CooldownViewer.GetCooldownViewerCategorySet, category)
			if okSet and type(cooldownIDs) == "table" then
				for _, cooldownID in ipairs(cooldownIDs) do
					local okInfo, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cooldownID)
					if okInfo and type(info) == "table" and CooldownInfoNamesSpell(info, spellId) then
						foundConfig = true
						print(prefix .. string.format("  config: %s cooldownID=%s spellID=%s overrideSpellID=%s isKnown=%s isInvisible=%s flags=%s hasAura=%s",
							definition.kind, tostring(cooldownID), tostring(info.spellID),
							tostring(info.overrideSpellID), tostring(info.isKnown),
							tostring(info.isInvisible), tostring(info.flags), tostring(info.hasAura)))
					end
				end
			end
		end
	end
	if not foundConfig then
		print(prefix .. "  config: not present in any category set")
	end
end

---Prints GetDiagnostics to chat. Reached from `/trb cdm`.
function CDM:PrintDiagnostics()
	local prefix = "|cFFFF8800TRB CDM:|r "
	if self:IsBlocked() then
		print(prefix .. "The client is blocking the Cooldown Manager's frames right now. Run this out of combat.")
		return
	end

	local diagnostics = self:GetDiagnostics()

	print(prefix .. string.format("available=%s tracked=%d sources=%d", tostring(diagnostics.available),
		diagnostics.trackedCount, diagnostics.sourceCount))

	for _, definition in ipairs(viewerDefinitions) do
		local state = diagnostics.viewers[definition.globalName]
		local counts = diagnostics.frameCounts and diagnostics.frameCounts[definition.globalName]
		print(prefix .. string.format("  %s exists=%s shown=%s usable=%s frames=%d indexed=%d", definition.globalName,
			tostring(state.exists), tostring(state.shown), tostring(state.usable),
			counts and counts.walked or 0, counts and counts.recorded or 0))
	end

	-- Ahead of the probes: a frame listed here is missing from every line below.
	if diagnostics.skipped ~= nil and #diagnostics.skipped > 0 then
		print(prefix .. string.format("%d frame(s) skipped during indexing:", #diagnostics.skipped))
		for _, entry in ipairs(diagnostics.skipped) do
			print(prefix .. string.format("  [%s] SKIPPED %s %s reason=%s baseSpellId=%s",
				entry.kind, entry.liveSpellId, entry.name, entry.reason, entry.baseSpellId))
		end
	end

	if not diagnostics.available then
		print(prefix .. "Cooldown Manager is unavailable; nothing else to report.")
		return
	end

	if diagnostics.trackedCount == 0 then
		print(prefix .. "No tracked spells. Every viewer is hidden, or none has spells assigned.")
		return
	end

	for _, probe in ipairs(diagnostics.probes) do
		-- Signals that read as unavailable are omitted rather than printed as "-": most spells carry
		-- only a handful of the set, and the blanks bury the ones that actually resolved.
		local parts = {}
		for _, signal in ipairs(probeOrder) do
			local result = probe.signals[signal]
			if result.ok then
				local state
				if result.secret then
					state = "SECRET"
				else
					state = string.format("%s", tostring(result.value))
				end
				parts[#parts + 1] = string.format("%s=%s", signal, state)
			end
		end
		print(prefix .. string.format("  [%s] %d %s : %s", probe.kind, probe.spellId, probe.name,
			table.concat(parts, " ")))
	end
end
