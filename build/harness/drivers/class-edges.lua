-- Checks what Live's class modules do at their edges: a proc that runs out unseen, a buff paused across a specialization
-- change, casts with a talent's lower cost, sounds that count tenths, and channels other than the class's own.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
local drv = { now = 1000, sounds = 0, overrides = {}, descriptions = {} }
-- The specialization played, by class ID.
local PLAYED = { [1] = 3, [4] = 3, [5] = 3, [7] = 2, [8] = 2, [9] = 2, [12] = 3 }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = PLAYED[ctx.classId] or 1, holdDeferredSetup = true })
	desktop.GetTime = function() return drv.now end
	desktop.PlaySoundFile = function() drv.sounds = drv.sounds + 1 end
	desktop.C_Spell.GetOverrideSpell = function(spellId) return drv.overrides[spellId] or spellId end
	local getDescription = desktop.C_Spell.GetSpellDescription
	desktop.C_Spell.GetSpellDescription = function(spellId)
		return drv.descriptions[spellId] or getDescription(spellId)
	end
end

function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
end

local checks = {}

---@param env table
checks[1] = function(env)
	local TRB, check, spells = env.TRB, env.check, env.spells
	env.Learn(spells.violentOutburst)
	local runtime = TRB.Templates.Runtime.installed
	check("Arms writes $casting without listing it", runtime.specs.arms.spec.variables.casting == "$casting" and runtime.specs.arms.spec.castingLabel == "")
	env.UseCue("violentOutburst")
	local function Tooltip(rage)
		drv.descriptions[spells.shieldSlam.id] = "Generates " .. rage .. " Rage."
		TRB.Functions.Class:OnPlayerUnitAura()
	end
	local buff = env.snapshots[spells.violentOutburst.id].buff
	Tooltip(20)
	Tooltip(30)
	check("Violent Outburst is heard", buff.isActive and drv.sounds == 1, drv.sounds)
	Tooltip(20)
	drv.now = buff.endTime + 1
	-- The bar text's look, which comes before the bar's.
	buff:GetRemainingTime(drv.now)
	check("and runs out", not buff.isActive)
	Tooltip(30)
	check("and the next one is heard too", drv.sounds == 2, drv.sounds)
end

checks[4] = function(env)
	local specs = env.TRB.Templates.Runtime.installed.specs
	env.check("Only lines that are turned on count for Over Threshold", specs.assassination.IsOverThreshold == nil and specs.subtlety.IsOverThreshold == nil)
end

checks[5] = function(env)
	local TRB, check = env.TRB, env.check
	local buff = TRB.Classes.Snapshot:New(env.spells.voidform).buff
	buff:SetPauseMaxDuration(20)
	buff:InitializeCustom(10)
	drv.now = drv.now + 2
	buff:EnterPauseMode()
	buff:SetPauseMaxDuration(20)
	check("A pause goes on when its limit is set again", buff.isPaused == true)
	buff:SetPauseMaxDuration(nil)
	check("and ends when the limit goes away", not buff.isPaused)
	drv.now = drv.now + 100
	buff:GetRemainingTime(drv.now)
	check("so the buff runs out", not buff.isActive)

	-- Two pauses, the second one past what the first left of the limit, seen on a tick or only as it ends.
	for _, isSeen in ipairs({ true, false }) do
		buff:Reset(true)
		buff:SetPauseMaxDuration(20)
		buff:InitializeCustom(10)
		local ends = buff.endTime
		buff:EnterPauseMode()
		drv.now = drv.now + 15
		buff:ExitPauseMode()
		check("A pause moves a buff's end by its length", math.abs(buff.endTime - ends - 15) < 0.001, buff.endTime - ends)
		buff:EnterPauseMode()
		drv.now = drv.now + 8
		if isSeen then
			buff:GetRemainingTime(drv.now)
		end
		buff:ExitPauseMode()
		check("and two move it by no more than the limit", math.abs(buff.endTime - ends - 20) < 0.001, buff.endTime - ends)
		check("so it goes on from there", buff.isActive and math.abs(buff:GetRemainingTime(drv.now) - 7) < 0.001, buff:GetRemainingTime(drv.now))
	end
end

checks[7] = function(env)
	local TRB, check = env.TRB, env.check
	local enhancement = TRB.Templates.Runtime.installed.specs.enhancement
	check("Enhancement writes $casting without listing it", enhancement.spec.variables.casting == "$casting" and enhancement.spec.castingLabel == "")
	env.stubs.fireEventWith("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", env.spells.lightningBolt.id, env.spells.tempest.id)
	check("Tempest without a known time keeps no text busy", not enhancement.HasClassTimers())
end

checks[8] = function(env)
	local check, cooldown = env.check, env.snapshots[env.spells.fireBlast.id].cooldown
	local getCharges, charges = desktop.C_Spell.GetSpellCharges, nil
	desktop.C_Spell.GetSpellCharges = function() return charges end
	cooldown:Refresh(true)
	check("A Fire Blast that isn't learned is unknown", cooldown.isUnknown == true)
	charges = { currentCharges = 1, maxCharges = 2, cooldownStartTime = drv.now, cooldownDuration = 12, chargeModRate = 1, isActive = true }
	cooldown:Refresh(true)
	check("and is known once it is", cooldown.isUnknown == false)
	desktop.C_Spell.GetSpellCharges = getCharges
end

checks[9] = function(env)
	local TRB, check, spells, snapshots = env.TRB, env.check, env.spells, env.snapshots
	local casting = TRB.Data.snapshotData.casting
	local specs = TRB.Templates.Runtime.installed.specs
	local function Cast(spell)
		casting.spellId = spell.id
		specs.demonology.OnSpellCast("UNIT_SPELLCAST_START", spell.id)
		return casting.resource2Casting + casting.resource2Spending
	end
	check("Call Dreadstalkers costs two", Cast(spells.callDreadstalkers) == -2, casting.resource2Spending)
	env.Learn(spells.demonicCalling)
	check("and one with Demonic Calling", Cast(spells.callDreadstalkers) == -1, casting.resource2Spending)

	local dominion = snapshots[spells.dominionOfArgus.id].buff
	local base = Cast(spells.handOfGuldan)
	for _, case in ipairs({
		{ "One rank of Dominion of Argus", { [spells.dominionOfArgus.talentId] = { 1, 1 } }, 15, 0 },
		{ "Three", { [spells.dominionOfArgus.talentId] = { 1, 1 }, [spells.dominionOfArgus2.talentId] = { 2, 2 } }, 25, 0 },
		{ "All four", { [spells.dominionOfArgus.talentId] = { 1, 1 }, [spells.dominionOfArgus2.talentId] = { 2, 2 }, [spells.dominionOfArgus3.talentId] = { 1, 1 } }, 25, 1 },
		{ "All four in one node", { [spells.dominionOfArgus.talentId] = { 4, 4 } }, 25, 1 },
		{ "Two of four in one node", { [spells.dominionOfArgus2.talentId] = { 2, 4 } }, 20, 0 },
	}) do
		for _, spell in ipairs({ spells.dominionOfArgus, spells.dominionOfArgus2, spells.dominionOfArgus3 }) do
			env.talents[spell.talentId] = nil
		end
		for talentId, ranks in pairs(case[2]) do
			env.talents[talentId] = TRB.Classes.Talent:New(talentId, ranks[1], ranks[2])
		end
		dominion:Reset()
		specs.demonology.OnSpellCastSucceeded(spells.summonDemonicTyrant.id)
		check(case[1] .. " lasts as long as its ranks say", dominion.duration == case[3], dominion.duration)
		check("and refunds a Soul Shard only with all four", Cast(spells.handOfGuldan) == base + case[4], casting.resource2Spending)
	end

	env.UseCue("infernalBolt")
	local infernalBolt = snapshots[spells.infernalBolt.id].buff
	local function Glow() env.stubs.fireEventWith("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", spells.shadowBolt.id) end
	Glow()
	check("Infernal Bolt is heard", infernalBolt.isActive and drv.sounds == 1, drv.sounds)
	Glow()
	check("and only once", drv.sounds == 1, drv.sounds)
	drv.now = infernalBolt.endTime + 1
	infernalBolt:GetRemainingTime(drv.now)
	Glow()
	check("and again after it ran out with its glow still on", drv.sounds == 2, drv.sounds)

	check("Destruction's sounds count tenths of a Soul Shard", specs.destruction.GetCounterValue({ attributes = { resource2Modified = 27 } }) == 2.7)
	for _, value in ipairs(specs.destruction.cache.barTextVariables.values) do
		check(value.variable .. " is one Destruction fills", value.variable ~= "$resourceTotal")
	end
end

checks[12] = function(env)
	local TRB, check, spells = env.TRB, env.check, env.spells
	local casting, specs = TRB.Data.snapshotData.casting, TRB.Templates.Runtime.installed.specs
	desktop.UnitChannelInfo = function() return "Channel", nil, 1, drv.now * 1000, (drv.now + 3) * 1000 end
	casting.spellId = nil
	specs.devourer.OnSpellCast("UNIT_SPELLCAST_CHANNEL_START", 1)
	check("Another channel isn't Void Ray", casting.spellId ~= spells.voidRay.id)
	specs.devourer.OnSpellCast("UNIT_SPELLCAST_CHANNEL_START", spells.voidRay.id)
	check("and Void Ray is", casting.spellId == spells.voidRay.id, casting.spellId)
	local havoc = specs.havoc.cache.spellsData.spells
	for _, isUp in ipairs({ true, false }) do
		drv.overrides[havoc.eyeBeam.id] = isUp and havoc.abyssalGaze.id or nil
		specs.havoc.OnSpecLoaded(havoc)
		check("Abyssal Gaze is read when the specialization loads", TRB.Data.snapshotData.attributes.eyeBeamOverride == isUp)
	end
end

function hooks.afterEvents(ctx)
	local TRB, stubs = ctx.TRB, ctx.stubs
	local errors = 0
	local env = { TRB = TRB, stubs = stubs }
	function env.check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		errors = errors + (ok and 0 or 1)
	end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_SETUP_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end
	env.check("the deferred setup finishes", TRB.Details.addonData.optionsPanelFinished == true)
	if TRB.Flavor.id ~= "mainline" or checks[ctx.classId] == nil then
		return errors
	end
	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	env.spells, env.snapshots = TRB.Data.spellsData.spells, TRB.Data.snapshotData.snapshots
	env.talents = TRB.Templates.Runtime.installed.talents.talents
	function env.Learn(spell)
		local id = spell.talentId or spell.id
		env.talents[id] = TRB.Classes.Talent:New(id, 1, 1)
	end
	function env.UseCue(cueId)
		local settings = TRB.Data.settings[TRB.Data.character.className][TRB.Data.character.specName]
		settings.audio[cueId].enabled = true
		TRB.Functions.Bar.IsRenderTransitionActive = function() return false end
		drv.sounds = 0
	end
	checks[ctx.classId](env)
	return errors
end

return hooks
