-- Checks the time of the Live Restoration Druid's Incarnation: Tree of Life: cast, granted by Reforestation, or lengthened by it,
-- and that its Color Indicator is met for as long.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
local CAT, TREE = 1, 2
local world = { now = 1000, formId = nil, lacks = {} }
---@type table<string, any>
local met = {}

local function IsLiveDruid(ctx)
	return ctx.classId == 11 and not ctx.tocRel:find("^Flavors/")
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = IsLiveDruid(ctx) and 4 or 1, holdDeferredSetup = true })
	desktop.GetTime = function() return world.now end
	desktop.GetShapeshiftFormID = function() return world.formId end
end

function hooks.afterLoad(ctx)
	local TRB = ctx.TRB
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
	TRB.Functions.News.Init = function() end
	if not IsLiveDruid(ctx) then
		return
	end
	TRB.Classes.Talents.IsTalentActive = function(_, spell) return not world.lacks[spell.id] end
	local Color = TRB.Functions.Color
	local IsIndicatorPassCurrent = Color.IsIndicatorPassCurrent
	Color.IsIndicatorPassCurrent = function(self, sharedColors, conditions, ...)
		met = conditions
		return IsIndicatorPassCurrent(self, sharedColors, conditions, ...)
	end
end

function hooks.afterEvents(ctx)
	local TRB, stubs = ctx.TRB, ctx.stubs
	local errors = 0
	local function same(label, value, expected)
		local ok = value == expected
		errors = errors + (ok and 0 or 1)
		print((ok and "PASS " or "FAIL ") .. label .. (ok and "" or " (" .. tostring(value) .. " instead of " .. tostring(expected) .. ")"))
	end

	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_SETUP_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end
	same("The deferred setup finishes", TRB.Details.addonData.optionsPanelFinished, true)
	if not IsLiveDruid(ctx) then
		return errors
	end
	-- The login's render transition runs on the stubs' wall clock and would skip the draws.
	TRB.Functions.Bar.IsRenderTransitionActive = function() return false end

	local Class = TRB.Functions.Class
	local spells = TRB.Data.spellsData.spells
	local buff = TRB.Data.snapshotData.snapshots[spells.incarnationTreeOfLife.id].buff
	local whole, granted, extra, maxStacks = spells.incarnationTreeOfLife.duration, spells.reforestation.duration, spells.potentEnchantments.attributes.durationMod, spells.reforestation.maxStacks

	local function Tick(seconds)
		world.now = world.now + (seconds or 0.05)
		TRB.Data.snapshotData.attributes.isTracking = true
		Class:TriggerResourceBarUpdates()
	end
	local function Shift(formId)
		world.formId = formId
		stubs.fireEventWith("UPDATE_SHAPESHIFT_FORM")
		Tick()
	end
	local function Cast(spellId)
		stubs.fireEventWith("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spellId)
		Tick(0)
	end
	local function Left()
		return math.floor(buff:GetRemainingTime(world.now) + 0.5)
	end
	---A Swiftmend, with the event of its stack before or after it, or without one.
	local function Swiftmend(order)
		if order == "before" then
			stubs.fireEventWith("SPELL_UPDATE_COOLDOWN", spells.reforestation.buffId)
		end
		Cast(spells.swiftmend.castId)
		if order == "after" then
			stubs.fireEventWith("SPELL_UPDATE_COOLDOWN", spells.reforestation.buffId)
		end
		Tick()
	end
	local function Added(order, isClose)
		Tick(isClose and 0 or 1)
		local before = buff:GetRemainingTime(world.now)
		Swiftmend(order)
		return math.floor(buff:GetRemainingTime(world.now) - before + 0.5)
	end
	local function Stack()
		for i = 1, maxStacks do
			Swiftmend(i % 2 == 0 and "before" or "after")
			Tick(1)
		end
	end
	---Out of the form, and past the end of any Incarnation.
	local function Rest()
		Shift(nil)
		Tick(100)
	end

	world.lacks = { [spells.potentEnchantments.id] = true }
	Rest()
	same("No Incarnation runs", Left(), 0)
	Cast(spells.incarnationTreeOfLife.castId)
	Shift(TREE)
	same("A cast has its whole time", Left(), whole)
	same("and meets its indicator", met.incarnation, true)
	-- Without bar text that reads the time, only the bar's own update sees the end.
	Tick(whole)
	same("which ends with it", met.incarnation, false)
	Rest()

	Shift(TREE)
	same("The form without a cast is Reforestation's", Left(), granted)
	same("and meets the indicator", met.incarnation, true)
	Tick(4)
	Shift(CAT)
	Shift(TREE)
	same("Taking it again starts nothing over", Left(), granted - 4)
	Tick(granted)
	stubs.fireEventWith("UPDATE_SHAPESHIFT_FORM")
	same("nor does staying in it", Left(), 0)
	Rest()
	world.lacks = {}
	Shift(TREE)
	same("Potent Enchantments lengthens it", Left(), granted + extra)
	world.lacks = { [spells.potentEnchantments.id] = true }
	Rest()

	Stack()
	Cast(spells.incarnationTreeOfLife.castId)
	Shift(TREE)
	same("The Swiftmend that leaves no stack lengthens a running Incarnation", Added(), granted)
	same("once", Added(), 0)
	for i = 1, maxStacks do
		same("One that leaves a stack adds nothing, " .. i, Added(i % 2 == 0 and "before" or "after"), 0)
	end
	Rest()

	-- The form of a grant can come after its cast or before it.
	Swiftmend()
	Shift(TREE)
	same("A grant counts once when its form comes late", Left(), granted)
	Rest()
	Stack()
	Shift(TREE)
	Swiftmend()
	same("or early", Left(), granted)
	Rest()

	-- Incarnation's own form can come before its cast is reported.
	Stack()
	world.formId = TREE
	stubs.fireEventWith("UPDATE_SHAPESHIFT_FORM")
	Cast(spells.incarnationTreeOfLife.castId)
	same("A cast whose form comes first has its whole time", Left(), whole)
	same("and leaves the stacks alone", Added(), granted)
	Rest()

	Stack()
	world.formId = TREE
	stubs.fireEventWith("UPDATE_SHAPESHIFT_FORM")
	world.now = world.now + 0.02
	Cast(spells.incarnationTreeOfLife.castId)
	Tick(1)
	same("also when the form comes a frame earlier", Added(), granted)
	Rest()

	-- The stacks aren't known after a death.
	Class:ResetProcsOnDeath()
	Cast(spells.incarnationTreeOfLife.castId)
	stubs.fireEventWith("SPELL_UPDATE_COOLDOWN", spells.reforestation.buffId)
	world.now = world.now + 0.02
	same("Without known stacks, a stack a frame before its cast adds nothing", Added(nil, true), 0)
	Tick(1)
	same("Without known stacks, one that leaves a stack adds nothing", Added("after"), 0)
	same("and one that leaves none does", Added(), granted)
	Rest()

	world.lacks = { [spells.reforestation.id] = true }
	Shift(TREE)
	Swiftmend()
	same("Without the talent, nothing is granted", Left(), 0)
	return errors
end

return hooks
