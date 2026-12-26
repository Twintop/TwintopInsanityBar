-- Checks that a tracked buff that is down is left alone, as if it were reset on every read (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local BUFF = 589

local hooks = {}
-- What the client answers, and what it calls secret.
local world = { now = 1000, aura = nil, secret = false }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	local G = desktop
	G.GetTime = function() return world.now end
	G.issecrettable = function(value) return world.secret and value ~= nil and value == world.aura end
	G.InCombatLockdown = function() return false end
	G.C_UnitAuras.GetPlayerAuraBySpellID = function() return world.aura end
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
	local SnapshotBuff = TRB.Classes.SnapshotBuff
	TRB.Data.snapshotData = TRB.Data.snapshotData or TRB.Classes.SnapshotData:New()

	---@param spell table
	---@param simple trbBuffSimpleMode?
	---@param onRequest boolean?
	---@return TRB.Classes.SnapshotBuff
	local function NewBuff(spell, simple, onRequest)
		return TRB.Classes.Snapshot:New(spell --[[@as TRB.Classes.SpellBase]], nil, simple, onRequest).buff
	end

	-- What leaving a buff alone saves: the resets of one that is down.
	local resets = 0
	local reset = SnapshotBuff.Reset
	local function CountReset(...)
		resets = resets + 1
		return reset(...)
	end
	---How many resets a run of reads costs.
	---@param read fun()
	---@param times integer
	---@return integer
	local function Resets(read, times)
		SnapshotBuff.Reset = CountReset
		resets = 0
		for _ = 1, times do
			world.now = world.now + 0.05
			read()
		end
		SnapshotBuff.Reset = reset
		return resets
	end
	local plain = NewBuff({ id = BUFF, duration = 5 })
	local function Read()
		plain:GetRemainingTime(world.now)
	end
	check("A buff that never was up is reset once", Resets(Read, 10) == 1 and Resets(Read, 10) == 0)
	check("The aura refresh leaves it alone too", Resets(function() plain:Refresh() end, 10) == 0)
	local always = NewBuff({ id = BUFF }, "always")
	local function RefreshAlways()
		always:Refresh()
	end
	check("One that is always durationless is reset once by the aura refresh too", Resets(RefreshAlways, 10) == 1 and Resets(RefreshAlways, 10) == 0)
	plain:InitializeCustom(1)
	check("One that is up isn't reset", Resets(Read, 10) == 0 and plain.isActive and plain.remaining > 0.4)
	check("One that ran out is, once", Resets(Read, 20) == 1 and not plain.isActive and plain.endTime == nil and plain.duration == 0)
	plain.attributes.count = 3
	check("So is one that is down with an attribute written to it", Resets(Read, 5) == 1 and next(plain.attributes) == nil)
	plain.attributes.count = 3
	check("And by the aura refresh", Resets(function() plain:Refresh() end, 5) == 1 and next(plain.attributes) == nil)
	Resets(Read, 1)
	plain:Refresh("SPELL_AURA_REMOVED_DOSE")
	local below = plain.applications
	check("A stack lost by a buff that is down is put right", below == -1 and Resets(Read, 5) == 1 and plain.applications == 0, below)
	plain:RequestRefresh(world.now + 60)
	check("A refresh asked of a buff that is down is dropped", Resets(Read, 5) == 1 and rawget(plain, "refreshRequested") == false)
	local onRequest = NewBuff({ id = BUFF, duration = 5 }, nil, true)
	onRequest:RequestRefresh(world.now + 60)
	Resets(function() onRequest:GetRemainingTime() end, 1)
	onRequest:Initialize()
	check("One asked for while setting up a buff that is down is dropped too", rawget(onRequest, "refreshRequested") == false)
	plain:Reset()
	plain.isCustom = true
	check("A buff marked as tracked by hand after a reset is one only until the next read", Resets(Read, 5) == 1 and plain.isCustom == false)
	local withProperty = NewBuff({ id = BUFF, duration = 5, customPropertyDefinitions = { TRB.Classes.BuffCustomProperty:New(1, "number", "absorb", 1) } })
	withProperty:GetRemainingTime()
	withProperty.customProperties.absorb = 40
	check("One with a custom property is reset on every read", Resets(function() withProperty:GetRemainingTime() end, 5) == 5
		and withProperty.customProperties.absorb == 0)

	-- The same calls on two buffs, one of which can't remember that it is down.
	local forgetful = {}
	---@param buff TRB.Classes.SnapshotBuff
	---@return TRB.Classes.SnapshotBuff
	local function Forget(buff)
		rawset(buff, "atRest", nil)
		return setmetatable(buff, forgetful) --[[@as TRB.Classes.SnapshotBuff]]
	end
	forgetful.__index = SnapshotBuff
	forgetful.__newindex = function(buff, key, value)
		if key ~= "atRest" then
			rawset(buff, key, value)
		end
	end

	---Everything a buff holds, as text.
	---@param buff table
	---@return string
	local function Describe(buff)
		local out = {}
		for key, value in pairs(buff) do
			if key == "attributes" or key == "customProperties" or key == "independentStacks" or key == "independentStackDurations" then
				local inner = {}
				for name, item in pairs(value) do
					inner[#inner + 1] = tostring(name) .. ":" .. tostring(item)
				end
				table.sort(inner)
				out[#out + 1] = key .. "={" .. table.concat(inner, ",") .. "}"
			elseif key ~= "atRest" and key ~= "parent" and key ~= "customPropertyDefinitions" then
				out[#out + 1] = key .. "=" .. tostring(value)
			end
		end
		table.sort(out)
		return table.concat(out, " ")
	end
	---The first field two buffs differ in.
	---@param left string
	---@param right string
	---@return string?
	local function Difference(left, right)
		local fields = {}
		for field in right:gmatch("%S+") do
			fields[field] = true
		end
		for field in left:gmatch("%S+") do
			if not fields[field] then
				return field
			end
		end
		return left ~= right and right or nil
	end

	local seed = 7
	---@param n integer
	---@return integer
	local function Random(n)
		seed = (seed * 16807) % 2147483647
		return seed % n + 1
	end
	---@return table?
	local function RandomAura()
		local kind = Random(6)
		if kind <= 2 then
			return nil
		end
		local duration = ({ 0, 1, 4, 8 })[Random(4)]
		return {
			spellId = Random(4) == 1 and BUFF + 1 or BUFF, auraInstanceID = Random(5), applications = Random(4) - 1, duration = duration,
			expirationTime = kind == 3 and 0 or kind == 4 and world.now - 1 or world.now + duration, points = { Random(50) },
		}
	end
	local events = { "SPELL_AURA_APPLIED", "SPELL_AURA_REFRESH", "SPELL_AURA_APPLIED_DOSE", "SPELL_AURA_REMOVED_DOSE", "SPELL_AURA_REMOVED",
		"SPELL_DISPEL", "SPELL_PERIODIC_ENERGIZE", "" }
	-- Each picks its arguments once and returns the call to make on either buff.
	local actions = {
		function()
			local now = world.now
			return function(buff) return buff:GetRemainingTime(now) end
		end,
		function() return function(buff) return buff:GetRemainingTime() end end,
		function()
			local leeway, force = Random(2) == 1, Random(2) == 1
			return function(buff) return buff:GetRemainingTime(nil, leeway, force) end
		end,
		function() return function(buff) return buff:Refresh() end end,
		function() return function(buff) return buff:Refresh() end end,
		function()
			local event = events[Random(#events)]
			local simple = Random(3) == 1
			return function(buff) return buff:Refresh(event, simple) end
		end,
		function()
			local aura = RandomAura()
			return function(buff) return buff:RefreshWithAuraData(aura) end
		end,
		function()
			local duration, start, stacks = Random(4), world.now - (Random(3) - 1) * 2, Random(3) == 1 and Random(3) or nil
			return function(buff) return buff:InitializeCustom(duration, start, stacks ~= nil, stacks) end
		end,
		function()
			local stacks = Random(2) == 1
			return function(buff) return buff:InitializeCustomSimple(stacks) end
		end,
		function()
			local duration = Random(4)
			return function(buff) return buff:AddTimeOrInitializeCustom(duration) end
		end,
		function()
			local duration, refresh, stacks = Random(4), Random(2) == 1, Random(3)
			return function(buff) return buff:AddStackOrInitializeCustom(duration, nil, refresh, stacks) end
		end,
		function()
			local keep = Random(3)
			return function(buff) return buff:RemoveStack(keep ~= 1 and keep == 2 or nil) end
		end,
		function()
			local attributes, force = ({ true, false })[Random(2)], Random(2) == 1
			return function(buff) return buff:Reset(attributes, force) end
		end,
		function()
			return function(buff)
				buff:Reset()
				buff.isCustom = true
			end
		end,
		function()
			local value = Random(3)
			return function(buff) buff.attributes.count = value end
		end,
		function()
			local value = Random(3)
			return function(buff)
				if buff.isActive then
					buff.applications = value
				end
			end
		end,
		function()
			local embargo = Random(2) == 1 and world.now + 1 or nil
			return function(buff) return buff:RequestRefresh(embargo) end
		end,
		function()
			local event = events[Random(#events)]
			return function(buff) return buff:Initialize(event) end
		end,
		function() return function(buff) return buff:EnterPauseMode() end end,
		function() return function(buff) return buff:ExitPauseMode() end end,
		function() return function(buff) return buff:UpdateTicks() end end,
		function()
			local value = Random(9)
			return function(buff)
				if #buff.customPropertyDefinitions > 0 then
					buff.customProperties.absorb = value
				end
			end
		end,
		function()
			local duration = Random(4)
			return function(buff) return buff:AddIndependentStack(duration) end
		end,
		function() return function(buff) return buff:UpdateIndependentStacks() end end,
		function() return function(buff) return buff:HandleProcChargeEvent() end end,
		function() return function(buff) return buff:RefreshProcCharges() end end,
		function()
			local showing = Random(2) == 1
			return function(buff) return buff:SetProcOverlay(showing) end
		end,
		function()
			local gain = Random(2) == 1
			return function(buff)
				if gain then
					return buff:ArmProcGain()
				end
				return buff:ArmProcSpend()
			end
		end,
		function()
			return function(buff)
				return buff:SyncCustomFromPlayerAura({ BUFF }, true)
			end
		end,
	}
	local ticking = { hasTicks = true, resourcePerTick = 3, tickRate = 0.7 }
	local property = { customPropertyDefinitions = { TRB.Classes.BuffCustomProperty:New(1, "number", "absorb", 2) } }
	for _, kind in ipairs({
		{ "An ordinary buff" },
		{ "A buff that is always simple", simple = "always" },
		{ "A buff that is sometimes simple", simple = "sometimes" },
		{ "A buff refreshed only when asked", onRequest = true },
		{ "A buff with ticks", fields = ticking },
		{ "A buff with a custom property", fields = property },
		{ "A buff that can pause", setup = function(buff) buff:SetPauseMaxDuration(3) end },
		{ "A buff whose stacks end on their own", setup = function(buff) buff:InitializeIndependentStacks(3) end },
		{ "A buff counted by its procs", setup = function(buff) buff:InitializeProcCharges() end },
	}) do
		---@return TRB.Classes.SnapshotBuff
		local function Make()
			local spell = { id = BUFF, duration = 3, maxStacks = 4 }
			for key, value in pairs(kind.fields or {}) do
				spell[key] = value
			end
			local buff = NewBuff(spell, kind.simple, kind.onRequest)
			if kind.setup ~= nil then
				kind.setup(buff)
			end
			return buff
		end
		local buff, reference = Make(), Forget(Make())
		local wrong, rested = nil, 0
		for step = 1, 6000 do
			if Random(2) == 1 then
				world.now = world.now + ({ 0.05, 0.05, 0.3, 2 })[Random(4)]
			end
			world.aura = RandomAura()
			world.secret = Random(8) == 1
			-- Mostly what a tick does, so that buffs come to rest between the other calls.
			local index = Random(3) == 1 and Random(#actions) or 1
			local act = actions[index]()
			if rawget(buff, "atRest") then
				rested = rested + 1
			end
			local ok, result, more = desktop.pcall(act, buff)
			local okToo, resultToo, moreToo = desktop.pcall(act, reference)
			local left, right = Describe(buff), Describe(reference)
			if ok ~= okToo or (ok and (result ~= resultToo or more ~= moreToo)) or left ~= right then
				wrong = string.format("step %d, action %d: %s / %s, %s", step, index, tostring(result), tostring(resultToo), tostring(Difference(left, right)))
				break
			end
		end
		world.aura, world.secret = nil, false
		check(kind[1] .. " is as it would be reset on every read", wrong == nil, wrong)
		if kind.simple ~= "always" and kind.fields ~= property then
			check(kind[1] .. " did come to rest", rested > 500, rested)
		end
	end
	return errors
end

return hooks
