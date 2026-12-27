local _, TRB = ...
if TRB.Data.character.classId ~= 2 then --Only do this if we're on a Paladin!
	return
end

local AudioCues = TRB.Functions.AudioCues
local Bar = TRB.Functions.Bar
local nodeKeys = Bar.nodeKeys

-- Paladin runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\PaladinClasses.lua;
-- Divine Purpose, Infusion of Light, Avenging Wrath, and the Holy Power a cast generates or refunds are tracked here.
local runtime = TRB.Templates.Runtime:Install("paladin")
local holy, protection, retribution = runtime.specs.holy, runtime.specs.protection, runtime.specs.retribution


-- Holy Power

---Draws the Holy Power bar.
---@param pass TRB.Templates.BarPass
---@param holyPower integer
---@param incoming integer # what the cast under way generates, drawn after the filled nodes
---@param refunded integer # what the next spender gives back, drawn over the last filled nodes
local function PaintHolyPower(pass, holyPower, incoming, refunded)
	local group, maxHolyPower = pass.barGroups.secondary, TRB.Data.character.maxResource2
	if Bar:IsGroupHeld(group, maxHolyPower, holyPower, incoming, refunded) then
		return
	end
	local colors, ownColors = pass.colors.holyPowerBar, pass.specSettings.colors.comboPoints
	local isFillClaimed, sameColor = pass.claimed.holyPowerBar.bar, pass.specSettings.comboPoints.sameColor
	local overlayColors, overlayTexture = pass.settings.colors.comboPoints, pass.settings.textures.comboPointsCastingBar
	for x = 1, maxHolyPower do
		local value, fill, overlay = 0, colors.bar, 0
		if x <= holyPower then
			value = 1
			if not isFillClaimed then
				fill = Bar:GetPlaceFill(ownColors, sameColor and holyPower or x, maxHolyPower) or fill
			end
			if x > holyPower - refunded then
				overlay = -1
			end
		elseif x <= holyPower + incoming then
			overlay = 1
		end
		local node = group:GetNode(x)
		if node then
			Bar:SetBarNodeValue(pass.settings, nodeKeys.comboPoint[x], node, value, 1)
			Bar:PaintNode(node, "holyPowerBar", fill, colors.border, colors.background)
			Bar:UpdateCastingResourceOverlay(node, pass.snapshotData, pass.settings, overlay, 1, overlayColors.casting, overlayColors.refunding, overlayTexture)
		end
	end
	Bar:HoldGroup(group, maxHolyPower, holyPower, incoming, refunded)
end


-- Divine Purpose, which every specialization has. No event names the proc in combat and it lights no button, but only
-- it waives the Holy Power that Shield of the Righteous costs.

---Whether a spell's Holy Power cost is waived right now.
---@param spellId integer
---@return boolean? # nil when the spell has no Holy Power cost, or the cost can't be read
local function IsHolyPowerCostFree(spellId)
	local costs = C_Spell.GetSpellPowerCost(spellId)
	if costs == nil or issecrettable(costs) then
		return nil
	end

	local free = nil
	for i = 1, #costs do
		local cost = costs[i]
		-- A cost tied to a talent the player lacks is never paid.
		if cost.type == Enum.PowerType.HolyPower and (cost.requiredAuraID == 0 or cost.hasRequiredAura) then
			if issecretvalue(cost.cost) then
				return nil
			end
			if cost.cost > 0 then
				return false
			end
			free = true
		end
	end
	return free
end

---@return TRB.Classes.SnapshotBuff buff
---@return TRB.Classes.Mainline.Paladin.HolySpells|TRB.Classes.Mainline.Paladin.ProtectionSpells|TRB.Classes.Mainline.Paladin.RetributionSpells spells
local function GetDivinePurpose()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells|TRB.Classes.Mainline.Paladin.ProtectionSpells|TRB.Classes.Mainline.Paladin.RetributionSpells]]
	return TRB.Data.snapshotData.snapshots[spells.divinePurpose.id].buff, spells
end

---Whether the character has a talent that grants the proc.
---@param spells TRB.Classes.SpecializationSpellsBase
---@return boolean
local function HasDivinePurpose(spells)
	local active = runtime.specs[TRB.Data.character.specName]
	for _, key in ipairs(active ~= nil and active.gates.divinePurpose or {}) do
		if spells[key] ~= nil and runtime.talents:IsTalentActive(spells[key]) then
			return true
		end
	end
	return false
end

---Every player aura change re-reads the cost, for lack of an event of its own.
function TRB.Functions.Class:OnPlayerUnitAura()
	if not TRB.Data.specSupported or runtime.talents == nil then
		return
	end
	local buff, spells = GetDivinePurpose()
	if not buff.isActive and not HasDivinePurpose(spells) then
		return
	end
	local isUp = IsHolyPowerCostFree(spells.shieldOfTheRighteous.id)
	if isUp == nil or isUp == buff.isActive then
		return
	end
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	if isUp then
		AudioCues:FireOnEvent(TRB.Data.settings.paladin[TRB.Data.character.specName], snapshotData, "divinePurpose")
		-- Timed from the spell definition: the aura is secret, and a proc found here is taken as new.
		buff:InitializeCustom(spells.divinePurpose.duration, GetTime())
	else
		buff:Reset()
		AudioCues:ResetLatch(snapshotData, "divinePurpose")
	end
	TRB.Data.lookupDirty = true
end

---Restarts the timer when a Holy Power spender is cast under it. The cast either used the proc, and the aura change
---that follows ends it, or rolled a new one, which no cost change shows.
---@param spellId integer?
local function DivinePurposeSpenderCast(spellId)
	local buff, spells = GetDivinePurpose()
	if spellId ~= nil and buff.isActive and IsHolyPowerCostFree(spellId) ~= nil then
		buff:InitializeCustom(spells.divinePurpose.duration, GetTime())
		TRB.Data.lookupDirty = true
	end
end
runtime.OnSpellCastSucceeded = DivinePurposeSpenderCast

---@param currentTime number
local function UpdateDivinePurpose(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells|TRB.Classes.Mainline.Paladin.ProtectionSpells|TRB.Classes.Mainline.Paladin.RetributionSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local buff = snapshotData.snapshots[spells.divinePurpose.id].buff
	if buff.isActive and buff:GetRemainingTime(currentTime) <= 0 then
		-- It can run out ahead of the aura change that ends the proc, and the next proc has to be heard.
		AudioCues:ResetLatch(snapshotData, "divinePurpose")
	end
end

local deathResets = { "divinePurpose", "judgeJuryAndExecutioner", "avengingWrath" }

function TRB.Functions.Class:ResetProcsOnDeath()
	local spells = TRB.Data.spellsData.spells
	if spells == nil then
		return
	end
	for _, key in ipairs(deathResets) do
		if spells[key] ~= nil then
			TRB.Data.snapshotData.snapshots[spells[key].id].buff:Reset()
		end
	end
end


-- Infusion of Light, for Holy and Protection: known from Flash of Light being instant, as its aura is secret

---Reads Flash of Light's cast time, which its IsInstant goes by.
---@param currentTime number
local function UpdateInstantFlash(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells|TRB.Classes.Mainline.Paladin.ProtectionSpells]]
	spells.flashOfLight:GetCastTime()
	UpdateDivinePurpose(currentTime)
end

---@param pass TRB.Templates.BarPass
local function UpdateInfusionCondition(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells|TRB.Classes.Mainline.Paladin.ProtectionSpells]]
	pass.conditions.infusionOfLight = spells.flashOfLight:IsInstant()
end


-- Holy

holy.UpdateClassSnapshot = UpdateInstantFlash
holy.UpdateClassConditions = UpdateInfusionCondition

---The Holy Power the cast under way generates.
---@return integer
local function GetCastingHolyPower()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]
	local spellId = TRB.Data.snapshotData.casting.spellId
	if spellId == spells.flashOfLight.id then
		return spells.flashOfLight.resource
	elseif spellId == spells.holyLight.id then
		return spells.holyLight.resource
	end
	return 0
end

---@param pass TRB.Templates.BarPass
---@param holyPower integer
function holy.PaintSecondary(pass, holyPower)
	PaintHolyPower(pass, holyPower, GetCastingHolyPower(), 0)
end

---@param pass TRB.Templates.BarPass
function holy.UpdateClassAudio(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Paladin.HolySpells]]
	AudioCues:Fire(pass.specSettings, pass.snapshotData, "infusionOfLight", spells.flashOfLight:IsInstant())
end

local CASTING_VARIABLES = { "$castingHolyPower" }
local TOTAL_VARIABLES = { "$holyPowerPlusCasting", "$comboPointsPlusCasting" }

holy.validVariables["$holyPowerPlusCasting"] = true
holy.validVariables["$comboPointsPlusCasting"] = true
holy.validVariables["$castingHolyPower"] = function()
	return (TRB.Data.lookupLogic["$castingHolyPower"] or 0) > 0
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function holy.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local BarText, textColors = TRB.Functions.BarText, holy.cache.settings.colors.text
	local casting, holyPower = GetCastingHolyPower(), TRB.Data.snapshotData.attributes.resource2
	BarText:RefreshColoredNumber(CASTING_VARIABLES, casting, "%d", "casting", textColors, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshColoredNumber(TOTAL_VARIABLES, holyPower + casting, "%d", "casting", textColors, lookup, lookupLogic, prevState, activeVars)
end


-- Protection

protection.UpdateClassSnapshot = UpdateInstantFlash
protection.UpdateClassConditions = UpdateInfusionCondition

---@param pass TRB.Templates.BarPass
---@param holyPower integer
function protection.PaintSecondary(pass, holyPower)
	PaintHolyPower(pass, holyPower, 0, 0)
end


-- Retribution

---@param cache TRB.Classes.SpecCache
function retribution.InitializeCache(cache)
	local attributes = cache.snapshotData.attributes
	attributes.holyPowerAtLastUpdate = 0
	attributes.avengingWrathSource = "cast"
end

---Starts the Avenging Wrath timer.
---@param spell TRB.Classes.SpellBase # what granted it, with how long it lasts
---@param source string # "cast" or "radiantGlory"
local function StartAvengingWrath(spell, source)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local duration = spell.duration
	local divineWrath = runtime.talents.talents[spells.divineWrath.id]
	if divineWrath ~= nil and divineWrath:IsActive() then
		local durationPerRank = spells.divineWrath.attributes.durationPerRank
		duration = duration + durationPerRank[math.min(divineWrath.currentRank, #durationPerRank)]
	end
	snapshotData.attributes.avengingWrathSource = source
	snapshotData.snapshots[spells.avengingWrath.id].buff:InitializeCustom(duration, GetTime())
end

---@param spellId integer?
function retribution.OnSpellCastSucceeded(spellId)
	DivinePurposeSpenderCast(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local refund = snapshotData.snapshots[spells.judgeJuryAndExecutioner.id].buff
	if spellId == spells.executionSentence.id then
		local currentTime = GetTime()
		snapshotData.snapshots[spells.executionSentence.id].buff:InitializeCustom(spells.executionSentence.duration, currentTime)
		if runtime.talents:IsTalentActive(spells.judgeJuryAndExecutioner) then
			refund:InitializeCustom(spells.judgeJuryAndExecutioner.duration, currentTime)
		end
	elseif spellId == spells.avengingWrath.id then
		StartAvengingWrath(spells.avengingWrath, "cast")
	elseif spellId == spells.wakeOfAshes.id and runtime.talents:IsTalentActive(spells.radiantGlory) then
		StartAvengingWrath(spells.radiantGlory, "radiantGlory")
	-- The spend lands before the cast event, so a Holy Power drop means this cast paid and used the refund.
	elseif refund.isActive and UnitPower("player", Enum.PowerType.HolyPower) < snapshotData.attributes.holyPowerAtLastUpdate then
		refund:Reset()
	end
end

---@param currentTime number
function retribution.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	UpdateDivinePurpose(currentTime)
	snapshotData.snapshots[spells.executionSentence.id].buff:GetRemainingTime(currentTime)
	snapshotData.snapshots[spells.judgeJuryAndExecutioner.id].buff:GetRemainingTime(currentTime)
	snapshotData.snapshots[spells.avengingWrath.id].buff:GetRemainingTime(currentTime)
	snapshotData.attributes.holyPowerAtLastUpdate = snapshotData.attributes.resource2
end

---Whether what granted Avenging Wrath is what a setting asks for.
---@param pass TRB.Templates.BarPass
---@param source string # "cast", "radiantGlory", or "both"
---@return boolean
local function IsAvengingWrathFrom(pass, source)
	return source == "both" or source == pass.snapshotData.attributes.avengingWrathSource
end

---@param pass TRB.Templates.BarPass
function retribution.UpdateClassConditions(pass)
	if not IsAvengingWrathFrom(pass, pass.specSettings.endOf.avengingWrath.indicatorSource) then
		pass.conditions.avengingWrath, pass.conditions.avengingWrathEnd = false, false
	end
end

---@param pass TRB.Templates.BarPass
---@param holyPower integer
function retribution.PaintSecondary(pass, holyPower)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
	local judgeJuryAndExecutioner, refunded = spells.judgeJuryAndExecutioner, 0
	local spenderCost = judgeJuryAndExecutioner.attributes.spenderCost
	if holyPower >= spenderCost and pass.snapshots[judgeJuryAndExecutioner.id].buff.isActive then
		refunded = spenderCost
	end
	PaintHolyPower(pass, holyPower, 0, refunded)
end

---@param pass TRB.Templates.BarPass
function retribution.UpdateClassAudio(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Paladin.RetributionSpells]]
	local isFromSource = IsAvengingWrathFrom(pass, pass.specSettings.audio.avengingWrath.configuration.source)
	AudioCues:Fire(pass.specSettings, pass.snapshotData, "avengingWrath", pass.snapshots[spells.avengingWrath.id].buff.isActive, isFromSource)
end
