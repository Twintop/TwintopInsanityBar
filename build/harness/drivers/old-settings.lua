-- Checks that settings from older versions (12.0 and later on Mainline) go through every step of the flavor without an
-- error, twice as at a login: once for the save, once for its profile. An error there used to cost every setting.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}

---@param t any
---@param ... string
---@return any
local function Read(t, ...)
	for _, key in ipairs({ ... }) do
		t = type(t) == "table" and t[key] or nil
	end
	return t
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local errors = 0
	---@param label string
	---@param save table
	---@param read fun(save: table): any # A setting of the save, to see it arrive
	---@param expected any
	local function check(label, save, read, expected)
		local ok, err = desktop.pcall(function()
			TRB.Functions.Settings:PortForwardSettings(save)
			TRB.Functions.Settings:PortForwardSettings(save)
		end)
		if ok and read(save) == expected then
			print("PASS " .. label)
		else
			errors = errors + 1
			print("FAIL " .. label .. ": " .. tostring(ok and read(save) or err))
		end
	end

	---A save as it was before profiles, where the classes that were never played are there and empty.
	---@return table
	local function EmptySave()
		local save = { core = {} }
		for _, classEntry in pairs(TRB.Data.classRegistryByIds) do
			save[classEntry.className] = {}
			for _, specEntry in ipairs(classEntry.specs) do
				save[classEntry.className][specEntry.specName] = {}
			end
		end
		return save
	end

	local save = EmptySave()
	save.core.dataRefreshRate = 7
	check("classes that were never played", save, function(s) return Read(s, "core", "dataRefreshRate") end, 7)

	if TRB.Flavor.id == "mainline" then
		save = EmptySave()
		save.evoker.augmentation = {
			textures = {}, colors = { bar = {}, text = {} }, displayText = { barText = {} }, displayBar = { primary = "always", secondary = "never" },
		}
		check("Augmentation with its Essence visibility as a word (before 12.0.1.3)", save, function(s)
			return Read(s, "evoker", "augmentation", "displayBar", "ebonMight", "neverShow")
		end, true)
	end

	return errors
end

return hooks
