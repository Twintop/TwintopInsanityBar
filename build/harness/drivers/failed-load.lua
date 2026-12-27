-- Checks that an error while the settings load costs no settings: nothing runs after it, the logout gives the client the
-- save back as it was, with the flavor's stamp, and the next login has every setting again.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
local errors = 0
local WIDTH = 321
local className, specName

-- What the frames of the classes and of Core listen to from the file's load on.
local LATER = "PLAYER_LOGIN,PLAYER_ENTERING_WORLD,UPDATE_SHAPESHIFT_FORM,UPDATE_SHAPESHIFT_FORMS,TRAIT_CONFIG_UPDATED,"
	.. "PLAYER_TALENT_UPDATE,CHARACTER_POINTS_CHANGED,PLAYER_SPECIALIZATION_CHANGED,SPELLS_CHANGED,PLAYER_EQUIPMENT_CHANGED,"
	.. "RUNE_POWER_UPDATE,PLAYER_REGEN_DISABLED,PLAYER_REGEN_ENABLED,PLAYER_TARGET_CHANGED,CHALLENGE_MODE_START,PLAYER_LOGOUT"

---@param label string
---@param ok boolean
local function check(label, ok)
	print((ok and "PASS " or "FAIL ") .. label)
	if not ok then
		errors = errors + 1
	end
end

---@param a any
---@param b any
---@return boolean # Whether both hold the same values
local function Same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in pairs(a) do
		if not Same(value, b[key]) then
			return false
		end
	end
	for key in pairs(b) do
		if a[key] == nil then
			return false
		end
	end
	return true
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
end

function hooks.afterLoad(ctx)
	local TRB = ctx.TRB
	local DeepCopy = function(t) return TRB.Functions.Table:DeepCopy(t) end
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
	TRB.Functions.News.Init = function() end

	local classEntry = TRB.Data.classRegistryByIds[ctx.classId]
	className, specName = classEntry.className, classEntry.specs[1].specName
	local save = TRB.Options[classEntry.classModuleName].LoadDefaultSettings(true)
	for _, other in pairs(TRB.Data.classRegistryByIds) do
		save[other.className] = other == classEntry and save[className] or nil
	end
	save[className][specName].bar.width = WIDTH

	TRB.Data.settings = DeepCopy(save)
	TRB.Functions.Profiles:SeedFromLegacy()
	local saves = { { "from before profiles", save }, { "with profiles", TRB.Data.settings } }
	TRB.Data.settings = {}

	-- The first is a step of the flavor's migrations, the second comes after the save is merged into the defaults.
	local Settings = TRB.Functions.Settings --[[@as table<string, any>]]
	local form, session = 0, 0
	desktop.GetShapeshiftFormID = function() return form end

	for _, stored in ipairs(saves) do
		for _, name in ipairs({ "PortForwardSettings", "AutoLinkGlobalVisibilityPresets" }) do
			local label = "a save " .. stored[1] .. ", an error in " .. name .. ": "
			local before = DeepCopy(stored[2])
			before.flavor = TRB.Flavor.stampsSave and TRB.Flavor.id or nil
			TRB.Flavor.SetSavedVariables(DeepCopy(before))

			local base = Settings[name]
			Settings[name] = function()
				-- What ran before the error has changed the save by now.
				TRB.Flavor.GetSavedVariables()[className][specName].bar = nil
				error("a step that fails")
			end
			-- The errors of these sessions are what they are about, so they are counted instead of printed.
			local basePrint, raised, warnings = desktop.print, {}, 0
			local warning = TRB.Localization["SettingsNotLoadedChatMessage"]
			desktop.print = function(text)
				if tostring(text):match("^EVENT ERROR") or tostring(text):match("^TIMER ERROR") then
					raised[#raised + 1] = tostring(text)
				elseif text == warning then
					warnings = warnings + 1
				end
			end
			session, form = session + 1, form == 1 and 5 or 1
			TRB.Data.character.specId = (session - 1) % #classEntry.specs + 1
			ctx.stubs.fireEvents("ADDON_LOADED", ctx.addonName)
			ctx.stubs.fireEvents(LATER, ctx.addonName)
			local loginWarnings = warnings
			TRB.Options.OptionsFrame:Show()
			desktop.print = basePrint
			Settings[name] = base

			for i = 2, #raised do
				print("    " .. raised[i]:sub(1, 400))
			end
			check(label .. "it is the only one", #raised == 1 and raised[1]:find("a step that fails", 1, true) ~= nil)
			-- The login's line comes once per session of the client, which all of these share.
			check(label .. "the first login says so", loginWarnings == (session == 1 and 1 or 0))
			check(label .. "the options window says so and stays closed", warnings == loginWarnings + 1 and not TRB.Options.OptionsFrame:IsShown())
			check(label .. "nothing else starts", not TRB.Details.addonData.loaded and not TRB.Details.addonData.optionsPanelStarted)
			-- Once there are profiles, the next login takes every setting from them again.
			local left = TRB.Flavor.GetSavedVariables() or {}
			check(label .. "the logout keeps the settings", Same(before.profiles and left.profiles or left, before.profiles or before))
			check(label .. "and the flavor's stamp", left.flavor == before.flavor)
		end
	end
	TRB.Data.character.specId = 1
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	check("the next login has the setting", TRB.Data.settings[className] ~= nil and TRB.Data.settings[className][specName].bar.width == WIDTH)
	ctx.stubs.fireEventWith("PLAYER_LOGOUT")
	local list = TRB.Flavor.GetSavedVariables().profiles.list
	check("and its logout saves it", list.Default[className][specName].bar.width == WIDTH)
	return errors
end

return hooks
