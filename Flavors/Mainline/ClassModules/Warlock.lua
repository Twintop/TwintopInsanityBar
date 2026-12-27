local _, TRB = ...
if TRB.Data.character.classId ~= 9 then --Only do this if we're on a Warlock!
	return
end

local AudioCues = TRB.Functions.AudioCues
local Bar = TRB.Functions.Bar
local BarText = TRB.Functions.BarText
local Color = TRB.Functions.Color
local CooldownManager = TRB.Functions.CooldownManager
local nodeKeys = Bar.nodeKeys

-- Warlock runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\WarlockClasses.lua;
-- the Soul Shards a cast costs or generates, and the buffs that glows or the Cooldown Manager show, are tracked here.
local runtime = TRB.Templates.Runtime:Install("warlock")
local affliction, demonology, destruction = runtime.specs.affliction, runtime.specs.demonology, runtime.specs.destruction


-- Soul Shards of the cast under way

runtime.castCostEvents = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_DELAYED = true }
affliction.castCostEvents = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_DELAYED = true, UNIT_SPELLCAST_CHANNEL_START = true }

---Reads the Soul Shards of a specialization's casts, in fragments for Destruction.
---@param spec TRB.Templates.SpecRuntime
---@param adjust fun(spells: TRB.Classes.SpecializationSpellsBase, spellId: integer?, amount: number): number, number? # what the cast's own amount, negative for a cost, becomes with the character's talents, and how much of a cost is refunded
local function TrackCastShards(spec, adjust)
	local costEvents = spec.castCostEvents --[[@as table<trbSpellCastType, boolean>]]
	---@param event trbSpellCastType
	function spec.OnSpellCast(event)
		if not costEvents[event] then
			return
		end
		local casting, spells = TRB.Data.snapshotData.casting, TRB.Data.spellsData.spells
		local spellId, amount, refund = casting.spellId, 0, nil
		for _, spell in pairs(spells) do
			if spell.id == spellId then
				amount = spell.resource or amount
			end
		end
		amount, refund = adjust(spells, spellId, amount)
		casting.resource2Casting, casting.resource2Spending = math.max(amount, 0), math.min(amount, 0)
		casting.resource2Refunding = refund or 0
	end
end

---@param spells TRB.Classes.Mainline.Warlock.AfflictionSpells
TrackCastShards(affliction, function(spells, spellId, amount)
	if spellId == spells.darkHarvest.id and runtime.talents:IsTalentActive(spells.shadowOfDeath) then
		return spells.shadowOfDeath.resource
	end
	return amount
end)

local DOMINION_OF_ARGUS_RANKS = 4

---How many ranks of Dominion of Argus are learned. It has a talent for each step of them.
---@param spells TRB.Classes.Mainline.Warlock.DemonologySpells
---@return integer
local function GetDominionOfArgusRanks(spells)
	if runtime.talents:IsTalentActive(spells.dominionOfArgus3) then
		return DOMINION_OF_ARGUS_RANKS
	end
	local talents, ranks = runtime.talents.talents, 0
	for _, spell in ipairs({ spells.dominionOfArgus, spells.dominionOfArgus2 }) do
		local talent = talents[spell.talentId]
		if talent ~= nil and talent:IsActive() then
			ranks = ranks + talent.currentRank
		end
	end
	return ranks
end

---The Soul Shards Dominion of Argus gives back for a Hand of Gul'dan or Ruination.
---@param spells TRB.Classes.Mainline.Warlock.DemonologySpells
---@return integer
local function GetDominionOfArgusRefund(spells)
	if TRB.Data.snapshotData.snapshots[spells.dominionOfArgus.id].buff.isActive and GetDominionOfArgusRanks(spells) >= DOMINION_OF_ARGUS_RANKS then
		return spells.dominionOfArgus.attributes.resourceMod
	end
	return 0
end

---@param spells TRB.Classes.Mainline.Warlock.DemonologySpells
TrackCastShards(demonology, function(spells, spellId, amount)
	if spellId == spells.ruination.id then
		return GetDominionOfArgusRefund(spells)
	elseif spellId == spells.handOfGuldan.id then
		local refund = GetDominionOfArgusRefund(spells)
		return amount + refund, refund
	elseif spellId == spells.callDreadstalkers.id and runtime.talents:IsTalentActive(spells.demonicCalling) then
		return amount + spells.demonicCalling.attributes.resourceMod
	elseif spellId == spells.summonDemonicTyrant.id and runtime.talents:IsTalentActive(spells.shadowOfDeath) then
		return spells.shadowOfDeath.resource
	end
	return amount
end)

---@param spells TRB.Classes.Mainline.Warlock.DestructionSpells
TrackCastShards(destruction, function(spells, spellId, amount)
	if spellId == spells.incinerate.id and runtime.talents:IsTalentActive(spells.diabolicEmbers) then
		return amount + spells.diabolicEmbers.attributes.resourceMod
	end
	return amount
end)


-- Soul Shards bar

local FRAGMENTS_PER_SHARD = 10

---Draws the Soul Shards bar, with what the cast under way changes over it.
---@param pass TRB.Templates.BarPass
---@param hasFragments boolean # draws fragments, which casts then count in too, instead of whole Soul Shards
local function PaintSoulShards(pass, hasFragments)
	local group, max, casting = pass.barGroups.secondary, TRB.Data.character.maxResource2, pass.snapshotData.casting
	local shards = pass.snapshotData.attributes.resource2Modified / FRAGMENTS_PER_SHARD
	local gain, cost, refund = casting.resource2Casting, casting.resource2Spending, casting.resource2Refunding
	if Bar:IsGroupHeld(group, max, shards, gain, cost, refund) then
		return
	end
	local settings, colors, ownColors = pass.settings, pass.colors.soulShardsBar, pass.specSettings.colors.comboPoints
	local isFillClaimed, sameColor = pass.claimed.soulShardsBar.bar, pass.specSettings.comboPoints.sameColor
	local overlayColors, overlayTexture = settings.colors.comboPoints, settings.textures.comboPointsCastingBar

	local whole = math.floor(shards)
	-- A specialization without fragments can still have some for a moment, and one shard mustn't span two nodes then.
	local from = hasFragments and shards or whole
	local change = (gain + cost) / (hasFragments and FRAGMENTS_PER_SHARD or 1)
	local low, high = math.min(from, from + change), math.max(from, from + change)
	-- The last shard of the full cost survives the cast.
	local refundPlace = refund > 0 and from + change or nil
	local countFill = Bar:GetPlaceFill(ownColors, whole, max) or colors.bar

	for x = 1, max do
		local value, fill = 0, colors.bar
		if x <= whole then
			value = 1
			if not isFillClaimed then
				fill = sameColor and countFill or Bar:GetPlaceFill(ownColors, x, max) or fill
			end
		elseif hasFragments and x == whole + 1 and shards > whole then
			value = shards - whole
			if not isFillClaimed then
				fill = ownColors.regenerating.enabled and ownColors.regenerating or Bar:GetPlaceFill(ownColors, x, max) or fill
			end
		end

		local overlay, spendingColors = 0, overlayColors.spending
		if x == refundPlace then
			overlay = -refund
			if overlayColors.refunding.enabled then
				spendingColors = overlayColors.refunding
			end
		elseif low < x and high > x - 1 then
			overlay = math.min(high, x) - math.max(low, x - 1)
			if change < 0 then
				overlay = -overlay
			end
		end

		local node = group:GetNode(x) --[[@as TRB.Classes.BarNode]]
		Bar:SetBarNodeValue(settings, nodeKeys.comboPoint[x], node, value, 1)
		Bar:PaintNode(node, "soulShardsBar", fill, colors.border, colors.background)
		if overlay ~= 0 or node:GetOverlaySlot("casting") ~= nil then
			Bar:UpdateCastingResourceOverlay(node, pass.snapshotData, settings, overlay, 1, overlayColors.casting, spendingColors, overlayTexture)
		end
	end
	Bar:HoldGroup(group, max, shards, gain, cost, refund)
end

---@param pass TRB.Templates.BarPass
function runtime.PaintSecondary(pass)
	PaintSoulShards(pass, false)
end

---@param pass TRB.Templates.BarPass
function destruction.PaintSecondary(pass)
	PaintSoulShards(pass, true)
end


-- Soul Shards text

local CASTING_VARIABLES = { "$castingFragments", "$castingShards", "$castingSoulShards" }
local TOTAL_VARIABLES = { "$soulShardsPlusCasting", "$comboPointsPlusCasting" }

---What the cast under way changes, in the units its specialization casts in.
---@return number
local function GetCastingChange()
	local casting = TRB.Data.snapshotData.casting
	return casting.resource2Casting + casting.resource2Spending
end

---@param var string
---@return boolean
local function IsCastingShards(var)
	return (TRB.Data.lookupLogic[var] or 0) ~= 0
end

for _, spec in pairs(runtime.specs) do
	for _, variable in ipairs(CASTING_VARIABLES) do
		spec.validVariables[variable] = IsCastingShards
	end
	for _, variable in ipairs(TOTAL_VARIABLES) do
		spec.validVariables[variable] = true
	end
end

---Refreshes what the cast under way changes, and the Soul Shards it leaves.
---@param spec TRB.Templates.SpecRuntime
---@param change number # in Soul Shards
---@param total number
---@param totalFormat string
---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
local function RefreshCastingLookupData(spec, change, total, totalFormat, lookup, lookupLogic, prevState, activeVars)
	local textColors = spec.cache.settings.colors.text
	BarText:RefreshColoredNumber(CASTING_VARIABLES, change, "%.1f", "casting", textColors, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshColoredNumber(TOTAL_VARIABLES, total, totalFormat, "casting", textColors, lookup, lookupLogic, prevState, activeVars)
end

---@param spec TRB.Templates.SpecRuntime # one that casts in whole Soul Shards
---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
local function RefreshShardLookupData(spec, lookup, lookupLogic, prevState, activeVars)
	local change = GetCastingChange()
	RefreshCastingLookupData(spec, change, TRB.Data.snapshotData.attributes.resource2 + change, "%.0f", lookup, lookupLogic, prevState, activeVars)
end

-- Conditions written for these two compare the mana percent as 0 to 100; Affliction's as 0 to 1.
demonology.percentLogicCurve = CurveConstants.ScaleTo100
destruction.percentLogicCurve = CurveConstants.ScaleTo100


-- Procs that light up a button

-- Each proc by the button that glows for it, as spell fields.
local glowingButtons = {
	unstableAffliction = "shardInstability",
	demonbolt = "demonicCore",
	shadowBolt = "infernalBolt",
	incinerate = "infernalBolt",
	ruination = "ruination",
}

runtime.events = { "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" }

---@param event string
---@param spellId integer
function runtime.OnEvent(event, spellId)
	local spells, snapshotData = TRB.Data.spellsData.spells, TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local hasEnded = event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE"
	for buttonKey, procKey in pairs(glowingButtons) do
		local button, proc = spells[buttonKey], spells[procKey]
		if button ~= nil and button.id == spellId then
			local buff = snapshotData.snapshots[proc.id].buff
			if hasEnded then
				buff:Reset()
				AudioCues:ResetLatch(snapshotData, procKey)
			else
				local settings = TRB.Data.settings.warlock[TRB.Data.character.specName]
				if proc.attributes.simpleBuff ~= nil then
					-- Left to the cue's own latch: the Cooldown Manager may have shown the same proc a tick earlier.
					AudioCues:FireOnEvent(settings, snapshotData, procKey)
					buff:InitializeCustomSimple(true)
				else
					if not buff.isActive then
						-- It can have run out without the glow ending.
						AudioCues:ResetLatch(snapshotData, procKey)
						AudioCues:FireOnEvent(settings, snapshotData, procKey)
					end
					buff:InitializeCustom(proc.duration, GetTime())
				end
			end
		end
	end
	if hasEnded then
		TRB.Data.lookupDirty = true
	end
end

---Counts down Infernal Bolt and Ruination, which Demonology and Destruction share.
---@param currentTime number
local function UpdateDiabolistProcs(currentTime)
	local spells, snapshots = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warlock.DemonologySpells|TRB.Classes.Mainline.Warlock.DestructionSpells]], TRB.Data.snapshotData.snapshots
	snapshots[spells.infernalBolt.id].buff:GetRemainingTime(currentTime)
	snapshots[spells.ruination.id].buff:GetRemainingTime(currentTime)
end


-- Affliction

function affliction.UpdateClassSnapshot()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warlock.AfflictionSpells]]
	local shardInstability = spells.shardInstability
	CooldownManager:RefreshProcBuff(TRB.Data.snapshotData.snapshots[shardInstability.id].buff, shardInstability.buffId, shardInstability.id)
end

affliction.validVariables["$shardInstabilityMaxStacks"] = true

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function affliction.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warlock.AfflictionSpells]]
	RefreshShardLookupData(affliction, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshNumber("$shardInstabilityMaxStacks", spells.shardInstability.maxStacks, lookup, lookupLogic, prevState, activeVars)
end


-- Demonology

---A Diabolist buff, which only the Cooldown Manager sees. Not one of the snapshots, which Custom Bars offer to the user.
---@class TRB.Classes.Mainline.Warlock.DiabolistBuff
---@field public key string # its spell field
---@field public timeVariable string
---@field public iconVariable string
---@field public buff TRB.Classes.SnapshotBuff # made with the spec cache

---@diagnostic disable-next-line: missing-fields
local demonicArt = { key = "demonicArt", timeVariable = "$demonicArtTime", iconVariable = "#demonicArt" } --[[@as TRB.Classes.Mainline.Warlock.DiabolistBuff]]
---@diagnostic disable-next-line: missing-fields
local diabolicRitual = { key = "diabolicRitual", timeVariable = "$diabolicRitualTime", iconVariable = "#diabolicRitual" } --[[@as TRB.Classes.Mainline.Warlock.DiabolistBuff]]
local diabolistBuffs = { demonicArt, diabolicRitual }

---@param _ TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.Warlock.DemonologySpells
function demonology.InitializeCache(_, spells)
	for _, entry in ipairs(diabolistBuffs) do
		entry.buff = TRB.Classes.Snapshot:New(spells[entry.key]).buff
	end
end

---@param spellId integer?
function demonology.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warlock.DemonologySpells]]
	local dominionOfArgus, ranks = spells.dominionOfArgus, GetDominionOfArgusRanks(spells)
	if spellId ~= spells.summonDemonicTyrant.id or ranks == 0 then
		return
	end
	-- The second and third ranks each make it last longer.
	local longerRanks = math.min(ranks - 1, 2)
	local duration = dominionOfArgus.duration + longerRanks * dominionOfArgus.attributes.durationMod
	TRB.Data.snapshotData.snapshots[dominionOfArgus.id].buff:InitializeCustom(duration, GetTime(), true)
end

---@param currentTime number
function demonology.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warlock.DemonologySpells]]
	local snapshotData, demonicCore = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]], spells.demonicCore
	snapshotData.snapshots[spells.dominionOfArgus.id].buff:GetRemainingTime(currentTime)
	UpdateDiabolistProcs(currentTime)
	for i = 1, #diabolistBuffs do
		local entry = diabolistBuffs[i]
		CooldownManager:RefreshLiveBuff(entry.buff, unpack(spells[entry.key].attributes.buffIds))
	end
	if CooldownManager:RefreshProcBuff(snapshotData.snapshots[demonicCore.id].buff, demonicCore.id) then
		-- The next proc has to be heard, even when the glow stayed on.
		AudioCues:ResetLatch(snapshotData, "demonicCore")
	end
end

---@param pass TRB.Templates.BarPass
function demonology.UpdateClassConditions(pass)
	pass.conditions.demonicArt = demonicArt.buff.isActive
	Color:MarkIndicatorUnavailable(pass.gateState, "demonicArt", demonicArt.buff.customProperties.trackedId == nil)
end

---@param pass TRB.Templates.BarPass
function demonology.UpdateClassAudio(pass)
	AudioCues:Fire(pass.specSettings, pass.snapshotData, "demonicArt", demonicArt.buff.isActive)
end

---@return boolean
function demonology.HasClassTimers()
	return demonicArt.buff.isActive or diabolicRitual.buff.isActive
end

demonology.validVariables["$demonicCoreMaxStacks"] = true
for _, entry in ipairs(diabolistBuffs) do
	demonology.validVariables[entry.timeVariable] = function()
		local properties = entry.buff.customProperties
		return entry.buff.isActive and (properties.remaining ~= nil or properties.remainingText ~= nil)
	end
end

---The icon of the demon a Diabolist buff is for, or the talent's while the buff is down, as the Cooldown Manager shows it.
---@param entry TRB.Classes.Mainline.Warlock.DiabolistBuff
---@param spells TRB.Classes.Mainline.Warlock.DemonologySpells
---@return string # secret in combat
local function GetDiabolistIcon(entry, spells)
	if entry.buff.isActive then
		local icon = CooldownManager:ReadFormatted(entry.buff.customProperties.trackedId, CooldownManager.Signal.ICON, "|T%d:0|t", CooldownManager.SourceGroup.BUFF)
		if icon ~= nil then
			return icon
		end
	end
	return spells.diabolicRitual.icon
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function demonology.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warlock.DemonologySpells]]
	RefreshShardLookupData(demonology, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshNumber("$demonicCoreMaxStacks", spells.demonicCore.maxStacks, lookup, lookupLogic, prevState, activeVars)
	for i = 1, #diabolistBuffs do
		local entry = diabolistBuffs[i]
		if not activeVars or activeVars[entry.timeVariable] then
			BarText:RefreshTrackedTime(entry.timeVariable, entry.buff, entry.buff.customProperties.trackedId ~= nil, lookup, lookupLogic, prevState)
		end
		if not activeVars or activeVars[entry.iconVariable] then
			lookup[entry.iconVariable] = GetDiabolistIcon(entry, spells)
		end
	end
end


-- Destruction

destruction.UpdateClassSnapshot = UpdateDiabolistProcs

---The Soul Shards sounds go by tenths, as their sliders do.
---@param snapshotData TRB.Classes.SnapshotData
---@return number
function destruction.GetCounterValue(snapshotData)
	return snapshotData.attributes.resource2Modified / FRAGMENTS_PER_SHARD
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function destruction.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local fragments, change = TRB.Data.snapshotData.attributes.resource2Modified, GetCastingChange()
	if not activeVars or activeVars["$soulShards"] or activeVars["$comboPoints"] then
		-- Always with the fragments, which the template's whole count lacks.
		local shards = fragments / FRAGMENTS_PER_SHARD
		local text = string.format("%.1f", shards)
		lookupLogic["$soulShards"], lookupLogic["$comboPoints"] = shards, shards
		lookup["$soulShards"], lookup["$comboPoints"] = text, text
	end
	RefreshCastingLookupData(destruction, change / FRAGMENTS_PER_SHARD, (fragments + change) / FRAGMENTS_PER_SHARD, "%.1f", lookup, lookupLogic, prevState, activeVars)
end
