-- Checks that 12.1.7's Druid settings show the same bars once each form's bar has settings of its own (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")
local Text = desktop.require("snapshot").serialize
local random = desktop.math.random

local SPECS = { "balance", "feral", "guardian", "restoration" }
local FORMS = { "humanoid", "travel", "aquatic", "flight", "swiftFlight", "cat", "bear", "moonkin", "treeOfLife", "treant" }
-- The bar for a specialization's resource on the other ones, what Color Indicators call it, and what they call the own one.
local FORM_BARS = { feral = "energy", guardian = "rage", restoration = "formMana" }
local FORM_TARGETS = { feral = "energyBar", guardian = "rageBar", restoration = "formManaBar" }
local OWN_TARGETS = { balance = "astralPowerBar", feral = "energyBar", guardian = "rageBar", restoration = "manaBar" }
local SAVES = 150

local Port = nil
-- The live settings at login, just before the port.
local waiting = nil

local hooks = {}

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
end

function hooks.afterLoad(ctx)
	local Flavor, Table = ctx.TRB.Flavor, ctx.TRB.Functions.Table
	Port = Flavor.PortLiveSettings
	if Port == nil then
		return
	end
	-- 12.1.7's two boxes are what marks its settings.
	local druid = {}
	for _, specName in ipairs(SPECS) do
		druid[specName] = { displayBar = { enableFormSwitching = true, showComboPoints = specName == "feral" } }
	end
	Flavor.SetSavedVariables({ druid = druid })
	Flavor.PortLiveSettings = function(settings)
		waiting = { core = Table:DeepCopy(settings.core), druid = Table:DeepCopy(settings.druid) }
		Port(settings)
	end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
	end
	if Port == nil then
		check("Only Mainline's Druid has settings to bring over", true)
		return
	end

	local settings = TRB.Data.settings
	local function Copy(value) return TRB.Functions.Table:DeepCopy(value) end
	---The old "form switching" boxes that are left.
	local function Gates()
		local gates = {}
		for i, specName in ipairs(SPECS) do
			gates[i] = tostring(settings.druid[specName].displayBar.enableFormSwitching)
		end
		return table.concat(gates, " ")
	end
	if ctx.classId ~= 11 then
		check("The Druid's settings wait for a Druid's login", Gates() == "true true true true", Gates())
		return
	end
	check("A Druid's login brings over all four specializations", waiting ~= nil and Gates() == "nil nil nil nil", Gates())
	if waiting == nil then
		return
	end

	-- The migrations before it.
	local PortForward = TRB.Flavor.PortForwardSettings
	local function Line(guid, barTarget)
		return { guid = guid, barTarget = barTarget }
	end
	local balanceLines = { a = Line("a", "primary:rage"), b = Line("b", "primary:mana"), c = Line("c", "primary:astralPower"), d = Line("d", "primary") }
	local feralLines = { e = Line("e", "primary:mana") }
	local saved = {
		balance = { displayBar = { primary = { hideConditions = { isDruidCatForm = true } } }, thresholds = { customThresholds = balanceLines, thresholdDictionary = { ["custom:b"] = { enabled = "driver" } } } },
		feral = { displayBar = { enableFormSwitching = false }, thresholds = { customThresholds = feralLines, thresholdDictionary = {} } },
		guardian = {},
		restoration = { displayBar = { energy = {}, rage = {} } },
	}
	PortForward({ druid = saved })
	local display = saved.balance.displayBar
	check("Older settings get the two boxes", display.enableFormSwitching == true and display.showComboPoints == false)
	check("and keep their form conditions, with none where they had none", display.primary.hideConditions.isDruidCatForm == true
		and display.primary.hideConditions.isDruidTreantForm == false and display.secondary.hideConditions.isDruidCatForm == false and display.health.hideConditions.isDruidCatForm == false)
	check("Form switching stays off where it was", saved.feral.displayBar.enableFormSwitching == false and saved.feral.displayBar.showComboPoints == true)
	check("Settings that have the forms' bars, or nothing yet, don't get them", saved.restoration.displayBar.enableFormSwitching == nil
		and (saved.guardian.displayBar == nil or saved.guardian.displayBar.enableFormSwitching == nil))
	check("Custom lines on a form's resource move to the bar for it", balanceLines.a.barTarget == "rage" and balanceLines.b.barTarget == "formMana"
		and balanceLines.c.barTarget == "primary" and balanceLines.d.barTarget == "primary")
	check("One on Mana also gets a copy for Balance's own Mana bar", balanceLines["b-mana"] ~= nil and balanceLines["b-mana"].barTarget == "mana"
		and Text(saved.balance.thresholds.thresholdDictionary["custom:b-mana"]) == Text({ enabled = "driver" }))
	check("With form switching off they stay on the resource bar", feralLines.e.barTarget == "primary")
	local function Written()
		return Text({ balanceLines, feralLines, saved.balance.displayBar, saved.feral.displayBar, saved.guardian.displayBar or false, saved.restoration.displayBar })
	end
	local written = Written()
	PortForward({ druid = saved })
	check("The migrations change none of it the second time", Written() == written)

	---Brings the settings over as they waited at login, after an edit.
	---@param edit fun(druid: table, core: table)
	---@return table old # What they were before
	local function Bring(edit)
		settings.core, settings.druid = Copy(waiting.core), Copy(waiting.druid)
		edit(settings.druid, settings.core)
		local old = { core = Copy(settings.core), druid = Copy(settings.druid) }
		Port(settings)
		return old
	end

	-- Values: each specialization has its own, and Guardian the size of Global Options.
	local stored = { feral = { comboPoints = true }, balance = { comboPoints = false }, restoration = { comboPoints = false } }
	settings.profiles.list.Driver = { core = { global = { druid = stored } } }
	local old = Bring(function(druid, core)
		core.bar.width = 444
		druid.feral.audio.comboPointThreshold1.soundName = "Driver"
		for i, specName in ipairs(SPECS) do
			local piece, flags = druid[specName], core.global.druid[specName]
			local colors = piece.colors
			flags.bar, flags.thresholdIcons, flags.thresholdColors, flags.comboPoints = specName == "guardian", false, false, specName ~= "feral"
			piece.bar.width, piece.bar.height, piece.bar.border = 300 + i, 20 + i, i
			piece.comboPoints.width, colors.comboPoints.base.color = 60 + i, "FF60000" .. i
			colors.bar.base.color, colors.bar.border.color, colors.bar.background.color, colors.bar.endCap.color = "FF10000" .. i, "FF20000" .. i, "FF30000" .. i, "FF40000" .. i
			colors.text.current.color, colors.threshold.over.color = "FF50000" .. i, "FF70000" .. i
			piece.thresholds.properties.width = i
			piece.bar.fillDirection = specName == "restoration" and "rightLeft" or "leftRight"
			piece.audioSeeded, piece.audio["driver" .. i] = {}, { id = "driver" .. i, kind = "counter", source = "comboPoints", soundName = specName }
			if specName == "feral" or specName == "guardian" then
				piece.maxResource.enabled, piece.maxResource.value, piece.overcap.fixed = true, 100 + i, 90 + i
				colors.text.overcap.color, colors.shared.indicatorColors.borderOvercap.color = "FF80000" .. i, "FF90000" .. i
			end
		end
	end)

	---Compares something of every bar for a form's resource with what it was and names those that differ.
	---@param label string
	---@param read fun(piece: table, key: string): any # From the new settings
	---@param expect fun(source: table, own: table, sourceName: string): any # From the old ones: the specialization the form showed, and the one played
	local function checkBars(label, read, expect)
		local wrong = {}
		for _, specName in ipairs(SPECS) do
			for sourceName, key in pairs(FORM_BARS) do
				if sourceName ~= specName and Text(read(settings.druid[specName], key)) ~= Text(expect(old.druid[sourceName], old.druid[specName], sourceName)) then
					wrong[#wrong + 1] = specName .. " " .. key
				end
			end
		end
		check(label, #wrong == 0, table.concat(wrong, ", "))
	end
	local function Size(bar)
		return { bar.width, bar.height, bar.border, bar.fillDirection }
	end
	checkBars("The bar for a form's resource takes the resource bar's place", function(piece, key) return piece.bars[key].inPlace end, function() return true end)
	checkBars("with the size it had, Global Options' too", function(piece, key) return Size(piece.bars[key]) end, function(source, _, sourceName)
		return Size(sourceName == "guardian" and old.core.bar or source.bar)
	end)
	checkBars("its colors, on the played specialization's background", function(piece, key) return piece.colors.bars[key] end, function(source, own)
		local colors = source.colors.bar
		return { bar = colors.base, border = colors.border, background = own.colors.bar.background, endCap = colors.endCap }
	end)
	checkBars("its Maximum Bar Value and Overcap setting", function(piece, key)
		return { piece.bars[key].maxResource, piece.bars[key].overcap }
	end, function(source, _, sourceName)
		return sourceName ~= "restoration" and { source.maxResource, source.overcap } or {}
	end)
	checkBars("and its text colors", function(piece, key)
		return key ~= "formMana" and { piece.colors.text[key].color, piece.colors.text[key .. "Overcap"].color } or {}
	end, function(source, _, sourceName)
		return sourceName ~= "restoration" and { source.colors.text.current.color, source.colors.text.overcap.color } or {}
	end)
	checkBars("Its Overcap row colors that bar and nothing else", function(piece, key)
		local row = piece.colors.shared.indicatorColors[key .. "Overcap"]
		local targets = {}
		for target in pairs(row ~= nil and row.targets or {}) do
			targets[#targets + 1] = target
		end
		return row ~= nil and { row.color, targets } or {}
	end, function(source, _, sourceName)
		return sourceName ~= "restoration" and { source.colors.shared.indicatorColors.borderOvercap.color, { FORM_TARGETS[sourceName] } } or {}
	end)
	checkBars("Its threshold lines keep the shared look they had", function(piece, key)
		local entry = piece.thresholds.thresholdDictionary[key == "energy" and "rip" or "ironfur"] or {}
		local line = entry.line ~= nil and entry.line.enabled and entry.line or piece.thresholds.properties
		local over = entry.colors ~= nil and entry.colors.over ~= nil and entry.colors.over.mode == "override" and entry.colors.over or piece.colors.threshold.over
		return key ~= "formMana" and { entry.enabled, line.width, line.overlapBorder, over.color } or {}
	end, function(source, _, sourceName)
		local entry, shared = source.thresholds.thresholdDictionary[sourceName == "feral" and "rip" or "ironfur"], source.thresholds.properties
		return sourceName ~= "restoration" and { entry ~= nil and entry.enabled, shared.width, shared.overlapBorder, source.colors.threshold.over.color } or {}
	end)

	-- Feral's and Restoration's rows colored the bar in their own form only, but always its End Cap.
	local rows, strayRows = 0, {}
	for _, specName in ipairs(SPECS) do
		for key, row in pairs(old.druid[specName].colors.shared.indicatorColors) do
			local target = row.targets ~= nil and key ~= "borderOvercap" and key ~= "maxBite" and Copy(row.targets[OWN_TARGETS[specName]]) or nil
			if target ~= nil then
				if specName == "feral" or specName == "restoration" then
					target.bar, target.border, target.background = false, false, false
				end
				for sourceName, formTarget in pairs(FORM_TARGETS) do
					rows = rows + 1
					if sourceName ~= specName and Text(settings.druid[specName].colors.shared.indicatorColors[key].targets[formTarget]) ~= Text(target) then
						strayRows[#strayRows + 1] = specName .. " " .. key .. " " .. formTarget
					end
				end
			end
		end
	end
	check("Color Indicators color what they did in every form", rows > 0 and #strayRows == 0, table.concat(strayRows, ", "))

	---@return string
	local function PointCues(piece)
		local cues = {}
		for id, cue in pairs(piece.audio) do
			cues[id] = cue.kind == "counter" and cue.source == "comboPoints" and cue or nil
		end
		return Text(cues)
	end
	local isSame, hasFlag = true, true
	for _, specName in ipairs(SPECS) do
		local piece, feral = settings.druid[specName], old.druid.feral
		isSame = isSame and Text(piece.comboPoints) == Text(feral.comboPoints) and Text(piece.colors.comboPoints) == Text(feral.colors.comboPoints)
			and PointCues(piece) == PointCues(feral) and (specName == "feral" or piece.audioSeeded.comboPoints == true)
		hasFlag = hasFlag and settings.core.global.druid[specName].comboPoints == false and (stored[specName] == nil or stored[specName].comboPoints == true)
	end
	check("Combo Points are Feral's on all four, sounds included", isSame and PointCues(settings.druid.balance):find("Driver", 1, true) ~= nil)
	check("and so is their Use Global, in every Global Options profile by its own", hasFlag)
	settings.profiles.list.Driver = nil

	---A specialization's shared threshold line settings, with their Use Global boxes.
	---@param from table
	---@param specName string
	---@return string
	local function SharedLines(from, specName)
		local piece, flags = from.druid[specName], from.core.global.druid[specName]
		local lines = piece.thresholds
		return Text({ lines.properties, lines.icons, lines.behavior, piece.colors.threshold, { flags.thresholdIcons, flags.thresholdColors, flags.thresholdBehavior } })
	end
	local ownLines = { SharedLines(old, "balance") == SharedLines(settings, "balance"), SharedLines(old, "guardian") == SharedLines(settings, "guardian") }
	check("Restoration's shared threshold line settings are the ones its Cat Form went by", SharedLines(settings, "restoration") == SharedLines(old, "feral")
		and Text(settings.druid.restoration.thresholds.thresholdDictionary.rip) == Text(old.druid.feral.thresholds.thresholdDictionary.rip))
	check("The others keep their own", ownLines[1] and ownLines[2])

	local ported = Text(settings.druid)
	Port(settings)
	check("A second run changes nothing", Text(settings.druid) == ported)
	check("The profiles have them at once", Text(settings.profiles.list.Default.druid) == ported)
	local feral = Text(settings.druid.feral)
	settings.druid.balance = Copy(waiting.druid.balance)
	Port(settings)
	check("Settings that come in later are brought over too", settings.druid.balance.displayBar.enableFormSwitching == nil and settings.druid.balance.bars.energy.width == 302)
	check("and leave the others alone", Text(settings.druid.feral) == feral)

	---Makes Feral's shared threshold line settings unlike Restoration's, which gets a custom line.
	---@param druid table
	---@param core table
	---@param hasLine boolean? # Whether that line is on
	local function SplitLines(druid, core, hasLine)
		local feralFlags, ownFlags = core.global.druid.feral, core.global.druid.restoration
		druid.feral.thresholds.icons.width, druid.feral.thresholds.behavior.trackCooldowns, druid.feral.colors.threshold.outOfRange.enabled = 33, false, false
		druid.restoration.thresholds.customThresholds.a = Line("a", "primary")
		druid.restoration.thresholds.thresholdDictionary["custom:a"] = { enabled = hasLine == true }
		feralFlags.thresholdIcons, feralFlags.thresholdColors, feralFlags.thresholdBehavior = false, false, true
		ownFlags.thresholdIcons, ownFlags.thresholdColors, ownFlags.thresholdBehavior = true, true, false
	end
	local storedLines = { feral = { thresholdIcons = true, thresholdColors = false }, restoration = { thresholdIcons = false, thresholdColors = true } }
	settings.profiles.list.Driver = { core = { global = { druid = storedLines } } }
	old = Bring(SplitLines)
	check("Restoration takes their Use Global over too, in every Global Options profile by its own", SharedLines(settings, "restoration") == SharedLines(old, "feral")
		and storedLines.restoration.thresholdIcons and not storedLines.restoration.thresholdColors)
	storedLines.restoration.thresholdIcons = false
	old = Bring(function(druid, core) SplitLines(druid, core, true) end)
	check("With a custom line on it keeps its own, for that line", SharedLines(settings, "restoration") == SharedLines(old, "restoration")
		and settings.druid.restoration.thresholds.thresholdDictionary.rip.icon.width == 33 and not storedLines.restoration.thresholdIcons)
	old = Bring(function(druid, core)
		SplitLines(druid, core)
		druid.restoration.displayBar.enableFormSwitching = false
	end)
	check("With form switching off too", SharedLines(settings, "restoration") == SharedLines(old, "restoration") and not storedLines.restoration.thresholdIcons)
	settings.profiles.list.Driver = nil

	-- An error on the way, here at the third specialization, must not leave one of them half done.
	settings.core, settings.druid = Copy(waiting.core), Copy(waiting.druid)
	TRB.Functions.Settings:ReconcileAllSharedIndicators(settings)
	local untouched, Bar = Text({ settings.druid, settings.core.global }), TRB.Functions.Bar
	local DualWriteAnchorToLegacy, calls = Bar.DualWriteAnchorToLegacy, 0
	function Bar:DualWriteAnchorToLegacy(...)
		calls = calls + 1
		assert(calls < 8, "driver")
		return DualWriteAnchorToLegacy(self, ...)
	end
	local isDone = pcall(Port, settings)
	Bar.DualWriteAnchorToLegacy = DualWriteAnchorToLegacy
	check("An error leaves all four as they were", not isDone and Text({ settings.druid, settings.core.global }) == untouched)
	Port(settings)
	local second = Text(settings.druid)
	Bring(function() end)
	check("and the next login brings them over as if nothing had happened", second == Text(settings.druid))

	---@param label string
	---@param got any
	---@param want any
	local function expect(label, got, want)
		check(label, Text(got) == Text(want), Text(got) .. ", not " .. Text(want))
	end
	---@return table # Colors all of a bar
	local function AllOf()
		return { bar = true, border = true, background = true, endCap = true }
	end

	-- Rules that only some settings show. Balance's bar has a width of its own, and Restoration's fills the other way.
	local ADDED = TRB.Classes.BarTypeRegistry.userBarKeyPrefix .. "driver"
	old = Bring(function(druid, core)
		for _, specName in ipairs(SPECS) do
			local piece, flags = druid[specName], core.global.druid[specName]
			for flag in pairs(flags) do
				flags[flag] = false
			end
			flags.textures = specName ~= "feral"
			piece.bar.width, piece.bar.height, piece.bar.border = specName == "balance" and 301 or 300, 30, 2
			piece.bar.fillDirection = specName == "restoration" and "rightLeft" or "leftRight"
		end

		local feral, balance = druid.feral, druid.balance
		feral.textures.comboPointsBar, feral.textures.comboPointsBarName = "Driver path", "Driver"
		feral.bars[ADDED] = { anchor = { barKey = "health" } }
		feral.comboPoints.anchor.barKey = ADDED
		balance.displayBar[ADDED] = Copy(balance.displayBar.primary)
		feral.colors.text.overThreshold.enabled = true
		druid.restoration.colors.text.current.color = "FF123456"

		-- The profiles can leave a row out of the order list.
		local rows, balanceRows = feral.colors.shared.indicatorColors, balance.colors.shared.indicatorColors
		feral.colors.shared.gradientOrder = { "copy_7" }
		rows.copy_7 = Copy(rows.borderOvercap)
		rows.copy_7.copyOf, rows.copy_7.color, rows.copy_7.modifiers, rows.copy_7.targets = "borderOvercap", "FF777777", { notActive = true }, { energyBar = AllOf() }
		rows.maxBite.targets.ironfurBar, rows.clearcasting.targets.manaBar = AllOf(), AllOf()
		balanceRows.lunar.targets.manaBar = AllOf()
		balanceRows.borderOvercap.targets.manaBar, balanceRows.borderOvercap.targets.comboPoints = AllOf(), AllOf()
	end)
	local balance, feralPiece, guardian, restoration = settings.druid.balance, settings.druid.feral, settings.druid.guardian, settings.druid.restoration
	local matches = {}
	for _, specName in ipairs(SPECS) do
		for sourceName, key in pairs(FORM_BARS) do
			if sourceName ~= specName then
				local anchor = settings.druid[specName].bars[key].anchor
				matches[specName .. " " .. key] = { anchor.matchWidth, anchor.matchHeight }
			end
		end
	end
	expect("A form's bar matches the resource bar only where they were the same", matches, {
		["balance energy"] = { false, true }, ["balance rage"] = { false, true }, ["balance formMana"] = { false, false },
		["feral rage"] = { true, true }, ["feral formMana"] = { true, false }, ["guardian energy"] = { true, true }, ["guardian formMana"] = { true, false },
		["restoration energy"] = { true, false }, ["restoration rage"] = { true, false },
	})
	local points = {}
	for i, piece in ipairs({ balance, guardian, restoration }) do
		points[i] = { piece.textures.comboPointsBar, piece.textures.comboPointsBarName, piece.textures.useGlobal.secondary, piece.comboPoints.anchor.barKey }
	end
	local pointsWant = { "Driver path", "Driver", false, "health" }
	expect("Combo Points bring their textures, and hang on what a bar of Feral's that can't be copied hangs on", points, { pointsWant, pointsWant, pointsWant })
	local added = balance.displayBar[ADDED].hideConditions
	expect("A bar the player added stays out of the other forms", { added.isDruidCatForm, added.isDruidBearForm, added.isDruidMoonkinForm }, { true, true, false })
	expect("Mana's text color is Restoration's, and the Over Threshold color stays off", { feralPiece.colors.text.manaBar.color, guardian.colors.text.manaBar.color, guardian.colors.text.energyOverThreshold.enabled }, { "FF123456", "FF123456", false })

	---An Overcap row's bar, border, and background.
	local function Elements(piece, key, target)
		local elements = piece.colors.shared.indicatorColors[key].targets[target]
		return elements ~= nil and { elements.bar, elements.border, elements.background, elements.endCap or false } or "none"
	end
	local copied = balance.colors.shared.indicatorColors.copy_1 or {}
	expect("A copied Overcap row comes along in its place", { balance.colors.shared.gradientOrder, guardian.colors.shared.gradientOrder, copied.copyOf, copied.color },
		{ { "borderOvercap", "copy_1", "energyOvercap", "rageOvercap" }, { "borderOvercap", "copy_1", "energyOvercap" }, "energyOvercap", "FF777777" })
	expect("without the background on Restoration", { Elements(guardian, "copy_1", "energyBar"), Elements(restoration, "copy_1", "energyBar") }, { { true, true, true, false }, { true, true, false, false } })
	expect("Overcap colors nothing in the other forms, unless it colors while not active", { Elements(feralPiece, "borderOvercap", "rageBar"), Elements(feralPiece, "copy_7", "rageBar") }, { "none", { false, false, false, true } })
	expect("Boxes that did nothing still do nothing", {
		Elements(feralPiece, "maxBite", "ironfurBar"), Elements(feralPiece, "clearcasting", "manaBar"), Elements(balance, "lunar", "manaBar"),
		Elements(balance, "borderOvercap", "manaBar"), Elements(balance, "borderOvercap", "comboPoints"),
	}, { { false, false, false, true }, "none", { false, false, false, false }, { false, false, false, true }, { false, false, false, true } })

	Bring(function(druid)
		local shared = druid.guardian.colors.shared
		shared.removed, shared.indicatorColors.borderOvercap, shared.gradientOrder = { borderOvercap = true }, nil, {}
	end)
	local shared = settings.druid.feral.colors.shared
	expect("A deleted Overcap row stays deleted", { shared.removed.rageOvercap, shared.gradientOrder }, { true, { "maxBite", "borderOvercap" } })

	-- Threshold lines: Feral takes colors and behavior from Global Options, and has icons of its own.
	Bring(function(druid, core)
		for _, specName in ipairs(SPECS) do
			local flags, thresholds = core.global.druid[specName], druid[specName].thresholds
			flags.thresholdIcons, flags.thresholdColors, flags.thresholdBehavior = false, specName == "feral", specName == "feral"
			thresholds.icons.enabled, thresholds.icons.width, thresholds.icons.height = specName == "feral", 33, 44
			thresholds.thresholdDictionary.frenziedRegeneration = { enabled = specName == "guardian" }
		end
		core.colors.threshold.over.color, core.colors.threshold.unusable = "FF111111", { show = true, enabled = false, color = "FF333333" }
		core.colors.threshold.outOfRange = { show = true, enabled = true, color = "FF222222" }
		core.thresholds.behavior = { trackCooldowns = false, hideNoTarget = { enabled = true, outOfCombat = false }, hideOnCooldown = { enabled = true, mode = "time", gcdsMax = 4, timeMax = 9 } }
		druid.feral.thresholds.thresholdDictionary.shred.icon = { enabled = true, width = 5 }
	end)
	local lines = settings.druid.guardian.thresholds.thresholdDictionary
	local rake, shred = lines.rake, lines.shred
	expect("A line keeps its colors", { rake.colors.over, rake.colors.unusable.mode, rake.colors.outOfRange }, { { mode = "override", color = "FF111111" }, "hidden", { mode = "override", color = "FF222222" } })
	expect("its icon", { rake.icon.enabled, rake.icon.show, rake.icon.width, shred.icon.width, shred.icon.height }, { true, true, 33, 5, 44 })
	expect("and its behavior", { rake.behavior.cooldownTracking, rake.behavior.onCooldown, rake.behavior.onCooldownWindow, rake.behavior.noTarget },
		{ "off", "hide", { mode = "time", gcdsMax = 4, timeMax = 9 }, "hideCombat" })
	local regeneration = {}
	for i, specName in ipairs(SPECS) do
		regeneration[i] = settings.druid[specName].thresholds.thresholdDictionary.frenziedRegeneration.enabled
	end
	expect("Frenzied Regeneration's line is Guardian's, except Feral's own", regeneration, { true, false, true, true })

	---What out of range does to Rip's line in the other three, from Feral's shared setting.
	---@param isShown boolean
	---@param isColored boolean
	---@return string
	local function RangeChoices(isShown, isColored)
		Bring(function(druid, core)
			SplitLines(druid, core, true)
			druid.feral.colors.threshold.outOfRange = { show = isShown, enabled = isColored, color = "FF222222" }
		end)
		local modes = {}
		for i, specName in ipairs({ "balance", "guardian", "restoration" }) do
			local colors = settings.druid[specName].thresholds.thresholdDictionary.rip.colors
			modes[i] = colors ~= nil and colors.outOfRange ~= nil and colors.outOfRange.mode or "none"
		end
		return table.concat(modes, " ")
	end
	local ranges = { RangeChoices(true, false), RangeChoices(false, false), RangeChoices(true, true) }
	expect("Out of range does to it what it did", ranges, { "off off off", "hidden hidden hidden", "override override override" })
	-- The shared colors go before a line's own only while they are turned off.
	local ownColors = {}
	for i, isColored in ipairs({ false, true }) do
		Bring(function(druid, core)
			SplitLines(druid, core, true)
			local shared = druid.feral.colors.threshold
			shared.outOfRange, shared.unusable = { show = true, enabled = isColored, color = "FF222222" }, { show = true, enabled = isColored, color = "FF333333" }
			druid.feral.thresholds.thresholdDictionary.shred.colors = { outOfRange = { mode = "override", color = "FF444444" }, unusable = { mode = "override", color = "FF555555" } }
		end)
		for _, specName in ipairs({ "balance", "guardian", "restoration" }) do
			local colors = settings.druid[specName].thresholds.thresholdDictionary.shred.colors
			ownColors[i] = (ownColors[i] or "") .. table.concat({ colors.outOfRange.mode, colors.outOfRange.color, colors.unusable.mode, colors.unusable.color }, " ") .. "|"
		end
	end
	expect("A line's own colors count where they did", ownColors, { ("off FF444444 hidden FF555555|"):rep(3), ("override FF444444 override FF555555|"):rep(3) })

	---Whether Balance's Mana text takes Restoration's color.
	---@param text string # Its own text
	---@param isEnabled boolean
	---@param globalText string? # Global Options' text, if it follows that
	local function TakesManaColor(text, isEnabled, globalText)
		Bring(function(druid, core)
			druid.restoration.colors.text.current.color = "FF123456"
			core.global.druid.balance.globalBarText = globalText ~= nil
			druid.balance.displayText.barText = { { enabled = isEnabled, text = text } }
			core.displayText.barText = { { enabled = true, text = globalText or "$mana" } }
		end)
		return settings.druid.balance.colors.text.manaBar.color == "FF123456"
	end
	expect("Balance's Mana text takes Restoration's color if no text showed Mana by its name", {
		TakesManaColor("$resource", true), TakesManaColor("$mana", false), TakesManaColor("$resource", true, "$resource"), TakesManaColor("$mana", true), TakesManaColor("$resource", true, "$manaPercent"),
	}, { true, true, true, false, false })

	old = Bring(function(druid)
		druid.guardian.displayBar.enableFormSwitching, druid.guardian.displayBar.showComboPoints = false, false
		druid.guardian.healthBar.anchor.barKey, druid.feral.comboPoints.anchor.barKey = "secondary", "primary"
		druid.feral.colors.text.overcap.enabled = true
		druid.feral.colors.shared.indicatorColors.borderOvercap.color = "FF123456"
		druid.feral.thresholds.thresholdDictionary.rake.enabled = "driver"
	end)
	guardian = settings.druid.guardian
	local oldGuardian = old.druid.guardian
	expect("With form switching off, no form's bar shows, colors its text, or brings lines and rows", {
		guardian.displayBar.energy.neverShow, guardian.bars.energy.inPlace, guardian.colors.text.energyOvercap.enabled,
		guardian.thresholds.thresholdDictionary, guardian.colors.shared.indicatorColors.energyOvercap or "none",
	}, { true, false, false, oldGuardian.thresholds.thresholdDictionary, oldGuardian.colors.shared.indicatorColors.energyOvercap or "none" })
	local hide = guardian.displayBar.secondary.hideConditions
	expect("Turned on again, its missing Combo Points show only in Cat Form", { hide.isDruidCatForm, hide.isDruidBearForm, hide.isDruidMoonkinForm, hide.isDruidHumanoidForm }, { false, true, true, true })
	expect("and what hung on its missing Combo Points moves to what they hang on", guardian.healthBar.anchor.barKey, "primary")

	-- Buff Alerts are listed per audio table, and the login lists them before the port.
	Bring(function(druid)
		druid.balance.audio.driver = { kind = "buff", enabled = true, sound = "Driver", configuration = { conditions = { {} } } }
		TRB.Functions.Settings:NormalizeAllAudioCues(settings)
	end)
	local character, AudioCues, CooldownManager = TRB.Data.character, TRB.Functions.AudioCues, TRB.Functions.CooldownManager
	local className, specName, ReadCondition, PlaySoundFile = character.className, character.specName, CooldownManager.ReadCondition, desktop.PlaySoundFile
	local snapshotData, isUp, sounds = {}, false, 0
	character.className, character.specName = "druid", "balance"
	function CooldownManager:ReadCondition() return isUp end
	desktop.PlaySoundFile = function() sounds = sounds + 1 end
	AudioCues:UpdateBuffCues(snapshotData)
	isUp = true
	AudioCues:UpdateBuffCues(snapshotData)
	character.className, character.specName, CooldownManager.ReadCondition, desktop.PlaySoundFile = className, specName, ReadCondition, PlaySoundFile
	expect("A Buff Alert plays in the session that brings the settings over", sounds, 1)

	-- Visibility: random settings, against what 12.1.7 showed in each form.
	local BarVisibility = TRB.Functions.BarVisibility
	local hidingForms = {}
	for _, condition in ipairs(TRB.Classes.SpecDescriptor:GetFormConditions()) do
		if condition.key:find("^isDruid") then
			hidingForms[condition.key] = condition.forms
		end
	end
	---What a bar shows in a form: "hidden", or enough of its settings to tell entries apart.
	---@return string
	local function Look(entry, form)
		local isHidden = entry.neverShow or not (entry.alwaysShow or entry.conditions.inCombat or entry.inactiveAlpha > 0)
		for key, forms in pairs(hidingForms) do
			isHidden = isHidden or (entry.hideConditions[key] == true and forms[form] == true)
		end
		return isHidden and "hidden" or table.concat({ entry.activeAlpha, entry.inactiveAlpha, tostring(entry.alwaysShow), tostring(entry.hideConditions.isDead) }, "/")
	end
	---The entry a bar went by, or goes by.
	local function Read(from, specName, key, isNew)
		local displayBar = from.druid[specName].displayBar
		local isGlobal = BarVisibility:IsEntryGlobal(key, from.core.displayBar, displayBar, from.core.global.druid[specName].displayBar, "druid", specName)
		return BarVisibility:ComposeEntry(isGlobal and BarVisibility:GetGlobalEntry(key, from.core.displayBar) or displayBar[key], isNew and displayBar[key] or nil)
	end
	---The specialization whose settings a form showed.
	local function GetShown(before, specName, form)
		if before.druid[specName].displayBar.enableFormSwitching == false then
			return specName
		elseif form == "cat" then
			return "feral"
		elseif form == "bear" then
			return "guardian"
		end
		return form == "moonkin" and specName == "balance" and "balance" or "restoration"
	end
	---The bar in the resource bar's place, Combo Points, health, and Balance's own Mana bar in a form of 12.1.7.
	local function OldScreen(before, specName, form)
		local shown = GetShown(before, specName, form)
		local hasPoints = shown == "feral" or before.druid[specName].displayBar.showComboPoints
		return {
			resource = Look(Read(before, shown, "primary"), form),
			health = Look(Read(before, shown, "health"), form),
			points = hasPoints and Look(Read(before, shown == "feral" and shown or specName, "secondary"), form) or "hidden",
			mana = shown == "balance" and Look(Read(before, shown, "mana"), form) or "hidden",
		}
	end
	local function NewScreen(specName, form)
		local bar = TRB.Functions.Character:GetSpecRegistryEntry("druid_" .. specName).descriptor.inPlaceBars[form]
		if bar ~= nil and not settings.druid[specName].bars[bar].inPlace then
			bar = nil
		end
		return {
			resource = Look(Read(settings, specName, bar or "primary", true), form),
			health = Look(Read(settings, specName, "health", true), form),
			points = Look(Read(settings, specName, "secondary", true), form),
			mana = specName == "balance" and Look(Read(settings, specName, "mana", true), form) or "hidden",
		}
	end

	---@param isSpecBar boolean # A specialization's entry, not one of Global Options
	local function RandomEntry(isSpecBar)
		local hide = { isDead = random() < 0.5 }
		for key in pairs(hidingForms) do
			-- 12.1.7 didn't have the last two.
			hide[key] = key ~= "isDruidTreeOfLifeForm" and key ~= "isDruidTreantForm" and random() < 0.1
		end
		local useGlobal = nil
		if isSpecBar and random() < 0.6 then
			useGlobal = random() < 0.5
		end
		return {
			neverShow = random() < 0.15, alwaysShow = random() < 0.5, conditions = { inCombat = random() < 0.7 }, hideConditions = hide,
			activeAlpha = random(1, 1000), inactiveAlpha = random() < 0.5 and random(1, 50) or 0, resourceConditionType = "none",
			presetId = random() < 0.3 and "driver" .. random(1, 2) or nil, useGlobal = useGlobal,
		}
	end
	---@param druid table
	---@param core table
	local function Randomize(druid, core)
		for i = 1, 2 do
			core.visibilityPresets["driver" .. i] = RandomEntry(false)
		end
		for _, key in ipairs({ "primary", "secondary", "health" }) do
			core.displayBar[key] = RandomEntry(false)
		end
		for _, specName in ipairs(SPECS) do
			local displayBar = druid[specName].displayBar
			core.global.druid[specName].displayBar = random() < 0.6
			for _, key in ipairs({ "primary", "secondary", "health", specName == "balance" and "mana" or nil }) do
				displayBar[key] = RandomEntry(true)
			end
			displayBar.enableFormSwitching, displayBar.showComboPoints = random() < 0.8, random() < 0.5
		end
	end

	desktop.math.randomseed(1)
	local wrong, examples = {}, {}
	for i = 1, SAVES do
		local before = Bring(Randomize)
		for _, specName in ipairs(SPECS) do
			for _, form in ipairs(FORMS) do
				local shown = GetShown(before, specName, form)
				local oldScreen, newScreen = OldScreen(before, specName, form), NewScreen(specName, form)
				for what, look in pairs(oldScreen) do
					-- Health and Combo Points have one entry for every form now, so only the owner's forms have to look the same.
					local isOwn = what == "resource" or what == "mana" or shown == (what == "points" and "feral" or specName)
					if (look == "hidden") ~= (newScreen[what] == "hidden") or (isOwn and look ~= newScreen[what]) then
						wrong[what] = (wrong[what] or 0) + 1
						examples[what] = examples[what] or string.format("save %d, %s, %s: %s, was %s", i, specName, form, newScreen[what], look)
					end
				end
			end
		end
	end
	for _, what in ipairs({ "resource", "health", "points", "mana" }) do
		local label = ({ resource = "The resource bar's place shows", health = "The health bar shows", points = "Combo Points show", mana = "Balance's own Mana bar shows" })[what]
		check(string.format("%s in every form as before (%d random saves)", label, SAVES), wrong[what] == nil, wrong[what] ~= nil and wrong[what] .. " differ, " .. examples[what] or nil)
	end

	-- Bars the player added: two on Feral, and one each on Guardian and Balance. No form of the others showed Balance's.
	local CustomBars, SPEC_IDS, bars = TRB.Functions.CustomBars, { balance = 1, feral = 2, guardian = 3, restoration = 4 }, {}
	---@param druid table
	---@param specName string
	---@return string key
	local function AddBar(druid, specName)
		local piece, n = druid[specName], #bars + 1
		local guid = CustomBars:Add(piece, 11, SPEC_IDS[specName], { kind = CustomBars.kinds.charges, spellId = 100 + n, spellName = "Driver" .. n, provider = CustomBars.spellProvider })
		local key = CustomBars:GetBarKey(guid)
		piece.bars[key].width, piece.colors.bars[key].bar.color, piece.textures[key .. "BarName"] = 100 + n, "FF00000" .. n, "Driver"
		piece.displayBar[key].alwaysShow, piece.displayBar[key].activeAlpha = true, 60 + n
		bars[n] = { key = key, owner = specName }
		return key
	end
	old = Bring(function(druid, core)
		for _, specName in ipairs({ "feral", "feral", "guardian", "balance" }) do
			AddBar(druid, specName)
			core.global.druid[specName].textures, core.global.druid[specName].comboPoints = false, false
		end
		-- The second hangs on the first, with Combo Points on it, and Edit Mode has a place for the third.
		druid.feral.bars[bars[2].key].anchor.barKey, druid.feral.comboPoints.anchor.barKey = bars[1].key, bars[2].key
		druid.guardian.bars[bars[3].key].anchor.barKey = "screen"
		core.editMode = { layouts = { Driver = { bars = { [bars[3].key] = { enabled = true } } } } }
	end)
	---The added bars of each specialization by name, with how many texts are on them.
	local function GetAdded()
		local lists = {}
		for i, specName in ipairs(SPECS) do
			local piece, names, texts = settings.druid[specName], {}, 0
			for n, bar in ipairs(CustomBars:GetOrdered(piece)) do
				names[n] = bar.name
			end
			for _, entry in ipairs(piece.displayText.barText) do
				texts = texts + (TRB.Classes.BarTypeRegistry:IsUserBar(TRB.Functions.BarText:GetAnchorBarKey(entry.position.relativeToFrame)) and 1 or 0)
			end
			lists[i] = table.concat(names, ", ") .. ": " .. texts
		end
		return lists
	end
	---@param n integer
	---@return string # A bar's name on the other specializations
	local function NameOf(n)
		return string.format("Driver%d (%s)", n, TRB.Functions.Character:GetSpecRegistryEntry("druid_" .. bars[n].owner).localizedName)
	end
	local everyBar = {
		string.format("%s, %s, %s, Driver4: 4", NameOf(1), NameOf(2), NameOf(3)), string.format("Driver1, Driver2, %s: 3", NameOf(3)),
		string.format("%s, %s, Driver3: 3", NameOf(1), NameOf(2)), string.format("%s, %s, %s: 3", NameOf(1), NameOf(2), NameOf(3)),
	}
	expect("An added bar comes to the specializations whose forms showed it, with its text", GetAdded(), everyBar)
	local changed = {}
	for i = 1, 3 do
		local key, owner = bars[i].key, bars[i].owner
		for _, specName in ipairs(SPECS) do
			if specName ~= owner then
				local piece, from, newKey = settings.druid[specName], old.druid[owner], key .. specName
				local isSame = piece.bars[newKey].width == 100 + i and Text(piece.colors.bars[newKey]) == Text(from.colors.bars[key])
				isSame = isSame and piece.textures[newKey .. "BarName"] == "Driver" and piece.bars[newKey].anchor.barKey == (i == 2 and bars[1].key .. specName or from.bars[key].anchor.barKey)
				isSame = isSame and (settings.core.editMode.layouts.Driver.bars[newKey] ~= nil) == (i == 3)
				for _, form in ipairs(FORMS) do
					local look = GetShown(old, specName, form) == owner and Look(Read(old, owner, key), form) or "hidden"
					isSame = isSame and Look(Read(settings, specName, newKey, true), form) == look
				end
				changed[#changed + 1] = not isSame and specName .. " " .. i or nil
			end
		end
	end
	check("It looks the same, stands at the same place, and shows in the same forms", #changed == 0, table.concat(changed, ", "))
	expect("Combo Points on Feral's hang on its copy", settings.druid.balance.comboPoints.anchor.barKey, bars[2].key .. "balance")
	local again = {}
	for i, names in ipairs({ SPECS, { "guardian" } }) do
		for _, specName in ipairs(names) do
			settings.druid[specName].displayBar.enableFormSwitching = true
		end
		Port(settings)
		again[i] = GetAdded()
	end
	expect("Settings that come in over them, everyone's or one specialization's, bring no second copy", again, { everyBar, everyBar })
	Bring(function(druid)
		AddBar(druid, "feral")
		druid.balance.displayBar.enableFormSwitching = false
	end)
	expect("With form switching off none comes", { #CustomBars:GetOrdered(settings.druid.balance), #CustomBars:GetOrdered(settings.druid.guardian) }, { 0, 1 })

	-- Bars keep following Global Options and presets, so that a later edit there still reaches them.
	Bring(function(druid, core)
		core.visibilityPresets.driver1 = RandomEntry(false)
		core.visibilityPresets.driver1.hideConditions = {}
		for _, specName in ipairs(SPECS) do
			core.global.druid[specName].displayBar = true
			for _, key in ipairs({ "primary", "secondary", "health" }) do
				core.displayBar[key].hideConditions, core.displayBar[key].neverShow = {}, false
				druid[specName].displayBar[key].useGlobal = nil
			end
		end
		local entry = druid.feral.displayBar.primary
		entry.useGlobal, entry.presetId, entry.neverShow = false, "driver1", false
	end)
	local followers = {}
	for _, specName in ipairs(SPECS) do
		local displayBar = settings.druid[specName].displayBar
		for _, key in ipairs({ "primary", "secondary", "health", "energy", "rage", "formMana" }) do
			local isFeral = specName == "feral" and key == "primary" or key == "energy" and specName ~= "feral"
			if displayBar[key] ~= nil and FORM_BARS[specName] ~= key then
				local isKept = displayBar[key].presetId == "driver1"
				if not isFeral then
					isKept = BarVisibility:IsEntryGlobal(key, settings.core.displayBar, displayBar, true, "druid", specName)
				end
				followers[#followers + 1] = not isKept and specName .. " " .. key or nil
			end
		end
	end
	check("Bars still follow Global Options or their preset", #followers == 0, table.concat(followers, ", "))

	-- Combo Points alone on the screen went by the played specialization's Never Show in Cat Form too.
	---Whether Balance shows them there while all its bars are on Never Show.
	---@param hanging string? # Feral's bar that hangs on them
	---@param isShown boolean? # Balance shows that one
	local function ShowsPoints(hanging, isShown)
		Bring(function(druid, core)
			local feral, flags = druid.feral, core.global.druid.feral
			flags.bar, flags.comboPoints, flags.healthBar = false, false, false
			feral.comboPoints.anchor.barKey = "screen"
			feral.bar.anchor.barKey = hanging == "primary" and "secondary" or "screen"
			feral.healthBar.anchor.barKey = hanging == "health" and "secondary" or "screen"
			for key, entry in pairs(druid.balance.displayBar) do
				-- 12.1.7 didn't have the bars for the forms' resources.
				if type(entry) == "table" and key ~= "energy" and key ~= "rage" and key ~= "formMana" then
					entry.neverShow, entry.useGlobal, entry.presetId = not (isShown and key == hanging), false, nil
				end
			end
		end)
		return NewScreen("balance", "cat").points ~= "hidden"
	end
	check("Combo Points alone on the screen hide in Cat Form with the played specialization's Never Show", not ShowsPoints())
	check("also with a bar on them that never shows", not ShowsPoints("health") and not ShowsPoints("primary"))
	check("but not with one that does", ShowsPoints("health", true) and ShowsPoints("primary", true))
end

return hooks
