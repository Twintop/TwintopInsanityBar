local _, TRB = ...
TRB.Classes = TRB.Classes or {}


---@class TRB.Classes.SnapshotData
---@field public targetData TRB.Classes.TargetData
---@field public auraInstanceIds table<integer, TRB.Classes.SnapshotBuff>
---@field public snapshots table<integer, TRB.Classes.Snapshot>
---@field public casting TRB.Classes.SnapshotCasting
---@field public audio table
---@field public attributes table
---@field public formatted TRB.Classes.SnapshotFormatted # Display strings, each kept until its value changes
TRB.Classes.SnapshotData = {}
TRB.Classes.SnapshotData.__index = TRB.Classes.SnapshotData

---An additional power's values and display strings, written by Character:UpdateAdditionalPowerValues.
---@class TRB.Classes.AdditionalPowerValues
---@field public current number
---@field public max number
---@field public percent number # Raw fraction for bar text conditionals
---@field public currentFormatted string
---@field public maxFormatted string
---@field public percentFormatted string # Scaled to 100 at `precision` decimals
---@field public precision integer
---@field public dirty boolean # A power event changed the value since the last read

---@class TRB.Classes.SnapshotFormatted
---@field public additionalPower table<string, TRB.Classes.AdditionalPowerValues> # Keyed by power token, e.g. "MANA"
---@field public resource string? # This and the next three are built on their first read after a power event; see resourceBuilders
---@field public resourceAbbrev string?
---@field public resourcePercent string? # Scaled to 100 at the mana precision
---@field public resource2 string?
---@field public resourceValue any # The resource as the last power event read it, which may be secret
---@field public resourceType integer? # The power type it was read from
---@field public hasResource boolean? # Whether one was read
---@field public resource2Value any # The secondary resource as the last power event read it, which may be secret
---@field public hasResource2 boolean?
---@field [string] string|number|boolean

-- Inside the 20Hz tick this reuses the player's curve results until the next power event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent
-- The percent's "%.Nf" string, rebuilt only when the precision changes.
local percentFormat, percentPrecision = nil, nil

-- How each resource string is built from what Character:UpdateResourceValues stored.
---@type table<string, fun(formatted: TRB.Classes.SnapshotFormatted): string?>
local resourceBuilders = {
	resource = function(formatted)
		if formatted.hasResource then
			return string.format("%s", formatted.resourceValue)
		end
	end,
	resourceAbbrev = function(formatted)
		if formatted.hasResource then
			return TRB.Functions.String:ConvertToAbbreviatedNumber(formatted.resourceValue)
		end
	end,
	-- Rage and Energy percents use the mana precision too.
	resourcePercent = function(formatted)
		if not formatted.hasResource then
			return
		end
		local precision = 1
		local entry = TRB.Data.specCache ~= nil and TRB.Data.specCache[TRB.Data.character.compositeKey] or nil
		if entry ~= nil and entry.settings ~= nil and entry.settings.precision ~= nil then
			precision = entry.settings.precision.mana or 1
		end
		if precision ~= percentPrecision then
			percentFormat, percentPrecision = "%." .. precision .. "f", precision
		end
		return string.format(percentFormat, UnitPowerPercent("player", formatted.resourceType, true, CurveConstants.ScaleTo100))
	end,
	resource2 = function(formatted)
		if formatted.hasResource2 then
			return string.format("%s", formatted.resource2Value)
		end
	end,
}

-- A power event clears the resource strings, so each is built once, by the first reader that wants it.
local formattedMeta = {
	__index = function(formatted, key)
		local build = resourceBuilders[key]
		if build == nil then
			return nil
		end
		local text = build(formatted)
		formatted[key] = text
		return text
	end
}

---Creates a new SnapshotData object
---@param attributes table? # Custom attributes to be tracked
---@return TRB.Classes.SnapshotData
function TRB.Classes.SnapshotData:New(attributes)
	local self = {}
	setmetatable(self, TRB.Classes.SnapshotData)
	---@type TRB.Classes.TargetData
	self.targetData = TRB.Classes.TargetData:New()
	---@type table<integer, TRB.Classes.Snapshot>
	self.snapshots = {}
	self.auraInstanceIds = {}
	self.casting = TRB.Classes.SnapshotCasting:New()
	self.audio = {}
	self.attributes = attributes or {}
	self.attributes.resource = self.attributes.resource or 0
	self.formatted = setmetatable({ additionalPower = {} }, formattedMeta)

	return self
end

---Refreshes all buffs. Usually required upon login or from a specialization/talent change.
function TRB.Classes.SnapshotData:RefreshAllBuffs()
	for _, v in pairs(self.snapshots) do
		v.buff:Refresh()
	end
end

---Recalculates all hasted cooldowns when the GCD duration changes
---@param oldGcd number # The previous cached GCD value
---@param newGcd number # The new cached GCD value
---@param changeTimestamp number # GetTime() when the haste change was detected
function TRB.Classes.SnapshotData:RecalculateHastedCooldowns(oldGcd, newGcd, changeTimestamp)
	for _, v in pairs(self.snapshots) do
		v.cooldown:RecalculateForGcdChange(oldGcd, newGcd, changeTimestamp)
	end
end

---Rescales every hasted, hand-counted recharge to the length its tooltip states now, after a stat change.
function TRB.Classes.SnapshotData:RescaleManualRechargesToTooltip()
	for _, v in pairs(self.snapshots) do
		if v.cooldown.manualTooltipLength ~= nil then
			v.cooldown:RescaleManualRechargeToTooltip()
		end
	end
end

---Reads the GCD length from the flavor's dummy GCD spell (haste is secret) and updates the cached duration, formatted strings, and pending haste recalc
---@param statChangeTime number? # GetTime() of a stat change; when set, an unreadable or unchanged reading queues pendingGcdRecalc instead of writing
---@return boolean # True when the cached GCD duration was written
function TRB.Classes.SnapshotData:UpdateGCD(statChangeTime)
	local oldGcd = self.attributes.gcdDuration or 1.5

	-- GetTotalDuration() returns the full GCD length in seconds while a GCD is active (0 otherwise)
	local newGcd
	local durationObj = C_Spell.GetSpellCooldownDuration(TRB.Flavor.gcdSpellId)
	if durationObj then
		local totalDuration = durationObj:GetTotalDuration()
		if not issecretvalue(totalDuration) and totalDuration > 0 then
			newGcd = totalDuration
		end
	end

	if statChangeTime ~= nil then
		-- Stat-change path: an unreadable or unchanged GCD may predate the stat change, so defer to the next cast event
		if newGcd == nil or newGcd == oldGcd then
			self.attributes.pendingGcdRecalc = { time = statChangeTime, oldGcd = oldGcd }
			return false
		end
		self.attributes.gcdDuration = newGcd
		self:RecalculateHastedCooldowns(oldGcd, newGcd, statChangeTime)
		self.attributes.pendingGcdRecalc = nil
	else
		-- Cast-event path: any valid reading is authoritative for the GCD that just started
		if newGcd == nil then
			return false
		end
		self.attributes.gcdDuration = newGcd

		-- Process deferred haste recalc if pending; leave it pending on an unchanged reading
		local pending = self.attributes.pendingGcdRecalc
		if pending and oldGcd ~= newGcd then
			self:RecalculateHastedCooldowns(pending.oldGcd, newGcd, pending.time)
			self.attributes.pendingGcdRecalc = nil
		end
	end

	-- Update formatted GCD display (clamped to 0.75 – 1.5)
	local displayGcd = newGcd
	if displayGcd > 1.5 then displayGcd = 1.5 elseif displayGcd < 0.75 then displayGcd = 0.75 end
	self.formatted.gcd = string.format("%.2f", displayGcd)
	self.formatted.gcdRaw = displayGcd

	TRB.Data.lookupDirty = true
	return true
end

---@class TRB.Classes.Snapshot
---@field public spell TRB.Classes.SpellBase?
---@field public buff TRB.Classes.SnapshotBuff
---@field public cooldown TRB.Classes.SnapshotCooldown
---@field public stacks integer
---@field public attributes table
TRB.Classes.Snapshot = {}
TRB.Classes.Snapshot.__index = TRB.Classes.Snapshot

---Creates a new Snapshot object
---@param spell TRB.Classes.SpellBase # Spell we are snapshotting
---@param attributes table? # Custom attributes to be tracked
---@param simpleBuff trbBuffSimpleMode? # Should the buff tracking always run in simple mode?
---@param onlyRefreshOnRequest boolean? # Should the buff refresh only occur when explictly requested?
---@return TRB.Classes.Snapshot
function TRB.Classes.Snapshot:New(spell, attributes, simpleBuff, onlyRefreshOnRequest)
	local self = {}
	setmetatable(self, TRB.Classes.Snapshot)
	self.spell = spell
	self.buff = TRB.Classes.SnapshotBuff:New(self, simpleBuff, onlyRefreshOnRequest)
	self.cooldown = TRB.Classes.SnapshotCooldown:New(self)
	self:Reset()
	self.attributes = attributes or {}
	return self
end

---Resets snapshot values to default
function TRB.Classes.Snapshot:Reset()
	---@type TRB.Classes.SnapshotBuff
	self.buff:Reset()
	---@type TRB.Classes.SnapshotCooldown
	self.cooldown:Reset()
end


---@class TRB.Classes.SnapshotBuff
---@field public auraInstanceId integer?
---@field public isActive boolean
---@field public endTime number?
---@field public duration number
---@field public remaining number
---@field public endTimeLeeway number
---@field public applications integer
---@field public customPropertyDefinitions TRB.Classes.BuffCustomProperty[]
---@field public customProperties table
---@field public alwaysSimple boolean?
---@field public currentlySimple boolean? # Is the buff currently running in simple mode?
---@field public sometimesSimple boolean? # Should the buff tracking run in simple mode sometimes? Example: Sustained Potency + Voidform + stun
---@field public hasTicks boolean
---@field public resourcePerTick number
---@field private tickRate number
---@field public ticks number
---@field public resource number
---@field public isCustom boolean
---@field public parent TRB.Classes.Snapshot
---@field private refreshRequested boolean
---@field private refreshEmbargo number?
---@field private onlyRefreshOnRequest boolean
---@field private lastRefreshGetTime number
---@field public previousRemaining number
---@field public attributes table
---@field public pauseMaxDuration number? # Maximum allowed pause duration, nil if not pausable
---@field public pauseElapsedTime number # Cumulative time spent paused
---@field public pauseStartTime number? # When the current pause began, nil if not paused
---@field public isPaused boolean # Whether the buff is currently paused
---@field public useProcCharges boolean # When true, charges are counted in Lua from spell events instead of the aura
---@field public procSpendWindow number # How long a cast's spend arm stays claimable
---@field public procExpiryGrace number # How long a banked end outlives its due time waiting on the event
---@field public procSpendArmed number? # When a cast that had a charge to burn armed a spend
---@field public procGainArmed number? # When a cast that always grants a charge armed a gain
---@field public procExpectedEnd number? # Banked endTime of the last gain, used to recognize a timeout
---@field public procOverlayActive boolean # Whether the proc's activation overlay is currently showing
---@field public procSettleDelay number # How long after an event the overlay is trusted to correct the count
---@field public procSettleAt number? # When the overlay next gets to correct the count, nil once checked
---@field public useIndependentStacks boolean # When true, every application expires on its own timer instead of sharing endTime
---@field public independentStacks number[] # End times of the live applications, sorted ascending
---@field public independentStackDurations number[] # Original durations of the live applications, parallel to `independentStacks`
---@field public maxIndependentStacks integer? # Cap on live applications, nil when uncapped
---@field public nextStackEndTime number? # End time of the application expiring soonest
---@field public nextStackRemaining number # Seconds until the application expiring soonest is gone
---@field public atRest boolean? # Whether the buff was found down and reset, and nothing a reset clears, except attributes, was written to it since
TRB.Classes.SnapshotBuff = {}
TRB.Classes.SnapshotBuff.__index = TRB.Classes.SnapshotBuff

---Creates a new Snapshot object
---@param parent TRB.Classes.Snapshot
---@param simpleBuff trbBuffSimpleMode? # Should the buff tracking always run in simple mode?
---@param onlyRefreshOnRequest boolean? # Should the buff refresh only occur when explictly requested?
---@return TRB.Classes.SnapshotBuff
function TRB.Classes.SnapshotBuff:New(parent, simpleBuff, onlyRefreshOnRequest)
	local self = {}
	setmetatable(self, TRB.Classes.SnapshotBuff)

	if simpleBuff == "always" then
		self.sometimesSimple = false
        self.alwaysSimple = true
		self.currentlySimple = true
	elseif simpleBuff == "sometimes" then
		self.sometimesSimple = true
		self.alwaysSimple = false
		self.currentlySimple = false
	else
        self.sometimesSimple = false
		self.alwaysSimple = false
		self.currentlySimple = false
	end

	if onlyRefreshOnRequest ~= nil then
		self.onlyRefreshOnRequest = onlyRefreshOnRequest
	else
		self.onlyRefreshOnRequest = false
	end

	self.parent = parent

	if self.parent.spell.hasTicks then
		self.hasTicks = true
		self.resourcePerTick = self.parent.spell.resourcePerTick
		self.tickRate = self.parent.spell.tickRate
	end

	if self.parent.spell.customPropertyDefinitions ~= nil then
		self.customPropertyDefinitions = self.parent.spell.customPropertyDefinitions
	else
		self.customPropertyDefinitions = {}
	end
	
	self.customProperties = {}
	self.attributes = {}
	self:Reset()


	return self
end

---Sets the list of custom properties to be parsed out of a UnitAura() call when SnapshotBuff:Refresh() is called
---@param customProperties TRB.Classes.BuffCustomProperty[]
function TRB.Classes.SnapshotBuff:SetCustomProperties(customProperties)
	self.customPropertyDefinitions = customProperties
	self:Reset()
end

---Resets the object to default values
---@param includeAttributes boolean? # If true or nil, also resets custom attributes
---@param force boolean? # If true, reset even if currently paused
function TRB.Classes.SnapshotBuff:Reset(includeAttributes, force)
	-- Don't reset if we're actively paused with budget remaining (unless forced)
	-- This prevents the game's UNIT_AURA removal events from clearing a paused buff
	if not force and self.isPaused and self.pauseMaxDuration ~= nil then
		local currentPauseElapsed = GetTime() - (self.pauseStartTime or GetTime())
		if self.pauseElapsedTime + currentPauseElapsed < self.pauseMaxDuration then
			return
		end
	end

	if includeAttributes == nil then
		includeAttributes = true
	end
	if self.auraInstanceId ~= nil then
		TRB.Functions.Aura:RemoveBuffAuraInstanceId(self.auraInstanceId)
	end
	self.auraInstanceId = nil
	self.atRest = false
	self.isActive = false
	self.endTime = nil
	self.duration = 0
	self.remaining = 0
	self.endTimeLeeway = 0
	self.applications = 0
	self.ticks = 0
	self.resource = 0
	self.isCustom = false
	self.refreshRequested = false
	self.lastRefreshGetTime = 0
	self.previousRemaining = 0
	-- pauseMaxDuration is intentionally NOT cleared here; it's a talent-level configuration
	-- set/cleared exclusively by SetPauseMaxDuration(). Reset() only clears per-instance state.
	self.pauseElapsedTime = 0
	self.pauseStartTime = nil
	self.isPaused = false
	-- Applications clear, but the mode and isCustom must survive: this buff is manually tracked for life.
	if self.useIndependentStacks then
		self:ResetIndependentStacks()
		self.isCustom = true
	end

	if includeAttributes then
		wipe(self.attributes)
	end

	if self.customPropertyDefinitions ~= nil then
		for _, prop in ipairs(self.customPropertyDefinitions) do
			if prop.dataType == "number" then
				self.customProperties[prop.name] = 0
			elseif prop.dataType == "integer" then
				self.customProperties[prop.name] = 0
			end
		end
	end
end

---Resets a buff that was found down, which it then is left as until something writes to it.
---@param buff TRB.Classes.SnapshotBuff
local function PutToRest(buff)
	buff:Reset()
	-- A class may write to a custom property itself, so a buff with any is reset every time.
	buff.atRest = #buff.customPropertyDefinitions == 0
end

---Configures tick-based resource generation data for a periodic buff
---@param hasTicks boolean # Does this spell have ticks?
---@param resourcePerTick number # Amount of a given resource generated per tick
---@param tickRate number # How frequently, in seconds, a tick occurs.
function TRB.Classes.SnapshotBuff:SetTickData(hasTicks, resourcePerTick, tickRate)
	self.hasTicks = hasTicks
	self.resourcePerTick = resourcePerTick
	self.tickRate = tickRate
end

---Sets the maximum pause duration for this buff. Resets pauseElapsedTime when called, but a pause under way goes on.
---@param maxDuration number? # Maximum pause duration in seconds. Set to nil to disable pause functionality.
function TRB.Classes.SnapshotBuff:SetPauseMaxDuration(maxDuration)
	if self.isPaused then
		if maxDuration ~= nil then
			self.pauseMaxDuration = maxDuration
			return
		end
		self:ExitPauseMode()
	end
	self.pauseMaxDuration = maxDuration
	self.pauseElapsedTime = 0
	self.pauseStartTime = nil
	self.isPaused = false
end

---Enters pause mode, freezing the remaining time at the current value.
---Does nothing if already paused, pauseMaxDuration is nil, or the buff is not active.
function TRB.Classes.SnapshotBuff:EnterPauseMode()
	-- Don't enter pause mode if already paused, not pausable, or buff is inactive
	if self.isPaused or self.pauseMaxDuration == nil or not self.isActive then
		return
	end

	-- Check if we've already exhausted the pause budget
	if self.pauseElapsedTime >= self.pauseMaxDuration then
		return
	end

	-- Snapshot the current remaining time before entering pause mode
	self:GetRemainingTime()
	self.previousRemaining = self.remaining

	-- Enter pause mode
	self.atRest = false
	self.pauseStartTime = GetTime()
	self.isPaused = true
	self.currentlySimple = true
end

---Exits pause mode, resuming normal time tracking.
---Does nothing if not currently paused.
function TRB.Classes.SnapshotBuff:ExitPauseMode()
	if not self.isPaused then
		return
	end

	-- Calculate elapsed pause time
	local currentTime = GetTime()
	local pauseElapsed = currentTime - (self.pauseStartTime or currentTime)

	-- A pause that outlasted what was left of the limit held the buff for no longer than that.
	pauseElapsed = math.min(pauseElapsed, math.max(0, (self.pauseMaxDuration or 0) - self.pauseElapsedTime))
	self.pauseElapsedTime = self.pauseElapsedTime + pauseElapsed

	-- Extend the endTime by the pause duration to account for the frozen time
	if self.endTime ~= nil then
		self.endTime = self.endTime + pauseElapsed
	end

	-- Exit pause mode
	self.pauseStartTime = nil
	self.isPaused = false
	self.currentlySimple = false

	-- Resume normal time tracking
	self:GetRemainingTime()
end

---Gets the remaining pause budget (time that can still be paused).
---@return number # Remaining pause time in seconds, or 0 if not pausable
function TRB.Classes.SnapshotBuff:GetPauseTimeRemaining()
	if self.pauseMaxDuration == nil then
		return 0
	end

	local currentPauseElapsed = 0
	if self.isPaused and self.pauseStartTime then
		currentPauseElapsed = GetTime() - self.pauseStartTime
	end

	return math.max(0, self.pauseMaxDuration - self.pauseElapsedTime - currentPauseElapsed)
end

---Computes the time remaining on the Snapshot and also refreshes data related to ticks if the spell supports it
---@param currentTime number? # Timestamp to use for calculations. If not specified, the current time from `GetTime()` will be used instead.
---@param useLeeway boolean? # If true, use the included leeway value for offsetting the remainingTime slightly.
---@param force boolean? # If true, forces a recalculation even if called multiple times in the same timestamp.
---@return number # Duration remaining on the Snapshot
function TRB.Classes.SnapshotBuff:GetRemainingTime(currentTime, useLeeway, force)
	currentTime = currentTime or GetTime()

	-- Down, and still as its reset left it.
	if self.atRest and next(self.attributes) == nil then
		self.lastRefreshGetTime = currentTime
		return 0
	end

	-- Handle pause mode with max duration tracking
	if self.isPaused and self.pauseMaxDuration ~= nil then
		local currentPauseElapsed = currentTime - (self.pauseStartTime or currentTime)
		local totalPauseTime = self.pauseElapsedTime + currentPauseElapsed

		-- Check if pause budget is exhausted
		if totalPauseTime >= self.pauseMaxDuration then
			-- Finalize the pause elapsed time at max and exit pause mode
			-- Extend endTime by what was left of the limit, since earlier pauses have already extended it.
			if self.endTime ~= nil then
				self.endTime = self.endTime + math.max(0, self.pauseMaxDuration - self.pauseElapsedTime)
			end
			self.pauseElapsedTime = self.pauseMaxDuration
			self.pauseStartTime = nil
			self.isPaused = false
			self.currentlySimple = false
			-- Continue to normal time calculation below
		else
			-- Still within pause budget, return frozen time
			-- Maintain isActive and remaining so other code sees consistent state
			self.isActive = true
			self.remaining = self.previousRemaining
			self.lastRefreshGetTime = currentTime
			return self.previousRemaining
		end
	elseif self.currentlySimple then
		self.lastRefreshGetTime = currentTime
		return self.previousRemaining
	end

    if not force and self.lastRefreshGetTime == currentTime then
        return self.remaining
	end

	if useLeeway == nil then
		useLeeway = false
	end

	local remainingTime = 0
	local endTime = self.endTime
	
	if useLeeway and self.endTimeLeeway ~= nil then
		endTime = self.endTimeLeeway
	end

	if endTime ~= nil and endTime > currentTime then
		remainingTime = endTime - currentTime
	end

	if remainingTime <= 0 then
		self.isActive = false
		remainingTime = 0
	else
		self.isActive = true
	end

	if not self.isActive then
		PutToRest(self)
	end

	self.remaining = remainingTime
	self.lastRefreshGetTime = currentTime
	return remainingTime
end

---Updates the number of ticks remaining on a buff
---@param currentTime number? # Timestamp to use for calculations. If not specified, the current time from `GetTime()` will be used instead.
function TRB.Classes.SnapshotBuff:UpdateTicks(currentTime)
	if self.hasTicks then
		currentTime = currentTime or GetTime()
		self:GetRemainingTime(currentTime)
		self.ticks = math.ceil(self.remaining / self.tickRate)
		self.resource = self.ticks * self.resourcePerTick
	end
end

---Initializes the buff information for the snapshot
---@param eventType trbAuraEventType? # Event type sourced from the combat log event. If not provided, will do a generic buff update
---@param simple? boolean # Just updates isActive. If not provided, defaults to `false`
---@param unit? UnitId # Unit we want to check to update. If not provided, defaults to `player`
function TRB.Classes.SnapshotBuff:Initialize(eventType, simple, unit)
	unit = unit or "player"
	if simple == nil then
		simple = false
	end
	if self.onlyRefreshOnRequest then
		self.atRest = false
		self.refreshRequested = true
	end
	self:Refresh(eventType, simple, unit)
end

---Initializes the buff with custom endTime and duration values
---@param duration number # How long the buff will last
---@param startTime number? # When did this buff begin. Defaults to GetTime()
---@param hasStacks boolean? # Should the buff be marked as having stacks
---@param stacks integer? # Number of stacks to set when initializing
function TRB.Classes.SnapshotBuff:InitializeCustom(duration, startTime, hasStacks, stacks)
	local startTime = startTime or GetTime()
	self.atRest = false
	self.duration = duration
	self.endTime = startTime + duration
	self.isCustom = true
	if hasStacks then
		self.applications = stacks or 1
	else
		self.applications = 0
	end
	self:GetRemainingTime(nil, nil, true)
end

---Copies a manually tracked buff's stacks and time from the player's aura while auras can be read; an aura with no stack
---count gives its charges, or keeps the tracked count. With endWhenMissing, a read that finds none of the auras ends the tracking.
---@param auraIds integer[] # checked last to first, so the highest rank wins
---@param endWhenMissing boolean?
---@return string # "copied", "ended", "missing", "restricted" (unreadable now), "untimed" (an aura with no timing), or "unsupported"
function TRB.Classes.SnapshotBuff:SyncCustomFromPlayerAura(auraIds, endWhenMissing)
	-- Independent stacks, proc charges, and a pause keep state an aura's count and time can't restore.
	if self.useIndependentStacks or self.useProcCharges or self.isPaused then
		return "unsupported"
	end
	if InCombatLockdown() or (C_Secrets ~= nil and C_Secrets.ShouldAurasBeSecret ~= nil and C_Secrets.ShouldAurasBeSecret() == true) then
		return "restricted"
	end
	for i = #auraIds, 1, -1 do
		local aura = C_UnitAuras.GetPlayerAuraBySpellID(auraIds[i])
		if aura ~= nil then
			if issecrettable(aura) or issecretvalue(aura.applications) or issecretvalue(aura.expirationTime) or issecretvalue(aura.duration) then
				return "restricted"
			end
			-- Copying no timing would end the tracking at once.
			if aura.duration <= 0 or aura.expirationTime <= GetTime() then
				return "untimed"
			end
			-- A charge buff may carry its count as charges; with neither, the tracked count stands in.
			local stacks = aura.applications
			if stacks == 0 then
				local charges = aura.charges
				if charges ~= nil and not issecretvalue(charges) and charges > 0 then
					stacks = charges
				else
					stacks = self.isActive and self.applications or 1
				end
			end
			self:InitializeCustom(aura.duration, aura.expirationTime - aura.duration, true, stacks)
			return "copied"
		end
	end
	if endWhenMissing and self.isActive then
		self:Reset(nil, true)
		return "ended"
	end
	return "missing"
end

---The out-of-combat aura sync of one manually tracked buff. Leaving combat trusts a missing aura. A loading screen's read
---can miss an aura that is up, so a miss keeps the count and retries once in a later frame, where a second miss ends it.
---@class TRB.Classes.AuraSync
---@field public sync fun(endWhenMissing: boolean): string?
---@field public pending boolean # whether a loading screen's sync has yet to finish
---@field public missTime number? # when this loading screen's first read missed
TRB.Classes.AuraSync = {}
TRB.Classes.AuraSync.__index = TRB.Classes.AuraSync
-- A retry later than this after the miss would judge a different moment's aura.
TRB.Classes.AuraSync.retryWindow = 5

-- The results a loading screen retries; any other ends its sync.
local auraSyncMisses = { missing = true, restricted = true, untimed = true }

---Creates the sync and listens for loading screens and leaving combat.
---@param sync fun(endWhenMissing: boolean): string? # runs SyncCustomFromPlayerAura and returns its result, or nil while the spell set isn't loaded
---@return TRB.Classes.AuraSync
function TRB.Classes.AuraSync:New(sync)
	local instance = setmetatable({}, TRB.Classes.AuraSync) --[[@as TRB.Classes.AuraSync]]
	instance.sync = sync
	instance.pending = true
	instance.missTime = nil
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:RegisterEvent("PLAYER_REGEN_ENABLED")
	frame:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_ENTERING_WORLD" then
			instance.pending = true
			instance.missTime = nil
			instance:TryLoadingScreen()
		else
			instance.sync(true)
		end
	end)
	return instance
end

---Runs a pending loading screen sync. Call it from CheckCharacter, which runs once the spell set loads and after a zone's spec switch.
function TRB.Classes.AuraSync:OnCheckCharacter()
	if self.pending then
		self:TryLoadingScreen()
	end
end

---Reads once now, keeping the count on a miss.
function TRB.Classes.AuraSync:SyncNow()
	self.sync(false)
end

function TRB.Classes.AuraSync:TryLoadingScreen()
	local currentTime = GetTime()
	local retry = self.missTime ~= nil
	if retry then
		if currentTime <= self.missTime then
			return
		end
		if currentTime - self.missTime > self.retryWindow then
			self.pending = false
			return
		end
	end
	local result = self.sync(retry)
	if result == nil then
		return
	end
	if retry or not auraSyncMisses[result] then
		self.pending = false
	else
		self.missTime = currentTime
	end
end

---Keeps a durationless buff in step with a shapeshift form, which reads in combat where the buff's aura may not.
---@class TRB.Classes.FormSync
---@field public getSnapshot fun(): TRB.Classes.Snapshot? # the buff's snapshot, or nil while the spell set isn't loaded
TRB.Classes.FormSync = {}
TRB.Classes.FormSync.__index = TRB.Classes.FormSync

---Creates the sync and listens for form changes. The snapshot's spell names its form as `formId`, and its buff is always simple.
---@param getSnapshot fun(): TRB.Classes.Snapshot?
---@return TRB.Classes.FormSync
function TRB.Classes.FormSync:New(getSnapshot)
	local instance = setmetatable({}, TRB.Classes.FormSync) --[[@as TRB.Classes.FormSync]]
	instance.getSnapshot = getSnapshot
	TRB.Functions.Forms:OnEvent(function()
		instance:Sync()
	end)
	return instance
end

---Copies the form into the buff, redrawing the bar on a change. Call it from CheckCharacter too, which runs once the spell set loads.
function TRB.Classes.FormSync:Sync()
	local snapshot = self.getSnapshot()
	if snapshot == nil then
		return
	end
	local buff = snapshot.buff
	if GetShapeshiftFormID() == snapshot.spell.attributes.formId then
		-- An aura read may have marked it first, and only a custom buff outlasts the reads combat hides.
		if buff.isActive and buff.isCustom then
			return
		end
		buff:InitializeCustomSimple()
	elseif buff.isActive then
		buff:Reset()
	else
		return
	end
	if TRB.Data.barConstructedForSpec ~= nil then
		TRB.Functions.Class:TriggerResourceBarUpdates()
	end
end

---Initializes the buff with custom endTime and duration values
---@param hasStacks boolean? # Should the buff be marked as having stacks
function TRB.Classes.SnapshotBuff:InitializeCustomSimple(hasStacks)
	self.atRest = false
	self.isCustom = true
	self.isActive = true
	if hasStacks then
		self.applications = 1
	else
		self.applications = 0
	end
end

---Adds time to a currently active buff or initializes it if not active
---@param duration number # How much time to add
---@param startTime number? # When did this buff begin. Defaults to GetTime()
function TRB.Classes.SnapshotBuff:AddTimeOrInitializeCustom(duration, startTime)
	local startTime = startTime or GetTime()
	self:GetRemainingTime()
	if not self.isActive then
		self:InitializeCustom(duration, startTime)
	elseif self.isPaused then
		-- During pause, extend the frozen remaining time and endTime by the added duration.
		-- Do NOT recalculate endTime from wall-clock time — that would destroy the original
		-- timeline and produce wrong remaining values when ExitPauseMode adds pauseElapsed.
		self.previousRemaining = self.previousRemaining + duration
		self.remaining = self.previousRemaining
		self.duration = self.duration + duration
		if self.endTime ~= nil then
			self.endTime = self.endTime + duration
		end
	else
		self.duration = self.remaining + duration
		self.endTime = startTime + self.duration
		self:GetRemainingTime(nil, nil, true)
	end
end

---Adds stacks to a currently active buff or initializes it if not active
---@param duration number # How long the buff will last
---@param startTime number? # When did this buff begin. Defaults to GetTime()
---@param refreshTime boolean? # Should the endTime be refreshed to now + duration
---@param stacks integer? # Number of stacks to add when initializing
function TRB.Classes.SnapshotBuff:AddStackOrInitializeCustom(duration, startTime, refreshTime, stacks)
	if refreshTime == nil then
		refreshTime = false
	end
	if not self.isActive then
		self:InitializeCustom(duration, startTime, true, stacks)
	else
		self:AddStack(refreshTime, stacks)
	end
end

---Adds a new stack (application) to the buff
---@param refreshTime boolean? # Should the endTime be refreshed to now + duration
---@param stacks integer? # Number of stacks to add
function TRB.Classes.SnapshotBuff:AddStack(refreshTime, stacks)
	if refreshTime == nil then
		refreshTime = false
	end
	if self.isActive then
		if self.parent.spell.maxStacks == nil or self.applications < self.parent.spell.maxStacks then
			self.applications = self.applications + (stacks or 1)
		end
		if refreshTime then
			self.endTime = GetTime() + self.duration
			self:GetRemainingTime()
		end
	end
end

---Removes a stack (application) from the buff
---@param resetAttributes boolean? # If true or nil, resets custom attributes when the buff is fully removed
function TRB.Classes.SnapshotBuff:RemoveStack(resetAttributes)
	if self.isActive then
		if self.applications == 1 then
			self:Reset(resetAttributes)
			return
		end
		self.applications = self.applications - 1
	end
end

---Enables Lua-side tracking for a buff whose applications each run their own timer, rather than
---sharing the single endTime AddStack maintains. Every application comes from its own cast.
---@param maxStacks integer? # Cap on live applications. Defaults to the spell's maxStacks, nil for uncapped.
function TRB.Classes.SnapshotBuff:InitializeIndependentStacks(maxStacks)
	self.useIndependentStacks = true
	self.maxIndependentStacks = maxStacks or self.parent.spell.maxStacks
	-- Permanently manual, so Refresh()/RefreshWithAuraData() can never overwrite it from the real aura.
	self.isCustom = true
	self:ResetIndependentStacks()
end

---Drops every tracked application without disabling tracking.
function TRB.Classes.SnapshotBuff:ResetIndependentStacks()
	if self.independentStacks == nil then
		self.independentStacks = {}
	else
		wipe(self.independentStacks)
	end
	if self.independentStackDurations == nil then
		self.independentStackDurations = {}
	else
		wipe(self.independentStackDurations)
	end
	self.nextStackEndTime = nil
	self.nextStackRemaining = 0
end

---Longest original duration among the live applications. Callers scaling a bar against the
---applications need this: the newest cast is not always the one that expires last.
---@return number # 0 when nothing is live
function TRB.Classes.SnapshotBuff:GetMaxIndependentStackDuration()
	local max = 0
	local durations = self.independentStackDurations
	if durations == nil then
		return max
	end

	for i = 1, #durations do
		if durations[i] > max then
			max = durations[i]
		end
	end
	return max
end

---Writes the tracked applications onto the standard buff fields so consumers need not know about this
---mode. endTime is the last application to expire, so GetRemainingTime cannot reset a buff still up.
---@param currentTime number? # Timestamp to use for calculations. If not specified, `GetTime()` will be used instead.
function TRB.Classes.SnapshotBuff:SyncIndependentStacks(currentTime)
	currentTime = currentTime or GetTime()
	local count = #self.independentStacks
	self.applications = count

	if count == 0 then
		self.isActive = false
		self.endTime = nil
		self.remaining = 0
		self.nextStackEndTime = nil
		self.nextStackRemaining = 0
		return
	end

	self.isCustom = true
	self.isActive = true
	self.endTime = self.independentStacks[count]
	self.remaining = math.max(self.endTime - currentTime, 0)
	self.nextStackEndTime = self.independentStacks[1]
	self.nextStackRemaining = math.max(self.nextStackEndTime - currentTime, 0)
	self.lastRefreshGetTime = currentTime
end

---Adds one application expiring on its own timer, leaving any already live untouched.
---@param duration number # How long this application lasts
---@param startTime number? # When this application began. Defaults to `GetTime()`
function TRB.Classes.SnapshotBuff:AddIndependentStack(duration, startTime)
	if not self.useIndependentStacks then
		return
	end

	local currentTime = GetTime()
	startTime = startTime or currentTime
	self:UpdateIndependentStacks(currentTime)

	local endTime = startTime + duration
	local index = #self.independentStacks + 1
	while index > 1 and self.independentStacks[index - 1] > endTime do
		self.independentStacks[index] = self.independentStacks[index - 1]
		self.independentStackDurations[index] = self.independentStackDurations[index - 1]
		index = index - 1
	end
	self.independentStacks[index] = endTime
	self.independentStackDurations[index] = duration

	if self.maxIndependentStacks ~= nil then
		while #self.independentStacks > self.maxIndependentStacks do
			table.remove(self.independentStacks, 1)
			table.remove(self.independentStackDurations, 1)
		end
	end

	self.atRest = false
	self.duration = duration
	self:SyncIndependentStacks(currentTime)
end

---Drops expired applications and refreshes the standard buff fields. Call once per update from the
---spec's `UpdateSnapshot_*`.
---@param currentTime number? # Timestamp to use for calculations. If not specified, `GetTime()` will be used instead.
---@return integer # Applications still live
function TRB.Classes.SnapshotBuff:UpdateIndependentStacks(currentTime)
	if not self.useIndependentStacks then
		return 0
	end

	currentTime = currentTime or GetTime()
	local stacks = self.independentStacks

	while stacks[1] ~= nil and stacks[1] <= currentTime do
		table.remove(stacks, 1)
		table.remove(self.independentStackDurations, 1)
	end

	self:SyncIndependentStacks(currentTime)
	return #stacks
end

---Adds one proc charge and banks its end for expiry detection
---@param buff TRB.Classes.SnapshotBuff
local function GainProcCharge(buff)
	buff:AddStackOrInitializeCustom(buff.parent.spell.duration, nil, true, 1)
	buff.procExpectedEnd = buff.endTime
end

---Burns one proc charge, or every charge when the overlay is already out
---@param buff TRB.Classes.SnapshotBuff
local function SpendProcCharge(buff)
	if buff.procOverlayActive then
		buff:RemoveStack()
	else
		buff:Reset()
	end
	if not buff.isActive then
		buff.procExpectedEnd = nil
	end
end

---Enables Lua-side charge tracking for a proc whose real stack count is secret. Every charge change
---fires one indistinguishable event, so a cast arms a spend and the activation overlay marks a full loss.
---@param spendWindow number? # How long a cast's spend or gain arm stays claimable. Defaults to 0.5.
---@param expiryGrace number? # How long a banked end outlives its due time waiting on the event. Defaults to 0.5.
---@param settleDelay number? # How long after an event the overlay is trusted to correct the count. Defaults to 0.3.
function TRB.Classes.SnapshotBuff:InitializeProcCharges(spendWindow, expiryGrace, settleDelay)
	self.useProcCharges = true
	self.procSpendWindow = spendWindow or 0.5
	self.procExpiryGrace = expiryGrace or 0.5
	self.procSettleDelay = settleDelay or 0.3
	self:ResetProcCharges()
end

---Clears proc charge tracking state without disabling tracking. Reset() deliberately leaves these
---alone: the banked end has to outlive the Reset() a natural timeout triggers.
function TRB.Classes.SnapshotBuff:ResetProcCharges()
	self.procSpendArmed = nil
	self.procGainArmed = nil
	self.procExpectedEnd = nil
	self.procOverlayActive = false
	self.procSettleAt = nil
end

---Arms a spend from a successful cast. Arming on the charge, not the cast, keeps a filler cast from
---claiming an unrelated proc.
---@param currentTime number? # Timestamp to arm at. If not specified, `GetTime()` will be used instead.
function TRB.Classes.SnapshotBuff:ArmProcSpend(currentTime)
	if not self.useProcCharges then
		return
	end
	currentTime = currentTime or GetTime()
	-- An undercount or a same-frame gain still leaves this cast a charge to burn.
	local gainPending = self.procGainArmed ~= nil and (currentTime - self.procGainArmed) <= self.procSpendWindow
	if not (self.isActive or self.procOverlayActive or gainPending) then
		return
	end
	self.procSpendArmed = currentTime
end

---Arms a gain from a successful cast that always grants a charge. The client folds a gain and a
---spend in the same frame into one event, which would otherwise read as the spend alone.
---@param currentTime number? # Timestamp to arm at. If not specified, `GetTime()` will be used instead.
function TRB.Classes.SnapshotBuff:ArmProcGain(currentTime)
	if not self.useProcCharges then
		return
	end
	self.procGainArmed = currentTime or GetTime()
end

---Records whether the proc's activation overlay is showing
---@param active boolean
function TRB.Classes.SnapshotBuff:SetProcOverlay(active)
	if not self.useProcCharges then
		return
	end
	self.procOverlayActive = active
	self.procSettleAt = GetTime() + self.procSettleDelay
end

---Classifies a single charge change event as a spend, an expiry or a gain, and applies it
---@param currentTime number? # Timestamp to use for calculations. If not specified, `GetTime()` will be used instead.
---@return trbProcChargeOutcome? # What the event resolved to, nil when proc charge tracking is disabled
function TRB.Classes.SnapshotBuff:HandleProcChargeEvent(currentTime)
	if not self.useProcCharges then
		return nil
	end
	currentTime = currentTime or GetTime()
	self.procSettleAt = currentTime + self.procSettleDelay

	local gainArmed = self.procGainArmed ~= nil and (currentTime - self.procGainArmed) <= self.procSpendWindow
	if self.procSpendArmed ~= nil and (currentTime - self.procSpendArmed) <= self.procSpendWindow then
		-- One cast burns one charge, so the arm retires here rather than claiming the next event too.
		self.procSpendArmed = nil
		if gainArmed then
			-- This one event is a same-frame gain and spend.
			self.procGainArmed = nil
			GainProcCharge(self)
		end
		SpendProcCharge(self)
		return "spend"
	elseif gainArmed then
		self.procGainArmed = nil
		GainProcCharge(self)
		return "gain"
	elseif (self.isActive and not self.procOverlayActive)
		or (self.procExpectedEnd ~= nil
			and (not self.isActive or currentTime >= self.procExpectedEnd)) then
		-- Overlay already out, so every charge dropped at once. Gating on the buff still reading as active
		-- keeps a proc landing on an empty buff a gain even if its show has not arrived yet.
		self:Reset()
		self.procExpectedEnd = nil
		return "expire"
	end

	GainProcCharge(self)
	return "gain"
end

---Advances a tracked proc for the current frame, retires a banked end whose event never came, and
---lets the overlay correct the count once the events have settled
---@param currentTime number? # Timestamp to use for calculations. If not specified, `GetTime()` will be used instead.
---@return trbProcChargeOutcome? # "expire" or "gain" when the overlay corrected the count, otherwise nil
function TRB.Classes.SnapshotBuff:RefreshProcCharges(currentTime)
	if not self.useProcCharges then
		return nil
	end
	currentTime = currentTime or GetTime()
	self:GetRemainingTime(currentTime)

	-- Down and past the window the expiry event would have landed in -- death, a dispel, or an event that
	-- never came. Drop the bank so it can't swallow the next real proc.
	if not self.isActive and self.procExpectedEnd ~= nil and currentTime > self.procExpectedEnd + self.procExpiryGrace then
		self.procExpectedEnd = nil
	end

	-- A random proc folded into a spend's event goes uncounted, but the overlay still says whether any charge is up.
	if self.procSettleAt ~= nil and currentTime >= self.procSettleAt then
		self.procSettleAt = nil
		if self.isActive and not self.procOverlayActive then
			self:Reset()
			self.procExpectedEnd = nil
			return "expire"
		elseif not self.isActive and self.procOverlayActive then
			GainProcCharge(self)
			return "gain"
		end
	end
	return nil
end


---Parse the aura.points[] into customProperty[] values.
---@param buff TRB.Classes.SnapshotBuff # The snapshot buff we are updating
---@param aura AuraData # Data about the buff
local function GetCustomProperties(buff, aura)
	if buff.customPropertyDefinitions ~= nil and not issecrettable(aura.points) then
		for _, prop in ipairs(buff.customPropertyDefinitions) do
			buff.customProperties[prop.name] = aura.points[prop.index]
			if buff.customProperties[prop.name] ~= nil then
				if issecretvalue(buff.customProperties[prop.name]) then
					-- Do nothing, store it as-is
				elseif prop.dataType == "number" then
					buff.customProperties[prop.name] = tonumber(buff.customProperties[prop.name] * prop.modifier)
				elseif prop.dataType == "integer" then
					buff.customProperties[prop.name] = math.floor(tonumber(buff.customProperties[prop.name] * prop.modifier))
				end
			else
				if prop.dataType == "number" then
					buff.customProperties[prop.name] = 0
				elseif prop.dataType == "integer" then
					buff.customProperties[prop.name] = 0
				end
			end
		end
	end
end

---Parse the buff
---@param buff TRB.Classes.SnapshotBuff # The snapshot buff we are updating
---@param aura AuraData # Data about the buff
---@return integer? # The SpellID of the buff, if found
---@return boolean # True when the payload was secret and no state was written
local function ParseBuffData(buff, aura)
	if aura ~= nil then
		-- Secret aura payload: leave existing event-driven state untouched
		if issecrettable(aura) or issecretvalue(aura.expirationTime) or issecretvalue(aura.duration) or issecretvalue(aura.applications) or issecretvalue(aura.auraInstanceID) then
			return nil, true
		end
        if (buff.sometimesSimple or buff.alwaysSimple) and (aura.expirationTime <= 0 or aura.duration <= 0) then
            -- Make sure we have the most up-to-date remaining time before we set the buff to simple mode
            buff:GetRemainingTime()
            buff.currentlySimple = true
        else
            buff.currentlySimple = false
        end
		buff.atRest = false
        buff.previousRemaining = buff.remaining

        buff.auraInstanceId = aura.auraInstanceID
		buff.applications = aura.applications
		buff.duration = aura.duration
		buff.endTime = aura.expirationTime

		GetCustomProperties(buff, aura)

		TRB.Functions.Aura:StoreBuffAuraInstanceId(buff)
		return aura.spellId, false
	else
		buff:Reset()
		return nil, false
	end
end

---Requests a refresh of the buff after the embargo has passed, if specified
---@param embargo number? # Timestamp to embargo the refresh until
function TRB.Classes.SnapshotBuff:RequestRefresh(embargo)
	self.atRest = false
	self.refreshRequested = true
	self.refreshEmbargo = embargo
end

---Refreshes the buff snapshot with already captured AuraData
---@param auraData AuraData
function TRB.Classes.SnapshotBuff:RefreshWithAuraData(auraData)
	if self.isCustom then
		return
	end

	local _, isSecret = ParseBuffData(self, auraData)

	-- Unreadable aura: keep whatever event-driven state we already had
	if isSecret then
		return
	end

	if self.currentlySimple then
		self.isActive = true
	else
		local currentTime = GetTime()
		if self.endTime ~= nil and self.endTime > currentTime then
			self.isActive = true
			self:GetRemainingTime()
		else
			self:Reset()
		end
	end
end

---Refreshes the buff information for the snapshot
---@param eventType trbAuraEventType? # Event type sourced from the combat log event. If not provided, will do a generic buff update
---@param simple boolean? # Just updates isActive. If not provided, defaults to `false`
---@param unit UnitId? # Unit we want to check to update. If not provided, defaults to `player`
function TRB.Classes.SnapshotBuff:Refresh(eventType, simple, unit)
	-- If this is a custom buff, don't do any of the following checks and instead just update the remaining time.
	if self.isCustom then
		self:GetRemainingTime()
		return
	end
	
	if self.onlyRefreshOnRequest then
		if self.refreshRequested == false or self.refreshEmbargo ~= nil and self.refreshEmbargo > GetTime() then
			if self.isActive then
				self:GetRemainingTime()
				return
			end
		else
			self.refreshRequested = false
			self.refreshEmbargo = nil
		end
	end

	unit = unit or "player"
	if simple == nil then
		simple = false
	end

	local id = self.parent.spell.buffId or self.parent.spell.spellId or self.parent.spell.id or nil
	if id ~= nil then
		if eventType == nil or eventType == "" then
			local aura
			if unit == "player" then
				aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
			else
				aura = TRB.Functions.Aura:FindBuffById(id, unit)
			end
			-- A missing aura clears the buff at once; only a paused one can outlive it.
			if aura == nil and not self.isPaused then
				if self.atRest and next(self.attributes) == nil then
					self.lastRefreshGetTime = 0
				else
					PutToRest(self)
				end
				return
			end

			local currentTime = GetTime()
			local foundId, isSecret = ParseBuffData(self, aura)

			-- Unreadable aura: keep whatever event-driven state we already had
			if isSecret then
				return
			end

			if self.currentlySimple then
				if foundId == id then
					self.isActive = true
				else
					self:Reset()
				end
			else
				if self.endTime ~= nil and self.endTime > currentTime then
					self.isActive = true
					self:GetRemainingTime()

					if self.hasTicks then
						self:UpdateTicks()
					end
				else
					self:Reset()
				end
			end
		elseif eventType == "SPELL_AURA_APPLIED" or eventType == "SPELL_AURA_REFRESH" or eventType == "SPELL_AURA_APPLIED_DOSE" then -- Gained buff
			self.atRest = false
			self.isActive = true
			local _, isSecret
			if unit == "player" then
				_, isSecret = ParseBuffData(self, C_UnitAuras.GetPlayerAuraBySpellID(id))
			else
				_, isSecret = ParseBuffData(self, TRB.Functions.Aura:FindBuffById(id, unit))
			end
			-- Unreadable aura: no endTime to work from, so leave it flagged active and let the
			-- combat log's SPELL_AURA_REMOVED clear it rather than expiring it immediately.
			if isSecret then
				return
			end
			if not simple and not self.currentlySimple then
				self:GetRemainingTime()

				if self.hasTicks then
					self:UpdateTicks()
				end
			end
		elseif eventType == "SPELL_AURA_REMOVED_DOSE" then -- Lost stack
			if self.applications ~= nil then
				self.atRest = false
				self.applications = self.applications - 1
			end
		elseif eventType == "SPELL_AURA_REMOVED" or eventType == "SPELL_DISPEL" then -- Lost buff
			self:Reset()
		elseif eventType == "SPELL_PERIODIC_ENERGIZE" then -- Tick with gain of energy
			self:GetRemainingTime()

			if self.hasTicks then
				self:UpdateTicks()
			end
		end
	end
end


---@class TRB.Classes.SnapshotCooldown
---@field public startTime number?
---@field public duration number
---@field public remaining number
---@field public remainingTotal number
---@field public onCooldown boolean
---@field public isActive boolean # For charge-based spells, mirrors the API's active recharge state.
---@field public charges integer
---@field public maxCharges integer
---@field public isUnknown boolean? # Whether the client has no charges for the spell, as for one that isn't learned
---@field public castCount integer
---@field private isCustom boolean
---@field private retryForceTime number?
---@field private parent TRB.Classes.Snapshot
---@field public useManualCharges boolean # When true, charges are tracked manually via events instead of API
---@field public manualTooltipLength number? # The tooltip's recharge length a running hand-counted recharge was last timed with; nil when the GCD times it
---@field public countedCharges integer? # Hand count for a charge count the client holds secret; nil until anchored
---@field public countedMax integer? # The maximum the hand count was last read against
---@field public countedGainAt number? # GetTime() the timer last returned a charge at, until a charge event confirms or moves it
---@field public countedExpires number? # GetTime() when the hand count's recharging charge returns
---@field public countedLength number? # The recharge length countedExpires was timed with
---@field public countedEventAt number? # GetTime() of a charge event not yet judged as a charge returning
---@field public countedSpendAt number? # GetTime() of the last cast that spent a charge
---@field public countedCorrectedAt number? # GetTime() of the frame a charge event took a charge off a full hand count
---@field public manualCharges integer # Manually tracked current charge count
---@field public manualMaxCharges integer # Manually tracked max charge count
---@field public manualCooldownStart number? # GetTime() when the running recharge timer began
---@field public manualCooldownDuration number? # Length of the running recharge timer, for progress math only
---@field public manualRechargeDuration number? # Canonical full recharge length, used to time every subsequent charge
---@field public manualCooldownExpires number? # GetTime() when the running recharge timer completes
---@field private durationObject any? # Cached DurationObject from C_Spell.GetSpellChargeDuration()
---@field private secretOnCooldown boolean? # From the never-secret cooldown flags while the times are secret; nil otherwise
---@field private startRetries integer # Next-frame re-reads in a row of a running cooldown with no start time yet
---@field public hastedCooldown boolean # When true, cooldown remaining is dynamically adjusted when haste changes
---@field public lastKnownGcd number? # The GCD duration used when the cooldown was last initialized or recalculated
---@field public version integer # Bumped whenever the cooldown starts, changes, or ends, so readers can redraw only on a change
---@field public endsAt number? # GetTime() the running cooldown ends, when its times are plain
---@field public rechargeDurationObject any? # A charge spell's running recharge, from the last charge read; nil when every charge is up
TRB.Classes.SnapshotCooldown = {}
TRB.Classes.SnapshotCooldown.__index = TRB.Classes.SnapshotCooldown

---Creates a new Snapshot object
---@param parent TRB.Classes.Snapshot # Snapshot that this is a part of
---@return TRB.Classes.SnapshotCooldown
function TRB.Classes.SnapshotCooldown:New(parent)
	local self = {}
	setmetatable(self, TRB.Classes.SnapshotCooldown)
	self:Reset()
	self.parent = parent

	return self
end

---Resets the object to default values
function TRB.Classes.SnapshotCooldown:Reset()
	self.startTime = nil
	self.duration = 0
	self.remaining = 0
	self.remainingTotal = 0
	self.onCooldown = false
	self.isActive = false
	self.charges = 0
	self.castCount = 0
	self.maxCharges = 0
	self.retryForceTime = nil
	self.isCustom = false
	self.useManualCharges = false
	self.manualCharges = 0
	self.manualMaxCharges = 0
	self.manualCooldownStart = nil
	self.manualCooldownDuration = nil
	self.manualRechargeDuration = nil
	self.manualCooldownExpires = nil
	self.durationObject = nil
	self.secretOnCooldown = nil
	self.startRetries = 0
	self.hastedCooldown = false
	self.lastKnownGcd = nil
	self.endsAt = nil
	self.rechargeDurationObject = nil
	self.countedCharges = nil
	self.countedMax = nil
	self.countedGainAt = nil
	self.countedExpires = nil
	self.countedLength = nil
	self.countedCorrectedAt = nil
	self.countedEventAt = nil
	self.countedSpendAt = nil
	-- Never restarts at a value a reader may already hold.
	self.version = (self.version or 0) + 1
end

---Computes the time remaining on the Snapshot
---@param currentTime number? # Timestamp to use for calculations. If not specified, the current time from `GetTime()` will be used instead.
---@param totalTime boolean? # Return the total remaining time of all charges on the Snapshot
---@return number # Cooldown duration remaining on the Snapshot; nil if the startTime or duration is a secret value
function TRB.Classes.SnapshotCooldown:GetRemainingTime(currentTime, totalTime)
	if totalTime == nil then
		totalTime = false
	end
	
	currentTime = currentTime or GetTime()

	-- Manual charges mode: compute remaining time from our manual timer fields
	if self.useManualCharges then
		local remainingTime = 0

		if self.manualCooldownExpires ~= nil and self.manualCooldownDuration ~= nil and self.manualCooldownDuration > 0 then
			remainingTime = math.max(0, self.manualCooldownExpires - currentTime)
		end

		self.onCooldown = self.manualCharges < self.manualMaxCharges
		self.isActive = self.onCooldown
		self.charges = self.manualCharges
		self.maxCharges = self.manualMaxCharges
		self.remaining = remainingTime

		-- Queued charges each take a full recharge, not however long the running timer happens to be.
		local queuedDuration = self.manualRechargeDuration or self.manualCooldownDuration
		if self.manualMaxCharges > 1 and self.manualCharges < self.manualMaxCharges and queuedDuration ~= nil then
			self.remainingTotal = remainingTime + ((self.manualMaxCharges - self.manualCharges - 1) * queuedDuration)
		else
			self.remainingTotal = remainingTime
		end

		if totalTime then
			return self.remainingTotal
		else
			return self.remaining
		end
	end

	if self.retryForceTime ~= nil and currentTime > self.retryForceTime then
		self.retryForceTime = nil
		self:Refresh(true)
	end

	if issecretvalue(self.startTime) or issecretvalue(self.duration) then
		if self.secretOnCooldown ~= nil then
			self.onCooldown = self.secretOnCooldown
			if not self.onCooldown then
				return 0
			end
		end
		-- The cached object from the last refresh, matched to charges or cooldown, rather than a new one per call.
		local dObj = self:GetDurationObject()
		if dObj ~= nil then
			local remaining = dObj:GetRemainingDuration()
			if not issecretvalue(remaining) then
				return remaining
			end
		end
		return 0
	end

	local remainingTime = 0

	if self.startTime ~= nil and self.duration ~= nil and self.duration > 0 then
		remainingTime = self.duration - (currentTime - self.startTime)
	end

	if remainingTime <= 0 then
		remainingTime = 0
		self.onCooldown = false
	elseif not issecretvalue(self.charges) and self.charges > 0 then
		self.onCooldown = false
	else
		self.onCooldown = true
	end

	self.remaining = remainingTime
	
	if not issecretvalue(self.maxCharges) and not issecretvalue(self.charges) and self.maxCharges > 1 and self.charges < self.maxCharges then
		self.remainingTotal = self.remaining +  ((self.maxCharges - self.charges - 1) * self.duration)
	elseif not issecretvalue(self.maxCharges) and not issecretvalue(self.charges) and self.maxCharges > 1 and self.maxCharges == self.charges then
		self.startTime = nil
		self.duration = 0
		self.remainingTotal = 0
	else
		self.remainingTotal = self.remaining
	end

	if totalTime then
		return self.remainingTotal
	else
		return self.remaining
	end
end

---Initializes the cooldown information for the snapshot with custom startTime and duration values
---@param duration number
---@param startTime? number
---@param hastedCooldown? boolean # When true, the cooldown remaining will be dynamically adjusted when haste changes
---@param currentGcd? number # The current cached GCD duration. Required when hastedCooldown is true.
function TRB.Classes.SnapshotCooldown:InitializeCustom(duration, startTime, hastedCooldown, currentGcd)
	self.startTime = startTime or GetTime()
	self.duration = duration
	self.isCustom = true
	self.hastedCooldown = hastedCooldown or false
	self.lastKnownGcd = self.hastedCooldown and currentGcd or nil
	self.version = self.version + 1
	self:GetRemainingTime()
end

---Rescales a hasted, hand-counted recharge when the GCD length changes: the running timer from the moment
---haste changed, and the full length every later charge takes.
---@param oldGcd number # The previous cached GCD value
---@param newGcd number # The new cached GCD value
---@param changeTimestamp number # GetTime() when the haste change was detected
function TRB.Classes.SnapshotCooldown:RescaleManualRecharge(oldGcd, newGcd, changeTimestamp)
	-- A recharge timed from the tooltip is rescaled from it; the GCD only shows new haste at the next cast.
	if not self.hastedCooldown or oldGcd == newGcd or self.manualTooltipLength ~= nil then
		return
	end

	self:SettleExpiredCharges()
	self:ScaleManualRecharge(newGcd / oldGcd, changeTimestamp)
end

---Rescales a hasted, hand-counted recharge to the length its tooltip states now, which is current as soon as haste changes.
function TRB.Classes.SnapshotCooldown:RescaleManualRechargeToTooltip()
	local oldLength = self.manualTooltipLength
	if not self.useManualCharges or not self.hastedCooldown or oldLength == nil then
		return
	end

	self:SettleExpiredCharges()
	if not self.onCooldown then
		self.manualTooltipLength = nil
		return
	end
	local length = TRB.Functions.String:ParseTooltipRecharge(self.parent.spell:GetRankedId())
	if length == nil or length == oldLength then
		return
	end
	-- DIAGNOSTIC (12.2)
	local log = TRB.Data.countedChargeLog
	if log ~= nil then
		local key = string.format("spec recharge rescale %.2f to %.2f", oldLength, length)
		log[key] = (log[key] or 0) + 1
	end
	self.manualTooltipLength = length
	self:ScaleManualRecharge(length / oldLength, GetTime())
end

---Scales a hand-counted recharge: the running timer from the moment haste changed, and the full length every later charge takes.
---@param ratio number # New length over old
---@param changeTimestamp number # GetTime() when the haste change was detected
function TRB.Classes.SnapshotCooldown:ScaleManualRecharge(ratio, changeTimestamp)
	if self.manualRechargeDuration ~= nil then
		self.manualRechargeDuration = self.manualRechargeDuration * ratio
	end
	if not self.onCooldown or self.manualCooldownExpires == nil then
		return
	end

	local currentTime = GetTime()
	local remaining = self.manualCooldownExpires - currentTime
	-- A timer started after haste changed has only run at the old rate since its own start.
	local dt = math.max(0, math.min(currentTime - changeTimestamp, currentTime - (self.manualCooldownStart or currentTime)))
	self.manualCooldownExpires = currentTime + math.max(0, (remaining + dt) * ratio - dt)
	if self.manualCooldownDuration ~= nil then
		self.manualCooldownDuration = self.manualCooldownDuration * ratio
	end
	self:GetRemainingTime(currentTime)
end

---Rescales the remaining cooldown by the GCD ratio when the GCD length changes (haste changed), counted from
---the moment haste changed rather than when the new GCD was seen. A hand-counted recharge rescales its own way.
---@param oldGcd number # The previous cached GCD value
---@param newGcd number # The new cached GCD value
---@param changeTimestamp number # GetTime() when the haste change was detected
function TRB.Classes.SnapshotCooldown:RecalculateForGcdChange(oldGcd, newGcd, changeTimestamp)
	if self.useManualCharges then
		self:RescaleManualRecharge(oldGcd, newGcd, changeTimestamp)
		return
	end

	if not self.hastedCooldown or not self.isCustom or not self.onCooldown or self.lastKnownGcd == nil then
		return
	end

	if oldGcd == newGcd then
		return
	end

	local currentTime = GetTime()
	local currentRemaining = self:GetRemainingTime(currentTime)

	if currentRemaining <= 0 then
		return
	end

	-- Retroactive: how much was remaining at the moment haste actually changed
	local dt = currentTime - changeTimestamp
	local remainingAtChange = currentRemaining + dt
	-- Scale by GCD ratio, then subtract time elapsed since the change
	local newRemaining = math.max(0, remainingAtChange * (newGcd / oldGcd) - dt)

	-- Reset duration and startTime from "now" so that GetRemainingTime computes newRemaining directly,
	-- avoiding cumulative floating-point drift from back-calculating startTime through the old duration.
	self.duration = newRemaining
	self.startTime = currentTime
	self.lastKnownGcd = newGcd
	self:GetRemainingTime(currentTime)
end

---Initializes the cooldown information for the snapshot by forcing a refresh and a retry on the next frame, if needed
function TRB.Classes.SnapshotCooldown:Initialize()
	self:Refresh(true, true)
end

-- How many frames in a row a running cooldown with no start time yet is re-read before it waits for the next event.
local START_RETRY_LIMIT = 5

---Refreshes the cooldown information for the snapshot
---@param force boolean? # Force refresh of the value even if other interal logic would prevent it from doing so
---@param retryForce boolean? # Allow the cooldown to retry a force on the next call to Refresh()
function TRB.Classes.SnapshotCooldown:Refresh(force, retryForce)
	-- Manual charges mode: skip normal API reads, just sync state
	if self.useManualCharges then
		self.charges = self.manualCharges
		self.maxCharges = self.manualMaxCharges
		self.onCooldown = self.manualCharges < self.manualMaxCharges
		self.isActive = self.onCooldown
		-- Backstop for ticks with no cast or CDR event to settle the timer.
		self:SettleExpiredCharges()
		self:GetRemainingTime()
		return
	end

	if not self.isCustom and self.parent.spell ~= nil and self.parent.spell.id ~= nil and (force or self.parent.spell.hasCharges or self.parent.spell.hasCastCount or self.onCooldown) then
		local startTime = nil
		local duration = 0
		-- Whether a cooldown of its own is running, past the GCD; never secret, unlike the times.
		local ownCooldown = nil
		-- The same for either kind: a running cooldown, or a recharge.
		local running = nil
		if self.parent.spell.hasCharges == true then
			local spellCharges = C_Spell.GetSpellCharges(self.parent.spell:GetRankedId())
			if spellCharges ~= nil then
				self.charges = spellCharges.currentCharges
				self.maxCharges = spellCharges.maxCharges
				self.isUnknown = false
				self.isActive = spellCharges["isActive"] == true
				startTime = spellCharges.cooldownStartTime
				duration = spellCharges.cooldownDuration
				if self.isActive then
					self:RefreshDurationObject()
				else
					self.durationObject = nil
				end
			else
				self.isUnknown = true
				self.isActive = false
				self.durationObject = nil
				startTime = 0
				duration = 0
			end
			if not issecretvalue(self.charges) and not issecretvalue(self.maxCharges) and self.charges == self.maxCharges then
				startTime = 0
				duration = 0
			end
			running = self.isActive
		else
			local spellCooldown = C_Spell.GetSpellCooldown(self.parent.spell:GetRankedId())
			self.isActive = false
			self.durationObject = nil
			-- Nil for a spell the client doesn't know, like the charge path's GetSpellCharges.
			if spellCooldown ~= nil then
				startTime = spellCooldown.startTime
				duration = spellCooldown.duration
				ownCooldown = spellCooldown.isActive == true and spellCooldown.isOnGCD ~= true
				running = ownCooldown
			else
				startTime = 0
				duration = 0
			end
		end

		if self.parent.spell.hasCastCount == true then
			self.castCount = C_Spell.GetSpellCastCount(self.parent.spell:GetRankedId())
		end

		local ignoreGcdLock = self.parent.spell.ignoreGcdLock == true and running ~= nil
		self.secretOnCooldown = nil
		if ignoreGcdLock and not issecretvalue(startTime) then
			if running and startTime > 0 and duration > 0 then
				self.startTime = startTime
				self.duration = duration
				self.retryForceTime = nil
				self.startRetries = 0
			else
				self.startTime = nil
				self.duration = 0
				if not running then
					self.startRetries = 0
				end
				-- Running with no start time yet: read again next frame rather than wait for the next event.
				if running and self.startRetries < START_RETRY_LIMIT then
					self.startRetries = self.startRetries + 1
					self.retryForceTime = GetTime()
				elseif retryForce then
					self.retryForceTime = GetTime()
				end
			end
		elseif not issecretvalue(startTime) then
			---@type TRB.Classes.SnapshotCasting
			local casting = TRB.Data.snapshotData.casting
			local gcd = casting:GetCurrentGCDLockRemaining()
			
			local currentTime = GetTime()
			local remainingTime = startTime + duration - currentTime

			if ((startTime ~= nil and startTime > 0 and not self.onCooldown and remainingTime > gcd + TRB.Data.character.latency) or
				(self.onCooldown and remainingTime > gcd + TRB.Data.character.latency))
				then
				self.startTime = startTime
				self.duration = duration
				self.retryForceTime = nil
			elseif self.onCooldown and remainingTime > gcd + TRB.Data.character.latency then
				self.startTime = startTime
				self.duration = duration
				self.retryForceTime = nil
			else
				self.startTime = nil
				self.duration = 0
				if retryForce then
					self.retryForceTime = currentTime
				end
			end
		else
			self.startTime = startTime
			self.duration = duration
			-- isOnGCD is only trusted inside SPELL_UPDATE_COOLDOWN, so only the spells that refresh there read it.
			if ignoreGcdLock then
				self.secretOnCooldown = ownCooldown
			end
		end
	end
	self:GetRemainingTime()
end

---Determines if the cooldown is unusable, either by virtue of being completely on cooldown or having no charges to spend
---@return boolean
function TRB.Classes.SnapshotCooldown:IsUnusable()
	if issecretvalue(self.onCooldown) then
		return false
	end
	-- Secret charges: the cooldown event's never-secret flags said whether none are left.
	if issecretvalue(self.charges) then
		return self.secretOnCooldown == true
	end
	return (self.charges == nil or self.charges == 0) and self.onCooldown
end

---Determines if the cooldown is usable, either by virtue of being completely off of cooldown or having any charges to spend
---@return boolean
function TRB.Classes.SnapshotCooldown:IsUsable()
	return not self.onCooldown
end

-- DIAGNOSTIC (12.2): /trb chargelog tallies what the hand count does; nil while off.
---@param key string
local function LogCounted(key)
	local log = TRB.Data.countedChargeLog
	if log ~= nil then
		log[key] = (log[key] or 0) + 1
	end
end

---The cooldown's state as one number: whether it runs, recharges, or has no charges left, and the version of its times.
---@return integer
function TRB.Classes.SnapshotCooldown:GetStateKey()
	local onCooldown = self.onCooldown
	-- The flags too: a cooldown can end, and a last hand-counted charge can be spent, with no new version.
	local key = self.version * 8 + (onCooldown and 4 or 0) + (self.isActive and 2 or 0)
	if (onCooldown or self.secretOnCooldown) and self:IsUnusable() then
		key = key + 1
	end
	return key
end

---Initializes manual charge tracking mode. When enabled, charges are tracked via events
---instead of reading from C_Spell.GetSpellCharges() (which may return secret values).
---@param maxCharges integer # Maximum charges for this spell
---@param currentCharges integer? # Starting charge count. If nil, attempts to read from API; defaults to maxCharges if secret.
function TRB.Classes.SnapshotCooldown:InitializeManualCharges(maxCharges, currentCharges)
	-- A recharge that has run out, such as in another specialization, would add its charge to the new count.
	self:SettleExpiredCharges()
	self.useManualCharges = true
	self.manualMaxCharges = maxCharges
	-- A hasted spell's recharge is rescaled when haste changes; see RescaleManualRecharge.
	self.hastedCooldown = self.parent.spell ~= nil and self.parent.spell.isHasted == true

	if currentCharges ~= nil then
		self.manualCharges = currentCharges
	else
		-- Try to read current charges from the API
		if self.parent.spell ~= nil and self.parent.spell.id ~= nil then
			local spellCharges = C_Spell.GetSpellCharges(self.parent.spell:GetRankedId())
			if spellCharges ~= nil and not issecretvalue(spellCharges.currentCharges) then
				self.manualCharges = spellCharges.currentCharges
			else
				-- Default to max charges when API returns secrets (assume fully charged)
				self.manualCharges = maxCharges
			end
		else
			self.manualCharges = maxCharges
		end
	end

	-- Sync public fields
	self.charges = self.manualCharges
	self.maxCharges = self.manualMaxCharges
	self.onCooldown = self.manualCharges < self.manualMaxCharges
	if not self.onCooldown then
		-- A recharge left from before, such as a talent swap down to a full count, would time a charge that is already up.
		self.manualCooldownStart = nil
		self.manualCooldownDuration = nil
		self.manualCooldownExpires = nil
	end

	-- If on cooldown, try to bootstrap a recharge timer from the API so charges
	-- aren't permanently stuck after /reload.
	if self.onCooldown and self.manualCooldownExpires == nil and self.parent.spell ~= nil and self.parent.spell.id ~= nil then
		local spellCharges = C_Spell.GetSpellCharges(self.parent.spell:GetRankedId())
		if spellCharges ~= nil then
			local startTime = spellCharges.cooldownStartTime
			local duration = spellCharges.cooldownDuration
			if startTime ~= nil and duration ~= nil and not issecretvalue(startTime) and not issecretvalue(duration) and duration > 0 then
				local now = GetTime()
				local expires = startTime + duration
				if expires > now then
					self.manualCooldownStart = startTime
					self.manualCooldownDuration = duration
					self.manualRechargeDuration = duration
					self.manualCooldownExpires = expires
				end
			end
		end
	end

	self:ReadManualTooltipLength()
	self:RefreshDurationObject()
end

---Notes the tooltip's recharge length while a hasted hand-counted recharge runs, for the next haste change to rescale from.
function TRB.Classes.SnapshotCooldown:ReadManualTooltipLength()
	self.manualTooltipLength = nil
	if self.hastedCooldown and self.onCooldown and self.parent.spell ~= nil and self.parent.spell.id ~= nil then
		self.manualTooltipLength = TRB.Functions.String:ParseTooltipRecharge(self.parent.spell:GetRankedId())
	end
end

---Converts a recharge timer that has run past its expiry into charges. Every manual-charge mutator
---calls this first, so none of them can act on a timer generation that should already have retired.
function TRB.Classes.SnapshotCooldown:SettleExpiredCharges()
	if not self.useManualCharges then return end
	self.onCooldown = self.manualCharges < self.manualMaxCharges
	if not self.onCooldown or self.manualCooldownExpires == nil then
		return
	end

	local currentTime = GetTime()
	-- Loops because a large reduction can carry past more than one charge's worth of timer.
	while self.onCooldown and self.manualCooldownExpires ~= nil and currentTime >= self.manualCooldownExpires do
		local overflow = currentTime - self.manualCooldownExpires
		self:GainCharge(self.manualRechargeDuration or self.manualCooldownDuration)
		if overflow > 0 and self.onCooldown and self.manualCooldownExpires ~= nil then
			self.manualCooldownExpires = self.manualCooldownExpires - overflow
		end
	end
end

---Spends a charge (decrements manualCharges, floor at 0)
---@param cooldownDuration number? # The total cooldown duration (with talent mods applied). When provided, starts a manual GetTime()-based timer.
function TRB.Classes.SnapshotCooldown:SpendCharge(cooldownDuration)
	if not self.useManualCharges then return end
	LogCounted(string.format("spec's own hand count spent a charge (%s, %.2fs)", self.parent.spell ~= nil and tostring(self.parent.spell.id) or "?", cooldownDuration or 0))
	self:SettleExpiredCharges()

	-- A cast succeeded (this is only called from UNIT_SPELLCAST_SUCCEEDED), so the game had a charge
	-- even when our count says otherwise. Assume exactly 1 rather than refilling to max.
	local resynced = false
	if self.manualCharges <= 0 then
		self.manualCharges = 1
		resynced = true
	end

	self.manualCharges = self.manualCharges - 1
	self.charges = self.manualCharges
	self.onCooldown = self.manualCharges < self.manualMaxCharges
	self.isActive = self.onCooldown

	-- Spending a second charge while the first recharges must not reset that timer. A resync is the
	-- exception: the game completed a recharge we never saw, so our timer is stale by an unknown amount.
	local now = GetTime()
	local hasRunningTimer = not resynced
		and self.manualCooldownExpires ~= nil
		and self.manualCooldownExpires > now
	if self.onCooldown and not hasRunningTimer and cooldownDuration ~= nil and cooldownDuration > 0 then
		self.manualCooldownStart = now
		self.manualCooldownDuration = cooldownDuration
		self.manualCooldownExpires = now + cooldownDuration
		self.durationObject = nil
	end

	if cooldownDuration ~= nil and cooldownDuration > 0 then
		self.manualRechargeDuration = cooldownDuration
	end
	self:ReadManualTooltipLength()
end

---Gains a charge (increments manualCharges, cap at manualMaxCharges)
---@param cooldownDuration number? # If still on cooldown after gaining, start a new timer with this duration for the next recharge.
---@param rechargeDuration number? # Canonical full recharge length to remember. Defaults to cooldownDuration.
function TRB.Classes.SnapshotCooldown:GainCharge(cooldownDuration, rechargeDuration)
	if not self.useManualCharges then return end
	self.manualCharges = math.min(self.manualMaxCharges, self.manualCharges + 1)
	self.charges = self.manualCharges
	self.onCooldown = self.manualCharges < self.manualMaxCharges
	self.isActive = self.onCooldown

	-- A partial timer (an instant charge grant preserving in-flight progress) must not become the
	-- length every later charge inherits.
	rechargeDuration = rechargeDuration or cooldownDuration
	if rechargeDuration ~= nil and rechargeDuration > 0 then
		self.manualRechargeDuration = rechargeDuration
	end

	if self.onCooldown and cooldownDuration ~= nil and cooldownDuration > 0 then
		-- Still recharging (multi-charge spell): start a new timer for the next charge
		local now = GetTime()
		self.manualCooldownStart = now
		self.manualCooldownDuration = cooldownDuration
		self.manualCooldownExpires = now + cooldownDuration
	else
		-- Fully charged or no duration provided: clear timer fields
		self.manualCooldownStart = nil
		self.manualCooldownDuration = nil
		self.manualCooldownExpires = nil
	end
	self.durationObject = nil
end

---Reduces the remaining manual cooldown by the specified amount. Settling first keeps the reduction on
---the charge that is actually recharging; a reduction carrying past zero is left for the next settle.
---@param amount number # Seconds to subtract from remaining cooldown
function TRB.Classes.SnapshotCooldown:ReduceCooldown(amount)
	self:SettleExpiredCharges()
	if self.manualCooldownExpires == nil then return end
	self.manualCooldownExpires = self.manualCooldownExpires - amount
end

---Returns the progress (0 to 1) of the manual cooldown timer.
---0 = just started (empty bar), 1 = complete (full bar).
---@param currentTime number? # Current time from GetTime(). If nil, calls GetTime().
---@return number # Progress fraction clamped to [0, 1]
function TRB.Classes.SnapshotCooldown:GetManualCooldownProgress(currentTime)
	if self.manualCooldownExpires == nil or self.manualCooldownDuration == nil or self.manualCooldownDuration <= 0 then
		return self.onCooldown and 0 or 1
	end
	currentTime = currentTime or GetTime()
	local remaining = self.manualCooldownExpires - currentTime
	return math.max(0, math.min(1, 1 - (remaining / self.manualCooldownDuration)))
end

---Refreshes the cached DurationObject. Uses GetSpellChargeDuration for charge-based spells,
---or GetSpellCooldownDuration for single-cooldown spells, mirroring the pattern in Refresh().
---@param ignoreGcd boolean? # Leave the GCD out of a single cooldown; defaults to the spell's ignoreGcdLock
function TRB.Classes.SnapshotCooldown:RefreshDurationObject(ignoreGcd)
	if self.parent.spell ~= nil and self.parent.spell.id ~= nil then
		-- At one charge, the game reports the recharge as a plain cooldown and leaves the charge duration at zero.
		if self.parent.spell.hasCharges == true and (issecretvalue(self.maxCharges) or self.maxCharges > 1) then
			self.durationObject = C_Spell.GetSpellChargeDuration(self.parent.spell:GetRankedId())
		else
			if ignoreGcd == nil then
				ignoreGcd = self.parent.spell.ignoreGcdLock == true
			end
			self.durationObject = C_Spell.GetSpellCooldownDuration(self.parent.spell:GetRankedId(), ignoreGcd)
		end
	else
		self.durationObject = nil
	end
end

---Returns the cached DurationObject, refreshing if nil
---@return any? # DurationObject or nil
function TRB.Classes.SnapshotCooldown:GetDurationObject()
	if self.durationObject == nil then
		self:RefreshDurationObject()
	end
	return self.durationObject
end

---Returns whether the cooldown is actively recharging (has fewer than max charges)
---@return boolean
function TRB.Classes.SnapshotCooldown:IsRechargingManual()
	return self.useManualCharges and self.manualCharges < self.manualMaxCharges
end

---Records a running cooldown read in a cooldown event: plain times when the API gives them, otherwise only the
---duration object, which widgets can still draw. A charge spell is only on cooldown with no charges left.
---@param info SpellCooldownInfo
function TRB.Classes.SnapshotCooldown:Start(info)
	self.onCooldown = true
	self.secretOnCooldown = true
	if self.parent.spell.hasCharges == true then
		self.charges = 0
	end
	self:Retime(info)
end

---Re-reads a running cooldown's times after it changed, such as a reduction.
---@param info SpellCooldownInfo
function TRB.Classes.SnapshotCooldown:Retime(info)
	self.startTime = info.startTime
	self.duration = info.duration
	self.endsAt = nil
	if not issecretvalue(info.startTime) and not issecretvalue(info.duration) then
		self.endsAt = info.startTime + info.duration
	end
	self:RefreshDurationObject(true)
	self.version = self.version + 1
end

---Clears a cooldown seen to end.
function TRB.Classes.SnapshotCooldown:MarkEnded()
	self.startTime = nil
	self.duration = 0
	self.remaining = 0
	self.remainingTotal = 0
	self.onCooldown = false
	self.secretOnCooldown = nil
	self.endsAt = nil
	self.durationObject = nil
	self.version = self.version + 1
end

---Re-reads a charge spell's counts and recharge after a charge event. Whether it is on cooldown comes from the cooldown events.
function TRB.Classes.SnapshotCooldown:RefreshCharges()
	local id = self.parent.spell:GetRankedId()
	local spellCharges = C_Spell.GetSpellCharges(id)
	if spellCharges == nil then
		return
	end
	local wasRecharging = self.isActive
	self.charges = spellCharges.currentCharges
	self.maxCharges = spellCharges.maxCharges
	self.isActive = spellCharges["isActive"] == true
	self.rechargeDurationObject = self.isActive and C_Spell.GetSpellChargeDuration(id) or nil
	self:SyncCountedCharges(spellCharges)
	if self.isActive or wasRecharging then
		self.version = self.version + 1
	end
end

-- How far apart a cast and the charge event it causes may land and still be the one spend.
local countedSpendSeconds = 0.5

---Anchors the hand count kept for a count the client holds secret: a plain read is the truth, and a spell that
---isn't recharging is full.
---@param spellCharges SpellChargeInfo
function TRB.Classes.SnapshotCooldown:SyncCountedCharges(spellCharges)
	local current, max = spellCharges.currentCharges, spellCharges.maxCharges
	if current == nil or max == nil or issecretvalue(max) then
		return
	end
	-- Anything but a plain number can't be counted from.
	local isSecret = issecretvalue(current) or type(current) ~= "number"
	local oldMax = self.countedMax
	self.countedMax = max
	if isSecret and self.countedCharges ~= nil and oldMax ~= nil and max ~= oldMax then
		-- A bonus charge raises the count and the maximum together, and takes both back down.
		local now = GetTime()
		if max > oldMax then
			self.countedCharges = self.countedCharges + (max - oldMax)
			LogCounted("maximum rose")
		elseif self.countedSpendAt == nil or now - self.countedSpendAt > countedSpendSeconds then
			self.countedCharges = math.max(0, self.countedCharges - (oldMax - max))
			self.countedCorrectedAt = now
			LogCounted("maximum fell")
		else
			LogCounted("maximum fell with the cast that spent it")
		end
	end
	if not isSecret then
		self.countedCharges = current
		self.countedExpires = nil
		local started, length = spellCharges.cooldownStartTime, spellCharges.cooldownDuration
		if current < max and started ~= nil and length ~= nil and not issecretvalue(started) and not issecretvalue(length) and length > 0 then
			self.countedExpires = started + length
			self.countedLength = length
			-- DIAGNOSTIC (12.2)
			if current == max - 1 and self.countedSpendAt ~= nil and GetTime() - self.countedSpendAt <= countedSpendSeconds then
				LogCounted(string.format("game starts the recharge %.2fs from the cast event", started - self.countedSpendAt))
			end
		end
	elseif not self.isActive then
		if self.countedCharges ~= nil and self.countedCharges == max - 1 and self.countedExpires ~= nil then
			LogCounted(string.format("full %.2fs vs the timer", GetTime() - self.countedExpires))
		elseif self.countedCharges ~= nil and self.countedCharges < max then
			LogCounted(string.format("full with %d still counted missing", max - self.countedCharges))
		end
		self.countedCharges = max
		self.countedExpires = nil
	elseif self.countedCharges ~= nil and self.countedCharges >= max then
		-- Recharging means at least one is missing; the cast that spent it may not have been seen yet this frame.
		self.countedCharges = max - 1
		self.countedCorrectedAt = GetTime()
	elseif self.countedCharges ~= nil then
		-- A returning charge always comes with a charge event, so one near the timed return is taken as it. Judged
		-- at the next settle, once this frame's cast, if any, is known.
		local now = GetTime()
		self.countedEventAt = now
		self:RescaleCountedCharges(now)
	end
end

---How far ahead of the timed return a charge event is still taken as the charge returning: the tooltip's rounding
---to two figures, and a little for the event's own delay.
---@param length number?
---@return number
local function GetCountedSnapSeconds(length)
	if length == nil or length <= 0 then
		return 0.1
	end
	return 10 ^ math.floor(math.log10(length)) * 0.05 + 0.1
end

---Returns the charges whose recharge has run out to the hand count.
---@param now number
function TRB.Classes.SnapshotCooldown:SettleCountedCharges(now)
	local max = self.maxCharges
	if self.countedCharges == nil or max == nil or issecretvalue(max) or self.countedCharges >= max then
		self.countedEventAt = nil
		self.countedGainAt = nil
		return
	end
	if self.countedExpires == nil then
		-- A recharge whose start was never seen is timed from here.
		local length = TRB.Functions.String:ParseTooltipRecharge(self.parent.spell:GetRankedId())
		self.countedExpires = length ~= nil and now + length or nil
		self.countedLength = length
		self.countedEventAt = nil
		self.countedGainAt = nil
		return
	end
	local eventAt = self.countedEventAt
	self.countedEventAt = nil
	-- Charge events name no spell, and a cast's own can land a frame away from it, so only one just ahead of the
	-- timed return and clear of a spend is the charge returning.
	local isSpend = eventAt ~= nil and self.countedSpendAt ~= nil and math.abs(eventAt - self.countedSpendAt) <= countedSpendSeconds
	if eventAt ~= nil and not isSpend and eventAt < self.countedExpires
		and self.countedExpires - eventAt <= GetCountedSnapSeconds(self.countedLength) then
		LogCounted(string.format("gain by event %.2fs before the timer", self.countedExpires - eventAt))
		self.countedExpires = eventAt
	elseif eventAt ~= nil and not isSpend and self.countedGainAt ~= nil and eventAt >= self.countedGainAt
		and eventAt - self.countedGainAt <= GetCountedSnapSeconds(self.countedLength) then
		-- The game returned the charge just after the timer did, and started the next recharge then: the rounded
		-- tooltip length would otherwise run each charge in a row a little earlier.
		LogCounted(string.format("next recharge moved %.2fs later by its event", eventAt - self.countedGainAt))
		self.countedExpires = self.countedExpires + (eventAt - self.countedGainAt)
		self.countedGainAt = nil
		self.version = self.version + 1
	end
	while self.countedCharges < max and self.countedExpires ~= nil and now >= self.countedExpires do
		LogCounted("gain")
		self.countedCharges = self.countedCharges + 1
		self.countedGainAt = self.countedExpires
		-- Read again each time, so the next charge runs at the current haste.
		local length = self.countedCharges < max and TRB.Functions.String:ParseTooltipRecharge(self.parent.spell:GetRankedId()) or nil
		self.countedExpires = length ~= nil and self.countedExpires + length or nil
		self.countedLength = length
		self.version = self.version + 1
	end
end

---Rescales the hand count's running recharge to the length the tooltip states now, after a haste change.
---@param now number
function TRB.Classes.SnapshotCooldown:RescaleCountedCharges(now)
	local expires, oldLength = self.countedExpires, self.countedLength
	if expires == nil or oldLength == nil or oldLength <= 0 or expires <= now then
		return
	end
	local length = TRB.Functions.String:ParseTooltipRecharge(self.parent.spell:GetRankedId())
	LogCounted("rescale checks")
	if length == nil or length == oldLength then
		return
	end
	LogCounted(string.format("rescale %.2f to %.2f", oldLength, length))
	self.countedExpires = now + (expires - now) * length / oldLength
	self.countedLength = length
end

---Takes a charge off the hand count for a cast of the spell.
---@param now number
function TRB.Classes.SnapshotCooldown:CountSpentCharge(now)
	if self.countedCharges == nil then
		LogCounted("cast before the count was anchored")
		return
	end
	-- Set first: this frame's charge event is the spend, not a charge returning.
	self.countedSpendAt = now
	self:SettleCountedCharges(now)
	-- A charge event just before this already took the charge off; the two can land a frame apart.
	if self.countedCorrectedAt == nil or now - self.countedCorrectedAt > countedSpendSeconds then
		self.countedCharges = math.max(0, self.countedCharges - 1)
	else
		LogCounted("spend already taken by its charge event")
	end
	self.countedCorrectedAt = nil
	if self.countedExpires == nil then
		local length = TRB.Functions.String:ParseTooltipRecharge(self.parent.spell:GetRankedId())
		self.countedExpires = length ~= nil and now + length or nil
		self.countedLength = length
		LogCounted(string.format("spend started a %s timer", length ~= nil and string.format("%.2fs", length) or "nil"))
	else
		LogCounted("spend with a timer running")
	end
	self.version = self.version + 1
end

---The hand count of a charge spell whose count the client holds secret, or nil when nothing has anchored it yet.
---@param now number
---@return integer?
function TRB.Classes.SnapshotCooldown:GetCountedCharges(now)
	self:SettleCountedCharges(now)
	return self.countedCharges
end

---Clears a charge spell's recharge once nothing tracks it, so no swipe outlives tracking.
function TRB.Classes.SnapshotCooldown:ClearRecharge()
	self.isActive = false
	self.rechargeDurationObject = nil
	self.version = self.version + 1
end

---Reads a newly tracked cooldown once, outside any event, so one already running shows from the moment it's tracked.
function TRB.Classes.SnapshotCooldown:ReadInitial()
	local spell = self.parent.spell --[[@as TRB.Classes.SpellBase]]
	if spell.hasCharges == true then
		self:RefreshCharges()
	end
	local info = C_Spell.GetSpellCooldown(spell:GetRankedId())
	if info == nil or info.isActive ~= true then
		return
	end
	-- Secret times can't be compared, but the never-secret isOnGCD false still marks the ability's own cooldown.
	if issecretvalue(info.startTime) or issecretvalue(info.duration) then
		if info.isOnGCD == false or spell.attributes.offGcd == true then
			self:Start(info)
		end
		return
	end
	local remaining = info.startTime + info.duration - GetTime()
	local gcd = TRB.Data.snapshotData.casting:GetCurrentGCDLockRemaining()
	if remaining > gcd + TRB.Data.character.latency then
		self:Start(info)
	end
end

---Whether the running cooldown's times are plain, so Lua can read its remaining time.
---@return boolean
function TRB.Classes.SnapshotCooldown:HasPlainTiming()
	return self.endsAt ~= nil
end

---The spell this cooldown belongs to.
---@return TRB.Classes.SpellBase
function TRB.Classes.SnapshotCooldown:GetSpell()
	return self.parent.spell --[[@as TRB.Classes.SpellBase]]
end


---@class TRB.Classes.SnapshotCasting
---@field public spellId integer?
---@field public startTime number?
---@field public endTime number?
---@field public resourceRaw number
---@field public resourceFinal number
---@field public resource2Casting number
---@field public resource2Spending number
---@field public resource2Refunding number
---@field public icon string
---@field public spellKey string?
---@field public gcdLockRemaining number
---@field private gcdLockLastUpdate number?
---@field private costSpell table? # Spell whose cost priced this hardcast, re-read by RefreshCost
---@field private costDontReturnLastNonZero boolean?
TRB.Classes.SnapshotCasting = {}
TRB.Classes.SnapshotCasting.__index = TRB.Classes.SnapshotCasting

---Creates a new Snapshot object
---@return TRB.Classes.SnapshotCasting
function TRB.Classes.SnapshotCasting:New()
	local self = {}
	setmetatable(self, TRB.Classes.SnapshotCasting)

	self:Reset()
	return self
end

---Resets casting values to default
function TRB.Classes.SnapshotCasting:Reset()
	self.spellId = nil
	self.startTime = nil
	self.endTime = nil
	self.resourceRaw = 0
	self.resourceFinal = 0
	self.resource2Casting = 0
	self.resource2Spending = 0
	self.resource2Refunding = 0
	self.icon = ""
	self.spellKey = nil
	self.gcdLockRemaining = 0
	self.gcdLockLastUpdate = nil
	self.costSpell = nil
	self.costDontReturnLastNonZero = nil
end

---Takes on a cast that has just begun, for the casting overlay and $casting.
---@param spell TRB.Classes.SpellBase
---@param amount number # what it generates, or its cost as a negative amount
function TRB.Classes.SnapshotCasting:SnapshotKnownSpell(spell, amount)
	self.startTime = GetTime()
	-- Adding 0 keeps a free cast's negated cost from reading as -0.
	self.resourceRaw, self.resourceFinal = amount, amount + 0
	self.spellId, self.icon = spell.id, spell.icon
	if self.costSpell ~= spell then
		-- Left by an earlier cast whose end was never heard; RefreshCost would price this one with it.
		self.costSpell = nil
	end
end

---Reads a hardcast's cost and remembers the spell so RefreshCost can re-price it before it is spent.
---@param spell TRB.Classes.SpellBase|table
---@param dontReturnLastNonZero boolean?
---@return number # Cost as a negative resource amount
function TRB.Classes.SnapshotCasting:ReadCastCost(spell, dontReturnLastNonZero)
	-- Only API-read costs can change mid-cast, and only they have a cache key to clear.
	self.costSpell = (spell.primaryResourceType ~= nil and spell.primaryResourceTypeProperty ~= "custom") and spell or nil
	self.costDontReturnLastNonZero = dontReturnLastNonZero
	return -TRB.Classes.SpellBase.GetPrimaryResourceCost(spell, dontReturnLastNonZero, true)
end

---Re-reads the in-flight hardcast's cost, which a buff landing mid-cast can change.
function TRB.Classes.SnapshotCasting:RefreshCost()
	if self.costSpell == nil then
		return
	end

	TRB.Data.cache.values.resource[TRB.Classes.SpellBase.GetCacheKey(self.costSpell)] = nil
	local resourceRaw = -TRB.Classes.SpellBase.GetPrimaryResourceCost(self.costSpell, self.costDontReturnLastNonZero, true)
	if resourceRaw ~= self.resourceRaw then
		-- Shift by the difference so a class's adjustment to the final amount survives.
		self.resourceFinal = self.resourceFinal + (resourceRaw - self.resourceRaw)
		self.resourceRaw = resourceRaw
		TRB.Data.lookupDirty = true
	end
end

---Captures the currently casting or channeled spell's timing and icon into the casting snapshot
function TRB.Classes.SnapshotCasting:SnapshotSpell()
	local startTime, endTime, spellId
	_, _, _, startTime, endTime, _, _, _, spellId = UnitCastingInfo("player")

	if spellId == nil then
		_, _, _, startTime, endTime, _, _, spellId, _ = UnitChannelInfo("player")
	end
	
	if spellId ~= nil then
		local spellInfo = C_Spell.GetSpellInfo(spellId)

		self.startTime = startTime / 1000
		self.endTime = endTime / 1000
		self.resourceRaw = nil
		self.spellId = spellInfo.spellID
		self.icon = string.format("|T%s:0|t", spellInfo.iconID)
	end
end

---Captures the currently casting or channeled spell's mana cost, timing, and icon into the casting snapshot
function TRB.Classes.SnapshotCasting:SnapshotManaSpell()
	local startTime, endTime, spellId
	local isChannel = false
	_, _, _, startTime, endTime, _, _, _, spellId = UnitCastingInfo("player")

	if spellId == nil then
		_, _, _, startTime, endTime, _, _, spellId, _ = UnitChannelInfo("player")
		isChannel = true
	end

	if spellId ~= nil then
		local spellInfo = C_Spell.GetSpellInfo(spellId)
		local costSpell = { id = spellInfo.spellID, primaryResourceType = Enum.PowerType.Mana, primaryResourceTypeProperty = "cost", primaryResourceTypeMod = 1.0 }
		local manaCost
		-- A channel pays up front, so only a hardcast's cost can still change.
		if isChannel then
			manaCost = -TRB.Classes.SpellBase.GetPrimaryResourceCost(costSpell, true, true)
		else
			manaCost = self:ReadCastCost(costSpell, true)
		end

		self.startTime = startTime / 1000
		self.endTime = endTime / 1000
		self.resourceRaw = manaCost
		self.spellId = spellInfo.spellID
		self.icon = string.format("|T%s:0|t", spellInfo.iconID or 134400) -- Default to question mark icon if spell icon is unavailable
	end
end

---Computes and caches the remaining global cooldown lock time using the flavor's dummy GCD spell
---@return number # Remaining GCD lock time in seconds
function TRB.Classes.SnapshotCasting:GetCurrentGCDLockRemaining()
	local currentTime = GetTime()
	if currentTime == self.gcdLockLastUpdate then
		return self.gcdLockRemaining
	end
	local startTime, duration
	local spellCooldown = C_Spell.GetSpellCooldown(TRB.Flavor.gcdSpellId) --[[@as SpellCooldownInfo]]
	startTime = spellCooldown.startTime
	duration = spellCooldown.duration
	if issecretvalue(startTime) or issecretvalue(duration) then
		self.gcdLockRemaining = 0
		self.gcdLockLastUpdate = currentTime
		return 0
	end
	self.gcdLockRemaining = (startTime + duration - currentTime)
	self.gcdLockLastUpdate = currentTime
	return self.gcdLockRemaining
end

---@class TRB.Classes.BuffCustomProperty
---@field public index integer
---@field public dataType string
---@field public name string
---@field public modifier number
TRB.Classes.BuffCustomProperty = {}
TRB.Classes.BuffCustomProperty.__index = TRB.Classes.BuffCustomProperty


---Creates a new BuffCustomProperty object
---@param index integer
---@param dataType string
---@param name string
---@param modifier number?
---@return TRB.Classes.BuffCustomProperty
function TRB.Classes.BuffCustomProperty:New(index, dataType, name, modifier)
	local self = {}
	setmetatable(self, TRB.Classes.BuffCustomProperty)

	self.index = index
	self.dataType = dataType
	self.name = name
	self.modifier = modifier or 1
	return self
end


---@alias trbBuffSimpleMode
---| '"always"' # Always run in simple mode
---| '"sometimes"' # Run in simple mode sometimes
---| '"never"' # Never run in simple mode

---@alias trbProcChargeOutcome
---| '"spend"' # A charge was consumed by a cast
---| '"expire"' # The buff timed out, dropping every charge at once
---| '"gain"' # A new charge was procced