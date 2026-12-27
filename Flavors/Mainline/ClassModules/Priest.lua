local _, TRB = ...
if TRB.Data.character.classId ~= 5 then --Only do this if we're on a Priest!
	return
end

local AudioCues = TRB.Functions.AudioCues
local Bar = TRB.Functions.Bar
local BarText = TRB.Functions.BarText
local Character = TRB.Functions.Character
local Color = TRB.Functions.Color
local nodeKeys = Bar.nodeKeys
local lookupChanged = BarText.LookupChanged

-- Priest runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\PriestClasses.lua;
-- charges, procs, and the buffs casts start are secret in combat, so they are counted here from casts and glow events.
local runtime = TRB.Templates.Runtime:Install("priest")
local discipline, holy, shadow = runtime.specs.discipline, runtime.specs.holy, runtime.specs.shadow

---An ability whose charges are counted here.
---@class TRB.Classes.Mainline.Priest.Recharge
---@field public cooldown TRB.Classes.SnapshotCooldown
---@field public isHastened boolean # whether Voidbinding speeds its recharge up
---@field public voidbinding TRB.Classes.SnapshotBuff? # set while isHastened is
---@field public GetBonusCharges (fun(): integer)? # charges bar text adds to the counted ones

---A bar text variable that shows a counted ability.
---@class TRB.Classes.Mainline.Priest.RechargeText
---@field public variable string
---@field public recharge TRB.Classes.Mainline.Priest.Recharge
---@field public Read fun(recharge: TRB.Classes.Mainline.Priest.Recharge): number
---@field public isTime boolean

---What is tracked for one specialization.
---@class TRB.Classes.Mainline.Priest.Tracker
---@field public spec TRB.Templates.SpecRuntime
---@field public buffs table<string, TRB.Classes.SnapshotBuff> # keyed by spell
---@field public recharges table<string, TRB.Classes.Mainline.Priest.Recharge> # keyed by spell
---@field public texts TRB.Classes.Mainline.Priest.RechargeText[]

---@type table<integer, TRB.Classes.Mainline.Priest.Tracker>
local trackers = {}

---@param spec TRB.Templates.SpecRuntime
---@return TRB.Classes.Mainline.Priest.Tracker
local function NewTracker(spec)
	local tracker = { spec = spec, buffs = {}, recharges = {}, texts = {} }
	trackers[spec.spec.entry.specId] = tracker
	return tracker
end
local disciplineTracker, holyTracker, shadowTracker = NewTracker(discipline), NewTracker(holy), NewTracker(shadow)
local holyBuffs, shadowBuffs = holyTracker.buffs, shadowTracker.buffs

---@return TRB.Classes.Mainline.Priest.Tracker
local function ActiveTracker()
	return trackers[TRB.Data.character.specId]
end

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.SpecializationSpellsBase
function runtime.InitializeCache(cache, spells)
	local tracker, snapshots = trackers[cache.character.specId], cache.snapshotData.snapshots
	for _, key in ipairs(tracker.spec.spec.buffs) do
		tracker.buffs[key] = snapshots[spells[key].id].buff
	end
	for key, recharge in pairs(tracker.recharges) do
		recharge.cooldown = snapshots[spells[key].id].cooldown
		recharge.voidbinding = recharge.isHastened and tracker.buffs.voidbinding or nil
	end
	local countedProc = tracker.buffs.surgeOfLight or tracker.buffs.mindFlayInsanity
	countedProc:InitializeProcCharges()
end


-- DIAGNOSTIC (12.2): /trb chargelog tallies what the proc trackers see and decide.

---@param label string
---@param a any?
---@param b any?
---@param c any?
local function LogProc(label, a, b, c)
	local log = TRB.Data.countedChargeLog
	if log == nil then
		return
	end
	local key = label
	if a ~= nil then key = key .. " " .. tostring(a) end
	if b ~= nil then key = key .. " " .. tostring(b) end
	if c ~= nil then key = key .. " " .. tostring(c) end
	log[key] = (log[key] or 0) + 1
end

---Tallies an event that says a spell's count changed, and whether the class can use it.
---@param spellId integer?
---@param baseSpellId integer? # the spell whose button it is on, which can be a secret of its own
---@return boolean isReadable
local function LogUses(spellId, baseSpellId)
	if issecretvalue(baseSpellId) then
		LogProc("uses with a secret base id")
		return false
	end
	LogProc("uses", spellId, baseSpellId ~= nil and "base" or nil, baseSpellId)
	return true
end

---@param buff TRB.Classes.SnapshotBuff
---@return integer
local function GetStacks(buff)
	return buff.isActive and buff.applications or 0
end


---Advances a buff whose end comes with no event, and has the bar text redrawn once it has run out.
---@param buff TRB.Classes.SnapshotBuff
---@param currentTime number
---@return boolean # whether it ran out just now
local function HasRunOut(buff, currentTime)
	if not buff.isActive then
		return false
	end
	buff:GetRemainingTime(currentTime)
	if buff.isActive then
		return false
	end
	TRB.Data.lookupDirty = true
	return true
end


-- Voidbinding, which speeds cooldowns up and shows only as Versatility in a spell's description

-- A key's level never changes mid-key, so the keystone is re-read once a second.
local KEYSTONE_CHECK_INTERVAL = 1
local nextKeystoneCheckAt, isInKeyRange = 0, false

-- Prayer of Mending's healing in its description, and the last Versatility that wasn't secret.
---@type number?, number?
local lastHealing, lastVersatility = nil, nil

---Whether the player is in a Mythic+ dungeon of the levels that have Voidbinding.
---@return boolean
local function IsInVoidbindingKeyRange()
	if C_ChallengeMode.GetActiveChallengeMapID() == nil then
		return false
	end
	local level = C_ChallengeMode.GetActiveKeystoneInfo()
	return level ~= nil and level >= 2 and level <= 11
end

---How much faster cooldowns run under Voidbinding.
---@return number
local function GetVoidbindingRate()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HealerSpells]]
	return 1 + spells.voidbinding.attributes.cdrPercent
end

---A cooldown's duration if it started now.
---@param duration number
---@return number
local function HastenDuration(duration)
	return ActiveTracker().buffs.voidbinding.isActive and duration / GetVoidbindingRate() or duration
end

---Rescales the recharges under way as Voidbinding comes or goes. Their durations feed bar progress and every later charge.
---@param isGained boolean
local function RescaleRecharges(isGained)
	local currentTime, rate = GetTime(), GetVoidbindingRate()
	local factor = isGained and 1 / rate or rate
	for _, recharge in pairs(ActiveTracker().recharges) do
		local cooldown = recharge.cooldown
		local expires = cooldown.manualCooldownExpires
		if recharge.isHastened and cooldown.onCooldown and expires ~= nil and expires > currentTime then
			cooldown.manualCooldownExpires = currentTime + (expires - currentTime) * factor
			cooldown.manualCooldownDuration = cooldown.manualCooldownDuration * factor
			if cooldown.manualRechargeDuration ~= nil then
				cooldown.manualRechargeDuration = cooldown.manualRechargeDuration * factor
			end
		end
	end
end

---Starts Voidbinding when Prayer of Mending's healing goes up by as much as its Versatility would raise it.
---@param currentTime number
local function DetectVoidbinding(currentTime)
	if currentTime >= nextKeystoneCheckAt then
		nextKeystoneCheckAt = currentTime + KEYSTONE_CHECK_INTERVAL
		isInKeyRange = IsInVoidbindingKeyRange()
	end
	if not isInKeyRange then
		return
	end
	local versatility = GetCombatRatingBonus(29)
	if not issecretvalue(versatility) and versatility > 0 then
		lastVersatility = versatility
	end

	local spells, buff = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HealerSpells]], ActiveTracker().buffs.voidbinding
	local healing = TRB.Functions.String:ParseFirstNumber(C_Spell.GetSpellDescription(spells.prayerOfMending.id))
	if healing == nil then
		return
	end
	if lastHealing ~= nil and healing ~= lastHealing and lastVersatility ~= nil and not buff.isActive then
		-- The known Versatility divided out leaves what Voidbinding alone adds. Its end is left to its timer.
		local divisor = 1 + lastVersatility / 100
		local before, after = lastHealing / divisor, healing / divisor
		local gain = (after - before) / before * 100
		if math.abs(gain - spells.voidbinding.attributes.versPercent * 100) <= 1 then
			buff:InitializeCustom(spells.voidbinding.duration, currentTime)
			RescaleRecharges(true)
		end
	end
	lastHealing = healing
end

---@param buff TRB.Classes.SnapshotBuff
---@param currentTime number
local function RefreshVoidbinding(buff, currentTime)
	if HasRunOut(buff, currentTime) then
		RescaleRecharges(false)
	end
end


-- Bar text of the counted charges

---The time a recharge takes from now: what is left once Voidbinding runs out goes at normal speed again.
---@param recharge TRB.Classes.Mainline.Priest.Recharge
---@param remaining number
---@return number
local function PredictRemaining(recharge, remaining)
	local buff = recharge.voidbinding
	if buff == nil or not buff.isActive or buff.remaining <= 0 or buff.remaining >= remaining then
		return remaining
	end
	return buff.remaining + (remaining - buff.remaining) * GetVoidbindingRate()
end

---What a bar text variable shows of a counted ability, by what its name ends with.
---@type table<string, fun(recharge: TRB.Classes.Mainline.Priest.Recharge): number>
local rechargeReaders = {
	Time = function(recharge) return PredictRemaining(recharge, recharge.cooldown.remaining) end,
	FullTime = function(recharge) return PredictRemaining(recharge, recharge.cooldown.remainingTotal) end,
	Charges = function(recharge) return recharge.cooldown.charges + (recharge.GetBonusCharges and recharge.GetBonusCharges() or 0) end,
	MaxCharges = function(recharge) return recharge.cooldown.maxCharges + (recharge.GetBonusCharges and recharge.GetBonusCharges() or 0) end,
}

---Counts an ability's charges for a specialization, and shows them in its bar text.
---@param tracker TRB.Classes.Mainline.Priest.Tracker
---@param key string # its spell field
---@param isHastened boolean
---@param names string[] # what its bar text variables start with
---@param parts string[] # and what they end with
---@return TRB.Classes.Mainline.Priest.Recharge
local function AddRecharge(tracker, key, isHastened, names, parts)
	local recharge = { isHastened = isHastened }
	tracker.recharges[key] = recharge
	for _, part in ipairs(parts) do
		local Read = rechargeReaders[part]
		-- The full time keeps its last value once every charge is back.
		local Check = part == "FullTime" and rechargeReaders.Time or Read
		local function IsAboveZero()
			return Check(recharge) > 0
		end
		for _, name in ipairs(names) do
			local variable = "$" .. name .. part
			tracker.texts[#tracker.texts + 1] = { variable = variable, recharge = recharge, Read = Read, isTime = part == "Time" or part == "FullTime" }
			tracker.spec.validVariables[variable] = part == "MaxCharges" or IsAboveZero
		end
	end
	return recharge
end

for _, tracker in pairs(trackers) do
	AddRecharge(tracker, "angelicFeather", false, { "af", "angelicFeather" }, { "Time", "Charges", "MaxCharges" })
end
local radiance = AddRecharge(disciplineTracker, "powerWordRadiance", true, { "pwRadiance", "radiance", "powerWordRadiance" }, { "Time", "Charges" })
local mending = AddRecharge(holyTracker, "prayerOfMending", true, { "pom", "prayerOfMending" }, { "Time", "FullTime", "Charges", "MaxCharges" })

-- The active specialization's texts that are in use, and what they were worked out from.
---@type TRB.Classes.Mainline.Priest.RechargeText[]
local shownTexts = {}
local shownVars, shownSpecId = nil, nil

---@return TRB.Classes.Mainline.Priest.RechargeText[]
local function GetShownTexts()
	local activeVars, specId = TRB.Data.activeVariables, TRB.Data.character.specId
	-- Core makes a new set whenever the bar text in use changes.
	if shownVars ~= activeVars or shownSpecId ~= specId then
		shownVars, shownSpecId = activeVars, specId
		wipe(shownTexts)
		for _, text in ipairs(trackers[specId].texts) do
			if not activeVars or activeVars[text.variable] then
				shownTexts[#shownTexts + 1] = text
			end
		end
	end
	return shownTexts
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
function runtime.RefreshClassLookupData(lookup, lookupLogic, prevState)
	local texts = GetShownTexts()
	for i = 1, #texts do
		local text = texts[i]
		local variable, value = text.variable, text.Read(text.recharge)
		lookupLogic[variable] = value
		if lookupChanged(prevState, variable, value) then
			lookup[variable] = text.isTime and BarText:TimerPrecision(value) or string.format("%.0f", value)
		end
	end
end

---@return boolean
function runtime.HasClassTimers()
	local compositeKey, tracker = TRB.Data.character.compositeKey, trackers[TRB.Data.character.specId]
	-- Out of combat, the player's own threshold lines are drawn with the text, and they follow every recharge.
	if next(TRB.Data.specCache[compositeKey].settings.thresholds.customThresholds) ~= nil then
		for _, recharge in pairs(tracker.recharges) do
			if recharge.cooldown.remaining > 0 then
				return true
			end
		end
	end
	local texts = GetShownTexts()
	for i = 1, #texts do
		if texts[i].recharge.cooldown.remaining > 0 then
			return true
		end
	end
	return false
end


-- Bars that fill up with charges

---Draws a bar with a node per charge: full when it is ready, and the next one filling up as it comes back.
---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
---@param cooldown TRB.Classes.SnapshotCooldown
---@param keys string[] # what the nodes' values are cached under
---@param PaintCharge fun(pass: TRB.Templates.BarPass, node: TRB.Classes.BarNode, place: integer, charges: integer)
local function PaintCharges(pass, group, cooldown, keys, PaintCharge)
	local charges, maxCharges = cooldown.manualCharges, cooldown.manualMaxCharges
	local isRecharging = cooldown:IsRechargingManual() and cooldown.manualCooldownExpires ~= nil
	if Bar:IsGroupHeld(group, maxCharges, charges, isRecharging) then
		if isRecharging then
			Bar:SetHeldNodeValue(pass.settings, keys[charges + 1], group:GetNode(charges + 1), cooldown:GetManualCooldownProgress(pass.currentTime), 1)
		end
		return
	end
	for place = 1, maxCharges do
		local node = group:GetNode(place)
		if node then
			local value = place <= charges and 1 or 0
			if place == charges + 1 and isRecharging then
				value = cooldown:GetManualCooldownProgress(pass.currentTime)
			end
			Bar:SetBarNodeValue(pass.settings, keys[place], node, value, 1)
			PaintCharge(pass, node, place, charges)
		end
	end
	Bar:HoldGroup(group, maxCharges, charges, isRecharging)
end

---@param pass TRB.Templates.BarPass
---@param node TRB.Classes.BarNode
---@param place integer
---@param charges integer
local function PaintFeather(pass, node, place, charges)
	local colors = pass.specSettings.colors.bars.utility
	-- One color for all goes by the last feather that is ready.
	local colorPlace = colors.sameColor and place <= charges and charges or place
	Bar:PaintNode(node, nil, colors.nodeColors[nodeKeys.angelicFeather[colorPlace]], colors.border.color, colors.background.color)
end

for _, tracker in pairs(trackers) do
	tracker.spec.barPainters.utility = function(pass, group)
		local cooldown = tracker.recharges.angelicFeather.cooldown
		if runtime.talents:IsTalentActive(cooldown:GetSpell()) then
			PaintCharges(pass, group, cooldown, nodeKeys.utility, PaintFeather)
		end
	end
end


-- Surge of Light. Its stacks are secret in combat, so they are counted from the count event of Flash Heal's button.

-- Flash Heal and what takes its button: Surge of Light counts, glows, and is spent on whichever holds it.
local flashHealKeys = { "flashHeal", "shadowMend", "benediction" }

-- When its last stack change was counted. The same change can arrive once per name of the button.
---@type number?
local surgeCountedAt = nil

-- Whether Surge of Light was up when the cast under way began; nil for an instant, which has no start.
---@type boolean?
local hadSurgeAtCastStart = nil

local function ResetSurgeOfLightCues()
	AudioCues:ResetLatch(TRB.Data.snapshotData, "surgeOfLight")
	AudioCues:ResetLatch(TRB.Data.snapshotData, "surgeOfLight2")
end

---Forgets Surge of Light, whose events are only heard while a healer specialization is played.
local function ResetSurgeOfLight()
	local buff = ActiveTracker().buffs.surgeOfLight
	buff:Reset()
	buff:ResetProcCharges()
	TRB.Data.snapshotData.attributes.surgeOfLightActiveGrace = false
	hadSurgeAtCastStart = nil
	ResetSurgeOfLightCues()
end

---Whether Surge of Light is up, or was until the event just before this one.
---@return boolean
local function IsSurgeOfLightUsable()
	return holyBuffs.surgeOfLight.isActive == true or TRB.Data.snapshotData.attributes.surgeOfLightActiveGrace == true
end

---Whether the cast that just landed used Surge of Light. One with a cast time needs it at both ends.
---@return boolean
local function WasCastWithSurgeOfLight()
	return hadSurgeAtCastStart ~= false and IsSurgeOfLightUsable()
end

---Keeps Surge of Light usable for the rest of the frame that spent it, since the cast can land after its event.
local function StartSurgeOfLightGrace()
	local attributes = TRB.Data.snapshotData.attributes
	attributes.surgeOfLightActiveGrace = true
	C_Timer.After(0.05, function()
		attributes.surgeOfLightActiveGrace = false
	end)
end

---Whether a spell is Flash Heal or one that takes its button.
---@param spells TRB.Classes.SpecializationSpellsBase
---@param spellId integer?
---@return boolean
local function IsFlashHeal(spells, spellId)
	for i = 1, #flashHealKeys do
		local spell = spells[flashHealKeys[i]]
		if spell ~= nil and spell.id == spellId then
			return true
		end
	end
	return false
end

---Whether Flash Heal's button glows under a name besides the one a hide event gives.
---@param spells TRB.Classes.SpecializationSpellsBase
---@param exceptSpellId integer
---@return boolean
local function IsFlashHealLit(spells, exceptSpellId)
	for i = 1, #flashHealKeys do
		local spell = spells[flashHealKeys[i]]
		if spell ~= nil and spell.id ~= exceptSpellId and C_SpellActivationOverlay.IsSpellOverlayed(spell.id) then
			return true
		end
	end
	return false
end

---Has a Surge of Light that is up count the next stack change as spent, if a cast uses one.
---@param spells TRB.Classes.Mainline.Priest.DisciplineSpells|TRB.Classes.Mainline.Priest.HolySpells
---@param spellId integer?
local function ArmSurgeOfLight(spells, spellId)
	-- Only Holy has Prayer of Healing, which Spiritwell makes free.
	local isPrayerOfHealing = spells.prayerOfHealing ~= nil and spellId == spells.prayerOfHealing.id and runtime.talents:IsTalentActive(spells.spiritwell)
	if isPrayerOfHealing or IsFlashHeal(spells, spellId) then
		local buff, currentTime = ActiveTracker().buffs.surgeOfLight, GetTime()
		buff:ArmProcSpend(currentTime)
		LogProc("surge cast", spellId, buff.procSpendArmed == currentTime and "arms a spend" or "finds no charge to spend")
	end
end

---@param spellId integer?
local function CountSurgeOfLight(spellId)
	local buff, currentTime = ActiveTracker().buffs.surgeOfLight, GetTime()
	if surgeCountedAt == currentTime then
		LogProc("surge skips uses", spellId, "same frame")
		return
	end
	surgeCountedAt = currentTime
	local outcome = buff:HandleProcChargeEvent()
	LogProc("surge counts a", outcome, "to", GetStacks(buff))
	if outcome == "spend" or outcome == "expire" then
		StartSurgeOfLightGrace()
		if not buff.isActive then
			ResetSurgeOfLightCues()
		end
	end
	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

local healerEvents = { "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "SPELL_UPDATE_USES", "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }

---@param event string
---@param spellId integer
---@param baseSpellId integer?
local function OnSurgeOfLightEvent(event, spellId, baseSpellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HealerSpells]]
	if event == "SPELL_UPDATE_USES" then
		if LogUses(spellId, baseSpellId) and (IsFlashHeal(spells, spellId) or baseSpellId == spells.flashHeal.id) then
			CountSurgeOfLight(spellId)
		end
		return
	end
	local isShown, buff = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", ActiveTracker().buffs.surgeOfLight
	LogProc(isShown and "glow show" or "glow hide", spellId)
	if IsFlashHeal(spells, spellId) then
		-- The glow tells a full loss from a spent stack. A hide can leave it lit, as when Benediction gives the button back.
		buff:SetProcOverlay(isShown or IsFlashHealLit(spells, spellId))
		LogProc("surge glow", isShown and "show" or "hide", spellId, buff.procOverlayActive and "leaves it lit" or "leaves it unlit")
	end
end

---@param buff TRB.Classes.SnapshotBuff
local function RefreshSurgeOfLight(buff)
	local outcome = buff:RefreshProcCharges()
	if outcome ~= nil then
		TRB.Data.lookupDirty = true
		LogProc("surge settles with a", outcome, "to", GetStacks(buff))
		if outcome == "expire" then
			ResetSurgeOfLightCues()
		end
	end
end

local surgeOfLightCues = {
	{ id = "surgeOfLight", threshold = 1, canPlay = true },
	{ id = "surgeOfLight2", threshold = 2, canPlay = true },
}

---@param pass TRB.Templates.BarPass
local function FireSurgeOfLightCues(pass)
	local spells, buff = pass.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], ActiveTracker().buffs.surgeOfLight
	-- Only Holy has Spiritwell, and the choice that a cue needs it.
	local hasSpiritwell = spells.spiritwell ~= nil and runtime.talents:IsTalentActive(spells.spiritwell)
	for i = 1, #surgeOfLightCues do
		local cue = surgeOfLightCues[i]
		local configuration = pass.specSettings.audio[cue.id].configuration
		cue.canPlay = hasSpiritwell or configuration == nil or not configuration.requireSpiritwellTalent
	end
	AudioCues:FireValueGroup(pass.specSettings, pass.snapshotData, "surgeOfLightStacks", GetStacks(buff), surgeOfLightCues)
end

---Shows whether a buff is up. The variable itself draws nothing.
---@param variable string
---@param buff TRB.Classes.SnapshotBuff
---@param lookup table
---@param lookupLogic table
---@param activeVars table?
local function RefreshBuffFlag(variable, buff, lookup, lookupLogic, activeVars)
	if not activeVars or activeVars[variable] then
		lookup[variable], lookupLogic[variable] = "", buff.isActive == true
	end
end

for _, spec in ipairs({ discipline, holy }) do
	spec.validVariables["$surgeOfLight"] = function() return ActiveTracker().buffs.surgeOfLight.isActive end
	spec.validVariables["$surgeOfLightStacksMax"] = true
end


-- Buffs of the class's own that several specializations share

---Starts a buff paused if it was cast out of combat. The events that pause it only come with a change of combat.
---@param buff TRB.Classes.SnapshotBuff
local function StartPausedIfOutOfCombat(buff)
	if not TRB.Data.character.inCombat then
		buff:EnterPauseMode()
	end
end

---Sustained Potency holds Apotheosis and Voidform while the player is out of combat or not in control.
---@param buff TRB.Classes.SnapshotBuff
---@param event string
---@return boolean wasHandled
local function OnPauseEvent(buff, event)
	if event == "PLAYER_CONTROL_LOST" or event == "PLAYER_REGEN_ENABLED" then
		buff:EnterPauseMode()
	elseif event == "PLAYER_CONTROL_GAINED" or event == "PLAYER_REGEN_DISABLED" then
		buff:ExitPauseMode()
	else
		return false
	end
	return true
end

---@param buff TRB.Classes.SnapshotBuff
---@param sustainedPotency TRB.Classes.SpellBase
local function SetPauseLimit(buff, sustainedPotency)
	buff:SetPauseMaxDuration(runtime.talents:IsTalentActive(sustainedPotency) and sustainedPotency.attributes.pauseDuration or nil)
end

---Starts Apotheosis or Voidform, which use up Sustained Potency's stacks for more time.
---@param buffs table<string, TRB.Classes.SnapshotBuff>
---@param key string
---@param duration number
---@param sustainedPotency TRB.Classes.SpellBase
---@param currentTime number
local function StartEmpowerment(buffs, key, duration, sustainedPotency, currentTime)
	duration = duration + buffs.sustainedPotency.applications * sustainedPotency.attributes.durationMod
	buffs.sustainedPotency:Reset()
	buffs[key]:InitializeCustom(duration, currentTime)
	StartPausedIfOutOfCombat(buffs[key])
end

---Applies the Halo that Apotheosis or Voidform creates, and Power Surge's pulses of it unless the player dies or changes specialization.
---@param spells TRB.Classes.Mainline.Priest.HolySpells|TRB.Classes.Mainline.Priest.ShadowSpells
---@param castTime number
---@param ApplyHalo fun(castTime: number)
local function CreateHalos(spells, castTime, ApplyHalo)
	local talents, powerSurge = runtime.talents --[[@as TRB.Classes.Talents]], spells.powerSurge
	if not talents:IsTalentActive(spells.halo) then
		return
	end
	ApplyHalo(castTime)
	if not talents:IsTalentActive(powerSurge) then
		return
	end
	local pulses = math.floor(powerSurge.duration / powerSurge.tickRate) + (talents:IsTalentActive(spells.energyConservation) and spells.energyConservation.ticks or 0)
	local deathCount, specId = Character:GetDeathCount(), TRB.Data.character.specId
	for i = 1, pulses do
		C_Timer.After(powerSurge.tickRate * i, function()
			if TRB.Data.character.specId == specId and Character:GetDeathCount() == deathCount then
				ApplyHalo(castTime)
			end
		end)
	end
end

---Ends a buff that an event says is gone.
---@param buff TRB.Classes.SnapshotBuff
local function EndBuff(buff)
	buff:Reset()
	-- Keeps the aura refresh from finding it again.
	buff.isCustom = true
	TRB.Data.lookupDirty = true
end

---Starts the charge counts over. A new recharge then starts with the next cast.
---@param spells TRB.Classes.Mainline.Priest.HealerSpells|TRB.Classes.Mainline.Priest.ShadowSpells
function runtime.OnSpecLoaded(spells)
	local feather = ActiveTracker().recharges.angelicFeather
	feather.cooldown:InitializeManualCharges(spells.angelicFeather.attributes.maxCharges)
end

---@param spellId integer?
function runtime.OnSpellCastSucceeded(spellId)
	local spells, tracker = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.DisciplineSpells|TRB.Classes.Mainline.Priest.HolySpells]], ActiveTracker()
	if spellId == spells.angelicFeather.id then
		tracker.recharges.angelicFeather.cooldown:SpendCharge(spells.angelicFeather.duration)
	elseif tracker.buffs.surgeOfLight ~= nil then
		ArmSurgeOfLight(spells, spellId)
	end
end

-- Whether Voidform was up when Shadow last looked. Its text can see the end first and take the buff down.
local wasVoidformUp = false

function TRB.Functions.Class:ResetProcsOnDeath()
	wasVoidformUp = false
	local tracker = ActiveTracker()
	if tracker == nil then
		return
	end
	if tracker.buffs.surgeOfLight ~= nil then
		ResetSurgeOfLight()
	end
	TRB.Data.snapshotData.attributes.shadowyInsightActive = false
	if tracker == holyTracker then
		holyBuffs.benediction:Reset()
		holyBuffs.epiphany:Reset()
		AudioCues:ResetLatch(TRB.Data.snapshotData, "benediction")
		AudioCues:ResetLatch(TRB.Data.snapshotData, "epiphany")
	elseif tracker == shadowTracker then
		shadowBuffs.mindFlayInsanity:Reset()
		shadowBuffs.mindFlayInsanity:ResetProcCharges()
	end
end


-- Discipline: Power Word: Radiance, Harsh Discipline, and Void Shield

-- The charge behind each of the bar's own bar text anchors.
local radianceAnchors = { PowerWordRadiance1 = 1, PowerWordRadiance2 = 2 }

---@param spells TRB.Classes.Mainline.Priest.DisciplineSpells
function discipline.OnSpecLoaded(spells)
	ResetSurgeOfLight()
	runtime.OnSpecLoaded(spells)
	radiance.cooldown:InitializeManualCharges(runtime.talents:IsTalentActive(spells.lightsPromise) and 2 or 1)
end

---@param spells TRB.Classes.Mainline.Priest.DisciplineSpells
---@return integer
function discipline.GetSecondaryMax(spells)
	local talents = discipline.cache.talents
	if not talents:IsTalentActive(spells.powerWordRadiance) or not TRB.Data.settings.priest.discipline.colors.comboPoints.powerWordRadiance.enabled then
		return 0
	end
	return talents:IsTalentActive(spells.lightsPromise) and 2 or 1
end

---The bar's fill is Power Word: Radiance's color, so the shared build has no base color to work with.
---@param settings table
---@param group TRB.Classes.BarGroup
function discipline.BuildSecondary(settings, group)
	local maxCharges = TRB.Data.character.maxResource2 or 0
	if maxCharges == 0 then
		group:Hide()
		return
	end
	group:SetMaxNodes(maxCharges)
	Bar:ApplySecondaryBarGroupLayout(settings, TRB.Frames.barGroups, maxCharges)
	group:Show()
end

---@param anchor string
---@return Frame?, boolean?, boolean?
function discipline.GetClassTextFrame(anchor)
	local place = radianceAnchors[anchor]
	if place ~= nil and place > discipline.GetSecondaryMax(discipline.cache.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.DisciplineSpells]]) then
		return nil, false, false
	end
end

---@param pass TRB.Templates.BarPass
function discipline.SeedClassColors(pass)
	pass.colors.powerWordsBar.bar = pass.specSettings.colors.comboPoints.powerWordRadiance
end

---@param pass TRB.Templates.BarPass
---@param node TRB.Classes.BarNode
local function PaintRadiance(pass, node)
	local colors = pass.colors.powerWordsBar
	Bar:PaintNode(node, "powerWordsBar", colors.bar, colors.border, colors.background)
end

---@param pass TRB.Templates.BarPass
function discipline.PaintSecondary(pass)
	PaintCharges(pass, pass.barGroups.secondary, radiance.cooldown, nodeKeys.comboPoint, PaintRadiance)
end

---@param event trbSpellCastType
---@param spellId integer?
function discipline.OnSpellCast(event, spellId)
	if event ~= "UNIT_SPELLCAST_SUCCEEDED" then
		return
	end
	local spells, talents = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.DisciplineSpells]], runtime.talents --[[@as TRB.Classes.Talents]]
	local attributes, castTime = TRB.Data.snapshotData.attributes, GetTime()
	if spellId == spells.evangelism.id then
		attributes.evangelismCastTime = castTime
	elseif spellId == spells.powerWordRadiance.id then
		if talents:IsTalentActive(spells.harshDiscipline) then
			disciplineTracker.buffs.harshDiscipline:AddStackOrInitializeCustom(spells.harshDiscipline.duration, castTime, true)
		end
		-- Evangelism casts a Radiance of its own that costs no charge, and either cast can be reported first.
		C_Timer.After(0, function()
			-- After a specialization change nothing is spent: the count starts over when this one is loaded again.
			if ActiveTracker() ~= disciplineTracker or (attributes.evangelismCastTime ~= nil and castTime - attributes.evangelismCastTime <= 0.5) then
				return
			end
			local duration = spells.powerWordRadiance.duration
			if talents:IsTalentActive(spells.brightPupil) then
				duration = duration + spells.brightPupil.attributes.durationMod
			end
			radiance.cooldown:SpendCharge(HastenDuration(duration))
		end)
	end
end

discipline.events = healerEvents

---Void Shield replaces Power Word: Shield while it is up. Its other events are Surge of Light's.
---@param event string
---@param spellId integer
---@param otherSpellId integer? # what replaces the spell, or the one it replaces
function discipline.OnEvent(event, spellId, otherSpellId)
	if event ~= "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
		OnSurgeOfLightEvent(event, spellId, otherSpellId)
		return
	end
	local spells, buff = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.DisciplineSpells]], disciplineTracker.buffs.masterTheDarkness
	if spellId ~= spells.powerWordShield.id then
		return
	end
	if otherSpellId == spells.masterTheDarkness.id then
		buff:AddTimeOrInitializeCustom(spells.masterTheDarkness.duration, GetTime())
	else
		EndBuff(buff)
	end
end

---@param currentTime number
function discipline.UpdateClassSnapshot(currentTime)
	disciplineTracker.recharges.angelicFeather.cooldown:Refresh(true)
	RefreshSurgeOfLight(disciplineTracker.buffs.surgeOfLight)
	DetectVoidbinding(currentTime)
	disciplineTracker.buffs.harshDiscipline:GetRemainingTime(currentTime)
	disciplineTracker.buffs.masterTheDarkness:GetRemainingTime(currentTime)
	radiance.cooldown:Refresh(true)
	RefreshVoidbinding(disciplineTracker.buffs.voidbinding, currentTime)
end

discipline.UpdateClassAudio = FireSurgeOfLightCues

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function discipline.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.DisciplineSpells]]
	runtime.RefreshClassLookupData(lookup, lookupLogic, prevState)
	RefreshBuffFlag("$surgeOfLight", disciplineTracker.buffs.surgeOfLight, lookup, lookupLogic, activeVars)
	BarText:RefreshNumber("$surgeOfLightStacksMax", spells.surgeOfLight.maxStacks, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshNumber("$harshDisciplineMaxStacks", spells.harshDiscipline.maxStacks, lookup, lookupLogic, prevState, activeVars)
end
discipline.validVariables["$harshDisciplineMaxStacks"] = true


-- The Holy Words

---@class TRB.Classes.Mainline.Priest.HolyWord
---@field public key string # its spell field, and its node color's key
---@field public recharge TRB.Classes.Mainline.Priest.Recharge
---@field public endCapElement string # what Color Indicators call its End Cap
---@field public anchors string[] # its bar text anchor per charge, normalized
---@field public colors table # its own Color Indicator's colors, for the charge that is coming back
---@field public maxCharges integer # with the current talents; 0 when it isn't talented
---@field public firstNode integer? # nil while it isn't on the bar

-- In the order of the bar's nodes until the user changes it.
---@type TRB.Classes.Mainline.Priest.HolyWord[]
local holyWords = {}

---@type table<string, TRB.Classes.Mainline.Priest.HolyWord>
local holyWordsByKey = {}

-- The bar text anchors of charges the bar has no node for.
---@type table<string, boolean>
local hiddenAnchors = {}

-- The last node of each Holy Word, which has an End Cap of its own.
---@type integer[]
local lastNodes = {}
local holyWordNodeCount = 0

-- Goes up whenever the Holy Words get other nodes.
local holyWordMapVersion = 0

-- Colors that indicators give the Holy Words bar, and the Lightweaver bar with its next empty node's background.
local holyWordsColors, lightweaverColors = {}, {}

for _, name in ipairs({ "Serenity", "Sanctify", "Chastise" }) do
	local key = "holyWord" .. name
	local word = {
		key = key,
		recharge = AddRecharge(holyTracker, key, true, { "hw" .. name, string.lower(name), key }, { "Time", "Charges" }),
		endCapElement = "endCap" .. name,
		anchors = { "HolyWord" .. name .. "1", "HolyWord" .. name .. "2" },
		colors = {},
		maxCharges = 0,
	}
	holyWords[#holyWords + 1], holyWordsByKey[key] = word, word
	for _, anchor in ipairs(word.anchors) do
		hiddenAnchors[anchor] = true
	end
end

---How many charges a Holy Word has with the current talents; 0 when it isn't talented.
---@param key string
---@return integer
local function GetHolyWordMaxCharges(key)
	local spells, talents = holy.cache.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], holy.cache.talents
	if not talents:IsTalentActive(spells[key]) or (key == "holyWordSanctify" and talents:IsTalentActive(spells.ultimateSerenity)) then
		return 0
	end
	return key ~= "holyWordChastise" and talents:IsTalentActive(spells.miracleWorker) and 2 or 1
end

local holyWordsBarType = TRB.Classes.BarTypeRegistry:GetInstance():Get("holyWords")

---Gives each Holy Word that is turned on and talented its nodes, in the user's order.
---@return boolean isChanged
local function MapHolyWords()
	local colorSettings = TRB.Data.settings.priest.holy.colors.bars.holyWords
	local nodeCount, isChanged = 0, false
	for _, key in ipairs(holyWordsBarType:GetOrderedNodeKeys(colorSettings)) do
		local word, maxCharges, firstNode = holyWordsByKey[key], GetHolyWordMaxCharges(key), nil
		if maxCharges > 0 and colorSettings.nodeColors[key].enabled then
			firstNode = nodeCount + 1
			nodeCount = nodeCount + maxCharges
		end
		if word.maxCharges ~= maxCharges or word.firstNode ~= firstNode then
			word.maxCharges, word.firstNode = maxCharges, firstNode
			isChanged = true
		end
	end
	if not isChanged then
		return false
	end
	holyWordNodeCount, holyWordMapVersion = nodeCount, holyWordMapVersion + 1
	wipe(lastNodes)
	for _, word in ipairs(holyWords) do
		for i, anchor in ipairs(word.anchors) do
			hiddenAnchors[anchor] = word.firstNode == nil or i > word.maxCharges
			if not hiddenAnchors[anchor] then
				holy.anchorNodes[anchor].node = word.firstNode + i - 1
			end
		end
		if word.firstNode ~= nil then
			lastNodes[#lastNodes + 1] = word.firstNode + word.maxCharges - 1
		end
	end
	table.sort(lastNodes)
	return true
end

---Bar text is anchored to the Holy Words' nodes before the first bar update.
function holy.OnBarsBuilding()
	MapHolyWords()
end

function holy.CheckClassCharacter()
	-- A specialization that is turned on after login has its bars already, so nothing is built then.
	TRB.Frames.barGroups.holyWords.endCapSegmentEnds = lastNodes
	if not MapHolyWords() then
		return
	end
	-- A talent change lays nothing out by itself.
	if holyWordNodeCount > 0 and holyWordNodeCount ~= TRB.Frames.barGroups.holyWords:GetNodeCount() then
		runtime.LayOutBars()
	end
	BarText:CreateBarTextFrames()
	TRB.Functions.BarVisibility:MarkDirty()
	TRB.Data.lookupDirty = true
end

---@param barKey string
---@return integer?
function holy.GetBarNodeCount(barKey)
	return barKey == "holyWords" and holyWordNodeCount or nil
end

---@param anchor string
---@return Frame?, boolean?, boolean?
function holy.GetClassTextFrame(anchor)
	if hiddenAnchors[anchor] then
		return nil, false, false
	end
end

---How long a Holy Word takes to come back if it started now.
---@param key string
---@return number
local function GetHolyWordDuration(key)
	local spells, talents = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], runtime.talents --[[@as TRB.Classes.Talents]]
	-- Chastise declares a cooldown; the Holy Words with charges declare their recharge as a duration.
	local duration = spells[key].cooldown or spells[key].duration
	if talents:IsTalentActive(spells.holyCelerity) then
		duration = duration + spells.holyCelerity.attributes.durationMod
	end
	if talents:IsTalentActive(spells.prophetsInsight) then
		duration = duration + spells.prophetsInsight.attributes.durationMod
	end
	return HastenDuration(duration)
end

---How much a cast takes off a Holy Word's recharge, with Apotheosis and Light of the Naaru.
---@param reduction number
---@return number
local function GetHolyWordReduction(reduction)
	local spells, talents = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], runtime.talents --[[@as TRB.Classes.Talents]]
	local modifier = holyBuffs.apotheosis.isActive and spells.apotheosis.holyWordModifier or 1
	if talents:IsTalentActive(spells.lightOfTheNaaru) then
		modifier = modifier * (1 + spells.lightOfTheNaaru.holyWordModifier * talents.talents[spells.lightOfTheNaaru.id].currentRank)
	end
	return modifier * reduction
end

---The Holy Word that a cast brings back sooner. Ultimate Serenity turns Sanctify's reductions into Serenity's.
---@param spell TRB.Classes.Mainline.Priest.HolyWordSpell
---@return TRB.Classes.Mainline.Priest.HolyWord? # nil when it isn't talented
local function GetReducedHolyWord(spell)
	local spells, talents = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], runtime.talents --[[@as TRB.Classes.Talents]]
	local key = spell.holyWordKey
	if key == "holyWordSanctify" and talents:IsTalentActive(spells.ultimateSerenity) then
		key = "holyWordSerenity"
	end
	return talents:IsTalentActive(spells[key]) and holyWordsByKey[key] or nil
end

---@param spell TRB.Classes.Mainline.Priest.HolyWordSpell # the cast or talent that reduces it
---@param factor number?
local function ReduceHolyWord(spell, factor)
	local word = GetReducedHolyWord(spell)
	if word ~= nil then
		word.recharge.cooldown:ReduceCooldown(GetHolyWordReduction(spell.holyWordReduction * (factor or 1)))
	end
end

---Where a custom threshold line of a Holy Word goes: the node that recharges within its run, the seconds into the
---recharge, and its length. Without a node it is the last one.
---@param word TRB.Classes.Mainline.Priest.HolyWord
---@return integer?, number?, number?
local function GetHolyWordRecharge(word)
	local cooldown, duration = word.recharge.cooldown, GetHolyWordDuration(word.key)
	if cooldown:IsRechargingManual() and cooldown.manualCooldownExpires ~= nil then
		local remaining = cooldown.manualCooldownExpires - GetTime()
		return cooldown.manualCharges + 1, math.max(0, math.min(duration, duration - remaining)), duration
	end
	return nil, duration, duration
end

---Packs the charges of the Holy Words drawn into one number, so any node changing state changes it.
---@return integer
local function GetHolyWordsState()
	local state = 0
	for i = 1, #holyWords do
		local word = holyWords[i]
		if word.firstNode ~= nil then
			local cooldown = word.recharge.cooldown
			local isRecharging = cooldown:IsRechargingManual() and cooldown.manualCooldownExpires ~= nil
			state = state * 128 + cooldown.manualCharges * 16 + cooldown.manualMaxCharges * 2 + (isRecharging and 1 or 0)
		end
	end
	return state
end

---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function holy.barPainters.holyWords(pass, group)
	local isHeld = Bar:IsGroupHeld(group, holyWordNodeCount, GetHolyWordsState(), holyWordMapVersion)
	local ownColors = pass.specSettings.colors.bars.holyWords
	for i = 1, #holyWords do
		local word = holyWords[i]
		local cooldown, firstNode = word.recharge.cooldown, word.firstNode
		if firstNode ~= nil then
			local charges = cooldown.manualCharges
			local isRecharging = cooldown:IsRechargingManual() and cooldown.manualCooldownExpires ~= nil
			if isHeld then
				if isRecharging then
					local index = firstNode + charges
					Bar:SetHeldNodeValue(pass.settings, nodeKeys.comboPoint[index], group:GetNode(index), cooldown:GetManualCooldownProgress(pass.currentTime), 1)
				end
			else
				for place = 1, word.maxCharges do
					local index = firstNode + place - 1
					local node = group:GetNode(index) --[[@as TRB.Classes.BarNode]]
					local value = place <= charges and 1 or 0
					local fill = holyWordsColors.bar or ownColors.nodeColors[word.key].color
					local border = holyWordsColors.border or ownColors.border.color
					local background = holyWordsColors.background or ownColors.background.color
					if place == charges + 1 then
						if isRecharging then
							value = cooldown:GetManualCooldownProgress(pass.currentTime)
						end
						fill, border, background = word.colors.bar or fill, word.colors.border or border, word.colors.background or background
					end
					Bar:SetBarNodeValue(pass.settings, nodeKeys.comboPoint[index], node, value, 1)
					Bar:PaintNode(node, "holyWordsBar", fill, border, background, word.endCapElement, holyWordsColors[word.endCapElement])
				end
			end
		end
	end
	if not isHeld then
		Bar:HoldGroup(group, holyWordNodeCount, GetHolyWordsState(), holyWordMapVersion)
	end
end

---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function holy.barPainters.lightweaver(pass, group)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]]
	local stacks, max = holyBuffs.lightweaver.applications, group.maxNodes
	if Bar:IsGroupHeld(group, max, stacks) or not runtime.talents:IsTalentActive(spells.lightweaver) then
		return
	end
	local ownColors = pass.specSettings.colors.bars.lightweaver
	for place = 1, max do
		local node = group:GetNode(place) --[[@as TRB.Classes.BarNode]]
		-- One color for all goes by the stacks.
		local colorPlace = ownColors.sameColor and place <= stacks and stacks or place
		local background = lightweaverColors.background or ownColors.background.color
		if place == stacks + 1 and lightweaverColors.nextNodeBackground ~= nil then
			background = lightweaverColors.nextNodeBackground
		end
		Bar:SetBarNodeValue(pass.settings, nodeKeys.lightweaver[place], node, place <= stacks and 1 or 0, 1)
		Bar:PaintNode(node, "lightweaverBar", lightweaverColors.bar or ownColors.nodeColors[nodeKeys.charge[colorPlace]],
			lightweaverColors.border or ownColors.border.color, background)
	end
	Bar:HoldGroup(group, max, stacks)
end

---Works out what indicators color on the Holy Words and Lightweaver bars. Some color a single node, which the shared
---resolver can't, so both bars are left out of the pass's color targets.
---@param pass TRB.Templates.BarPass
function holy.SeedClassColors(pass)
	wipe(holyWordsColors)
	wipe(lightweaverColors)
	for _, word in ipairs(holyWords) do
		wipe(word.colors)
	end
	local shared = pass.specSettings.colors.shared
	-- The highest priority writes last.
	for i = #shared.nodeOrder, 1, -1 do
		local key = shared.nodeOrder[i]
		local indicator = shared.indicatorColors[key]
		if indicator and indicator.enabled and indicator.targets and Color:IsIndicatorMet(pass.conditions, key, indicator, pass.gateState.unavailable) then
			local builtInKey = indicator.copyOf or key
			local word = holyWordsByKey[builtInKey]
			for element, isTargeted in pairs(indicator.targets.holyWordsBar or {}) do
				if isTargeted then
					-- A Holy Word's own indicator colors the charge that is coming back, except for End Caps.
					local colors = word ~= nil and string.sub(element, 1, 6) ~= "endCap" and word.colors or holyWordsColors
					colors[element] = element == "bar" and indicator or indicator.color
				end
			end
			for element, isTargeted in pairs(indicator.targets.lightweaverBar or {}) do
				if isTargeted then
					-- Benediction's background shows where the next stack goes.
					local place = builtInKey == "benediction" and element == "background" and "nextNodeBackground" or element
					lightweaverColors[place] = element == "bar" and indicator or indicator.color
				end
			end
		end
	end
	Color:SetResolvedEndCap("lightweaverBar", lightweaverColors.endCap)
end

-- The casts whose end the Holy Word indicators look ahead to.
local reducingCasts = { "flashHeal", "benediction", "prayerOfHealing", "smite", "holyFire" }

---The Holy Word that the cast under way will bring back by the time it ends.
---@param pass TRB.Templates.BarPass
---@return TRB.Classes.Mainline.Priest.HolyWord?
local function GetCompletedHolyWord(pass)
	local casting = pass.snapshotData.casting
	if casting.spellKey == nil then
		return nil
	end
	local spells, talents = pass.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], runtime.talents --[[@as TRB.Classes.Talents]]
	local spell = spells[casting.spellKey]
	local word, reduction = GetReducedHolyWord(spell), spell.holyWordReduction
	if word == nil then
		return nil
	end
	-- NOTE: This is to handle the bug of always getting Energy Cycle CDR.
	if spell == spells.benediction and talents:IsTalentActive(spells.energyCycle) and talents:IsTalentActive(spells.ultimateSerenity) then
		reduction = reduction + spells.energyCycle.holyWordReduction
	end
	local remaining = word.recharge.cooldown:GetRemainingTime(pass.currentTime)
	return remaining - GetHolyWordReduction(reduction) - (casting.endTime - pass.currentTime) <= 0 and word or nil
end

---@param pass TRB.Templates.BarPass
function holy.UpdateClassConditions(pass)
	local completed = GetCompletedHolyWord(pass)
	for i = 1, #holyWords do
		pass.conditions[holyWords[i].key] = holyWords[i] == completed
	end
end


-- Prayer of Mending. The game's count is secret in combat, but the flag that it is recharging isn't.

-- When the game's count is next read; a read in the same moment as a cast can still show the charge it spent.
---@type number?
local mendingSettleAt = nil

---Prayer of Mending's charges without Epiphany's extra one.
---@return integer
local function GetMendingMaxCharges()
	local spells = holy.cache.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]]
	return spells.prayerOfMending.attributes.maxCharges
		+ (holy.cache.talents:IsTalentActive(spells.guidingLight) and spells.guidingLight.attributes.maxChargesMod or 0)
end

---Prayer of Mending's recharge. The GCD tells the secret haste exactly but as of the last cast; the tooltip is current but rounded.
---@return number
local function GetMendingDuration()
	local spells = holy.cache.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]]
	local duration = spells.prayerOfMending.duration
	if holy.cache.talents:IsTalentActive(spells.wasteNoTime) then
		duration = duration + spells.wasteNoTime.attributes.durationMod
	end
	duration = duration * (Character:GetCurrentGCDTime(true) / 1.5)
	local stated = TRB.Functions.String:ParseTooltipRecharge(spells.prayerOfMending.id)
	-- Only a difference that rounding can't explain means the GCD is out of date.
	if stated ~= nil and stated > 0 and math.abs(duration - stated) > 10 ^ math.floor(math.log10(stated)) * 0.051 then
		duration = stated
	end
	return HastenDuration(duration)
end

---Prayer of Mending's charges as the game reports them, without Epiphany's extra one. A secret count leaves only the
---recharging flag, which the game reports above one charge.
---@param maxCharges integer # without Epiphany's
---@return integer? charges # nil when the game can't say
---@return boolean isRecharging
local function ReadMendingCharges(maxCharges)
	local spells = holy.cache.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]]
	local info = C_Spell.GetSpellCharges(spells.prayerOfMending.id)
	if info == nil then
		return nil, false
	end
	if not issecretvalue(info.currentCharges) then
		-- Epiphany raises the count and the maximum together.
		local charges = info.currentCharges - math.max(0, info.maxCharges - maxCharges)
		return math.max(0, math.min(maxCharges, charges)), info["isActive"] == true
	end
	return maxCharges > 1 and info["isActive"] == false and maxCharges or nil, info["isActive"] == true
end

---Starts Prayer of Mending's count over.
local function StartMendingCount()
	local maxCharges = GetMendingMaxCharges()
	local charges, isRecharging = ReadMendingCharges(maxCharges)
	if charges == nil and maxCharges > 1 and isRecharging then
		-- At least one charge is missing.
		charges = maxCharges - 1
	end
	mending.cooldown:InitializeManualCharges(maxCharges, charges)
end

---Raises Prayer of Mending's count to the game's when a charge event shows more. It is never lowered: a charge the
---count returned early is right again once the game's own lands.
local function SyncMendingCharges()
	local cooldown = mending.cooldown
	cooldown:SettleExpiredCharges()
	local charges = ReadMendingCharges(cooldown.manualMaxCharges)
	if charges == nil or charges <= cooldown.manualCharges then
		return
	end
	local duration = GetMendingDuration()
	while cooldown.manualCharges < charges do
		cooldown:GainCharge(duration)
	end
	TRB.Data.lookupDirty = true
end

---Reads the game's count once it has settled after a cast or a charge event.
local function ScheduleMendingSync()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]]
	mendingSettleAt = GetTime() + spells.prayerOfMending.attributes.chargeSettleDelay
end

---DIAGNOSTIC (12.2): how far the hand timer is from the moment the game reads full.
local function LogMendingFull()
	if TRB.Data.countedChargeLog == nil then
		return
	end
	local spells, cooldown = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], mending.cooldown
	local info = C_Spell.GetSpellCharges(spells.prayerOfMending.id)
	if info ~= nil and info["isActive"] == false and cooldown.manualCooldownExpires ~= nil and cooldown.manualCharges == cooldown.manualMaxCharges - 1 then
		LogProc(string.format("spec full %.2fs vs the timer", GetTime() - cooldown.manualCooldownExpires))
	end
end

-- The action button counts Epiphany's extra charge in both numbers, so bar text does too.
function mending.GetBonusCharges()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]]
	return holyBuffs.epiphany.isActive and spells.epiphany.attributes.maxChargesMod or 0
end


-- Holy's casts and procs

---@param spells TRB.Classes.Mainline.Priest.HolySpells
function holy.OnSpecLoaded(spells)
	ResetSurgeOfLight()
	runtime.OnSpecLoaded(spells)
	for _, word in ipairs(holyWords) do
		local hasTwoCharges = word.key ~= "holyWordChastise" and runtime.talents:IsTalentActive(spells.miracleWorker)
		word.recharge.cooldown:InitializeManualCharges(hasTwoCharges and 2 or 1)
	end
	StartMendingCount()
	-- Setting the limit would hold one that has run out in another specialization or behind a loading screen.
	HasRunOut(holyBuffs.apotheosis, GetTime())
	SetPauseLimit(holyBuffs.apotheosis, spells.sustainedPotency)

	holyWordsBarType.getNodeCountForKey = GetHolyWordMaxCharges
	-- Custom threshold lines measure seconds into the recharging Holy Word.
	for _, nodeConfig in ipairs(holyWordsBarType.nodeColors) do
		nodeConfig.thresholdRechargeFunc = function()
			return GetHolyWordRecharge(holyWordsByKey[nodeConfig.key])
		end
	end
end

---What a Halo gives: a longer Apotheosis, or Sustained Potency once that is over, and a sooner Holy Word.
---@param castTime number
local function ApplyHalo(castTime)
	local spells, talents = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], runtime.talents --[[@as TRB.Classes.Talents]]
	if talents:IsTalentActive(spells.sustainedPotency) then
		if holyBuffs.apotheosis.isActive then
			holyBuffs.apotheosis:AddTimeOrInitializeCustom(spells.sustainedPotency.attributes.durationMod)
		else
			holyBuffs.sustainedPotency:AddStackOrInitializeCustom(spells.sustainedPotency.duration, castTime, true)
		end
	end
	if talents:IsTalentActive(spells.voiceOfHarmony) then
		ReduceHolyWord(spells.halo)
	end
end

---@param spells TRB.Classes.Mainline.Priest.HolySpells
---@param currentTime number
local function CastApotheosis(spells, currentTime)
	local duration = spells.apotheosis.duration
	if runtime.talents:IsTalentActive(spells.eternalSanctity) then
		duration = duration + spells.eternalSanctity.attributes.durationMod
	end
	StartEmpowerment(holyBuffs, "apotheosis", duration, spells.sustainedPotency, currentTime)
	for _, word in ipairs(holyWords) do
		local cooldown = word.recharge.cooldown
		-- The free charge keeps the running timer's progress. Settling first keeps a charge that was already due.
		cooldown:SettleExpiredCharges()
		cooldown:GainCharge(cooldown:GetRemainingTime(currentTime), GetHolyWordDuration(word.key))
	end
	CreateHalos(spells, currentTime, ApplyHalo)
end

---Brings Holy Words back sooner, and counts Lightweaver, for a spell that heals or deals damage.
---@param spells TRB.Classes.Mainline.Priest.HolySpells
---@param spellId integer?
---@param currentTime number
local function CastSupportSpell(spells, spellId, currentTime)
	local talents = runtime.talents --[[@as TRB.Classes.Talents]]
	local hasEnergyCycle, hasVoiceOfHarmony = talents:IsTalentActive(spells.energyCycle), talents:IsTalentActive(spells.voiceOfHarmony)
	local hasUltimateSerenity, hasLightweaver = talents:IsTalentActive(spells.ultimateSerenity), talents:IsTalentActive(spells.lightweaver)
	if spellId == spells.flashHeal.id or spellId == spells.benediction.id then
		local isFlashHeal = spellId == spells.flashHeal.id
		-- NOTE: This is a bug. Benediction gets Energy Cycle's reduction without Surge of Light, but only with Ultimate Serenity.
		if hasEnergyCycle and ((isFlashHeal and WasCastWithSurgeOfLight()) or (not isFlashHeal and hasUltimateSerenity)) then
			ReduceHolyWord(spells.energyCycle)
		end
		if hasLightweaver then
			holyBuffs.lightweaver:AddStackOrInitializeCustom(spells.lightweaver.duration, currentTime, true, 1)
		end
		ReduceHolyWord(isFlashHeal and spells.flashHeal or spells.benediction)
	elseif spellId == spells.prayerOfHealing.id then
		if hasEnergyCycle and talents:IsTalentActive(spells.spiritwell) and WasCastWithSurgeOfLight() then
			-- NOTE: This is a bug. We gain 6sec CDR from Spiritwell + Ultimate Serenity, but it should only be 4sec.
			ReduceHolyWord(spells.energyCycle, hasUltimateSerenity and 1.5 or 1)
		end
		if hasLightweaver then
			holyBuffs.lightweaver:RemoveStack()
		end
		ReduceHolyWord(spells.prayerOfHealing)
	elseif spellId == spells.smite.id then
		ReduceHolyWord(spells.smite)
	elseif spellId == spells.holyNova.id then
		ReduceHolyWord(spells.holyNova)
	elseif spellId == spells.holyFire.id and hasVoiceOfHarmony then
		ReduceHolyWord(spells.holyFire)
	elseif spellId == spells.prayerOfMending.id and hasVoiceOfHarmony then
		ReduceHolyWord(spells.prayerOfMending)
	end
end

---@param spells TRB.Classes.Mainline.Priest.HolySpells
---@param spellId integer?
local function OnHolyCastSucceeded(spells, spellId)
	local currentTime = GetTime()
	if spellId == spells.apotheosis.id then
		CastApotheosis(spells, currentTime)
	elseif spellId == spells.prayerOfMending.id then
		-- A cast under Epiphany costs no charge, and its glow hides only after this event.
		if not holyBuffs.epiphany.isActive then
			mending.cooldown:SpendCharge(GetMendingDuration())
		end
		ScheduleMendingSync()
	else
		for _, word in ipairs(holyWords) do
			if spellId == spells[word.key].id then
				word.recharge.cooldown:SpendCharge(GetHolyWordDuration(word.key))
			end
		end
	end
	CastSupportSpell(spells, spellId, currentTime)
end

---@param event trbSpellCastType
---@param spellId integer?
function holy.OnSpellCast(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]]
	if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" then
		if event == "UNIT_SPELLCAST_START" then
			hadSurgeAtCastStart = IsSurgeOfLightUsable()
		end
		for _, key in ipairs(reducingCasts) do
			if spellId == spells[key].id and (key ~= "holyFire" or runtime.talents:IsTalentActive(spells.voiceOfHarmony)) then
				TRB.Data.snapshotData.casting.spellKey = key
			end
		end
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		OnHolyCastSucceeded(spells, spellId)
		hadSurgeAtCastStart = nil
	elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" then
		-- The next instant has no start that would overwrite a no.
		hadSurgeAtCastStart = nil
	end
end

---Starts Epiphany again. Its time runs from its last proc.
---@param spells TRB.Classes.Mainline.Priest.HolySpells
local function StartEpiphany(spells)
	holyBuffs.epiphany:InitializeCustom(spells.epiphany.duration, GetTime())
	TRB.Data.lookupDirty = true
end

---Epiphany follows Prayer of Mending's glow, the only sign of it in combat.
---@param spells TRB.Classes.Mainline.Priest.HolySpells
---@param isShown boolean
local function OnMendingGlow(spells, isShown)
	if not isShown then
		EndBuff(holyBuffs.epiphany)
		AudioCues:ResetLatch(TRB.Data.snapshotData, "epiphany")
	elseif runtime.talents:IsTalentActive(spells.epiphany) then
		StartEpiphany(spells)
		AudioCues:FireOnEvent(TRB.Data.settings.priest.holy, TRB.Data.snapshotData, "epiphany")
	end
	TRB.Data.lookupDirty = true
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---Benediction replaces Flash Heal while it is up.
---@param spells TRB.Classes.Mainline.Priest.HolySpells
---@param overrideSpellId integer?
local function OnFlashHealReplaced(spells, overrideSpellId)
	if overrideSpellId == spells.benediction.id then
		holyBuffs.benediction:AddTimeOrInitializeCustom(spells.benediction.duration, GetTime())
		AudioCues:FireOnEvent(TRB.Data.settings.priest.holy, TRB.Data.snapshotData, "benediction")
	else
		EndBuff(holyBuffs.benediction)
		AudioCues:ResetLatch(TRB.Data.snapshotData, "benediction")
	end
end

holy.events = {
	"SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "SPELL_UPDATE_USES", "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED",
	"SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES",
	"PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
}

---@param event string
---@param spellId integer
---@param otherSpellId integer? # what replaces the spell, or the one it replaces
function holy.OnEvent(event, spellId, otherSpellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]]
	-- First because it comes far more often than the rest.
	if event == "SPELL_UPDATE_COOLDOWN" then
		-- A second Epiphany shows no new glow but names the buff here. So does its end, just as its glow hides.
		if spellId == spells.epiphany.id and holyBuffs.epiphany.isActive then
			StartEpiphany(spells)
		end
	elseif event == "SPELL_UPDATE_CHARGES" then
		ScheduleMendingSync()
		LogMendingFull()
	elseif event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
		if spellId == spells.flashHeal.id then
			OnFlashHealReplaced(spells, otherSpellId)
		end
	elseif not OnPauseEvent(holyBuffs.apotheosis, event) then
		if event ~= "SPELL_UPDATE_USES" and spellId == spells.prayerOfMending.id then
			OnMendingGlow(spells, event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
		end
		OnSurgeOfLightEvent(event, spellId, otherSpellId)
	end
end

---Advances a proc that an event started, and lets its cue play again once it has run out.
---@param key string # its spell field, and its cue
---@param currentTime number
local function RefreshProc(key, currentTime)
	if HasRunOut(holyBuffs[key], currentTime) then
		AudioCues:ResetLatch(TRB.Data.snapshotData, key)
	end
end

---@param currentTime number
function holy.UpdateClassSnapshot(currentTime)
	holyTracker.recharges.angelicFeather.cooldown:Refresh(true)
	RefreshSurgeOfLight(holyBuffs.surgeOfLight)
	DetectVoidbinding(currentTime)
	holyBuffs.apotheosis:GetRemainingTime(currentTime)
	holyBuffs.sustainedPotency:GetRemainingTime(currentTime)
	-- The player's own threshold lines on its bar are drawn with the text.
	HasRunOut(holyBuffs.lightweaver, currentTime)
	for i = 1, #holyWords do
		holyWords[i].recharge.cooldown:Refresh(true)
	end
	if mendingSettleAt ~= nil and currentTime >= mendingSettleAt then
		mendingSettleAt = nil
		SyncMendingCharges()
	end
	mending.cooldown:Refresh(true)
	RefreshVoidbinding(holyBuffs.voidbinding, currentTime)
	RefreshProc("epiphany", currentTime)
	RefreshProc("benediction", currentTime)
end

local serenityCues = { { id = "holyWordSerenityCharge1", condition = false }, { id = "holyWordSerenityCharge2", condition = false } }
local sanctifyCues = { { id = "holyWordSanctifyCharge1", condition = false }, { id = "holyWordSanctifyCharge2", condition = false } }

---Fires a Holy Word's charge cues. The second charge's wins when both come back in one update.
---@param pass TRB.Templates.BarPass
---@param word TRB.Classes.Mainline.Priest.HolyWord
---@param cues { id: string, condition: boolean }[]
local function FireChargeCues(pass, word, cues)
	local charges = word.recharge.cooldown.charges
	cues[1].condition, cues[2].condition = charges >= 1, charges >= 2
	AudioCues:FireGroup(pass.specSettings, pass.snapshotData, cues)
end

---@param pass TRB.Templates.BarPass
function holy.UpdateClassAudio(pass)
	local specSettings, snapshotData, lightweaver = pass.specSettings, pass.snapshotData, holyBuffs.lightweaver
	FireSurgeOfLightCues(pass)
	AudioCues:UpdateCounter(specSettings, snapshotData, "lightweaverStacks", lightweaver.applications)
	local remaining = lightweaver.remaining
	AudioCues:Fire(specSettings, snapshotData, "lightweaverExpiring",
		lightweaver.applications > 0 and remaining > 0 and remaining < specSettings.audio.lightweaverExpiring.configuration.thresholdValue)
	AudioCues:Fire(specSettings, snapshotData, "holyWordChastiseReady", holyWordsByKey.holyWordChastise.recharge.cooldown.charges >= 1)
	FireChargeCues(pass, holyWordsByKey.holyWordSerenity, serenityCues)
	FireChargeCues(pass, holyWordsByKey.holyWordSanctify, sanctifyCues)
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function holy.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]]
	runtime.RefreshClassLookupData(lookup, lookupLogic, prevState)
	RefreshBuffFlag("$surgeOfLight", holyBuffs.surgeOfLight, lookup, lookupLogic, activeVars)
	RefreshBuffFlag("$benediction", holyBuffs.benediction, lookup, lookupLogic, activeVars)
	RefreshBuffFlag("$epiphany", holyBuffs.epiphany, lookup, lookupLogic, activeVars)
	BarText:RefreshNumber("$surgeOfLightStacksMax", spells.surgeOfLight.maxStacks, lookup, lookupLogic, prevState, activeVars)
end
holy.validVariables["$benediction"] = function() return holyBuffs.benediction.isActive end
holy.validVariables["$epiphany"] = function() return holyBuffs.epiphany.isActive end


-- Holy's diagnostics, for the /trb holywords and /trb mending commands

---@param value number?
---@return string
local function FormatSeconds(value)
	return value and string.format("%.2fs", value) or "none"
end

---Prints what is counted for each Holy Word. Nothing can verify it in combat, so it is compared with the action bars by eye.
function TRB.Functions.Class:PrintHolyWordDiagnostics()
	if ActiveTracker() ~= holyTracker then
		print("|cFFFF8800TRB Holy Words:|r Holy specialization only.")
		return
	end
	local spells, currentTime = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], GetTime()
	print("|cFF00FF00TRB Holy Words:|r manual charge tracker state")
	for _, word in ipairs(holyWords) do
		local cooldown = word.recharge.cooldown
		print(string.format("  %s: %d/%d charges | remaining %s | timer %s | recharge %s | expected %s",
			spells[word.key].name or word.key,
			cooldown.manualCharges,
			cooldown.manualMaxCharges,
			FormatSeconds(cooldown.manualCooldownExpires and (cooldown.manualCooldownExpires - currentTime)),
			FormatSeconds(cooldown.manualCooldownDuration),
			FormatSeconds(cooldown.manualRechargeDuration),
			FormatSeconds(GetHolyWordDuration(word.key))))
	end
	print(string.format("  Apotheosis %s | Voidbinding %s | Surge of Light %d",
		holyBuffs.apotheosis.isActive and "up" or "down",
		holyBuffs.voidbinding.isActive and "up" or "down",
		holyBuffs.surgeOfLight.applications))
end

---Prints what is counted for Prayer of Mending beside the game's own count, which is plain out of combat.
function TRB.Functions.Class:PrintMendingDiagnostics()
	if ActiveTracker() ~= holyTracker then
		print("|cFFFF8800TRB Mending:|r Holy specialization only.")
		return
	end
	local spells, talents, currentTime = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.HolySpells]], holy.cache.talents, GetTime()
	local cooldown, epiphany = mending.cooldown, holyBuffs.epiphany
	local game = "no charge info"
	local info = C_Spell.GetSpellCharges(spells.prayerOfMending.id)
	if info ~= nil then
		game = string.format("%s/%d%s",
			issecretvalue(info.currentCharges) and "secret" or tostring(info.currentCharges),
			info.maxCharges,
			info["isActive"] == true and " recharging" or "")
	end
	print("|cFF00FF00TRB Mending:|r Prayer of Mending tracker state")
	print(string.format("  tracked %d/%d charges | remaining %s | recharge %s | expected %s | game reads %s",
		cooldown.manualCharges,
		cooldown.manualMaxCharges,
		FormatSeconds(cooldown.manualCooldownExpires and (cooldown.manualCooldownExpires - currentTime)),
		FormatSeconds(cooldown.manualRechargeDuration),
		FormatSeconds(GetMendingDuration()),
		game))
	print(string.format("  Epiphany %s | Guiding Light %s | Waste No Time %s | Voidbinding %s",
		epiphany.isActive and string.format("up, %.2fs left", epiphany:GetRemainingTime(currentTime)) or "down",
		talents:IsTalentActive(spells.guidingLight) and "yes" or "no",
		talents:IsTalentActive(spells.wasteNoTime) and "yes" or "no",
		holyBuffs.voidbinding.isActive and "up" or "down"))
end


-- Shadow: Voidform, Void Volley, Entropic Rift, and Halo's buffs

---Keeps Void Volley to the charges it may have while Voidform is down.
local function LimitVoidVolleyCharges()
	local spells, buff = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]], shadowBuffs.voidVolley
	if buff.isActive and not shadowBuffs.voidform.isActive then
		buff.applications = math.min(buff.applications, spells.voidVolley.attributes.maxChargesOutOfVoidform)
	end
end

---@param charges integer
local function AddVoidVolleyCharges(charges)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]]
	shadowBuffs.voidVolley:AddStackOrInitializeCustom(spells.voidVolley.duration, GetTime(), true, charges)
	LimitVoidVolleyCharges()
end

---Refreshes Voidform, whose end comes with no event and changes Void Volley's charges. A cast asks too, since the last bar
---update may not have seen the end yet.
---@param currentTime number
local function RefreshVoidform(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]]
	shadowBuffs.voidform:GetRemainingTime(currentTime)
	local hasRunOut = wasVoidformUp and not shadowBuffs.voidform.isActive
	wasVoidformUp = shadowBuffs.voidform.isActive
	if hasRunOut then
		TRB.Data.lookupDirty = true
		if runtime.talents:IsTalentActive(spells.crushingVoid) then
			AddVoidVolleyCharges(spells.voidVolley.attributes.crushingVoidCharges)
		else
			LimitVoidVolleyCharges()
		end
	end
end

---@param spells TRB.Classes.Mainline.Priest.ShadowSpells
function shadow.OnSpecLoaded(spells)
	runtime.OnSpecLoaded(spells)
	local currentTime = GetTime()
	-- Voidform's end can add to Void Volley's charges, so old ones have to be gone by then.
	shadowBuffs.voidVolley:GetRemainingTime(currentTime)
	-- Setting the limit would hold one that has run out in another specialization or behind a loading screen.
	RefreshVoidform(currentTime)
	SetPauseLimit(shadowBuffs.voidform, spells.sustainedPotency)
	wasVoidformUp = shadowBuffs.voidform.isActive
end

---What a Halo gives. Manifested Power's Mind Flay: Insanity isn't here, since it arrives as a count event of its own.
---@param castTime number
local function ApplyShadowHalo(castTime)
	local spells, talents = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]], runtime.talents --[[@as TRB.Classes.Talents]]
	if talents:IsTalentActive(spells.sustainedPotency) then
		RefreshVoidform(GetTime())
		if shadowBuffs.voidform.isActive then
			shadowBuffs.voidform:AddTimeOrInitializeCustom(spells.sustainedPotency.attributes.durationMod)
		else
			shadowBuffs.sustainedPotency:AddStackOrInitializeCustom(spells.sustainedPotency.duration, castTime, true)
		end
	end
	if talents:IsTalentActive(spells.resonantEnergy) then
		shadowBuffs.resonantEnergy:AddStackOrInitializeCustom(spells.resonantEnergy.duration, castTime, true)
	end
end

---@param spells TRB.Classes.Mainline.Priest.ShadowSpells
---@param currentTime number
local function CastVoidform(spells, currentTime)
	StartEmpowerment(shadowBuffs, "voidform", spells.voidform.duration, spells.sustainedPotency, currentTime)
	wasVoidformUp = true
	shadowBuffs.voidform.attributes.swmCasts = 0
	AddVoidVolleyCharges(spells.voidVolley.attributes.voidformCharges)
	CreateHalos(spells, currentTime, ApplyShadowHalo)
end

---@param spells TRB.Classes.Mainline.Priest.ShadowSpells
---@param currentTime number
local function CastShadowWordMadness(spells, currentTime)
	local talents, voidform = runtime.talents --[[@as TRB.Classes.Talents]], shadowBuffs.voidform
	if talents:IsTalentActive(spells.screamsOfTheVoid) then
		shadowBuffs.screamsOfTheVoid:AddTimeOrInitializeCustom(spells.screamsOfTheVoid.duration, currentTime)
	end
	RefreshVoidform(currentTime)
	local extensions = voidform.attributes.swmCasts or 0
	if voidform.isActive and talents:IsTalentActive(spells.ancientMadness) and extensions < spells.ancientMadness.attributes.maxCasts then
		voidform:AddTimeOrInitializeCustom(spells.ancientMadness.attributes.durationMod)
		voidform.attributes.swmCasts = extensions + 1
	end
end

---How often Void Blast can still extend the Entropic Rift that is up.
---@return integer
local function GetRiftExtensions()
	local rift = shadowBuffs.entropicRift
	return rift.isActive and rift.attributes.extensionsRemaining or 0
end

---@param spells TRB.Classes.Mainline.Priest.ShadowSpells
---@param currentTime number
local function CastVoidBlast(spells, currentTime)
	local rift = shadowBuffs.entropicRift
	rift:GetRemainingTime(currentTime)
	local extensions = GetRiftExtensions()
	if extensions > 0 then
		rift:AddTimeOrInitializeCustom(spells.darkeningHorizon.duration, currentTime)
		rift.attributes.extensionsRemaining = extensions - 1
	end
end

-- The spells with a cast time that generate Insanity.
local insanityCasts = { "mindBlast", "vampiricTouch", "voidform", "mindgames", "voidBlast" }

---@param spells TRB.Classes.Mainline.Priest.ShadowSpells
---@param spellId integer?
local function SnapshotInsanityCast(spells, spellId)
	for _, key in ipairs(insanityCasts) do
		local spell, talents = spells[key] --[[@as TRB.Classes.SpellBase]], runtime.talents --[[@as TRB.Classes.Talents]]
		if spellId == spell.id then
			local insanity = spell.resource
			if key == "voidBlast" and talents:IsTalentActive(spells.voidInfusion) then
				insanity = insanity + spells.voidInfusion.attributes.resourceMod
			elseif key == "voidform" and talents:IsTalentActive(spells.halo) then
				-- The Halo it creates generates Insanity of its own.
				insanity = insanity + spells.halo.resource
			end
			TRB.Data.snapshotData.casting:SnapshotKnownSpell(spell, insanity)
			return
		end
	end
end

---@param spells TRB.Classes.Mainline.Priest.ShadowSpells
---@param spellId integer?
local function SnapshotInsanityChannel(spells, spellId)
	local casting, talents = TRB.Data.snapshotData.casting --[[@as TRB.Classes.SnapshotCasting]], runtime.talents --[[@as TRB.Classes.Talents]]
	if spellId == spells.mindFlay.id then
		local modifier = talents:IsTalentActive(spells.surgeOfInsanity) and spells.surgeOfInsanity.attributes.resourceMod or 1
		casting:SnapshotKnownSpell(spells.mindFlay, spells.mindFlay.resource * modifier)
		-- Mind Flay: Insanity would have replaced this channel, so its buff can't be up.
		if shadowBuffs.mindFlayInsanity.isActive then
			shadowBuffs.mindFlayInsanity:Reset()
		end
	elseif spellId == spells.mindFlayInsanity.castId then
		casting:SnapshotKnownSpell(spells.mindFlayInsanity, spells.mindFlayInsanity.resource)
		casting.spellId = spellId
		local buff, currentTime = shadowBuffs.mindFlayInsanity, GetTime()
		buff:ArmProcSpend(currentTime)
		LogProc("mfi channel", buff.procSpendArmed == currentTime and "arms a spend" or "finds no stack to spend")
	elseif spellId == spells.voidTorrent.id then
		casting:SnapshotKnownSpell(spells.voidTorrent, spells.voidTorrent.resource)
		shadowBuffs.entropicRift:InitializeCustom(spells.entropicRift.duration, GetTime())
		shadowBuffs.entropicRift.attributes.extensionsRemaining = talents:IsTalentActive(spells.darkeningHorizon) and spells.darkeningHorizon.attributes.maxExtensions or 0
	end
end

---@param event trbSpellCastType
---@param spellId integer?
function shadow.OnSpellCast(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]]
	if event == "UNIT_SPELLCAST_START" then
		SnapshotInsanityCast(spells, spellId)
	elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
		SnapshotInsanityChannel(spells, spellId)
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		local currentTime = GetTime()
		if spellId == spells.voidform.id then
			CastVoidform(spells, currentTime)
		elseif spellId == spells.voidVolley.castId then
			shadowBuffs.voidVolley:RemoveStack()
		elseif spellId == spells.shadowWordMadness.castId then
			CastShadowWordMadness(spells, currentTime)
		elseif spellId == spells.tentacleSlam.castId and TRB.Functions.Item:HasSetBonus(spells.midnightSeason2SetKey, 4) then
			AddVoidVolleyCharges(spells.voidVolley.attributes.tentacleSlamCharges)
		elseif spellId == spells.voidBlast.id then
			CastVoidBlast(spells, currentTime)
		end
	end
end

shadow.events = {
	"SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "SPELL_UPDATE_USES",
	"PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
}

---Mind Flay: Insanity is counted from the count event of Mind Flay's button. Empowered Surges grants its stacks at random.
---@param event string
---@param spellId integer
---@param baseSpellId integer?
function shadow.OnEvent(event, spellId, baseSpellId)
	if OnPauseEvent(shadowBuffs.voidform, event) then
		return
	end
	local spells, buff = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]], shadowBuffs.mindFlayInsanity
	if event == "SPELL_UPDATE_USES" then
		-- The event names the button by either spell.
		if LogUses(spellId, baseSpellId) and (spellId == spells.mindFlayInsanity.castId or spellId == spells.mindFlay.id) then
			LogProc("mfi counts a", buff:HandleProcChargeEvent(), "to", GetStacks(buff))
			TRB.Data.lookupDirty = true
			TRB.Functions.Class:TriggerResourceBarUpdates()
		end
		return
	end
	local isShown = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
	LogProc(isShown and "glow show" or "glow hide", spellId)
	if spellId == spells.mindBlast.id then
		TRB.Data.snapshotData.attributes.shadowyInsightActive = isShown
	elseif spellId == spells.mindFlay.id then
		-- It glows while any stack is up, which tells a full loss from a spent stack.
		buff:SetProcOverlay(isShown)
	end
end

---@param currentTime number
function shadow.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]]
	shadowTracker.recharges.angelicFeather.cooldown:Refresh(true)
	local mindFlayInsanity = shadowBuffs.mindFlayInsanity
	local outcome = mindFlayInsanity:RefreshProcCharges(currentTime)
	if outcome ~= nil then
		TRB.Data.lookupDirty = true
		LogProc("mfi settles with a", outcome, "to", GetStacks(mindFlayInsanity))
	end
	shadowBuffs.sustainedPotency:GetRemainingTime(currentTime)
	shadowBuffs.resonantEnergy:GetRemainingTime(currentTime)
	shadowBuffs.voidVolley:GetRemainingTime(currentTime)
	shadowBuffs.mindDevourer:GetRemainingTime(currentTime)
	-- Its extensions can be the only bar text in use, and they have no timer of their own.
	HasRunOut(shadowBuffs.entropicRift, currentTime)
	RefreshVoidform(currentTime)
	-- IsFree only updates on a cost read, which the threshold line skips when hidden or turned off.
	spells.shadowWordMadness:GetPrimaryResourceCost()
end

---@return boolean
local function IsShadowWordMadnessUsable()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]]
	return spells.shadowWordMadness:IsFree() or spells.shadowWordMadness:IsUsable()
end
shadow.IsFlashing = IsShadowWordMadnessUsable
shadow.IsOverThreshold = IsShadowWordMadnessUsable

---@param pass TRB.Templates.BarPass
function shadow.UpdateClassConditions(pass)
	local spells, conditions, resonantEnergy = pass.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]], pass.conditions, shadowBuffs.resonantEnergy
	conditions.instantMindBlast = pass.snapshotData.attributes.shadowyInsightActive
	conditions.mindDevourer = spells.shadowWordMadness:IsFree()
	conditions.resonantEnergy = resonantEnergy.isActive and resonantEnergy.applications >= pass.specSettings.stacks.resonantEnergy.min
	conditions.shadowWordMadnessUsable = IsShadowWordMadnessUsable()
end

-- A free Shadow Word: Madness outranks one that can merely be cast.
local shadowWordMadnessCues = { { id = "dpReady", condition = false }, { id = "mdProc", condition = false } }

---@param pass TRB.Templates.BarPass
function shadow.UpdateClassAudio(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]]
	shadowWordMadnessCues[1].condition = IsShadowWordMadnessUsable()
	shadowWordMadnessCues[2].condition = spells.shadowWordMadness:IsFree()
	AudioCues:FireGroup(pass.specSettings, pass.snapshotData, shadowWordMadnessCues)
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function shadow.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	runtime.RefreshClassLookupData(lookup, lookupLogic, prevState)
	BarText:RefreshNumber("$entropicRiftExtensionsRemaining", GetRiftExtensions(), lookup, lookupLogic, prevState, activeVars)
	if not activeVars or activeVars["$shadowWordMadnessUsable"] then
		lookup["$shadowWordMadnessUsable"], lookupLogic["$shadowWordMadnessUsable"] = "", IsShadowWordMadnessUsable()
	end
end
shadow.validVariables["$shadowWordMadnessUsable"] = IsShadowWordMadnessUsable
shadow.validVariables["$entropicRiftExtensionsRemaining"] = function() return GetRiftExtensions() > 0 end


-- Settings

-- Bar text that specializations gained over time: the migration that marks it as added, and where it comes from.
local addedBarText = {
	{ spec = "holy", key = "holyWordBarTextSeeded", loader = "HolyLoadHolyWordBarTextSettings" },
	{ spec = "holy", key = "lightweaverBarTextSeeded", loader = "HolyLoadLightweaverBarTextSettings" },
	{ spec = "discipline", key = "powerWordBarTextSeeded", loader = "DisciplineLoadPowerWordBarTextSettings" },
	{ spec = "discipline", key = "angelicFeatherBarTextSeeded", loader = "LoadAngelicFeatherBarTextSettings" },
	{ spec = "holy", key = "angelicFeatherBarTextSeeded", loader = "LoadAngelicFeatherBarTextSettings" },
	{ spec = "shadow", key = "angelicFeatherBarTextSeeded", loader = "LoadAngelicFeatherBarTextSettings" },
}

---Adds bar text a specialization gained to the lists of existing users, once each.
---@param settings table
function runtime.OnSettingsLoaded(settings)
	for _, added in ipairs(addedBarText) do
		TRB.Functions.Settings:SeedBarText(settings.priest[added.spec].displayText, added.key, TRB.Options.Priest[added.loader])
	end
end
