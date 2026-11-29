-- Checks Color Indicator text targets: a met row's color resolving per text color in list order, Not Active, the bar text
-- repaint a change asks for, every specialization's runtime painting it, and the Text section of a row's target menu.
local desktop = _G --[[@as table<string, any>]]
local debug = desktop.debug
local parity = desktop.require("drivers.parity")

local hooks = {}
local ROW_A, ROW_B = "FF111111", "FF222222"

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
end

function hooks.afterLoad(ctx)
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup before optionsPanelFinished.
	ctx.TRB.Functions.News.Init = function() end
end

-- A menu description that records what it was asked to draw.
local function NewDesc(label, kind)
	local d = { label = label, kind = kind, children = {} }
	local function add(child) d.children[#d.children + 1] = child return child end
	function d:CreateTitle(text) return add(NewDesc(text, "title")) end
	function d:CreateDivider() return add(NewDesc(nil, "divider")) end
	function d:CreateButton(text, fn) local c = add(NewDesc(text, "button")) c.fn = fn return c end
	function d:CreateCheckbox(text, isSelected, setSelected)
		local c = add(NewDesc(text, "checkbox"))
		c.isSelected, c.setSelected = isSelected, setSelected
		return c
	end
	function d:SetScrollMode() end
	function d:AddInitializer(initializer) self.initializer = initializer end
	return d
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local Color = TRB.Functions.Color
	local L = TRB.Localization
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

	TRB.Functions.Bar.UpdateHealthBar = function() end
	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_SETUP_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end
	check("the deferred setup finishes", TRB.Details.addonData.optionsPanelFinished == true)

	-- Resolution: rows of the driver's own, so no class's conditions are needed.
	local shared = {
		nodeOrder = { "driverA", "driverB" },
		indicatorColors = {
			driverA = { enabled = true, color = ROW_A, targets = { text = { current = true, bar = true } } },
			driverB = { enabled = true, color = ROW_B, targets = { text = { current = true, casting = true }, healthBar = { border = true } } },
		},
	}
	local conditions = {}
	local resolved = TRB.Data.resolvedIndicators
	---Resolves the driver's rows, returning whether the pass asked for a bar text repaint.
	local function Resolve(a, b)
		conditions.driverA, conditions.driverB = a, b
		TRB.Data.lookupDirty = false
		try("ApplyIndicatorColors", function() Color:ApplyIndicatorColors(shared, conditions, nil) end)
		return TRB.Data.lookupDirty == true
	end

	local dirty = Resolve(false, false)
	check("no met row resolves no text color", next(resolved.text) == nil and not dirty)
	---Whether a resolve pass left the lookups' memo of what they last wrote in place.
	local function KeepsMemo(a, b)
		TRB.Data.prevLookupState = { driverMemo = { 1, "FFFFFFFF" } }
		Resolve(a, b)
		return TRB.Data.prevLookupState.driverMemo ~= nil
	end
	check("a pass that changes a text color clears the lookups' memo, so each one repaints", not KeepsMemo(false, true))
	check("and a pass that changes none keeps it", KeepsMemo(false, true))
	Resolve(false, false)
	check("and a text color reads as its own setting", Color:GetResolvedTextColor("current", "FFABCDEF") == "FFABCDEF")
	dirty = Resolve(false, true)
	check("a met row gives its color to each text color it targets", resolved.text.current == ROW_B and resolved.text.casting == ROW_B)
	check("and asks for a bar text repaint", dirty)
	check("a bar it also targets still resolves", resolved.healthBar.border == ROW_B)
	check("a text color it doesn't target keeps its setting", Color:GetResolvedTextColor("overcap", "FFABCDEF") == "FFABCDEF")
	dirty = Resolve(false, true)
	check("resolving the same colors again asks for no repaint", not dirty and resolved.text.current == ROW_B)
	dirty = Resolve(true, true)
	check("the higher met row wins a text color both target", resolved.text.current == ROW_A and resolved.text.casting == ROW_B and dirty)
	check("a text color keyed like a bar's fill is still a plain color", resolved.text.bar == ROW_A)
	dirty = Resolve(true, false)
	check("a row that stops being met gives its text colors back", resolved.text.current == ROW_A and resolved.text.casting == nil and dirty)
	shared.indicatorColors.driverA.modifiers = { notActive = true }
	Resolve(true, false)
	check("Not Active turns a met row's text target off", resolved.text.current == nil)
	Resolve(false, false)
	check("and on while its condition isn't met", resolved.text.current == ROW_A)
	shared.indicatorColors.driverA.modifiers = nil
	shared.indicatorColors.driverB.enabled = false
	Resolve(false, true)
	check("a row that is off resolves nothing", resolved.text.current == nil and resolved.text.casting == nil)
	shared.indicatorColors.driverB.enabled = true
	Resolve(true, true)
	local realKey = resolved.compositeKey
	resolved.compositeKey = "driver_other"
	check("another specialization's resolved colors are ignored", Color:GetResolvedTextColor("current", "FFABCDEF") == "FFABCDEF")
	resolved.compositeKey = realKey
	dirty = Resolve(false, false)
	check("the last row ending asks for one more repaint", dirty and next(resolved.text) == nil)
	dirty = Resolve(false, false)
	check("and none after it", not dirty)

	-- Rows resolve only while a bar shows, so the bars hiding gives screen-bound text its own colors back.
	Resolve(true, true)
	TRB.Data.prevLookupState = { driverMemo = { 1, "FFFFFFFF" } }
	TRB.Data.lookupDirty = false
	try("HideAllBarGroups", function() TRB.Functions.BarVisibility:HideAllBarGroups(TRB.Data.snapshotData) end)
	check("the bars hiding drops every resolved text color", next(resolved.text) == nil and Color:GetResolvedTextColor("current", "FFABCDEF") == "FFABCDEF")
	check("and repaints the text", TRB.Data.lookupDirty == true and TRB.Data.prevLookupState.driverMemo == nil)
	TRB.Data.prevLookupState = { driverMemo = { 1, "FFFFFFFF" } }
	TRB.Data.lookupDirty = false
	try("HideAllBarGroups", function() TRB.Functions.BarVisibility:HideAllBarGroups(TRB.Data.snapshotData) end)
	check("with nothing resolved, hiding again repaints nothing", TRB.Data.lookupDirty == false and TRB.Data.prevLookupState.driverMemo ~= nil)
	dirty = Resolve(true, true)
	check("and the next pass resolves the rows again", dirty and resolved.text.current == ROW_A)
	Resolve(false, false)

	-- The target menu: Text lists after every bar under its own title, with no Border Glow.
	local Indicators = TRB.Functions.OptionsUi.Indicators
	local character = TRB.Data.character
	local specSettings = TRB.Data.settings[character.className] and TRB.Data.settings[character.className][character.specName] or nil
	if specSettings ~= nil then
		local textDef = Indicators:BuildTextTargetDef({ { key = "current", label = "Driver Current" }, { key = "casting", label = "Driver Casting" } })
		local defs = nil
		try("BuildBarTargetDefs", function()
			defs = Indicators:BuildBarTargetDefs(specSettings, character.classId, character.specId, { textDef, { key = "resourceBar", label = "Driver Bar" } })
		end)
		check("the text target lists after every bar", defs ~= nil and defs[1].key == "resourceBar" and defs[#defs] == textDef)
		local targets = { text = { current = true } }
		local changed = 0
		---The menu a row draws, with its top-level labels in order and its Text submenu.
		local function Menu(isExcluded, offersEveryBar)
			local root = NewDesc("root", "root")
			try("BuildBarTargetMenu", function()
				Indicators:BuildBarTargetMenu(root, defs, isExcluded, offersEveryBar, function(barKey) return targets[barKey] end, function() changed = changed + 1 end)
			end)
			local count = #root.children
			local divider, submenu = root.children[count - 1], root.children[count]
			return root, divider, submenu
		end
		if defs ~= nil then
			local flatRoot, divider, submenu = Menu(function() return false end, true)
			local titled = false
			for _, child in ipairs(flatRoot.children) do
				titled = titled or (child.kind == "title" and child.label == L["IndicatorTargetText"])
			end
			check("a flat row's menu ends with a divider and one Text submenu, with no title of its own", divider ~= nil and divider.kind == "divider"
				and submenu ~= nil and submenu.kind == "button" and submenu.label == L["IndicatorTargetText"] and not titled)
			local labels = {}
			for _, child in ipairs(submenu ~= nil and submenu.children or {}) do
				labels[#labels + 1] = child.kind .. ":" .. tostring(child.label)
			end
			check("which lists the text colors and no Border Glow", table.concat(labels, ",") == "checkbox:Driver Current,checkbox:Driver Casting")
			local current, casting = submenu.children[1], submenu.children[2]
			check("with the row's targets ticked", current ~= nil and current.isSelected() == true and casting ~= nil and casting.isSelected() == false)
			try("pick", function() casting.setSelected() end)
			check("a pick turns the text target on and resyncs the row", targets.text.casting == true and changed == 1)

			local root = Menu(function(barDef, elemKey) return barDef.gradientExcluded ~= nil and barDef.gradientExcluded[elemKey] == true end, false)
			local offersText = false
			for _, child in ipairs(root.children) do
				offersText = offersText or child.label == L["IndicatorTargetText"]
			end
			check("a gradient row's menu offers no Text", not offersText)
		end
	end

	-- The runtimes: every specialization paints a resolved text color on the values that use it.
	local isTemplate = TRB.Flavor.id == "forever" or TRB.Flavor.id == "classic" or TRB.Flavor.id == "tbc"
	local isDruid = character.classId == 11
	-- Each live Druid specialization draws its own bars only in its form.
	local druidForms = { druid_balance = { 31, "moonkin" }, druid_feral = { 1, "cat" }, druid_guardian = { 5, "bear" }, druid_restoration = { 0, "humanoid" } }
	---Refreshes every lookup with the driver's rows resolved, as a tick does: nothing but the rows marks it changed.
	local function Lookup(a, b)
		Resolve(a, b)
		TRB.Data.activeVariables = nil
		try("RefreshLookupData", function() TRB.Functions.RefreshLookupData() end)
		return TRB.Data.lookup or {}
	end
	local function Painted(value, color)
		return type(value) == "string" and value:sub(1, 10) == "|c" .. color
	end
	---How many lookup values a color paints.
	local function CountPainted(lookup, color)
		local count = 0
		for _, value in pairs(lookup) do
			if Painted(value, color) then
				count = count + 1
			end
		end
		return count
	end
	shared.indicatorColors.driverA.targets = { text = { current = true } }
	shared.indicatorColors.driverB.targets = { text = { casting = true, rage = true, energy = true, manaBar = true, stagger = true } }
	-- The live specializations with a text color of their own, and the text it paints.
	local ownTextColors = { priest_shadow = "$mana", druid_balance = "$mana", shaman_elemental = "$mana", monk_brewmaster = "$stagger" }

	local entries = {}
	for _, entry in ipairs(TRB.Functions.Character:GetSpecRegistryEntriesOrdered()) do
		if entry.classId == ctx.classId then
			entries[#entries + 1] = entry
		end
	end
	for _, entry in ipairs(entries) do
		local label = entry.compositeKey
		if TRB.Data.character.compositeKey ~= entry.compositeKey then
			desktop.GetSpecialization = function() return entry.specId end
			desktop.C_SpecializationInfo.GetSpecialization = function() return entry.specId end
			stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
			for i = 1, 20 do
				local _, timerFailures = stubs.fireEvents("TRB_DRAIN_SPEC_" .. i, ctx.addonName)
				if timerFailures == 0 then
					break
				end
			end
		end
		check(label .. ": the specialization is live", TRB.Data.character.compositeKey == entry.compositeKey)
		local form = TRB.Flavor.id == "mainline" and druidForms[entry.compositeKey] or nil
		if form ~= nil then
			desktop.GetShapeshiftFormID = function() return form[1] end
			TRB.Data.character.currentShapeshiftFormId = form[1]
			TRB.Data.character.currentShapeshiftForm = form[2]
		end

		TRB.Data.prevLookupState = {}
		local lookup = Lookup(false, false)
		check(label .. ": no text starts in a row's color", CountPainted(lookup, ROW_A) == 0 and CountPainted(lookup, ROW_B) == 0)
		lookup = Lookup(true, true)
		check(label .. ": a met row on Current paints the text that uses it", CountPainted(lookup, ROW_A) > 0)
		if isTemplate then
			check(label .. ": that is the resource, its maximum, and its percent",
				Painted(lookup["$resource"], ROW_A) and Painted(lookup["$resourceMax"], ROW_A) and Painted(lookup["$resourcePercent"], ROW_A))
			check(label .. ": a met row on Casting paints the cast's resource", Painted(lookup["$casting"], ROW_B))
			if isDruid then
				check(label .. ": a Druid's form resources take their own text targets", Painted(lookup["$rage"], ROW_B) and Painted(lookup["$energy"], ROW_B))
			end
		end
		local ownText = TRB.Flavor.id == "mainline" and ownTextColors[entry.compositeKey] or nil
		if ownText ~= nil then
			check(label .. ": a met row on its own text color paints " .. ownText, Painted(lookup[ownText], ROW_B))
		end
		lookup = Lookup(false, false)
		check(label .. ": the rows ending puts the text colors back", CountPainted(lookup, ROW_A) == 0 and CountPainted(lookup, ROW_B) == 0)

		-- A cast that spends the resource, on a live specialization with no Spending text color of its own.
		local casting = TRB.Data.snapshotData.casting
		if TRB.Flavor.id == "mainline" and TRB.Data.settings[entry.className][entry.specName].colors.text.spending == nil and type(casting.resourceFinal) == "number" then
			local raw, final, before = casting.resourceRaw, casting.resourceFinal, errors
			casting.resourceRaw, casting.resourceFinal = -10, -10
			lookup = Lookup(false, false)
			check(label .. ": a cast that spends the resource paints with no Spending text color defined", errors == before)
			local castingText = lookup["$casting"]
			local castingColor = TRB.Data.settings[entry.className][entry.specName].colors.text.casting
			if castingColor ~= nil and type(castingText) == "string" and castingText:sub(1, 2) == "|c" then
				check(label .. ": in its Casting color", Painted(castingText, castingColor.color))
			end
			casting.resourceRaw, casting.resourceFinal = raw, final
			Lookup(false, false)
		end

		-- Over Threshold and Overcap color the resource in combat, on a specialization whose resource has them.
		local specSettings = TRB.Data.settings[entry.className][entry.specName]
		local textColors = specSettings.colors.text
		if isTemplate and not isDruid and specSettings.overcap ~= nil and textColors.overThreshold ~= nil and textColors.overcap ~= nil then
			local snapshotData = TRB.Data.snapshotData
			local saved = {
				inCombat = TRB.Data.character.inCombat, thresholdSpells = TRB.Data.cache.thresholdSpells, resource = snapshotData.attributes.resource,
				overThreshold = textColors.overThreshold.enabled, overcap = textColors.overcap.enabled, targetsA = shared.indicatorColors.driverA.targets,
				targetsB = shared.indicatorColors.driverB.targets, unitPower = desktop.UnitPower,
			}
			TRB.Data.character.inCombat = true
			TRB.Data.cache.thresholdSpells = { { settingKey = "driverUsable", isTalent = false, IsKnown = function() return true end, IsUsable = function() return true end } }
			textColors.overThreshold.enabled = true
			textColors.overcap.enabled = true
			shared.indicatorColors.driverA.targets = { text = { overThreshold = true } }
			shared.indicatorColors.driverB.targets = { text = { overcap = true } }
			local maxResource = TRB.Data.character.maxResourceUnmodified or 0
			---Refreshes the lookups with the resource empty or full.
			local function At(resource, a, b)
				snapshotData.attributes.resource = resource
				desktop.UnitPower = function() return resource end
				return Lookup(a, b)["$resource"]
			end
			local function Has(value, color)
				return type(value) == "string" and value:upper():find(color:sub(3), 1, true) ~= nil
			end
			local value = At(0, false, false)
			check(label .. ": with an ability usable, the resource starts in its own Over Threshold color", not Has(value, ROW_A) and not Has(value, ROW_B))
			value = At(0, true, true)
			check(label .. ": a met row on Over Threshold paints the resource while an ability is usable", Has(value, ROW_A))
			if maxResource > 0 then
				value = At(maxResource, true, true)
				check(label .. ": a met row on Overcap paints the resource while it is overcapped", Has(value, ROW_B))
				value = At(maxResource, true, false)
				check(label .. ": and the Overcap color is its own again once the row ends", not Has(value, ROW_B))
			end
			At(0, false, false)
			TRB.Data.character.inCombat = saved.inCombat
			TRB.Data.cache.thresholdSpells = saved.thresholdSpells
			snapshotData.attributes.resource = saved.resource
			textColors.overThreshold.enabled = saved.overThreshold
			textColors.overcap.enabled = saved.overcap
			shared.indicatorColors.driverA.targets = saved.targetsA
			shared.indicatorColors.driverB.targets = saved.targetsB
			desktop.UnitPower = saved.unitPower
		end
	end

	return errors
end

return hooks
