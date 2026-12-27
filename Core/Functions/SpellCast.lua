local _, TRB = ...
TRB.Functions = TRB.Functions or {}
TRB.Functions.SpellCast = {}

---Handles UNIT_SPELLCAST_* events
---@param self any
---@param event trbSpellCastType
---@param unit UnitToken
---@param castGuid string
---@param spellId integer
local function SpellCastEvent(self, event, unit, castGuid, spellId, ...)
	if unit ~= "player" then
		return
	end

	-- Refresh the cached GCD duration first: these events all begin a new GCD, and the castbar
	-- bridge below reads the cache (GetHasteMultiplier) when laying out channel ticks.
	if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_SUCCEEDED"
		or event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_EMPOWER_START" then
		local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		if snapshotData then
			snapshotData:UpdateGCD()
		end
	end

	-- Drive the castbar bar type (independent of the class-specific resource routing below). Wrapped in
	-- pcall so a bug in this newer code path can never abort this shared event handler and take the
	-- pre-existing resource-bar cast tracking below down with it.
	local castbarOk, castbarErr = pcall(TRB.Functions.Castbar.OnSpellCastEvent, TRB.Functions.Castbar, event, spellId)
	if not castbarOk then
		geterrorhandler()(castbarErr)
	end

	-- After the cast bar, which draws the text when it goes up: the class sets this cast's amounts below.
	TRB.Data.lookupDirty = true

	if event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" or event == "UNIT_SPELLCAST_EMPOWER_STOP"
		or event == "UNIT_SPELLCAST_INTERRUPTED" then
		if event == "UNIT_SPELLCAST_CHANNEL_STOP" then
			TRB.Functions.Class:SpellCast(event)
		elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
			TRB.Functions.Class:SpellCast(event, spellId, ...)
		elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_STOP" then
			-- Without these the end of a cast is only ever announced when it succeeds, so per-cast
			-- state a class module set at START stays set until the next successful cast.
			TRB.Functions.Class:SpellCast(event, spellId)
		end
		TRB.Functions.Character:ResetCastingSnapshotData()
		return
	elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" or event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_EMPOWER_START" then
		if event == "UNIT_SPELLCAST_CHANNEL_START" then
			local channelId = select(8, UnitChannelInfo("player"))
			if type(channelId) ~= "secret" then
				TRB.Functions.Class:SpellCast(event, channelId)
			else
				TRB.Functions.Class:SpellCast(event, 0) -- Pass a dummy value to wipe casting data
			end
		else
			TRB.Functions.Class:SpellCast(event, spellId)
		end
		return
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		TRB.Functions.Class:SpellCast(event, spellId, castGuid)
	elseif event == "UNIT_MODEL_CHANGED" then
		-- Some forms change the unit model. We can use this to detect loss or gain of a proc
		TRB.Functions.Class:SpellCast(event, 0)
	elseif event == "SPELL_UPDATE_ICON" then
		TRB.Functions.Class:SpellCast(event, spellId)
	end
end

local spellCastFrame = CreateFrame("Frame")
spellCastFrame:SetScript("OnEvent", SpellCastEvent)

---Registers all spell cast related events to begin tracking player spell casts, channels, and empowers
function TRB.Functions.SpellCast:EnableSpellCast()
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_DELAYED", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_UPDATE", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_START", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_STOP", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
	spellCastFrame:RegisterUnitEvent("UNIT_MODEL_CHANGED", "player")
	spellCastFrame:RegisterEvent("SPELL_UPDATE_ICON")
end

---Unregisters all spell cast related events to stop tracking player spell casts, channels, and empowers
function TRB.Functions.SpellCast:DisableSpellCast()
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_START")
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_STOP")
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_DELAYED")
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_START")
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_EMPOWER_START")
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_EMPOWER_STOP")
	spellCastFrame:UnregisterEvent("UNIT_SPELLCAST_INTERRUPTED")
	spellCastFrame:UnregisterEvent("UNIT_MODEL_CHANGED")
end

---@alias trbSpellCastType
---| '"UNIT_SPELLCAST_START"' # UNIT_SPELLCAST_START
---| '"UNIT_SPELLCAST_STOP"' # UNIT_SPELLCAST_STOP
---| '"UNIT_SPELLCAST_DELAYED"' # UNIT_SPELLCAST_DELAYED
---| '"UNIT_SPELLCAST_SUCCEEDED"' # UNIT_SPELLCAST_SUCCEEDED
---| '"UNIT_SPELLCAST_CHANNEL_START"' # UNIT_SPELLCAST_CHANNEL_START
---| '"UNIT_SPELLCAST_CHANNEL_STOP"' # UNIT_SPELLCAST_CHANNEL_STOP
---| '"UNIT_SPELLCAST_EMPOWER_START"' # UNIT_SPELLCAST_EMPOWER_START
---| '"UNIT_SPELLCAST_EMPOWER_STOP"' # UNIT_SPELLCAST_EMPOWER_STOP
---| '"UNIT_SPELLCAST_INTERRUPTED"' # UNIT_SPELLCAST_INTERRUPTED
---| '"UNIT_MODEL_CHANGED"' # UNIT_MODEL_CHANGED