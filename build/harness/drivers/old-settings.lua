-- Checks that settings from older versions (12.0 and later on Mainline) get through a login, and through every step of the
-- flavor twice as there: once as the save, once as its profile. An error in a step used to cost every setting.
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

---A save as it was before profiles, where the classes that were never played are there and empty.
---@param TRB table
---@return table
local function EmptySave(TRB)
	local save = { core = {}, flavor = TRB.Flavor.stampsSave and TRB.Flavor.id or nil }
	for _, classEntry in pairs(TRB.Data.classRegistryByIds) do
		save[classEntry.className] = {}
		for _, specEntry in ipairs(classEntry.specs) do
			save[classEntry.className][specEntry.specName] = {}
		end
	end
	return save
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
end

function hooks.afterLoad(ctx)
	local save = EmptySave(ctx.TRB)
	save.core.dataRefreshRate = 7
	local Flavor = ctx.TRB.Flavor
	Flavor.SetSavedVariables(save)
	local PortLiveSettings = Flavor.PortLiveSettings
	if PortLiveSettings ~= nil then
		Flavor.PortLiveSettings = function(settings)
			hooks.ported = settings
			PortLiveSettings(settings)
		end
	end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local errors = 0
	---@param label string
	---@param value any
	---@param expected any
	local function check(label, value, expected)
		print((value == expected and "PASS " or "FAIL ") .. label .. (value == expected and "" or ": " .. tostring(value)))
		errors = errors + (value == expected and 0 or 1)
	end

	local bare = {}
	for className, specs in pairs(TRB.Data.settings) do
		for specName, piece in pairs(TRB.Data.classRegistry[className] and specs or {}) do
			if Read(piece, "healthBar", "height") == nil or #(Read(piece, "displayText", "barText") or {}) == 0 then
				bare[#bare + 1] = className .. " " .. specName
			end
		end
	end
	check("A login with classes that were never played keeps a setting", TRB.Data.settings.core.dataRefreshRate, 7)
	check("and gives every specialization its Health bar and texts", table.concat(bare, ", "), "")

	local reordered = {}
	for _, classEntry in pairs(TRB.Data.classRegistryByIds) do
		local defaults = TRB.Options[classEntry.classModuleName].LoadDefaultSettings(true)[classEntry.className]
		for _, specEntry in ipairs(classEntry.specs) do
			for _, list in ipairs({ "nodeOrder", "gradientOrder" }) do
				local loaded = Read(TRB.Data.settings, classEntry.className, specEntry.specName, "colors", "shared", list)
				local default = Read(defaults, specEntry.specName, "colors", "shared", list)
				if table.concat(loaded or {}, " ") ~= table.concat(default or {}, " ") then
					reordered[#reordered + 1] = classEntry.className .. " " .. specEntry.specName .. " " .. list
				end
			end
		end
	end
	check("and its Color Indicators in a new install's order", table.concat(reordered, ", "), "")

	---@param save table
	---@param ... string # Where the setting is that has to arrive
	---@return any
	local function Upgrade(save, ...)
		local ok, err = desktop.pcall(function()
			TRB.Flavor.SetSavedVariables(save)
			TRB.Functions.Settings:PortForwardSettings(save)
			save = TRB.Functions.Table:DeepCopy(save)
			TRB.Functions.Settings:PortForwardSettings(save)
		end)
		return ok and Read(save, ...) or err
	end

	if TRB.Flavor.id == "mainline" then
		local save = EmptySave(TRB)
		save.priest.holy = { bars = {}, textures = {}, displayText = {} }
		save.core.dataRefreshRate = 7
		check("An import of a class that was never played gets through", Upgrade(save, "core", "dataRefreshRate"), 7)

		-- Until 12.0.1.28 a bar's visibility was a word, alone and later in a table. Two bars were split off from the second one.
		for _, bar in ipairs({ { "priest", "holy", "holyWords" }, { "evoker", "augmentation", "ebonMight" } }) do
			local className, specName, key = bar[1], bar[2], bar[3]
			for _, isGlobal in ipairs({ false, true }) do
				for shape, entry in pairs({
					["a word"] = "combat",
					["a word in a table"] = { visibility = "combat", smooth = false },
					["the conditions beside an old word"] = { visibility = "always", neverShow = false, conditions = { inCombat = true }, smooth = false },
				}) do
					save = EmptySave(TRB)
					save.core.displayBar = { secondary = isGlobal and entry or "always" }
					save.core.global = { [className] = { [specName] = { displayBar = isGlobal } } }
					save[className][specName] = {
						textures = {}, colors = { bar = {}, text = {} }, displayText = { barText = {} }, displayBar = { primary = "always", secondary = isGlobal and "always" or entry },
					}
					check(key .. " takes over " .. shape .. (isGlobal and " from Global Options" or ""), Upgrade(save, className, specName, "displayBar", key, "conditions", "inCombat"), true)
				end
			end
		end

		save = EmptySave(TRB)
		save.priest.holy = { displayBar = { primary = "always", holyWords = "never" } }
		check("A word that holyWords kept is read again", Upgrade(save, "priest", "holy", "displayBar", "holyWords", "neverShow"), true)

		-- A resource bar that was moved before anchors came kept its older position, and some classes drew it there.
		local live, UnitClassBase = TRB.Data.settings, desktop.UnitClassBase
		check("The login ports the live settings", hooks.ported, live)
		for _, isGlobal in ipairs({ false, true }) do
			---@param className string
			---@param specName string
			---@param barKey string
			---@return string
			local function PortPlace(className, specName, barKey)
				live.core.global[className][specName].bar = isGlobal
				local bar = isGlobal and live.core.bar or live[className][specName].bar
				bar.xPos, bar.yPos = -247, -150
				bar.anchor = { barKey = barKey, anchorPoint = "CENTER", attachPoint = "CENTER", xOffset = 0, yOffset = -200 }
				desktop.UnitClassBase = function() return className:upper() end
				TRB.Flavor.PortLiveSettings(live)
				desktop.UnitClassBase = UnitClassBase
				return bar.anchor.xOffset .. ", " .. bar.anchor.yOffset
			end
			local label = isGlobal and " by Global Options" or ""
			for _, bar in ipairs({ { "druid", "guardian" }, { "evoker", "preservation" }, { "paladin", "holy" } }) do
				check("The " .. bar[1] .. "'s resource bar stays where it was drawn" .. label, PortPlace(bar[1], bar[2], "screen"), "-247, -150")
				check("and one on another bar stays on it" .. label, PortPlace(bar[1], bar[2], "health"), "0, -200")
			end
			check("A class that drew it by its anchor keeps that" .. label, PortPlace("hunter", "survival", "screen"), "0, -200")
		end
	end

	return errors
end

return hooks
