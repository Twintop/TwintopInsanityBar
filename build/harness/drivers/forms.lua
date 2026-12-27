-- Checks the shapeshift form watcher and the classes that follow it (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local EVENT = "UPDATE_SHAPESHIFT_FORM"

local hooks = {}
-- The form the client reports, and its place on the stance bar.
local world = { formId = nil, index = 0 }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	desktop.GetShapeshiftFormID = function() return world.formId end
	desktop.GetShapeshiftForm = function() return world.index end
end

function hooks.afterLoad(ctx)
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup before it finishes.
	ctx.TRB.Functions.News.Init = function() end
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

	TRB.Functions.Bar.UpdateHealthBar = function() end
	-- The client can report the form before the bars, or even the spell set, exist.
	local early = stubs.fireEventWith(EVENT)
	world.formId = 1
	early = early + stubs.fireEventWith(EVENT)
	world.formId = nil
	early = early + stubs.fireEventWith(EVENT)
	check("A form event before the setup is harmless", early == 0)
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end
	check("the deferred setup finishes", TRB.Details.addonData.optionsPanelFinished == true)

	-- A copy of the module on its own, with a character table the checks can swap.
	local loadModule = assert(desktop.loadfile(ctx.addonDir .. "/Core/Functions/Forms.lua"))
	---@return table Forms
	---@return table data # Its TRB.Data
	---@return table addonData
	local function NewWatcher()
		local copy = { Functions = {}, Data = { character = {} }, Details = { addonData = { loaded = true } } }
		loadModule(ctx.addonName, copy)
		return copy.Functions.Forms, copy.Data, copy.Details.addonData
	end
	local ownFrames = #parity.ScriptsOf("Forms.lua", "OnEvent")
	---The frames copies of the module made, without the addon's own.
	local function Listeners()
		return #parity.ScriptsOf("Forms.lua", "OnEvent") - ownFrames
	end
	---Reports a form to the newest copy of the module only.
	local function Fire(formId)
		world.formId = formId
		local found = parity.ScriptsOf("Forms.lua", "OnEvent")
		local newest = found[#found]
		newest.script(newest.frame, EVENT)
	end
	local NAMES = { [1] = "one", [5] = "five", [8] = "five" }

	local Forms, data, addonData = NewWatcher()
	Forms:SetNames(NAMES, "none")
	Forms:Refresh()
	check("With no subscriber it listens to nothing", Listeners() == 0)
	check("A read without its event names the form", data.character.currentShapeshiftFormId == nil and data.character.currentShapeshiftForm == "none")

	local calls = {}
	local function Calls()
		local text = table.concat(calls, " ")
		wipe(calls)
		return text
	end
	Forms, data, addonData = NewWatcher()
	Forms:SetNames(NAMES, "none")
	Forms:OnEvent(function() calls[#calls + 1] = "event" end)
	Forms:OnChange(function(name, previousName) calls[#calls + 1] = "first:" .. tostring(name) .. "<" .. tostring(previousName) end)
	Forms:OnChange(function(name) calls[#calls + 1] = "second:" .. tostring(name) end)
	check("However many subscribe, one frame listens", Listeners() == 1)
	local listeners = parity.ScriptsOf("Forms.lua", "OnEvent")
	check("For the form event alone", listeners[#listeners].frame:IsEventRegistered(EVENT))

	Fire(nil)
	local text = Calls()
	check("The first event counts as a change, even with no form", text == "first:none<nil second:none event", text)
	Fire(1)
	text = Calls()
	check("A new form runs the change subscribers in order, then the event ones", text == "first:one<none second:one event", text)
	check("And is kept on the character", data.character.currentShapeshiftFormId == 1 and data.character.currentShapeshiftForm == "one")
	addonData.loaded = false
	Fire(5)
	check("After a failed load, a form event does nothing", Calls() == "" and data.character.currentShapeshiftFormId == 1)
	addonData.loaded = true
	Fire(1)
	text = Calls()
	check("The same form again runs only the event ones", text == "event", text)
	Fire(5)
	Fire(8)
	text = Calls()
	check("Two ids with one name are two forms", text == "first:five<one second:five event first:five<five second:five event", text)
	Fire(99)
	check("An id without a name takes the default", data.character.currentShapeshiftFormId == 99 and data.character.currentShapeshiftForm == "none")
	Calls()
	world.formId = 1
	Forms:Refresh()
	text = Calls()
	check("A read without its event runs only the change subscribers", text == "first:one<none second:one", text)
	Forms:Refresh()
	check("And none of them when nothing changed", Calls() == "")
	world.formId = nil
	Forms:Refresh()
	Calls()
	Forms:Reset()
	check("A reset takes the default form and runs nothing", data.character.currentShapeshiftForm == "none" and Calls() == "")
	Forms:Refresh()
	text = Calls()
	check("The next read counts as a change, even with no form", text == "first:none<none second:none" and data.character.currentShapeshiftFormId == nil, text)

	-- A specialization's cache brings its own character table, which may have no form yet or an old one.
	world.formId = nil
	data.character = {}
	Forms:Refresh()
	text = Calls()
	check("A new character table is read again, even with no form", text == "first:none<nil second:none" and data.character.currentShapeshiftForm == "none", text)
	data.character = { currentShapeshiftFormId = 1, currentShapeshiftForm = "one" }
	Forms:Refresh()
	text = Calls()
	check("So is one that kept an older form", text == "first:none<one second:none" and data.character.currentShapeshiftFormId == nil, text)

	Forms, data = NewWatcher()
	Forms:OnChange(function(name) calls[#calls + 1] = tostring(name) end)
	Fire(nil)
	check("Without names, no form is no change", Calls() == "")
	Fire(5)
	Fire(5)
	text = Calls()
	check("And a form changes the id alone, once", text == "nil" and data.character.currentShapeshiftFormId == 5 and data.character.currentShapeshiftForm == nil, text)

	-- The classes that follow the form. Only the Skyriding bars listen for it themselves.
	local followers = {
		mainline = { [11] = true },
		forever = { [1] = true, [5] = true, [11] = true },
		classic = { [1] = true, [5] = true, [11] = true },
		tbc = { [1] = true, [5] = true, [11] = true },
	}
	local follows = followers[TRB.Flavor.id][ctx.classId] == true
	check("The addon's watcher listens only for a class that follows the form", ownFrames == (follows and 1 or 0), ownFrames)

	-- What a new form does to a Druid's bars, in order.
	local druidForms = {
		forever = { [1] = "cat", [2] = "humanoid", [3] = "travel", [4] = "aquatic", [5] = "bear", [8] = "bear", [27] = "humanoid",
			[29] = "humanoid", [30] = "humanoid", [31] = "moonkin", [35] = "moonkin", [36] = "humanoid" },
		tbc = { [1] = "cat", [2] = "humanoid", [3] = "travel", [4] = "aquatic", [5] = "bear", [8] = "bear", [27] = "swiftFlight",
			[29] = "flight", [30] = "humanoid", [31] = "moonkin", [35] = "moonkin", [36] = "humanoid" },
		mainline = { [1] = "cat", [2] = "treeOfLife", [3] = "travel", [4] = "aquatic", [5] = "bear", [8] = "humanoid", [27] = "swiftFlight",
			[29] = "flight", [30] = "humanoid", [31] = "moonkin", [35] = "moonkin", [36] = "treant" },
	}
	druidForms.classic = druidForms.forever
	local expected = ctx.classId == 11 and druidForms[TRB.Flavor.id] or nil
	if expected ~= nil then
		local isMainline = TRB.Flavor.id == "mainline"
		local steps, depth = {}, 0
		---Records a call to a method, which still runs. What it calls in turn isn't recorded.
		local function Watch(owner, method, label)
			local inner = owner[method]
			owner[method] = function(...)
				if depth == 0 then
					steps[#steps + 1] = label
				end
				depth = depth + 1
				local results = { inner(...) }
				depth = depth - 1
				return unpack(results)
			end
		end
		Watch(TRB.Functions.BarVisibility, "MarkDirty", "dirty")
		Watch(TRB.Functions.Castbar, "SyncEnabledState", "castbar")
		if isMainline then
			Watch(TRB.Functions.Bar, "ApplyBarGroupsLayout", "layout")
			Watch(TRB.Functions.Class, "CheckCharacter", "check")
			Watch(TRB.Functions.Character, "ResetColorCaches", "colors")
			Watch(TRB.Functions.BarText, "CreateBarTextFrames", "frames")
			Watch(TRB.Functions.BarText, "InvalidateLookupMemoization", "text")
			Watch(TRB.Functions.Bar, "RefreshWrapperPositioning", "wrapper")
			Watch(TRB.Functions.Skyriding, "SyncEnabledState", "skyriding")
		end
		TRB.Functions.Class.TriggerResourceBarUpdates = function()
			if depth == 0 then
				steps[#steps + 1] = "redraw"
			end
		end
		local function Shift(formId)
			world.formId = formId
			wipe(steps)
			local _, handled = stubs.fireEventWith(EVENT)
			return table.concat(steps, " "), handled
		end
		local character = TRB.Data.character
		check("With no form it starts as humanoid", character.currentShapeshiftFormId == nil and character.currentShapeshiftForm == "humanoid")
		for formId, name in pairs(expected) do
			Shift(formId)
			check("Form " .. formId .. " is " .. name, character.currentShapeshiftFormId == formId and character.currentShapeshiftForm == name, character.currentShapeshiftForm)
			Shift(nil)
		end
		text = Shift(1)
		if isMainline then
			local redraw = "dirty check colors frames text redraw wrapper castbar skyriding"
			check("A form that borrows another specialization's settings lays the bars out, then redraws in order", text == "layout " .. redraw, text)
			Shift(3)
			text = Shift(nil)
			check("One that keeps the same settings only redraws", text == redraw, text)
			Shift(1)
		else
			check("A new form marks visibility dirty, redraws, and syncs the cast bar, once each", text == "dirty redraw castbar", text)
		end
		text = Shift(1)
		check("The same form again does none of them", text == "", text)
		if not isMainline then
			local constructedFor = TRB.Data.barConstructedForSpec
			TRB.Data.barConstructedForSpec = nil
			text = Shift(5)
			check("Before the bars exist a new form only marks visibility dirty", text == "dirty" and character.currentShapeshiftForm == "bear", text)
			TRB.Data.barConstructedForSpec = constructedFor
		end
		world.formId = 3
		stubs.fireEvents("PLAYER_ENTERING_WORLD", ctx.addonName)
		check("A loading screen reads the form again", character.currentShapeshiftFormId == 3 and character.currentShapeshiftForm == "travel", character.currentShapeshiftForm)
	end

	-- A Warrior's stance follows its place on the stance bar, so it is read on every form event.
	if ctx.classId == 1 and follows then
		local redraws = 0
		TRB.Functions.Class.TriggerResourceBarUpdates = function() redraws = redraws + 1 end
		---@return string stance
		---@return integer redraws
		local function Stance(index, event)
			world.index, redraws = index, 0
			stubs.fireEventWith(event or EVENT)
			return tostring(TRB.Data.character.currentStance), redraws
		end
		for index, name in ipairs({ "battle", "defensive", "berserker" }) do
			local stance, count = Stance(index)
			check("Stance " .. index .. " is " .. name .. " and redraws once", stance == name and count == 1, stance .. " " .. count)
			stance, count = Stance(index)
			check("And not again while it lasts", stance == name and count == 0, stance .. " " .. count)
		end
		local stance, count = Stance(1, "UPDATE_SHAPESHIFT_FORMS")
		check("So does a change to the stance bar", stance == "battle" and count == 1, stance .. " " .. count)
		world.index = 2
		stubs.fireEvents("PLAYER_ENTERING_WORLD", ctx.addonName)
		check("And a loading screen", TRB.Data.character.currentStance == "defensive", TRB.Data.character.currentStance)
		stance, count = Stance(0)
		check("No stance is none", stance == "nil" and count == 1, stance .. " " .. count)
	end

	return errors
end

return hooks
