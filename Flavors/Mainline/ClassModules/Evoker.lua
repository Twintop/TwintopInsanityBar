local _, TRB = ...
if TRB.Data.character.classId ~= 13 then --Only do this if we're on an Evoker!
	return
end

local AudioCues = TRB.Functions.AudioCues
local Bar = TRB.Functions.Bar
local CooldownManager = TRB.Functions.CooldownManager
local nodeKeys = Bar.nodeKeys

-- Evoker runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\EvokerClasses.lua;
-- Essence regeneration, Essence Burst, Dragonrage, and Ebon Might are tracked here.
local runtime = TRB.Templates.Runtime:Install("evoker")
local devastation, preservation, augmentation = runtime.specs.devastation, runtime.specs.preservation, runtime.specs.augmentation


-- Essence

local ESSENCE = Enum.PowerType.Essence

-- The regeneration rate is secret, so it is learned from the times the count went up.
local essenceTiming = {
	duration = 5.0, -- seconds per Essence; unhasted until one has been seen
	mostRecent = nil,
	previousEssence = nil,
	previousPartial = 0,
	partialCarry = 0,
}

---Learns how long an Essence takes, and works out how far along the next one is.
local function UpdateEssenceTiming()
	local currentTime, attributes = GetTime(), TRB.Data.snapshotData.attributes
	local essence = attributes.resource2 or 0
	local partial = UnitPartialPower("player", ESSENCE) or 0
	local previousEssence = essenceTiming.previousEssence
	if previousEssence == nil then
		essenceTiming.mostRecent = currentTime
	elseif essence > previousEssence then
		essenceTiming.duration = currentTime - essenceTiming.mostRecent
		essenceTiming.mostRecent = currentTime
		essenceTiming.partialCarry = 0
	elseif essence < previousEssence then
		-- Spending restarts the partial power at 0, but not the regeneration it stood for.
		essenceTiming.partialCarry = essenceTiming.previousPartial
		if previousEssence == (TRB.Data.character.maxResource2 or 5) then
			-- Nothing regenerated at the maximum, so the next Essence starts now.
			essenceTiming.mostRecent = currentTime
		end
	end
	essenceTiming.previousEssence = essence
	essenceTiming.previousPartial = partial
	attributes.essencePartial = math.min(partial + essenceTiming.partialCarry, 1000)
end

---Whether Essence is regenerating.
---@return boolean
local function IsRegenerating()
	local essence, maxEssence = TRB.Data.snapshotData.attributes.resource2, TRB.Data.character.maxResource2
	return essence ~= nil and maxEssence ~= nil and essence < maxEssence
end
runtime.HasClassTimers = IsRegenerating

---@param var string
---@return boolean
function runtime.IsValidClassVariable(var)
	return var == "$essenceRegenTime" and IsRegenerating()
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function runtime.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	-- The Essence bar draws from this too, so it runs whether or not the text shows it.
	UpdateEssenceTiming()
	if activeVars and not activeVars["$essenceRegenTime"] then
		return
	end
	local regenTime = 0
	if IsRegenerating() then
		local untilNext = (1 - TRB.Data.snapshotData.attributes.essencePartial / 1000) * essenceTiming.duration
		regenTime = math.max(untilNext - (TRB.Data.character.latency or 0), 0)
	end
	lookupLogic["$essenceRegenTime"] = regenTime
	if TRB.Functions.BarText.LookupChanged(prevState, "$essenceRegenTime", regenTime) then
		lookup["$essenceRegenTime"] = TRB.Functions.BarText:TimerPrecision(regenTime)
	end
end

---Draws the Essence bar, whose next node fills up as Essence regenerates.
---@param pass TRB.Templates.BarPass
---@param essence integer
function runtime.PaintSecondary(pass, essence)
	local group, maxEssence = pass.barGroups.secondary, TRB.Data.character.maxResource2
	local partial = 0
	if essence < maxEssence then
		partial = pass.snapshotData.attributes.essencePartial or UnitPartialPower("player", ESSENCE)
	end
	local isFilling = partial > 0 and partial < 1000
	if Bar:IsGroupHeld(group, maxEssence, essence, isFilling) then
		if essence < maxEssence then
			Bar:SetHeldNodeValue(pass.settings, nodeKeys.essence[essence + 1], group:GetNode(essence + 1), partial, 1000)
		end
		return
	end

	local colors, ownColors = pass.colors.essences, pass.specSettings.colors.comboPoints
	local isFillClaimed, sameColor = pass.claimed.essences.bar, pass.specSettings.comboPoints.sameColor
	for x = 1, maxEssence do
		local value, fill = 0, colors.bar
		-- The place its color goes by: one color for all goes by the count, else each node by its own.
		local place = nil
		if x <= essence then
			value, place = 1000, sameColor and essence or x
		elseif x == essence + 1 then
			value, place = partial, isFilling and x or nil
		end
		if place ~= nil and not isFillClaimed then
			if x > essence and ownColors.regenerating.enabled then
				fill = ownColors.regenerating
			elseif place == maxEssence - 1 then
				fill = ownColors.penultimate
			elseif place == maxEssence then
				fill = ownColors.final
			end
		end
		local node = group:GetNode(x)
		if node then
			Bar:SetBarNodeValue(pass.settings, nodeKeys.essence[x], node, value, 1000)
			Bar:PaintNode(node, "essences", fill, colors.border, colors.background)
		end
	end
	Bar:HoldGroup(group, maxEssence, essence, isFilling)
end


-- Essence Burst, which every specialization has under a buff id of its own

---@return TRB.Classes.SnapshotBuff buff
---@return integer spellId
local function GetEssenceBurst()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells|TRB.Classes.Mainline.Evoker.PreservationSpells|TRB.Classes.Mainline.Evoker.AugmentationSpells]]
	return TRB.Data.snapshotData.snapshots[spells.essenceBurst.id].buff, spells.essenceBurst.id
end

runtime.events = { "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE" }

---@param event string
---@param spellId integer
function runtime.OnEvent(event, spellId)
	local essenceBurst, essenceBurstId = GetEssenceBurst()
	if spellId ~= essenceBurstId then
		return
	end
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	if event == "SPELL_ACTIVATION_OVERLAY_SHOW" then
		-- Left to the cue's own latch: the Cooldown Manager may have shown the same proc a tick earlier.
		AudioCues:FireOnEvent(TRB.Data.settings.evoker[TRB.Data.character.specName], snapshotData, "essenceBurst")
		essenceBurst:InitializeCustomSimple(true)
	else
		essenceBurst:Reset()
		AudioCues:ResetLatch(snapshotData, "essenceBurst")
	end
	TRB.Data.lookupDirty = true
end

local function UpdateEssenceBurst()
	local essenceBurst, essenceBurstId = GetEssenceBurst()
	if CooldownManager:RefreshProcBuff(essenceBurst, essenceBurstId) then
		AudioCues:ResetLatch(TRB.Data.snapshotData, "essenceBurst")
	end
end
runtime.UpdateClassSnapshot = UpdateEssenceBurst

function TRB.Functions.Class:ResetProcsOnDeath()
	if TRB.Data.spellsData.spells ~= nil then
		GetEssenceBurst():Reset()
	end
end


-- Devastation

devastation.castCostEvents = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true }

---@param spellId integer?
function devastation.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]
	if spellId == spells.dragonrage.id then
		local currentTime, buff = GetTime(), TRB.Data.snapshotData.snapshots[spells.dragonrage.id].buff
		buff:InitializeCustom(spells.dragonrage.duration, currentTime)
		buff.attributes.empoweredCasts = 0
		-- Animosity rebases the buff's duration on each extension; the bar scales against the whole buff.
		buff.attributes.startTime = currentTime
	end
end

---Animosity extends Dragonrage by less with each empowered cast.
---@param event trbSpellCastType
---@param spellId integer?
---@param isComplete boolean?
function devastation.OnSpellCast(event, spellId, isComplete)
	if event ~= "UNIT_SPELLCAST_EMPOWER_STOP" or not isComplete then
		return
	end
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]
	local fireBreath, eternitySurge, animosity = spells.fireBreath, spells.eternitySurge, spells.animosity
	local buff = TRB.Data.snapshotData.snapshots[spells.dragonrage.id].buff
	if buff.isActive and runtime.talents:IsTalentActive(animosity)
		and (spellId == fireBreath.id or spellId == fireBreath.attributes.id2 or spellId == eternitySurge.id or spellId == eternitySurge.talentId) then
		local casts = buff.attributes.empoweredCasts or 0
		buff:AddTimeOrInitializeCustom(animosity.attributes.durationPerCastMod ^ casts * animosity.attributes.durationMod, GetTime())
		buff.attributes.empoweredCasts = casts + 1
	end
end

---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function devastation.barPainters.dragonrage(pass, group)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]
	local node, colors = group:GetNode(1), pass.colors.dragonrageBar
	if node == nil then
		return
	end
	Bar:PaintNode(node, "dragonrageBar", colors.bar, colors.border, colors.background)
	local buff = pass.snapshots[spells.dragonrage.id].buff
	-- Read ahead of the start time, which a buff that ran out drops.
	local remaining = buff:GetRemainingTime(pass.currentTime)
	local startTime = buff.attributes.startTime
	if buff.isActive and startTime ~= nil then
		node:SetMinMax(0, buff.endTime - startTime)
		node:SetValue(remaining)
	else
		node:SetMinMax(0, 1)
		node:SetValue(0)
	end
end


-- Preservation

preservation.castCostEvents = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_DELAYED = true, UNIT_SPELLCAST_EMPOWER_START = true }


-- Augmentation

augmentation.castCostEvents = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_EMPOWER_START = true }

---@param event trbSpellCastType
function augmentation.OnSpellCast(event)
	if not augmentation.castCostEvents[event] then
		TRB.Data.snapshotData.casting:Reset()
	end
end

-- The spell id the Cooldown Manager tracks Ebon Might under, its buff's or its talent's; nil while it doesn't.
local ebonMightTrackedId = nil

function augmentation.UpdateClassSnapshot()
	UpdateEssenceBurst()
	-- Mastery scales Ebon Might and Sands of Time extends it, so only the live aura has its timing.
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.AugmentationSpells]]
	local ebonMight, source = spells.ebonMight, CooldownManager.SourceGroup.BUFF
	ebonMightTrackedId = CooldownManager:ResolveTrackedSpellId(source, ebonMight.id, ebonMight.talentId)
	local isUp = ebonMightTrackedId ~= nil and CooldownManager:IsLive(ebonMightTrackedId, source)
	CooldownManager:RefreshTrackedBuff(TRB.Data.snapshotData.snapshots[ebonMight.id].buff, ebonMightTrackedId, isUp)
end

---@param pass TRB.Templates.BarPass
function augmentation.UpdateClassConditions(pass)
	TRB.Functions.Color:MarkIndicatorUnavailable(pass.gateState, "ebonMight", ebonMightTrackedId == nil)
end

---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function augmentation.barPainters.ebonMight(pass, group)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Evoker.AugmentationSpells]]
	local ebonMight, node, colors = spells.ebonMight, group:GetNode(1), pass.colors.ebonMight
	if node == nil then
		return
	end
	Bar:PaintNode(node, "ebonMight", colors.bar, colors.border, colors.background)
	CooldownManager:DrawBuffTime(node, pass.snapshots[ebonMight.id].buff, ebonMightTrackedId, ebonMight.id, ebonMight.talentId)
end
