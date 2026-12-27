-- Checks which visibility passes keep what the bars came to, and that the screen is as a full pass leaves it (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local TICK = 0.05
local SPELL = 589

local hooks = {}
-- What the client answers.
local world = { now = 1000, power = 0.8, target = false, friend = false, flying = false, gliding = false, warMode = false, pvp = false, dead = false,
	group = 0, totem = nil, cast = nil, alphas = {} }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	local G = desktop
	G.UnitStagger = function() return 0 end
	G.UnitPartialPower = function() return 0 end
	G.GetTime = function() return world.now end
	G.GetTimePreciseSec = function() return world.now end
	G.UnitExists = function(unit) return unit == "player" or (unit == "target" and world.target) end
	G.UnitIsFriend = function() return world.friend end
	G.UnitCanAttack = function() return not world.friend end
	G.IsFlying = function() return world.flying end
	G.C_PlayerInfo.GetGlidingInfo = function() return false, world.gliding, 0 end
	G.C_PvP.IsWarModeDesired = function() return world.warMode end
	G.UnitIsPVP = function() return world.pvp end
	G.UnitIsDeadOrGhost = function() return world.dead end
	G.IsInGroup = function() return world.group > 0 end
	G.IsInRaid = function() return world.group > 1 end
	G.UnitCastingInfo = function(unit)
		local cast = world.cast
		if unit == "player" and cast ~= nil then
			return "Cast", "Cast", 136000, cast.startTime * 1000, cast.endTime * 1000, false, "cast", false, SPELL
		end
	end
	G.UnitChannelInfo = function() end
	G.GetTotemInfo = function(slot)
		if slot ~= world.totem then
			return false, "", 0, 0, 0, 1, 0
		end
		return true, "Totem", world.now, 120, 136000, 1, SPELL
	end
	G.UnitPowerPercent = function(_, _, _, curve) return curve ~= nil and curve:Evaluate(world.power) or world.power end
	G.UnitHealthPercent = function(_, _, curve) return curve ~= nil and curve:Evaluate(world.power) or world.power end
	-- The alpha each frame was last given, which the stubs don't keep.
	local meta = getmetatable(G.CreateFrame("Frame"))
	local index = meta.__index
	meta.__index = function(self, key)
		if key == "SetAlpha" then
			return function(frame, alpha) world.alphas[frame] = alpha end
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
	local optionsFrame = desktop.CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame
	desktop.ColorPickerFrame:Hide()

	local functions = TRB.Functions
	local Bar, BarText, BarVisibility, EditMode = functions.Bar, functions.BarText, functions.BarVisibility, functions.EditMode
	local castbar = functions.Castbar --[[@as TRB.Functions.CastbarRenderer]]
	local character = TRB.Data.character
	local settings = functions.Class:GetActiveDisplaySettings()
	local barGroups = TRB.Frames.barGroups --[[@as table<string, TRB.Classes.BarGroup>]]
	local attributes = TRB.Data.snapshotData.attributes
	local primary, castGroup = barGroups.primary, barGroups.castbar
	check("There is a resource bar and a cast bar", primary ~= nil and castGroup ~= nil)
	if primary == nil or castGroup == nil then
		return errors
	end

	-- Every bar off, the resource bar on in combat, health with a friendly target, and the cast bar on a cast.
	for _, visibility in pairs(settings.displayBar) do
		if type(visibility) == "table" then
			visibility.neverShow, visibility.alwaysShow, visibility.conditions, visibility.hideConditions = false, false, {}, {}
			visibility.resourceConditionType = "none"
			visibility.activeAlpha, visibility.inactiveAlpha, visibility.fadeDelay, visibility.fadeDuration = 100, 0, 0, 0
		end
	end
	local visibility = settings.displayBar.primary
	visibility.conditions.inCombat = true
	settings.displayBar.health.conditions.hasFriendlyTarget = true
	settings.displayBar.castbar.conditions.casting = true
	castbar:SyncEnabledState(settings)
	-- An entry of text on every anchor. A Druid's text is its own specialization's in every form.
	local textSettings = TRB.Data.specCache[character.compositeKey].settings
	local barText = textSettings.displayText.barText
	local textOf = {}
	for i, anchor in ipairs(BarText:GetAnchorCatalog(character.classId, character.specId).entries) do
		barText[#barText + 1] = functions.Settings:LoadDefaultOtherBarTextSettings(anchor.frame, "driver" .. i, "text" .. i, "CENTER", 12, true)
		textOf[anchor.frame] = #barText
	end
	BarText:CreateBarTextFrames()
	character.inCombat = true
	Bar:EndRenderTransition("driver")

	---Everything a visibility pass decides, as text.
	---@return string
	local function Screen()
		local out = {}
		for key, group in pairs(barGroups) do
			if type(group) == "table" and group.containerFrame ~= nil and group.nodes ~= nil then
				local container = group.containerFrame
				local nodes = {}
				for i = 1, group.maxNodes do
					nodes[i] = group.nodes[i] ~= nil and group.nodes[i]:GetFrame():IsShown() and "1" or "0"
				end
				out[#out + 1] = string.format("%s %s %s alpha=%s size=%sx%s nodes=%s", key, tostring(group.isVisible), tostring(container:IsShown()),
					tostring(world.alphas[container]), tostring(container:GetWidth()), tostring(container:GetHeight()), table.concat(nodes))
			end
		end
		table.sort(out)
		for i, frame in ipairs(TRB.Frames.textFrames) do
			out[#out + 1] = "text" .. i .. " " .. tostring(frame:IsShown()) .. " " .. tostring(frame.font:IsShown())
		end
		out[#out + 1] = "tracking " .. tostring(attributes.isTracking)
		return table.concat(out, "\n")
	end
	---The first text whose frame isn't as its entry and its anchor's bar have it, with some bar showing.
	---@return string?
	local function MisplacedText()
		for i, entry in ipairs(barText) do
			local _, isEnabled, isVisible = BarText:GetAnchorFrame(entry.position.relativeToFrame)
			local isShown = attributes.isTracking and entry.enabled and isEnabled and isVisible and true or false
			local frame = TRB.Frames.textFrames[i]
			if entry.position.relativeToFrame ~= "UIParent" and (frame:IsShown() ~= isShown or frame.font:IsShown() ~= isShown) then
				return entry.position.relativeToFrame .. " " .. tostring(frame:IsShown())
			end
		end
		return nil
	end
	---The first line two screens differ in.
	---@param before string
	---@param after string
	---@return string?
	local function Difference(before, after)
		local lines = {}
		for line in after:gmatch("[^\n]+") do
			lines[#lines + 1] = line
		end
		local i = 0
		for line in before:gmatch("[^\n]+") do
			i = i + 1
			if lines[i] ~= line then
				return line .. " / " .. tostring(lines[i])
			end
		end
		return nil
	end

	-- Changes what a class hands its pass, for one pass at a time.
	local alter = nil
	---Runs something and tells which kind of pass it got.
	---@param fn fun()
	---@return "none"|"kept"|"fade"|"full"
	local function Watch(fn)
		local passes, looks, asked = 0, 0, false
		local processBars, shouldShowBar = BarVisibility.ProcessBars, BarVisibility.ShouldShowBar
		BarVisibility.ProcessBars = function(self, context, entries, snapshotData, specSettings)
			passes, asked = passes + 1, asked or self.selfDrivenDirty
			if alter ~= nil then
				specSettings = alter(entries, specSettings) or specSettings
			end
			return processBars(self, context, entries, snapshotData, specSettings)
		end
		BarVisibility.ShouldShowBar = function(...)
			looks = looks + 1
			return shouldShowBar(...)
		end
		local ok, err = desktop.pcall(fn)
		BarVisibility.ProcessBars, BarVisibility.ShouldShowBar = processBars, shouldShowBar
		if not ok then
			check("A pass runs without an error", false, err)
		end
		return passes == 0 and "none" or looks > 0 and "full" or asked and "kept" or "fade"
	end
	---Runs what a tick does about visibility.
	---@param force boolean?
	---@return "none"|"kept"|"fade"|"full"
	local function Pass(force)
		return Watch(function() Bar:HideResourceBar(force) end)
	end
	---Leaves nothing to do, with a full pass on record.
	local function Rest()
		BarVisibility:MarkDirty()
		Pass()
		Pass()
	end
	---Whether a full pass finds nothing to change.
	---@return boolean
	---@return string? difference
	local function FullPassAgrees()
		local before, misplaced = Screen(), MisplacedText()
		BarVisibility:MarkDirty()
		local kind = Pass()
		local after = Screen()
		return kind == "full" and after == before and misplaced == nil, kind .. " " .. tostring(misplaced or Difference(before, after))
	end
	---Checks a pass a bar that renders itself asked for: whether it kept the others, and that the screen is as a full one leaves it.
	---@param label string
	---@param kind string # What the pass was
	---@param expected "none"|"kept"|"full"
	local function Expect(label, kind, expected)
		local again = Pass()
		local agrees, difference = FullPassAgrees()
		check(label, kind == expected and again == "none" and agrees, kind .. " " .. again .. " " .. tostring(difference))
	end
	---Starts a cast, which draws its bar at once, and with it runs a pass.
	---@return "none"|"kept"|"fade"|"full"
	local function StartCast()
		return Watch(function()
			world.cast = { startTime = world.now, endTime = world.now + 60 }
			castbar:OnSpellCastEvent("UNIT_SPELLCAST_START", SPELL)
		end)
	end
	---Ends the cast, and runs the tick after it.
	---@return "none"|"kept"|"fade"|"full"
	local function StopCast()
		return Watch(function()
			world.cast = nil
			castbar:OnSpellCastEvent("UNIT_SPELLCAST_STOP", SPELL)
			Bar:HideResourceBar()
		end)
	end
	local function IsTextShown(anchor)
		local frame = TRB.Frames.textFrames[textOf[anchor] or 0]
		return frame ~= nil and frame:IsShown() and frame.font:IsShown()
	end
	local castAnchor = nil
	for anchor in pairs(textOf) do
		if BarText:GetAnchorBarKey(anchor) == "castbar" then
			castAnchor = anchor
		end
	end

	-- What faded out while the bars were built is gone by now.
	world.now = world.now + 60
	Rest()

	-- A cast over a bar that is showing, and over none.
	check("The resource bar shows in combat", primary.isVisible and not castGroup.isVisible)
	Expect("A cast that starts keeps what the other bars came to", StartCast(), "kept")
	check("Its bar and the text on it show", castGroup.isVisible and castAnchor ~= nil and IsTextShown(castAnchor) and attributes.isTracking == true)
	Expect("So does one that ends", StopCast(), "kept")
	check("Its bar and the text on it are gone", not castGroup.isVisible and not IsTextShown(castAnchor) and attributes.isTracking == true)
	character.inCombat = false
	Rest()
	check("Out of combat nothing shows", not primary.isVisible and attributes.isTracking == false)
	local cleared = 0
	local clearResolvedText = functions.Color.ClearResolvedText
	functions.Color.ClearResolvedText = function(...)
		cleared = cleared + 1
		return clearResolvedText(...)
	end
	local invalidated = 0
	local invalidateMemoization = BarText.InvalidateLookupMemoization
	local function CountInvalidation(...)
		invalidated = invalidated + 1
		return invalidateMemoization(...)
	end
	BarText.InvalidateLookupMemoization = CountInvalidation
	local alone = StartCast()
	check("A cast with nothing else showing starts the bar text over", attributes.isTracking == true and invalidated > 0
		and IsTextShown(castAnchor) and cleared == 0, invalidated .. " " .. cleared)
	Expect("And keeps the other bars hidden", alone, "kept")
	cleared = 0
	alone = StopCast()
	check("Its end stops the text", attributes.isTracking == false and not IsTextShown(castAnchor) and cleared == 1, cleared)
	Expect("And still keeps the other bars hidden", alone, "kept")
	functions.Color.ClearResolvedText, BarText.InvalidateLookupMemoization = clearResolvedText, invalidateMemoization
	character.inCombat = true
	Rest()

	-- The resting displays every pass looks after.
	local kicks, own = {}, {}
	local modules = { Castbar = functions.Castbar, PetCastbar = functions.PetCastbar, OtherBars = functions.OtherBars, Skyriding = functions.Skyriding }
	for name, module in pairs(modules) do
		local original = module.EnsureIdleState
		own[name] = rawget(module, "EnsureIdleState")
		module.EnsureIdleState = function(self, ...)
			kicks[name] = (kicks[name] or 0) + 1
			return original(self, ...)
		end
	end
	BarVisibility:MarkSelfDrivenDirty()
	local kept = Pass()
	check("A kept pass still sees to every bar at rest", kept == "kept" and kicks.Castbar == 1 and kicks.PetCastbar == 1 and kicks.OtherBars == 1
		and kicks.Skyriding == 1, kept)
	for name, module in pairs(modules) do
		module.EnsureIdleState = own[name]
	end
	StopCast()

	-- Which of the bars that render themselves a pass wakes, against every condition asked about every bar.
	local restSeed = 5
	local function Roll(n)
		restSeed = (restSeed * 16807) % 2147483647
		return restSeed % n + 1
	end
	local surroundings = setmetatable({}, TRB.Classes.BarVisibilityContext)
	local conditionKeys = { "whenActive", "heldByMovement" }
	for key in pairs(TRB.Classes.BarVisibilityContext:FillFromGameState(surroundings, false)) do
		if key ~= "force" and key ~= "specSupported" then
			conditionKeys[#conditionKeys + 1] = key
		end
	end
	table.sort(conditionKeys)
	local composed = settings.displayBar
	---Whether the shared checks have a bar on screen in the current surroundings.
	---@param barVisibility table
	---@param heedsHiding boolean # Whether its hide conditions count
	---@return boolean
	local function IsShownNow(barVisibility, heedsHiding)
		if heedsHiding and BarVisibility:ShouldForceHideBar(surroundings, { visibilitySettings = barVisibility }) then
			return false
		end
		if barVisibility.alwaysShow or BarVisibility:MatchesShowConditions(surroundings, barVisibility.conditions) then
			return barVisibility.activeAlpha > 0
		end
		return barVisibility.inactiveAlpha > 0
	end
	-- keys are the bars that can rest on screen, and unarmed the ones that can't, for want of a weapon in their slot.
	local restingModules = { { name = "timer", module = functions.OtherBars, updater = parity.ScriptsOf("OtherBars.lua", "OnUpdate")[1].frame, keys = {}, unarmed = {} } }
	for _, bar in ipairs(functions.OtherBars:GetBars()) do
		local isArmed = functions.OtherBars:IsEnabledForLayout(bar.key, { alwaysShow = true })
		table.insert(isArmed and restingModules[1].keys or restingModules[1].unarmed, bar.key)
	end
	if TRB.Flavor.skyriding ~= nil then
		restingModules[2] = { name = "Skyriding", module = functions.Skyriding, updater = parity.ScriptsOf("Skyriding.lua", "OnUpdate")[1].frame,
			keys = TRB.Classes.BarTypeRegistry.skyridingBarKeys, unarmed = {}, heedsHiding = true }
	end
	---Visibility settings for a bar that always shows, or for one that never does by its own conditions.
	---@param alwaysShow boolean
	---@return table
	local function RestingVisibility(alwaysShow)
		return { neverShow = false, alwaysShow = alwaysShow, conditions = { whenActive = true }, hideConditions = {}, activeAlpha = 100, inactiveAlpha = 0,
			fadeDuration = 0.5, fadeDelay = 0 }
	end
	---Whether a pass starts a module's own script, which was stopped.
	---@param resting table
	---@return boolean
	local function IsWoken(resting)
		resting.updater:Hide()
		BarVisibility:MarkSelfDrivenDirty()
		Pass()
		return resting.updater:IsShown()
	end
	local fillContext = TRB.Classes.BarVisibilityContext.FillFromGameState
	---@param target TRB.Classes.BarVisibilityContext
	---@param _force boolean
	local function FillFromSurroundings(_, target, _force)
		for key, value in pairs(surroundings) do
			target[key] = value
		end
		return target
	end
	for _, resting in ipairs(restingModules) do
		local woken, parked, wrongly = 0, 0, nil
		TRB.Classes.BarVisibilityContext.FillFromGameState = FillFromSurroundings
		for step = 1, 1200 do
			local isEdit = Roll(8) == 1
			if step == 1 or isEdit or Roll(3) == 1 then
				-- Composed again, or edited in place with the options open.
				if not isEdit then
					settings.displayBar = setmetatable({}, { __index = composed })
				end
				desktop.ColorPickerFrame:SetShown(isEdit)
				for _, key in ipairs(resting.keys) do
					local conditions, hideConditions = {}, {}
					for _ = 1, Roll(3) - 1 do
						conditions[conditionKeys[Roll(#conditionKeys)]] = Roll(5) > 1
					end
					if Roll(2) == 1 then
						conditions[Roll(2) == 1 and "isSkyriding" or "isSkyridingFlying"] = true
					end
					if Roll(3) == 1 then
						hideConditions[conditionKeys[Roll(#conditionKeys)]] = true
					end
					settings.displayBar[key] = { neverShow = Roll(3) > 1, alwaysShow = Roll(12) == 1, conditions = conditions, hideConditions = hideConditions,
						activeAlpha = Roll(10) == 1 and 0 or 100, inactiveAlpha = Roll(12) == 1 and 20 or 0, fadeDuration = 0, fadeDelay = 0 }
				end
				for _, key in ipairs(resting.unarmed) do
					settings.displayBar[key] = RestingVisibility(Roll(2) == 1)
				end
			end
			world.now = world.now + TICK
			for _ = 1, 3 do
				local key = conditionKeys[Roll(#conditionKeys)]
				surroundings[key] = not surroundings[key]
			end
			world.gliding, world.flying = Roll(2) == 1, Roll(2) == 1
			surroundings.isSkyriding, surroundings.isSkyridingFlying = world.gliding, world.gliding and world.flying
			surroundings.isNotSkyriding = not world.gliding
			local expected = false
			for _, key in ipairs(resting.keys) do
				local barVisibility = settings.displayBar[key]
				if resting.module:IsEnabled(barVisibility) and IsShownNow(barVisibility, resting.heedsHiding == true) then
					expected = true
				end
			end
			local isWoken = IsWoken(resting)
			woken, parked = woken + (isWoken and 1 or 0), parked + (isWoken and 0 or 1)
			if isWoken ~= expected and wrongly == nil then
				wrongly = "step " .. step .. ", " .. tostring(isWoken)
			end
		end
		TRB.Classes.BarVisibilityContext.FillFromGameState = fillContext
		desktop.ColorPickerFrame:Hide()
		check("A pass wakes the " .. resting.name .. " bars exactly when one of them rests on screen", wrongly == nil, wrongly)
		check("Which it did both ways", woken > 100 and parked > 100, woken .. " " .. parked)
		settings.displayBar = setmetatable({ [resting.keys[1]] = RestingVisibility(true) }, { __index = composed })
		local isAwake, starts, show = IsWoken(resting), 0, resting.updater.Show
		rawset(resting.updater, "Show", function(...)
			starts = starts + 1
			return show(...)
		end)
		BarVisibility:MarkSelfDrivenDirty()
		Pass()
		rawset(resting.updater, "Show", nil)
		check("And leaves them alone while they are awake", isAwake and starts == 0, tostring(isAwake) .. " " .. starts)
		settings.displayBar = composed
		resting.updater:Hide()
	end
	world.gliding, world.flying = false, false
	-- A bar that isn't resting still needs its script while a timer runs, or something is left on screen to fade out.
	local timers = restingModules[1]
	---@param event string
	local function FireTimer(event, ...)
		for _, handler in ipairs(parity.ScriptsOf("OtherBars.lua", "OnEvent")) do
			handler.script(handler.frame, event, ...)
		end
	end
	settings.displayBar = setmetatable({ breath = RestingVisibility(false) }, { __index = composed })
	local before = IsWoken(timers)
	FireTimer("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1, 0, "Breath")
	local whileRunning = IsWoken(timers)
	FireTimer("MIRROR_TIMER_STOP", "BREATH")
	local isFading, whileFading = functions.OtherBars:IsFadingOut("breath"), IsWoken(timers)
	world.now = world.now + 60
	-- The frame a fade ends on, and the one after, which has nothing left to do.
	for _ = 1, 2 do
		parity.ScriptsOf("OtherBars.lua", "OnUpdate")[1].script(timers.updater, 60)
	end
	check("A pass wakes the timer bars while one runs or fades out, and not after", not before and whileRunning and isFading and whileFading
		and not timers.updater:IsShown() and not IsWoken(timers), table.concat({ tostring(before), tostring(whileRunning), tostring(isFading), tostring(whileFading) }, " "))
	local skyriding = restingModules[2]
	if skyriding ~= nil then
		local key = skyriding.keys[1]
		local group = barGroups[key]
		local runFrame = parity.ScriptsOf("Skyriding.lua", "OnUpdate")[1].script
		local shown, off = setmetatable({ [key] = RestingVisibility(true) }, { __index = composed }), setmetatable({}, { __index = composed })
		off[key] = RestingVisibility(false)
		off[key].conditions = {}
		settings.displayBar = shown
		barGroups[key] = nil
		local whileMissing = IsWoken(skyriding)
		barGroups[key] = group
		local whileShown = IsWoken(skyriding)
		runFrame(skyriding.updater, 60)
		local isShown = group.isVisible
		settings.displayBar = off
		local whileOnScreen = IsWoken(skyriding)
		runFrame(skyriding.updater, 60)
		group:Hide()
		local whileHiddenInFade = IsWoken(skyriding)
		world.now = world.now + 60
		runFrame(skyriding.updater, 60)
		check("A pass wakes the Skyriding bars while one is on screen or fades out, and not after", not whileMissing and whileShown and isShown
			and whileOnScreen and whileHiddenInFade and not skyriding.updater:IsShown() and not IsWoken(skyriding), table.concat({ tostring(whileMissing),
			tostring(whileShown), tostring(isShown), tostring(whileOnScreen), tostring(whileHiddenInFade), tostring(skyriding.updater:IsShown()) }, " "))
		skyriding.updater:Hide()
	end
	timers.updater:Hide()
	settings.displayBar = composed
	StartCast()
	Rest()

	-- Text already as it should be isn't touched.
	local writes = 0
	for _, frame in ipairs(TRB.Frames.textFrames) do
		for _, owner in ipairs({ frame, frame.font }) do
			for _, name in ipairs({ "Show", "Hide" }) do
				local original = owner[name]
				rawset(owner, name, function(...)
					writes = writes + 1
					return original(...)
				end)
			end
		end
	end
	BarVisibility:MarkDirty()
	Pass()
	check("A pass leaves text alone that is already as it should be", writes == 0, writes)
	character.inCombat = false
	BarVisibility:MarkDirty()
	Pass()
	check("And hides what is on a bar that hid, with another still showing", writes > 0 and castGroup.isVisible and not primary.isVisible
		and not IsTextShown("Resource") and IsTextShown(castAnchor), writes)
	invalidated = 0
	BarText.InvalidateLookupMemoization = CountInvalidation
	character.inCombat = true
	TRB.Data.barTextVisibilityRefreshNeeded = false
	BarVisibility:MarkDirty()
	Pass()
	check("Text on a bar that shows is drawn again", invalidated > 0 and TRB.Data.barTextVisibilityRefreshNeeded == true, invalidated)
	invalidated = 0
	TRB.Data.barTextVisibilityRefreshNeeded = false
	BarText:Hide(textSettings)
	BarVisibility:MarkSelfDrivenDirty()
	kept = Pass()
	check("So is text a kept pass finds hidden", kept == "kept" and IsTextShown("Resource") and invalidated == 1
		and TRB.Data.barTextVisibilityRefreshNeeded == true, kept .. " " .. invalidated)
	barText[textOf.Resource].enabled = false
	desktop.ColorPickerFrame:Show()
	BarVisibility:MarkSelfDrivenDirty()
	Pass()
	local offWhileOpen = not IsTextShown("Resource")
	barText[textOf.Resource].enabled = true
	BarVisibility:MarkSelfDrivenDirty()
	Pass()
	check("Text switched off and on with the options open follows at once", offWhileOpen and IsTextShown("Resource"))
	desktop.ColorPickerFrame:Hide()
	Rest()
	-- A draw takes such an edit up before the next pass does, with or without a new list.
	local edited, other, wrongEdit = barText[textOf.Resource], barText[textOf.CastBarIcon], nil
	for name, edit in pairs({
		off = function(isUndone) edited.enabled = isUndone end,
		swapped = function(isUndone) edited.enabled, other.enabled = isUndone, not isUndone end,
		moved = function(isUndone) edited.position.relativeToFrame = isUndone and "Resource" or "HealthBar" end,
	}) do
		for step = 1, 4 do
			desktop.ColorPickerFrame:Show()
			edit(step % 2 == 0)
			if step == 3 then
				TRB.Data.activeVariables = nil
			end
			BarText:RenderNow()
			desktop.ColorPickerFrame:Hide()
			BarText:RenderNow()
			for _, inCombat in ipairs({ true, false, true }) do
				character.inCombat = inCombat
				BarVisibility:MarkDirty()
				Pass()
				wrongEdit = wrongEdit or MisplacedText() and name .. " " .. step .. " " .. tostring(inCombat) .. " " .. MisplacedText()
			end
		end
	end
	check("So does text switched off, on, or to another bar before a draw", wrongEdit == nil and IsTextShown("Resource"), wrongEdit)
	other.enabled = true
	TRB.Data.activeVariables = nil
	Rest()

	-- Drawn first, since a pass knows only drawn text by its anchors.
	BarText:RenderNow()
	local castNode = castbar:GetNode() --[[@as TRB.Classes.BarNode]]
	local icon, wrongIcon = castNode:EnsureIcon(), nil
	for step = 1, 4 do
		castNode:SetIconVisible(step % 2 == 1)
		BarVisibility:MarkSelfDrivenDirty()
		kept = Pass()
		if kept ~= "kept" or IsTextShown("CastBarIcon") ~= icon:IsShown() then
			wrongIcon = step .. " " .. kept .. " " .. tostring(IsTextShown("CastBarIcon"))
		end
	end
	check("Text on the cast bar's icon follows the icon", wrongIcon == nil and castGroup.isVisible, wrongIcon)
	castNode:SetIconVisible(true)
	Rest()
	local BarGroup = TRB.Classes.BarGroup
	local getNode, asks = BarGroup.GetNode, 0
	BarGroup.GetNode = function(...)
		asks = asks + 1
		return getNode(...)
	end
	BarGroup.visibilityVersion = BarGroup.visibilityVersion + 1
	BarText:Show(textSettings)
	local asksOnce = asks
	asks = 0
	BarText:Show(textSettings)
	BarGroup.GetNode = getNode
	check("Text asks its bars again only once one has shown or hidden", asks < asksOnce, asks .. " " .. asksOnce)
	---Runs the text's own part of a pass.
	---@param shownSettings table
	---@return string? # The anchor of the first text on a bar that shows after it
	local function ShowWith(shownSettings)
		BarText:Show(shownSettings)
		local still = nil
		for i, entry in ipairs(barText) do
			if still == nil and entry.position.relativeToFrame ~= "UIParent" and TRB.Frames.textFrames[i]:IsShown() then
				still = entry.position.relativeToFrame
			end
		end
		return still
	end
	local isInTransition = Bar.IsRenderTransitionActive
	Bar.IsRenderTransitionActive = function() return true end
	local still = ShowWith(textSettings)
	Bar.IsRenderTransitionActive = isInTransition
	BarText:Show(textSettings)
	check("No text shows in a render transition, and all of it does after", still == nil and MisplacedText() == nil,
		tostring(still) .. " " .. tostring(MisplacedText()))
	local otherText = {}
	for i, entry in ipairs(barText) do
		otherText[i] = setmetatable({ enabled = false }, { __index = entry })
	end
	still = ShowWith({ displayText = { barText = otherText } })
	BarText:Show(textSettings)
	check("Another specialization's text is told apart from this one's", still == nil and MisplacedText() == nil,
		tostring(still) .. " " .. tostring(MisplacedText()))
	local hiddenPrimary = setmetatable({ isVisible = false }, { __index = primary })
	TRB.Frames.barGroups = setmetatable({ primary = hiddenPrimary }, { __index = barGroups })
	BarText:Show(textSettings)
	local onReplaced = IsTextShown("Resource")
	TRB.Frames.barGroups = barGroups
	BarText:Show(textSettings)
	check("Text looks at the bars there are now", not onReplaced and MisplacedText() == nil, tostring(onReplaced) .. " " .. tostring(MisplacedText()))
	local added = #barText + 1
	local addedFrame = desktop.CreateFrame("Frame")
	addedFrame.font = desktop.CreateFrame("Frame")
	addedFrame:Hide()
	addedFrame.font:Hide()
	barText[added], TRB.Frames.textFrames[added] = barText[textOf.Resource], addedFrame
	BarText:Show(textSettings)
	check("Text added to the list shows before it is next drawn", addedFrame:IsShown() and addedFrame.font:IsShown())
	barText[added], TRB.Frames.textFrames[added] = nil, nil
	Rest()
	BarText:Hide(textSettings)
	attributes.isTracking = false
	invalidated = 0
	TRB.Data.barTextVisibilityRefreshNeeded = false
	local showText = BarText.Show
	BarText.Show = function(_, _settings) end
	BarVisibility:MarkSelfDrivenDirty()
	kept = Pass()
	BarText.Show = showText
	check("And the first bar to show starts all text over", kept == "kept" and attributes.isTracking == true and invalidated == 1
		and TRB.Data.barTextVisibilityRefreshNeeded == true, kept .. " " .. invalidated)
	BarText.InvalidateLookupMemoization = invalidateMemoization
	Rest()

	-- Every input of a pass.
	local Context = TRB.Classes.BarVisibilityContext
	local fill = Context.FillFromGameState
	local fields = {}
	for key in pairs(fill(Context, setmetatable({}, Context), false)) do
		if key ~= "force" then
			fields[#fields + 1] = key
		end
	end
	table.sort(fields)
	check("A pass reads the character's state", #fields > 25, #fields)
	for _, key in ipairs(fields) do
		Rest()
		Context.FillFromGameState = function(self, target, force)
			local context = fill(self, target, force)
			context[key] = not context[key]
			return context
		end
		BarVisibility:MarkSelfDrivenDirty()
		local changed = Pass()
		BarVisibility:MarkSelfDrivenDirty()
		local same = Pass()
		local agrees, difference = FullPassAgrees()
		Context.FillFromGameState = fill
		BarVisibility:MarkSelfDrivenDirty()
		local back = Pass()
		check(key .. " changing is looked at, once", changed == "full" and same == "kept" and back == "full" and agrees,
			changed .. " " .. same .. " " .. back .. " " .. tostring(difference))
	end
	character.isMounted = true
	for label, change in pairs({
		["A target nothing announced"] = function() world.target, world.friend = true, true end,
		["War Mode"] = function() world.warMode = true end,
		["Taking off"] = function() world.flying = true end,
		["A PVP flag"] = function() world.pvp = true end,
		["A group"] = function() world.group = 1 end,
	}) do
		Rest()
		change()
		Expect(label .. " shows with the next cast", StartCast(), "full")
		StopCast()
		world.target, world.friend, world.warMode, world.flying, world.pvp, world.group = false, false, false, false, false, 0
	end
	character.isMounted = false
	Rest()
	-- No condition reads flying on foot, but a value change looks for it.
	world.flying = true
	local overFlying = StartCast()
	BarVisibility:MarkCurveDirty()
	local valueAfter = Pass()
	world.flying = false
	BarVisibility:MarkCurveDirty()
	local landed = Pass()
	check("A value change after a kept pass goes by what that pass saw", overFlying == "kept" and valueAfter == "none" and landed == "full",
		overFlying .. " " .. valueAfter .. " " .. landed)
	StopCast()
	Rest()

	---Checks that something different in what the class hands its pass is looked at, once.
	---@param label string
	---@param change fun(entries: TRB.Classes.BarVisibilityEntry[], specSettings: table?): table?
	local function ExpectLook(label, change)
		Rest()
		alter = change
		BarVisibility:MarkSelfDrivenDirty()
		local changed = Pass()
		BarVisibility:MarkSelfDrivenDirty()
		local same = Pass()
		alter = nil
		BarVisibility:MarkSelfDrivenDirty()
		local back = Pass()
		check(label .. " is looked at, once", changed == "full" and same == "kept" and back == "full", changed .. " " .. same .. " " .. back)
	end
	local copy = {}
	for key, value in pairs(visibility) do
		copy[key] = value
	end
	local settingsCopy = setmetatable({}, { __index = settings })
	ExpectLook("Another bar's settings", function(entries) entries[1].visibilitySettings = copy end)
	ExpectLook("A bar its class turned off", function(entries) entries[1].enabled = false end)
	ExpectLook("Another number of nodes", function(entries) entries[1].showNodesCount = 7 end)
	ExpectLook("Another most nodes", function(entries) entries[1].setMaxNodes = 1 end)
	ExpectLook("A custom bar becoming active", function(entries) entries[1].isActive = true end)
	-- One in the same state, so only which bar it is differs.
	local twin = setmetatable({}, { __index = primary })
	ExpectLook("Another bar", function(entries) entries[1].barGroup = twin end)
	ExpectLook("A bar fewer", function(entries) entries[#entries] = nil end)
	ExpectLook("A bar more", function(entries) entries[#entries + 1] = setmetatable({ enabled = false }, TRB.Classes.BarVisibilityEntry) end)
	ExpectLook("Another specialization's settings", function() return settingsCopy end)

	-- What a class does to its own bars, which the next pass has always put right.
	---@param label string
	---@param change fun()
	local function ExpectRepair(label, change)
		Rest()
		local before = Screen()
		change()
		BarVisibility:MarkSelfDrivenDirty()
		local kind = Pass()
		local after = Screen()
		check(label .. " is put right", kind == "full" and after == before, kind .. " " .. tostring(Difference(before, after)))
	end
	ExpectRepair("A hidden bar shown by its class", function() barGroups.health:Show() end)
	ExpectRepair("A shown bar hidden by its class", function() primary:Hide() end)
	ExpectRepair("A bar faded by something else", function()
		primary:SetAlpha(0)
		primary.currentAlpha, primary.targetAlpha = 0, 0
	end)
	local health = barGroups.health
	settings.displayBar.health.neverShow = true
	Rest()
	local collapsed = health.containerFrame:GetWidth()
	health:ApplyLayout(health.layoutWidth, health.layoutWidth, health.layoutHeight, 1)
	local expanded = health.containerFrame:GetWidth()
	ExpectRepair("A bar kept out of the layout that its class laid out again", function()
		health:ApplyLayout(health.layoutWidth, health.layoutWidth, health.layoutHeight, 1)
	end)
	check("Which had taken its room back", collapsed == 0.001 and expanded > 1 and health.containerFrame:GetWidth() == 0.001,
		collapsed .. " " .. expanded)
	settings.displayBar.health.neverShow = false
	Rest()
	-- The Totems bar lays itself out after a tick's pass. A Druid's is its own specialization's in every form.
	local totems, ownSettings = barGroups.totems, TRB.Data.specCache[character.compositeKey].settings
	if totems ~= nil and functions.Totems:GetSlotCount() > 4 then
		local totemVisibility = ownSettings.displayBar.totems
		local neverShown = totemVisibility.neverShow
		totemVisibility.neverShow, totemVisibility.alwaysShow, totemVisibility.hideConditions.isTotemMissing = false, true, true
		---Fills or empties a slot past the four that always show, and runs what a tick does about it.
		---@param slot integer?
		local function SetTotem(slot)
			world.totem = slot
			-- Reads every slot again.
			functions.Totems:SetEnabled(true)
			Pass()
			functions.Totems:Render(barGroups, ownSettings)
		end
		SetTotem(5)
		check("A totem shows its bar", totems.isVisible and totems.nodeCount == 5, totems.nodeCount)
		SetTotem(nil)
		local laidOut = totems.containerFrame:GetWidth()
		local kind = StartCast()
		check("A bar its last totem hid and laid out again is put right", laidOut > 1 and totems.nodeCount == 4 and kind == "full"
			and not totems.isVisible and totems.containerFrame:GetWidth() == 0.001, laidOut .. " " .. kind .. " " .. totems.containerFrame:GetWidth())
		StopCast()
		totemVisibility.neverShow, totemVisibility.alwaysShow, totemVisibility.hideConditions.isTotemMissing = neverShown, false, nil
		Rest()
	end

	-- Settings edited in place, while something that edits them is open.
	desktop.ColorPickerFrame:Show()
	local open1 = StartCast()
	visibility.conditions.inCombat = false
	local open2 = StopCast()
	check("With the options open, every pass is a full one", open1 == "full" and open2 == "full" and not primary.isVisible, open1 .. " " .. open2)
	visibility.conditions.inCombat = true
	desktop.ColorPickerFrame:Hide()
	local closed = StartCast()
	local after = StopCast()
	check("And one more after they close", closed == "full" and after == "kept" and primary.isVisible, closed .. " " .. after)

	-- What nothing is kept over.
	Rest()
	BarVisibility:MarkDirty()
	BarVisibility:MarkSelfDrivenDirty()
	check("A change along with a cast gets one full pass", Pass() == "full" and Pass() == "none")
	visibility.fadeDuration = 0.5
	-- A shapeshift form hides a bar as Never Show does, and so does any other hide condition.
	local descriptor = functions.Character:GetActiveSpecDescriptor()
	local formHides = descriptor ~= nil and descriptor.forms ~= nil and settings.displayBar.health.hideConditions or nil
	local healthHides, healthHideKey = settings.displayBar.health.hideConditions, formHides ~= nil and "isDruidHumanoidForm" or "outOfCombat"
	local hidesHealth = healthHides[healthHideKey]
	healthHides[healthHideKey] = true
	character.inCombat = false
	BarVisibility:MarkDirty()
	Pass()
	world.now = world.now + TICK
	local fading = StartCast()
	local alphaMid = primary.currentAlpha
	check("Nothing is kept over a fade", fading == "full" and alphaMid > 0 and alphaMid < 1 and BarVisibility.fading, fading .. " " .. tostring(alphaMid))
	local hidesOutOfCombat = visibility.hideConditions.outOfCombat
	visibility.hideConditions.outOfCombat = true
	BarVisibility:MarkDirty()
	Pass()
	check("A condition that comes to hide a bar leaves its fade alone", primary.currentAlpha == alphaMid and BarVisibility.fading, primary.currentAlpha)
	visibility.hideConditions.outOfCombat = hidesOutOfCombat
	local fades = 0
	for _ = 1, 30 do
		world.now = world.now + TICK
		fades = fades + (Pass() == "fade" and 1 or 0)
	end
	check("A bar that a condition hides gets no room back while another one fades", health.containerFrame:GetWidth() == 0.001, health.containerFrame:GetWidth())
	local ended = StopCast()
	check("Nor over the end of one", fades > 5 and ended == "full" and primary.currentAlpha == 0, fades .. " " .. ended)
	Expect("Until a full pass has looked again", StartCast(), "kept")
	StopCast()
	healthHides[healthHideKey] = hidesHealth
	if formHides ~= nil then
		-- The bar of a form that is left while it fades, or while it waits to.
		for _, wait in ipairs({ 0, 5 }) do
			character.inCombat = true
			Rest()
			visibility.fadeDelay = wait
			character.inCombat = false
			BarVisibility:MarkDirty()
			Pass()
			world.now = world.now + TICK
			StartCast()
			local before = primary.currentAlpha
			local hidesPrimary = visibility.hideConditions.isDruidHumanoidForm
			visibility.hideConditions.isDruidHumanoidForm = true
			BarVisibility:MarkDirty()
			Pass()
			check("A bar leaves with its form in a fade", before > 0 and primary.currentAlpha == 0 and not primary.isVisible and not BarVisibility.fading, before .. " " .. primary.currentAlpha)
			visibility.hideConditions.isDruidHumanoidForm = hidesPrimary
			StopCast()
		end
		visibility.fadeDelay = 0
	end
	character.inCombat = true
	Rest()
	character.inCombat = false
	BarVisibility:MarkDirty()
	Pass()
	world.now = world.now + 60
	local ownKick = rawget(functions.OtherBars, "EnsureIdleState")
	local function MarkOnKick()
		BarVisibility:MarkSelfDrivenDirty()
	end
	functions.OtherBars.EnsureIdleState = MarkOnKick
	local last = Pass()
	functions.OtherBars.EnsureIdleState = ownKick
	check("A bar at rest that shows as a fade ends still gets its pass", last == "fade" and not BarVisibility.fading and Pass() == "full" and Pass() == "none", last)
	visibility.fadeDuration = 0
	character.inCombat = true
	Rest()
	local forced = Pass(true)
	local hidden = not primary.isVisible
	local unforced = StartCast()
	check("Nor over a forced hide", forced == "full" and hidden and unforced == "full" and primary.isVisible, forced .. " " .. unforced)
	Rest()
	BarVisibility:MarkSelfDrivenDirty()
	check("And a forced hide hides, whatever asked before it", Pass(true) == "full" and not primary.isVisible)
	StopCast()
	Rest()
	StartCast()
	local textBefore = IsTextShown(castAnchor)
	local queued = {}
	local timerAfter = desktop.C_Timer.After
	desktop.C_Timer.After = function(_, fn) queued[#queued + 1] = fn end
	Bar:QueueRenderTransition("driver", 1)
	BarVisibility:MarkSelfDrivenDirty()
	Pass()
	local duringTransition = primary.isVisible or IsTextShown(castAnchor)
	Bar:EndRenderTransition("driver")
	desktop.C_Timer.After = timerAfter
	check("A render transition hides everything, and ends with every bar back", textBefore and not duringTransition and primary.isVisible
		and primary.currentAlpha == 1 and IsTextShown("Resource"))
	-- As the cast bar's own frame script does on its next frame.
	castbar:ReassertVisibility(castGroup, castbar:GetNode() --[[@as TRB.Classes.BarNode]], settings.displayBar.castbar)
	Expect("The cast bar comes back on its own next frame", Pass(), "kept")
	check("With its text", castGroup.isVisible and IsTextShown(castAnchor))
	Expect("After which a cast keeps them again", StopCast(), "kept")
	Rest()
	local isShowingAllBars = EditMode.IsShowingAllBars
	EditMode.IsShowingAllBars = function() return true end
	local tokenBefore = BarVisibility.dirtyToken
	BarVisibility:MarkSelfDrivenDirty()
	local marked = BarVisibility.dirtyToken ~= tokenBefore and not BarVisibility.selfDrivenDirty
	EditMode.IsShowingAllBars = isShowingAllBars
	BarVisibility:InvalidateAppliedState()
	Pass()
	check("While every bar is placed, a bar that renders itself is one of them", marked)

	-- A bar whose opacity follows a value.
	visibility.conditions.inCombat = false
	visibility.resourceConditionType, visibility.resourceConditionOperator, visibility.resourceConditionValue = "resourcePercent", ">=", 50
	visibility.inactiveAlpha = 20
	Rest()
	local container = primary.containerFrame
	check("A bar over its threshold is opaque", primary.isVisible and world.alphas[container] == 1, world.alphas[container])
	world.power = 0.2
	BarVisibility:MarkCurveDirty()
	local both = StartCast()
	check("A value and a cast in one tick keep the bars, with the value's opacity", both == "kept" and world.alphas[container] == 0.2,
		both .. " " .. tostring(world.alphas[container]))
	Expect("As a full pass does", both, "kept")
	StopCast()
	world.power = 0.8
	world.alphas[container] = 0
	both = StartCast()
	check("A cast applies the value again, as it always has", both == "kept" and world.alphas[container] == 1, both .. " " .. tostring(world.alphas[container]))
	primary:Hide()
	Expect("A bar a value drives that something hid is shown again", StopCast(), "full")
	visibility.resourceConditionType, visibility.inactiveAlpha, visibility.conditions.inCombat = "none", 0, true
	Rest()

	-- Anything, in any order, against a full pass.
	local seed = 11
	local function Random(n)
		seed = (seed * 16807) % 2147483647
		return seed % n + 1
	end
	local others = { barGroups.gcd, barGroups.targetCastbar, barGroups.health }
	local counts = { none = 0, kept = 0, fade = 0, full = 0 }
	local wrong = nil
	---Counts a pass, and now and then has a full one look after one that kept or looked at the bars.
	---@param kind "none"|"kept"|"fade"|"full"
	---@param what string
	local function Judge(kind, what)
		counts[kind] = counts[kind] + 1
		if wrong == nil and (kind == "kept" or kind == "full") and Random(3) == 1 then
			local agrees, difference = FullPassAgrees()
			if not agrees then
				wrong = what .. ", " .. kind .. ": " .. tostring(difference)
			end
		end
	end
	local function Cast()
		if world.cast == nil then
			Judge(StartCast(), "a cast's start")
		else
			Judge(StopCast(), "a cast's end")
		end
	end
	character.isMounted = true
	local actions = {
		Cast, Cast, Cast, Cast, Cast, Cast,
		function() BarVisibility:MarkSelfDrivenDirty() end,
		function()
			character.inCombat = not character.inCombat
			BarVisibility:MarkDirty()
		end,
		function()
			character.inCombat = not character.inCombat
		end,
		function()
			world.target, world.friend = not world.target, Random(2) == 1
			if Random(2) == 1 then
				BarVisibility:MarkDirty()
			end
		end,
		function()
			world.power = Random(10) / 10
			BarVisibility:MarkCurveDirty()
		end,
		function()
			visibility.resourceConditionType = Random(2) == 1 and "resourcePercent" or "none"
			visibility.fadeDuration, visibility.fadeDelay = ({ 0, 0.2, 0.4 })[Random(3)], ({ 0, 0.1 })[Random(2)]
			visibility.inactiveAlpha = ({ 0, 0, 30 })[Random(3)]
			visibility.hideConditions.outOfCombat = Random(4) == 1
			BarVisibility:MarkDirty()
		end,
		function() world.flying = not world.flying end,
		function()
			local group = others[Random(#others)]
			if Random(2) == 1 then
				group:Show()
			else
				group:Hide()
			end
		end,
		function()
			if Random(4) == 1 then
				Pass(true)
			end
		end,
	}
	settings.displayBar.health.conditions.isSteadyFlightFlying = true
	for _ = 1, 3000 do
		for _ = 1, Random(3) - 1 do
			actions[Random(#actions)]()
		end
		world.now = world.now + TICK
		Judge(Pass(), "a tick")
	end
	check("Whatever happens, a pass leaves the screen as a full one does", wrong == nil, wrong)
	check("The walk kept, faded, and looked again", counts.kept > 200 and counts.fade > 50 and counts.full > 200 and counts.none > 200,
		string.format("kept %d, fade %d, full %d, none %d", counts.kept, counts.fade, counts.full, counts.none))
	return errors
end

return hooks
