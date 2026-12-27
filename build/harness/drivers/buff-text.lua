-- Checks that bar text showing a buff's time left or stacks keeps up with it while nothing else marks the text changed
-- (settings in harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}

-- What the stubbed APIs and the stubbed Cooldown Manager answer from. A tracked buff goes by one made-up spell.
local TRACKED_SPELL = 5
local world = { now = 5000, tracked = nil }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	-- Files alias these at load, so they are replaced before any file loads.
	desktop.GetTime = function() return world.now end
	desktop.GetTimePreciseSec = desktop.GetTime
	-- Brewmaster's and Evoker's ticks read these.
	desktop.UnitStagger = function() return 0 end
	desktop.UnitPartialPower = function() return 0 end
end

function hooks.afterLoad(ctx)
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
	ctx.TRB.Functions.News.Init = function() end
	local cdm = ctx.TRB.Functions.CooldownManager
	-- A Cooldown Manager that tracks everything as a Tracked Bar.
	cdm.ResolveTrackedSpellId = function() return TRACKED_SPELL end
	cdm.IsTracked = function() return true end
	cdm.HasTimer = function() return true end
	cdm.IsLive = function() return world.tracked ~= nil end
	cdm.Read = function(_, _, signal)
		local tracked = world.tracked
		if tracked == nil then
			return false
		elseif signal == cdm.Signal.APPLICATIONS then
			return true, tracked.stacks
		elseif signal == cdm.Signal.REMAINING then
			return true, tracked.endTime - world.now
		end
		return false
	end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local errors = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		if not ok then
			errors = errors + 1
		end
	end
	local function Drain(prefix)
		for i = 1, 20 do
			local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. prefix .. "_" .. i, ctx.addonName)
			if timerFailures == 0 then
				break
			end
		end
	end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	Drain("SETUP")

	local BarText, Character = TRB.Functions.BarText, TRB.Functions.Character
	local refreshes = 0
	local refreshBase = BarText.RefreshLookupDataBase
	BarText.RefreshLookupDataBase = function(...)
		refreshes = refreshes + 1
		return refreshBase(...)
	end

	---Runs the real update with nothing marked changed beforehand.
	---@param seconds number? # how much time passes first
	local function Update(seconds)
		world.now = world.now + (seconds or 0.05)
		TRB.Data.lookupDirty = false
		TRB.Functions.Class:TriggerResourceBarUpdates()
	end

	---Makes one variable all the bar text there is, and draws it.
	---@param variable string
	local function Show(variable)
		local entry = TRB.Functions.Settings:LoadDefaultOtherBarTextSettings("UIParent", "x", variable, "CENTER", 12, true)
		entry.text = "x=" .. variable
		Character:GetActiveSpecCache().settings.displayText.barText = { entry }
		TRB.Data.activeVariables = nil
		BarText:CreateBarTextFrames()
		TRB.Data.lookupDirty = true
		TRB.Functions.Class:TriggerResourceBarUpdates()
		Update()
	end
	---The number the text shows, or nil when it shows none.
	---@return number?
	local function Shown()
		local frame = TRB.Frames.textFrames[1]
		local text = frame ~= nil and frame.font ~= nil and frame.font:GetText() or ""
		return tonumber(string.match(text, "x=([%d.]+)$"))
	end

	---Draws what an event changed.
	local function Changed()
		TRB.Data.lookupDirty = true
		TRB.Functions.Class:TriggerResourceBarUpdates()
	end
	---Starts a buff as its event would, which marks the text changed.
	---@param entry TRB.Templates.BuffVariable
	---@param stacks integer
	local function Start(entry, stacks)
		-- An overlay turns a buff like this on; the Cooldown Manager only has its time.
		if entry.buff.alwaysSimple then
			entry.buff:InitializeCustomSimple(true)
			entry.buff.applications = stacks
			-- Some of them run out by the time their event wrote.
			entry.buff.attributes.endTime = world.now + 10
		end
		if entry.isTracked then
			world.tracked = { stacks = stacks, endTime = world.now + 10 }
		elseif not entry.buff.alwaysSimple then
			entry.buff:InitializeCustom(10, world.now, true, stacks)
		end
		Changed()
	end
	---@param entry TRB.Templates.BuffVariable
	local function End(entry)
		world.tracked = nil
		entry.buff:Reset()
		Changed()
		Update()
	end
	---@param entry TRB.Templates.BuffVariable
	---@param stacks integer
	local function SetStacks(entry, stacks)
		if entry.isTracked then
			world.tracked.stacks = stacks
		else
			entry.buff.applications = stacks
			-- Without a time of its own, only an event can change it.
			if entry.buff.alwaysSimple then
				Changed()
			end
		end
	end

	local runtime = TRB.Templates.Runtime.installed
	local shown = 0
	for _, specEntry in ipairs(Character:GetSpecRegistryEntriesOrdered()) do
		local active = runtime ~= nil and specEntry.classId == ctx.classId and runtime.specs[specEntry.specName] or nil
		if active ~= nil then
			local label = specEntry.compositeKey
			if TRB.Data.character.compositeKey ~= label then
				desktop.GetSpecialization = function() return specEntry.specId end
				desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
				stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
				Drain("SPEC")
			end
			check(label .. ": the specialization is live", TRB.Data.character.compositeKey == label)
			local variables = {}
			for _, entry in ipairs(active.buffVariables) do
				variables[#variables + 1] = entry
			end
			-- A secondary bar of a buff's stacks has a count that follows the buff too.
			local counts = active.spec.secondaryVariables
			if active.secondaryBuff ~= nil and counts ~= nil then
				variables[#variables + 1] = { variable = counts.values[1], buff = active.secondaryBuff, isStacks = true, isTracked = false }
			end
			-- Past the render transition the specialization's bars fade in with.
			world.now = world.now + 5
			for _, entry in ipairs(variables) do
				for _, inCombat in ipairs({ false, true }) do
					shown = shown + 1
					local place = label .. ": " .. entry.variable .. (inCombat and " in combat" or " out of combat")
					TRB.Data.character.inCombat = inCombat
					End(entry)
					Show(entry.variable)
					check(place .. " reads zero while the buff is down", Shown() == 0, Shown())
					Start(entry, 3)
					check(place .. " reads it as it starts", Shown() == (entry.isStacks and 3 or 10), Shown())
					Update(1)
					SetStacks(entry, 2)
					Update(1)
					check(place .. " keeps up with it", Shown() == (entry.isStacks and 2 or 8), Shown())
					if entry.isTracked then
						world.tracked = nil
					end
					if entry.buff.alwaysSimple then
						entry.buff:Reset()
						Changed()
					end
					Update(20)
					check(place .. " reads zero once it has run out", Shown() == 0, Shown())
				end
				-- Text that shows something else costs nothing while the buff counts down.
				TRB.Data.character.inCombat = false
				Show("$resourceMax")
				Start(entry, 3)
				Update()
				local before = refreshes
				Update()
				Update()
				local class = active.HasClassTimers
				if class == nil or not class() then
					check(label .. ": " .. entry.variable .. "'s buff refreshes no text that doesn't show it", refreshes == before, refreshes - before)
				end
				End(entry)
			end
		end
	end
	check("the class's buff text was checked", true)

	print(string.format("DRIVER buff-text: %d variables, %d failures", shown, errors))
	return errors
end

return hooks
