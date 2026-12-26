-- Checks which frames of a cast bar have work to do, and that nothing due between two ticks waits for the next one
-- (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local TICK = 0.05

local hooks = {}
-- Widget setters and glow calls made while watching.
local watch = { on = false, writes = 0, last = nil }
-- What the client answers: a cast per unit, and whether it hands out timers.
local world = { now = 1000, casts = {}, timers = true, vehicle = false }

local function CountWrite(name)
	if watch.on then
		watch.writes, watch.last = watch.writes + 1, name
	end
end

local function NewTimer()
	return setmetatable({}, { __index = function() return function() end end })
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	local G = desktop
	G.UnitStagger = function() return 0 end
	G.UnitPartialPower = function() return 0 end
	G.GetTime = function() return world.now end
	G.GetTimePreciseSec = function() return world.now end
	G.UnitExists = function(unit) return unit == "player" or unit == "pet" end
	G.UnitInVehicle = function() return world.vehicle end
	G.UnitCastingInfo = function(unit)
		local cast = world.casts[unit]
		if cast ~= nil and not cast.channel then
			return "Cast", "Cast", 136000, cast.startTime * 1000, cast.endTime * 1000, cast.craft == true, "cast", cast.shield == true, cast.id
		end
	end
	G.UnitChannelInfo = function(unit)
		local cast = world.casts[unit]
		if cast ~= nil and cast.channel then
			return "Cast", "Cast", 136000, cast.startTime * 1000, cast.endTime * 1000, false, cast.shield == true, cast.id, cast.stages ~= nil, cast.stages or 0
		end
	end
	local function Timer(unit)
		return world.timers and world.casts[unit] ~= nil and NewTimer() or nil
	end
	G.UnitCastingDuration, G.UnitChannelDuration, G.UnitEmpoweredChannelDuration = Timer, Timer, Timer
	G.C_DurationUtil = { CreateDuration = function() return world.timers and NewTimer() or nil end }
	G.GetUnitEmpowerStageDuration = function() return 500 end
	G.GetUnitEmpowerHoldAtMaxTime = function() return 1000 end
	G.C_TradeSkillUI = { CraftRecipe = function() end }
	local meta = getmetatable(G.CreateFrame("Frame"))
	local index = meta.__index
	meta.__index = function(self, key)
		if watch.on and type(key) == "string" and key:find("^Set") ~= nil then
			CountWrite(key)
		end
		return index(self, key)
	end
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
	ctx.stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = ctx.stubs.fireEvents("TRB_DRAIN_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end
	local customGlow = TRB.Details.addonData.libs.CustomGlow
	for _, name in ipairs({ "PixelGlow_Start", "PixelGlow_Stop", "AutoCastGlow_Start", "AutoCastGlow_Stop", "ButtonGlow_Start", "ButtonGlow_Stop",
		"ProcGlow_Start", "ProcGlow_Stop" }) do
		customGlow[name] = function() CountWrite(name) end
	end
	local optionsFrame = desktop.CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame
	desktop.ColorPickerFrame:Hide()

	local Bar, Color = TRB.Functions.Bar, TRB.Functions.Color
	local resolved = TRB.Data.resolvedIndicators
	local colorCache = TRB.Data.cache.colors
	local settings = TRB.Functions.Class:GetActiveDisplaySettings()
	local paints = 0
	local paintSharedNode = Bar.PaintSharedNode
	Bar.PaintSharedNode = function(...)
		paints = paints + 1
		return paintSharedNode(...)
	end
	local FILL, BORDER, SHIELDED, BACKGROUND, CLAIMED = "FF111111", "FF222222", "FF333333", "80444444", "FF555555"
	local CHANNEL, UNINTERRUPTIBLE = "FF666666", "FF777777"

	---@param renderer TRB.Functions.CastbarRenderer
	---@param who string # The bar's owner, for the labels
	local function Run(renderer, who)
		local unit, barKey = renderer.unit, renderer.barKey
		local group, node = renderer:GetGroup(), renderer:GetNode()
		check(who .. " has a cast bar", group ~= nil and node ~= nil)
		if group == nil or node == nil then
			return
		end
		local barSettings, colors, visibility = settings.bars[barKey], settings.colors.bars[barKey], settings.displayBar[barKey]
		visibility.neverShow, visibility.alwaysShow = false, false
		visibility.conditions = { casting = true, channeling = true, empowered = true }
		visibility.hideConditions = { inVehicle = true }
		visibility.activeAlpha, visibility.inactiveAlpha, visibility.fadeDelay, visibility.fadeDuration = 100, 0, 0, 0
		barSettings.empowerSegmentedFill, barSettings.mergeTradeskill, barSettings.targetClassColor = false, true, false
		colors.bar.color, colors.border.color, colors.background.color = FILL, BORDER, BACKGROUND
		colors.uninterruptibleBorder = { color = SHIELDED }
		-- One fill for every kind of cast, so that only the border tells an uninterruptible one apart.
		colors.uninterruptible, colors.channel = { color = FILL }, { color = FILL }
		if barSettings.uninterruptibleShield ~= nil then
			barSettings.uninterruptibleShield.mode = "hide"
		end
		renderer.IsAvailable = function() return true end
		renderer:SyncEnabledState(settings)

		-- Every full frame asks for the model; one that returns at once doesn't.
		local fullFrames = 0
		local getModel = renderer.GetModel
		renderer.GetModel = function(self)
			fullFrames = fullFrames + 1
			return getModel(self)
		end
		---@param seconds number
		---@return integer writes
		---@return boolean full # Whether the frame did more than count toward the next tick
		local function Frame(seconds)
			world.now = world.now + seconds
			watch.on, watch.writes, watch.last, fullFrames = true, 0, nil, 0
			renderer:OnFrameUpdate(seconds)
			watch.on = false
			return watch.writes, fullFrames > 0
		end
		---Runs a tick, so that the next frames fall between it and the one after.
		local function ToTick()
			Frame(TICK)
		end
		---Moves the clock to a moment, a few frames after a tick, and runs the frame that finds it there.
		---@param moment number
		local function BetweenTicksAt(moment)
			world.now = moment - TICK * 1.2
			ToTick()
			Frame(TICK / 10)
			Frame(TICK / 10)
		end
		local function Start(cast, event)
			cast.id, cast.startTime = cast.id or 589, world.now
			cast.endTime = world.now + (cast.length or 4)
			world.casts[unit] = cast
			renderer:OnSpellCastEvent(event or (cast.stages ~= nil and "UNIT_SPELLCAST_EMPOWER_START")
				or (cast.channel and "UNIT_SPELLCAST_CHANNEL_START" or "UNIT_SPELLCAST_START"), cast.id)
		end
		local function Stop(event)
			world.casts[unit] = nil
			renderer:OnSpellCastEvent(event or "UNIT_SPELLCAST_STOP", 589)
		end
		local function Shown()
			return group.isVisible == true and group.currentAlpha == 1
		end
		local function Source(kind, key)
			local cached = colorCache[kind][key]
			return cached ~= nil and cached.source or nil
		end
		local function BorderColor()
			return Source("border", node.borderKey)
		end
		local function FillColor()
			return Source("bar", node.resourceKey)
		end
		local function EndTransition()
			for _ = 1, 20 do
				if not Bar:IsRenderTransitionActive() then
					break
				end
				ctx.stubs.fireEvents("TRB_TRANSITION", ctx.addonName)
			end
		end

		resolved[barKey] = resolved[barKey] or {}
		---Has a Color Indicator claim the border, or give it back.
		---@param color string?
		local function Claim(color)
			resolved[barKey].border = color
			Color:MarkPaintStale()
		end

		---Checks that a tick, and the frames up to the next one, have nothing to write.
		---@param label string
		local function Rests(label)
			ToTick()
			ToTick()
			local writes, last, full, fullBetween = 0, nil, false, 0
			for _ = 1, 4 do
				local count, wasFull = Frame(TICK / 5)
				writes, last = writes + count, last or watch.last
				fullBetween = fullBetween + (wasFull and 1 or 0)
			end
			check(who .. " " .. label .. " has nothing to do between ticks", writes == 0 and fullBetween == 0, writes .. " " .. fullBetween .. " " .. tostring(last))
			paints = 0
			writes, full = Frame(TICK / 4)
			check(who .. " " .. label .. " is looked at again on the next tick", full)
			check(who .. " " .. label .. " then writes nothing", writes == 0, writes .. " " .. tostring(watch.last))
			check(who .. " " .. label .. " isn't painted again", paints == 0, paints)
		end
		---Checks that a change shows on the first frame after it, although no tick is due.
		---@param label string
		---@param change fun()
		---@param shows fun(): boolean
		local function ShowsAtOnce(label, change, shows)
			ToTick()
			Frame(TICK / 10)
			change()
			local _, full = Frame(TICK / 10)
			check(who .. " " .. label .. " shows on the next frame", full and shows(), tostring(full) .. " " .. tostring(shows()))
		end
		---Checks that a change shows on the next tick, and is then drawn once.
		---@param label string
		---@param change fun()
		---@param shows fun(): boolean
		---@param isHidden boolean? # Whether it leaves the bar hidden, which each tick makes sure of
		local function ShowsOnTick(label, change, shows, isHidden)
			ToTick()
			ToTick()
			change()
			local _, full = Frame(TICK)
			check(who .. " " .. label .. " shows on the next tick", full and shows(), tostring(full) .. " " .. tostring(shows()))
			if not isHidden then
				local writes = Frame(TICK)
				check(who .. " " .. label .. " is drawn once", writes == 0, writes .. " " .. tostring(watch.last))
			end
		end

		-- A cast, from its start to its end.
		Start({ length = 60 })
		check(who .. "'s cast is on screen", Shown() and BorderColor() == BORDER)
		Rests("mid-cast")

		ShowsOnTick("border claimed by an indicator", function() Claim(CLAIMED) end, function() return BorderColor() == CLAIMED end)
		ShowsOnTick("border given back", function() Claim(nil) end, function() return BorderColor() == BORDER end)
		ShowsOnTick("border painted over by something else", function() node:SetBorderColor(CLAIMED) end, function() return BorderColor() == BORDER end)
		ShowsOnTick("background painted over by something else", function() node:SetBackgroundColorFromString(CLAIMED) end,
			function() return Source("backdrop", node.backgroundKey) == BACKGROUND end)
		ToTick()
		desktop.ColorPickerFrame:Show()
		colors.border.color = CLAIMED
		TRB.Functions.Class:TriggerResourceBarUpdates()
		Frame(TICK)
		check(who .. " border edited in the options shows on the next tick", BorderColor() == CLAIMED)
		colors.border.color = BORDER
		desktop.ColorPickerFrame:Hide()
		TRB.Functions.Class:TriggerResourceBarUpdates()
		Frame(TICK)
		check(who .. " border put back in the options shows on the next tick", BorderColor() == BORDER)

		ShowsAtOnce("bar hidden by something else", function() group:Hide() end, Shown)
		ShowsAtOnce("node hidden by something else", function() node:Hide() end, function() return node.isVisible ~= false and Shown() end)
		ShowsAtOnce("bar faded by something else", function() group:SetAlpha(0) end, Shown)
		Rests("once shown again")

		-- Casts that can't be interrupted, chained over one that can.
		Start({ length = 60, shield = true })
		check(who .. "'s uninterruptible cast has its border at once", BorderColor() == SHIELDED)
		Rests("in an uninterruptible cast")
		Start({ length = 60 })
		check(who .. "'s next cast has its own border back at once", BorderColor() == BORDER)
		Start({ length = 60, shield = true })
		Claim(CLAIMED)
		Frame(TICK)
		check(who .. "'s indicator wins over an uninterruptible cast's border", BorderColor() == CLAIMED)
		Claim(nil)
		Frame(TICK)
		check(who .. "'s uninterruptible border comes back after it", BorderColor() == SHIELDED)

		-- Things that hide a cast's bar, each read on the tick.
		Start({ length = 60 })
		ShowsOnTick("cast in a vehicle", function() world.vehicle = true end, function() return not group.isVisible end, true)
		ShowsOnTick("cast out of the vehicle", function() world.vehicle = false end, Shown)
		visibility.neverShow = true
		ToTick()
		check(who .. "'s bar set to Never Show ends its cast", not group.isVisible and not renderer.isRunning)
		visibility.neverShow = false

		-- A stop that never arrives.
		Start({ length = 1 })
		local model = getModel(renderer) --[[@as TRB.Classes.Castbar]]
		for _ = 1, 22 do
			Frame(TICK)
		end
		check(who .. "'s cast stays up a moment past its end", Shown() and world.now > model.endTime)
		local gone = model.endTime + 0.25
		BetweenTicksAt(gone - 0.001)
		check(who .. "'s cast whose stop never came is up until then", model:IsActive() and Shown())
		BetweenTicksAt(gone + 0.001)
		check(who .. "'s cast whose stop never came ends without waiting for a tick", not model:IsActive() and not group.isVisible)

		-- A cast that starts while the last one's frame is still at rest.
		Start({ length = 60 })
		ToTick()
		Stop()
		check(who .. "'s stopped cast is gone at once", not group.isVisible and not renderer.isRunning)
		Start({ length = 60, channel = true, shield = true })
		check(who .. "'s channel after it is on screen at once", Shown() and BorderColor() == SHIELDED)
		Rests("mid-channel")
		-- Cut short between two ticks, to an end already past, and never told to stop.
		for _ = 1, 10 do
			ToTick()
		end
		Frame(TICK / 10)
		world.casts[unit].endTime = world.now - 0.249
		renderer:OnSpellCastEvent("UNIT_SPELLCAST_CHANNEL_UPDATE", 589)
		Frame(TICK / 10)
		check(who .. "'s channel cut short ends without waiting for a tick", not model:IsActive() and not group.isVisible)
		world.casts[unit] = nil

		-- With no timer to bind, every frame moves the fill.
		world.timers = false
		Start({ length = 60 })
		ToTick()
		Frame(TICK / 10)
		local writes, full = Frame(TICK / 10)
		check(who .. "'s cast without a timer fills on every frame", full and writes == 1, tostring(full) .. " " .. writes .. " " .. tostring(watch.last))
		Stop("UNIT_SPELLCAST_INTERRUPTED")
		world.timers = true

		-- A render transition hides every bar, and only this updater brings a cast's back.
		Start({ length = 60 })
		ShowsAtOnce("after a render transition", function()
			Bar:QueueRenderTransition("castbarFrames", 0)
			group:Hide()
			local transition = Bar.IsRenderTransitionActive
			Bar.IsRenderTransitionActive = function() return true end
			for _ = 1, 3 do
				Frame(TICK / 10)
			end
			check(who .. "'s cast stays hidden during a render transition", not group.isVisible)
			Bar.IsRenderTransitionActive = transition
			EndTransition()
			group:Hide()
		end, Shown)

		-- A layout pass paints every fill in its bar's plain color.
		local function LayOut()
			Bar:ConstructBarGroups(settings, TRB.Frames.barGroups)
			check(who .. "'s layout pass paints the plain color", FillColor() == FILL, FillColor())
			EndTransition()
		end
		colors.uninterruptible, colors.channel = { color = UNINTERRUPTIBLE }, { color = CHANNEL }
		Start({ length = 60, channel = true })
		check(who .. "'s channel has its own fill", FillColor() == CHANNEL, FillColor())
		ShowsOnTick("channel laid out again", LayOut, function() return Shown() and FillColor() == CHANNEL end)
		Rests("in a channel laid out again")
		Start({ length = 60, shield = true })
		check(who .. "'s uninterruptible cast has its own fill", FillColor() == UNINTERRUPTIBLE, FillColor())
		ShowsOnTick("uninterruptible cast laid out again", LayOut, function() return Shown() and FillColor() == UNINTERRUPTIBLE end)
		colors.uninterruptible, colors.channel = { color = FILL }, { color = FILL }
		Start({ length = 60 })

		-- Bars built again mid-cast.
		ToTick()
		local barGroups = TRB.Frames.barGroups
		local rebuilt = TRB.Classes.BarGroup:New(desktop.UIParent, "CastbarFrames" .. barKey, 1)
		local newNode = rebuilt:GetNode(1) --[[@as TRB.Classes.BarNode]]
		barGroups[barKey] = rebuilt
		local _, sawRebuild = Frame(TICK / 10)
		check(who .. "'s frame after its bar is built again is a full one", sawRebuild)
		ToTick()
		check(who .. "'s cast is drawn on the new bar on the next tick", rebuilt.isVisible and newNode.hasTimerDuration == true
			and Source("border", newNode.borderKey) == BORDER, tostring(rebuilt.isVisible) .. " " .. tostring(newNode.hasTimerDuration))
		barGroups[barKey] = group
		Stop("UNIT_SPELLCAST_INTERRUPTED")

		-- A resting bar.
		visibility.alwaysShow = true
		renderer:EnsureIdleState()
		Frame(TICK)
		check(who .. "'s idle bar is on screen", Shown() and BorderColor() == BORDER)
		Rests("at rest")
		ShowsOnTick("idle border claimed by an indicator", function() Claim(CLAIMED) end, function() return BorderColor() == CLAIMED end)
		Claim(nil)
		ShowsAtOnce("idle bar hidden by something else", function() group:Hide() end, Shown)
		ShowsOnTick("idle bar with another alpha", function() visibility.activeAlpha = 50 end, function() return group.currentAlpha == 0.5 end)
		visibility.activeAlpha = 100
		node:EnsureIcon()
		ShowsOnTick("idle bar without its icon", function() barSettings.icon.enabled = false end, function() return node.icon:IsShown() ~= true end)
		ShowsOnTick("idle bar with an icon", function() barSettings.icon.enabled = true end, function() return node.icon:IsShown() == true end)
		ShowsOnTick("idle bar something else filled", function() node:SetValue(0.5) end, function() return watch.writes > 0 end)
		ShowsOnTick("idle bar hidden just before a tick", function() group:Hide() end, Shown)
		Start({ length = 60, shield = true })
		check(who .. "'s cast over the idle bar is drawn at once", Shown() and BorderColor() == SHIELDED)
		visibility.alwaysShow = false
		Stop("UNIT_SPELLCAST_INTERRUPTED")

		if renderer.isPlayer then
			-- An empower's fill follows its stages.
			local stages = colors.empowerStages
			if stages ~= nil then
				stages.useClassColor = false
				for i, key in ipairs({ "base", "level1", "level2", "level3", "level4" }) do
					stages[key] = { color = "FF00000" .. i }
				end
				Start({ length = 1.5, channel = true, stages = 3, shield = true })
				check("An empower doesn't wear the uninterruptible border", BorderColor() == BORDER, BorderColor())
				ToTick()
				local before = FillColor()
				local nextStage = model:GetNextEmpowerStageTime(world.now)
				check("An empower's next stage is ahead", nextStage ~= nil and nextStage > world.now)
				BetweenTicksAt(nextStage - 0.001)
				check("An empower keeps its color up to its next stage", before == stages.base.color and FillColor() == before,
					tostring(before) .. " " .. tostring(FillColor()))
				BetweenTicksAt(nextStage + 0.001)
				check("An empower takes its next color without waiting for a tick", FillColor() == stages.level1.color, FillColor())
				Stop("UNIT_SPELLCAST_EMPOWER_STOP")
			end

			-- A crafting run that stops partway waits a moment for its next craft.
			desktop.C_TradeSkillUI.CraftRecipe(1, 9)
			Start({ length = 1, craft = true })
			Rests("in a crafting run")
			world.now = world.now + 1
			world.casts[unit] = nil
			renderer:OnSpellCastEvent("UNIT_SPELLCAST_STOP", 589)
			check("A crafting run waits for its next craft", model:IsActive() and model.tradeskillWaitUntil ~= nil)
			local waitUntil = model.tradeskillWaitUntil or 0
			BetweenTicksAt(waitUntil - 0.001)
			check("A crafting run is still up at the end of the wait", model:IsActive() and Shown())
			BetweenTicksAt(waitUntil + 0.001)
			check("A crafting run that stopped ends without waiting for a tick", not model:IsActive() and not group.isVisible)
		end
		barSettings.icon.enabled = false
		renderer.GetModel = nil
		renderer.IsAvailable = nil
	end

	Run(TRB.Functions.Castbar --[[@as TRB.Functions.CastbarRenderer]], "The player")
	if TRB.Classes.BarTypeRegistry:SpecHasPet(TRB.Data.character.classId, TRB.Data.character.specId) then
		Run(TRB.Functions.PetCastbar --[[@as TRB.Functions.CastbarRenderer]], "The pet")
	end
	return errors
end

return hooks
