local _, TRB = ...
if TRB.Data.character.classId ~= 6 then --Only do this if we're on a Death Knight!
	return
end

local Bar = TRB.Functions.Bar
local BarText = TRB.Functions.BarText
local lookupChanged = BarText.LookupChanged
local Color = TRB.Functions.Color
local CooldownManager = TRB.Functions.CooldownManager
local nodeKeys = Bar.nodeKeys

-- Death Knight runtime. The runtime template builds the bars, bar text, and spec switching declared in
-- Classes\DeathKnightClasses.lua; Runes, Bone Shield, Coagulating Blood, Runic Corruption, and Vampiric Strike are tracked here.
local runtime = TRB.Templates.Runtime:Install("deathknight")
local blood, unholy = runtime.specs.blood, runtime.specs.unholy


-- Runes

local RUNE_COUNT = 6
local RUNE_TIME_KEYS, RUNE_READY_KEYS = {}, {}

-- A spent or recharged Rune fires RUNE_POWER_UPDATE, so with every Rune ready and no event since, the reads would match.
local areRunesDirty = true

---@param cache TRB.Classes.SpecCache
function runtime.InitializeCache(cache)
	local runes = {}
	for i = 1, RUNE_COUNT do
		runes[i] = { ready = false, remaining = 0, percentage = 1 }
	end
	cache.character.runes = runes
end

---@return integer
function runtime.GetSecondaryMax()
	return RUNE_COUNT
end

---Reads how far along a Rune's recharge is.
---@param rune table
---@param index integer
---@param currentTime number
---@return boolean isRead
local function ReadRune(rune, index, currentTime)
	local startTime, duration, ready = GetRuneCooldown(index)
	-- These can come back secret when they shouldn't be; the next update tries again.
	if issecretvalue(startTime) or issecretvalue(duration) or issecretvalue(ready) then
		return false
	end
	startTime = startTime or 0
	rune.ready = ready or startTime == 0
	if rune.ready then
		rune.remaining, rune.percentage = 0, 1
	else
		rune.remaining = startTime + duration - currentTime
		rune.percentage = 1 - rune.remaining / duration
	end
	return true
end

---Orders ready Runes first, then by how far along they are.
local function CompareRunes(a, b)
	if a.ready ~= b.ready then
		return a.ready
	end
	return a.percentage > b.percentage
end

---Whether a Rune is recharging.
---@return boolean
local function IsRecharging()
	return TRB.Data.snapshotData.attributes.runesReadyCount ~= RUNE_COUNT
end
runtime.HasClassTimers = IsRecharging

---@param currentTime number
local function UpdateRunes(currentTime)
	if not areRunesDirty and not IsRecharging() then
		return
	end
	areRunesDirty = false
	local character, readyCount = TRB.Data.character, 0
	local runes = character.runes
	for i = 1, RUNE_COUNT do
		if not ReadRune(runes[i], i, currentTime) then
			areRunesDirty = true
		end
		if runes[i].ready then
			readyCount = readyCount + 1
		end
	end
	TRB.Data.snapshotData.attributes.runesReadyCount = readyCount
	if TRB.Data.settings.deathknight[character.specName].colors.comboPoints.sortRunes == true then
		table.sort(runes, CompareRunes)
	end
end
runtime.UpdateClassSnapshot = UpdateRunes

for i = 1, RUNE_COUNT do
	RUNE_TIME_KEYS[i], RUNE_READY_KEYS[i] = "$rune" .. i .. "Time", "$rune" .. i .. "Ready"
	for _, spec in pairs(runtime.specs) do
		spec.validVariables[RUNE_TIME_KEYS[i]] = function() return TRB.Data.character.runes[i].remaining > 0 end
		spec.validVariables[RUNE_READY_KEYS[i]] = function() return TRB.Data.character.runes[i].ready end
	end
end

for _, spec in pairs(runtime.specs) do
	spec.validVariables["$runesReadyCount"] = function() return (TRB.Data.snapshotData.attributes.runesReadyCount or 0) > 0 end
	-- Recharging Runes have colors of their own in the Color Indicators.
	spec.pass.colors.runesBarRegenerating, spec.pass.claimed.runesBarRegenerating = {}, {}
end

---Refreshes a variable that shows a plain number, if the bar text in use has it.
---@param variable string
---@param value number
---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
local function RefreshNumber(variable, value, lookup, lookupLogic, prevState, activeVars)
	if activeVars and not activeVars[variable] then
		return
	end
	lookupLogic[variable] = value
	if lookupChanged(prevState, variable, value) then
		lookup[variable] = tostring(value)
	end
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
local function RefreshRuneLookupData(lookup, lookupLogic, prevState, activeVars)
	local runes = TRB.Data.character.runes
	for i = 1, RUNE_COUNT do
		local timeKey, readyKey = RUNE_TIME_KEYS[i], RUNE_READY_KEYS[i]
		if not activeVars or activeVars[timeKey] then
			local remaining = runes[i].remaining
			lookupLogic[timeKey] = remaining
			if lookupChanged(prevState, timeKey, remaining) then
				lookup[timeKey] = BarText:TimerPrecision(remaining)
			end
		end
		if not activeVars or activeVars[readyKey] then
			lookupLogic[readyKey], lookup[readyKey] = runes[i].ready, ""
		end
	end
	RefreshNumber("$runesReadyCount", TRB.Data.snapshotData.attributes.runesReadyCount or 0, lookup, lookupLogic, prevState, activeVars)
end
runtime.RefreshClassLookupData = RefreshRuneLookupData

---@param pass TRB.Templates.BarPass
function runtime.SeedClassColors(pass)
	local colors, ownColors = wipe(pass.colors.runesBarRegenerating), pass.specSettings.colors.comboPoints
	colors.bar, colors.border, colors.background = ownColors.base, ownColors.border.color, ownColors.background.color
end

---Draws the Runes. Recharging ones have colors of their own, and fill up when that is turned on.
---@param pass TRB.Templates.BarPass
function runtime.PaintSecondary(pass)
	local runes, group = TRB.Data.character.runes, pass.barGroups.secondary
	local specSettings, settings = pass.specSettings, pass.settings
	local ownColors = specSettings.colors.comboPoints
	local showsRecharge = ownColors.cooldownEnabled
	-- One bit per Rune, so the bar draws again as a whole only when a Rune is spent or comes back.
	local readyRunes = 0
	for x = 1, RUNE_COUNT do
		readyRunes = readyRunes * 2 + (runes[x].ready and 1 or 0)
	end
	if Bar:IsGroupHeld(group, RUNE_COUNT, readyRunes) then
		if showsRecharge and IsRecharging() then
			for x = 1, RUNE_COUNT do
				local rune = runes[x]
				if not rune.ready then
					Bar:SetHeldNodeValue(settings, nodeKeys.rune[x], group:GetNode(x), rune.percentage, 1)
				end
			end
		end
		return
	end

	local readyColors, rechargingColors = pass.colors.runesBar, pass.colors.runesBarRegenerating
	local rechargingFill = rechargingColors.bar
	if showsRecharge and not pass.claimed.runesBarRegenerating.bar then
		rechargingFill = ownColors.cooldown
	end
	local powerType, overcap = TRB.Data.resource, specSettings.overcap
	local readyFillCurve, readyBorderCurve, readyBackgroundCurve = Color:GetGradientCurves(Color:GetResolvedGradients("runesBar"), readyColors, overcap)
	local rechargingFillCurve, rechargingBorderCurve, rechargingBackgroundCurve = Color:GetGradientCurves(Color:GetResolvedGradients("runesBarRegenerating"), rechargingColors, overcap)
	for x = 1, RUNE_COUNT do
		local rune, node = runes[x], group:GetNode(x)
		if rune.ready then
			Bar:SetBarNodeValue(settings, nodeKeys.rune[x], node, 1, 1)
			Bar:PaintCurvedNode(node, "runesBar", readyColors.bar, readyColors.border, readyColors.background,
				readyFillCurve, readyBorderCurve, readyBackgroundCurve, powerType)
		else
			Bar:SetBarNodeValue(settings, nodeKeys.rune[x], node, showsRecharge and rune.percentage or 0, 1)
			Bar:PaintCurvedNode(node, "runesBarRegenerating", rechargingFill, rechargingColors.border, rechargingColors.background,
				rechargingFillCurve, rechargingBorderCurve, rechargingBackgroundCurve, powerType)
		end
	end
	Bar:HoldGroup(group, RUNE_COUNT, readyRunes)
end

---@param pass TRB.Templates.BarPass
local function UpdateRuneCondition(pass)
	-- Three Runes recharge at a time, so regeneration is wasted while fewer do.
	pass.conditions.runeRegenOvercap = RUNE_COUNT - pass.snapshotData.attributes.runesReadyCount < 3
end
runtime.UpdateClassConditions = UpdateRuneCondition

-- The Runes' event is only heard while the specialization is turned on, so they may have changed since.
function runtime.CheckClassCharacter()
	areRunesDirty = true
end


-- What each specialization listens to

runtime.events = { "RUNE_POWER_UPDATE" }
blood.events = { "RUNE_POWER_UPDATE", "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "SPELL_UPDATE_USES" }
unholy.events = { "RUNE_POWER_UPDATE", "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" }

---Reads Bone Shield's stacks, which Marrowrend counts. Secret in combat.
---@param spells TRB.Classes.Mainline.DeathKnight.BloodSpells
local function ReadBoneShieldStacks(spells)
	TRB.Data.snapshotData.attributes.boneShieldStacks = C_Spell.GetSpellCastCount(spells.marrowrend.id) or 0
	-- A secret count can't be compared to the last one.
	TRB.Data.lookupDirty = true
end

---@param event string
---@param spellId integer
function runtime.OnEvent(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	if event == "RUNE_POWER_UPDATE" then
		areRunesDirty = true
	elseif event == "SPELL_UPDATE_USES" then
		if spellId == spells.marrowrend.id then
			ReadBoneShieldStacks(spells)
		end
	elseif spellId == spells.vampiricStrike.id then
		-- An attribute rather than a buff: the proc has no aura, so the next aura refresh would end one.
		TRB.Data.snapshotData.attributes.isVampiricStrikeUp = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
		TRB.Data.lookupDirty = true
	end
end

---@param pass TRB.Templates.BarPass
local function UpdateProcConditions(pass)
	UpdateRuneCondition(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells|TRB.Classes.Mainline.DeathKnight.UnholySpells]]
	-- The talent counts too, so changing it can't strand a glow that never ended.
	pass.conditions.vampiricStrike = pass.snapshotData.attributes.isVampiricStrikeUp == true and runtime.talents:IsTalentActive(spells.vampiricStrike)
end
blood.UpdateClassConditions = UpdateProcConditions


-- Buffs only the Cooldown Manager sees

---Refreshes a buff's time left, and whether anything tracks it.
---@param buff TRB.Classes.SnapshotBuff
---@param spellId integer
local function UpdateTrackedBuff(buff, spellId)
	-- The buff viewers describe the aura; a cooldown viewer would describe the cast.
	local source, properties = CooldownManager.SourceGroup.BUFF, buff.customProperties
	local isTracked = CooldownManager:IsTracked(spellId, source)
	CooldownManager:RefreshTrackedBuff(buff, spellId, isTracked and CooldownManager:IsLive(spellId, source))
	if properties.isTracked ~= isTracked then
		properties.isTracked = isTracked
		TRB.Data.lookupDirty = true
	end
end

---Refreshes a variable with a tracked buff's time left, which is unknown rather than zero while nothing tracks it.
---@param variable string
---@param buff TRB.Classes.SnapshotBuff
---@param lookup table
---@param lookupLogic table
---@param prevState table
local function RefreshTrackedTime(variable, buff, lookup, lookupLogic, prevState)
	local properties, text = buff.customProperties, nil
	if properties.isTracked then
		text = BarText:TrackedTimerText(buff.isActive, properties.remaining, properties.remainingText)
	else
		text = BarText:UnknownTimerValue()
	end
	-- Secret in combat, so logic only learns whether there is a value.
	lookupLogic[variable] = buff.isActive and (properties.remaining ~= nil or properties.remainingText ~= nil)
	if lookupChanged(prevState, variable, text) then
		lookup[variable] = text
	end
end


-- Blood

-- Bone Shield's time left. Not one of the snapshots, which Custom Bars offer to the user.
---@type TRB.Classes.SnapshotBuff
local boneShieldBuff

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.DeathKnight.BloodSpells
function blood.InitializeCache(cache, spells)
	runtime.InitializeCache(cache)
	cache.character.maxBoneShield = spells.boneShield.maxStacks
	boneShieldBuff = TRB.Classes.Snapshot:New(spells.boneShield).buff
end

---@param spells TRB.Classes.Mainline.DeathKnight.BloodSpells
function blood.CheckClassCharacter(spells)
	runtime.CheckClassCharacter()
	ReadBoneShieldStacks(spells)
	local maxStacks = spells.boneShield.maxStacks
	if runtime.talents:IsTalentActive(spells.improvedBoneShield) then
		maxStacks = maxStacks + spells.improvedBoneShield.attributes.maxStacksMod
	end
	TRB.Data.character.maxBoneShield = maxStacks
end

---@param barKey string
---@return integer?
function blood.GetBarNodeCount(barKey)
	return barKey == "boneShield" and TRB.Data.character.maxBoneShield or nil
end

---@param _ table
---@param barGroups table<string, TRB.Classes.BarGroup>
function blood.OnBarsBuilt(_, barGroups)
	barGroups.boneShield:SetNodeCount(TRB.Data.character.maxBoneShield)
end

---@return boolean
function blood.HasClassTimers()
	return boneShieldBuff.isActive or IsRecharging()
end

---@param currentTime number
function blood.UpdateClassSnapshot(currentTime)
	UpdateRunes(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	UpdateTrackedBuff(boneShieldBuff, spells.boneShield.id)

	-- Having a count also means the buff is up. The count is secret in combat.
	local attributes, spellId, source = TRB.Data.snapshotData.attributes, spells.coagulatingBlood.id, CooldownManager.SourceGroup.BUFF
	local isTracked = CooldownManager:IsTracked(spellId, source)
	local isUp, stacks = CooldownManager:Read(spellId, CooldownManager.Signal.APPLICATIONS, source)
	if attributes.isCoagulatingBloodTracked ~= isTracked or attributes.isCoagulatingBloodUp ~= isUp then
		TRB.Data.lookupDirty = true
	end
	attributes.isCoagulatingBloodTracked, attributes.isCoagulatingBloodUp, attributes.coagulatingBloodStacks = isTracked, isUp, stacks
end

---@param specSettings table
---@return number
local function GetMaxCoagulatingBlood(specSettings)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	return Bar:GetCustomBarMaxValue(specSettings.bars.coagulatingBlood, spells.coagulatingBlood.maxStacks)
end

blood.validVariables["$boneShieldStacksMax"] = true
blood.validVariables["$boneShieldTime"] = function() return boneShieldBuff.customProperties.isTracked end
blood.validVariables["$coagulatingBloodStacks"] = function() return TRB.Data.snapshotData.attributes.isCoagulatingBloodTracked end
blood.validVariables["$coagulatingBloodStacksMax"] = true

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function blood.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	RefreshRuneLookupData(lookup, lookupLogic, prevState, activeVars)
	local attributes = TRB.Data.snapshotData.attributes
	if not activeVars or activeVars["$boneShieldStacks"] then
		local stacks = attributes.boneShieldStacks
		lookupLogic["$boneShieldStacks"], lookup["$boneShieldStacks"] = stacks, string.format("%s", stacks)
	end
	RefreshNumber("$boneShieldStacksMax", TRB.Data.character.maxBoneShield, lookup, lookupLogic, prevState, activeVars)
	if not activeVars or activeVars["$boneShieldTime"] then
		RefreshTrackedTime("$boneShieldTime", boneShieldBuff, lookup, lookupLogic, prevState)
	end
	if not activeVars or activeVars["$coagulatingBloodStacks"] then
		local text = "0"
		if not attributes.isCoagulatingBloodTracked then
			text = BarText:UnknownValue("0")
		elseif attributes.coagulatingBloodStacks ~= nil then
			text = string.format("%s", attributes.coagulatingBloodStacks)
		end
		if lookupChanged(prevState, "$coagulatingBloodStacks", text) then
			lookup["$coagulatingBloodStacks"] = text
		end
	end
	RefreshNumber("$coagulatingBloodStacksMax", GetMaxCoagulatingBlood(TRB.Data.settings.deathknight.blood), lookup, lookupLogic, prevState, activeVars)
end

---Draws Bone Shield, where the count can be secret: each node gets all of it, and its own range fills it.
---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function blood.barPainters.boneShield(pass, group)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.DeathKnight.BloodSpells]]
	local stacks, max = pass.snapshotData.attributes.boneShieldStacks, TRB.Data.character.maxBoneShield
	local ossuaryStacks = runtime.talents:IsTalentActive(spells.ossuary) and spells.ossuary.attributes.stackThreshold or nil
	if Bar:RefreshHeldCount(group, max, stacks, ossuaryStacks) then
		return
	end

	local colors, ownColors = pass.colors.boneShield, pass.specSettings.colors.bars.boneShield
	local isFillClaimed = pass.claimed.boneShield.bar
	-- The fill goes by the node's place, so a gradient only colors the border and background.
	local _, borderCurve, backgroundCurve = Color:GetGradientCurves(Color:GetResolvedGradients("boneShield"), colors, pass.specSettings.overcap)
	for x = 1, max do
		local node, fill = group:GetNode(x), colors.bar
		if ossuaryStacks ~= nil and not isFillClaimed then
			if x == ossuaryStacks and ownColors.ossuaryThreshold.enabled then
				fill = ownColors.ossuaryThreshold
			elseif x <= ossuaryStacks and ownColors.ossuary.enabled then
				fill = ownColors.ossuary
			end
		end
		Bar:SetBarNodeValue(pass.settings, nodeKeys.boneShield[x], node, stacks)
		Bar:PaintCurvedNode(node, "boneShield", fill, colors.border, colors.background, nil, borderCurve, backgroundCurve, TRB.Data.resource)
	end
	Bar:HoldCount(group, max, stacks, ossuaryStacks)
end

---Draws Coagulating Blood: a secret count can't be scaled, so the node's range is what the maximum sets.
---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function blood.barPainters.coagulatingBlood(pass, group)
	local specSettings, node = pass.specSettings, group:GetNode(1) --[[@as TRB.Classes.BarNode]]
	local max = GetMaxCoagulatingBlood(specSettings)
	if node.rangeMax ~= max then
		node:SetMinMax(0, max)
	end
	Bar:SetBarNodeValue(pass.settings, "coagulatingBlood", node, pass.snapshotData.attributes.coagulatingBloodStacks or 0, max)
	Color:ApplyNodeGradientColors(node, "coagulatingBlood", pass.colors.coagulatingBlood, Color:GetResolvedGradients("coagulatingBlood"), TRB.Data.resource, specSettings.overcap)
end


-- Unholy

---Runic Corruption, whose faster Rune regeneration can't be seen while no Rune is recharging.
---@return TRB.Classes.SnapshotBuff buff
---@return integer spellId
local function GetRunicCorruption()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.DeathKnight.UnholySpells]]
	return TRB.Data.snapshotData.snapshots[spells.runicCorruption.id].buff, spells.runicCorruption.id
end

---@param currentTime number
function unholy.UpdateClassSnapshot(currentTime)
	UpdateRunes(currentTime)
	UpdateTrackedBuff(GetRunicCorruption())
end

---@param pass TRB.Templates.BarPass
function unholy.UpdateClassConditions(pass)
	UpdateProcConditions(pass)
	Color:MarkIndicatorUnavailable(pass.gateState, "runicCorruption", not GetRunicCorruption().customProperties.isTracked)
end

---@return boolean
function unholy.HasClassTimers()
	return GetRunicCorruption().isActive or IsRecharging()
end

unholy.validVariables["$runicCorruptionTime"] = function() return GetRunicCorruption().customProperties.isTracked end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function unholy.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	RefreshRuneLookupData(lookup, lookupLogic, prevState, activeVars)
	if not activeVars or activeVars["$runicCorruptionTime"] then
		RefreshTrackedTime("$runicCorruptionTime", GetRunicCorruption(), lookup, lookupLogic, prevState)
	end
end
