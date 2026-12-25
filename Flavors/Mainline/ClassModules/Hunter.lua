local _, TRB = ...
if TRB.Data.character.classId ~= 3 then --Only do this if we're on a Hunter!
	return
end

-- Hunter runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\HunterClasses.lua;
-- the casts that generate Focus or start a buff and Raptor Swipe's override are tracked here.
local runtime = TRB.Templates.Runtime:Install("hunter")
local beastMastery, marksmanship, survival = runtime.specs.beastMastery, runtime.specs.marksmanship, runtime.specs.survival

---Snapshots the Focus a cast generates or else its cost, for the casting overlay and $casting.
---@param spell TRB.Classes.SpellBase
---@param bonus number? # more Focus than the spell itself generates
local function SnapshotCast(spell, bonus)
	local casting = TRB.Data.snapshotData.casting --[[@as TRB.Classes.SnapshotCasting]]
	local generated = (spell.resource or 0) + (bonus or 0)
	casting.startTime = GetTime()
	casting.resourceRaw = generated > 0 and generated or casting:ReadCastCost(spell)
	casting.resourceFinal = casting.resourceRaw
	casting.spellId = spell.id
	casting.icon = spell.icon
end

---Snapshots the pet spells every specialization casts.
---@param spells TRB.Classes.Mainline.Hunter.HunterBaseSpells
---@param spellId integer?
local function SnapshotPetCast(spells, spellId)
	if spellId == spells.scareBeast.id then
		SnapshotCast(spells.scareBeast)
	elseif spellId == spells.revivePet.id then
		SnapshotCast(spells.revivePet)
	end
end

---Starts a buff's timer from the cast that grants it.
---@param spell TRB.Classes.SpellBase
---@param duration number?
local function StartBuff(spell, duration)
	TRB.Data.snapshotData.snapshots[spell.id].buff:InitializeCustom(duration or spell.duration, GetTime())
end

---How long a burst cooldown's buff lasts, with the Sentinel talent that extends it.
---@param spell TRB.Classes.SpellBase
---@param cantMissWontMiss TRB.Classes.SpellBase
---@return number
local function GetBurstDuration(spell, cantMissWontMiss)
	if runtime.talents:IsTalentActive(cantMissWontMiss) then
		return spell.duration + cantMissWontMiss.duration
	end
	return spell.duration
end


-- Beast Mastery

---@param event trbSpellCastType
---@param spellId integer?
function beastMastery.OnSpellCast(event, spellId)
	if event == "UNIT_SPELLCAST_START" then
		SnapshotPetCast(TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]], spellId)
	end
end

---@param spellId integer?
function beastMastery.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]
	if spellId == spells.bestialWrath.castId then
		StartBuff(spells.bestialWrath)
	elseif spellId == spells.wildThrash.castId then
		StartBuff(spells.beastCleave)
	end
end

---@param currentTime number
function beastMastery.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]
	TRB.Data.snapshotData.snapshots[spells.beastCleave.id].buff:GetRemainingTime(currentTime)
end

---@param pass TRB.Templates.BarPass
---@return boolean?
function beastMastery.IsFlashing(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]
	return spells.bestialWrath:IsUsable()
end


-- Marksmanship

---Snapshots the Focus the rest of a Rapid Fire channel generates, which Trueshot raises.
---@param currentTime number
local function SnapshotRapidFire(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local casting = snapshotData.casting
	local timePerShot = (casting.endTime - casting.startTime) / (spells.rapidFire.attributes.shots - 1)
	local shotsRemaining = math.ceil((casting.endTime - currentTime) / timePerShot)
	casting.resourceRaw = math.max(shotsRemaining * spells.rapidFire.resource, 0)
	casting.resourceFinal = casting.resourceRaw
	if snapshotData.snapshots[spells.trueshot.id].buff.isActive then
		casting.resourceFinal = casting.resourceRaw * spells.trueshot.attributes.resourcePercent
	end
end

---@param event trbSpellCastType
---@param spellId integer?
function marksmanship.OnSpellCast(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
	if event == "UNIT_SPELLCAST_START" then
		if spellId == spells.aimedShot.id then
			SnapshotCast(spells.aimedShot)
		elseif spellId == spells.steadyShot.id then
			SnapshotCast(spells.steadyShot, runtime.talents:IsTalentActive(spells.invigoratingPulse) and spells.invigoratingPulse.attributes.resourceMod or nil)
		else
			SnapshotPetCast(spells, spellId)
		end
	elseif event == "UNIT_SPELLCAST_CHANNEL_START" and spellId == spells.rapidFire.id then
		local casting = TRB.Data.snapshotData.casting --[[@as TRB.Classes.SnapshotCasting]]
		local _, _, _, startTimeMs, endTimeMs = UnitChannelInfo("player")
		casting.spellId = spells.rapidFire.id
		casting.icon = spells.rapidFire.icon
		casting.startTime = startTimeMs / 1000
		casting.endTime = endTimeMs / 1000
		SnapshotRapidFire(GetTime())
	end
end

---@param spellId integer?
function marksmanship.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
	if spellId == spells.trueshot.castId then
		StartBuff(spells.trueshot, GetBurstDuration(spells.trueshot, spells.cantMissWontMiss))
	end
	if (spellId == spells.trueshot.castId or spellId == spells.volley.id) and runtime.talents:IsTalentActive(spells.doubleTap) then
		StartBuff(spells.doubleTap)
	elseif spellId == spells.rapidFire.id or spellId == spells.aimedShot.id then
		-- Both spend Double Tap. The castbar has already read the buff by now: its channel-start
		-- bridge runs ahead of this handler (see Functions/SpellCast.lua).
		TRB.Data.snapshotData.snapshots[spells.doubleTap.id].buff:Reset()
	end
end

---@param currentTime number
function marksmanship.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	snapshotData.snapshots[spells.doubleTap.id].buff:GetRemainingTime(currentTime)

	if snapshotData.casting.spellId == spells.rapidFire.id then
		local previousFinal = snapshotData.casting.resourceFinal
		SnapshotRapidFire(currentTime)
		-- The count drops with time, not on an event.
		if snapshotData.casting.resourceFinal ~= previousFinal then
			TRB.Data.lookupDirty = true
		end
	end
end


-- Survival

---@param event trbSpellCastType
---@param spellId integer?
function survival.OnSpellCast(event, spellId)
	if event == "UNIT_SPELLCAST_START" then
		SnapshotPetCast(TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]], spellId)
	end
end

---@param spellId integer?
function survival.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
	if spellId == spells.takedown.id then
		StartBuff(spells.takedown, GetBurstDuration(spells.takedown, spells.cantMissWontMiss))
	end
end

---@param currentTime number
function survival.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
	TRB.Data.snapshotData.snapshots[spells.tipOfTheSpear.id].buff:GetRemainingTime(currentTime)
end

-- Raptor Swipe takes Raptor Strike's place for a while; only one of their threshold lines shows at a time.
survival.events = { "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }

---@param event string
---@param spellId integer
---@param overrideSpellId integer?
function survival.OnEvent(event, spellId, overrideSpellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
	if spellId == spells.raptorStrike.id then
		TRB.Data.snapshotData.attributes.raptorStrikeOverride = overrideSpellId == spells.raptorSwipe.id
	end
end

function TRB.Functions.Class:ResetProcsOnDeath()
	local snapshotData = TRB.Data.snapshotData
	if snapshotData and snapshotData.attributes then
		snapshotData.attributes.raptorStrikeOverride = false
	end
end
