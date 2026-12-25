-- Checks which visibility passes keep what the bars came to, and that keeping it leaves the screen as a full pass would
-- (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local TICK = 0.05
local SPELL = 589

local hooks = {}
-- What the client answers.
local world = { now = 1000, power = 0.8, target = false, friend = false, flying = false, warMode = false, pvp = false, dead = false, group = 0,
	totem = nil, cast = nil, alphas = {} }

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
	local barText = TRB.Data.specCache[character.compositeKey].settings.displayText.barText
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
		BarVisibility.ProcessBars = function(self, context, entries, snapshotData, specSettings, textSettings)
			passes, asked = passes + 1, asked or self.selfDrivenDirty
			if alter ~= nil then
				specSettings = alter(entries, specSettings) or specSettings
			end
			return processBars(self, context, entries, snapshotData, specSettings, textSettings)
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
		local before = Screen()
		BarVisibility:MarkDirty()
		local kind = Pass()
		local after = Screen()
		return kind == "full" and after == before, kind .. " " .. tostring(Difference(before, after))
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
	check("And hides what is on a bar that hid", writes > 0, writes)
	invalidated = 0
	BarText.InvalidateLookupMemoization = CountInvalidation
	character.inCombat = true
	TRB.Data.barTextVisibilityRefreshNeeded = false
	BarVisibility:MarkDirty()
	Pass()
	check("Text on a bar that shows is drawn again", invalidated > 0 and TRB.Data.barTextVisibilityRefreshNeeded == true, invalidated)
	invalidated = 0
	TRB.Data.barTextVisibilityRefreshNeeded = false
	local textFrame = TRB.Frames.textFrames[textOf.Resource]
	textFrame:Hide()
	textFrame.font:Hide()
	BarVisibility:MarkSelfDrivenDirty()
	kept = Pass()
	check("So is text a kept pass finds hidden", kept == "kept" and IsTextShown("Resource") and invalidated == 1
		and TRB.Data.barTextVisibilityRefreshNeeded == true, kept .. " " .. invalidated)
	for _, frame in ipairs(TRB.Frames.textFrames) do
		frame:Hide()
		frame.font:Hide()
	end
	attributes.isTracking = false
	invalidated = 0
	TRB.Data.barTextVisibilityRefreshNeeded = false
	local showText = BarText.Show
	BarText.Show = function() end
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
	-- The Totems bar lays itself out on a tick, after that tick's pass, when the highest slot in use changes. A Druid's is
	-- its own specialization's in every form.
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
	character.inCombat = false
	BarVisibility:MarkDirty()
	Pass()
	world.now = world.now + TICK
	local fading = StartCast()
	local alphaMid = primary.currentAlpha
	check("Nothing is kept over a fade", fading == "full" and alphaMid > 0 and alphaMid < 1 and BarVisibility.fading, fading .. " " .. tostring(alphaMid))
	local fades = 0
	for _ = 1, 30 do
		world.now = world.now + TICK
		fades = fades + (Pass() == "fade" and 1 or 0)
	end
	local ended = StopCast()
	check("Nor over the end of one", fades > 5 and ended == "full" and primary.currentAlpha == 0, fades .. " " .. ended)
	Expect("Until a full pass has looked again", StartCast(), "kept")
	StopCast()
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
