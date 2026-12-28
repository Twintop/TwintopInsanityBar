-- Checks that the shared bar text refreshers and the stat, health, and pet reads, which skip what no enabled entry
-- shows, write a value the moment an entry starts showing it (settings in harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

-- What the stubbed APIs answer from.
local world = { now = 1000, playerCast = nil, pet = false, health = 100000, speed = 0, power = 0, points = 0 }

local hooks = {}

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	local G = desktop
	-- Files alias these at load, so they are replaced before any file loads.
	G.GetTime = function() return world.now end
	G.GetTimePreciseSec = function() return world.now end
	G.UnitCastingInfo = function(unit)
		local cast = unit == "player" and world.playerCast or nil
		if cast == nil then
			return nil
		end
		return cast.name, cast.name, cast.icon, cast.startTime * 1000, cast.endTime * 1000, false, cast.castId, false, cast.spellId
	end
	G.UnitExists = function(unit) return unit == "player" or (unit == "pet" and world.pet) end
	G.UnitIsDead = function() return false end
	G.UnitHealth = function(unit) return unit == "pet" and 4000 or world.health end
	G.UnitHealthMax = function(unit) return unit == "pet" and 5000 or 200000 end
	-- As Rage and Soul Shards do, a power reads ten times its display value when it's asked for unmodified.
	G.UnitPower = function(_, powerType, unmodified)
		return (powerType == G.Enum.PowerType.ComboPoints and world.points or world.power) * (unmodified and 10 or 1)
	end
	G.UnitGetTotalAbsorbs = function() return 1500 end
	G.UnitGetIncomingHeals = function() return 2500 end
	G.UnitGetTotalHealAbsorbs = function() return 3500 end
	G.GetUnitSpeed = function() return world.speed end
	local innerIsSecret = G.issecretvalue
	G.issecretvalue = function(value) return value == "secret" or (innerIsSecret ~= nil and innerIsSecret(value)) or false end
	-- Brewmaster's and Evoker's ticks read these.
	G.UnitStagger = function() return 0 end
	G.UnitPartialPower = function() return 0 end
end

-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local errors = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		if not ok then
			errors = errors + 1
		end
	end

	TRB.Functions.Bar.UpdateHealthBar = function() end
	TRB.Functions.Bar.IsRenderTransitionActive = function() return false end
	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_SETUP_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end

	local BarText = TRB.Functions.BarText
	local cache = TRB.Data.specCache[TRB.Data.character.compositeKey]
	if not TRB.Data.specSupported or cache == nil or cache.settings.displayText == nil then
		check("the specialization has bar text", false)
		print(string.format("DRIVER bartext-refresh: %d failures", errors))
		return errors
	end
	local settings = cache.settings
	local displayText = settings.displayText

	---A screen entry reading a label and a variable's text.
	---@param label string
	---@param variable string
	local function Entry(label, variable)
		local entry = TRB.Functions.Settings:LoadDefaultOtherBarTextSettings("UIParent", label, variable, "CENTER", 12, true)
		entry.text = label .. "=" .. variable
		return entry
	end
	local list = { Entry("x", "$inCombat") }
	displayText.barText = list

	---Rebuilds the text frames as the options do after the entry list changes.
	local function Rebuild()
		TRB.Data.activeVariables = nil
		BarText:CreateBarTextFrames()
	end
	local function Pass()
		world.now = world.now + 0.05
		TRB.Data.lookupDirty = true
		BarText:UpdateResourceBarText(settings, true)
	end
	---@param index integer
	---@return string
	local function Text(index)
		local frame = TRB.Frames.textFrames[index]
		return frame ~= nil and frame.font ~= nil and frame.font:GetText() or ""
	end
	---@param index integer
	---@param expected string
	local function Reads(index, expected)
		return string.find(Text(index), expected, 1, true) ~= nil
	end
	---@param entry table
	---@return integer index
	local function Add(entry)
		list[#list + 1] = entry
		Rebuild()
		return #list
	end

	Rebuild()
	Pass()
	check("the first entry draws", Reads(1, "x=false"), Text(1))

	-- Stats: one is read on its event, and formatted only while an enabled entry shows it.
	local stat = TRB.Flavor.stats[1]
	local statVariable = stat.variables[1]
	local statEvent = nil
	for event, buckets in pairs(TRB.Data.statEventBuckets) do
		for _, bucket in ipairs(buckets) do
			if bucket == stat.refresh and (statEvent == nil or event < statEvent) then
				statEvent = event
			end
		end
	end
	local statValue = 12.5
	stat.read = function() return statValue end
	local attributes = TRB.Data.snapshotData.attributes
	local formatted = TRB.Data.snapshotData.formatted
	check("the stat has an event", statEvent ~= nil)
	if statEvent ~= nil then
		local statEventSpec = statEvent .. (string.sub(statEvent, 1, 5) == "UNIT_" and ":player" or "")
		local function StatEvent()
			stubs.fireEvents(statEventSpec, ctx.addonName)
		end
		StatEvent()
		Pass()
		check("a stat no entry shows is read", attributes[stat.key] == 12.5 and TRB.Data.lookupLogic[statVariable] == 12.5, attributes[stat.key])
		check("a stat no entry shows is not formatted", formatted[stat.key] == nil, formatted[stat.key])

		local statIndex = Add(Entry("s", statVariable))
		Pass()
		local first = formatted[stat.key]
		check("an entry that starts showing a stat formats it", type(first) == "string" and first ~= "", first)
		check("and draws it on that pass", first ~= nil and Reads(statIndex, "s=" .. tostring(first)), Text(statIndex))

		statValue = 47
		StatEvent()
		Pass()
		local second = formatted[stat.key]
		check("a stat event redraws the shown stat", second ~= first and second ~= nil and Reads(statIndex, "s=" .. tostring(second)), Text(statIndex))

		list[statIndex].enabled = false
		TRB.Data.activeVariables = nil
		statValue = 3
		StatEvent()
		Pass()
		check("a stat whose entry is turned off stops being formatted", formatted[stat.key] == nil and attributes[stat.key] == 3, formatted[stat.key])
		list[statIndex].enabled = true
		TRB.Data.activeVariables = nil
		Pass()
		check("and is formatted again when the entry comes back, with no stat event", formatted[stat.key] ~= nil and Reads(statIndex, "s=" .. tostring(formatted[stat.key])), Text(statIndex))
	end

	-- Other Bars: an idle bar's text reads its zero as soon as an entry shows it, though another bar's entry already
	-- had the refresher settled.
	if settings.bars ~= nil and settings.bars.fatigue ~= nil and settings.bars.breath ~= nil then
		local fatigueIndex = Add(Entry("f", "$fatigueDurationRemaining"))
		Pass()
		Pass()
		check("an idle timer bar's text reads zero", Reads(fatigueIndex, "f=00:00"), Text(fatigueIndex))
		local breathIndex = Add(Entry("b", "$breathDurationRemaining"))
		Pass()
		check("a second idle timer bar's text reads zero once an entry shows it", Reads(breathIndex, "b=00:00"), Text(breathIndex))
		check("and no variable is left unwritten", TRB.Data.lookup["$breathDuration"] == "00:00" and TRB.Data.lookup["$fatigueDuration"] == "00:00",
			tostring(TRB.Data.lookup["$breathDuration"]))
	else
		check("the specialization has Fatigue and Breath bars", false)
	end

	-- Health: each piece is read on its event, and abbreviated only while an enabled entry shows it.
	local function HealthEvent()
		stubs.fireEvents("UNIT_HEALTH:player", ctx.addonName)
		TRB.Functions.Character:FlushHealthValues()
	end
	HealthEvent()
	Pass()
	check("health no entry shows is read", attributes.health == 100000 and attributes.absorb == 1500 and attributes.incomingHeal == 2500
		and attributes.healAbsorb == 3500, attributes.health)
	check("health no entry shows is not formatted", formatted.health == nil and formatted.healthMax == nil and formatted.absorb == nil
		and formatted.incomingHeal == nil and formatted.healAbsorb == nil, formatted.health)
	local healthIndex = Add(Entry("h", "$health"))
	Pass()
	local firstHealth = formatted.health
	check("an entry that starts showing health formats it, with no health event", type(firstHealth) == "string" and firstHealth ~= "", firstHealth)
	check("and draws it on that pass", firstHealth ~= nil and Reads(healthIndex, "h=" .. tostring(firstHealth)), Text(healthIndex))
	check("the pieces still not shown stay unformatted", formatted.healthMax == nil and formatted.absorb == nil and formatted.incomingHeal == nil
		and formatted.healAbsorb == nil, formatted.healthMax)
	world.health = 54321
	HealthEvent()
	Pass()
	check("a health event redraws the shown piece alone", formatted.health ~= firstHealth and Reads(healthIndex, "h=" .. tostring(formatted.health))
		and formatted.healthMax == nil and formatted.absorb == nil, Text(healthIndex))
	local absorbIndex = Add(Entry("a", "$absorb"))
	Pass()
	check("an entry that starts showing the absorb draws it", formatted.absorb ~= nil and Reads(absorbIndex, "a=" .. tostring(formatted.absorb)), Text(absorbIndex))

	-- Pet: the same, for the values the pet refresher abbreviates. Any specialization stands in for one with a pet.
	TRB.Classes.BarTypeRegistry.SpecHasPet = function() return true end
	world.pet = true
	-- A specialization without a pet never registered the pet events, so the read is called as they would call it.
	TRB.Functions.Character:UpdatePetValues()
	BarText:ClearBarTextCacheHash()
	local petNameIndex = Add(Entry("n", "$petHealthPercent"))
	Pass()
	check("pet text draws with a pet out", Reads(petNameIndex, "n=80"), Text(petNameIndex))
	check("a pet value no entry shows stays empty", TRB.Data.lookup["$petHealth"] == "" and TRB.Data.lookup["$petHealthMax"] == "",
		TRB.Data.lookup["$petHealth"])
	local petHealthIndex = Add(Entry("p", "$petHealth"))
	Pass()
	local petHealth = TRB.Data.lookup["$petHealth"]
	check("an entry that starts showing the pet's health draws it, with no pet event", type(petHealth) == "string" and petHealth ~= ""
		and Reads(petHealthIndex, "p=" .. tostring(petHealth)), Text(petHealthIndex))
	check("the pet value still not shown stays empty", TRB.Data.lookup["$petHealthMax"] == "", TRB.Data.lookup["$petHealthMax"])

	-- Cast bar: the values a cast holds are written when they change, not on every pass.
	local castIndex = Add(Entry("t", "$castTime"))
	local idIndex = Add(Entry("i", "$castSpellId"))
	Pass()
	check("cast text is empty with nothing casting", Reads(castIndex, "t=") and not Reads(castIndex, "t=1"), Text(castIndex))
	local function Cast(castId, spellId, seconds)
		world.playerCast = { name = "Test Spell", icon = 136000, startTime = world.now, endTime = world.now + seconds, castId = castId, spellId = spellId }
		stubs.fireEvents("UNIT_SPELLCAST_START:player;" .. castId .. ";" .. spellId, ctx.addonName)
	end
	local function EndCast(castId, spellId)
		world.playerCast = nil
		stubs.fireEvents("UNIT_SPELLCAST_STOP:player;" .. castId .. ";" .. spellId, ctx.addonName)
		stubs.fireEvents("UNIT_SPELLCAST_SUCCEEDED:player;" .. castId .. ";" .. spellId, ctx.addonName)
	end
	Cast("cast1", 589, 1.5)
	Pass()
	local firstId = Text(idIndex)
	check("a cast draws its length", Reads(castIndex, "t=1.5"), Text(castIndex))
	Pass()
	Pass()
	check("and holds it through the cast", Reads(castIndex, "t=1.5") and Text(idIndex) == firstId, Text(castIndex))
	EndCast("cast1", 589)
	Cast("cast2", 589, 2)
	Pass()
	check("the same spell chained onto it draws its own length", Reads(castIndex, "t=2.0") and Text(idIndex) == firstId, Text(castIndex))
	EndCast("cast2", 589)
	Cast("cast2", 116, 2)
	Pass()
	check("another spell of the same length draws its own spell", Reads(castIndex, "t=2.0") and Text(idIndex) ~= firstId, Text(idIndex))
	local castbarSettings = settings.bars.castbar
	castbarSettings.durationPrecision, castbarSettings.latencyPrecision = 2, 2
	Pass()
	check("a changed precision formats the running cast's length and latency again", Reads(castIndex, "t=2.00") and TRB.Data.lookup["$castLatency"] == "0.03",
		Text(castIndex) .. " | " .. tostring(TRB.Data.lookup["$castLatency"]))
	castbarSettings.latencyPrecision = 1
	Pass()
	check("and the latency alone", TRB.Data.lookup["$castLatency"] == "0.0" and Reads(castIndex, "t=2.00"), TRB.Data.lookup["$castLatency"])
	castbarSettings.durationPrecision = 1
	Pass()
	check("and the length alone", Reads(castIndex, "t=2.0") and not Reads(castIndex, "t=2.00"), Text(castIndex))

	-- A specialization change replaces the logic table mid-cast.
	local secondId = Text(idIndex)
	TRB.Data.lookupLogic = {}
	BarText:InvalidateLookupMemoization()
	Pass()
	check("a replaced logic table gets the cast's values again", TRB.Data.lookupLogic["$castTime"] == 2 and Reads(castIndex, "t=2.0")
		and Text(idIndex) == secondId, tostring(TRB.Data.lookupLogic["$castTime"]) .. " | " .. Text(castIndex))
	-- And a replaced display table.
	TRB.Data.lookup = {}
	BarText:InvalidateLookupMemoization()
	Pass()
	check("a replaced display table gets the cast's values again", TRB.Data.lookup["$castTime"] == "2.0" and Reads(castIndex, "t=2.0")
		and Text(idIndex) == secondId, tostring(TRB.Data.lookup["$castTime"]) .. " | " .. Text(castIndex))

	EndCast("cast2", 116)
	Pass()
	Pass()
	check("cast text empties when the cast ends", Reads(castIndex, "t=") and not Reads(castIndex, "t=2"), Text(castIndex))

	-- Speed and time in combat: formatted again only when they change, and then on that pass.
	local runSpeed = TRB.Data.constants.runSpeed
	local speedIndex = Add(Entry("v", "$movementSpeed"))
	Pass()
	check("standing still reads 0% speed", Text(speedIndex):find("v=0$") ~= nil or Reads(speedIndex, "v=0|"), Text(speedIndex))
	stubs.fireEvents("PLAYER_STARTED_MOVING", ctx.addonName)
	world.speed = runSpeed
	Pass()
	check("moving draws the speed on that pass", Reads(speedIndex, "v=100"), Text(speedIndex))
	Pass()
	check("and holds it at a steady speed", Reads(speedIndex, "v=100"), Text(speedIndex))
	world.speed = "secret"
	Pass()
	check("a speed the client hides draws empty text", TRB.Data.lookup["$movementSpeed"] == "" and not Reads(speedIndex, "v=1"), Text(speedIndex))
	world.speed = runSpeed
	Pass()
	check("and the same speed as before draws again once it is readable", Reads(speedIndex, "v=100"), Text(speedIndex))

	local character = TRB.Data.character
	local timeIndex = Add(Entry("c", "$inCombatTime"))
	Pass()
	check("out of combat the time reads zero", Reads(timeIndex, "c=00:00"), Text(timeIndex))
	character.inCombat, character.combatStartTime = true, world.now - 64.5
	Pass()
	check("in combat it reads the minutes and seconds", Reads(timeIndex, "c=01:04"), Text(timeIndex))
	world.now = world.now + 0.45
	Pass()
	check("and the next second on its pass", Reads(timeIndex, "c=01:05"), Text(timeIndex))
	character.inCombat, character.combatStartTime = false, nil
	Pass()
	check("leaving combat reads zero again", Reads(timeIndex, "c=00:00"), Text(timeIndex))
	-- A new fight's first pass is in the same second the last one ended on.
	character.inCombat, character.combatStartTime = true, world.now
	Pass()
	check("a new fight starts from zero", Reads(timeIndex, "c=00:00"), Text(timeIndex))

	-- With every timer idle, the next pass must still fill the tables a specialization change replaced.
	character.inCombat, character.combatStartTime = true, world.now - 64.5
	Add(Entry("w", "$fatigueDuration"))
	for _ = 1, 3 do
		Pass()
	end
	local function Copy(from)
		local copy = {}
		for key, value in pairs(from) do
			copy[key] = value
		end
		return copy
	end
	local lookupBefore, logicBefore = Copy(TRB.Data.lookup), Copy(TRB.Data.lookupLogic)
	TRB.Data.lookup, TRB.Data.lookupLogic = {}, {}
	TRB.Data.prevLookupState = {}
	TRB.Data.lookupDirty = true
	BarText:UpdateResourceBarText(settings, true)
	local function Missing(before, after)
		local missing = {}
		for key, value in pairs(before) do
			-- The class writes its spells' icons as it switches, not on the pass.
			if after[key] ~= value and string.sub(key, 1, 1) == "$" then
				missing[#missing + 1] = key .. "=" .. tostring(after[key]) .. " not " .. tostring(value)
			end
		end
		table.sort(missing)
		return table.concat(missing, ", ")
	end
	check("the timers settle before the tables are replaced", lookupBefore["$fatigueDuration"] == "00:00" and lookupBefore["$movementSpeed"] == "100"
		and lookupBefore["$inCombatTime"] == "01:04", tostring(lookupBefore["$inCombatTime"]))
	check("a swing bar's labels are written with the timer bars' text", not TRB.Flavor.swingTimers
		or lookupBefore["$mainHandLocale"] == TRB.Localization["SwingTimerLabelMainHand"], tostring(lookupBefore["$mainHandLocale"]))
	check("replaced tables get every variable's text on the next pass", Missing(lookupBefore, TRB.Data.lookup) == "", Missing(lookupBefore, TRB.Data.lookup))
	check("and every variable's logic value", Missing(logicBefore, TRB.Data.lookupLogic) == "", Missing(logicBefore, TRB.Data.lookupLogic))
	world.speed = "secret"
	TRB.Data.lookup, TRB.Data.lookupLogic = {}, {}
	Pass()
	check("and empty text for a speed the client hides from the first", TRB.Data.lookup["$movementSpeed"] == "", tostring(TRB.Data.lookup["$movementSpeed"]))
	-- Before the active variables are known, each refresher writes everything.
	TRB.Data.lookup, TRB.Data.lookupLogic = {}, {}
	local CustomBars = TRB.Functions.CustomBars
	local writeCustomBars = CustomBars.WriteLookup
	CustomBars.WriteLookup = function(_, lookup) lookup["$driverTime"] = "1.0" end
	BarText:SetBoundBarVariables({ { key = "driver", resolvers = {} } })
	TRB.Data.activeVariables = nil
	BarText:RefreshLookupDataBase(settings)
	CustomBars.WriteLookup = writeCustomBars
	BarText:SetBoundBarVariables({})
	local unwritten = {}
	for _, variable in ipairs({ "$castTime", "$petCastTime", "$targetCastTime", "$focusCastTime", "$fatigueDuration", "$petState", "$totem1Name", "$driverTime" }) do
		if TRB.Data.lookup[variable] == nil then
			unwritten[#unwritten + 1] = variable
		end
	end
	check("a refresh before the active variables are known writes every group", #unwritten == 0, table.concat(unwritten, ", "))
	character.inCombat, character.combatStartTime = false, nil
	world.speed = 0
	stubs.fireEvents("PLAYER_STOPPED_MOVING", ctx.addonName)
	Pass()

	-- Skyriding's bars: whether one is on screen is kept until a bar shows or hides, or the bars are replaced.
	local Skyriding = TRB.Functions.Skyriding
	local skyridingKeys = TRB.Classes.BarTypeRegistry.skyridingBarKeys
	local barGroups = TRB.Frames.barGroups
	for _, barKey in ipairs(skyridingKeys) do
		if barGroups[barKey] ~= nil then
			barGroups[barKey]:Hide()
		end
	end
	check("with its bars hidden, Skyriding isn't on screen", Skyriding:IsRendering() == false)
	for _, barKey in ipairs(skyridingKeys) do
		local group = barGroups[barKey]
		check("Skyriding has its " .. barKey .. " bar", group ~= nil)
		if group ~= nil then
			group:Show()
			check(barKey .. " showing puts it on screen", Skyriding:IsRendering() == true)
			TRB.Frames.barGroups = {}
			check("bars replaced by none take it off", Skyriding:IsRendering() == false)
			TRB.Frames.barGroups = barGroups
			check("and the bars coming back put it on again", Skyriding:IsRendering() == true)
			group:Hide()
			check(barKey .. " hiding takes it off", Skyriding:IsRendering() == false)
		end
	end

	-- The resource: a power event drops its strings, and each is built once, by the first reader that wants it.
	local Character = TRB.Functions.Character
	local CurveMemo = TRB.Functions.CurveMemo
	local builds = 0
	local abbreviate, breakUp = desktop.AbbreviateNumbers, desktop.BreakUpLargeNumbers
	desktop.AbbreviateNumbers = function(...)
		builds = builds + 1
		return abbreviate(...)
	end
	desktop.BreakUpLargeNumbers = function(value) return "whole " .. tostring(value) end
	local percentAsked = nil
	local readPercent = desktop.UnitPowerPercent
	desktop.UnitPowerPercent = function(unit, powerType, unmodified, curve)
		if curve == desktop.CurveConstants.ScaleTo100 then
			percentAsked = unit .. " " .. tostring(powerType == TRB.Data.resource) .. " " .. tostring(unmodified)
		end
		return readPercent(unit, powerType, unmodified, curve)
	end
	---@param power number
	---@param event string?
	local function PowerEvent(power, event)
		world.power = power
		stubs.fireEvents((event or "UNIT_POWER_FREQUENT") .. ":player;" .. tostring(TRB.Data.resourceToken), ctx.addonName)
	end
	---@return string
	local function Strings()
		return tostring(formatted.resource) .. " " .. tostring(formatted.resourceAbbrev) .. " " .. tostring(formatted.resourcePercent)
	end
	local unread = TRB.Classes.SnapshotData:New().formatted
	check("before the first read of the resource its text is empty", unread.resource == nil and unread.resourceAbbrev == nil and unread.resourcePercent == nil
		and unread.resource2 == nil)
	---@return boolean
	local function IsUnbuilt()
		return builds == 0 and rawget(formatted, "resource") == nil and rawget(formatted, "resourceAbbrev") == nil and rawget(formatted, "resourcePercent") == nil
	end
	PowerEvent(40)
	check("a power event reads the resource", attributes.resource == 400 and attributes.resourceModified == 40, attributes.resource)
	check("and builds none of its strings", IsUnbuilt(), builds)
	Pass()
	check("nor does a pass while no entry shows it", IsUnbuilt(), builds)
	local resourceIndex = Add(Entry("r", "$resource"))
	Pass()
	check("an entry showing the resource draws it", Reads(resourceIndex, "40|r"), Text(resourceIndex))
	PowerEvent(41)
	builds = 0
	Pass()
	check("and follows a power event", Reads(resourceIndex, "41|r") and builds <= 1, Text(resourceIndex) .. " " .. builds)
	builds = 0
	Pass()
	check("a pass with no power event builds nothing", builds == 0, builds)
	PowerEvent(42, "UNIT_POWER_UPDATE")
	-- Druid writes the attributes again after its own events, and the text keeps to the shared read.
	attributes.resource, attributes.resourceModified = 990, 99
	-- The percent has no value of its own to keep, so its first read asks for it.
	world.power = 50
	check("the strings are the power event's own, with the percent of the moment", Strings() == "42 42 50.0", Strings())
	check("of the player's unmodified resource", percentAsked == "player true true", percentAsked)
	world.power, builds = 42, 0
	check("and are kept", Strings() == "42 42 50.0" and builds == 0, builds)
	settings.precision = settings.precision or {}
	local manaPrecision = settings.precision.mana
	settings.precision.mana = 3
	Character:RecomputeFormattedValues()
	check("a changed precision builds the percent again", Strings() == "42 42 42.000", Strings())
	settings.precision.mana = 0
	Character:RecomputeFormattedValues()
	check("with no decimals too", Strings() == "42 42 42", Strings())
	settings.precision.mana = nil
	Character:RecomputeFormattedValues()
	check("and with one when none is set", Strings() == "42 42 42.0", Strings())
	settings.precision.mana = manaPrecision
	local core = TRB.Data.settings.core
	local abbreviation = core.numberAbbreviation
	core.numberAbbreviation = false
	Character:RecomputeFormattedValues()
	check("turning abbreviation off builds the whole number", formatted.resourceAbbrev == "whole 42", formatted.resourceAbbrev)
	core.numberAbbreviation = abbreviation
	Character:RecomputeFormattedValues()
	check("and turning it on the short one", formatted.resourceAbbrev == "42", formatted.resourceAbbrev)
	desktop.BreakUpLargeNumbers = breakUp
	---The percent a tick reads after a power event. Events turn the tick's stored results off, and it turns them on again.
	---@param power number
	---@return string?
	local function TickPercent(power)
		PowerEvent(power)
		CurveMemo:SetActive(true)
		return formatted.resourcePercent
	end
	check("a tick's percent follows the event before it", TickPercent(60) == "60.0", formatted.resourcePercent)
	world.power = 65
	Character:RecomputeFormattedValues()
	check("and is kept until the next one", formatted.resourcePercent == "60.0", formatted.resourcePercent)
	check("which it follows too", TickPercent(75) == "75.0", formatted.resourcePercent)
	CurveMemo:SetActive(false)
	desktop.UnitPowerPercent = readPercent

	local resource2, resource2Token = TRB.Data.resource2, TRB.Data.resource2Token
	TRB.Data.resource2, TRB.Data.resource2Token = desktop.Enum.PowerType.ComboPoints, "COMBO_POINTS"
	-- Points read from the target have no unmodified value.
	local pointScale = TRB.Flavor.comboPointsOnTarget and 1 or 10
	world.points = 3
	PowerEvent(75)
	world.points = 4
	check("a second resource reads with the first, and its text is that read's", attributes.resource2 == 3 and attributes.resource2Modified == 3 * pointScale
		and formatted.resource2 == tostring(3 * pointScale), formatted.resource2)
	check("and holds between events", formatted.resource2 == tostring(3 * pointScale), formatted.resource2)
	stubs.fireEvents("UNIT_POWER_UPDATE:player;COMBO_POINTS", ctx.addonName)
	check("and follows its own", formatted.resource2 == tostring(4 * pointScale), formatted.resource2)
	local getComboPoints = desktop.GetComboPoints
	desktop.GetComboPoints = function() return world.targetPoints end
	world.targetPoints = 0
	stubs.fireEvents("PLAYER_TARGET_CHANGED", ctx.addonName)
	if TRB.Flavor.comboPointsOnTarget then
		check("combo points left on the last target read 0 on a new one", attributes.resource2 == 0 and attributes.resource2Modified == 0 and formatted.resource2 == "0",
			formatted.resource2)
		world.targetPoints = 4
		stubs.fireEvents("COMBO_TARGET_CHANGED", ctx.addonName)
		check("and follow points moved to it at the same count", attributes.resource2 == 4 and formatted.resource2 == "4", formatted.resource2)
	else
		check("combo points that stay with the player ignore a target change", attributes.resource2 == 4 and formatted.resource2 == "40", formatted.resource2)
	end
	desktop.GetComboPoints = getComboPoints
	for _, kind in ipairs({ "SPELL", "CUSTOM" }) do
		TRB.Data.resource2, attributes.resource2, attributes.resource2Modified, world.points = kind, 7, 8, 5
		PowerEvent(75)
		check("a " .. kind .. " second resource is left to its own module", attributes.resource2 == 7 and attributes.resource2Modified == 8 and formatted.resource2 == tostring(4 * pointScale),
			formatted.resource2)
	end
	TRB.Data.resource2, TRB.Data.resource2Token = resource2, resource2Token
	list[resourceIndex].enabled = false
	TRB.Data.activeVariables = nil

	-- What the resource bar's casting amount reads as for other addons.
	local casting = TRB.Data.snapshotData.casting
	casting.resourceFinal = 25
	Pass()
	local shared = desktop.Global_TwintopResourceBar.resource
	check("the shared casting amount follows the cast", shared.casting == 25 and shared.resource == attributes.resource, shared.casting)
	casting.resourceFinal = nil
	Pass()
	check("and is zero without one", shared.casting == 0, shared.casting)

	-- The pet's, the target's, and the focus's casts, each drawn while it runs and emptied when it ends.
	local data = TRB.Data
	local casts = {
		{ model = "petCastbar", variable = "$petCastSpellName", spell = "Firebolt" },
		{ model = "targetCastbar", variable = "$targetCastingSpellName", spell = "Shadow Bolt" },
		{ model = "focusCastbar", variable = "$focusCastingSpellName", spell = "Greater Heal" },
	}
	for _, cast in ipairs(casts) do
		cast.index = Add(Entry("k", cast.variable))
		data[cast.model] = {
			IsActive = function() return cast.isRunning == true end,
			GetProgress = function() return 0.5, 1, 2 end,
			GetRemainingSeconds = function() return 1 end,
			GetTotalSeconds = function() return 2 end,
			spell = { id = 5, name = cast.spell },
			spellName = cast.spell,
		}
	end
	Pass()
	Pass()
	for _, cast in ipairs(casts) do
		cast.isRunning = true
		Pass()
		check(cast.variable .. " draws while its unit casts", Reads(cast.index, "k=" .. cast.spell), Text(cast.index))
		cast.isRunning = false
		Pass()
		check(cast.variable .. " empties when the cast ends", not Reads(cast.index, cast.spell) and data.lookup[cast.variable] == "", Text(cast.index))
	end

	-- With nothing marked and no fight, a pass refreshes only while something moves on its own, and once more as it ends.
	local functions = TRB.Functions
	local moving = {}
	---@param holder table
	---@param method string
	---@param label string
	---@param unit string? # The argument that picks this source
	---@param off any
	---@param on any
	local function Stand(holder, method, label, unit, off, on)
		local inner = holder[method]
		holder[method] = function(self, asked)
			if unit ~= nil and asked ~= unit then
				return inner(self, asked)
			end
			if moving[label] then
				return on
			end
			return off
		end
	end
	Stand(functions.Class, "HasActiveTimers", "a class timer", nil, false, true)
	Stand(data.castbar, "IsActive", "the player's cast", nil, false, true)
	Stand(functions.Castbar, "IsFadingOut", "the player's fading cast", nil, false, true)
	Stand(data.targetCastbar, "IsActive", "the target's cast", nil, false, true)
	Stand(functions.TargetCastbar, "IsFadingOut", "the target's fading cast", "targetCastbar", false, true)
	Stand(data.focusCastbar, "IsActive", "the focus's cast", nil, false, true)
	Stand(functions.TargetCastbar, "IsFadingOut", "the focus's fading cast", "focusCastbar", false, true)
	Stand(data.petCastbar, "IsActive", "the pet's cast", nil, false, true)
	Stand(functions.PetCastbar, "IsFadingOut", "the pet's fading cast", nil, false, true)
	Stand(functions.OtherBars, "HasActiveTimer", "a timer bar", nil, false, true)
	Stand(functions.OtherBars, "IsAnyFadingOut", "a fading timer bar", nil, false, true)
	Stand(functions.Skyriding, "IsRendering", "a Skyriding bar", nil, false, true)
	Stand(functions.Character, "IsSpeedSettled", "a moving player", nil, true, false)
	Stand(functions.Totems, "GetActiveCount", "a totem", nil, 0, 1)
	Stand(functions.CustomBars, "HasActiveTimer", "a custom bar's timer", nil, false, true)
	local refreshes = 0
	local refreshBase = BarText.RefreshLookupDataBase
	BarText.RefreshLookupDataBase = function(...)
		refreshes = refreshes + 1
		return refreshBase(...)
	end
	---Runs a pass with nothing marked, and returns whether it refreshed.
	---@return boolean
	local function RefreshesIdle()
		world.now = world.now + 0.05
		data.lookupDirty = false
		local before = refreshes
		BarText:UpdateResourceBarText(settings, true)
		return refreshes > before
	end
	Rebuild()
	Pass()
	RefreshesIdle()
	check("with nothing moving, a pass refreshes nothing", not RefreshesIdle())
	for _, label in ipairs({ "a class timer", "the player's cast", "the player's fading cast", "the target's cast", "the target's fading cast", "the focus's cast",
		"the focus's fading cast", "the pet's cast", "the pet's fading cast", "a timer bar", "a fading timer bar", "a Skyriding bar", "a moving player", "a totem",
		"a custom bar's timer" }) do
		moving[label] = true
		local first, second = RefreshesIdle(), RefreshesIdle()
		moving[label] = nil
		local last, after = RefreshesIdle(), RefreshesIdle()
		check(label .. " refreshes the text while it lasts and once as it ends", first and second and last and not after,
			tostring(first) .. " " .. tostring(second) .. " " .. tostring(last) .. " " .. tostring(after))
	end
	BarText.RefreshLookupDataBase = refreshBase

	print(string.format("DRIVER bartext-refresh: %d failures", errors))
	return errors
end

return hooks
