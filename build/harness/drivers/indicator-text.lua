-- Checks Color Indicator text targets: a met row's color resolving per text color in list order, Not Active, the bar text
-- repaint a change asks for, every specialization's runtime painting it, and the Text section of a row's target menu.
local desktop = _G --[[@as table<string, any>]]
local debug = desktop.debug
local parity = desktop.require("drivers.parity")

local hooks = {}
local ROW_A, ROW_B, ROW_G = "FF111111", "FF222222", "FF333333"

---Whether text is wrapped in a color, as a color string or a curve's color writes it.
local function HasColor(value, color)
	return type(value) == "string" and value:upper():find(color:sub(3), 1, true) ~= nil
end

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
	-- This driver edits rows in place, which the game does only while the options window or its color picker is open.
	desktop.ColorPickerFrame:Show()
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
	---@type fun(self: table)
	local triggerUpdates = TRB.Functions.Class.TriggerResourceBarUpdates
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
		try("resolve the Color Indicators", function() parity.ResolveIndicators(Color, shared, conditions, nil) end)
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

	-- Gradient rows: a text color under one paints with a curve's color, which follows the resource and can't be memoized.
	local unitPower, unitPowerMax, resourceType = desktop.UnitPower, desktop.UnitPowerMax, TRB.Data.resource
	local power = 0
	desktop.UnitPowerMax = function() return 100 end
	desktop.UnitPower = function() return power end
	TRB.Data.resource = TRB.Data.resource or 0
	shared.gradientOrder = { "driverG" }
	shared.indicatorColors.driverG = { enabled = true, isGradient = true, color = ROW_G, targets = { text = { current = true } } }
	try("SetGradientStep", function() Color:SetGradientStep("driverG", 0.5) end)
	conditions.driverG = true
	TRB.Data.prevLookupState = { driverMemo = { 1, "FFFFFFFF" } }
	dirty = Resolve(false, false)
	check("a gradient row starting on a text color clears the lookups' memo once", TRB.Data.prevLookupState.driverMemo == nil)
	local paint = Color:GetResolvedTextColor("current", "FFABCDEF")
	check("a met gradient row gives its text color a curve's color, and leaves the others their color strings", type(paint) ~= "string"
		and Color:GetResolvedTextColor("casting", "FFABCDEF") == "FFABCDEF")
	check("and asks for a repaint on every pass, since that color follows the resource", dirty and Resolve(false, false))
	check("WrapText paints with a color string", Color:WrapText("FFABCDEF", "x") == "|cFFABCDEFx|r")
	check("and with a curve's color: the text color's own below the row's threshold", HasColor(Color:WrapText(Color:GetResolvedTextColor("current", "FFABCDEF"), "x"), "FFABCDEF"))
	power = 100
	check("and the row's at or above it", HasColor(Color:WrapText(Color:GetResolvedTextColor("current", "FFABCDEF"), "x"), ROW_G))
	Resolve(true, false)
	power = 0
	check("a flat row on the same text color is what the gradient steps from", HasColor(Color:WrapText(Color:GetResolvedTextColor("current", "FFABCDEF"), "x"), ROW_A))
	Resolve(false, false)
	shared.indicatorColors.driverG.targets = { text = { overcap = true } }
	Resolve(false, false)
	power = 100
	local overcapCurve = nil
	try("BuildOvercapTextCurve", function() overcapCurve = Color:BuildOvercapTextCurve(resolved.specSettings, "FFABCDEF", "overcap", "FF00FF00") end)
	check("a gradient row on Overcap text replaces the overcap color", overcapCurve ~= nil
		and HasColor(desktop.UnitPowerPercent("player", 0, true, overcapCurve):WrapTextInColorCode("x"), ROW_G))
	shared.indicatorColors.driverG.targets = { text = { current = true } }
	Resolve(false, false)
	check("a gradient row on a text color carries over to the color that takes over from it", type(Color:GetResolvedTextColor("overThreshold", "FF00AA00", "current")) ~= "string"
		and Color:GetResolvedTextColor("overThreshold", "FF00AA00") == "FF00AA00")
	power = 100
	check("stepping from that color to the row's", HasColor(Color:WrapText(Color:GetResolvedTextColor("overThreshold", "FF00AA00", "current"), "x"), ROW_G))
	power = 0
	check("and leaving it its own below the row's threshold", HasColor(Color:WrapText(Color:GetResolvedTextColor("overThreshold", "FF00AA00", "current"), "x"), "FF00AA00"))
	Resolve(true, false)
	check("a flat row on a text color carries over to the color that takes over from it", HasColor(Color:WrapText(Color:GetResolvedTextColor("overThreshold", "FF00AA00", "current"), "x"), ROW_A)
		and Color:GetResolvedTextColor("overThreshold", "FF00AA00") == "FF00AA00")
	Resolve(false, false)
	-- While overcap text applies, the text steps through a gradient row's color and the Overcap text color in threshold order.
	local function OvercapTextAt(value)
		power = value
		local curve = nil
		try("BuildOvercapTextCurve", function()
			curve = Color:BuildOvercapTextCurve(resolved.specSettings, Color:GetResolvedTextColor("current", "FFABCDEF"), "overcap", "FF00FF00")
		end)
		return curve ~= nil and desktop.UnitPowerPercent("player", 0, true, curve):WrapTextInColorCode("x") or nil
	end
	local overcapStep = Color:GetOvercapThreshold(resolved.specSettings ~= nil and resolved.specSettings.overcap or nil, TRB.Data.character.maxResourceUnmodified or 100)
		/ (TRB.Data.character.maxResourceUnmodified or 100)
	if overcapStep > 0.6 and overcapStep <= 1 then
		check("with overcap text applying, text under a gradient row is its own color below the row's threshold", HasColor(OvercapTextAt(0), "FFABCDEF"))
		check("the row's color from its threshold", HasColor(OvercapTextAt(55), ROW_G))
		check("and the Overcap text color from the overcap threshold", HasColor(OvercapTextAt(100), "FF00FF00"))
		-- The Overcap gradient row itself steps at the overcap threshold.
		try("SetGradientStep", function() Color:SetGradientStep("driverG", overcapStep) end)
		check("a row at the overcap threshold leaves the text its own color below it", HasColor(OvercapTextAt(55), "FFABCDEF"))
		check("and wins over the Overcap text color from there", HasColor(OvercapTextAt(100), ROW_G))
		check("the same from Over Threshold text, which the row carries over to", HasColor(desktop.UnitPowerPercent("player", 0, true,
			Color:BuildOvercapTextCurve(resolved.specSettings, Color:GetResolvedTextColor("overThreshold", "FF00AA00", "current"), "overcap", "FF00FF00")):WrapTextInColorCode("x"), ROW_G))
		-- A flat row on Overcap text is a row too, and wins at one threshold.
		local flatTargets = shared.indicatorColors.driverB.targets
		shared.indicatorColors.driverB.targets = { text = { overcap = true } }
		Resolve(false, true)
		check("at one threshold, a flat row on Overcap text wins over a gradient row on the text", HasColor(OvercapTextAt(100), ROW_B))
		shared.indicatorColors.driverB.targets = flatTargets
		Resolve(false, false)
		if resolved.specSettings ~= nil then
			-- The overcap threshold below the maximum, so a row can step past it.
			local savedOvercap = resolved.specSettings.overcap
			resolved.specSettings.overcap = { mode = "fixed", fixed = (TRB.Data.character.maxResourceUnmodified or 100) * 0.75 }
			try("SetGradientStep", function() Color:SetGradientStep("driverG", 1) end)
			check("a row past the overcap threshold leaves the Overcap text color below its own threshold", HasColor(OvercapTextAt(60), "FFABCDEF") and HasColor(OvercapTextAt(90), "FF00FF00"))
			check("and takes over at it", HasColor(OvercapTextAt(100), ROW_G))
			resolved.specSettings.overcap = savedOvercap
		end
		-- A second gradient row, on Overcap text, steps in order with the first.
		shared.gradientOrder = { "driverG", "driverH" }
		shared.indicatorColors.driverH = { enabled = true, isGradient = true, color = ROW_B, targets = { text = { overcap = true } } }
		conditions.driverH = true
		try("SetGradientStep", function()
			Color:SetGradientStep("driverG", 0.5)
			Color:SetGradientStep("driverH", 0.8)
		end)
		Resolve(false, false)
		check("a row on Overcap text takes over from a lower row on the text at its own threshold", HasColor(OvercapTextAt(55), ROW_G) and HasColor(OvercapTextAt(90), ROW_B))
		try("SetGradientStep", function() Color:SetGradientStep("driverG", 0.9) end)
		check("and gives way to a higher one", HasColor(OvercapTextAt(85), ROW_B) and HasColor(OvercapTextAt(95), ROW_G))
		try("SetGradientStep", function() Color:SetGradientStep("driverG", 0.8) end)
		check("at one threshold, the row on Overcap text wins", HasColor(OvercapTextAt(90), ROW_B))
		conditions.driverH = nil
		shared.gradientOrder = { "driverG" }
		shared.indicatorColors.driverH = nil
		try("SetGradientStep", function()
			Color:SetGradientStep("driverH", nil)
			Color:SetGradientStep("driverG", 0.5)
		end)
		Resolve(false, false)
	end
	power = 0
	TRB.Data.prevLookupState = { driverMemo = { 1, "FFFFFFFF" } }
	conditions.driverG = false
	Resolve(false, false)
	check("the gradient row ending gives the color string back and repaints once", Color:GetResolvedTextColor("current", "FFABCDEF") == "FFABCDEF"
		and TRB.Data.prevLookupState.driverMemo == nil)
	TRB.Data.prevLookupState = { driverMemo = { 1, "FFFFFFFF" } }
	Resolve(false, false)
	check("and nothing after it", TRB.Data.prevLookupState.driverMemo ~= nil)
	conditions.driverG = true
	Resolve(false, false)
	try("HideAllBarGroups", function() TRB.Functions.BarVisibility:HideAllBarGroups(TRB.Data.snapshotData) end)
	check("the bars hiding drops a gradient row's text color too", Color:GetResolvedTextColor("current", "FFABCDEF") == "FFABCDEF")
	conditions.driverG = false
	Resolve(false, false)
	desktop.UnitPower, desktop.UnitPowerMax, TRB.Data.resource = unitPower, unitPowerMax, resourceType

	-- The target menu: Text lists after every bar under its own title, with no Border Glow.
	local Indicators = TRB.Functions.OptionsUi.Indicators
	local character = TRB.Data.character
	local specSettings = TRB.Data.settings[character.className] and TRB.Data.settings[character.className][character.specName] or nil
	if specSettings ~= nil then
		local textDef = Indicators:BuildTextTargetDef({ { key = "current", label = "Driver Current" }, { key = "casting", label = "Driver Casting" } }, { casting = true })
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
			local gradientText = root.children[#root.children]
			local gradientLabels = {}
			for _, child in ipairs(gradientText ~= nil and gradientText.children or {}) do
				gradientLabels[#gradientLabels + 1] = child.kind .. ":" .. tostring(child.label)
			end
			check("a gradient row's Text lists only the text colors a gradient can take", gradientText ~= nil and gradientText.label == L["IndicatorTargetText"]
				and table.concat(gradientLabels, ",") == "checkbox:Driver Current")
		end
	end

	-- The runtimes: every specialization paints a resolved text color on the values that use it.
	local isTemplate = TRB.Flavor.id == "forever" or TRB.Flavor.id == "classic" or TRB.Flavor.id == "tbc"
	local isDruid = character.classId == 11
	-- A live Druid's $resource stands for the power of its form, so each specialization is checked in the form of its own.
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
		-- A gradient row, on the flavors that have them: full resource puts the text past its threshold.
		if TRB.Flavor.id == "mainline" or TRB.Flavor.id == "forever" then
			local specPower, specPowerMax = desktop.UnitPower, desktop.UnitPowerMax
			desktop.UnitPowerMax = function() return 100 end
			desktop.UnitPower = function() return 100 end
			conditions.driverG = true
			local gradientLookup = Lookup(false, false)
			local painted = 0
			for _, value in pairs(gradientLookup) do
				if HasColor(value, ROW_G) then
					painted = painted + 1
				end
			end
			check(label .. ": a met gradient row on Current paints the text that uses it past its threshold", painted > 0)
			conditions.driverG = false
			gradientLookup = Lookup(false, false)
			painted = 0
			for _, value in pairs(gradientLookup) do
				if HasColor(value, ROW_G) then
					painted = painted + 1
				end
			end
			check(label .. ": and the gradient row ending puts it back", painted == 0)
			desktop.UnitPower, desktop.UnitPowerMax = specPower, specPowerMax
			lookup = Lookup(true, true)
		end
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

		-- A template Druid's form bars: Over Threshold and Overcap color that form's power in combat.
		if isTemplate and isDruid then
			local druidText = TRB.Data.settings[entry.className][entry.specName].colors.text
			local thresholdDictionary = TRB.Data.specCache[entry.compositeKey].settings.thresholds.thresholdDictionary
			local saved = {
				inCombat = TRB.Data.character.inCombat, thresholdSpells = TRB.Data.cache.thresholdSpells, overThreshold = druidText.rageOverThreshold.enabled,
				overcap = druidText.rageOvercap.enabled, targetsA = shared.indicatorColors.driverA.targets, targetsB = shared.indicatorColors.driverB.targets,
				unitPower = desktop.UnitPower, unitPowerMax = desktop.UnitPowerMax,
			}
			local formPower = 0
			desktop.UnitPowerMax = function() return 100 end
			desktop.UnitPower = function() return formPower end
			TRB.Data.character.inCombat = true
			TRB.Data.cache.thresholdSpells = { { settingKey = "driverUsable", barTarget = "rage", isTalent = false, IsKnown = function() return true end, IsUsable = function() return true end } }
			thresholdDictionary.driverUsable = { enabled = true }
			druidText.rageOverThreshold.enabled = true
			druidText.rageOvercap.enabled = true
			shared.indicatorColors.driverA.targets = { text = { rageOverThreshold = true } }
			shared.indicatorColors.driverB.targets = { text = { rageOvercap = true } }
			local function RageAt(value)
				formPower = value
				try("InvalidateAdditionalPowerValues", function() TRB.Functions.Character:InvalidateAdditionalPowerValues() end)
				return Lookup(true, true)["$rage"]
			end
			check(label .. ": a met row on Rage's Over Threshold text paints Rage while a Rage ability is usable", HasColor(RageAt(0), ROW_A))
			check(label .. ": a met row on Rage's Overcap text paints Rage while it is overcapped", HasColor(RageAt(100), ROW_B))
			formPower = 0
			TRB.Data.character.inCombat = saved.inCombat
			TRB.Data.cache.thresholdSpells = saved.thresholdSpells
			thresholdDictionary.driverUsable = nil
			druidText.rageOverThreshold.enabled = saved.overThreshold
			druidText.rageOvercap.enabled = saved.overcap
			shared.indicatorColors.driverA.targets = saved.targetsA
			shared.indicatorColors.driverB.targets = saved.targetsB
			desktop.UnitPower, desktop.UnitPowerMax = saved.unitPower, saved.unitPowerMax
			try("InvalidateAdditionalPowerValues", function() TRB.Functions.Character:InvalidateAdditionalPowerValues() end)
			Lookup(false, false)
		end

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

		-- Live Shadow in combat with Shadow Word: Madness usable: a row on Current text carries over to Over Threshold text.
		if entry.compositeKey == "priest_shadow" and TRB.Flavor.id == "mainline" then
			local cacheText = TRB.Data.specCache.priest_shadow.settings.colors.text
			local madness = TRB.Data.spellsData.spells.shadowWordMadness
			local savedCombat, savedEnabled, savedOvercap = TRB.Data.character.inCombat, cacheText.overThreshold.enabled, cacheText.overcap.enabled
			TRB.Data.character.inCombat = true
			cacheText.overThreshold.enabled = true
			cacheText.overcap.enabled = true
			madness.IsUsable = function() return true end
			local unmet = Lookup(false, false)["$insanity"]
			check(label .. ": with Shadow Word: Madness usable, Insanity starts in the Over Threshold color", HasColor(unmet, cacheText.overThreshold.color))
			local met = Lookup(true, false)["$insanity"]
			check(label .. ": and a met flat row on Current wins over it", HasColor(met, ROW_A))
			-- Casting text keeps its own color while overcap text applies, and takes a row's.
			local castingText = Lookup(true, false)["$casting"]
			check(label .. ": in combat, Casting text paints with its own color, not the resource's", HasColor(castingText, cacheText.casting.color) and not HasColor(castingText, ROW_A))
			check(label .. ": and with a met row's on Casting text", HasColor(Lookup(true, true)["$casting"], ROW_B))
			-- The same under a met gradient row on Current, which steps from the flat row's color at the cap.
			local shadowPower, shadowPowerMax = desktop.UnitPower, desktop.UnitPowerMax
			desktop.UnitPowerMax = function() return 100 end
			local shadowAmount = 60
			desktop.UnitPower = function() return shadowAmount end
			conditions.driverG = true
			met = Lookup(true, false)["$insanity"]
			check(label .. ": under a gradient row too, below the gradient's threshold", HasColor(met, ROW_A))
			shadowAmount = 100
			met = Lookup(true, false)["$insanity"]
			check(label .. ": and the gradient row's color at it, over the Overcap text color", HasColor(met, ROW_G))
			check(label .. ": while Casting text keeps its own color at the cap", HasColor(Lookup(true, false)["$casting"], cacheText.casting.color))
			conditions.driverG = false
			desktop.UnitPower, desktop.UnitPowerMax = shadowPower, shadowPowerMax
			madness.IsUsable = nil
			TRB.Data.character.inCombat, cacheText.overThreshold.enabled, cacheText.overcap.enabled = savedCombat, savedEnabled, savedOvercap
			Lookup(false, false)
		end

		-- The other live specializations in combat with an ability usable, where the resource and Casting text both take
		-- Over Threshold text: a gradient row on Current carries over and wins at the overcap threshold.
		local liveCache = TRB.Flavor.id == "mainline" and entry.compositeKey ~= "priest_shadow" and TRB.Data.specCache[entry.compositeKey] or nil
		local liveSettings = liveCache ~= nil and liveCache.settings or nil
		local liveText = liveSettings ~= nil and liveSettings.colors ~= nil and liveSettings.colors.text or nil
		local liveThresholds = liveSettings ~= nil and liveSettings.thresholds ~= nil and liveSettings.thresholds.thresholdDictionary or nil
		if liveText ~= nil and liveText.overThreshold ~= nil and liveText.overcap ~= nil and liveThresholds ~= nil then
			local savedCombat, savedEnabled, savedOvercap = TRB.Data.character.inCombat, liveText.overThreshold.enabled, liveText.overcap.enabled
			local savedSpells, livePower, livePowerMax = TRB.Data.cache.thresholdSpells, desktop.UnitPower, desktop.UnitPowerMax
			TRB.Data.character.inCombat = true
			liveText.overThreshold.enabled = true
			liveText.overcap.enabled = true
			liveThresholds.driverUsable = { enabled = true }
			TRB.Data.cache.thresholdSpells = { { settingKey = "driverUsable", primaryResourceType = true, baseline = true, IsUsable = function() return true end } }
			desktop.UnitPowerMax = function() return 100 end
			desktop.UnitPower = function() return 100 end
			-- Reached only where the stand-in ability counts as usable.
			if HasColor(Lookup(false, false)["$resource"], liveText.overThreshold.color) or HasColor(Lookup(false, false)["$resource"], liveText.overcap.color) then
				-- With no step published, the row steps at the overcap threshold.
				local savedStep = resolved.gradientStepsKey == TRB.Data.character.compositeKey and resolved.gradientSteps.driverG or nil
				Color:SetGradientStep("driverG", nil)
				conditions.driverG = true
				check(label .. ": in combat with an ability usable, a gradient row on Current colors the resource at the overcap threshold", HasColor(Lookup(false, false)["$resource"], ROW_G))
				conditions.driverG = false
				Color:SetGradientStep("driverG", savedStep)
			end
			TRB.Data.character.inCombat, liveText.overThreshold.enabled, liveText.overcap.enabled = savedCombat, savedEnabled, savedOvercap
			TRB.Data.cache.thresholdSpells, desktop.UnitPower, desktop.UnitPowerMax = savedSpells, livePower, livePowerMax
			liveThresholds.driverUsable = nil
			Lookup(false, false)
		end

		-- A live Druid's Energy bar outside Feral has an Overcap row and an Overcap text color of its own, which rest outside of Cat Form.
		local energyBar = TRB.Flavor.id == "mainline" and isDruid and TRB.Frames.barGroups.energy or nil
		if energyBar ~= nil then
			local overcapText = TRB.Data.settings[entry.className][entry.specName].colors.text.energyOvercap
			local savedCombat, savedEnabled = TRB.Data.character.inCombat, overcapText.enabled
			local catPower, catPowerMax, catForm = desktop.UnitPower, desktop.UnitPowerMax, desktop.GetShapeshiftFormID
			desktop.UnitPowerMax = function() return 100 end
			desktop.UnitPower = function() return 100 end
			TRB.Data.character.inCombat = true
			overcapText.enabled = true
			local node, borderCurves = energyBar:GetNode(1), 0
			local setBorderColorCurve = node.SetBorderColorCurve
			node.SetBorderColorCurve = function(self, ...)
				borderCurves = borderCurves + 1
				return setBorderColorCurve(self, ...)
			end
			local function Shift(formId)
				desktop.GetShapeshiftFormID = function() return formId end
				try("shapeshift", function() TRB.Functions.Forms:Refresh() end)
			end
			---Whether a draw steps the Energy bar's border along a curve.
			local function StepsBorder()
				-- The bars' visibility is not what this checks, so the draw runs as though they show.
				local attributes = TRB.Data.snapshotData.attributes
				local hideResourceBar, wasTracking = TRB.Functions.Bar.HideResourceBar, attributes.isTracking
				TRB.Functions.Bar.HideResourceBar = function() attributes.isTracking, energyBar.hiddenByForm = true, false end
				borderCurves = 0
				Color:MarkPaintStale()
				try("draw", function() triggerUpdates(TRB.Functions.Class) end)
				TRB.Functions.Bar.HideResourceBar, attributes.isTracking = hideResourceBar, wasTracking
				return borderCurves > 0
			end
			Shift(1)
			check(label .. ": in Cat Form, its Energy Overcap row colors the Energy bar's border", StepsBorder())
			check(label .. ": and its Energy Overcap text color paints $energy at the cap", HasColor(Lookup(false, false)["$energy"], overcapText.color))
			TRB.Data.character.inCombat = false
			check(label .. ": but not out of combat", not HasColor(Lookup(false, false)["$energy"], overcapText.color) and not StepsBorder())
			TRB.Data.character.inCombat = true
			Shift(5)
			check(label .. ": or out of Cat Form", not HasColor(Lookup(false, false)["$energy"], overcapText.color) and not StepsBorder())
			node.SetBorderColorCurve = nil
			TRB.Data.character.inCombat, overcapText.enabled = savedCombat, savedEnabled
			desktop.UnitPower, desktop.UnitPowerMax, desktop.GetShapeshiftFormID = catPower, catPowerMax, catForm
			try("shapeshift", function() TRB.Functions.Forms:Refresh() end)
			try("draw", function() triggerUpdates(TRB.Functions.Class) end)
			Lookup(false, false)
		end

		-- Over Threshold and Overcap color the resource in combat, on a specialization whose resource has them.
		local specSettings = TRB.Data.settings[entry.className][entry.specName]
		local textColors = specSettings.colors.text
		if isTemplate and not isDruid and specSettings.overcap ~= nil and textColors.overThreshold ~= nil and textColors.overcap ~= nil then
			local snapshotData = TRB.Data.snapshotData
			local thresholdDictionary = TRB.Data.specCache[entry.compositeKey].settings.thresholds.thresholdDictionary
			local saved = {
				inCombat = TRB.Data.character.inCombat, thresholdSpells = TRB.Data.cache.thresholdSpells, resource = snapshotData.attributes.resource,
				overThreshold = textColors.overThreshold.enabled, overcap = textColors.overcap.enabled, targetsA = shared.indicatorColors.driverA.targets,
				targetsB = shared.indicatorColors.driverB.targets, unitPower = desktop.UnitPower,
			}
			TRB.Data.character.inCombat = true
			TRB.Data.cache.thresholdSpells = { { settingKey = "driverUsable", barTarget = "primary", isTalent = false, IsKnown = function() return true end, IsUsable = function() return true end } }
			thresholdDictionary.driverUsable = { enabled = true }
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
			thresholdDictionary.driverUsable.enabled = false
			check(label .. ": and not for an ability whose line is off", not Has(At(0, true, true), ROW_A))
			thresholdDictionary.driverUsable.enabled = true
			if maxResource > 0 and TRB.Flavor.id == "forever" then
				-- A gradient row on Current text carries over to Over Threshold text, which the resource paints with here.
				local gradientTargets = shared.indicatorColors.driverG.targets
				shared.indicatorColors.driverG.targets = { text = { current = true } }
				conditions.driverG = true
				local powerMax = desktop.UnitPowerMax
				desktop.UnitPowerMax = function() return maxResource end
				value = At(maxResource * 0.55, false, false)
				check(label .. ": in combat, a gradient row colors the resource past its threshold and below the overcap one", Has(value, ROW_G))
				value = At(0, false, false)
				check(label .. ": and not below its own", not Has(value, ROW_G))
				conditions.driverG = false
				shared.indicatorColors.driverG.targets = gradientTargets
				desktop.UnitPowerMax = powerMax
			end
			if maxResource > 0 then
				value = At(maxResource, true, true)
				check(label .. ": a met row on Overcap paints the resource while it is overcapped", Has(value, ROW_B))
				value = At(maxResource, true, false)
				check(label .. ": and the Overcap color is its own again once the row ends", not Has(value, ROW_B))
			end
			At(0, false, false)
			TRB.Data.character.inCombat = saved.inCombat
			TRB.Data.cache.thresholdSpells = saved.thresholdSpells
			thresholdDictionary.driverUsable = nil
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
