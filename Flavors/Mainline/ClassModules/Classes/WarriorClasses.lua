local _, TRB = ...
local L = TRB.Localization

-- Warrior (Mainline): Rage, with Whirlwind's charges and an Enrage bar for Fury and the defensive buffs' bars for Protection.

---@class TRB.Classes.Mainline.Warrior.WarriorBaseSpells : TRB.Classes.SpecializationSpellsBase
---@field public executeMinimum TRB.Classes.SpellThreshold -- Implemented by specializations
---@field public executeMaximum TRB.Classes.SpellThreshold -- Implemented by specializations
---@field public hamstring TRB.Classes.SpellThreshold
---@field public impendingVictory TRB.Classes.SpellThreshold
---@field public shieldBlock TRB.Classes.SpellThreshold

---Adds the abilities every Warrior spec has to a new spell set.
---@param spells TRB.Classes.Mainline.Warrior.WarriorBaseSpells
local function FillWarriorBaseSpells(spells)
	spells.hamstring = TRB.Classes.SpellThreshold:New({
		id = 1715,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "hamstring",
		category = "utility",
		isTalent = false,
		baseline = true
	})
	spells.impendingVictory = TRB.Classes.SpellThreshold:New({
		id = 202168,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "impendingVictory",
		category = "utility",
		isTalent = true,
		hasCooldown = true
	})
	spells.shieldBlock = TRB.Classes.SpellThreshold:New({
		id = 2565,
		castId = 2565,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "shieldBlock",
		category = "defensive",
		buffId = 132404,
		isTalent = false,
		baseline = true,
		hasCooldown = true,
		rangeCheck = false,
		duration = 6
	})
end

---@class TRB.Classes.Mainline.Warrior.ArmsSpells : TRB.Classes.Mainline.Warrior.WarriorBaseSpells
---@field public improvedExecute TRB.Classes.SpellBase
---@field public slam TRB.Classes.SpellThreshold
---@field public whirlwind TRB.Classes.SpellThreshold
---@field public impendingVictory TRB.Classes.SpellThreshold
---@field public thunderClap TRB.Classes.SpellThreshold
---@field public mortalStrike TRB.Classes.SpellThreshold
---@field public rend TRB.Classes.SpellThreshold
---@field public cleave TRB.Classes.SpellThreshold

---Adds the Arms abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Warrior.ArmsSpells
local function FillArmsSpells(spells)
	FillWarriorBaseSpells(spells)

	--Warrior Class Baseline Abilities
	spells.executeMinimum = TRB.Classes.SpellThreshold:New({
		id = 163201,
		healthMinimum = 0.2,
		primaryResourceType = Enum.PowerType.Rage,
		primaryResourceTypeProperty = "minCost",
		settingKey = "executeMinimum",
		category = "execute",
		isTalent = false,
		baseline = true,
		hasCooldown = true,
		isSnowflake = true
	})
	spells.executeMaximum = TRB.Classes.SpellThreshold:New({
		id = 163201,
		healthMinimum = 0.2,
		primaryResourceType = Enum.PowerType.Rage,
		primaryResourceTypeProperty = "cost",
		settingKey = "executeMaximum",
		category = "execute",
		isTalent = false,
		baseline = true,
		hasCooldown = true,
		isSnowflake = true,
		canHaveAudioCue = false
	})
	spells.slam = TRB.Classes.SpellThreshold:New({
		id = 1464,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "slam",
		category = "offensive",
		isTalent = false,
		baseline = true,
		hasCooldown = false
	})
	spells.whirlwind = TRB.Classes.SpellThreshold:New({
		id = 1680,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "whirlwind",
		category = "offensive",
		isTalent = false,
		baseline = true,
		isSnowflake = true,
		rangeCheck = false
	})

	-- Arms Baseline Abilities

	-- Warrior Class Talents
	spells.impendingVictory = TRB.Classes.SpellThreshold:New({
		id = 202168,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "impendingVictory",
		category = "utility",
		isTalent = true,
		hasCooldown = true
	})
	spells.thunderClap = TRB.Classes.SpellThreshold:New({
		id = 6343,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "thunderClap",
		category = "offensive",
		isTalent = true,
		hasCooldown = true,
		rangeCheck = false
	})

	--Arms Talent abilities
	spells.mortalStrike = TRB.Classes.SpellThreshold:New({
		id = 12294,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "mortalStrike",
		category = "offensive",
		isTalent = true,
		hasCooldown = true
	})
	spells.improvedExecute = TRB.Classes.SpellBase:New({
		id = 316405,
		isTalent = true
	})
	spells.rend = TRB.Classes.SpellThreshold:New({
		id = 772,
		debuffId = 388539,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "rend",
		category = "offensive",
		isTalent = true,
		hasCooldown = false,
		baseDuration = 15,
		pandemic = true
	})
	spells.cleave = TRB.Classes.SpellThreshold:New({
		id = 845,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "cleave",
		category = "offensive",
		isTalent = true,
		hasCooldown = true,
		isSnowflake = true,
		rangeCheck = false
	})
end

---Gets built-in castbar channel tick profiles for Arms, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function ArmsTickProfiles()
	return {
		-- Demolish: 3 hits landing on a 4-tick rhythm, skipping the 3rd. No tick at start, no chaining.
		[436358] = { mode = "fixedCount", baseDuration = 2, tickCount = 4, skipTicks = { 3 } },
	}
end

-- Whether each Execute line was in range before the current channel, which reads Execute as unusable throughout.
local executeInRange = {}

---Execute is in range when usable or only short on Rage; a channel keeps the answer from before it began.
---@param line TRB.Classes.ThresholdLine
---@return boolean
local function IsExecuteInRange(line)
	if not line.state.snapshotData.attributes.isChanneling then
		executeInRange[line.spell.settingKey] = line:IsUsable() or line.spell:InsufficientPower()
	end
	return executeInRange[line.spell.settingKey] == true
end

---Short on Rage still draws the line; only an unusable Execute for another reason, such as the target's health, hides it.
---@param line TRB.Classes.ThresholdLine
local function ExecuteMinimum(line)
	local inRange = IsExecuteInRange(line)
	if line:IsUsable() then
		line:Over()
	elseif inRange then
		line:Under()
	else
		line:Hide()
	end
end

---Execute's maximum-cost line compares against secret Rage, so a curve colors it.
---@param line TRB.Classes.ThresholdLine
local function ExecuteMaximum(line)
	local inRange = IsExecuteInRange(line)
	if line:IsUsable() then
		line:ApplyCostCurve(1, line.resourceAmount)
	elseif inRange then
		line:Under()
	else
		line:Hide()
	end
end

---@type TRB.Classes.ThresholdSnowflakes
local armsSnowflakes = {
	spells = {
		executeMinimum = ExecuteMinimum,
		executeMaximum = ExecuteMaximum,
	},
	steadySpells = {
		whirlwind = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Warrior.ArmsSpells]]
			if line.data.talents:IsTalentActive(spells.cleave) then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
		cleave = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Warrior.ArmsSpells]]
			if not line.data.talents:IsTalentActive(spells.cleave) then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
	},
}

---@class TRB.Classes.Mainline.Warrior.FurySpells : TRB.Classes.Mainline.Warrior.WarriorBaseSpells
---@field public improvedWhirlwind TRB.Classes.SpellBase
---@field public unhinged TRB.Classes.SpellBase
---@field public enrage TRB.Classes.SpellBase
---@field public improvedExecute TRB.Classes.SpellBase
---@field public bladestorm TRB.Classes.SpellBase
---@field public slam TRB.Classes.SpellThreshold
---@field public impendingVictory TRB.Classes.SpellThreshold
---@field public thunderClap TRB.Classes.SpellThreshold
---@field public rampage TRB.Classes.SpellThreshold
---@field public execute TRB.Classes.SpellThreshold
---@field public suddenDeath TRB.Classes.SpellBase
---@field public crashingThunder TRB.Classes.SpellBase

---Adds the Fury abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Warrior.FurySpells
local function FillFurySpells(spells)
	FillWarriorBaseSpells(spells)

	--Warrior base abilities
	spells.execute = TRB.Classes.SpellThreshold:New({
		id = 5308,
		castId = 280735,
		healthMinimum = 0.2,
		primaryResourceType = Enum.PowerType.Rage,
		primaryResourceTypeProperty = "minCost",
		settingKey = "execute",
		category = "execute",
		isTalent = false,
		baseline = true,
		hasCooldown = true,
		isSnowflake = true
	})
	spells.executeMinimum = TRB.Classes.SpellThreshold:New({
		id = 5308,
		castId = 280735,
		healthMinimum = 0.2,
		primaryResourceType = Enum.PowerType.Rage,
		primaryResourceTypeProperty = "minCost",
		settingKey = "executeMinimum",
		category = "execute",
		isTalent = false,
		baseline = true,
		hasCooldown = true,
		isSnowflake = true
	})
	spells.executeMaximum = TRB.Classes.SpellThreshold:New({
		id = 5308,
		castId = 280735,
		healthMinimum = 0.2,
		primaryResourceType = Enum.PowerType.Rage,
		primaryResourceTypeProperty = "cost",
		settingKey = "executeMaximum",
		category = "execute",
		isTalent = false,
		baseline = true,
		hasCooldown = true,
		isSnowflake = true,
		canHaveAudioCue = false
	})
	spells.slam = TRB.Classes.SpellThreshold:New({
		id = 1464,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "slam",
		category = "offensive",
		isTalent = false,
		baseline = true,
		hasCooldown = false
	})
	spells.improvedWhirlwind = TRB.Classes.SpellBase:New({
		id = 85739,
		talentId = 12950,
		isTalent = true,
		duration = 20,
		maxStacks = 4,
		builderIds = {
			[190411] = true,	-- Whirlwind
		},
		spenderIds = {
			[5308] = true,		-- Execute
			[23881] = true, 	-- Bloodthirst
			[85288] = true, 	-- Raging Blow
			[184367] = true,	-- Rampage
			[202168] = true,	-- Impending Victory
			[280735] = true, 	-- Execute
			[335096] = true,	-- Bloodbath
			[335097] = true,	-- Crushing Blow
		}
	})
	
	--Fury base abilities
	-- id is the passive the Cooldown Manager keys its buff entry by; buffId is the aura that lands.
	spells.enrage = TRB.Classes.SpellBase:New({
		id = 184361,
		buffId = 184362,
		simpleBuff = "always",
		isTalent = false,
		baseline = true,
	})

	-- Warrior Class Talents
	spells.impendingVictory = TRB.Classes.SpellThreshold:New({
		id = 202168,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "impendingVictory",
		category = "utility",
		isTalent = true,
		hasCooldown = true
	})
	spells.thunderClap = TRB.Classes.SpellThreshold:New({
		id = 6343,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "thunderClap",
		category = "offensive",
		isTalent = true,
		hasCooldown = true,
		isSnowflake = true,
		rangeCheck = false
	})

	-- Fury Talent abilities
	
	--Talents
	spells.rampage = TRB.Classes.SpellThreshold:New({
		id = 184367,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "rampage",
		category = "offensive",
		isTalent = true,
		hasCooldown = false
	})
	spells.improvedExecute = TRB.Classes.SpellBase:New({
		id = 316402,
		isTalent = true
	})
	spells.suddenDeath = TRB.Classes.SpellBase:New({
		id = 280776,
		isTalent = true
	})
	
	spells.bladestorm = TRB.Classes.SpellBase:New({
		id = 446035,
		talentId = 227847,
		isTalent = true,
		duration = 4, -- hasted
		isHasted = true
	})

	-- Mountain Thane	
	spells.crashingThunder = TRB.Classes.SpellBase:New({
		id = 436707,
		isTalent = true,
		builderIds = {
			[6343] = true, 	-- Thunder Clap
			[435222] = true	-- Thunder Blast
		},
	})

	-- Slayer
	spells.unhinged = TRB.Classes.SpellBase:New({
		id = 386628,
		isTalent = true
	})
end

---Fury's own bar text values.
---@return table[]
local function FuryBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$wwCharges", description = L["WarriorFuryBarTextVariable_wwCharges"], printInSettings = true, color = false, stacks = "improvedWhirlwind", category = varCategory.RESOURCES },
		{ variable = "$whirlwindCharges", description = "", printInSettings = false, color = false, stacks = "improvedWhirlwind" },
		{ variable = "$wwTime", description = L["WarriorFuryBarTextVariable_wwTime"], printInSettings = true, color = false, timer = "improvedWhirlwind" },
		{ variable = "$whirlwindTime", description = "", printInSettings = false, color = false, timer = "improvedWhirlwind" },
		{ variable = "$enrageTime", description = L["WarriorFuryBarTextVariable_enrageTime"], printInSettings = true, color = false, timer = "enrage", secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	}
end

---@param line TRB.Classes.ThresholdLine
---@return boolean
local function HasImprovedExecute(line)
	local spells = line.data.spells --[[@as TRB.Classes.Mainline.Warrior.FurySpells]]
	return line.data.talents:IsTalentActive(spells.improvedExecute)
end

---@param line TRB.Classes.ThresholdLine
local function FuryExecute(line)
	if HasImprovedExecute(line) then
		line:Hide()
	else
		line:ColorByUsable()
	end
end

---@type TRB.Classes.ThresholdSnowflakes
local furySnowflakes = {
	steadySpells = {
		execute = FuryExecute,
		executeMinimum = FuryExecute,
		-- Improved Execute frees Execute's base cost but not the extra Rage it spends, so only this line stays, while Execute is usable.
		executeMaximum = function(line)
			if line:IsUsable() then
				line:ApplyCostCurve(1, line.resourceAmount)
			elseif HasImprovedExecute(line) then
				line:Hide()
			else
				line:Under()
			end
		end,
		thunderClap = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Warrior.FurySpells]]
			if line.data.talents:IsTalentActive(spells.crashingThunder) then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
	},
}

---@class TRB.Classes.Mainline.Warrior.ProtectionSpells : TRB.Classes.Mainline.Warrior.WarriorBaseSpells
---@field public enduringDefenses TRB.Classes.SpellBase
---@field public shieldCharge TRB.Classes.SpellBase
---@field public heavyRepercussions TRB.Classes.SpellBase
---@field public shieldSlam TRB.Classes.SpellBase
---@field public violentOutburst TRB.Classes.SpellBase
---@field public ignorePain TRB.Classes.SpellThreshold
---@field public revenge TRB.Classes.SpellThreshold
---@field public slam TRB.Classes.SpellThreshold
---@field public whirlwind TRB.Classes.SpellThreshold
---@field public suddenDeath TRB.Classes.SpellBase

---Adds the Protection abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Warrior.ProtectionSpells
local function FillProtectionSpells(spells)
	FillWarriorBaseSpells(spells)

	--Warrior base abilities	

	spells.executeMinimum = TRB.Classes.SpellThreshold:New({
		id = 163201,
		healthMinimum = 0.2,
		primaryResourceType = Enum.PowerType.Rage,
		primaryResourceTypeProperty = "minCost",
		settingKey = "executeMinimum",
		category = "execute",
		isTalent = false,
		baseline = true,
		isSnowflake = true
	})
	spells.executeMaximum = TRB.Classes.SpellThreshold:New({
		id = 163201,
		healthMinimum = 0.2,
		primaryResourceType = Enum.PowerType.Rage,
		primaryResourceTypeProperty = "cost",
		settingKey = "executeMaximum",
		category = "execute",
		isTalent = false,
		baseline = true,
		isSnowflake = true,
		canHaveAudioCue = false
	})

	spells.shieldBlock.hasCharges = true

	spells.slam = TRB.Classes.SpellThreshold:New({
		id = 1464,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "slam",
		category = "offensive",
		isTalent = false,
		baseline = true
	})
	spells.whirlwind = TRB.Classes.SpellThreshold:New({
		id = 1680,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "whirlwind",
		category = "offensive",
		isTalent = false,
		baseline = true,
		rangeCheck = false
	})

	-- Protection Abilites
	spells.enduringDefenses = TRB.Classes.SpellBase:New({
		id = 386027,
		isTalent = true,
		durationModPerRank = 1
	})
	spells.shieldCharge = TRB.Classes.SpellBase:New({
		id = 385952,
		castId = 385954,
		isTalent = true
	})
	spells.heavyRepercussions = TRB.Classes.SpellBase:New({
		id = 203177,
		isTalent = true,
		durationMod = 1
	})
	spells.shieldSlam = TRB.Classes.SpellBase:New({
		id = 23922,
		isTalent = false,
		baseline = true
	})

	spells.suddenDeath = TRB.Classes.SpellBase:New({
		id = 52437,
		talentId = 29725,
		isTalent = true
	})
	spells.ignorePain = TRB.Classes.SpellThreshold:New({
		id = 190456,
		castId = 190456,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "ignorePain",
		category = "defensive",
		isTalent = true,
		hasCooldown = true,
		duration = 12,
		rangeCheck = false,
		---@type TRB.Classes.BuffCustomProperty[]
		customPropertyDefinitions = {
			TRB.Classes.BuffCustomProperty:New(1, "number", "absorb", 1)
		}
	})
	spells.revenge = TRB.Classes.SpellThreshold:New({
		id = 6572,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "revenge",
		category = "offensive",
		isTalent = true,
		rangeCheck = false
	})

	spells.violentOutburst = TRB.Classes.SpellBase:New({
		id = 386478,
		talentId = 386477,
		isTalent = true,
		duration = 30
	})
end

---Protection's own bar text values.
---@return table[]
local function ProtectionBarTextValues()
	return {
		{ variable = "$ignorePainTime", description = L["WarriorProtectionBarTextVariable_ignorePainTime"], printInSettings = true, color = false, timer = "ignorePain" },
		-- Absorb pool has no source but the Cooldown Manager; the time above is snapshot-driven.
		{ variable = "$ignorePainAbsorb", description = L["WarriorProtectionBarTextVariable_ignorePainAbsorb"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$shieldBlockTime", description = L["WarriorProtectionBarTextVariable_shieldBlockTime"], printInSettings = true, color = false, timer = "shieldBlock" },
		{ variable = "$shieldBlockCharges", description = L["WarriorProtectionBarTextVariable_shieldBlockCharges"], printInSettings = true, color = false, secret = true },
		{ variable = "$shieldBlockMaxCharges", description = L["WarriorProtectionBarTextVariable_shieldBlockMaxCharges"], printInSettings = true, color = false, secret = true },
		{ variable = "$voTime", description = L["WarriorProtectionBarTextVariable_voTime"], printInSettings = true, color = false, timer = "violentOutburst" },
		{ variable = "$violentOutburstTime", description = "", printInSettings = false, color = false, timer = "violentOutburst" },
	}
end

---Gets built-in castbar channel tick profiles for Protection, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function ProtectionTickProfiles()
	return {
		-- Demolish: 3 hits landing on a 4-tick rhythm, skipping the 3rd. No tick at start, no chaining.
		[436358] = { mode = "fixedCount", baseDuration = 2, tickCount = 4, skipTicks = { 3 } },
	}
end

---@type TRB.Classes.ThresholdSnowflakes
local protectionSnowflakes = {
	spells = {
		executeMinimum = ExecuteMinimum,
		executeMaximum = ExecuteMaximum,
	},
}

TRB.Templates.Classes:DefineClass("warrior", {
	arms = {
		archetype = "rage",
		spells = FillArmsSpells,
		icons = { "cleave", "impendingVictory", "mortalStrike", "rend", "shieldBlock", "slam", "whirlwind" },
		castingLabel = false,
		tickProfiles = ArmsTickProfiles,
		thresholdSnowflakes = armsSnowflakes,
	},
	fury = {
		archetype = "rage",
		spells = FillFurySpells,
		icons = {
			"bladestorm", "enrage", "execute", "impendingVictory", "shieldBlock", "slam",
			{ spell = "improvedWhirlwind", names = { "whirlwind" } },
		},
		buffs = { "bladestorm", "enrage", "improvedWhirlwind", "suddenDeath" },
		barTextValues = FuryBarTextValues,
		indicators = {
			{
				key = "enrage",
				buff = "enrage",
				gate = true,
				color = "FFFFCC55",
				targets = { rageBar = { bar = true } },
				label = L["WarriorFuryCheckboxEnrage"],
				tooltip = L["WarriorFuryIndicatorEnrageTooltip"],
				colorLabel = L["WarriorFuryIndicatorEnrageColor"],
				cdm = TRB.Data.constants.cdmDependency.REQUIRED,
			},
			{
				key = "zeroStackBackground",
				gate = "improvedWhirlwind",
				color = "FF333333",
				targets = { whirlwindBar = { background = true } },
				modifiers = { onlyInCombat = true },
				label = L["WarriorFuryCheckboxZeroStackBackground"],
				tooltip = L["WarriorFuryIndicatorZeroStackBackgroundTooltip"],
				colorLabel = L["WarriorFuryIndicatorZeroStackBackgroundColor"],
			},
		},
		thresholdSnowflakes = furySnowflakes,
		secondary = {
			resourceType = "WhirlwindCharges",
			name = L["ResourceWarriorWhirlwind"],
			tabLabel = L["TabWhirlwind"],
			frameName = "TwintopResourceBarFrame_Secondary",
			colorTarget = { key = "whirlwindBar", label = L["BarNameWhirlwindBar"] },
			maxNodes = 4,
			buff = "improvedWhirlwind",
			nodeLabels = { L["WhirlwindCharge1"], L["WhirlwindCharge2"], L["WhirlwindCharge3"], L["WhirlwindCharge4"] },
			nodeFrame = "Whirlwind_Charge",
			descriptor = { colorsBarKey = "whirlwind" },
		},
		bars = {
			{
				key = "enrage",
				frameName = "TwintopResourceBarFrame_Enrage",
				maxNodes = 1,
				colorTarget = "enrageBar",
				smooth = true,
				startsHidden = true,
				anchors = { { label = L["EnrageBar"], frame = "EnrageBar" } },
			},
		},
	},
	protection = {
		archetype = "rage",
		spells = FillProtectionSpells,
		icons = { "ignorePain", "impendingVictory", "shieldBlock", "slam", "suddenDeath", "violentOutburst" },
		buffs = { "suddenDeath", "violentOutburst" },
		barTextValues = ProtectionBarTextValues,
		indicators = {
			{
				key = "violentOutburst",
				buff = "violentOutburst",
				color = "FF00FF00",
				targets = { rageBar = { border = true } },
				label = L["WarriorIndicatorViolentOutburst"],
				tooltip = L["WarriorIndicatorViolentOutburstTooltip"],
				colorLabel = L["WarriorIndicatorViolentOutburstColor"],
			},
		},
		tickProfiles = ProtectionTickProfiles,
		thresholdSnowflakes = protectionSnowflakes,
		bars = {
			{
				key = "defensives",
				name = L["TabDefensives"],
				frameName = "TwintopResourceBarFrame_Defensives",
				maxNodes = 3,
				resourceType = "DefensiveBuffs",
				colorTarget = {
					nodes = {
						{ key = "defensivesIgnorePainTimeBar", label = L["BarNameDefensivesIgnorePainTimeBar"] },
						{ key = "defensivesIgnorePainAbsorbBar", label = L["BarNameDefensivesIgnorePainAbsorbBar"] },
						{ key = "defensivesShieldBlockBar", label = L["BarNameDefensivesShieldBlockBar"] },
					},
				},
				smooth = true,
				allowContainerAnchor = false,
				anchors = {
					{ label = L["IgnorePainTime"], frame = "IgnorePain" },
					{ label = L["IgnorePainAbsorb"], frame = "IgnorePainAbsorb" },
					{ label = L["ShieldBlock"], frame = "ShieldBlock" },
				},
			},
		},
		audioCues = {
			builtIns = {
				{
					id = "violentOutburst",
					label = L["WarriorAudioViolentOutburstProc"],
					trigger = L["WarriorAudioTriggerViolentOutburst"],
					tooltip = L["WarriorAudioCheckboxViolentOutburstTooltip"],
					sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\AirHorn.ogg",
					soundName = L["LSMSoundAirHorn"],
				},
			},
		},
		descriptor = { cooldownSpells = { "shieldBlock" } },
	},
})
