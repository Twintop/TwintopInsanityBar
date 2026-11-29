-- Checks the shared shapeshift form watcher: its one frame, when and in what order its subscribers run, the form it writes to
-- the character once forms are named, a replaced character table, Refresh, and FormSync following it.
local desktop = _G --[[@as table<string, any>]]
local debug = desktop.debug
local parity = desktop.require("drivers.parity")

local hooks = {}

-- The frames the addon made and the shapeshift form the client reports.
local drv = { frames = {}, formId = nil }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	local G = desktop
	local innerCreate = G.CreateFrame
	G.CreateFrame = function(...)
		local frame = innerCreate(...)
		drv.frames[#drv.frames + 1] = frame
		return frame
	end
	G.GetShapeshiftFormID = function() return drv.formId end
end

function hooks.afterLoad(ctx)
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup before optionsPanelFinished.
	ctx.TRB.Functions.News.Init = function() end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local Forms = TRB.Functions.Forms
	local errors = 0
	local function check(label, ok)
		print((ok and "PASS " or "FAIL ") .. label)
		if not ok then
			errors = errors + 1
		end
	end
	local function try(label, fn)
		local ok, err = xpcall(fn, function(e) return debug.traceback(tostring(e), 2) end)
		if not ok then
			errors = errors + 1
			print("DRIVER ERROR " .. label .. "\n    " .. tostring(err):gsub("\n", "\n    "))
		end
	end

	-- The frames listening for a form change, by the file that made their handler.
	local watcher, watchers, formSyncFrames = nil, 0, 0
	for _, frame in ipairs(drv.frames) do
		local scripts = rawget(frame, "__scripts")
		local events = rawget(frame, "__events")
		local fn = scripts ~= nil and scripts.OnEvent or nil
		if fn ~= nil and events ~= nil and events["UPDATE_SHAPESHIFT_FORM"] then
			local source = debug.getinfo(fn, "S").source
			if source:find("Forms%.lua$") then
				watcher = frame
				watchers = watchers + 1
			elseif source:find("Snapshot%.lua$") then
				formSyncFrames = formSyncFrames + 1
			end
		end
	end
	check("one watcher frame listens for form changes", watchers == 1)
	check("and FormSync has no frame of its own", formSyncFrames == 0)
	if watcher == nil then
		return errors
	end

	-- Only the watcher's handler runs, so a class module's own form handler can't answer for it.
	local function SetForm(formId)
		drv.formId = formId
		try("UPDATE_SHAPESHIFT_FORM", function() rawget(watcher, "__scripts").OnEvent(watcher, "UPDATE_SHAPESHIFT_FORM") end)
	end

	-- A character table of the driver's own, as a specialization's cache hands the addon a new one.
	local realCharacter = TRB.Data.character
	local character = {}
	TRB.Data.character = character

	local calls = {}
	try("OnChange", function()
		Forms:OnChange(function(formId, formName, oldFormId, oldFormName)
			calls[#calls + 1] = { "first", formId, formName, oldFormId, oldFormName }
		end)
		Forms:OnChange(function(formId, formName, oldFormId, oldFormName)
			calls[#calls + 1] = { "second", formId, formName, oldFormId, oldFormName }
		end)
	end)
	---Whether the subscribers ran once each, in order, with these arguments.
	local function Ran(formId, formName, oldFormId, oldFormName)
		local ok = #calls == 2
		for i, who in ipairs({ "first", "second" }) do
			local call = calls[i]
			ok = ok and call ~= nil and call[1] == who and call[2] == formId and call[3] == formName and call[4] == oldFormId and call[5] == oldFormName
		end
		calls = {}
		return ok
	end
	local function Quiet()
		local quiet = #calls == 0
		calls = {}
		return quiet
	end

	-- Without form names, as for a class whose display doesn't follow its form.
	SetForm(nil)
	check("no form on a new character changes nothing", Quiet())
	SetForm(28)
	check("a new form runs the subscribers in the order they registered", Ran(28, nil, nil, nil))
	check("and leaves the character's form fields to the class module", character.currentShapeshiftFormId == nil and character.currentShapeshiftForm == nil)
	SetForm(28)
	check("the same form again runs nothing", Quiet())
	SetForm(nil)
	check("leaving every form runs them too", Ran(nil, nil, 28, nil))

	-- With form names, as a Druid supplies them.
	try("SetNames", function() Forms:SetNames({ [1] = "cat", [5] = "bear", [31] = "moonkin" }, "humanoid") end)
	TRB.Data.character = {}
	character = TRB.Data.character
	SetForm(nil)
	check("a form not yet named counts as a change, though its id didn't", Ran(nil, "humanoid", nil, nil))
	check("and no form takes the default name", character.currentShapeshiftForm == "humanoid")
	SetForm(nil)
	check("once named, the same form runs nothing", Quiet())
	SetForm(1)
	check("a form change passes the new and old forms", Ran(1, "cat", nil, "humanoid") and character.currentShapeshiftFormId == 1 and character.currentShapeshiftForm == "cat")
	SetForm(5)
	check("from one form straight to another", Ran(5, "bear", 1, "cat"))
	SetForm(99)
	check("a form the map leaves out takes the default name", Ran(99, "humanoid", 5, "bear") and character.currentShapeshiftFormId == 99)
	SetForm(0)
	check("as does form 0", Ran(0, "humanoid", 99, "humanoid"))

	-- A specialization's cache replaces the character table, and Refresh reads the form into the new one.
	SetForm(31)
	calls = {}
	TRB.Data.character = {}
	character = TRB.Data.character
	try("Refresh", function() Forms:Refresh() end)
	check("Refresh reads the form into a replaced character table", Ran(31, "moonkin", nil, nil) and character.currentShapeshiftFormId == 31 and character.currentShapeshiftForm == "moonkin")
	try("Refresh", function() Forms:Refresh() end)
	check("and runs nothing when the form is the same", Quiet())
	drv.formId = 1
	try("Refresh", function() Forms:Refresh() end)
	check("Refresh needs no event to see a change", Ran(1, "cat", 31, "moonkin"))

	-- FormSync follows the watcher: its buff is up in its form and down out of it.
	local buff = { isActive = false, isCustom = false, initialized = 0, resets = 0 }
	function buff:InitializeCustomSimple()
		self.isActive, self.isCustom = true, true
		self.initialized = self.initialized + 1
	end
	function buff:Reset()
		self.isActive, self.isCustom = false, false
		self.resets = self.resets + 1
	end
	local snapshot = { buff = buff, spell = { attributes = { formId = 28 } } }
	local redraws = 0
	local triggerUpdates = TRB.Functions.Class.TriggerResourceBarUpdates
	TRB.Functions.Class.TriggerResourceBarUpdates = function() redraws = redraws + 1 end
	local constructed = TRB.Data.barConstructedForSpec
	TRB.Data.barConstructedForSpec = constructed or "driver"
	local sync = TRB.Classes.FormSync:New(function() return snapshot end)
	SetForm(28)
	check("FormSync marks its buff when the watcher reports its form", buff.isActive and buff.initialized == 1 and redraws == 1)
	SetForm(28)
	check("a form event that changes nothing leaves it alone", buff.initialized == 1 and redraws == 1)
	SetForm(5)
	check("another form ends it", not buff.isActive and buff.resets == 1 and redraws == 2)
	buff:Reset()
	drv.formId = 28
	character.currentShapeshiftFormId = 28
	try("Sync", function() sync:Sync() end)
	check("and a direct Sync still reads the form itself", buff.isActive and buff.initialized == 2)

	TRB.Functions.Class.TriggerResourceBarUpdates = triggerUpdates
	TRB.Data.barConstructedForSpec = constructed
	TRB.Data.character = realCharacter

	return errors
end

return hooks
