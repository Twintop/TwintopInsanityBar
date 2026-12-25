-- Checks what the shared update tick runs and when, and that what it leaves alone had nothing to do (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local TICK = 0.05

local hooks = {}
-- What the client answers.
local world = { now = 1000, auras = {}, secretAura = {}, sounds = {} }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	local G = desktop
	G.UnitStagger = function() return 0 end
	G.UnitPartialPower = function() return 0 end
	G.GetTime = function() return world.now end
	G.GetTimePreciseSec = function() return world.now end
	G.C_UnitAuras.GetPlayerAuraBySpellID = function(id) return world.auras[id] end
	G.issecrettable = function(value) return value == world.secretAura end
	G.PlaySoundFile = function(sound) world.sounds[#world.sounds + 1] = sound end
end

-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local errors = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		if not ok then
			errors = errors + 1
		end
	end
	local function Drain(prefix)
		for i = 1, 20 do
			local _, timerFailures = ctx.stubs.fireEvents("TRB_DRAIN_" .. prefix .. "_" .. i, ctx.addonName)
			if timerFailures == 0 then
				break
			end
		end
	end
	ctx.stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	Drain("SETUP")
	local optionsFrame = desktop.CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame
	desktop.ColorPickerFrame:Hide()

	local functions = TRB.Functions
	local Class, Bar, BarVisibility = functions.Class, functions.Bar, functions.BarVisibility
	local Settings, AudioCues, Character = functions.Settings, functions.AudioCues, functions.Character

	---Puts a stand-in in place of one function.
	---@param owner table
	---@param name string
	---@param fn function
	local function Replace(owner, name, fn)
		owner[name] = fn
	end

	---Counts the calls of one function while another runs.
	---@param owner table
	---@param name string
	---@param fn fun()
	---@return integer calls
	local function CountCalls(owner, name, fn)
		local own, original = rawget(owner, name), owner[name]
		local calls = 0
		owner[name] = function(...)
			calls = calls + 1
			return original(...)
		end
		local ok, err = desktop.pcall(fn)
		owner[name] = own
		if not ok then
			check(name .. " is counted without an error", false, err)
		end
		return calls
	end

	-- The tick itself.
	local timerFrame = TRB.Frames.timerFrame
	local onUpdate = timerFrame:GetScript("OnUpdate")
	check("The tick has a script to run", onUpdate ~= nil)
	if onUpdate == nil then
		return errors
	end
	---Runs one frame of the client.
	---@param seconds number
	local function Frame(seconds)
		world.now = world.now + seconds
		onUpdate(timerFrame, seconds)
	end
	---@param seconds number
	---@return integer updates
	local function Updates(seconds)
		return CountCalls(Class, "TriggerResourceBarUpdates", function() Frame(seconds) end)
	end
	Frame(TICK)
	local short, second, third = Updates(TICK * 0.4), Updates(TICK * 0.4), Updates(TICK * 0.4)
	check("A tick runs on the frame that completes 0.05 seconds, and not before", short == 0 and second == 0 and third == 1,
		short .. " " .. second .. " " .. third)
	short, second = Updates(TICK * 0.8), Updates(TICK * 0.4)
	check("The next one counts from there", short == 0 and second == 1, short .. " " .. second)

	local trigger = Class.TriggerResourceBarUpdates
	Class.TriggerResourceBarUpdates = function() error("driver") end
	local ran = desktop.pcall(Frame, TICK)
	Class.TriggerResourceBarUpdates = trigger
	check("A tick that fails runs again on the next frame", not ran and Updates(TICK * 0.1) == 1)

	-- The latency refresh, against a count kept a frame at a time.
	local rate = TRB.Data.settings.core.dataRefreshRate
	local wrongFrame = nil
	local sinceTick, sinceCheck = 0, 0
	timerFrame.sinceLastUpdate, timerFrame.characterCheckSinceLastUpdate = 0, 0
	local seed = 7
	local function Random()
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647
	end
	for i = 1, 1500 do
		local seconds = 0.004 + Random() * 0.03
		sinceTick, sinceCheck = sinceTick + seconds, sinceCheck + seconds
		local expected = 0
		if sinceTick >= TICK then
			sinceTick = 0
			if sinceCheck >= rate then
				expected, sinceCheck = 1, 0
			end
		end
		if CountCalls(Character, "GetLatency", function() Frame(seconds) end) ~= expected then
			wrongFrame = wrongFrame or i
		end
	end
	check("Latency is read again on the first tick after each refresh interval", wrongFrame == nil, wrongFrame)

	-- What settings edited in place are recognized by.
	---The epochs the readers of one tick get, and how often the options window was looked at for them.
	---@return integer? first
	---@return boolean same
	---@return integer looks
	local function TickEpochs()
		local first, same = nil, true
		local trigger = Class.TriggerResourceBarUpdates
		Class.TriggerResourceBarUpdates = function(...)
			trigger(...)
			local epoch = TRB.Data.editEpoch
			first = epoch
			trigger(...)
			same = epoch ~= nil and TRB.Data.editEpoch == epoch
		end
		-- Bar text only draws, and so only asks, when something it shows may have changed.
		TRB.Data.lookupDirty = true
		local looks = CountCalls(Settings, "GetEditEpoch", function() Frame(TICK) end)
		Class.TriggerResourceBarUpdates = trigger
		return first, same, looks
	end
	local before = TickEpochs()
	local after, same, looks = TickEpochs()
	check("With the options closed, ticks agree nothing was edited", before ~= nil and before == after, tostring(before) .. " " .. tostring(after))
	check("A tick looks for open options once, whatever it updates", same and looks == 1, tostring(same) .. " " .. looks)
	check("What a tick found is dropped when it ends", TRB.Data.editEpoch == nil)
	desktop.ColorPickerFrame:Show()
	local open1, same1 = TickEpochs()
	local open2 = TickEpochs()
	check("With a color picker open, every tick reads edited settings again", open1 ~= after and open2 ~= open1 and same1)
	desktop.ColorPickerFrame:Hide()
	local closed1, closed2 = TickEpochs(), TickEpochs()
	check("The tick after it closes reads them once more", closed1 ~= open2 and closed2 == closed1)
	desktop.ColorPickerFrame:Show()
	check("Outside a tick, every read counts as an edit while it is open", Settings:GetEditEpoch() ~= Settings:GetEditEpoch())
	desktop.ColorPickerFrame:Hide()
	Settings:GetEditEpoch()

	-- The visibility pass.
	---@param force boolean?
	---@return integer passes
	local function Passes(force)
		return CountCalls(Class, "HideResourceBar", function() Bar:HideResourceBar(force) end)
	end
	local barGroups = TRB.Frames.barGroups --[[@as table<string, TRB.Classes.BarGroup>]]
	local settings = Class:GetActiveDisplaySettings()
	local visibility = settings.displayBar.primary
	local primary = barGroups.primary
	check("There is a resource bar to hide", visibility ~= nil and primary ~= nil)
	if visibility == nil or primary == nil then
		return errors
	end
	visibility.neverShow, visibility.alwaysShow = false, false
	for key in pairs(visibility.conditions) do
		visibility.conditions[key] = false
	end
	for key in pairs(visibility.hideConditions or {}) do
		visibility.hideConditions[key] = false
	end
	visibility.conditions.inCombat = true
	visibility.resourceConditionType = "none"
	visibility.activeAlpha, visibility.inactiveAlpha, visibility.fadeDelay, visibility.fadeDuration = 100, 0, 0, 0
	TRB.Data.character.inCombat = true
	Bar:EndRenderTransition("driver")
	---Settles visibility, so the next pass has nothing left to do.
	local function Rest()
		BarVisibility:MarkDirty()
		for _ = 1, 3 do
			Bar:HideResourceBar()
		end
	end
	Rest()
	check("A bar shown in combat is on screen", primary.isVisible and primary.currentAlpha == 1, tostring(primary.currentAlpha))
	check("With nothing changed, the visibility pass isn't asked again", Passes() == 0 and Passes() == 0)
	TRB.Data.character.inCombat = false
	BarVisibility:MarkDirty()
	check("A change runs it on the next tick", Passes() == 1 and primary.currentAlpha == 0, tostring(primary.currentAlpha))
	check("And then not again", Passes() == 0)
	BarVisibility:MarkCurveDirty()
	check("A value change runs it once", Passes() == 1 and Passes() == 0)
	check("A forced pass always runs, and the next tick looks again", Passes(true) == 1 and Passes(true) == 1 and Passes() == 1 and Passes() == 0)
	-- What a class does while its bars aren't built yet.
	local hideResourceBar = Class.HideResourceBar
	local tries = 0
	Replace(Class, "HideResourceBar", function() tries = tries + 1 end)
	BarVisibility:MarkDirty()
	Bar:HideResourceBar()
	Bar:HideResourceBar()
	local triesDirty = tries
	Class.HideResourceBar = hideResourceBar
	Rest()
	Replace(Class, "HideResourceBar", function() tries = tries + 1 end)
	BarVisibility:MarkCurveDirty()
	Bar:HideResourceBar()
	Bar:HideResourceBar()
	Class.HideResourceBar = hideResourceBar
	check("A change or a value a pass couldn't apply is tried again", triesDirty == 2 and tries == 4 and Passes() == 1 and Passes() == 0, triesDirty .. " " .. tries)

	visibility.fadeDuration = 0.5
	TRB.Data.character.inCombat = true
	Rest()
	TRB.Data.character.inCombat = false
	BarVisibility:MarkDirty()
	Passes()
	local fadeTicks, stuck, last = 0, false, primary.currentAlpha
	for _ = 1, 40 do
		world.now = world.now + TICK
		if Passes() == 0 then
			break
		end
		fadeTicks = fadeTicks + 1
		stuck = stuck or primary.currentAlpha >= last
		last = primary.currentAlpha
	end
	check("A fade runs it every tick until the bar is gone", fadeTicks >= 9 and fadeTicks <= 12 and not stuck and primary.currentAlpha == 0,
		fadeTicks .. " " .. tostring(primary.currentAlpha))
	check("And then not again after a fade", Passes() == 0)
	visibility.fadeDuration = 0
	TRB.Data.character.inCombat = true
	Rest()

	local queued = {}
	local timerAfter = desktop.C_Timer.After
	Replace(desktop.C_Timer, "After", function(_, fn) queued[#queued + 1] = fn end)
	Bar:QueueRenderTransition("driver", 1)
	primary:Show()
	Bar:HideResourceBar()
	check("A render transition hides the bars again on every tick", not primary.isVisible)
	primary:Show()
	Bar:HideResourceBar()
	check("Until it ends", not primary.isVisible)
	Bar:EndRenderTransition("driver")
	check("And its end shows them", primary.isVisible and primary.currentAlpha == 1)
	desktop.C_Timer.After = timerAfter
	Rest()

	local isShowingAllBars = functions.EditMode.IsShowingAllBars
	functions.EditMode.IsShowingAllBars = function() return true end
	BarVisibility:InvalidateAppliedState()
	local shown = CountCalls(BarVisibility, "ProcessBars", function()
		Bar:HideResourceBar()
		Bar:HideResourceBar()
	end)
	check("Edit Mode and Preview Mode place their bars every tick", shown == 2, shown)
	functions.EditMode.IsShowingAllBars = isShowingAllBars
	BarVisibility:InvalidateAppliedState()
	check("Leaving them runs the character's own pass", Passes() == 1 and Passes() == 0)
	-- Both rebuild the bars on the way in, which can ask for a pass before anything is marked.
	---@param owner table
	---@param name string # What asks for the pass
	---@param enter fun()
	---@return integer passes # That placed every bar
	local function PassesOnTheWay(owner, name, enter)
		Rest()
		local original = owner[name]
		local passes = 0
		owner[name] = function()
			passes = passes + CountCalls(BarVisibility, "ProcessBars", function() Bar:HideResourceBar() end)
		end
		enter()
		owner[name] = original
		return passes
	end
	local toPreview = PassesOnTheWay(Bar, "ApplyBarGroupsLayout", function() functions.Preview:SetActive(true) end)
	functions.Preview:SetActive(false)
	local isInEditMode = functions.EditMode.IsInEditMode
	local toEditMode = PassesOnTheWay(functions.BarText, "CreateBarTextFrames", function()
		functions.EditMode.IsInEditMode = function() return true end
		functions.EditMode:OnEditModeEnter()
	end)
	functions.EditMode.IsInEditMode = isInEditMode
	functions.EditMode:OnEditModeExit()
	check("A pass asked for while either opens already places every bar", toPreview == 1 and toEditMode == 1, toPreview .. " " .. toEditMode)
	Rest()

	local specSupported = TRB.Data.specSupported
	TRB.Data.specSupported = false
	BarVisibility:MarkDirty()
	Bar:HideResourceBar()
	primary:Show()
	Bar:HideResourceBar()
	check("A specialization turned off has its bars hidden on every tick", not primary.isVisible)
	TRB.Data.specSupported = specSupported
	Rest()

	-- The specialization whose custom bars are drawn.
	local character = TRB.Data.character
	local otherKey = Character:GetCompositeKeyFromIds(character.classId, character.specId + 1) or "driver_other"
	local getCompositeKeyFromIds = Character.GetCompositeKeyFromIds
	Character.GetCompositeKeyFromIds = function(self, classId, specId)
		return specId == character.specId + 1 and otherKey or getCompositeKeyFromIds(self, classId, specId)
	end
	local getDisplayKey = Class.GetActiveDisplayCompositeKey
	---@param displayed string? # What the character's form shows
	---@param allBars boolean
	---@return string drawn
	local function Drawn(displayed, allBars)
		Class.GetActiveDisplayCompositeKey = function() return displayed end
		functions.EditMode.IsShowingAllBars = function() return allBars end
		local own = functions.CustomBars:IsDisplayedSpec(character.classId, character.specId)
		local other = functions.CustomBars:IsDisplayedSpec(character.classId, character.specId + 1)
		return (own and "own" or "") .. (other and "other" or "")
	end
	check("Custom bars are the character's own specialization's", Drawn(character.compositeKey, false) == "own" and Drawn(nil, false) == "own")
	check("Or the one its form shows", Drawn(otherKey, false) == "other")
	check("But its own again while every bar is placed", Drawn(otherKey, true) == "own" and Drawn(character.compositeKey, true) == "own")
	Class.GetActiveDisplayCompositeKey, functions.EditMode.IsShowingAllBars = getDisplayKey, isShowingAllBars
	Character.GetCompositeKeyFromIds = getCompositeKeyFromIds

	-- Counter cues, against a twin that judges every update.
	local compositeKey = character.compositeKey
	local definition = AudioCues:GetDefinition(compositeKey)
	local registered = TRB.Data.audioCueRegistry[compositeKey]
	local sources = {
		{ id = "driverAtLeast", compare = "atLeast" },
		{ id = "driverAtMost", compare = "atMost" },
		{ id = "driverExact", compare = "exact" },
	}
	AudioCues:Register(compositeKey, { builtIns = definition.builtIns, counters = sources })
	local function NewAudioSettings()
		local audio = {}
		for _, source in ipairs(sources) do
			for i = 1, 3 do
				local id = source.id .. i
				audio[id] = { id = id, kind = "counter", source = source.id, enabled = i ~= 2, sound = id, soundName = id,
					configuration = { thresholdValue = i * 2, playOnDrop = i == 3, playOutOfCombat = i ~= 1 } }
			end
		end
		return { audio = audio }
	end
	local resolveSound = functions.LibSharedMedia.ResolveSound
	functions.LibSharedMedia.ResolveSound = function(_, _, sound) return sound end
	local profiles = { NewAudioSettings(), NewAudioSettings() }
	profiles[2].audio.driverAtLeast1.configuration.thresholdValue = 5
	local held, twin = { audio = {} }, { audio = {} }
	---@param snapshotData table
	---@param profile table
	---@param sourceId string
	---@param value integer
	---@return string sounds
	local function Update(snapshotData, profile, sourceId, value)
		world.sounds = {}
		AudioCues:UpdateCounter(profile, snapshotData, sourceId, value)
		return table.concat(world.sounds, ",")
	end
	local function Latches(snapshotData)
		local out = {}
		for id, latched in pairs(snapshotData.audio.latches or {}) do
			out[#out + 1] = id .. "=" .. tostring(latched)
		end
		table.sort(out)
		return table.concat(out, ",")
	end
	local values = { driverAtLeast = 0, driverAtMost = 0, driverExact = 0 }
	local profile, difference, played = profiles[1], nil, 0
	for i = 1, 6000 do
		local roll = Random()
		if roll < 0.02 then
			local cue = profile.audio[sources[math.floor(Random() * 3) + 1].id .. (math.floor(Random() * 3) + 1)]
			if cue ~= nil then
				if Random() < 0.5 then
					cue.enabled = not cue.enabled
				else
					cue.configuration.thresholdValue = math.floor(Random() * 7)
				end
				AudioCues:InvalidateCache(profile)
			end
		elseif roll < 0.03 then
			AudioCues:ResetAllLatches(held)
			AudioCues:ResetAllLatches(twin)
		elseif roll < 0.04 then
			AudioCues:BaselineAllLatches(held)
			AudioCues:BaselineAllLatches(twin)
		elseif roll < 0.05 then
			profile = profiles[profile == profiles[1] and 2 or 1]
		elseif roll < 0.08 then
			TRB.Data.character.inCombat = not TRB.Data.character.inCombat
		end
		for _, source in ipairs(sources) do
			if Random() < 0.3 then
				values[source.id] = math.floor(Random() * 7)
			end
			twin.audio.counterCues = nil
			local heldSounds, twinSounds = Update(held, profile, source.id, values[source.id]), Update(twin, profile, source.id, values[source.id])
			played = played + (twinSounds ~= "" and 1 or 0)
			if heldSounds ~= twinSounds or Latches(held) ~= Latches(twin) then
				difference = difference or (i .. ": " .. heldSounds .. " / " .. twinSounds)
			end
		end
	end
	check("A counter left alone at an unchanged value plays what one judged on every tick does", difference == nil and played > 300, difference or played)
	TRB.Data.character.inCombat = true
	Update(held, profile, "driverAtLeast", 3)
	local judged = CountCalls(AudioCues, "GetCounterSource", function() Update(held, profile, "driverAtLeast", 3) end)
	check("A counter whose value and cues are the same isn't judged again", judged == 0, judged)
	functions.LibSharedMedia.ResolveSound = resolveSound
	TRB.Data.audioCueRegistry[compositeKey] = registered

	-- Buff Alerts, on a specialization with and without one.
	local rawSettings = Character:GetActiveRawSpecSettings()
	check("The specialization has saved settings", rawSettings ~= nil and rawSettings.audio ~= nil)
	if rawSettings ~= nil and rawSettings.audio ~= nil then
		local savedAudio = rawSettings.audio
		rawSettings.audio = {}
		AudioCues:InvalidateCache()
		AudioCues:InvalidateCache(rawSettings)
		local state = false
		local readCondition = functions.CooldownManager.ReadCondition
		functions.CooldownManager.ReadCondition = function() return state end
		local function Alert()
			world.sounds = {}
			AudioCues:UpdateBuffCues(TRB.Data.snapshotData)
			return #world.sounds
		end
		local idle = CountCalls(Character, "GetActiveRawSpecSettings", Alert)
		check("With no Buff Alert anywhere, a tick doesn't look for one", idle == 0, idle)
		rawSettings.audio.driverAlert = { id = "driverAlert", kind = "buff", enabled = true, sound = "alert", soundName = "alert",
			configuration = { conditions = { { source = "cdm" } } } }
		AudioCues:InvalidateCache(rawSettings)
		Alert()
		state = true
		check("A Buff Alert added later plays when its buff starts, once", Alert() == 1 and Alert() == 0)
		rawSettings.audio.driverAlert.enabled = false
		AudioCues:InvalidateCache(rawSettings)
		idle = CountCalls(Character, "GetActiveRawSpecSettings", Alert)
		check("And turning the last one off stops the looking", idle == 0, idle)
		functions.CooldownManager.ReadCondition = readCondition
		rawSettings.audio = savedAudio
		AudioCues:InvalidateCache()
		AudioCues:InvalidateCache(rawSettings)
	end

	-- Tracked buffs read again after an aura event.
	local AURA = 424242
	---@param simpleBuff string?
	---@return TRB.Classes.SnapshotBuff
	local function NewBuff(simpleBuff)
		return TRB.Classes.Snapshot:New({ id = AURA } --[[@as any]], nil, simpleBuff --[[@as any]]).buff
	end
	local function Aura(remaining, stacks)
		return { spellId = AURA, auraInstanceID = 77, applications = stacks, duration = remaining > 0 and 10 or 0,
			expirationTime = remaining > 0 and world.now + remaining or 0, points = {} }
	end
	local buff = NewBuff()
	world.auras[AURA] = Aura(6, 3)
	buff:Refresh()
	check("An aura that is up is copied", buff.isActive and buff.applications == 3 and math.abs(buff.remaining - 6) < 0.001, buff.remaining)
	world.auras[AURA] = world.secretAura
	buff:Refresh()
	check("One that can't be read leaves the buff as it was", buff.isActive and buff.applications == 3 and buff.endTime ~= nil)
	world.auras[AURA] = nil
	local resets = CountCalls(buff, "Reset", function() buff:Refresh() end)
	check("One that is gone clears it, once", not buff.isActive and buff.applications == 0 and buff.endTime == nil and buff.auraInstanceId == nil and resets == 1, resets)
	world.auras[AURA] = Aura(-1, 2)
	buff:Refresh()
	check("One without a time isn't a timed buff", not buff.isActive)
	local simple = NewBuff("always")
	simple:Refresh()
	check("But is up for a buff tracked without one", simple.isActive)
	world.auras[AURA] = nil
	simple:Refresh()
	check("Until it is gone", not simple.isActive)

	world.auras[AURA] = Aura(6, 1)
	buff:Refresh()
	buff:SetPauseMaxDuration(20)
	buff:EnterPauseMode()
	world.auras[AURA] = nil
	world.now = world.now + 8
	buff:Refresh()
	check("A paused buff outlives its aura", buff.isPaused and buff.isActive and math.abs(buff.remaining - 6) < 0.001, buff.remaining)
	world.now = world.now + 30
	buff:Refresh()
	check("Until its pause runs out", not buff.isPaused and not buff.isActive)

	queued = {}
	Replace(desktop.C_Timer, "After", function(_, fn) queued[#queued + 1] = fn end)
	local snapshotData = TRB.Data.snapshotData
	local refreshes = CountCalls(snapshotData, "RefreshAllBuffs", function()
		functions.Aura:RequestPlayerBuffRefresh()
		functions.Aura:RequestPlayerBuffRefresh()
	end)
	check("Aura events in the same moment queue one read", refreshes == 0 and #queued == 1, refreshes .. " " .. #queued)
	TRB.Data.lookupDirty = false
	local costs = CountCalls(snapshotData.casting, "RefreshCost", function()
		refreshes = CountCalls(snapshotData, "RefreshAllBuffs", function() queued[1]() end)
	end)
	check("Which reads every buff and the cast's cost once, and has the text drawn", refreshes == 1 and costs == 1 and TRB.Data.lookupDirty == true, refreshes .. " " .. costs)
	functions.Aura:RequestPlayerBuffRefresh()
	check("And the next event queues another", #queued == 2, #queued)
	queued[2]()
	desktop.C_Timer.After = timerAfter
	return errors
end

return hooks
