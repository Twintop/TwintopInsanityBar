-- Checks the Live Outlaw Rogue's Roll the Bones Color Indicators (#910): a row per outcome, the Ending row, and their
-- defaults, and the audio cue each roll plays.
local desktop = _G --[[@as table<string, any>]]
local debug = desktop.debug
local parity = desktop.require("drivers.parity")

local hooks = {}
local ROLL_THE_BONES = 1214909
local ONE_OF_A_KIND, DOUBLE_TROUBLE, TRIPLE_THREAT, JACKPOT = 1214933, 1214934, 1214935, 1214937
local BASE, BAD, GOOD, ENDING, JACKPOT_COLOR, DOUBLE_COLOR = "FFFFD300", "FFFF8888", "FF00FF00", "FF123456", "FF654321", "FFABCDEF"

-- The test clock, the border colors a draw painted, and the sound files played.
local drv = { now = 1000, borders = {}, sounds = {} }

local function IsLiveRogue(ctx)
	return ctx.classId == 4 and not ctx.tocRel:find("^Flavors/")
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = IsLiveRogue(ctx) and 2 or 1, holdDeferredSetup = true })
	desktop.GetTime = function() return drv.now end
	desktop.PlaySoundFile = function(file) table.insert(drv.sounds, file) end
end

function hooks.afterLoad(ctx)
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup before optionsPanelFinished.
	ctx.TRB.Functions.News.Init = function() end
	-- All four cues share one sound name, which wins over a cue's own file; returning the file tells them apart.
	ctx.TRB.Functions.LibSharedMedia.ResolveSound = function(_, _, savedPath) return savedPath end
	local BarNode = ctx.TRB.Classes.BarNode
	local setBorder = BarNode.SetBorderColor
	BarNode.SetBorderColor = function(self, color, ...)
		if color ~= nil then drv.borders[color] = true end
		return setBorder(self, color, ...)
	end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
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
	if not IsLiveRogue(ctx) then
		check("only a Live Outlaw Rogue tracks a Roll the Bones outcome", TRB.Data.snapshotData ~= nil and TRB.Data.snapshotData.attributes.rollTheBonesLevel == nil)
		return errors
	end
	-- The login's render transition runs on the stubs' wall clock and would skip the draws.
	TRB.Functions.Bar.IsRenderTransitionActive = function() return false end

	local Class = TRB.Functions.Class
	local spec = TRB.Data.settings.rogue.outlaw
	local shared = spec.colors.shared
	local rows = shared.indicatorColors
	local attributes = TRB.Data.snapshotData.attributes

	check("the rows follow Stealth, Ending first and then the outcomes from Jackpot down",
		table.concat(shared.nodeOrder, ",") == "borderStealth,rollTheBonesEnd,jackpot,tripleThreat,doubleTrouble,oneOfAKind")
	check("One of a Kind, Triple Threat, and Jackpot color the Energy border by default, and the others nothing",
		rows.oneOfAKind.targets.energyBar.border == true and rows.oneOfAKind.color == BAD
		and rows.tripleThreat.targets.energyBar.border == true and rows.tripleThreat.color == GOOD
		and rows.jackpot.targets.energyBar.border == true and rows.jackpot.color == GOOD
		and rows.doubleTrouble.targets.energyBar.border == false and rows.rollTheBonesEnd.targets.energyBar.border == false)
	check("and the two that color nothing start off, as every such row does", rows.doubleTrouble.enabled == false and rows.rollTheBonesEnd.enabled == false)
	check("Ending defaults to 2 GCDs", spec.endOf.rollTheBones.mode == "gcd" and spec.endOf.rollTheBones.gcdsMax == 2)
	check("the old good and bad border colors are gone", spec.colors.bar.borderRtbGood == nil and spec.colors.bar.borderRtbBad == nil)

	local function Roll(outcomeId)
		try("SpellCast", function() Class:SpellCast("UNIT_SPELLCAST_SUCCEEDED", ROLL_THE_BONES, "Cast-0") end)
		try("SPELL_UPDATE_COOLDOWN", function() stubs.fireEventWith("SPELL_UPDATE_COOLDOWN", outcomeId) end)
	end
	---Lets time pass, runs the real update, and returns whether the Energy border took only this color.
	local function Border(seconds, color)
		drv.now = drv.now + seconds
		wipe(drv.borders)
		try("update", function() triggerUpdates() end)
		for painted in pairs(drv.borders) do
			if painted ~= color and painted ~= spec.colors.comboPoints.border.color then
				return false
			end
		end
		return drv.borders[color] == true
	end

	attributes.isTracking = true
	spec.colors.comboPoints.border.color = "FF0000AA"
	check("with no outcome the border keeps its own color", attributes.rollTheBonesLevel == 0 and Border(0, BASE))
	Roll(ONE_OF_A_KIND)
	check("One of a Kind paints the bad color", attributes.rollTheBonesLevel == 1 and Border(0, BAD))
	Roll(DOUBLE_TROUBLE)
	check("Double Trouble paints nothing", attributes.rollTheBonesLevel == 2 and Border(0, BASE))
	Roll(TRIPLE_THREAT)
	check("Triple Threat paints the good color", attributes.rollTheBonesLevel == 3 and Border(0, GOOD))
	Roll(JACKPOT)
	check("Jackpot paints the good color", attributes.rollTheBonesLevel == 4 and Border(0, GOOD))
	rows.jackpot.color = JACKPOT_COLOR
	TRB.Functions.Color:InvalidateIndicatorPass()
	check("from its own row, not Triple Threat's", Border(0, JACKPOT_COLOR))
	Roll(TRIPLE_THREAT)
	check("and Triple Threat from its own", Border(0, GOOD))
	---Colors the Energy border with a row, or leaves it alone, as choosing a target in the options does.
	local function SetTarget(key, isTargeted)
		rows[key].enabled = isTargeted
		rows[key].targets.energyBar.border = isTargeted
		TRB.Functions.Color:InvalidateIndicatorPass()
	end
	rows.doubleTrouble.color = DOUBLE_COLOR
	SetTarget("doubleTrouble", true)
	Roll(DOUBLE_TROUBLE)
	check("Double Trouble paints its own color once it has a target", Border(0, DOUBLE_COLOR))
	for _, outcome in ipairs({ { ONE_OF_A_KIND, "oneOfAKind" }, { DOUBLE_TROUBLE, "doubleTrouble" }, { TRIPLE_THREAT, "tripleThreat" }, { JACKPOT, "jackpot" } }) do
		Roll(outcome[1])
		SetTarget(outcome[2], false)
		check("no other outcome's row is on with " .. outcome[2], Border(0, BASE))
		SetTarget(outcome[2], true)
	end

	rows.rollTheBonesEnd.color = ENDING
	SetTarget("rollTheBonesEnd", true)
	-- Unlike the window in seconds below, so neither can stand in for the other.
	attributes.gcdDuration = 1
	local gcdWindow = TRB.Functions.Character:GetCurrentGCDTime() * 2
	check("the GCD window has a length", gcdWindow == 2)
	check("counted in GCDs, Ending stays off outside its window", Border(29 - gcdWindow, JACKPOT_COLOR))
	check("and turns on inside it", Border(1, ENDING))
	Roll(JACKPOT)
	spec.endOf.rollTheBones.mode = "time"
	spec.endOf.rollTheBones.timeMax = 3
	check("counted in seconds, Ending stays off outside its window", Border(26, JACKPOT_COLOR))
	check("Ending wins over the outcome inside it", Border(1.5, ENDING))
	check("and both end with the outcome", Border(3, BASE) and attributes.rollTheBonesLevel == 0)

	-- Which rows are on decides every color, so time passing alone works nothing out again.
	local resolve, resolves = TRB.Functions.Color.ResolveIndicatorPass, 0
	TRB.Functions.Color.ResolveIndicatorPass = function(...)
		resolves = resolves + 1
		return resolve(...)
	end
	---Lets time pass in this many steps of one tick, and returns how often the colors were worked out.
	local function Resolves(ticks, before)
		resolves = 0
		drv.now = drv.now + (before or 0)
		for _ = 1, ticks do
			Border(0.05)
		end
		return resolves
	end
	Roll(JACKPOT)
	check("a roll works the colors out once, and a standing outcome doesn't again", Resolves(1) == 1 and Resolves(100) == 0)
	check("Ending works them out once as its window opens", Resolves(1, 22) == 1 and attributes.rollTheBonesLevel == 4 and Resolves(20) == 0)
	Roll(JACKPOT)
	check("a reroll onto the same outcome closes that window", Resolves(1) == 1 and Resolves(20) == 0)
	check("and the outcome's end works them out once more", Resolves(1, 30) == 1 and attributes.rollTheBonesLevel == 0 and Resolves(20) == 0)
	TRB.Functions.Color.ResolveIndicatorPass = resolve

	-- Audio cues: each roll plays the highest matching cue, once.
	local audio = spec.audio
	local function Played(outcomeId)
		wipe(drv.sounds)
		-- A roll per frame, as the cue plays once per cast.
		drv.now = drv.now + 2
		Roll(outcomeId)
		return table.concat(drv.sounds, ",")
	end
	check("the four cues are off by default, and only Jackpot lacks the higher roll option", audio.oneOfAKind.enabled == false
		and audio.doubleTrouble.enabled == false and audio.tripleThreat.enabled == false and audio.jackpot.enabled == false
		and audio.oneOfAKind.configuration.orHigher == false and audio.doubleTrouble.configuration.orHigher == false
		and audio.tripleThreat.configuration.orHigher == false and audio.jackpot.configuration == nil and Played(JACKPOT) == "")
	local offered = {}
	for _, id in ipairs({ "oneOfAKind", "doubleTrouble", "tripleThreat", "jackpot" }) do
		local config = TRB.Functions.AudioCues:GetBuiltIn("rogue_outlaw", id).config
		table.insert(offered, config ~= nil and config[1].key or "none")
		audio[id].enabled = true
		audio[id].sound = id
	end
	check("the options window offers it for the other three", table.concat(offered, " ") == "orHigher orHigher orHigher none")
	check("a roll plays its own outcome's cue", Played(TRIPLE_THREAT) == "tripleThreat" and Played(DOUBLE_TROUBLE) == "doubleTrouble"
		and Played(JACKPOT) == "jackpot" and Played(ONE_OF_A_KIND) == "oneOfAKind")
	check("a reroll onto the same outcome plays again", Played(ONE_OF_A_KIND) == "oneOfAKind")
	audio.doubleTrouble.configuration.orHigher = true
	check("Jackpot's own cue wins over an or higher cue", Played(JACKPOT) == "jackpot")
	audio.jackpot.enabled = false
	check("an or higher cue plays on a higher roll while that outcome's own cue is off", Played(JACKPOT) == "doubleTrouble")
	check("the higher outcome's own cue wins over it", Played(TRIPLE_THREAT) == "tripleThreat")
	check("and it stays silent on a lower roll", Played(ONE_OF_A_KIND) == "oneOfAKind")
	audio.oneOfAKind.enabled = false
	check("a roll with no matching cue is silent", Played(ONE_OF_A_KIND) == "")
	audio.oneOfAKind.enabled = true
	wipe(drv.sounds)
	drv.now = drv.now + 2
	try("event first", function() stubs.fireEventWith("SPELL_UPDATE_COOLDOWN", TRIPLE_THREAT) end)
	try("then the cast", function() Class:SpellCast("UNIT_SPELLCAST_SUCCEEDED", ROLL_THE_BONES, "Cast-0") end)
	try("event again", function() stubs.fireEventWith("SPELL_UPDATE_COOLDOWN", TRIPLE_THREAT) end)
	check("the outcome's event ahead of the cast plays, and a repeat in that frame doesn't", table.concat(drv.sounds, ",") == "tripleThreat")
	drv.now = drv.now + 2
	try("baseline", function() TRB.Functions.AudioCues:BaselineAllLatches(TRB.Data.snapshotData) end)
	check("the first roll after the latches are forgotten plays", Played(ONE_OF_A_KIND) == "oneOfAKind")
	drv.now = drv.now + 2
	audio.oneOfAKind.configuration.playOutOfCombat = false
	check("a combat only cue is silent out of combat", TRB.Data.character.inCombat ~= true and Played(ONE_OF_A_KIND) == "")
	audio.oneOfAKind.configuration.playOutOfCombat = true
	drv.now = drv.now + 2
	wipe(drv.sounds)
	try("death", function() Class:ResetProcsOnDeath() end)
	Border(0, BASE)
	check("losing the outcome plays nothing", #drv.sounds == 0 and attributes.rollTheBonesLevel == 0)

	return errors
end

return hooks
