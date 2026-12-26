-- Checks that an error while the settings load costs no settings: nothing runs after it, the logout gives the client the
-- save back as it was, with the flavor's stamp, and the next login has every setting again.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
local errors = 0
local WIDTH = 321
local className, specName

---@param label string
---@param ok boolean
local function check(label, ok)
	print((ok and "PASS " or "FAIL ") .. label)
	if not ok then
		errors = errors + 1
	end
end

---The width the save holds for the specialization, as its profile has it once there are profiles.
---@param save table
---@return any
local function SavedWidth(save)
	local list = save.profiles and save.profiles.list
	local piece = list and list.Default and list.Default[className] or save[className]
	return piece and piece[specName] and piece[specName].bar and piece[specName].bar.width
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
end

function hooks.afterLoad(ctx)
	local TRB = ctx.TRB
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
	TRB.Functions.News.Init = function() end

	local classEntry = TRB.Data.classRegistryByIds[ctx.classId]
	className, specName = classEntry.className, classEntry.specs[1].specName
	local save = TRB.Options[classEntry.classModuleName].LoadDefaultSettings(true)
	for _, other in pairs(TRB.Data.classRegistryByIds) do
		save[other.className] = other == classEntry and save[className] or nil
	end
	save[className][specName].bar.width = WIDTH
	save.flavor = TRB.Flavor.stampsSave and TRB.Flavor.id or nil
	TRB.Flavor.SetSavedVariables(save)

	local Settings = TRB.Functions.Settings
	local portForward = Settings.PortForwardSettings
	Settings.PortForwardSettings = function() error("a step that fails") end

	-- The errors of this session are what it is about, so they are counted instead of printed.
	local basePrint, raised = desktop.print, {}
	desktop.print = function(text)
		if tostring(text):match("^EVENT ERROR") or tostring(text):match("^TIMER ERROR") then
			raised[#raised + 1] = tostring(text)
		end
	end
	ctx.stubs.fireEvents("ADDON_LOADED,PLAYER_LOGIN,PLAYER_ENTERING_WORLD,PLAYER_LOGOUT", ctx.addonName)
	desktop.print = basePrint
	Settings.PortForwardSettings = portForward

	check("the step's error is the only one", #raised == 1 and raised[1]:find("a step that fails", 1, true) ~= nil)
	local left = TRB.Flavor.GetSavedVariables()
	check("the logout keeps the save", left ~= nil and SavedWidth(left) == WIDTH)
	check("the save has the flavor's stamp", left ~= nil and left.flavor == (TRB.Flavor.stampsSave and TRB.Flavor.id or nil))
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	check("the next login has the setting", TRB.Data.settings[className] ~= nil and TRB.Data.settings[className][specName].bar.width == WIDTH)
	ctx.stubs.fireEventWith("PLAYER_LOGOUT")
	check("and its logout saves it", SavedWidth(TRB.Flavor.GetSavedVariables()) == WIDTH)
	return errors
end

return hooks
