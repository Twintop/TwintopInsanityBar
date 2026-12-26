-- Checks the threshold line cooldown tracker (#279): snapshot coverage, the event filter, the cooldown flag rules, the end widget, charge recharges, and the icon swipe.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
-- Live Druids run as Feral with every talent learned, so the form checks have lines; Forever's Druid has one spec.
local isLiveDruid = false

function hooks.afterInstall(ctx)
	isLiveDruid = ctx.classId == 11 and not ctx.tocRel:find("^Flavors/")
	parity.Install(ctx, isLiveDruid and { spec = 2 } or nil)
end

---@param spell table
---@return boolean
local function IsCooldownLine(spell)
	return type(spell) == "table" and spell.Is ~= nil
		and (spell:Is("TRB.Classes.SpellThreshold") or spell:Is("TRB.Classes.SpellComboPointThreshold"))
		and spell.hasCooldown == true and spell:IsValid()
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local G = desktop
	local failures = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail) and (" (" .. detail .. ")") or ""))
		if not ok then
			failures = failures + 1
		end
	end
	-- Runs queued timers until none fail, past the stub errors deferred UI code hits.
	local function Drain(label)
		for i = 1, 20 do
			local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. label .. "_" .. i, ctx.addonName)
			if timerFailures == 0 then
				return
			end
		end
	end

	-- What every threshold edit in the options ends in, which drops what the lines kept. With no bar built it draws nothing.
	local function Edited()
		local constructedFor = TRB.Data.barConstructedForSpec
		TRB.Data.barConstructedForSpec = ""
		TRB.Functions.Threshold:RedrawThresholdLines()
		TRB.Data.barConstructedForSpec = constructedFor
		TRB.Data.cache.values.threshold = {}
	end

	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	Drain("SETUP")

	-- Every threshold line with a cooldown, on every spec of the class, has a snapshot for the tracker to drive.
	local missing = {}
	for compositeKey, cache in pairs(TRB.Data.specCache) do
		local spells = cache.spellsData and cache.spellsData.spells
		local snapshots = cache.snapshotData and cache.snapshotData.snapshots
		if spells ~= nil and snapshots ~= nil then
			for name, spell in pairs(spells) do
				if IsCooldownLine(spell) and snapshots[spell.id] == nil then
					missing[#missing + 1] = compositeKey .. "." .. name
				end
			end
		end
	end
	table.sort(missing)
	check("Every threshold line with a cooldown has a snapshot", #missing == 0, table.concat(missing, ", "))

	-- A remaining-time curve, as Restless Blades uses: the within color through the limit, the beyond color past it.
	local remainingCurve = TRB.Functions.Color:BuildRemainingTimeCurve(3, "FFFF0000", "FF0000FF")
	local function IsColor(color, r, g, b)
		local cr, cg, cb = color:GetRGBA()
		return math.abs(cr - r) < 1e-6 and math.abs(cg - g) < 1e-6 and math.abs(cb - b) < 1e-6
	end
	check("A remaining-time curve is the within color at its limit", IsColor(remainingCurve:Evaluate(3), 1, 0, 0))
	check("A remaining-time curve is the beyond color past its limit", IsColor(remainingCurve:Evaluate(3.01), 0, 0, 1))
	check("A remaining-time curve is reused for the same inputs", TRB.Functions.Color:BuildRemainingTimeCurve(3, "FFFF0000", "FF0000FF") == remainingCurve)

	-- Old saves with the cooldown swipe off drew no cooldown time either, so the new time option starts off there.
	local classEntry = TRB.Data.classRegistryOrder[1]
	local specs = classEntry.specs
	local oldSave = { core = { thresholds = { icons = { showCooldown = false } } }, [classEntry.className] = {} }
	oldSave[classEntry.className][specs[1].specName] = { thresholds = { icons = { showCooldown = false } } }
	if specs[2] ~= nil then
		oldSave[classEntry.className][specs[2].specName] = { thresholds = { icons = { showCooldown = true } } }
	end
	if specs[3] ~= nil then
		oldSave[classEntry.className][specs[3].specName] = { thresholds = { icons = { showCooldown = false, showCooldownText = true } } }
	end
	TRB.Functions.Settings:MigrateThresholdIconCooldownText(oldSave)
	local migrated = oldSave[classEntry.className]
	check("Migration: the cooldown time starts off where the swipe was off", oldSave.core.thresholds.icons.showCooldownText == false
		and migrated[specs[1].specName].thresholds.icons.showCooldownText == false)
	check("Migration: a save with the swipe on, or the time already set, is left alone",
		(specs[2] == nil or migrated[specs[2].specName].thresholds.icons.showCooldownText == nil)
		and (specs[3] == nil or migrated[specs[3].specName].thresholds.icons.showCooldownText == true))

	-- A line's own Cooldown Tracking wins over the shared Track ability cooldowns.
	local Threshold = TRB.Functions.Threshold
	check("Tracking: a line tracks by default", Threshold:IsCooldownTracked(nil, nil) and Threshold:IsCooldownTracked({ trackCooldowns = true }, {}))
	check("Tracking: the shared setting off stops a line that uses it", not Threshold:IsCooldownTracked({ trackCooldowns = false }, { behavior = { cooldownTracking = "shared" } }))
	check("Tracking: Track wins over the shared setting off", Threshold:IsCooldownTracked({ trackCooldowns = false }, { behavior = { cooldownTracking = "on" } }))
	check("Tracking: Don't Track wins over the shared setting on", not Threshold:IsCooldownTracked({ trackCooldowns = true }, { behavior = { cooldownTracking = "off" } }))

	-- A line's own While on Cooldown wins over the shared Hide while on cooldown.
	local sharedOn = { trackCooldowns = true, hideOnCooldown = { enabled = true, mode = "gcd", gcdsMax = 2, timeMax = 3 } }
	local sharedOff = { trackCooldowns = true, hideOnCooldown = { enabled = false, mode = "gcd", gcdsMax = 2, timeMax = 3 } }
	local lineWindow = { mode = "time", gcdsMax = 1, timeMax = 5 }
	check("Hiding: nothing hides by default", Threshold:GetCooldownHideWindow(nil, nil) == nil
		and Threshold:GetCooldownHideWindow(TRB.Functions.Settings:DefaultThresholdBehaviorSettings(), {}) == nil)
	check("Hiding: the shared setting on hides a line that uses it", Threshold:GetCooldownHideWindow(sharedOn, { behavior = { onCooldown = "shared" } }) == sharedOn.hideOnCooldown)
	check("Hiding: Show wins over the shared setting on", Threshold:GetCooldownHideWindow(sharedOn, { behavior = { onCooldown = "show" } }) == nil)
	check("Hiding: Hide uses the line's own window with the shared setting off",
		Threshold:GetCooldownHideWindow(sharedOff, { behavior = { onCooldown = "hide", onCooldownWindow = lineWindow } }) == lineWindow)
	check("Hiding: Hide uses the line's own window with the shared setting on",
		Threshold:GetCooldownHideWindow(sharedOn, { behavior = { onCooldown = "hide", onCooldownWindow = lineWindow } }) == lineWindow)
	check("Hiding: Hide with no window of its own uses the shared one", Threshold:GetCooldownHideWindow(sharedOff, { behavior = { onCooldown = "hide" } }) == sharedOff.hideOnCooldown)

	-- A line's own With No Valid Target wins over the shared Hide with no valid target.
	local targetDefaults = TRB.Functions.Settings:DefaultThresholdBehaviorSettings()
	local targetCombat = { hideNoTarget = { enabled = true, outOfCombat = false } }
	local targetAlways = { hideNoTarget = { enabled = true, outOfCombat = true } }
	local function HidesWithoutTarget(behavior, noTarget, inCombat)
		return Threshold:HidesWithoutTarget(behavior, { behavior = { noTarget = noTarget } }, inCombat)
	end
	check("No target: nothing hides by default", not Threshold:HidesWithoutTarget(nil, nil, true) and not HidesWithoutTarget(targetDefaults, nil, true)
		and targetDefaults.hideNoTarget.enabled == false and targetDefaults.hideNoTarget.outOfCombat == false)
	check("No target: the shared setting hides in combat only, unless also out of combat", HidesWithoutTarget(targetCombat, "shared", true)
		and not HidesWithoutTarget(targetCombat, "shared", false) and HidesWithoutTarget(targetAlways, "shared", false))
	check("No target: also out of combat does nothing with the shared setting off",
		not HidesWithoutTarget({ hideNoTarget = { enabled = false, outOfCombat = true } }, "shared", false))
	check("No target: Show wins over the shared setting", not HidesWithoutTarget(targetAlways, "show", true))
	check("No target: Hide in Combat and Hide Always win over the shared setting off", HidesWithoutTarget(targetDefaults, "hideCombat", true)
		and not HidesWithoutTarget(targetAlways, "hideCombat", false) and HidesWithoutTarget(targetDefaults, "hideAlways", false))
	check("No target: a line's own hide needs range checks, as the shared setting does",
		Threshold:HidesAnyLineWithoutTarget({ thresholds = { behavior = targetDefaults, thresholdDictionary = { a = { behavior = { noTarget = "hideAlways" } } } } })
		and Threshold:HidesAnyLineWithoutTarget({ thresholds = { behavior = targetCombat, thresholdDictionary = {} } })
		and not Threshold:HidesAnyLineWithoutTarget({ thresholds = { behavior = targetDefaults, thresholdDictionary = { a = { behavior = { noTarget = "show" } } } } }))

	-- Every spec ships tracking cooldowns and following Global Options for it.
	local badDefaults = {}
	for _, entry in ipairs(TRB.Functions.Character:GetSpecRegistryEntriesOrdered()) do
		local classSettings = TRB.Data.settings[entry.className]
		local spec = classSettings ~= nil and classSettings[entry.specName] or nil
		local classFlags = TRB.Data.settings.core.global[entry.className]
		local flags = classFlags ~= nil and classFlags[entry.specName] or nil
		local behavior = spec ~= nil and spec.thresholds ~= nil and spec.thresholds.behavior or nil
		if spec ~= nil and spec.thresholds ~= nil and (behavior == nil or behavior.trackCooldowns ~= true
			or behavior.hideOnCooldown == nil or behavior.hideOnCooldown.enabled ~= false
			or flags == nil or flags.thresholdBehavior ~= true) then
			badDefaults[#badDefaults + 1] = entry.compositeKey
		end
	end
	local coreBehavior = TRB.Data.settings.core.thresholds.behavior
	check("Every spec tracks cooldowns and shows lines on cooldown by default, following Global Options", #badDefaults == 0
		and coreBehavior.trackCooldowns == true and coreBehavior.hideOnCooldown.enabled == false, table.concat(badDefaults, ", "))

	-- Use Global hands the spec cache Global Options' behavior settings, and its own once off.
	local liveEntry = TRB.Functions.Character:GetSpecRegistryEntry(TRB.Data.character.compositeKey or "")
	if liveEntry ~= nil then
		local flags = TRB.Data.settings.core.global[liveEntry.className][liveEntry.specName]
		local liveSpec = TRB.Data.settings[liveEntry.className][liveEntry.specName]
		local wasGlobal = flags.thresholdBehavior
		local function CachedBehavior(useGlobal)
			flags.thresholdBehavior = useGlobal
			TRB.Functions.Character:FillSpecializationCacheSettings(liveEntry.className, liveEntry.specName)
			return TRB.Data.specCache[liveEntry.compositeKey].settings.thresholds.behavior
		end
		local onGlobal = CachedBehavior(true) == TRB.Data.settings.core.thresholds.behavior
		local onSpec = CachedBehavior(false) == liveSpec.thresholds.behavior
		CachedBehavior(wasGlobal)
		check("Use Global: the spec follows Global Options' Threshold Line Behavior, or its own once off", onGlobal and onSpec)
	end

	local snapshotData = TRB.Data.snapshotData
	if snapshotData == nil then
		check("The live spec has snapshot data", false)
		return failures
	end
	local snapshots = snapshotData.snapshots

	-- A talent change that leaves no ability with a line.
	local resourceNode = TRB.Frames.barGroups.primary:GetNode(1)
	local function ListAgain(spells)
		TRB.Functions.Character:GetThresholdSpells(spells, TRB.Data.talents)
		TRB.Functions.Class:RecreateThresholds(TRB.Data.specCache[TRB.Data.character.compositeKey].settings, TRB.Frames.barGroups)
	end
	resourceNode:RegisterThreshold(G.CreateFrame("Frame"))
	ListAgain({})
	check("The resource bar keeps no line once no ability with one is left", #resourceNode:GetThresholds() == 0, #resourceNode:GetThresholds())
	ListAgain(TRB.Data.spellsData.spells)

	-- Forever lists only known spells, and the stubs know none.
	local isSpellKnown = G.C_SpellBook.IsSpellKnown
	if TRB.Flavor.thresholdsRequireKnown then
		G.C_SpellBook.IsSpellKnown = function() return true end
		TRB.Functions.Character:RefreshThresholdSpellsLearned()
	end
	local talents = TRB.Data.talents
	if isLiveDruid then
		talents.IsTalentActive = function() return true end
		TRB.Functions.Character:GetThresholdSpells(TRB.Data.spellsData.spells, talents)
	end

	-- Only enabled lines track their cooldowns, so every line starts enabled for these checks.
	local liveDictionary = TRB.Data.specCache[TRB.Data.character.compositeKey].settings.thresholds.thresholdDictionary
	local enabledSaved = {}
	for key, entry in pairs(liveDictionary) do
		enabledSaved[key] = entry.enabled
		entry.enabled = true
	end
	TRB.Functions.ThresholdCooldowns:Sync()
	local function RestoreEnabled()
		for key, enabled in pairs(enabledSaved) do
			liveDictionary[key].enabled = enabled
		end
		if isLiveDruid then
			talents.IsTalentActive = nil
			TRB.Functions.Character:GetThresholdSpells(TRB.Data.spellsData.spells, talents)
		end
		TRB.Functions.ThresholdCooldowns:Sync()
	end

	-- Hide with no valid target, on the first learned line whose ability needs one.
	local targetKeys = {}
	for key in pairs(TRB.Data.cache.thresholdSpellsByKey) do
		targetKeys[#targetKeys + 1] = key
	end
	table.sort(targetKeys)
	local targetSpell = nil
	for _, key in ipairs(targetKeys) do
		local spell = TRB.Data.cache.thresholdSpellsByKey[key]
		if targetSpell == nil and spell:NeedsTarget() then
			targetSpell = spell
		end
	end
	if targetSpell ~= nil then
		local key = targetSpell.settingKey
		local settings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
		local dictEntry = settings.thresholds.thresholdDictionary[key]
		local shared = settings.thresholds.behavior.hideNoTarget
		local nodeFrame = G.CreateFrame("Frame")
		local nodeThresholds = {}
		local node = {
			GetFrame = function() return nodeFrame end,
			GetThresholds = function() return nodeThresholds end,
			RegisterThreshold = function(_, frame) nodeThresholds[#nodeThresholds + 1] = frame end,
		}
		local bar = TRB.Classes.ThresholdBar:New(targetSpell.barTarget)
		bar:Set(node, 1000000)
		local state = TRB.Classes.ThresholdState:New()
		state:Refresh(settings)
		local data = { thresholdSpells = { targetSpell }, spells = TRB.Data.spellsData.spells, talents = TRB.Data.talents, requireKnown = false }
		-- A cost on the bar, so the line draws.
		targetSpell.attributes.trbDriver = true
		local snowflakes = { before = { trbDriver = function(line) line.resourceAmount = 1 return true end } }
		local inRange = nil
		local saved = { G.C_Spell.IsSpellInRange, G.C_Spell.SpellHasRange, G.C_Spell.IsSpellHarmful, TRB.Data.character.inCombat, shared.enabled, shared.outOfCombat,
			dictEntry.behavior, dictEntry.colors }
		G.C_Spell.IsSpellInRange = function() return inRange end
		-- Draws a tick with the target in range, out of range, or missing (nil), in or out of combat.
		local function Drawn(range, inCombat)
			inRange = range
			TRB.Data.character.inCombat = inCombat
			TRB.Functions.Character:InvalidateSpellRanges()
			local ok, err = pcall(Threshold.UpdateSpellThresholds, Threshold, bar, state, data, snowflakes)
			-- An error isn't a hidden line.
			if not ok then
				check(key .. ": the line draws without an error", false, tostring(err))
				return nil
			end
			local frame = nodeThresholds[1]
			return frame ~= nil and frame:IsShown()
		end
		local function SetShared(enabled, outOfCombat)
			shared.enabled, shared.outOfCombat = enabled, outOfCombat
			Edited()
		end

		SetShared(false, false)
		dictEntry.behavior = nil
		check(key .. ": with hiding off, a line with no target draws", Drawn(nil, true) and Drawn(nil, false))
		SetShared(true, false)
		check(key .. ": hiding hides a line with no target in combat", not Drawn(nil, true))
		check(key .. ": it draws with a target in range or out of range", Drawn(true, true) and Drawn(false, true))
		check(key .. ": out of combat, it draws with no target", Drawn(nil, false))
		SetShared(true, true)
		check(key .. ": also out of combat hides it there too", not Drawn(nil, false))
		dictEntry.colors = { colorMode = "static", staticColor = { color = "FFFF0000" } }
		Edited()
		check(key .. ": a Static color line hides too", not Drawn(nil, true))
		dictEntry.colors = saved[8]
		dictEntry.behavior = { noTarget = "show" }
		Edited()
		check(key .. ": Show wins over the shared setting", Drawn(nil, true) and Drawn(nil, false))
		SetShared(false, false)
		dictEntry.behavior = { noTarget = "hideCombat" }
		Edited()
		check(key .. ": Hide in Combat hides it in combat only, with the shared setting off", not Drawn(nil, true) and Drawn(nil, false))
		dictEntry.behavior = { noTarget = "hideAlways" }
		Edited()
		check(key .. ": Hide Always hides it out of combat too", not Drawn(nil, true) and not Drawn(nil, false))
		targetSpell.rangeCheck = false
		Edited()
		check(key .. ": a line without range checks never hides", Drawn(nil, true))
		targetSpell.rangeCheck = true
		Edited()
		G.C_Spell.IsSpellHarmful = function() return false end
		TRB.Data.cache.values.rangeInfo = {}
		check(key .. ": a line whose ability can't be cast on enemies never hides", Drawn(nil, true))
		G.C_Spell.IsSpellHarmful = saved[3]
		G.C_Spell.SpellHasRange = function() return false end
		TRB.Data.cache.values.rangeInfo = {}
		check(key .. ": a line whose ability has no range never hides, nor reads out of range", Drawn(nil, true) and targetSpell:GetIsSpellInRange())

		G.C_Spell.IsSpellInRange, G.C_Spell.SpellHasRange = saved[1], saved[2]
		TRB.Data.character.inCombat = saved[4]
		SetShared(saved[5], saved[6])
		dictEntry.behavior = saved[7]
		targetSpell.attributes.trbDriver = nil
		Edited()
		TRB.Data.cache.values.rangeInfo = {}
		TRB.Functions.Character:InvalidateSpellRanges()
	else
		print("INFO " .. tostring(TRB.Data.character.compositeKey) .. " has no threshold line that needs a target")
	end

	-- A custom threshold line has no ability, so hiding with no valid target passes it by.
	do
		local settings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
		local guid = "trbDriverNoTarget"
		local dictionaryKey = TRB.Functions.Settings:GetCustomThresholdDictionaryKey(guid)
		local createdList = settings.thresholds.customThresholds == nil
		settings.thresholds.customThresholds = settings.thresholds.customThresholds or {}
		settings.thresholds.customThresholds[guid] = TRB.Functions.Settings:NormalizeCustomThresholdLine({ guid = guid, name = "Driver", barTarget = "primary", value = 1,
			iconSourceType = "none", iconSourceId = 0 }, guid)
		settings.thresholds.thresholdDictionary[dictionaryKey] = TRB.Functions.Settings:DefaultThresholdDictionaryEntry(true)
		local shared = settings.thresholds.behavior.hideNoTarget
		local saved = { shared.enabled, shared.outOfCombat, TRB.Data.character.inCombat, Threshold.AdjustThresholdDisplay }
		local reached = 0
		Threshold.AdjustThresholdDisplay = function(self, spell, ...)
			if spell.settingKey == dictionaryKey then
				reached = reached + 1
			end
			return saved[4](self, spell, ...)
		end
		local function Draw()
			return pcall(Threshold.UpdateCustomThresholdLines, Threshold, settings, TRB.Frames.barGroups)
		end
		local baseOk, baseErr = Draw()
		if baseOk and reached > 0 then
			shared.enabled, shared.outOfCombat = true, true
			TRB.Data.character.inCombat = true
			local ok, err = Draw()
			check("a custom threshold line draws with hiding with no valid target on", ok, tostring(err))
		else
			print("INFO no custom threshold line drew in the harness: " .. tostring(baseErr))
		end
		shared.enabled, shared.outOfCombat, TRB.Data.character.inCombat, Threshold.AdjustThresholdDisplay = saved[1], saved[2], saved[3], saved[4]
		settings.thresholds.customThresholds[guid] = nil
		settings.thresholds.thresholdDictionary[dictionaryKey] = nil
		if createdList then
			settings.thresholds.customThresholds = nil
		end
		Draw()
	end

	-- With no line castable on enemies, a spec's tab leaves out the no-target rows, and the whole section without a cooldown line.
	do
		local harmful = G.C_Spell.IsSpellHarmful
		G.C_Spell.IsSpellHarmful = function() return false end
		TRB.Data.cache.values.rangeInfo = {}
		local entry = TRB.Functions.Character:GetSpecRegistryEntry(TRB.Data.character.compositeKey)
		local hasCooldownLine = false
		for _, spell in pairs(TRB.Data.specCache[TRB.Data.character.compositeKey].spellsData.spells) do
			if type(spell) == "table" and spell.Is ~= nil and (spell:Is("TRB.Classes.SpellThreshold") or spell:Is("TRB.Classes.SpellComboPointThreshold")) and spell.hasCooldown == true then
				hasCooldownLine = true
			end
		end
		local controls = { checkBoxes = {}, colors = {}, dropDown = {} }
		local ok, y = pcall(TRB.Functions.OptionsUi.Thresholds.GenerateThresholdLineBehaviorOptions, TRB.Functions.OptionsUi.Thresholds, G.CreateFrame("Frame"), controls,
			TRB.Data.settings[entry.className][entry.specName], entry.classId, entry.specId, -100)
		check("with no line castable on enemies, the Threshold Line Behavior section offers no target rows",
			ok and controls.checkBoxes.thresholdBehaviorHideNoTarget == nil and (controls.checkBoxes.thresholdBehaviorTrackCooldowns ~= nil) == hasCooldownLine
			and (hasCooldownLine or y == -100), tostring(y))
		G.C_Spell.IsSpellHarmful = harmful
		TRB.Data.cache.values.rangeInfo = {}
	end

	-- The tracked set, as the tracker builds it: learned cooldown lines plus the descriptor's cooldownSpells.
	local keys = {}
	for key, spell in pairs(TRB.Data.cache.thresholdSpellsByKey) do
		if spell.hasCooldown and snapshots[spell.id] ~= nil then
			keys[#keys + 1] = key
		end
	end
	table.sort(keys)
	local trackedCooldowns = {}
	local trackedCount = 0
	local function Count(spell)
		local snapshot = spell ~= nil and snapshots[spell.id] or nil
		if snapshot ~= nil and trackedCooldowns[snapshot.cooldown] == nil then
			trackedCooldowns[snapshot.cooldown] = spell
			trackedCount = trackedCount + 1
		end
	end
	local plainSpell, chargeSpell = nil, nil
	for _, key in ipairs(keys) do
		local spell = TRB.Data.cache.thresholdSpellsByKey[key]
		Count(spell)
		if spell.hasCharges then
			chargeSpell = chargeSpell or spell
		else
			plainSpell = plainSpell or spell
		end
	end
	local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	if descriptor ~= nil and descriptor.cooldownSpells ~= nil then
		for _, key in ipairs(descriptor.cooldownSpells) do
			Count(TRB.Data.spellsData.spells[key])
		end
	end
	if trackedCount == 0 then
		print("INFO " .. tostring(TRB.Data.character.compositeKey) .. " has no threshold line with a cooldown")
		G.C_SpellBook.IsSpellKnown = isSpellKnown
		RestoreEnabled()
		return failures
	end

	-- Stubs: a controlled clock, sentinel secrets, per-spell cooldown readings, and Cooldown frames that record their loads.
	local SECRET = setmetatable({}, { __tostring = function() return "SECRET" end })
	local now = 1000
	local saved = {
		GetTime = G.GetTime,
		issecretvalue = G.issecretvalue,
		GetSpellCooldown = G.C_Spell.GetSpellCooldown,
		GetSpellCharges = G.C_Spell.GetSpellCharges,
		GetSpellCooldownDuration = G.C_Spell.GetSpellCooldownDuration,
		GetSpellChargeDuration = G.C_Spell.GetSpellChargeDuration,
		CreateFrame = G.CreateFrame,
	}
	G.GetTime = function() return now end
	local secretsOn = true
	G.issecretvalue = function(value) return secretsOn and value == SECRET end
	local readings = {}
	-- Only reads of tracked spells count: the GCD bar and Skyriding read their own spells on the same events.
	local trackedIds = {}
	for cooldown in pairs(trackedCooldowns) do
		trackedIds[cooldown:GetSpell():GetRankedId()] = true
	end
	local cooldownReads = 0
	local readsById = {}
	-- Readings handed out one per read before `readings` applies, for a change seen differently a frame later.
	local queued = {}
	G.C_Spell.GetSpellCooldown = function(id)
		if trackedIds[id] then
			cooldownReads = cooldownReads + 1
		end
		readsById[id] = (readsById[id] or 0) + 1
		if queued[id] ~= nil and #queued[id] > 0 then
			return table.remove(queued[id], 1)
		end
		return readings[id] or saved.GetSpellCooldown(id)
	end
	local chargeReads = 0
	local chargeReading = { currentCharges = SECRET, maxCharges = 2, cooldownStartTime = SECRET, cooldownDuration = SECRET, chargeModRate = 1, isActive = true }
	G.C_Spell.GetSpellCharges = function()
		chargeReads = chargeReads + 1
		return chargeReading
	end
	local durationObject = { HasSecretValues = function() return true end }
	local noDurationObject = false
	G.C_Spell.GetSpellCooldownDuration = function(id) return not noDurationObject and readings[id] ~= nil and durationObject or nil end
	G.C_Spell.GetSpellChargeDuration = G.C_Spell.GetSpellCooldownDuration
	local cooldownFrames = {}
	G.CreateFrame = function(frameType, ...)
		local frame = saved.CreateFrame(frameType, ...)
		if frameType == "Cooldown" then
			frame.loads = 0
			frame.SetCooldownFromDurationObject = function(self, object)
				self.loaded = object
				self.loads = self.loads + 1
			end
			frame.Clear = function(self) self.loaded = nil end
			cooldownFrames[#cooldownFrames + 1] = frame
		end
		return frame
	end

	local function Fire(spellId)
		stubs.fireEvents(spellId ~= nil and ("SPELL_UPDATE_COOLDOWN:" .. spellId) or "SPELL_UPDATE_COOLDOWN", ctx.addonName)
	end
	local function Reading(isActive, isOnGCD, startTime, duration)
		return { isActive = isActive, isOnGCD = isOnGCD, isEnabled = true, modRate = 1, startTime = startTime or SECRET, duration = duration or SECRET }
	end

	if plainSpell ~= nil then
		local id = plainSpell:GetRankedId()
		local cooldown = snapshots[plainSpell.id].cooldown
		local label = plainSpell.settingKey

		readings[id] = Reading(true, false)
		cooldownReads = 0
		Fire(987654321)
		check(label .. ": an event naming an untracked spell reads no cooldown", cooldownReads == 0, cooldownReads .. " reads")

		readings[id] = Reading(true, true)
		Fire(id)
		check(label .. ": the GCD alone doesn't start a cooldown", not cooldown.onCooldown)

		readings[id] = Reading(true, false)
		local reads = readsById[id] or 0
		Fire(id)
		check(label .. ": its own cooldown starts on isOnGCD false", cooldown.onCooldown and cooldown:IsUnusable())
		check(label .. ": one read per event naming it", (readsById[id] or 0) - reads == 1, ((readsById[id] or 0) - reads) .. " reads")
		check(label .. ": secret times leave no plain timing", not cooldown:HasPlainTiming())
		local widget = cooldownFrames[#cooldownFrames]
		check(label .. ": the end widget loads the duration object", widget ~= nil and widget.loaded == durationObject)

		readings[id] = Reading(true, true)
		Fire(id)
		check(label .. ": a GCD reading in the start's frame doesn't end it", cooldown.onCooldown)

		now = now + 1
		readings[id] = Reading(true, nil)
		local version = cooldown.version
		local loads = widget ~= nil and widget.loads or 0
		Fire(id)
		check(label .. ": a reduction keeps it on cooldown", cooldown.onCooldown)
		check(label .. ": a reduction retimes it and reloads the end widget", cooldown.version > version and widget ~= nil and widget.loads > loads)

		local onDone = widget ~= nil and widget:GetScript("OnCooldownDone") or nil
		if onDone ~= nil then
			onDone(widget)
		end
		check(label .. ": the end widget ends it", not cooldown.onCooldown)

		now = now + 1
		readings[id] = Reading(true, false)
		Fire(id)
		now = now + 1
		readings[id] = Reading(true, true)
		Fire(id)
		check(label .. ": a later GCD-only reading ends it (reset or finishing reduction)", not cooldown.onCooldown)

		now = now + 1
		readings[id] = Reading(true, false)
		Fire(id)
		now = now + 1
		readings[id] = Reading(false, nil)
		Fire(id)
		check(label .. ": isActive false ends it", not cooldown.onCooldown)

		local before = cooldownReads
		Fire(nil)
		check("An event naming no spell reads every tracked cooldown once", cooldownReads - before == trackedCount,
			(cooldownReads - before) .. " reads for " .. trackedCount .. " tracked")

		now = now + 1
		secretsOn = false
		readings[id] = Reading(true, false, now, 30)
		Fire(id)
		check(label .. ": plain times give a plain end", cooldown:HasPlainTiming() and cooldown.endsAt == now + 30)
		secretsOn = true
		now = now + 1
		readings[id] = Reading(false, nil)
		Fire(id)

		now = now + 1
		readings[id] = Reading(true, false)
		Fire(id)
		now = now + 1
		queued[id] = { Reading(true, nil), Reading(true, true) }
		Fire(id)
		check(label .. ": a change that leaves only the GCD a frame later ends it", not cooldown.onCooldown)

		-- The stubs run every timer at once, so the end timer is checked by the delay it asked for.
		now = now + 1
		secretsOn = false
		noDurationObject = true
		local delays = {}
		local after = G.C_Timer.After
		G.C_Timer.After = function(delay, fn)
			delays[#delays + 1] = delay
			return after(delay, fn)
		end
		readings[id] = Reading(true, false, now, 30)
		Fire(id)
		G.C_Timer.After = after
		noDurationObject = false
		secretsOn = true
		local timed = false
		for _, delay in ipairs(delays) do
			if math.abs(delay - 30) < 1e-6 then
				timed = true
			end
		end
		check(label .. ": with no duration object, its plain end time ends it", timed and not cooldown.onCooldown)
		readings[id] = Reading(false, nil)
	end

	if chargeSpell ~= nil then
		local id = chargeSpell:GetRankedId()
		local cooldown = snapshots[chargeSpell.id].cooldown
		local label = chargeSpell.settingKey

		now = now + 1
		readings[id] = Reading(true, nil)
		Fire(id)
		check(label .. ": a charge spell with charges left isn't on cooldown", not cooldown.onCooldown)

		readings[id] = Reading(true, false)
		Fire(id)
		check(label .. ": no charges left puts a charge spell on cooldown", cooldown.onCooldown and cooldown:IsUnusable())

		local before = chargeReads
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		check(label .. ": a charge event re-reads the counts", chargeReads > before)
		check(label .. ": secret counts still read as unusable", cooldown:IsUnusable())

		now = now + 1
		readings[id] = Reading(true, nil)
		Fire(id)
		check(label .. ": a charge coming back ends its cooldown", not cooldown.onCooldown and not cooldown:IsUnusable())
		check(label .. ": a charge coming back keeps the recharge", cooldown.isActive and cooldown.rechargeDurationObject == durationObject)
		cooldown:MarkEnded()
		check(label .. ": the end of a no-charges cooldown leaves the recharge", cooldown.rechargeDurationObject == durationObject)

		-- The icon swipe, on a line frame built over the recording Cooldown stub.
		local settings = TRB.Data.specCache[TRB.Data.character.compositeKey].settings
		local dictEntry = settings.thresholds.thresholdDictionary[chargeSpell.settingKey]
		local lineFrame = G.CreateFrame("Frame")
		TRB.Functions.Threshold:ResetThresholdLine(lineFrame, settings, true)
		local swipe = lineFrame.icon.cooldown
		-- What another addon's hook does as a cooldown is set, once a check sets one.
		local afterSetCooldown = nil
		swipe.SetCooldown = function(self, _, duration)
			self.loaded = duration ~= 0 and duration or nil
			if afterSetCooldown ~= nil then
				afterSetCooldown()
			end
		end
		-- The template's look: a swipe, no edge, and countdown numbers.
		swipe.drawSwipe, swipe.drawEdge, swipe.hideNumbers = true, false, false
		swipe.GetDrawSwipe = function(self) return self.drawSwipe end
		swipe.SetDrawSwipe = function(self, value) self.drawSwipe = value end
		swipe.GetDrawEdge = function(self) return self.drawEdge end
		swipe.SetDrawEdge = function(self, value) self.drawEdge = value end
		swipe.GetHideCountdownNumbers = function(self) return self.hideNumbers end
		swipe.SetHideCountdownNumbers = function(self, value) self.hideNumbers = value end
		local showCooldown, lineEnabled = settings.thresholds.icons.showCooldown, dictEntry.enabled
		settings.thresholds.icons.showCooldown = true
		dictEntry.enabled = true
		local function DrawSwipe(step, level)
			TRB.Functions.Threshold:BeginDisplayPass(settings)
			local ok, err = pcall(TRB.Functions.Threshold.AdjustThresholdDisplay, TRB.Functions.Threshold, chargeSpell, chargeSpell.settingKey, lineFrame, true,
				level or TRB.Data.constants.frameLevels.thresholdOver, 0, settings.colors.threshold.over.color, snapshots[chargeSpell.id], settings, dictEntry)
			if not ok then
				check(label .. ": the line draws " .. step, false, tostring(err))
			end
		end

		DrawSwipe("with charges left")
		check(label .. ": by default a charge recharging with charges left draws only the swipe's edge",
			swipe.loaded == durationObject and swipe.drawSwipe == false and swipe.drawEdge == true)
		-- Hiding for the whole cooldown waits for the last charge.
		local behavior = settings.thresholds.behavior
		local hideSaved = behavior.hideOnCooldown
		behavior.hideOnCooldown = { enabled = true, mode = "time", gcdsMax = 2, timeMax = 0 }
		DrawSwipe("hiding on cooldown, with charges left")
		check(label .. ": hiding on cooldown leaves a charge line with charges left", lineFrame:IsShown())
		behavior.hideOnCooldown = hideSaved

		local reads, version = chargeReads, cooldown.version
		Fire(id)
		check(label .. ": a cooldown event naming a recharging spell re-reads its recharge", chargeReads - reads == 1 and cooldown.version > version,
			(chargeReads - reads) .. " reads")

		chargeReading.isActive = false
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		check(label .. ": the recharge clears once every charge is up", not cooldown.isActive and cooldown.rechargeDurationObject == nil)
		DrawSwipe("with every charge up")
		check(label .. ": the swipe clears once every charge is up", swipe.loaded == nil)
		reads = chargeReads
		Fire(id)
		check(label .. ": a cooldown event with every charge up reads no recharge", chargeReads == reads, (chargeReads - reads) .. " reads")

		readings[id] = Reading(true, false)
		chargeReading.isActive = true
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		Fire(id)
		DrawSwipe("with no charges left")
		check(label .. ": the swipe shows the recharge with no charges left", cooldown.onCooldown and swipe.loaded == durationObject)
		check(label .. ": by default a cooldown draws the template's swipe and time",
			swipe.drawSwipe == true and swipe.drawEdge == false and swipe.hideNumbers == false and swipe.noCooldownCount == nil)
		behavior.hideOnCooldown = { enabled = true, mode = "time", gcdsMax = 2, timeMax = 0 }
		DrawSwipe("hiding on cooldown, with no charges left")
		check(label .. ": hiding on cooldown hides a charge line with no charges left", not lineFrame:IsShown())
		behavior.hideOnCooldown = hideSaved

		local icons = settings.thresholds.icons
		local iconsSaved = { icons.showCooldown, icons.showCooldownText, icons.rechargeMode }
		now = now + 1
		readings[id] = Reading(true, nil)
		Fire(id)
		icons.rechargeMode = "edge"
		DrawSwipe("as an edge")
		check(label .. ": Swipe edge only draws the recharge's edge without the swipe",
			swipe.loaded == durationObject and swipe.drawSwipe == false and swipe.drawEdge == true)
		icons.rechargeMode = "hidden"
		DrawSwipe("hiding the recharge")
		check(label .. ": Hide until no charges are left clears a recharge with charges left", swipe.loaded == nil)
		readings[id] = Reading(true, false)
		Fire(id)
		DrawSwipe("hiding the recharge, with no charges left")
		check(label .. ": Hide until no charges are left still draws the full cooldown with none left",
			swipe.loaded == durationObject and swipe.drawSwipe == true and swipe.drawEdge == false)
		icons.rechargeMode = "full"

		icons.showCooldown = false
		DrawSwipe("without the swipe")
		check(label .. ": turning the swipe off keeps the time", swipe.loaded == durationObject and swipe.drawSwipe == false and swipe.hideNumbers == false)
		icons.showCooldown = true
		icons.showCooldownText = false
		DrawSwipe("without the time")
		check(label .. ": turning the time off hides the numbers and cooldown text addons' text",
			swipe.loaded == durationObject and swipe.drawSwipe == true and swipe.hideNumbers == true and swipe.noCooldownCount == true)
		icons.showCooldown = false
		DrawSwipe("with neither")
		check(label .. ": turning the swipe and the time off draws nothing", swipe.loaded == nil)
		icons.showCooldown, icons.showCooldownText = true, true

		-- Some lines have no icon settings until the options panel creates them.
		local hadIconOverride = dictEntry.icon ~= nil
		dictEntry.icon = dictEntry.icon or { enabled = false }
		local iconOverride = dictEntry.icon
		local overrideSaved = { iconOverride.enabled, iconOverride.showCooldown }
		iconOverride.showCooldown = false
		DrawSwipe("with an unused line setting")
		check(label .. ": a line's own setting waits for its icon override", swipe.loaded == durationObject and swipe.drawSwipe == true)
		iconOverride.enabled = true
		DrawSwipe("with the line's own setting")
		check(label .. ": a line's own setting wins with its icon override on", swipe.loaded == durationObject and swipe.drawSwipe == false)
		iconOverride.enabled, iconOverride.showCooldown = overrideSaved[1], overrideSaved[2]
		if not hadIconOverride then
			dictEntry.icon = nil
		end
		icons.showCooldown, icons.showCooldownText, icons.rechargeMode = iconsSaved[1], iconsSaved[2], iconsSaved[3]

		TRB.Functions.ThresholdCooldowns:Disable()
		DrawSwipe("once untracked")
		check(label .. ": the recharge and swipe clear once nothing tracks the spell", not cooldown.isActive and swipe.loaded == nil)

		-- CDM Dark Mode colors the icon under every cooldown that is set.
		local texture, isGray = lineFrame.icon.texture, nil
		texture.SetDesaturated = function(_, value) isGray = value end
		afterSetCooldown = function() isGray = false end
		local desaturated, thresholdUnder = icons.desaturated, TRB.Data.constants.frameLevels.thresholdUnder
		icons.desaturated = true
		cooldown:Start({ startTime = now - 1, duration = 30, modRate = 1, isActive = true, isOnGCD = false })
		DrawSwipe("on cooldown, not usable", thresholdUnder)
		check(label .. ": an icon stays gray when another addon colors it as its swipe starts", swipe.loaded == 30 and isGray == true)
		cooldown:MarkEnded()
		DrawSwipe("off cooldown, not usable", thresholdUnder)
		check(label .. ": an icon stays gray when another addon colors it as its swipe clears", swipe.loaded == nil and isGray == true)
		DrawSwipe("off cooldown, usable")
		check(label .. ": the icon takes its color back once the ability is usable", isGray == false)
		cooldown:Start({ startTime = now - 1, duration = 30, modRate = 1, isActive = true, isOnGCD = false })
		DrawSwipe("on cooldown, usable")
		check(label .. ": and keeps it as a swipe starts on it", swipe.loaded == 30 and isGray == false)
		cooldown:MarkEnded()
		icons.desaturated = desaturated
		TRB.Functions.ThresholdCooldowns:Enable()

		settings.thresholds.icons.showCooldown = showCooldown
		dictEntry.enabled = lineEnabled
	end

	-- Threshold Line Behavior, on a line whose cooldown no other line or bar text shares.
	local linesPerCooldown = {}
	for _, key in ipairs(keys) do
		local cooldown = snapshots[TRB.Data.cache.thresholdSpellsByKey[key].id].cooldown
		linesPerCooldown[cooldown] = (linesPerCooldown[cooldown] or 0) + 1
	end
	if descriptor ~= nil and descriptor.cooldownSpells ~= nil then
		for _, key in ipairs(descriptor.cooldownSpells) do
			local spell = TRB.Data.spellsData.spells[key]
			local snapshot = spell ~= nil and snapshots[spell.id] or nil
			if snapshot ~= nil then
				linesPerCooldown[snapshot.cooldown] = 2
			end
		end
	end
	local behaviorSpell = nil
	for _, key in ipairs(keys) do
		local spell = TRB.Data.cache.thresholdSpellsByKey[key]
		if behaviorSpell == nil and linesPerCooldown[snapshots[spell.id].cooldown] == 1 then
			behaviorSpell = spell
		end
	end
	if behaviorSpell ~= nil then
		local id = behaviorSpell:GetRankedId()
		local key = behaviorSpell.settingKey
		local cooldown = snapshots[behaviorSpell.id].cooldown
		local Cooldowns = TRB.Functions.ThresholdCooldowns
		local registryEntry = TRB.Functions.Character:GetSpecRegistryEntry(TRB.Data.character.compositeKey)
		local hasForms = (TRB.Functions.Character:GetActiveSpecDescriptor() or {}).forms ~= nil

		-- A spec with forms tracks a line any of its class's specs' settings track, so changes go to all of them.
		local lineEntries, behaviors = {}, {}
		for _, entry in ipairs(TRB.Functions.Character:GetSpecRegistryEntriesOrdered()) do
			local cache = TRB.Data.specCache[entry.compositeKey]
			if (entry.compositeKey == registryEntry.compositeKey or (hasForms and entry.classId == registryEntry.classId))
				and cache ~= nil and cache.settings ~= nil and cache.settings.thresholds ~= nil then
				local dictionary = cache.settings.thresholds.thresholdDictionary
				local lineEntry = dictionary[key]
				local created = lineEntry == nil
				if created then
					lineEntry = { enabled = true }
					dictionary[key] = lineEntry
				end
				lineEntries[#lineEntries + 1] = { dictionary = dictionary, entry = lineEntry, created = created, enabled = lineEntry.enabled, behavior = lineEntry.behavior,
					isLive = entry.compositeKey == registryEntry.compositeKey }
				local behavior = cache.settings.thresholds.behavior
				if behaviors[behavior] == nil then
					behaviors[behavior] = behavior.trackCooldowns
				end
			end
		end
		local function SetLine(field, value, liveOnly)
			for _, lineEntry in ipairs(lineEntries) do
				if not liveOnly or lineEntry.isLive then
					lineEntry.entry[field] = value
				end
			end
			Edited()
		end
		local function SetShared(value)
			for behavior in pairs(behaviors) do
				behavior.trackCooldowns = value
			end
			Cooldowns:Sync()
		end
		local function ReadsOnEvent()
			local before = readsById[id] or 0
			Fire(id)
			return (readsById[id] or 0) - before
		end

		SetLine("enabled", true)
		-- Plain times, as for an options change out of combat, so a line that joins reads its running cooldown.
		readings[id] = Reading(true, false, now - 1, 30)
		check(key .. ": a tracked line reads its cooldown on an event naming it", ReadsOnEvent() == 1 and cooldown.onCooldown)
		SetLine("behavior", { cooldownTracking = "off" })
		check(key .. ": Don't Track ends its cooldown", not cooldown.onCooldown and not cooldown:IsUnusable())
		check(key .. ": Don't Track drops it from the event filter", ReadsOnEvent() == 0)
		if hasForms and #lineEntries > 1 then
			SetLine("behavior", nil)
			SetLine("behavior", { cooldownTracking = "off" }, true)
			check(key .. ": another form's settings still tracking it keep it tracked", cooldown.onCooldown and ReadsOnEvent() == 1)
			SetLine("behavior", { cooldownTracking = "off" })
		end
		SetShared(false)
		SetLine("behavior", { cooldownTracking = "on" })
		check(key .. ": Track keeps it with the shared setting off, reading it as it joins", cooldown.onCooldown and ReadsOnEvent() == 1)
		SetLine("behavior", { cooldownTracking = "shared" })
		check(key .. ": the shared setting off drops a line that uses it", not cooldown.onCooldown and ReadsOnEvent() == 0)
		SetShared(true)
		check(key .. ": the shared setting back on tracks it again", cooldown.onCooldown and ReadsOnEvent() == 1)

		-- In combat the times are secret, so joining reads the ability's own cooldown from the never-secret flag.
		local function TotalLoads()
			local total = 0
			for _, frame in ipairs(cooldownFrames) do
				total = total + frame.loads
			end
			return total
		end
		SetLine("behavior", { cooldownTracking = "off" })
		readings[id] = Reading(true, false)
		local loads = TotalLoads()
		SetLine("behavior", { cooldownTracking = "on" })
		check(key .. ": joining mid-cooldown in combat starts it and its end widget", cooldown.onCooldown and not cooldown:HasPlainTiming() and TotalLoads() > loads)
		SetLine("behavior", { cooldownTracking = "off" })
		readings[id] = Reading(true, true)
		SetLine("behavior", { cooldownTracking = "on" })
		check(key .. ": joining in combat during only the GCD leaves it off cooldown", not cooldown.onCooldown)
		readings[id] = Reading(true, false, now - 1, 30)
		SetLine("enabled", false)
		check(key .. ": a disabled line drops out", not cooldown.onCooldown and ReadsOnEvent() == 0)

		-- An On Cooldown Color Indicator needs the cooldown, whatever the line's own settings say.
		local liveSpec = TRB.Data.settings[registryEntry.className][registryEntry.specName]
		local createdShared, createdIndicators = false, false
		local function SetOnCooldownIndicator(on)
			if on then
				createdShared = liveSpec.colors.shared == nil
				liveSpec.colors.shared = liveSpec.colors.shared or {}
				local shared = liveSpec.colors.shared
				createdIndicators = shared.indicatorColors == nil
				shared.indicatorColors = shared.indicatorColors or {}
				shared.indicatorColors.trbDriverOnCooldown = { custom = { conditions = {
					{ source = Threshold.CONDITION_SOURCE, state = Threshold.ConditionState.ON_COOLDOWN, settingKey = key },
				} } }
			else
				local shared = liveSpec.colors.shared
				shared.indicatorColors.trbDriverOnCooldown = nil
				if createdIndicators then
					shared.indicatorColors = nil
				end
				if createdShared then
					liveSpec.colors.shared = nil
				end
			end
			Cooldowns:Sync()
		end
		SetOnCooldownIndicator(true)
		check(key .. ": an On Cooldown Color Indicator keeps a disabled line tracked", cooldown.onCooldown and ReadsOnEvent() == 1)
		SetOnCooldownIndicator(false)
		SetLine("enabled", true)

		-- The tick hands an untracked line no snapshot, so none of its rules, colors, or swipe see the cooldown.
		local settings = TRB.Data.specCache[registryEntry.compositeKey].settings
		local nodeFrame = G.CreateFrame("Frame")
		local nodeThresholds = {}
		local node = {
			GetFrame = function() return nodeFrame end,
			GetThresholds = function() return nodeThresholds end,
			RegisterThreshold = function(_, frame) nodeThresholds[#nodeThresholds + 1] = frame end,
		}
		local bar = TRB.Classes.ThresholdBar:New(behaviorSpell.barTarget)
		bar:Set(node, 1000000)
		local state = TRB.Classes.ThresholdState:New()
		state:Refresh(settings)
		local data = { thresholdSpells = { behaviorSpell }, spells = TRB.Data.spellsData.spells, talents = TRB.Data.talents, requireKnown = false }
		local seen = {}
		behaviorSpell.attributes.trbDriver = true
		local snowflakes = {
			before = {
				trbDriver = function(line)
					seen.ran = true
					seen.snapshot = line.snapshot
					-- A cost on the bar, so the line draws.
					line.resourceAmount = 1
					return true
				end,
			},
		}
		local function Tick()
			seen = {}
			local ok, err = pcall(Threshold.UpdateSpellThresholds, Threshold, bar, state, data, snowflakes)
			return ok, tostring(err)
		end
		local ok, err = Tick()
		check(key .. ": a tracked line's rules see its cooldown", ok and seen.ran and seen.snapshot == snapshots[behaviorSpell.id], err)
		SetLine("behavior", { cooldownTracking = "off" }, true)
		ok, err = Tick()
		check(key .. ": an untracked line's rules see no cooldown", ok and seen.ran and seen.snapshot == nil, err)

		-- Hide while on cooldown: plain times hide the line until its window, and secret times leave that to its alpha.
		local liveBehavior = settings.thresholds.behavior
		local hideSaved = liveBehavior.hideOnCooldown
		local liveDictEntry = settings.thresholds.thresholdDictionary[key]
		local secretRemaining = 0
		durationObject.EvaluateRemainingDuration = function(_, curve) return curve:Evaluate(secretRemaining) end
		local function Hiding(enabled, mode, timeMax)
			liveBehavior.hideOnCooldown = { enabled = enabled, mode = mode or "time", gcdsMax = 2, timeMax = timeMax or 5 }
			Edited()
		end
		local function StartCooldown(plain)
			readings[id] = plain and Reading(true, false, now, 30) or Reading(true, false)
			Fire(id)
		end
		-- Moves the clock to `secondsLeft` before a plain cooldown's end, then draws a tick.
		local function Drawn(secondsLeft)
			if secondsLeft ~= nil then
				now = cooldown.endsAt - secondsLeft
			end
			local tickOk, tickErr = Tick()
			-- An error isn't a hidden line.
			if not tickOk then
				check(key .. ": the line draws without an error", false, tickErr)
				return nil
			end
			local frame = nodeThresholds[1]
			return frame ~= nil and frame:IsShown()
		end
		SetLine("behavior", nil)
		StartCooldown(true)
		Hiding(false)
		check(key .. ": with hiding off, a line draws on cooldown", cooldown:HasPlainTiming() and Drawn(20))
		local frame = nodeThresholds[1]
		frame.SetAlpha = function(self, alpha) self.trbDriverAlpha = alpha end
		Hiding(true)
		check(key .. ": with hiding on, a line hides with more than its window left", not Drawn(20))
		check(key .. ": it shows again inside its window, leaving its alpha alone", Drawn(4) and frame.trbDriverAlpha == nil)
		Hiding(true, "time", 0)
		check(key .. ": a window of 0 hides it for the whole cooldown", not Drawn(0.5))
		local gcdWindow = 2 * TRB.Functions.Character:GetCurrentGCDTime()
		Hiding(true, "gcd")
		check(key .. ": a GCD window hides it until that many GCDs are left", not Drawn(gcdWindow + 0.5) and Drawn(gcdWindow - 0.5))
		Hiding(true)
		local colorsSaved = liveDictEntry.colors
		liveDictEntry.colors = { colorMode = "static", staticColor = { color = "FFFF0000" } }
		check(key .. ": a Static color line hides too", not Drawn(20))
		liveDictEntry.colors = colorsSaved
		SetLine("behavior", { onCooldown = "show" }, true)
		check(key .. ": Show wins over the shared setting", Drawn(20))
		Hiding(false)
		SetLine("behavior", { onCooldown = "hide", onCooldownWindow = { mode = "time", gcdsMax = 2, timeMax = 10 } }, true)
		check(key .. ": Hide uses the line's own window with the shared setting off", not Drawn(12) and Drawn(8))
		Hiding(true)
		check(key .. ": Hide uses the line's own window with the shared setting on", not Drawn(12) and Drawn(8))
		SetLine("behavior", { cooldownTracking = "off", onCooldown = "hide" }, true)
		-- The indicator keeps the cooldown running, so only the line's missing snapshot shows it.
		SetOnCooldownIndicator(true)
		check(key .. ": an untracked line never hides", cooldown.onCooldown and Drawn(8))
		SetOnCooldownIndicator(false)

		SetLine("behavior", nil)
		StartCooldown(false)
		secretRemaining = 20
		check(key .. ": with secret times, a line draws at alpha 0 until its window", not cooldown:HasPlainTiming() and Drawn() and frame.trbDriverAlpha == 0)
		-- Its icon keeps its place in the overlap layout, so it returns on its own row, above the lines, not under another icon.
		local icons = settings.thresholds.icons
		local iconsSaved = { icons.enabled, icons.overlapMode }
		icons.enabled, icons.overlapMode = true, "stagger"
		Edited()
		Drawn()
		Drawn()
		check(key .. ": hidden by its alpha, its icon keeps its place in the overlap layout", frame.trbDriverAlpha == 0 and frame.icon ~= nil
			and frame.icon:GetFrameLevel() > TRB.Data.constants.frameLevels.thresholdIconLayout - 100, frame.icon and tostring(frame.icon:GetFrameLevel()))
		icons.enabled, icons.overlapMode = iconsSaved[1], iconsSaved[2]
		Edited()
		Drawn()
		secretRemaining = 4
		check(key .. ": its alpha turns 1 inside its window", Drawn() and frame.trbDriverAlpha == 1)
		Hiding(true, "gcd", 10)
		secretRemaining = gcdWindow + 0.5
		local gcdGated = Drawn() and frame.trbDriverAlpha == 0
		secretRemaining = gcdWindow - 0.5
		check(key .. ": with secret times, a GCD window sets its alpha by that many GCDs left", gcdGated and Drawn() and frame.trbDriverAlpha == 1)
		Hiding(true, "time", 0)
		check(key .. ": with secret times, a window of 0 hides it outright", not Drawn())
		Hiding(true)
		secretRemaining = 20
		Drawn()
		readings[id] = Reading(false, nil)
		Fire(id)
		check(key .. ": its alpha comes back once the cooldown ends", Drawn() and frame.trbDriverAlpha == 1 and not frame.trbGateCurve)
		secretRemaining = 20
		StartCooldown(false)
		local gatedBeforeReset = Drawn() and frame.trbDriverAlpha == 0
		Threshold:ResetThresholdLine(frame, settings, true, bar.barSettings)
		check(key .. ": resetting the line brings its alpha back", gatedBeforeReset and frame.trbDriverAlpha == 1 and not frame.trbGateCurve)
		if settings.comboPoints ~= nil and settings.colors.comboPoints ~= nil then
			local gatedBeforeComboPointReset = Drawn() and frame.trbDriverAlpha == 0
			Threshold:ResetThresholdLineComboPoint(frame, settings)
			check(key .. ": resetting a combo point line brings its alpha back", gatedBeforeComboPointReset and frame.trbDriverAlpha == 1 and not frame.trbGateCurve)
		end
		liveBehavior.hideOnCooldown = hideSaved
		behaviorSpell.attributes.trbDriver = nil
		durationObject.EvaluateRemainingDuration = nil

		for _, lineEntry in ipairs(lineEntries) do
			if lineEntry.created then
				lineEntry.dictionary[key] = nil
			else
				lineEntry.entry.enabled, lineEntry.entry.behavior = lineEntry.enabled, lineEntry.behavior
			end
		end
		for behavior, value in pairs(behaviors) do
			behavior.trackCooldowns = value
		end
		readings[id] = nil
		Cooldowns:Sync()
	end

	RestoreEnabled()
	G.GetTime = saved.GetTime
	G.issecretvalue = saved.issecretvalue
	G.C_Spell.GetSpellCooldown = saved.GetSpellCooldown
	G.C_Spell.GetSpellCharges = saved.GetSpellCharges
	G.C_Spell.GetSpellCooldownDuration = saved.GetSpellCooldownDuration
	G.C_Spell.GetSpellChargeDuration = saved.GetSpellChargeDuration
	G.CreateFrame = saved.CreateFrame
	G.C_SpellBook.IsSpellKnown = isSpellKnown
	return failures
end

return hooks
