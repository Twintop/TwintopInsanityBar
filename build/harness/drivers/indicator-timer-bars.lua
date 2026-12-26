-- Checks the Timer Bars as Color Indicator targets: which bars a class's rows list and under which title, a met row's
-- colors resolving per bar, and the GCD bar painting them in place of its own colors.
local desktop = _G --[[@as table<string, any>]]
local debug = desktop.debug
local parity = desktop.require("drivers.parity")

local hooks = {}
local ROW = "FF123456"

-- The test clock, the frames the addon made, and the colors bar nodes were given, by node.
local drv = { now = 1000, frames = {}, fills = {}, borders = {}, backgrounds = {}, endCapBorders = {}, ticks = 0 }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	local G = desktop
	local innerCreate = G.CreateFrame
	G.CreateFrame = function(...)
		local frame = innerCreate(...)
		drv.frames[#drv.frames + 1] = frame
		return frame
	end
	G.GetTime = function() return drv.now end
end

function hooks.afterLoad(ctx)
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup before optionsPanelFinished.
	ctx.TRB.Functions.News.Init = function() end
	local BarNode = ctx.TRB.Classes.BarNode
	local setColor, setBorder, setBackground = BarNode.SetColor, BarNode.SetBorderColor, BarNode.SetBackgroundColorFromString
	BarNode.SetColor = function(self, color, ...)
		drv.fills[self] = color
		return setColor(self, color, ...)
	end
	BarNode.SetBorderColor = function(self, color, ...)
		drv.borders[self] = color
		return setBorder(self, color, ...)
	end
	BarNode.SetBackgroundColorFromString = function(self, color, ...)
		drv.backgrounds[self] = color
		return setBackground(self, color, ...)
	end
	-- The border color an end cap is told is the bar's own, which it compares to follow the border.
	local applyEndCap = BarNode.ApplyEndCap
	BarNode.ApplyEndCap = function(self, config, defaultBorderColor, ...)
		drv.endCapBorders[self] = defaultBorderColor
		return applyEndCap(self, config, defaultBorderColor, ...)
	end
end

-- A menu description that records what it was asked to draw.
local function NewDesc(label, kind)
	local d = { label = label, kind = kind, children = {} }
	local function add(child) d.children[#d.children + 1] = child return child end
	function d:CreateTitle(text) return add(NewDesc(text, "title")) end
	function d:CreateDivider() return add(NewDesc(nil, "divider")) end
	function d:CreateButton(text) return add(NewDesc(text, "button")) end
	function d:CreateCheckbox(text) return add(NewDesc(text, "checkbox")) end
	function d:SetScrollMode() end
	function d:AddInitializer() end
	return d
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local Color = TRB.Functions.Color
	local OtherBars = TRB.Functions.OtherBars
	local registry = TRB.Classes.BarTypeRegistry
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

	local character = TRB.Data.character
	local classKeys = registry:GetOtherBarKeys(character.classId)

	-- The target list: every Timer Bar the class has, under Timer Bars, with a fill no gradient can take.
	local Indicators = TRB.Functions.OptionsUi.Indicators
	local specSettings = TRB.Data.settings[character.className] and TRB.Data.settings[character.className][character.specName] or {}
	local defs = nil
	try("BuildBarTargetDefs", function() defs = Indicators:BuildBarTargetDefs(specSettings, character.classId, character.specId, {}) end)
	local byKey = {}
	for _, def in ipairs(defs or {}) do
		byKey[def.key] = def
	end
	local listed, named = 0, 0
	for _, key in ipairs(classKeys) do
		local def = byKey[key]
		if def ~= nil and def.group == "otherBars" and def.elements == nil and def.gradientExcluded ~= nil and def.gradientExcluded.bar == true then
			listed = listed + 1
		end
		local definition = registry:GetInstance():Get(key)
		if def ~= nil and definition ~= nil and def.label == definition.displayName then
			named = named + 1
		end
	end
	check("a row lists each of the class's Timer Bars with Bar, Border, Background, and End Cap", listed == #classKeys)
	check("under the name its own tab uses", named == #classKeys)
	local others = 0
	for _, key in ipairs(registry.otherBarKeys) do
		local claimed = false
		for _, classKey in ipairs(classKeys) do
			claimed = claimed or classKey == key
		end
		if not claimed and byKey[key] ~= nil then
			others = others + 1
		end
	end
	check("and no Timer Bar the class lacks", others == 0)

	if defs ~= nil then
		local function Titles(isExcluded, offersEveryBar)
			local root = NewDesc("root", "root")
			try("BuildBarTargetMenu", function()
				Indicators:BuildBarTargetMenu(root, defs, isExcluded, offersEveryBar, function() return nil end, function() end)
			end)
			local titles, timerBars = {}, nil
			local section = nil
			for _, child in ipairs(root.children) do
				if child.kind == "title" then
					section = child.label
					titles[#titles + 1] = child.label
				elseif child.kind == "button" and child.label == byKey[classKeys[1]].label and section == L["TabOtherBars"] then
					timerBars = child
				end
			end
			return table.concat(titles, "|"), timerBars
		end
		local titles, first = Titles(function() return false end, true)
		check("the menu titles them Timer Bars, right after Cast Bars",
			titles:find(L["TabCastbars"] .. "|" .. L["TabOtherBars"], 1, true) ~= nil)
		check("a flat row's Timer Bar offers four elements and Border Glow", first ~= nil and #first.children == 5 and first.children[1].label == L["BarElementBar"])
		local _, gradientFirst = Titles(function(barDef, elemKey) return barDef.gradientExcluded ~= nil and barDef.gradientExcluded[elemKey] == true end, false)
		check("a gradient row's Timer Bar offers Border, Background, End Cap, and Border Glow, not the fill", gradientFirst ~= nil and #gradientFirst.children == 4
			and gradientFirst.children[1].label == L["BarElementBorder"])
	end

	-- Resolution: a met row's colors land under each Timer Bar's own key.
	local shared = {
		nodeOrder = { "driverRow" },
		indicatorColors = {
			driverRow = { enabled = true, color = ROW, targets = { gcd = { bar = true, border = true, background = true, endCap = true } } },
		},
	}
	local conditions = {}
	local function Resolve(met)
		conditions.driverRow = met
		try("resolve the Color Indicators", function() parity.ResolveIndicators(Color, shared, conditions, nil) end)
		return Color:GetResolvedIndicators("gcd")
	end
	local resolved = Resolve(true)
	check("a met row resolves the GCD bar's fill as the row and its other elements as the row's color", resolved ~= nil
		and resolved.bar == shared.indicatorColors.driverRow and resolved.border == ROW and resolved.background == ROW and resolved.endCap == ROW)
	local untouched = true
	for _, key in ipairs(registry.otherBarKeys) do
		local other = Color:GetResolvedIndicators(key)
		untouched = untouched and (key == "gcd" or (other ~= nil and next(other) == nil))
	end
	check("and leaves the other Timer Bars alone", untouched)
	resolved = Resolve(false)
	check("the row ending clears them", resolved ~= nil and next(resolved) == nil)

	-- The render: the GCD bar, resting on screen, paints the row's colors and goes back to its own.
	local settings = TRB.Functions.Class:GetActiveDisplaySettings()
	local visibility = settings ~= nil and settings.displayBar ~= nil and settings.displayBar.gcd or nil
	local colors = settings ~= nil and settings.colors ~= nil and settings.colors.bars ~= nil and settings.colors.bars.gcd or nil
	local group = TRB.Frames.barGroups ~= nil and TRB.Frames.barGroups.gcd or nil
	local node = group ~= nil and group:GetNode(1) or nil
	check("the GCD bar is built", visibility ~= nil and colors ~= nil and node ~= nil)
	if visibility == nil or colors == nil or node == nil then
		return errors
	end
	visibility.neverShow = false
	visibility.alwaysShow = true
	visibility.hideConditions = {}
	try("SyncEnabledState", function() OtherBars:SyncEnabledState() end)
	---Runs OtherBars.lua's per-frame updater once, on a throttle tick.
	local function Tick()
		wipe(drv.fills)
		wipe(drv.borders)
		wipe(drv.backgrounds)
		wipe(drv.endCapBorders)
		for _, frame in ipairs(drv.frames) do
			local scripts = rawget(frame, "__scripts")
			local fn = scripts ~= nil and scripts.OnUpdate or nil
			if fn ~= nil and debug.getinfo(fn, "S").source:find("OtherBars%.lua$") then
				drv.ticks = drv.ticks + 1
				try("OnUpdate", function() fn(frame, 0.06) end)
			end
		end
	end
	-- A flat fill, so every paint goes through the recorded setters.
	colors.bar.gradientDirection = "disabled"
	Resolve(false)
	Tick()
	check("the Timer Bars' updater runs", drv.ticks > 0)
	check("with no row met, the GCD bar paints its own colors", drv.fills[node] == colors.bar.color and drv.borders[node] == colors.border.color
		and drv.backgrounds[node] == colors.background.color)
	Resolve(true)
	Tick()
	check("a met row paints its fill, border, and background", drv.fills[node] == ROW and drv.borders[node] == ROW and drv.backgrounds[node] == ROW)
	check("while the end cap is still told the bar's own border color, which it follows the border by", drv.endCapBorders[node] == colors.border.color)
	-- New row tables: rows are edited in place only while the options window is open.
	shared.indicatorColors = { driverRow = { enabled = true, color = ROW, targets = { gcd = { border = true } } } }
	Resolve(true)
	Tick()
	check("a row on the border alone leaves the fill and background their own", drv.fills[node] == colors.bar.color and drv.borders[node] == ROW
		and drv.backgrounds[node] == colors.background.color)
	Resolve(false)
	Tick()
	check("and the row ending puts the border back", drv.borders[node] == colors.border.color)

	return errors
end

return hooks
