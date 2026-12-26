local _, TRB = ...
if TRB.Data.character.classId ~= 4 then --Only do this if we're on a Rogue!
	return
end

local AudioCues = TRB.Functions.AudioCues
local BarText = TRB.Functions.BarText

-- Rogue runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\RogueClasses.lua;
-- the buffs that count as stealth, Coup de Grace's override, and Roll the Bones' outcomes are tracked here.
local runtime = TRB.Templates.Runtime:Install("rogue")
local assassination, outlaw, subtlety = runtime.specs.assassination, runtime.specs.outlaw, runtime.specs.subtlety


-- Combo Points and stealth

---@param ownColors table
---@param place integer
---@param max integer
---@return table?
function runtime.GetNodeFill(ownColors, place, max)
	local five = ownColors.fiveComboPoints
	-- Without its override, the fifth yields to the last two.
	if place == 5 and (five.override or place < max - 1) then
		return five
	elseif place == max - 1 then
		return ownColors.penultimate
	elseif place == max then
		return ownColors.final
	end
	return nil
end

---@param pass TRB.Templates.BarPass
---@return boolean
function runtime.HasStealthBuff(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Rogue.RogueBaseSpells]]
	return pass.snapshots[spells.subterfuge.id].buff.isActive
end

---@param pass TRB.Templates.BarPass
---@return boolean
function subtlety.HasStealthBuff(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]
	return runtime.HasStealthBuff(pass) or pass.snapshots[spells.shadowDance.id].buff.isActive
end

---Whether any threshold ability can be cast, even one whose line is turned off.
---@return boolean
local function IsAnyAbilityUsable()
	for _, spell in ipairs(TRB.Data.cache.thresholdSpells--[=[@as TRB.Classes.SpellThreshold[]]=]) do
		local talent = runtime.talents.talents[spell.id]
		if (spell.baseline or (talent ~= nil and talent:IsActive())) and spell:IsUsable() then
			return true
		end
	end
	return false
end
assassination.IsOverThreshold = IsAnyAbilityUsable
subtlety.IsOverThreshold = IsAnyAbilityUsable

---@param spells TRB.Classes.Mainline.Rogue.AssassinationSpells
function assassination.OnSpecLoaded(spells)
	spells.shiv:ResetPrimaryResourceCost()
end


-- Coup de Grace, which takes the place of Outlaw's Dispatch or Subtlety's Eviscerate for a while

---@param finisher TRB.Classes.SpellBase
---@param coupDeGrace TRB.Classes.SpellBase
---@param spellId integer
---@param overrideSpellId integer?
local function UpdateCoupDeGrace(finisher, coupDeGrace, spellId, overrideSpellId)
	if spellId == finisher.id then
		TRB.Data.snapshotData.attributes.coupDeGraceActive = overrideSpellId == coupDeGrace.id
	end
end

subtlety.events = { "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }

---@param event string
---@param spellId integer
---@param overrideSpellId integer?
function subtlety.OnEvent(event, spellId, overrideSpellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]
	UpdateCoupDeGrace(spells.eviscerate, spells.coupDeGrace, spellId, overrideSpellId)
end


-- Roll the Bones

-- Its outcomes and their audio cues, lowest first.
local outcomeCues = {
	{ id = "oneOfAKind", condition = false },
	{ id = "doubleTrouble", condition = false },
	{ id = "tripleThreat", condition = false },
	{ id = "jackpot", condition = false },
}

-- The outcome's SPELL_UPDATE_COOLDOWN and Roll the Bones' cast land in the same frame in either order.
local roll = { castTime = nil, outcome = nil, outcomeTime = nil, cueTime = nil }

---Keeps the outcome that is up, and what the threshold lines and Color Indicators read of it.
---@param outcome TRB.Classes.SpellBase?
local function SetOutcome(outcome)
	local spells = outlaw.cache.spellsData.spells --[[@as TRB.Classes.Mainline.Rogue.OutlawSpells]]
	local attributes = outlaw.cache.snapshotData.attributes
	local bonus = outcome ~= nil and outcome.attributes.restlessBladesBonus or 0
	if bonus > 0 and outlaw.cache.talents:IsTalentActive(spells.dragonBoneDice) then
		bonus = bonus + spells.dragonBoneDice.attributes.restlessBladesBonus
	end
	attributes.rollTheBonesOutcome = outcome
	attributes.rollTheBonesLevel = outcome ~= nil and outcome.attributes.outcomeLevel or 0
	attributes.restlessBladesSecondsPerComboPoint = spells.restlessBlades.attributes.cooldownReductionPerComboPoint * (1 + bonus)
	for _, entry in ipairs(outcomeCues) do
		outlaw.pass.conditions[entry.id] = spells[entry.id] == outcome
	end
	TRB.Data.lookupDirty = true
end

---Plays the highest cue that matches a roll; one set to "or higher" also matches every outcome above its own.
---@param outcome TRB.Classes.SpellBase
local function PlayOutcomeCue(outcome)
	local currentTime = GetTime()
	-- The outcome's event can repeat within the frame of its cast.
	if roll.cueTime == currentTime then
		return
	end
	roll.cueTime = currentTime
	local spells = outlaw.cache.spellsData.spells --[[@as TRB.Classes.Mainline.Rogue.OutlawSpells]]
	local specSettings, snapshotData = TRB.Data.settings.rogue.outlaw, outlaw.cache.snapshotData
	local level = outcome.attributes.outcomeLevel
	for _, entry in ipairs(outcomeCues) do
		local cue, cueLevel = specSettings.audio[entry.id], spells[entry.id].attributes.outcomeLevel
		entry.condition = level == cueLevel
			or (level > cueLevel and cue ~= nil and cue.configuration ~= nil and cue.configuration.orHigher == true)
		-- Every roll is its own crossing, a reroll onto the same outcome included.
		AudioCues:ResetLatch(snapshotData, entry.id)
	end
	AudioCues:FireGroup(specSettings, snapshotData, outcomeCues)
end

---Starts the rolled outcome's timer and ends the others'.
---@param outcome TRB.Classes.SpellBase? # nil ends them all
local function ApplyOutcome(outcome)
	local spells, snapshots = outlaw.cache.spellsData.spells, outlaw.cache.snapshotData.snapshots
	for _, entry in ipairs(outcomeCues) do
		local spell = spells[entry.id] --[[@as TRB.Classes.SpellBase]]
		if spell == outcome then
			snapshots[spell.id].buff:InitializeCustom(spell.duration)
		else
			snapshots[spell.id].buff:Reset()
		end
	end
	SetOutcome(outcome)
	if outcome ~= nil then
		PlayOutcomeCue(outcome)
	end
end

---The outcome a spell id names.
---@param spellId integer?
---@return TRB.Classes.SpellBase?
local function FindOutcome(spellId)
	local spells = outlaw.cache.spellsData.spells
	for _, entry in ipairs(outcomeCues) do
		if spells[entry.id].id == spellId then
			return spells[entry.id]
		end
	end
	return nil
end

outlaw.events = {
	"COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", "SPELL_UPDATE_COOLDOWN",
	-- What removes an outcome.
	"ENCOUNTER_END", "CHALLENGE_MODE_START", "TRAIT_CONFIG_UPDATED",
}

---@param event string
---@param spellId integer?
---@param overrideSpellId integer?
function outlaw.OnEvent(event, spellId, overrideSpellId)
	if event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Rogue.OutlawSpells]]
		UpdateCoupDeGrace(spells.dispatch, spells.coupDeGrace, spellId --[[@as integer]], overrideSpellId)
		return
	end

	local outcome = nil
	if event == "SPELL_UPDATE_COOLDOWN" then
		outcome = FindOutcome(spellId)
		if outcome == nil then
			return
		end
		local currentTime = GetTime()
		if roll.castTime ~= currentTime then
			roll.outcome, roll.outcomeTime = outcome, currentTime
			return
		end
	elseif event == "ENCOUNTER_END" and select(2, IsInInstance()) ~= "raid" then
		return
	end
	ApplyOutcome(outcome)
	TRB.Functions.Class:TriggerResourceBarUpdates()
end

---@param spellId integer?
function outlaw.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Rogue.OutlawSpells]]
	if spellId == spells.rollTheBones.id then
		roll.castTime = GetTime()
		if roll.outcomeTime == roll.castTime then
			ApplyOutcome(roll.outcome)
		end
		roll.outcome, roll.outcomeTime = nil, nil
	elseif spellId == spells.keepItRolling.id then
		local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
		local outcome = snapshotData.attributes.rollTheBonesOutcome --[[@as TRB.Classes.SpellBase?]]
		local buff = outcome ~= nil and snapshotData.snapshots[outcome.id].buff or nil
		if buff ~= nil and buff:GetRemainingTime() > 0 then
			buff:AddTimeOrInitializeCustom(spells.keepItRolling.duration)
		end
	end
end

---@param currentTime number
function outlaw.UpdateClassSnapshot(currentTime)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local outcome = snapshotData.attributes.rollTheBonesOutcome --[[@as TRB.Classes.SpellBase?]]
	-- Nothing fires at its natural end.
	if outcome ~= nil and snapshotData.snapshots[outcome.id].buff:GetRemainingTime(currentTime) <= 0 then
		SetOutcome(nil)
	end
end

---@param pass TRB.Templates.BarPass
function outlaw.UpdateClassConditions(pass)
	local outcome = pass.snapshotData.attributes.rollTheBonesOutcome --[[@as TRB.Classes.SpellBase?]]
	pass.conditions.rollTheBonesEnd = outcome ~= nil
		and pass.snapshots[outcome.id].buff.remaining <= TRB.Functions.Character:GetEndOfWindow(pass.specSettings.endOf.rollTheBones)
end

---Whether an outcome is up.
---@return boolean
local function HasOutcome()
	return TRB.Data.snapshotData.attributes.rollTheBonesOutcome ~= nil
end

for _, variable in ipairs({ "$rtbBuffTime", "$rtbBuffName", "$rtbBuffLevel" }) do
	outlaw.validVariables[variable] = HasOutcome
end

---@return boolean
function outlaw.HasClassTimers()
	local activeVars = TRB.Data.activeVariables
	return HasOutcome() and (not activeVars or activeVars["$rtbBuffTime"] == true)
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function outlaw.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local outcome, level = snapshotData.attributes.rollTheBonesOutcome --[[@as TRB.Classes.SpellBase?]], snapshotData.attributes.rollTheBonesLevel
	lookup["$rtbBuffName"] = outcome ~= nil and outcome.name or ""
	lookup["#rtbBuff"] = outcome ~= nil and outcome.icon or ""
	lookupLogic["$rtbBuffLevel"], lookup["$rtbBuffLevel"] = level, level
	if not activeVars or activeVars["$rtbBuffTime"] then
		local remaining = outcome ~= nil and snapshotData.snapshots[outcome.id].buff.remaining or 0
		lookupLogic["$rtbBuffTime"] = remaining
		if BarText.LookupChanged(prevState, "$rtbBuffTime", remaining) then
			lookup["$rtbBuffTime"] = BarText:TimerPrecision(remaining)
		end
	end
end

function TRB.Functions.Class:ResetProcsOnDeath()
	TRB.Data.snapshotData.attributes.coupDeGraceActive = false
	if TRB.Data.character.specId == outlaw.spec.entry.specId then
		ApplyOutcome(nil)
	end
end
