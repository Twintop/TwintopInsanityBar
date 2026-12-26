-- Checks which passes run a spell threshold line's rules again, that a pass that leaves a line alone leaves what a full
-- one would, and that a rule a specialization calls steady reads nothing else (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")
local watch = desktop.require("drivers.watch")

local hooks = {}

-- What the client reports. A spell with no entry is usable, costs 30, and is in range and known.
local world = { now = 5000, power = 60, points = 2, stance = 0, gcd = 1.5, gcdId = nil, usable = {}, short = {}, costs = {}, range = {}, unknown = {}, cooldowns = {}, charges = {}, ends = {}, usableReads = 0, curveReads = 0, durationReads = 0 }

-- Secrets still compare as the numbers they are, so only code that asks about one treats it as one.
local secrets = {}
---@param value number
---@return number
local function Secret(value)
	secrets[value + 0.000123] = true
	return value + 0.000123
end

---@param endsAt number
---@return table # Stands for a duration object, whose time left runs with the clock
local function NewDuration(endsAt)
	local function GetRemaining()
		return math.max(0, endsAt - world.now)
	end
	return setmetatable({
		EvaluateRemainingDuration = function(_, curve)
			world.durationReads = world.durationReads + 1
			return curve:Evaluate(GetRemaining())
		end,
	}, { __index = function() return GetRemaining end })
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	watch.Install()
	local spellApi, powerType = desktop.C_Spell, desktop.Enum.PowerType
	-- Files alias these at load, so they are replaced before any file loads.
	desktop.issecretvalue = function(value) return secrets[value] == true end
	desktop.UnitStagger = function() return 0 end
	desktop.GetTime = function() return world.now end
	desktop.UnitPower = function(_, kind)
		return kind == powerType.ComboPoints and world.points or world.power
	end
	desktop.UnitPowerPercent = function(_, _, _, curve)
		world.curveReads = world.curveReads + 1
		if curve ~= nil then
			return curve:Evaluate(world.power / 100)
		end
		return world.power / 100
	end
	-- The unmodified maximum counts these in smaller units, as their costs don't.
	local unitPowerMax, rawPerShown = desktop.UnitPowerMax, { [powerType.LunarPower] = 10, [powerType.Insanity] = 100, [powerType.Rage] = 10, [powerType.RunicPower] = 10, [powerType.SoulShards] = 10 }
	desktop.UnitPowerMax = function(unit, kind, unmodified)
		return unitPowerMax(unit, kind) * (unmodified and rawPerShown[kind] or 1)
	end
	spellApi.IsSpellUsable = function(id)
		world.usableReads = world.usableReads + 1
		return world.usable[id] ~= false, world.short[id] == true
	end
	spellApi.GetSpellPowerCost = function(id)
		local cost, costs = world.costs[id], {}
		if cost ~= "none" then
			for _, kind in pairs(powerType) do
				costs[#costs + 1] = { type = kind, cost = cost or 30, minCost = cost or 30, costPerSec = cost or 30 }
			end
		end
		return costs
	end
	-- No answer stands for no valid target.
	spellApi.IsSpellInRange = function(id)
		if world.range[id] == "none" then
			return nil
		end
		return world.range[id] ~= false
	end
	spellApi.GetSpellCooldown = function(id)
		return world.cooldowns[id] or { startTime = 0, duration = 0, isEnabled = true, modRate = 1, isActive = false, isOnGCD = false }
	end
	spellApi.GetSpellCharges = function(id) return world.charges[id] end
	spellApi.GetSpellCooldownDuration = function(id)
		if world.ends[id] == "none" then
			return nil
		elseif id == world.gcdId then
			return NewDuration(world.now + world.gcd)
		end
		return NewDuration(world.ends[id] or world.now + 3)
	end
	spellApi.GetSpellChargeDuration = spellApi.GetSpellCooldownDuration
	desktop.C_SpellBook.IsSpellKnown = function(id) return not world.unknown[id] end
	desktop.GetShapeshiftForm = function() return world.stance end
end

-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
	world.gcdId = ctx.TRB.Flavor.gcdSpellId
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
	local function try(label, fn)
		local ok, err = xpcall(fn, desktop.debug.traceback)
		if not ok then
			check(label .. " runs without an error", false, err)
		end
		return ok
	end
	local function Drain(prefix)
		for i = 1, 20 do
			local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. prefix .. "_" .. i, ctx.addonName)
			if timerFailures == 0 then
				break
			end
		end
	end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	Drain("SETUP")

	local Threshold, Character, Color = TRB.Functions.Threshold, TRB.Functions.Character, TRB.Functions.Color
	local SpellBase, SpellThreshold, ThresholdLine = TRB.Classes.SpellBase, TRB.Classes.SpellThreshold, TRB.Classes.ThresholdLine
	local constants = TRB.Data.constants
	local optionsFrame = desktop.CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame
	desktop.ColorPickerFrame:Hide()
	---Has the next pass read the settings again, as an edit in the options window does.
	local function Edited()
		optionsFrame:Show()
		TRB.Functions.Settings:GetEditEpoch()
		optionsFrame:Hide()
	end
	---Drops what a node's lines kept, so the next pass runs every rule and draws every line.
	---@param node table
	local function Release(node)
		for _, line in ipairs(node.spellLines or {}) do
			line.heldRules, line.drawnScale = nil, nil
			if line.costCurve ~= nil then
				line.costCurve.multiplier = nil
			end
		end
	end

	-- A line of the driver's own, whose rule counts its runs, beside one more spell on the same bar.
	local ID, KEY, OTHER_ID, OTHER_KEY = 990031, "driverSteady", 990032, "driverOther"
	local power = desktop.Enum.PowerType.Energy
	TRB.Data.resource = TRB.Data.resource or power
	local spell = SpellThreshold:New({
		id = ID,
		settingKey = KEY,
		primaryResourceType = power,
		hasCooldown = true,
		isSnowflake = true,
	})
	local other = SpellThreshold:New({
		id = OTHER_ID,
		settingKey = OTHER_KEY,
		primaryResourceType = power,
		isSnowflake = true,
	})
	local settings = Character:GetActiveSpecCache().settings
	local thresholds = settings.thresholds
	thresholds.behavior.trackCooldowns = true
	thresholds.behavior.hideOnCooldown = { enabled = false, mode = "time", timeMax = 1, gcdsMax = 1 }
	thresholds.behavior.hideNoTarget = { enabled = false, outOfCombat = false }
	thresholds.icons.overlapMode = constants.thresholdIconOverlapModes.OFF
	thresholds.thresholdDictionary[KEY], thresholds.thresholdDictionary[OTHER_KEY] = { enabled = true }, { enabled = true }
	settings.bar = settings.bar or {}
	settings.bar.border = settings.bar.border or 1
	settings.colors.threshold.outOfRange = { show = true, enabled = true, color = "FF440000" }
	TRB.Data.character.inCombat = true

	local nodeFrame, frames = desktop.CreateFrame("Frame"), {}
	local node = {
		width = 200,
		height = 20,
		GetFrame = function() return nodeFrame end,
		GetThresholds = function() return frames end,
		RegisterThreshold = function(_, frame) frames[#frames + 1] = frame end,
	}
	local bar = TRB.Classes.ThresholdBar:New()
	bar:Set(node, 100)
	local snapshot = TRB.Classes.Snapshot:New(spell)
	local cooldown = snapshot.cooldown
	local state = TRB.Classes.ThresholdState:New()
	local snapshotData = { snapshots = { [ID] = snapshot }, attributes = { resource2 = 3 } }
	local data = { thresholdSpells = { spell, other }, spells = {}, talents = { IsTalentActive = function() return true end }, requireKnown = false }

	local rule, runs = ThresholdLine.ColorByCooldown, 0
	local function Rule(line)
		runs = runs + 1
		return rule(line)
	end
	local steady = { steadySpells = { [KEY] = Rule, [OTHER_KEY] = ThresholdLine.ColorByUsable } }
	local snowflakes = steady
	---Runs one pass and answers how many times the line's rule ran.
	---@return integer
	local function Pass()
		runs = 0
		state:Refresh(settings)
		state.snapshotData = snapshotData
		try("A pass", function() Threshold:UpdateSpellThresholds(bar, state, data, snowflakes) end)
		return runs
	end
	---Checks that a change runs the rule on the next pass, that it stops after that, and that a full pass then changes nothing.
	---@param label string
	---@param change fun()
	---@param passes integer? # How many passes run it. A draw can write over a cost curve's colors, so its next pass applies them again
	local function Runs(label, change, passes)
		Pass()
		Pass()
		local settled = Pass()
		change()
		local first, second, third = Pass(), Pass(), Pass()
		local before = watch.Copy()
		Release(node)
		Pass()
		local found = watch.FindChange(before)
		check(label .. " runs the line's rules" .. (passes == 2 and " twice" or " once"),
			settled == 0 and first == 1 and second == (passes or 1) - 1 and third == 0 and found == nil,
			settled .. " " .. first .. " " .. second .. " " .. third .. " " .. tostring(found))
	end
	---Checks that something the line doesn't show leaves it alone.
	---@param label string
	---@param change fun()
	local function Keeps(label, change)
		Pass()
		Pass()
		change()
		watch.writes = 0
		local first, second = Pass(), Pass()
		check(label .. " leaves the line alone", first == 0 and second == 0 and watch.writes == 0, first .. " " .. second .. " " .. tostring(watch.last))
	end
	---Checks that nothing holds the line after a change.
	---@param label string
	---@param change fun()
	local function EveryPass(label, change)
		change()
		Pass()
		check(label .. " has every pass run the line's rules", Pass() == 1 and Pass() == 1 and Pass() == 1)
	end
	local colors = settings.colors.threshold
	local function LineColor()
		return TRB.Data.cache.values.threshold[KEY].color
	end
	local function LineLevel()
		return TRB.Data.cache.values.threshold[KEY].stateLevel
	end

	check("The first pass runs the line's rules", Pass() == 1)
	check("A pass with nothing changed leaves it alone", Pass() == 0)
	check("and it is shown", frames[1]:IsShown() == true and LineColor() == colors.over.color, LineColor())

	-- Usability is read again on its event, and a second after it was last read.
	Runs("An event that turns the spell unusable", function()
		world.usable[ID] = false
		SpellBase.InvalidateSpellUsable()
	end)
	check("and colors it Under", LineColor() == colors.under.color, LineColor())
	Keeps("The same event with nothing changed", SpellBase.InvalidateSpellUsable)
	Runs("Turning usable again", function()
		world.usable[ID] = nil
		SpellBase.InvalidateSpellUsable()
	end)
	Runs("Being short on power", function()
		world.short[ID] = true
		SpellBase.InvalidateSpellUsable()
	end)
	Runs("Having enough again", function()
		world.short[ID] = nil
		SpellBase.InvalidateSpellUsable()
	end)
	world.now = world.now + 2
	Keeps("A change no event announced", function() world.usable[ID] = false end)
	Keeps("Half a second", function() world.now = world.now + 0.5 end)
	Runs("A second", function() world.now = world.now + 0.6 end)
	check("which finds it", LineColor() == colors.under.color, LineColor())
	-- A spell whose line joins half a second into the others' second.
	world.usable[ID] = nil
	local LATE_ID, LATE_KEY = 990034, "driverLate"
	thresholds.thresholdDictionary[LATE_KEY] = { enabled = true }
	local late = SpellThreshold:New({
		id = LATE_ID,
		settingKey = LATE_KEY,
		primaryResourceType = power,
	})
	local bothSpells = data.thresholdSpells
	data.thresholdSpells = { spell }
	world.now = world.now + 5
	Pass()
	world.now = world.now + 0.5
	data.thresholdSpells = { spell, late }
	Pass()
	world.usableReads = 0
	world.now = world.now + 0.6
	Pass()
	check("Each spell's answer stands a second of its own", world.usableReads == 1, world.usableReads)
	world.now = world.now + 0.3
	Pass()
	check("so the younger one isn't read early", world.usableReads == 1, world.usableReads)
	world.now = world.now + 0.2
	Pass()
	check("but on time", world.usableReads == 2, world.usableReads)
	data.thresholdSpells, thresholds.thresholdDictionary[LATE_KEY] = bothSpells, nil
	rule = ThresholdLine.Hide
	Runs("A rule that hides the line", Edited)
	check("and never asks whether it's usable", node.spellLines[1].usable == nil and frames[1]:IsShown() == false)
	Keeps("Usability it didn't ask about", function()
		world.usable[ID] = false
		SpellBase.InvalidateSpellUsable()
	end)
	world.now = world.now + 5
	Pass()
	world.usableReads = 0
	world.now = world.now + 1.1
	Pass()
	check("though its spell is still read every second", world.usableReads == 2, world.usableReads)
	Keeps("A range it doesn't show", function()
		world.range[ID] = false
		Character:InvalidateSpellRanges()
	end)
	rule = ThresholdLine.ColorByCooldown
	Edited()
	Runs("The usability it asks about again", function()
		world.usable[ID] = nil
		SpellBase.InvalidateSpellUsable()
	end)

	-- Cost.
	local costs = TRB.Data.cache.values.resource
	Runs("Another cost", function()
		world.costs[ID] = 45
		wipe(costs)
	end)
	check("which moves it", TRB.Data.cache.values.threshold[KEY].value == 45, TRB.Data.cache.values.threshold[KEY].value)
	Keeps("The same cost read again", function() wipe(costs) end)
	Keeps("A cast that turned free", function()
		world.costs[ID] = 0
		wipe(costs)
	end)
	Runs("A cost past the bar's end", function()
		world.costs[ID] = 101
		wipe(costs)
	end)
	check("hides it", frames[1]:IsShown() == false)
	Runs("A cost on the bar", function()
		world.costs[ID] = 30
		wipe(costs)
	end)

	-- Range.
	Runs("Coming into range", function()
		world.range[ID] = nil
		Character:InvalidateSpellRanges()
	end)
	Keeps("The same range read again", function() Character:InvalidateSpellRanges() end)
	Runs("Going out of range", function() TRB.Data.cache.values.range[ID] = false end)
	Runs("Losing a valid target", function() TRB.Data.cache.values.range[ID] = constants.rangeInvalid end)
	Runs("Gaining one", function() TRB.Data.cache.values.range[ID] = true end)

	-- The tracked cooldown.
	local function Info(startTime)
		return { startTime = startTime, duration = 30, isActive = true, isOnGCD = false }
	end
	Runs("The cooldown starting", function() cooldown:Start(Info(world.now)) end)
	check("which colors it Unusable", LineColor() == colors.unusable.color, LineColor())
	Keeps("Time passing on it", function() world.now = world.now + 0.05 end)
	Runs("A shorter cooldown", function() cooldown:Retime(Info(world.now - 10)) end)
	Runs("The cooldown ending", function() cooldown:MarkEnded() end)
	check("which colors it Over", LineColor() == colors.over.color, LineColor())
	Runs("A cooldown starting with no new version", function() cooldown.onCooldown, cooldown.charges = true, 0 end)
	Runs("A charge back", function() cooldown.charges = 1 end)
	Runs("The charge spent", function() cooldown.charges = 0 end)
	Runs("A cooldown ending with no new version", function() cooldown.onCooldown = false end)
	Runs("A recharge starting with no new version", function() cooldown.isActive = true end)
	Runs("A recharge ending with no new version", function() cooldown.isActive = false end)
	Runs("No charges left, by the event's flags,", function() cooldown.charges, cooldown.secretOnCooldown = Secret(1), true end)
	Runs("One back, by them,", function() cooldown.secretOnCooldown = nil end)

	-- A line that hides until a window of its cooldown.
	local shared, attributes = thresholds.behavior.hideOnCooldown, TRB.Data.snapshotData.attributes
	local savedGcd = attributes.gcdDuration
	cooldown:Start(Info(world.now))
	Runs("Hiding until a window of a running cooldown", function()
		shared.enabled = true
		Edited()
	end)
	check("and hides the line", frames[1]:IsShown() == false)
	Keeps("Time passing short of the window", function() world.now = world.now + 28 end)
	Runs("The window opening", function() world.now = world.now + 1.5 end)
	check("which shows it", frames[1]:IsShown() == true)
	Keeps("Time passing inside it", function() world.now = world.now + 0.2 end)
	Runs("A longer cooldown", function() cooldown:Retime(Info(world.now - 5)) end)
	check("which hides it again", frames[1]:IsShown() == false)
	Runs("The cooldown ending", function() cooldown:MarkEnded() end)
	check("which shows it for good", frames[1]:IsShown() == true)
	Keeps("That window, with no cooldown running,", function() world.now = world.now + 0.05 end)
	attributes.gcdDuration = 1.5
	Runs("A window of two GCDs", function()
		shared.mode, shared.gcdsMax = "gcd", 2
		cooldown:Start(Info(world.now - 27.5))
		Edited()
	end)
	check("shows the line in the last three seconds", frames[1]:IsShown() == true)
	Runs("A shorter GCD", function() attributes.gcdDuration = 1 end)
	check("hides it until the last two", frames[1]:IsShown() == false)
	Runs("A longer GCD", function() attributes.gcdDuration = 1.5 end)
	check("shows it again", frames[1]:IsShown() == true)
	Runs("A window of no length", function()
		shared.mode, shared.timeMax = "time", 0
		Edited()
	end)
	check("hides the line", frames[1]:IsShown() == false)
	Keeps("Its time left running out before the cooldown is seen to end", function() world.now = world.now + 10 end)
	cooldown:MarkEnded()
	shared.timeMax = 1

	-- The same with secret times, which only a widget can follow.
	local texture = nil
	---Starts a cooldown of 30 seconds that has `left` of them left, in times Lua can't read.
	---@param left number
	local function StartSecret(left)
		world.ends[ID] = world.now + left
		cooldown:Start({ startTime = Secret(world.now + left - 30), duration = Secret(30) })
	end
	---Checks that passes follow a secret time left without the line's rules, as a full one would.
	---@param label string
	---@param change fun()
	---@param isRight fun(): boolean
	local function Follows(label, change, isRight)
		for _ = 1, 3 do
			Pass()
		end
		change()
		world.durationReads = 0
		local first, reads, right = Pass(), world.durationReads, isRight()
		local before = watch.Copy()
		Release(node)
		Pass()
		Pass()
		local found = watch.FindChange(before)
		check(label .. " shows without the line's rules", first == 0 and reads > 0 and right and found == nil,
			first .. " " .. reads .. " " .. tostring(right) .. " " .. tostring(found))
	end
	local function Alpha()
		return tonumber(watch.state[frames[1]].SetAlpha)
	end
	Runs("A cooldown starting with secret times", function() StartSecret(3) end)
	check("draws the line clear", frames[1]:IsShown() == true and Alpha() == 0, Alpha())
	Follows("Time passing short of a secret window", function() world.now = world.now + 1 end, function() return Alpha() == 0 end)
	Follows("A secret window opening", function() world.now = world.now + 1.5 end, function() return Alpha() == 1 end)
	Follows("A new duration object with no new version", function()
		world.ends[ID], cooldown.durationObject = world.now + 5, nil
	end, function() return Alpha() == 0 end)
	Runs("Its times turning plain", function() cooldown:Retime(Info(world.now - 29.5)) end)
	check("shows the line in full", Alpha() == 1, Alpha())
	Runs("A secret window of no length", function()
		shared.timeMax = 0
		StartSecret(3)
		Edited()
	end)
	Keeps("It, as time passes,", function() world.now = world.now + 5 end)
	shared.timeMax, shared.enabled = 1, false
	cooldown:MarkEnded()
	Edited()

	-- A color it takes toward the end of its cooldown.
	local seconds, takesIt = 5, true
	spell.attributes.cooldownWindowColor = "special"
	snowflakes = { steadySpells = steady.steadySpells, cooldownColor = {
		applies = function() return takesIt end,
		getSeconds = function() return seconds end,
	} }
	Runs("An edit, with a cooldown color and no cooldown,", Edited)
	Runs("A cooldown with one starting", function() cooldown:Start(Info(world.now)) end)
	check("keeps it Unusable", LineColor() == colors.unusable.color, LineColor())
	Keeps("Time passing short of the color", function() world.now = world.now + 24 end)
	Runs("The time left coming down to it", function() world.now = world.now + 2 end)
	check("which colors it", LineColor() == colors.special.color, LineColor())
	Keeps("Time passing under it", function() world.now = world.now + 1 end)
	Runs("Fewer seconds for it", function() seconds = 1 end)
	check("which colors it Unusable again", LineColor() == colors.unusable.color, LineColor())
	Runs("More seconds for it", function() seconds = 20 end)
	check("which colors it again", LineColor() == colors.special.color, LineColor())
	check("and puts it Under", LineLevel() == constants.frameLevels.thresholdUnder, LineLevel())
	Runs("The time left running out before the cooldown is seen to end", function() world.now = world.now + 10 end)
	check("which leaves it Unusable", LineColor() == colors.unusable.color, LineColor())
	cooldown:Start(Info(world.now - 28))
	Runs("A line that doesn't take the color", function()
		takesIt = false
		Edited()
	end)
	check("which stays Unusable", LineColor() == colors.unusable.color, LineColor())
	check("at the level of one", LineLevel() == constants.frameLevels.thresholdUnusable, LineLevel())
	takesIt, seconds = true, 5
	shared.enabled, shared.timeMax = true, 5
	cooldown:Start(Info(world.now - 24))
	Edited()
	Pass()
	check("A window and a color of the same length start hidden", frames[1]:IsShown() == false)
	Runs("Both opening at once", function() world.now = world.now + 1.5 end)
	check("which shows and colors it", frames[1]:IsShown() == true and LineColor() == colors.special.color, LineColor())
	shared.enabled, shared.timeMax = false, 1
	cooldown:MarkEnded()
	Edited()
	Pass()
	texture = frames[1].texture
	local function Painted()
		return watch.state[texture].SetColorTexture
	end
	Runs("A cooldown with one starting in secret times", function() StartSecret(8) end, 2)
	local unusableColor = Painted()
	Follows("Time passing short of it in secret", function() world.now = world.now + 1 end, function() return Painted() == unusableColor end)
	Follows("The secret time left coming down to it", function() world.now = world.now + 3 end, function() return Painted() ~= unusableColor end)
	Runs("Fewer seconds for it in secret", function() seconds = 1 end)
	check("which paints it Unusable again", Painted() == unusableColor, Painted())
	Runs("No seconds for it in secret", function() seconds = 0 end)
	check("which leaves the color to the line", LineColor() == colors.unusable.color, LineColor())
	Keeps("Time passing with none", function() world.now = world.now + 0.05 end)
	Runs("Some again in secret", function() seconds = 1 end, 2)
	Runs("Another writer's level on it", function() frames[1].trbCurveLevel = nil end)
	Runs("A level for its icon from the overlap layout", function() TRB.Data.cache.values.threshold[KEY].iconLayoutLevel = 3000 end)
	Runs("That level taken back", function() TRB.Data.cache.values.threshold[KEY].iconLayoutLevel = nil end)
	Runs("Going out of range under it", function() TRB.Data.cache.values.range[ID] = false end, 2)
	Keeps("Time passing out of range", function() world.now = world.now + 0.05 end)
	Runs("Coming back into range under it", function() TRB.Data.cache.values.range[ID] = true end, 2)
	thresholds.thresholdDictionary[KEY].colors = { outOfRange = { mode = "override", color = "FF77AA44" } }
	Edited()
	Runs("Going out of range with a color of the line's own for it", function() TRB.Data.cache.values.range[ID] = false end, 2)
	check("which the line keeps", Painted() == ("%.6f,%.6f,%.6f,%.6f"):format(0x77 / 255, 0xAA / 255, 0x44 / 255, 1), Painted())
	thresholds.thresholdDictionary[KEY].colors = nil
	TRB.Data.cache.values.range[ID] = true
	shared.enabled = true
	StartSecret(4)
	Edited()
	Pass()
	Pass()
	check("A window and a color together start clear", Alpha() == 0 and Painted() == unusableColor, Alpha())
	Follows("Both, as their time comes,", function() world.now = world.now + 3.5 end, function() return Alpha() == 1 and Painted() ~= unusableColor end)
	shared.enabled = false
	Runs("A Static line", function()
		thresholds.thresholdDictionary[KEY].colors = { colorMode = "static", staticColor = { color = "FF00AAFF" } }
		StartSecret(8)
		Edited()
	end)
	Keeps("Time passing on a Static line", function() world.now = world.now + 5 end)
	thresholds.thresholdDictionary[KEY].colors = nil
	EveryPass("A cooldown whose duration can't be read", function()
		StartSecret(8)
		world.ends[ID], cooldown.durationObject = "none", nil
		Edited()
	end)
	StartSecret(8)
	Pass()
	Pass()
	check("One that can is left alone again", Pass() == 0)
	EveryPass("A duration that stops answering", function() cooldown.durationObject = { EvaluateRemainingDuration = function() return nil end } end)
	check("and leaves the color to the line", LineColor() == colors.unusable.color, LineColor())
	StartSecret(8)
	Pass()
	Pass()
	check("One that answers is left alone again", Pass() == 0)
	EveryPass("Losing a duration it had", function() world.ends[ID], cooldown.durationObject = "none", nil end)
	check("and leaves the color to the line too", LineColor() == colors.unusable.color, LineColor())
	cooldown:MarkEnded()
	Pass()
	Pass()
	-- Nothing but a dropped record tells the cooldown's end from the line's last hold, since no version moved.
	cooldown.onCooldown = true
	check("A cooldown with no new version has every pass run them too", Pass() == 1 and Pass() == 1)
	cooldown.onCooldown = false
	check("and its end runs them once more, then stops", Pass() == 1 and Pass() == 0)
	check("and colors it Over", LineColor() == colors.over.color, LineColor())
	world.ends[ID], spell.attributes.cooldownWindowColor, snowflakes = nil, nil, steady
	attributes.gcdDuration = savedGcd
	Edited()

	-- What every line on the bar shares.
	Runs("Entering stealth", function() TRB.Data.character.isStealthed, TRB.Data.cache.thresholdStealthGated = true, true end)
	Runs("Leaving stealth", function() TRB.Data.character.isStealthed = false end)
	Runs("Another stance", function() state.stance = "driver" end)
	Runs("No stance", function() state.stance = nil end)
	Keeps("Running out of combo points", function() snapshotData.attributes.resource2 = 0 end)
	other.comboPoints = true
	snowflakes = { steadySpells = steady.steadySpells, finisher = ThresholdLine.UnusableWithoutComboPoints }
	Runs("A combo point, on a bar with a finisher,", function() snapshotData.attributes.resource2 = 1 end)
	Keeps("A second combo point", function() snapshotData.attributes.resource2 = 2 end)
	Runs("Running out of combo points on that bar", function() snapshotData.attributes.resource2 = 0 end)
	other.comboPoints, snowflakes = nil, steady
	Pass()
	Runs("Another bar maximum", function() bar:Set(node, 120) end)
	Runs("A wider bar", function() node.width = 260 end)
	Runs("A taller bar", function() node.height = 26 end)
	Runs("Another bar border", function() settings.bar.border = settings.bar.border + 2 end)
	Runs("Another fill direction", function() settings.bar.fillDirection = "rightLeft" end)
	Runs("Range data read again", function() TRB.Data.cache.values.rangeInfo = {} end)
	EveryPass("A bar with no maximum", function() bar:Set(node, 0) end)
	bar:Set(node, 100)
	check("and stops a pass after it has one again", Pass() == 1 and Pass() == 0)

	-- The line itself, its settings, and what the list was built from.
	Runs("A line hidden by something else", function() Threshold:Hide(KEY, frames[1]) end)
	check("and shows it again", frames[1]:IsShown() == true)
	Runs("Levels the overlap layout hands back", function() TRB.Data.cache.values.threshold[KEY].frameLevel = nil end)
	Runs("An edit", Edited)
	optionsFrame:Show()
	EveryPass("The options window being open", function() end)
	optionsFrame:Hide()
	check("and closing it runs them once more, then stops", Pass() == 1 and Pass() == 0)
	Runs("Leaving combat", function() TRB.Data.character.inCombat = false end)
	Runs("Entering combat", function() TRB.Data.character.inCombat = true end)
	Runs("A new display cache", function() TRB.Data.cache.values.threshold = {} end)
	Runs("Lines learned again", function() Character:RefreshThresholdSpellsLearned() end)
	data.requireKnown = true
	Edited()
	Pass()
	local rankChange = { { "Forgetting the spell", true, false }, { "Learning it", nil, true } }
	for _, case in ipairs(rankChange) do
		world.unknown[ID] = case[2]
		Pass()
		check(case[1] .. " shows on the next pass", frames[1]:IsShown() == case[3])
		watch.writes = 0
		Pass()
		check("and the pass after it changes nothing", watch.writes == 0, watch.last)
	end
	data.requireKnown = false
	Edited()

	-- A line colored by cost follows the resource.
	rule = function(line) line:ApplyCostCurve(2, line.resourceAmount / 2) end
	Edited()
	Pass()
	check("A line colored by cost has no color of its own", LineColor() == nil and frames[1]:IsShown() == true, LineColor())
	Runs("The player's resource moving", function()
		world.power = 20
		stubs.fireEventWith("UNIT_POWER_FREQUENT", "player", "ENERGY")
	end)
	Keeps("The pet's resource moving", function() stubs.fireEventWith("UNIT_POWER_FREQUENT", "pet", "ENERGY") end)
	Runs("Another writer's level", function() frames[1].trbCurveLevel = nil end)
	Runs("Another writer's icon color", function() frames[1].trbColorIcon = {} end)
	Runs("A level for the icon under a curve", function() TRB.Data.cache.values.threshold[KEY].iconLayoutLevel = 3000 end)
	Runs("That one taken back", function() TRB.Data.cache.values.threshold[KEY].iconLayoutLevel = nil end)
	Runs("Another resource maximum for the curve", function() bar:Set(node, 100, nil, nil, 150) end)
	Runs("The specialization's maximum again", function() bar:Set(node, 100) end)
	Runs("Going out of range under a curve", function() TRB.Data.cache.values.range[ID] = false end, 2)
	Runs("Coming back under one", function() TRB.Data.cache.values.range[ID] = true end, 2)
	Runs("Turning unusable under a curve", function()
		world.usable[ID] = false
		SpellBase.InvalidateSpellUsable()
	end)
	Runs("Turning usable under a curve", function()
		world.usable[ID] = nil
		SpellBase.InvalidateSpellUsable()
	end)
	Pass()
	world.curveReads = 0
	state.stance = "driver"
	local ran = Pass()
	check("A rule run again leaves a curve that still stands", ran == 1 and world.curveReads == 0, ran .. " " .. world.curveReads)
	state.stance = nil
	Pass()
	local buildThresholdCurve = Color.BuildThresholdCurve
	Color.BuildThresholdCurve = function() return nil end
	EveryPass("A curve that can't be made", Edited)
	Color.BuildThresholdCurve = buildThresholdCurve
	rule = ThresholdLine.ColorByCooldown
	Edited()
	Pass()
	check("A line with a color again has it written", LineColor() == colors.over.color, LineColor())

	-- Rules that read something no pass compares run on all of them.
	EveryPass("A rule that isn't called steady", function() snowflakes = { spells = { [KEY] = Rule } } end)
	spell.attributes.driver = true
	EveryPass("A rule that runs first", function()
		snowflakes = { steadySpells = steady.steadySpells, before = { driver = function() return false end } }
	end)
	spell.attributes.driver, other.attributes.driver = nil, true
	Edited()
	Runs("An edit, with a rule that runs first on another spell,", Edited)
	other.attributes.driver = nil
	spell.comboPoints = true
	EveryPass("A finisher rule of a specialization's own", function()
		snowflakes = { steadySpells = steady.steadySpells, finisher = function(line) line:UnusableWithoutComboPoints() end }
	end)
	snowflakes = { steadySpells = steady.steadySpells, finisher = ThresholdLine.UnusableWithoutComboPoints }
	Runs("An edit, with Core's finisher rule,", Edited)
	spell.comboPoints = nil
	local colorByUsable, generic = ThresholdLine.ColorByUsable, 0
	ThresholdLine.ColorByUsable = function(line)
		generic = generic + 1
		return colorByUsable(line)
	end
	spell.isSnowflake, other.isSnowflake, snowflakes = false, false, nil
	Edited()
	Pass()
	generic = 0
	Pass()
	check("Lines with no rules of their own are left alone too", generic == 0, generic)
	SpellBase.InvalidateSpellUsable()
	world.usable[OTHER_ID] = false
	Pass()
	check("and only the one that changed is colored again", generic == 1, generic)
	world.usable[OTHER_ID] = nil
	ThresholdLine.ColorByUsable = colorByUsable
	-- A cost the client hasn't given yet.
	local costless = SpellThreshold:New({
		id = 990033,
		settingKey = "driverCostless",
		primaryResourceType = power,
		isSnowflake = true,
	})
	local givenCost = nil
	costless.GetPrimaryResourceCost = function() return givenCost end
	thresholds.thresholdDictionary.driverCostless = { enabled = true }
	data.thresholdSpells = { costless }
	snowflakes = { steadySpells = { driverCostless = Rule } }
	EveryPass("A cost the client hasn't given", Edited)
	givenCost = 30
	check("and stops once it has", Pass() == 1 and Pass() == 0)
	for _, key in ipairs({ KEY, OTHER_KEY, "driverCostless" }) do
		thresholds.thresholdDictionary[key] = nil
	end

	-- What a rule called steady may read: its line's cost, usability, cooldown, and bar, settings, and talents.
	---@param name string
	---@param allowed table<string, any>
	---@return table
	local function Guard(name, allowed)
		return setmetatable({}, {
			__index = function(_, key)
				local value = allowed[key]
				if value == nil then
					error(name .. "." .. tostring(key), 0)
				end
				return value
			end,
			__newindex = function(_, key) error("a write to " .. name .. "." .. tostring(key), 0) end,
		})
	end
	---A spell's plain fields, without anything it has to be asked for.
	---@param from table
	---@return table
	local function Definition(from)
		return setmetatable({}, { __index = function(_, key)
			local value = from[key]
			if type(value) == "function" then
				return nil
			end
			return value
		end })
	end
	---Runs one steady rule on a line that raises when anything else is read.
	---@param handler fun(line: table)
	---@param lineSpell table
	---@param entrySettings table
	---@param spells table
	---@param case { usable: boolean?, unusable: boolean?, talented: boolean? }
	---@return boolean ok
	---@return any err
	local function RunGuarded(handler, lineSpell, entrySettings, spells, case)
		local ownSpells = setmetatable({}, { __index = function(_, key)
			return spells[key] ~= nil and Guard("line.data.spells." .. tostring(key), Definition(spells[key])) or nil
		end })
		local fields = {
			spell = Guard("line.spell", Definition(lineSpell)),
			key = lineSpell.settingKey,
			resourceAmount = 30,
			frameLevel = constants.frameLevels.thresholdOver,
			color = "over",
			show = true,
			pass = { overColor = "over", underColor = "under", unusableColor = "unusable", frameLevels = constants.frameLevels, settings = entrySettings },
			bar = Guard("line.bar", { maxResource = 100 }),
			state = Guard("line.state", { settings = entrySettings }),
			data = Guard("line.data", { spells = ownSpells, talents = Guard("line.data.talents", { IsTalentActive = function() return case.talented == true end }) }),
			IsUsable = function() return case.usable == true end,
			IsCooldownUnusable = function()
				if not lineSpell.hasCooldown then
					error("the cooldown of a spell with none", 0)
				end
				return case.unusable == true
			end,
			ApplyCostCurve = function(line) line.color = nil end,
		}
		local line = setmetatable({}, { __index = function(_, key)
			local value = fields[key]
			if value == nil then
				value = ThresholdLine[key]
			end
			if value == nil then
				error("line." .. tostring(key), 0)
			end
			return value
		end })
		local savedSnapshots, savedCharacter, savedTime = TRB.Data.snapshotData, TRB.Data.character, desktop.GetTime
		TRB.Data.snapshotData, TRB.Data.character = Guard("TRB.Data.snapshotData", {}), Guard("TRB.Data.character", {})
		desktop.GetTime = function() error("GetTime", 0) end
		local ok, err = pcall(handler, line)
		TRB.Data.snapshotData, TRB.Data.character, desktop.GetTime = savedSnapshots, savedCharacter, savedTime
		return ok, err
	end
	for label, handler in pairs({
		["the time"] = function(line) return line.state.currentTime end,
		["a snapshot"] = function(line) return line.snapshot.cooldown end,
		["another snapshot"] = function() return TRB.Data.snapshotData.snapshots end,
		["whether its spell is free"] = function(line) return line.spell:IsFree() end,
		["whether another spell is free"] = function(line) return line.data.spells.other:IsFree() end,
		["another spell's cost"] = function(line) return line.data.spells.other:GetPrimaryResourceCost() end,
		["stealth"] = function(line) return line.state.isStealthed end,
	}) do
		check("A steady rule that reads " .. label .. " is caught", not RunGuarded(handler, spell, settings, { other = other }, {}))
	end
	check("and one that doesn't isn't", RunGuarded(ThresholdLine.ColorByCooldown, spell, settings, {}, {}))
	check("nor is one that reads another spell's ID", RunGuarded(function(line) line.color = line.data.spells.other.id end, spell, settings, { other = other }, {}))

	-- Every specialization's real update: what it shows after leaving lines alone is what running every rule shows.
	local taken, asked = {}, {}
	TRB.Classes.Talents.IsTalentActive = function(_, talent)
		local id = talent ~= nil and (talent.talentId or talent.id) or nil
		if id == nil then
			return false
		elseif taken[id] == nil then
			taken[id] = true
			asked[#asked + 1] = id
		end
		return taken[id]
	end
	local rng = 20
	local function R(count)
		rng = (rng * 16807) % 2147483647
		return rng % count
	end
	-- The bars whose lines the update draws, and how often it did.
	local nodes, passes = {}, 0
	local updateSpellThresholds = Threshold.UpdateSpellThresholds
	Threshold.UpdateSpellThresholds = function(self, thresholdBar, ...)
		nodes[thresholdBar.node] = true
		passes = passes + 1
		return updateSpellThresholds(self, thresholdBar, ...)
	end
	local function Update()
		try("power", function() Character:UpdateResourceValues() end)
		try("the update", function() TRB.Functions.Class:TriggerResourceBarUpdates() end)
	end
	---Gives one line options of its own, as an edit does.
	---@param lineSpell table
	local function EditLine(lineSpell)
		local dictEntry = Character:GetActiveSpecCache().settings.thresholds.thresholdDictionary[lineSpell.settingKey]
		if dictEntry ~= nil then
			dictEntry.behavior = {
				onCooldown = ({ "show", "hide" })[1 + R(3)],
				onCooldownWindow = { mode = R(2) == 0 and "time" or "gcd", timeMax = R(8), gcdsMax = R(5) },
				noTarget = ({ "show", "hideCombat", "hideAlways" })[1 + R(4)],
			}
			dictEntry.colors = { colorMode = R(5) == 0 and "static" or "dynamic", staticColor = { color = "FF00AAFF" } }
			for index, side in ipairs({ "under", "over", "unusable", "outOfRange" }) do
				dictEntry.colors[side] = { mode = ({ "override", "hidden" })[1 + R(5)] or "shared", color = "FF77AA" .. index * 11 }
			end
		end
		Edited()
	end
	local hasSecrets = TRB.Flavor.id == "mainline" or TRB.Flavor.id == "forever"
	---Changes some of what the lines are drawn from.
	---@param spells table[]
	local function Shake(spells)
		world.now = world.now + 0.05 + R(30) / 10
		if R(2) == 0 then
			world.power = R(101)
			stubs.fireEventWith("UNIT_POWER_FREQUENT", "player", "ENERGY")
		end
		if R(4) == 0 then world.points = R(6) end
		for _ = 1, 2 do
			local id = spells[1 + R(#spells)].id
			if R(2) == 0 then world.usable[id] = R(2) == 0 end
			if R(3) == 0 then world.short[id] = R(2) == 0 end
			if R(3) == 0 then world.range[id] = ({ true, false, "none" })[1 + R(3)] end
			if R(6) == 0 then world.costs[id] = ({ 0, 20, 45, 130 })[1 + R(4)] end
			if R(8) == 0 then world.unknown[id] = R(3) == 0 or nil end
			world.charges[id] = { currentCharges = R(3), maxCharges = 2, cooldownStartTime = world.now - 1, cooldownDuration = 10, chargeModRate = 1, isActive = R(2) == 0 }
		end
		if R(3) > 0 then SpellBase.InvalidateSpellUsable() end
		if R(2) == 0 then Character:InvalidateSpellRanges() end
		if R(3) == 0 then wipe(TRB.Data.cache.values.resource) end
		if R(5) == 0 then TRB.Data.character.isStealthed = R(2) == 0 end
		if R(6) == 0 then TRB.Data.character.inCombat = R(3) > 0 end
		if ctx.classId == 1 and R(8) == 0 then
			world.stance = R(4)
			stubs.fireEvents("UPDATE_SHAPESHIFT_FORM", ctx.addonName)
		end
		for _, current in pairs(TRB.Data.snapshotData.snapshots) do
			local buff, spellCooldown = current.buff, current.cooldown
			if R(4) == 0 and buff ~= nil then
				if R(2) == 0 then
					buff:InitializeCustom(1 + R(20), world.now, true, 1 + R(3))
				else
					buff:Reset()
				end
			end
			if spellCooldown ~= nil and R(3) == 0 then
				local startTime, duration, kind = world.now - R(9), 10, R(4)
				world.ends[current.spell.id] = startTime + duration
				if hasSecrets and R(3) == 0 then
					startTime, duration = Secret(startTime), Secret(duration)
				end
				if kind == 0 then
					spellCooldown:MarkEnded()
				elseif kind == 1 and current.spell.hasCharges then
					spellCooldown:RefreshCharges()
				else
					spellCooldown:Start({ startTime = startTime, duration = duration })
				end
			end
		end
		if R(5) == 0 then
			world.gcd = 0.8 + R(8) / 10
			TRB.Data.snapshotData.attributes.gcdDuration = world.gcd
		end
		for key, value in pairs(TRB.Data.snapshotData.attributes) do
			-- With isTracking off, no line is drawn.
			if type(value) == "boolean" and key ~= "isTracking" and R(6) == 0 then
				TRB.Data.snapshotData.attributes[key] = not value
			end
		end
		if R(5) == 0 and #asked > 0 then
			local id = asked[1 + R(#asked)]
			taken[id] = not taken[id]
			Character:RefreshThresholdSpellsLearned()
		end
		if R(5) == 0 then
			EditLine(spells[1 + R(#spells)])
		end
	end

	---Whether a widget is part of a line that isn't shown, which is painted again when it is.
	---@param widget table
	---@return boolean
	local function IsOnHiddenLine(widget)
		while widget ~= nil do
			if rawget(widget, "trbShown") == false then
				return true
			end
			widget = rawget(widget, "__parent")
		end
		return false
	end

	-- The lines whose rules run on every pass, by specialization.
	local expected = {
		demonhunter_devourer = "voidRay",
		demonhunter_havoc = "abyssalGaze eyeBeam",
		druid_feral = "ferociousBiteMaximum ferociousBiteMinimum ravageMaximum ravageMinimum shred swipe",
		hunter_beastMastery = "wailingArrow",
		hunter_marksmanship = "wailingArrow",
		hunter_survival = "raptorStrike raptorSwipe",
		priest_shadow = "shadowWordMadness",
		rogue_assassination = "ambush cheapShot garrote mutilate sap",
		rogue_outlaw = "ambush cheapShot coupDeGrace dispatch pistolShot sap sinisterStrike",
		rogue_subtlety = "blackPowder cheapShot coupDeGrace eviscerate gloomblade kidneyShot sap secretTechnique shadowstrike shurikenStorm sliceAndDice",
		warrior_arms = "executeMaximum executeMinimum",
		warrior_protection = "executeMaximum executeMinimum",
	}
	local entries = {}
	for _, entry in ipairs(Character:GetSpecRegistryEntriesOrdered()) do
		if entry.classId == ctx.classId then
			entries[#entries + 1] = entry
		end
	end
	-- The first one listed its lines before any talent was taken, so it comes last.
	table.insert(entries, (table.remove(entries, 1)))
	-- How often a line on cooldown was left alone, by a time left that Lua reads and by one only a widget can.
	local hasCooldowns, waited, followed = false, 0, 0
	local druidForms = { druid_balance = { 31, "moonkin" }, druid_feral = { 1, "cat" }, druid_guardian = { 5, "bear" }, druid_restoration = { 1, "cat" } }
	for _, entry in ipairs(entries) do
		local label = entry.compositeKey
		-- The specialization lists its lines by the talents taken as it switches.
		wipe(taken)
		wipe(asked)
		if TRB.Data.character.compositeKey ~= label then
			desktop.GetSpecialization = function() return entry.specId end
			desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
			stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
			Drain("SPEC")
		end
		check(label .. ": the specialization is live", TRB.Data.character.compositeKey == label)
		local form = TRB.Flavor.id == "mainline" and druidForms[label] or nil
		if form ~= nil then
			desktop.GetShapeshiftFormID = function() return form[1] end
			TRB.Data.character.currentShapeshiftFormId, TRB.Data.character.currentShapeshiftForm = form[1], form[2]
		end
		for _, field in ipairs({ "usable", "short", "costs", "range", "unknown", "cooldowns", "charges", "ends" }) do
			wipe(world[field])
		end
		-- Every line on, on bars a new install hides too.
		for _, specEntry in ipairs(entries) do
			local specCache = TRB.Data.specCache[specEntry.compositeKey]
			for _, ownSettings in ipairs({ TRB.Data.settings[specEntry.className][specEntry.specName], specCache ~= nil and specCache.settings or nil }) do
				for _, displayBar in pairs(ownSettings.displayBar or {}) do
					if type(displayBar) == "table" then
						displayBar.neverShow = false
					end
				end
				for _, line in pairs(ownSettings.thresholds ~= nil and ownSettings.thresholds.thresholdDictionary or {}) do
					line.enabled = true
				end
			end
		end
		Character:RefreshThresholdSpellsLearned()
		TRB.Functions.ThresholdCooldowns:Sync()
		world.now = world.now + 5
		wipe(nodes)
		Edited()
		Update()
		Update()

		local spells = {}
		for _, lineSpell in ipairs(TRB.Data.cache.thresholdSpells) do
			spells[#spells + 1] = lineSpell
		end
		if next(nodes) ~= nil and #spells > 0 then
			-- How often each line's rules ran, and how often they were left alone.
			local ranFor, heldFor, isAnyShown = {}, {}, false
			local late = nil
			for step = 1, 120 do
				if step == 61 then
					-- The second half hides every line on cooldown that has no choice of its own.
					Character:GetActiveSpecCache().settings.thresholds.behavior.hideOnCooldown = { enabled = true, mode = "gcd", gcdsMax = 2, timeMax = 3 }
					Edited()
				end
				Shake(spells)
				Update()
				-- Each run sets show again, and nothing reads it on a line left alone.
				for target in pairs(nodes) do
					for _, line in ipairs(target.spellLines) do
						line.show = nil
					end
				end
				-- Some lines stand through nothing but time.
				world.now = world.now + R(20) / 10
				passes = 0
				Update()
				for target in pairs(passes > 0 and nodes or {}) do
					for _, line in ipairs(target.spellLines) do
						local isHeld = line.show == nil
						local counts = isHeld and heldFor or ranFor
						counts[line.key] = (counts[line.key] or 0) + 1
						isAnyShown = isAnyShown or line.frame.trbShown
						hasCooldowns = hasCooldowns or (line.cooldown ~= nil and line.isSteady)
						if isHeld and line.heldTiming ~= nil then
							waited = waited + (line.heldSide ~= nil and 1 or 0)
							followed = followed + (line.heldSide == nil and 1 or 0)
						end
					end
				end
				-- Time passing can end a buff or a cooldown as a pass reads it, which the next pass draws.
				Update()
				local before = watch.Copy()
				for target in pairs(nodes) do
					Release(target)
				end
				-- A cost curve paints over a draw on the pass after it.
				Update()
				Update()
				local found = watch.FindChange(before, IsOnHiddenLine)
				if found ~= nil and late == nil then
					late = "step " .. step .. ": " .. found
				end
			end
			check(label .. ": running every rule again changes nothing", late == nil, late)
			check(label .. ": lines show during the walk", isAnyShown)

			local everyPass = {}
			for key in pairs(ranFor) do
				if heldFor[key] == nil then
					everyPass[#everyPass + 1] = key
				end
			end
			table.sort(everyPass)
			check(label .. ": the lines whose rules run on every pass are the ones listed", table.concat(everyPass, " ") == (expected[label] or ""),
				table.concat(everyPass, " "))
		else
			print("INFO " .. label .. " has no threshold lines")
		end

		-- The rules it calls steady, against everything a pass doesn't compare.
		local entrySpells = TRB.Data.specCache[label].spellsData.spells
		local entrySettings = TRB.Data.specCache[label].settings
		local rules = entrySpells.thresholdSnowflakes
		local byKey = {}
		for _, lineSpell in pairs(entrySpells) do
			if type(lineSpell) == "table" and rawget(lineSpell, "settingKey") ~= nil then
				byKey[lineSpell.settingKey] = lineSpell
			end
		end
		local caught, count = {}, 0
		for key, handler in pairs(rules ~= nil and rules.steadySpells or {}) do
			count = count + 1
			if byKey[key] == nil or not byKey[key].isSnowflake or (rules.spells ~= nil and rules.spells[key] ~= nil) then
				caught[#caught + 1] = key .. " isn't a line with one rule of its own"
			else
				for case = 0, 7 do
					local ok, err = RunGuarded(handler, byKey[key], entrySettings, entrySpells,
						{ usable = case % 2 == 0, unusable = math.floor(case / 2) % 2 == 0, talented = math.floor(case / 4) % 2 == 0 })
					if not ok then
						caught[#caught + 1] = key .. " reads " .. tostring(err)
						break
					end
				end
			end
		end
		-- Whether a line takes the cooldown color is asked only as the lines are listed.
		for key, lineSpell in pairs(byKey) do
			if lineSpell.attributes ~= nil and lineSpell.attributes.cooldownWindowColor ~= nil then
				count = count + 1
				if rules == nil or rules.cooldownColor == nil then
					caught[#caught + 1] = key .. " names a color nothing gives it"
				else
					local ok, err = RunGuarded(rules.cooldownColor.applies, lineSpell, entrySettings, entrySpells, {})
					if not ok then
						caught[#caught + 1] = key .. "'s cooldown color reads " .. tostring(err)
					end
				end
			end
		end
		if count > 0 then
			table.sort(caught)
			check(label .. ": its steady rules read nothing a pass doesn't compare", #caught == 0, table.concat(caught, "; "))
		end
	end

	if hasCooldowns then
		check("Lines are left alone as their cooldowns run", waited > 0 and (followed > 0 or not hasSecrets), waited .. " " .. followed)
	end

	print(string.format("DRIVER threshold-holds: %d failures", errors))
	return errors
end

return hooks
