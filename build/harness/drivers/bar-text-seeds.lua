-- Checks the default bar text that specializations gained over time. A list from before it gets it once, one that starts with
-- it or already has it keeps it once, and a list the player emptied stays empty.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
local errors = 0

---@param label string
---@param ok boolean
---@param note any
local function check(label, ok, note)
	print((ok and "PASS " or "FAIL ") .. label .. (ok and "" or ": " .. tostring(note)))
	errors = errors + (ok and 0 or 1)
end

---What a list holds: how often each text sits on each frame.
---@param displayText table
---@return table<string, integer> counts
local function CountTexts(displayText)
	local counts = {}
	for _, entry in ipairs(displayText.barText) do
		local key = tostring(entry.position and entry.position.relativeToFrame) .. " " .. tostring(entry.text)
		counts[key] = (counts[key] or 0) + 1
	end
	return counts
end

---How two lists differ, or nil.
---@param got table<string, integer>
---@param want table<string, integer>
---@return string?
local function Compare(got, want)
	for key, count in pairs(got) do
		if count ~= want[key] then
			return count .. " of " .. (want[key] or 0) .. " " .. key
		end
	end
	for key, count in pairs(want) do
		if got[key] == nil then
			return "0 of " .. count .. " " .. key
		end
	end
	return nil
end

---The first value of a specialization's settings that another version of them doesn't have, or has more of in a list.
---@param settings table
---@param after table
---@param path string
---@return string?
local function FindChange(settings, after, path)
	for key, value in pairs(settings) do
		local where = path .. "." .. tostring(key)
		local change = nil
		if type(value) == "table" and type(after[key]) == "table" then
			change = FindChange(value, after[key], where)
		elseif value ~= after[key] and not (type(value) == "table" and next(value) == nil) then
			change = where .. " was " .. tostring(value) .. ", is " .. tostring(after[key])
		end
		if change ~= nil then
			return change
		end
	end
	return #after > #settings and path .. " grew from " .. #settings .. " to " .. #after or nil
end

---The names of the flags in a list's default, in a fixed order.
---@param displayText table
---@return string[]
local function ListFlags(displayText)
	local flags = {}
	for flag, isSet in pairs(displayText.migrations or {}) do
		if isSet == true then
			flags[#flags + 1] = flag
		end
	end
	table.sort(flags)
	return flags
end

---The first of these flags that a list doesn't have.
---@param displayText table
---@param flags string[]
---@return string?
local function FindMissing(displayText, flags)
	for _, flag in ipairs(flags) do
		if (displayText.migrations or {})[flag] ~= true then
			return flag
		end
	end
	return nil
end

---A save in which only one class was played, with its default settings.
---@param TRB table
---@param className string
---@return table
local function PlayedSave(TRB, className)
	local save = TRB.Options[TRB.Data.classRegistry[className].classModuleName].LoadDefaultSettings(true)
	for _, other in pairs(TRB.Data.classRegistryByIds) do
		save[other.className] = other.className == className and save[className] or nil
	end
	save.flavor = TRB.Flavor.stampsSave and TRB.Flavor.id or nil
	local resets = save.manualUpdateChecks and save.manualUpdateChecks.midnightBarTextReset
	if resets ~= nil then
		resets[className] = true
	end
	return save
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
end

function hooks.afterLoad(ctx)
	local TRB = ctx.TRB
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
	TRB.Functions.News.Init = function() end
	local classEntry = TRB.Data.classRegistryByIds[ctx.classId]
	local className = classEntry.className
	local function DeepCopy(t) return TRB.Functions.Table:DeepCopy(t) end

	---Loads a save as a login does, up to the point where the bars would be built.
	---@param save table
	---@return table specs # The class's settings by specialization
	local function Login(save)
		local addonData = TRB.Details.addonData
		addonData.loaded, addonData.optionsPanelStarted = false, true
		TRB.Flavor.SetSavedVariables(save)
		ctx.stubs.fireEvents("ADDON_LOADED", ctx.addonName)
		addonData.loaded, addonData.optionsPanelStarted = false, false
		return TRB.Data.settings[className]
	end

	local full = PlayedSave(TRB, className)
	local flags, rounds, total = {}, 0, 0
	for _, specEntry in ipairs(classEntry.specs) do
		flags[specEntry.specName] = ListFlags(full[className][specEntry.specName].displayText)
		rounds, total = math.max(rounds, #flags[specEntry.specName]), total + #flags[specEntry.specName]
	end

	-- One addition at a time per specialization, to lists that are otherwise marked and empty, in a save that has been through a login.
	Login(DeepCopy(full))
	local played = DeepCopy(TRB.Data.settings)
	for round = 1, rounds do
		local save = DeepCopy(played)
		for specName, names in pairs(flags) do
			local displayText = save[className][specName].displayText
			displayText.barText = {}
			if names[round] ~= nil then
				displayText.migrations[names[round]] = nil
			end
		end
		local specs = Login(save)
		local first = {}
		for _, specEntry in ipairs(classEntry.specs) do
			local specName = specEntry.specName
			local displayText, flag = specs[specName].displayText, flags[specName][round]
			first[specName] = CountTexts(displayText)
			if flag == nil then
				check(specName .. ": an emptied list stays empty (" .. round .. ")", #displayText.barText == 0, #displayText.barText)
			else
				local wants, wrong = CountTexts(full[className][specName].displayText), nil
				for key, count in pairs(first[specName]) do
					wrong = wrong or (count ~= wants[key] and count .. " of " .. (wants[key] or 0) .. " " .. key or nil)
				end
				check(specName .. ": a list from before " .. flag .. " gets its text once", #displayText.barText > 0 and wrong == nil, wrong or "nothing was added")
				check(specName .. ": and is marked", FindMissing(displayText, flags[specName]) == nil, FindMissing(displayText, flags[specName]))
			end
		end
		specs = Login(DeepCopy(TRB.Data.settings))
		local changed = nil
		for specName, counts in pairs(first) do
			local difference = Compare(CountTexts(specs[specName].displayText), counts)
			changed = changed or (difference and specName .. " " .. difference)
		end
		check("the next login adds nothing (" .. round .. ")", changed == nil, changed)
	end

	-- A class that was never played: missing from the save, there and empty, or with the default bar text of a version that
	-- didn't mark it. The last one is new to the reset for 12.0 as well.
	local cases = {
		{ "a class the save doesn't have", function(save) save[className] = nil end },
		{ "a class the save has empty", function(save)
			for _, specEntry in ipairs(classEntry.specs) do save[className][specEntry.specName] = {} end
		end },
		{ "a class the save has with unmarked bar text", function(save)
			for _, specEntry in ipairs(classEntry.specs) do
				local displayText = save[className][specEntry.specName].displayText
				displayText.migrations = nil
				for _, entry in ipairs(displayText.barText) do entry.fontSize = 33 end
			end
		end },
	}
	if full.manualUpdateChecks ~= nil and full.manualUpdateChecks.midnightBarTextReset ~= nil then
		cases[#cases + 1] = { "a class from before 12.0", function(save)
			save.manualUpdateChecks.midnightBarTextReset[className] = nil
			for _, specEntry in ipairs(classEntry.specs) do save[className][specEntry.specName].displayText.migrations = nil end
		end }
	end
	for _, case in ipairs(cases) do
		local save = DeepCopy(full)
		case[2](save)
		local specs, wrong, unmarked = Login(save), nil, nil
		for _, specEntry in ipairs(classEntry.specs) do
			local specName = specEntry.specName
			local difference = Compare(CountTexts(specs[specName].displayText), CountTexts(full[className][specName].displayText))
			wrong = wrong or (difference and specName .. " " .. difference)
			unmarked = unmarked or FindMissing(specs[specName].displayText, flags[specName])
		end
		check(case[1] .. " starts with the default bar text once", wrong == nil, wrong)
		check(case[1] .. ": what is in it is marked", unmarked == nil, unmarked)
	end
	-- What a specialization exports holds only what the options know, without the keys that older migrations look for.
	local specs = Login(DeepCopy(full))
	for _, specEntry in ipairs(classEntry.specs) do
		local specName = specEntry.specName
		local export = TRB.Functions.IO:BuildSpecProfileExportConfiguration("Shared", specEntry.classId, specEntry.specId, DeepCopy(specs[specName]))
		local profile = export ~= nil and export.profiles.list.Shared or {}
		local sent = profile[className] and DeepCopy(profile[className][specName]) or {}
		TRB.Flavor.PortForwardSettings(profile)
		local change = sent.displayText == nil and "nothing was exported" or FindChange(sent, profile[className][specName], specName)
		check(specName .. ": an export comes in as it went out", change == nil, change)
	end
	print("    " .. className .. ": " .. total .. " additions")

	-- For the login that follows: of the other classes, every second one was never played, and the rest have empty lists from before all additions.
	hooks.save = DeepCopy(full)
	for _, other in pairs(TRB.Data.classRegistryByIds) do
		if other ~= classEntry and (other.classId + ctx.classId) % 2 == 1 then
			hooks.save[other.className] = PlayedSave(TRB, other.className)[other.className]
			for _, specEntry in ipairs(other.specs) do
				local displayText = hooks.save[other.className][specEntry.specName].displayText
				displayText.barText, displayText.migrations = {}, nil
			end
		end
	end
	TRB.Flavor.SetSavedVariables(hooks.save)
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	-- Opening another class's options fills in its defaults. What only its own login adds has to stay owed.
	local wrong, claimed, unmarked = nil, nil, nil
	for _, other in pairs(TRB.Data.classRegistryByIds) do
		if other.classId ~= ctx.classId then
			local full = PlayedSave(TRB, other.className)[other.className]
			local settings, wasPlayed, before = TRB.Data.settings, (other.classId + ctx.classId) % 2 == 1, {}
			settings[other.className] = settings[other.className] or {}
			for _, specEntry in ipairs(wasPlayed and other.specs or {}) do
				before[specEntry.specName] = TRB.Functions.Table:DeepCopy(settings[other.className][specEntry.specName].displayText)
			end
			TRB.Functions.Character:EnsureSpecSettings(other.className)
			for _, specEntry in ipairs(other.specs) do
				local specName = specEntry.specName
				local label, displayText = other.className .. " " .. specName .. " ", settings[other.className][specName].displayText
				local names = ListFlags(full[specName].displayText)
				if wasPlayed then
					local difference = Compare(CountTexts(displayText), CountTexts(before[specName]))
					wrong = wrong or (difference and label .. difference)
					for _, flag in ipairs(names) do
						if (displayText.migrations or {})[flag] and not (before[specName].migrations or {})[flag] then
							claimed = claimed or label .. flag
						end
					end
				else
					local difference = Compare(CountTexts(displayText), CountTexts(full[specName].displayText))
					wrong = wrong or (difference and label .. difference)
					unmarked = unmarked or (FindMissing(displayText, names) and label .. FindMissing(displayText, names))
				end
			end
		end
	end
	check("Another class's options change no list, and start new ones with the default bar text once", wrong == nil, wrong)
	check("They mark what is in a new list", unmarked == nil, unmarked)
	check("They don't mark what a list from before still misses", claimed == nil, claimed)
	return errors
end

return hooks
