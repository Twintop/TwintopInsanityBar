local _, TRB = ...
if TRB.Data.character.classId ~= 1 then --Only do this if we're on a Warrior!
	return
end

local AudioCues = TRB.Functions.AudioCues
local AuraEngine = TRB.Functions.AuraEngine
local Bar = TRB.Functions.Bar
local BarText = TRB.Functions.BarText
local Color = TRB.Functions.Color
local CooldownManager = TRB.Functions.CooldownManager
local nodeKeys = Bar.nodeKeys

-- Warrior runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\WarriorClasses.lua;
-- Whirlwind's charges, Enrage, and the defensive buffs are tracked here.
local runtime = TRB.Templates.Runtime:Install("warrior")
local fury, protection = runtime.specs.fury, runtime.specs.protection

---Execute reads unusable for a whole channel, such as Demolish, so its threshold lines need to know one is running.
---@param event trbSpellCastType
function runtime.OnSpellCast(event)
	if event == "UNIT_SPELLCAST_CHANNEL_START" then
		TRB.Data.snapshotData.attributes.isChanneling = true
	elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" then
		TRB.Data.snapshotData.attributes.isChanneling = false
	end
end

---Refreshes a buff's time left, with one more refresh of the bar text as it ends, which no event may announce.
---@param buff TRB.Classes.SnapshotBuff
---@param currentTime number
---@return boolean hasEnded
local function RefreshBuff(buff, currentTime)
	local wasActive = buff.isActive
	buff:GetRemainingTime(currentTime)
	local hasEnded = wasActive and not buff.isActive
	if hasEnded then
		TRB.Data.lookupDirty = true
	end
	return hasEnded
end


-- Fury: Whirlwind

---Adds the Whirlwind charges' bar text to a saved list from before the bar had any, once.
---@param settings table
function runtime.OnSettingsLoaded(settings)
	TRB.Functions.Settings:SeedBarText(settings.warrior.fury.displayText, "whirlwindBarTextSeeded",
		TRB.Options.Warrior.FuryLoadWhirlwindBarTextSettings)
end

---@param spellId integer?
function fury.OnSpellCastSucceeded(spellId)
	local spells, talents = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.FurySpells]], runtime.talents
	if not talents:IsTalentActive(spells.improvedWhirlwind) then
		return
	end
	local snapshotData, currentTime = TRB.Data.snapshotData, GetTime()
	local whirlwind = snapshotData.snapshots[spells.improvedWhirlwind.id].buff
	local bladestorm = snapshotData.snapshots[spells.bladestorm.id].buff
	local isUnhinged = talents:IsTalentActive(spells.unhinged)
	if spellId == spells.bladestorm.id and isUnhinged then
		-- Its duration is hasted, which the global cooldown shows.
		bladestorm:InitializeCustom(spells.bladestorm.duration * ((snapshotData.attributes.gcdDuration or 1.5) / 1.5), currentTime)
	elseif spells.improvedWhirlwind.attributes.builderIds[spellId]
		or (spells.crashingThunder.attributes.builderIds[spellId] and talents:IsTalentActive(spells.crashingThunder)) then
		whirlwind:InitializeCustom(spells.improvedWhirlwind.duration, currentTime, true, spells.improvedWhirlwind.maxStacks)
	elseif spells.improvedWhirlwind.attributes.spenderIds[spellId] and whirlwind.applications > 0
		-- What Unhinged casts during Bladestorm spends no charge.
		and not (isUnhinged and bladestorm:GetRemainingTime(currentTime) > 0) then
		whirlwind:RemoveStack()
	end
end

---The bar is laid out and painted along with the others, in colors of its own, which leaves nothing to build.
function fury.BuildSecondary() end

local chargeKeys = { "charge1", "charge2", "charge3", "charge4" }
-- Reused for every charge drawn, so an update allocates nothing.
local chargeColors = {}

---Draws the Whirlwind charges. An overcap indicator on the fill steps up from each charge's own color.
---@param pass TRB.Templates.BarPass
---@param charges integer
function fury.PaintSecondary(pass, charges)
	local group = pass.barGroups.secondary
	if Bar:IsGroupHeld(group, #chargeKeys, charges) then
		return
	end
	local colors, isFillClaimed = pass.colors.whirlwindBar, pass.claimed.whirlwindBar.bar
	local ownColors, gradients = pass.specSettings.colors.bars.whirlwind, Color:GetResolvedGradients("whirlwindBar")
	chargeColors.border, chargeColors.background = colors.border, colors.background
	for x = 1, #chargeKeys do
		local node, isFilled = group:GetNode(x), x <= charges
		-- One color for all goes by the count, else each charge by its own place.
		local place = isFilled and (ownColors.sameColor and charges or x) or 1
		chargeColors.bar = isFillClaimed and colors.bar or ownColors.nodeColors[chargeKeys[place]]
		Bar:SetBarNodeValue(pass.settings, nodeKeys.comboPoint[x], node, isFilled and 1 or 0, 1)
		Color:ApplyNodeGradientColors(node, "whirlwindBar", chargeColors, gradients, TRB.Data.resource, pass.specSettings.overcap)
	end
	Bar:HoldGroup(group, #chargeKeys, charges)
end

local whirlwindTime = nil

---@param lookup table
---@param _ table
---@param prevState table
---@param activeVars table?
function fury.RefreshClassLookupData(lookup, _, prevState, activeVars)
	if activeVars and not activeVars["$wwTime"] and not activeVars["$whirlwindTime"] then
		return
	end
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.FurySpells]]
	local remaining = TRB.Data.snapshotData.snapshots[spells.improvedWhirlwind.id].buff.remaining
	if BarText.LookupChanged(prevState, "whirlwindTenths", remaining) then
		whirlwindTime = string.format("%.1f", remaining)
	end
	-- Always with tenths of a second, whatever the timer precision settings had the declared timer write.
	lookup["$wwTime"], lookup["$whirlwindTime"] = whirlwindTime, whirlwindTime
end


-- Fury: Enrage

local isEnrageTracked = false
-- 12.2 hides Enrage's remaining time from bar text in combat, so the engine draws the default timer there.
BarText:RegisterEngineTimer("EnrageBar", "{$enrageTime}[$enrageTime]")

---@param currentTime number
function fury.UpdateClassSnapshot(currentTime)
	local spells, snapshots = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.FurySpells]], TRB.Data.snapshotData.snapshots
	RefreshBuff(snapshots[spells.improvedWhirlwind.id].buff, currentTime)

	-- Pinned to the buff viewers: a cooldown viewer reports every spell it holds as active.
	local enrageId, source = spells.enrage.id, CooldownManager.SourceGroup.BUFF
	isEnrageTracked = CooldownManager:IsTracked(enrageId, source)
	CooldownManager:RefreshTrackedBuff(snapshots[enrageId].buff, enrageId, CooldownManager:HasSignal(enrageId, CooldownManager.Signal.APPLICATIONS, source))
end

---@param pass TRB.Templates.BarPass
function fury.UpdateClassConditions(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Warrior.FurySpells]]
	pass.conditions.zeroStackBackground = pass.snapshots[spells.improvedWhirlwind.id].buff.applications == 0
	Color:MarkIndicatorUnavailable(pass.gateState, "enrage", not isEnrageTracked)
end

---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function fury.barPainters.enrage(pass, group)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Warrior.FurySpells]]
	local enrage, node, colors = spells.enrage, group:GetNode(1), pass.colors.enrageBar
	if node == nil then
		return
	end
	Bar:PaintNode(node, "enrageBar", colors.bar, colors.border, colors.background)
	AuraEngine:SetText(node, BarText:GetEngineTimerStyle(pass.settings.displayText, "EnrageBar"))
	CooldownManager:DrawBuffTime(node, pass.snapshots[enrage.id].buff, isEnrageTracked and enrage.id or nil, enrage.id, enrage.buffId)
end


-- Protection: Shield Block, Ignore Pain, and Violent Outburst

local function ExtendShieldBlock()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.ProtectionSpells]]
	local shieldBlock, enduringDefenses = spells.shieldBlock, spells.enduringDefenses
	local duration = shieldBlock.duration + enduringDefenses.attributes.durationModPerRank * runtime.talents.talents[enduringDefenses.id].currentRank
	TRB.Data.snapshotData.snapshots[shieldBlock.id].buff:AddTimeOrInitializeCustom(duration, GetTime())
end

local function StartIgnorePain()
	local ignorePain = (TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.ProtectionSpells]]).ignorePain
	TRB.Data.snapshotData.snapshots[ignorePain.id].buff:InitializeCustom(ignorePain.duration, GetTime())
end

---@param spellId integer?
function protection.OnSpellCastSucceeded(spellId)
	local spells, snapshotData = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.ProtectionSpells]], TRB.Data.snapshotData
	if spellId == spells.shieldBlock.castId then
		ExtendShieldBlock()
	elseif spellId == spells.ignorePain.castId then
		StartIgnorePain()
	elseif spellId == spells.shieldSlam.id then
		local shieldBlock = snapshotData.snapshots[spells.shieldBlock.id].buff
		if shieldBlock.isActive and runtime.talents:IsTalentActive(spells.heavyRepercussions) then
			shieldBlock:AddTimeOrInitializeCustom(spells.heavyRepercussions.attributes.durationMod, GetTime())
		end
		-- Shield Slam consumes Violent Outburst, which also grants Ignore Pain.
		local violentOutburst = snapshotData.snapshots[spells.violentOutburst.id].buff
		if violentOutburst.isActive then
			violentOutburst:Reset()
			AudioCues:ResetLatch(snapshotData, "violentOutburst")
			StartIgnorePain()
		end
	end
end

-- The least Rage Shield Slam's tooltip has shown with this gear and these talents.
local shieldSlamRage = nil

---Violent Outburst has no other sign than Shield Slam's tooltip, whose Rage it raises by half.
function TRB.Functions.Class:OnPlayerUnitAura()
	if TRB.Data.character.specId ~= protection.spec.entry.specId or runtime.talents == nil then
		return
	end
	local spells, snapshotData = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.ProtectionSpells]], TRB.Data.snapshotData
	local buff = snapshotData.snapshots[spells.violentOutburst.id].buff
	-- The Rage an active proc shows must never become the least.
	if buff.isActive or not runtime.talents:IsTalentActive(spells.violentOutburst) then
		return
	end
	local rage = TRB.Functions.String:ParseLastNumber(C_Spell.GetSpellDescription(spells.shieldSlam.id))
	if rage == nil or rage <= 0 then
		return
	end
	shieldSlamRage = math.min(shieldSlamRage or rage, rage)
	-- Below half, since the tooltip rounds the Rage down.
	if rage >= shieldSlamRage * 1.4 then
		buff:InitializeCustom(spells.violentOutburst.duration, GetTime())
		TRB.Data.lookupDirty = true
		-- The bar text can have seen the last one run out before the bar did.
		AudioCues:ResetLatch(snapshotData, "violentOutburst")
		AudioCues:FireOnEvent(TRB.Data.settings.warrior.protection, snapshotData, "violentOutburst")
	end
end

function protection.OnSpecLoaded()
	shieldSlamRage = nil
end

protection.events = { "SPELL_UPDATE_COOLDOWN", "PLAYER_EQUIPMENT_CHANGED" }

---@param event string
---@param spellId integer?
function protection.OnEvent(event, spellId)
	if event == "PLAYER_EQUIPMENT_CHANGED" then
		shieldSlamRage = nil
		TRB.Functions.Class:OnPlayerUnitAura()
	elseif spellId == (TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.ProtectionSpells]]).shieldCharge.castId then
		-- Shield Charge grants Shield Block as it lands.
		ExtendShieldBlock()
	end
end

---@param currentTime number
function protection.UpdateClassSnapshot(currentTime)
	local spells, snapshotData = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.ProtectionSpells]], TRB.Data.snapshotData
	local snapshots = snapshotData.snapshots
	RefreshBuff(snapshots[spells.shieldBlock.id].buff, currentTime)
	if RefreshBuff(snapshots[spells.violentOutburst.id].buff, currentTime) then
		AudioCues:ResetLatch(snapshotData, "violentOutburst")
	end

	local ignorePain = snapshots[spells.ignorePain.id].buff
	RefreshBuff(ignorePain, currentTime)
	-- What Ignore Pain can still absorb, in percent, is what the buff viewers show as its count; secret in combat.
	local hasAbsorb, absorb = CooldownManager:Read(spells.ignorePain.id, CooldownManager.Signal.APPLICATIONS, CooldownManager.SourceGroup.BUFF)
	if ignorePain.isActive and hasAbsorb then
		ignorePain.customProperties.absorb = absorb
	else
		ignorePain.customProperties.absorb = nil
	end
end


-- Protection: bar text

---@return boolean
local function HasShieldBlockCharge()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.ProtectionSpells]]
	local charges = TRB.Data.snapshotData.snapshots[spells.shieldBlock.id].cooldown.charges
	return issecretvalue(charges) or charges > 0
end
protection.validVariables["$shieldBlockCharges"] = HasShieldBlockCharge
protection.validVariables["$shieldBlockMaxCharges"] = HasShieldBlockCharge
protection.validVariables["$ignorePainAbsorb"] = true

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function protection.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells, snapshots = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Warrior.ProtectionSpells]], TRB.Data.snapshotData.snapshots
	if not activeVars or activeVars["$ignorePainAbsorb"] then
		local buff, absorb, text = snapshots[spells.ignorePain.id].buff, nil, "0"
		if buff:GetRemainingTime() > 0 then
			absorb = buff.customProperties.absorb
			if absorb ~= nil then
				text = TRB.Functions.String:ConvertToAbbreviatedNumber(absorb)
			else
				text = BarText:UnknownValue("0")
			end
		end
		lookupLogic["$ignorePainAbsorb"] = absorb ~= nil
		if BarText.LookupChanged(prevState, "$ignorePainAbsorb", text) then
			lookup["$ignorePainAbsorb"] = text
		end
	end
	if not activeVars or activeVars["$shieldBlockCharges"] or activeVars["$shieldBlockMaxCharges"] then
		local cooldown = snapshots[spells.shieldBlock.id].cooldown
		local charges, maxCharges = cooldown.charges or 0, cooldown.maxCharges or 0
		lookupLogic["$shieldBlockCharges"], lookup["$shieldBlockCharges"] = charges, charges
		lookupLogic["$shieldBlockMaxCharges"], lookup["$shieldBlockMaxCharges"] = maxCharges, maxCharges
	end
end


-- Protection: the bar of defensive buffs, whose order and nodes the player picks

local defensivesBar = TRB.Classes.BarTypeRegistry:GetInstance():Get("defensives")

---By its colors key: the spell each node shows, what Color Indicators call it, and its bar text anchor, which holds the
---node it is on now, or 0 while it is turned off or not talented.
---@type table<string, { spell: string, target: string, anchor: TRB.Templates.AnchorNode }>
local defensives = {
	ignorePain = { spell = "ignorePain", target = "defensivesIgnorePainTimeBar", anchor = protection.anchorNodes.IgnorePain },
	ignorePainAbsorb = { spell = "ignorePain", target = "defensivesIgnorePainAbsorbBar", anchor = protection.anchorNodes.IgnorePainAbsorb },
	shieldBlock = { spell = "shieldBlock", target = "defensivesShieldBlockBar", anchor = protection.anchorNodes.ShieldBlock },
}

-- Bar text can also attach to the nodes by number.
for i = 1, 3 do
	protection.anchorNodes["ComboPoint" .. i] = { bar = "defensives", node = i }
end

---Works out which node shows which buff.
---@param ownColors table
---@return boolean hasChanged
local function PlaceDefensives(ownColors)
	local spells = TRB.Data.spellsData.spells --[[@as table<string, TRB.Classes.SpellBase>]]
	local count, hasChanged = 0, false
	for _, key in ipairs(defensivesBar:GetOrderedNodeKeys(ownColors)) do
		local defensive, place = defensives[key], 0
		if ownColors.nodeColors[key].enabled and runtime.talents:IsTalentActive(spells[defensive.spell]) then
			count = count + 1
			place = count
		end
		if defensive.anchor.node ~= place then
			defensive.anchor.node = place
			hasChanged = true
		end
	end
	return hasChanged
end

---@param settings table
function protection.OnBarsBuilding(settings)
	-- The bar text frames made along with the bars attach to these nodes.
	PlaceDefensives(settings.colors.bars.defensives)
end

---@param barKey string
---@param settings table
---@return integer?
function protection.GetBarNodeCount(barKey, settings)
	return barKey == "defensives" and defensivesBar:GetEnabledNodeCount(defensivesBar:GetColors(settings)) or nil
end

---@param pass TRB.Templates.BarPass
function protection.SeedClassColors(pass)
	local ownColors = pass.specSettings.colors.bars.defensives
	for key, defensive in pairs(defensives) do
		local colors = wipe(pass.colors[defensive.target])
		colors.bar, colors.border, colors.background = ownColors.nodeColors[key], ownColors.border.color, ownColors.background.color
	end
end

---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function protection.barPainters.defensives(pass, group)
	local hasMoved = PlaceDefensives(pass.specSettings.colors.bars.defensives)
	local spells = pass.spells --[[@as table<string, TRB.Classes.SpellBase>]]
	for key, defensive in pairs(defensives) do
		local node, target = group:GetNode(defensive.anchor.node), defensive.target
		if node ~= nil then
			local buff = pass.snapshots[spells[defensive.spell].id].buff
			local value, max = 0, 1
			if key == "ignorePainAbsorb" then
				max = 100
				if buff.customProperties.absorb ~= nil then
					value = buff.customProperties.absorb
				end
			elseif buff.isActive then
				value, max = buff.remaining, buff.duration
			end
			node:SetMinMax(0, max)
			node:SetValue(value)
			Color:ApplyNodeGradientColors(node, target, pass.colors[target], Color:GetResolvedGradients(target), TRB.Data.resource, pass.specSettings.overcap)
		end
	end
	if hasMoved then
		BarText:CreateBarTextFrames()
	end
end
