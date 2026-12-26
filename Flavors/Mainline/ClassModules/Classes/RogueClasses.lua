local _, TRB = ...
local L = TRB.Localization

-- Rogue (Mainline): Energy and Combo Points.

---@class TRB.Classes.Mainline.Rogue.RogueBaseSpells : TRB.Classes.SpecializationSpellsBase
---@field public subterfuge TRB.Classes.SpellBase
---@field public adrenalineRush TRB.Classes.SpellBase
---@field public echoingReprimand TRB.Classes.SpellBase
---@field public crimsonVial TRB.Classes.SpellThreshold
---@field public distract TRB.Classes.SpellThreshold
---@field public feint TRB.Classes.SpellThreshold
---@field public sap TRB.Classes.SpellThreshold
---@field public cheapShot TRB.Classes.SpellComboPointThreshold
---@field public kidneyShot TRB.Classes.SpellComboPointThreshold
---@field public sliceAndDice TRB.Classes.SpellComboPointThreshold
---@field public shiv TRB.Classes.SpellComboPointThreshold
---@field public gouge TRB.Classes.SpellComboPointThreshold
---@field public dismantle TRB.Classes.SpellThreshold
---@field public deathFromAbove TRB.Classes.SpellThreshold

---Adds the abilities every Rogue spec has to a new spell set.
---@param spells TRB.Classes.Mainline.Rogue.RogueBaseSpells
local function FillRogueBaseSpells(spells)
    -- Rogue Class Baseline Abilities
    spells.cheapShot = TRB.Classes.SpellComboPointThreshold:New({
        id = 1833,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        stealth = true,
        settingKey = "cheapShot",
        hasCooldown = true,
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    spells.crimsonVial = TRB.Classes.SpellThreshold:New({
        id = 185311,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "crimsonVial",
        hasCooldown = true,
        cooldown = 30,
        baseline = true,
        rangeCheck = false,
        category = "defensive"
    })
    spells.distract = TRB.Classes.SpellThreshold:New({
        id = 1725,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 0,
        settingKey = "distract",
        hasCooldown = true,
        cooldown = 30,
        baseline = true,
        rangeCheck = false,
        category = "utility"
    })
    spells.kidneyShot = TRB.Classes.SpellComboPointThreshold:New({
        id = 408,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "kidneyShot",
        hasCooldown = true,
        cooldown = 20,
        baseline = true,
        category = "offensive"
    })
    spells.sliceAndDice = TRB.Classes.SpellComboPointThreshold:New({
        id = 315496,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "sliceAndDice",
        hasCooldown = false,
        isSnowflake = true,
        baseline = true,
        rangeCheck = false,
        category = "offensive"
    })
    spells.feint = TRB.Classes.SpellThreshold:New({
        id = 1966,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "feint",
        hasCooldown = true,
        cooldown = 15,
        hasCharges = true,
        isTalent = false,
        baseline = true,
        rangeCheck = false,
        category = "defensive"
    })

    --Rogue Talent Abilities
    spells.shiv = TRB.Classes.SpellComboPointThreshold:New({
        id = 5938,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "shiv",
        hasCooldown = true,
        isTalent = true,
        category = "offensive"
    })
    spells.sap = TRB.Classes.SpellThreshold:New({ -- Baseline
        id = 6770,
        primaryResourceType = Enum.PowerType.Energy,
        stealth = true,
        settingKey = "sap",
        baseline = true,
        category = "utility"
    })
    spells.gouge = TRB.Classes.SpellComboPointThreshold:New({
        id = 1776,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "gouge",
        hasCooldown = true,
        cooldown = 15,
        isTalent = true,
        category = "utility"
    })
    spells.subterfuge = TRB.Classes.SpellBase:New({
        id = 115192,
        isTalent = true
    })

    spells.adrenalineRush = TRB.Classes.SpellBase:New({
        id = 13750
    })

    -- PvP
    spells.deathFromAbove = TRB.Classes.SpellComboPointThreshold:New({
        id = 269513,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "deathFromAbove",
        comboPoints = true,
        hasCooldown = true,
        isPvp = true,
        category = "pvp"
    })
    spells.dismantle = TRB.Classes.SpellThreshold:New({
        id = 207777,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "dismantle",
        hasCooldown = true,
        isPvp = true,
        category = "pvp"
    })
    spells.echoingReprimand = TRB.Classes.SpellBase:New({
        id = 470671
    })
end

---@class TRB.Classes.Mainline.Rogue.AssassinationSpells : TRB.Classes.Mainline.Rogue.RogueBaseSpells
---@field public improvedGarrote TRB.Classes.SpellBase
---@field public blindside TRB.Classes.SpellBase
---@field public ambush TRB.Classes.SpellComboPointThreshold
---@field public envenom TRB.Classes.SpellComboPointThreshold
---@field public fanOfKnives TRB.Classes.SpellComboPointThreshold
---@field public garrote TRB.Classes.SpellComboPointThreshold
---@field public mutilate TRB.Classes.SpellComboPointThreshold
---@field public poisonedKnife TRB.Classes.SpellComboPointThreshold
---@field public rupture TRB.Classes.SpellComboPointThreshold
---@field public crimsonTempest TRB.Classes.SpellComboPointThreshold
---@field public kingsbane TRB.Classes.SpellComboPointThreshold

---Adds the Assassination abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Rogue.AssassinationSpells
local function FillAssassinationSpells(spells)
    FillRogueBaseSpells(spells)

    -- Rogue Class Baseline Abilities
    spells.ambush = TRB.Classes.SpellComboPointThreshold:New({
        id = 8676,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 2,
        stealth = true,
        settingKey = "ambush",
        baseline = true,
        category = "offensive"
    })
    spells.shiv.baseline = true

    -- Assassination Baseline Abilities
    spells.envenom = TRB.Classes.SpellComboPointThreshold:New({
        id = 32645,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "envenom",
        baseline = true,
        category = "offensive"
    })
    spells.fanOfKnives = TRB.Classes.SpellComboPointThreshold:New({
        id = 51723,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "fanOfKnives",
        baseline = true,
        rangeCheck = false,
        category = "offensive"
    })
    spells.garrote = TRB.Classes.SpellComboPointThreshold:New({
        id = 703,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "garrote",
        hasCooldown = true,
        cooldown = 6,
        baseDuration = 18,
        baseline = true,
        isSnowflake = true,
        pandemic = true,
        category = "offensive"
    })
    spells.mutilate = TRB.Classes.SpellComboPointThreshold:New({
        id = 1329,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 2,
        settingKey = "mutilate",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    spells.poisonedKnife = TRB.Classes.SpellComboPointThreshold:New({
        id = 185565,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "poisonedKnife",
        baseline = true,
        category = "offensive"
    })
    spells.rupture = TRB.Classes.SpellComboPointThreshold:New({
        id = 1943,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "rupture",
        baseline = true,
        category = "offensive"
    })

    spells.crimsonTempest = TRB.Classes.SpellComboPointThreshold:New({
        id = 1247227,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "crimsonTempest",
        isTalent = true,
        rangeCheck = false,
        category = "offensive"
    })
    spells.improvedGarrote = TRB.Classes.SpellBase:New({
        id = 381632,
        stealthBuffId = 392401,
        buffId = 392403,
        isTalent = true
    })
    -- TODO: Add Doomblade as a bleed
    spells.blindside = TRB.Classes.SpellBase:New({
        id = 121153,
        duration = 10,
        isTalent = true
    })
    spells.kingsbane = TRB.Classes.SpellComboPointThreshold:New({
        id = 385627,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "kingsbane",
        hasCooldown = true,
        cooldown = 60,
        isTalent = true,
        category = "offensive"
    })
end

---@class TRB.Classes.Mainline.Rogue.ThresholdState : TRB.Classes.ThresholdState
---@field public stealthViaBuff boolean # A buff lets stealth abilities be cast out of stealth

---Out of stealth, a stealth ability draws only while a buff lets it be cast. Returns true when it handled the line.
---@param line TRB.Classes.ThresholdLine
---@return boolean
local function StealthViaBuff(line)
	if line.state.isStealthed then
		return false
	end
	if (line.state --[[@as TRB.Classes.Mainline.Rogue.ThresholdState]]).stealthViaBuff then
		line:ColorByUsable()
	else
		line:Hide()
	end
	return true
end

---@param line TRB.Classes.ThresholdLine
local function CoupDeGrace(line)
	if not line.state.snapshotData.attributes.coupDeGraceActive then
		line:Hide()
	elseif line.state.settings.colors.threshold.special.enabled then
		line:Special("special")
	else
		line:Over()
	end
end

---The special color while a buff empowers the ability, otherwise the usual usable colors.
---@param line TRB.Classes.ThresholdLine
---@param buffSpell TRB.Classes.SpellBase
local function SpecialWhileBuffed(line, buffSpell)
	if line.state.settings.colors.threshold.special.enabled and line.state.snapshotData.snapshots[buffSpell.id].buff.isActive then
		line:Special("special")
	else
		line:ColorByUsable()
	end
end

---@param line TRB.Classes.ThresholdLine
---@return boolean
local function EchoingReprimand(line)
	local spells = line.data.spells --[[@as TRB.Classes.Mainline.Rogue.RogueBaseSpells]]
	if line.state.settings.colors.threshold.echoingReprimand.enabled and line.state.snapshotData.snapshots[spells.echoingReprimand.id].buff.isActive then
		line:Special("echoingReprimand")
		return true
	end
	return false
end

---@type TRB.Classes.ThresholdSnowflakes
local assassinationSnowflakes = {
	before = {
		stealth = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Rogue.AssassinationSpells]]
			-- Blindside lets Ambush be cast out of stealth.
			if line.spell.id == spells.ambush.id and not line.state.isStealthed
				and not (line.state --[[@as TRB.Classes.Mainline.Rogue.ThresholdState]]).stealthViaBuff and line.state.snapshotData.snapshots[spells.blindside.id].buff.isActive then
				line:Over()
				return true
			end
			return StealthViaBuff(line)
		end,
	},
	steadySpells = {
		sliceAndDice = TRB.Classes.ThresholdLine.ColorByUsable,
	},
	spells = {
		garrote = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Rogue.AssassinationSpells]]
			if line.state.snapshotData.snapshots[spells.improvedGarrote.id].buff.isActive then
				line:Special("special")
			else
				line:ColorByCooldown()
			end
		end,
		mutilate = function(line)
			if not EchoingReprimand(line) then
				line:ColorByUsable()
			end
		end,
	},
	finisher = TRB.Classes.ThresholdLine.UnusableWithoutComboPoints,
}

---@class TRB.Classes.Mainline.Rogue.OutlawSpells : TRB.Classes.Mainline.Rogue.RogueBaseSpells
---@field public opportunity TRB.Classes.SpellBase
---@field public restlessBlades TRB.Classes.SpellBase
---@field public oneOfAKind TRB.Classes.SpellBase
---@field public doubleTrouble TRB.Classes.SpellBase
---@field public tripleThreat TRB.Classes.SpellBase
---@field public jackpot TRB.Classes.SpellBase
---@field public dragonBoneDice TRB.Classes.SpellBase
---@field public bladeRush TRB.Classes.SpellBase
---@field public keepItRolling TRB.Classes.SpellBase
---@field public floatLikeAButterfly TRB.Classes.SpellBase
---@field public bladeFlurry TRB.Classes.SpellThreshold
---@field public rollTheBones TRB.Classes.SpellThreshold
---@field public deathFromAbove TRB.Classes.SpellThreshold
---@field public ambush TRB.Classes.SpellComboPointThreshold
---@field public betweenTheEyes TRB.Classes.SpellComboPointThreshold
---@field public dispatch TRB.Classes.SpellComboPointThreshold
---@field public pistolShot TRB.Classes.SpellComboPointThreshold
---@field public sinisterStrike TRB.Classes.SpellComboPointThreshold
---@field public coupDeGrace TRB.Classes.SpellComboPointThreshold
---@field public killingSpree TRB.Classes.SpellComboPointThreshold

---Adds the Outlaw abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Rogue.OutlawSpells
local function FillOutlawSpells(spells)
    FillRogueBaseSpells(spells)

    -- Rogue Class Baseline Abilities
    spells.ambush = TRB.Classes.SpellComboPointThreshold:New({
        id = 8676,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 2,
        stealth = true,
        settingKey = "ambush",
        baseline = true,
        category = "offensive"
    })
    
    -- Outlaw Baseline Abilities
    spells.betweenTheEyes = TRB.Classes.SpellComboPointThreshold:New({
        id = 315341,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "betweenTheEyes",
        hasCooldown = true,
        isSnowflake = true,
        cooldown = 45,
        cooldownWindowColor = "restlessBlades",
        baseline = true,
        category = "offensive"
    })
    spells.dispatch = TRB.Classes.SpellComboPointThreshold:New({
        id = 2098,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "dispatch",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    spells.pistolShot = TRB.Classes.SpellComboPointThreshold:New({
        id = 185763,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "pistolShot",
        hasCooldown = false,
        isSnowflake = true,
        baseline = true,
        category = "offensive"
    })
    spells.sinisterStrike = TRB.Classes.SpellComboPointThreshold:New({
        id = 193315,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "sinisterStrike",
        hasCooldown = false,
        isSnowflake = true,
        baseline = true,
        category = "offensive"
    })
    spells.opportunity = TRB.Classes.SpellBase:New({
        id = 195627,
        baseline = true,
        isTalent = true
    })
    spells.bladeFlurry = TRB.Classes.SpellThreshold:New({
        id = 13877,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "bladeFlurry",
        hasCooldown = true,
        cooldown = 30,
        cooldownWindowColor = "restlessBlades",
        baseline = true,
        isTalent = true,
        rangeCheck = false,
        category = "offensive"
    })

    -- Outlaw Spec Abilities
    spells.adrenalineRush.attributes.cooldownWindowColor = "restlessBlades"
    spells.adrenalineRush.isTalent = true

    spells.restlessBlades = TRB.Classes.SpellBase:New({
        id = 79096,
        isTalent = true,
        cooldownReductionPerComboPoint = 1
    })
    spells.rollTheBones = TRB.Classes.SpellThreshold:New({
        id = 1214909,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "rollTheBones",
        hasCooldown = true,
        cooldown = 45,
        cooldownWindowColor = "restlessBlades",
        rangeCheck = false,
        category = "utility"
    })

    -- Roll the Bones outcomes
    spells.oneOfAKind = TRB.Classes.SpellBase:New({
        id = 1214933,
        duration = 30,
        outcomeLevel = 1
    })
    spells.doubleTrouble = TRB.Classes.SpellBase:New({
        id = 1214934,
        duration = 30,
        outcomeLevel = 2
    })
    spells.tripleThreat = TRB.Classes.SpellBase:New({
        id = 1214935,
        duration = 30,
        outcomeLevel = 3,
        restlessBladesBonus = 0.3
    })
    spells.jackpot = TRB.Classes.SpellBase:New({
        id = 1214937,
        duration = 30,
        outcomeLevel = 4,
        restlessBladesBonus = 0.3
    })
    spells.dragonBoneDice = TRB.Classes.SpellBase:New({
        id = 1259481,
        isTalent = true,
        restlessBladesBonus = 0.1
    })
    spells.bladeRush = TRB.Classes.SpellBase:New({
        id = 271877,
        isTalent = true,
        resource = 25,
        duration = 5,
        cooldown = 45
    })
    spells.keepItRolling = TRB.Classes.SpellBase:New({
        id = 381989,
        isTalent = true,
        duration = 30,
        cooldown = 60 * 7
    })
    spells.killingSpree = TRB.Classes.SpellComboPointThreshold:New({
        id = 51690,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "killingSpree",
        comboPoints = true,
        hasCooldown = true,
        isTalent = true,
        cooldown = 90,
        cooldownWindowColor = "restlessBlades",
        rangeCheck = false,
        category = "offensive"
    })
    spells.floatLikeAButterfly = TRB.Classes.SpellBase:New({
        id = 354897,
        isTalent = true
    })
    spells.feint.attributes.cooldownWindowColor = "restlessBlades"
    spells.feint.attributes.floatLikeAButterfly = true

    -- Trickster
    spells.coupDeGrace = TRB.Classes.SpellComboPointThreshold:New({
        id = 441776,
        talentId = 441423,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "coupDeGrace",
        isTalent = true,
        isSnowflake = true,
        category = "offensive"
    })
end

---Outlaw's own bar text values.
---@return table[]
local function OutlawBarTextValues()
	local logicTypes = TRB.Functions.BarText.VariableLogicType
	return {
		{ variable = "$rtbBuffTime", description = L["RogueOutlawBarTextVariable_rtbOutcomeTime"], printInSettings = true, color = false },
		{ variable = "$rtbBuffName", description = L["RogueOutlawBarTextVariable_rtbOutcomeName"], printInSettings = true, color = false,
			logicType = logicTypes.TEXT, booleanCheck = true, comparisonUsable = false },
		{ variable = "$rtbBuffLevel", description = L["RogueOutlawBarTextVariable_rtbOutcomeLevel"], printInSettings = true, color = false,
			logicType = logicTypes.INTEGER, booleanCheck = true },
		{ variable = "$oneOfAKindTime", timer = "oneOfAKind", description = L["RogueOutlawBarTextVariable_oneOfAKindTime"], printInSettings = true, color = false },
		{ variable = "$doubleTroubleTime", timer = "doubleTrouble", description = L["RogueOutlawBarTextVariable_doubleTroubleTime"], printInSettings = true, color = false },
		{ variable = "$tripleThreatTime", timer = "tripleThreat", description = L["RogueOutlawBarTextVariable_tripleThreatTime"], printInSettings = true, color = false },
		{ variable = "$jackpotTime", timer = "jackpot", description = L["RogueOutlawBarTextVariable_jackpotTime"], printInSettings = true, color = false },
	}
end

---Gets built-in castbar channel tick profiles for Outlaw, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function OutlawTickProfiles()
	return {
		-- Killing Spree
		[51690] = { mode = "fixedCount", baseTickRate = 0.5, tickCountSource = "comboPointsSpent", bonusTicksPerChargedPoint = 2 },
    }
end

---@type TRB.Classes.ThresholdSnowflakes
local outlawSnowflakes = {
	before = { stealth = StealthViaBuff },
	steadySpells = {
		betweenTheEyes = TRB.Classes.ThresholdLine.ColorByCooldown,
		sliceAndDice = TRB.Classes.ThresholdLine.ColorByUsable,
	},
	spells = {
		sinisterStrike = function(line)
			if EchoingReprimand(line) then
				return
			end
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Rogue.OutlawSpells]]
			-- Double Trouble and every higher outcome add a combo point to each strike.
			if line.state.settings.colors.threshold.special.enabled and line.state.snapshotData.attributes.rollTheBonesLevel >= spells.doubleTrouble.attributes.outcomeLevel then
				line:Special("special")
			else
				line:ColorByUsable()
			end
		end,
		pistolShot = function(line)
			SpecialWhileBuffed(line, (line.data.spells --[[@as TRB.Classes.Mainline.Rogue.OutlawSpells]]).opportunity)
		end,
		dispatch = function(line)
			if line.state.snapshotData.attributes.coupDeGraceActive then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
		coupDeGrace = CoupDeGrace,
	},
	finisher = TRB.Classes.ThresholdLine.UnusableWithoutComboPoints,
	-- Restless Blades: a finisher with the current Combo Points would bring the ability off cooldown.
	cooldownColor = {
		applies = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Rogue.OutlawSpells]]
			return line.state.settings.colors.threshold.restlessBlades.enabled
				and (not line.spell.attributes.floatLikeAButterfly or line.data.talents:IsTalentActive(spells.floatLikeAButterfly))
		end,
		getSeconds = function(state)
			local attributes = state.snapshotData.attributes
			return (attributes.resource2 or 0) * attributes.restlessBladesSecondsPerComboPoint
		end,
	},
}

---@class TRB.Classes.Mainline.Rogue.SubtletySpells : TRB.Classes.Mainline.Rogue.RogueBaseSpells
---@field public shadowTechniques TRB.Classes.SpellBase
---@field public symbolsOfDeath TRB.Classes.SpellBase
---@field public shadowBlades TRB.Classes.SpellBase
---@field public shotInTheDark TRB.Classes.SpellBase
---@field public flagellation TRB.Classes.SpellBase
---@field public silentStorm TRB.Classes.SpellBase
---@field public finalityBlackPowder TRB.Classes.SpellBase
---@field public finalityEviscerate TRB.Classes.SpellBase
---@field public finalityRupture TRB.Classes.SpellBase
---@field public inevitability TRB.Classes.SpellBase
---@field public shadowDance TRB.Classes.SpellBase
---@field public gloomblade TRB.Classes.SpellThreshold
---@field public eviscerate TRB.Classes.SpellComboPointThreshold
---@field public backstab TRB.Classes.SpellComboPointThreshold
---@field public blackPowder TRB.Classes.SpellComboPointThreshold
---@field public shadowstrike TRB.Classes.SpellComboPointThreshold
---@field public shurikenStorm TRB.Classes.SpellComboPointThreshold
---@field public shurikenToss TRB.Classes.SpellComboPointThreshold
---@field public secretTechnique TRB.Classes.SpellComboPointThreshold
---@field public goremawsBite TRB.Classes.SpellComboPointThreshold
---@field public killingSpree TRB.Classes.SpellComboPointThreshold
---@field public coupDeGrace TRB.Classes.SpellComboPointThreshold

---Adds the Subtlety abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Rogue.SubtletySpells
local function FillSubtletySpells(spells)
    FillRogueBaseSpells(spells)

    -- Shot in the Dark gives Subtlety a second charge while it lasts.
    spells.cheapShot.hasCharges = true

    spells.eviscerate = TRB.Classes.SpellComboPointThreshold:New({ -- This is technically a Rogue ability but is missing from the other specs
        id = 196819,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "eviscerate",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })

    -- Subtlety Baseline Abilities
    spells.backstab = TRB.Classes.SpellComboPointThreshold:New({
        id = 53,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "backstab",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    spells.blackPowder = TRB.Classes.SpellComboPointThreshold:New({
        id = 319175,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "blackPowder",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    spells.shadowstrike = TRB.Classes.SpellComboPointThreshold:New({
        id = 185438,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 2,
        stealth = true,
        settingKey = "shadowstrike",
        baseline = true,
        category = "offensive"
    })
    spells.shurikenStorm = TRB.Classes.SpellComboPointThreshold:New({
        id = 197835,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "shurikenStorm",
        baseline = true,
        isSnowflake = true,
        rangeCheck = false,
        category = "offensive"
    })
    spells.shurikenToss = TRB.Classes.SpellComboPointThreshold:New({
        id = 114014,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "shurikenToss",
        baseline = true,
        category = "offensive"
    })
    spells.shadowTechniques = TRB.Classes.SpellBase:New({
        id = 196911
    })
    spells.symbolsOfDeath = TRB.Classes.SpellBase:New({
        id = 212283,
        baseline = true
    })
    spells.shadowDance = TRB.Classes.SpellBase:New({
        id = 185422,
        baseline = true
    })

    -- Subtlety Spec Abilities		
    --TODO: Do something with this tracking!	
    spells.shadowBlades = TRB.Classes.SpellBase:New({
        id = 121471,
        isTalent = true
    })
    spells.gloomblade = TRB.Classes.SpellThreshold:New({
        id = 200758,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "gloomblade",
        isTalent = true,
        isSnowflake = true,
        category = "offensive"
    })
    spells.secretTechnique = TRB.Classes.SpellComboPointThreshold:New({
        id = 280719,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "secretTechnique",
        hasCooldown = true,
        baseline = true,
        category = "offensive"
    })
    spells.goremawsBite = TRB.Classes.SpellComboPointThreshold:New({
        id = 426591,
        buffId = 426593,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 3,
        settingKey = "goremawsBite",
        hasCooldown = true,
        isTalent = true,
        category = "offensive"
    })
    spells.shotInTheDark = TRB.Classes.SpellBase:New({
        id = 257506,
        isTalent = true,
        simpleBuff = "always"
    })
    spells.flagellation = TRB.Classes.SpellBase:New({
        id = 384631,
        isTalent = true
    })
    spells.silentStorm = TRB.Classes.SpellBase:New({
        id = 385727,
        simpleBuff = "always"
    })
    spells.finalityBlackPowder = TRB.Classes.SpellBase:New({
        id = 385948,
        simpleBuff = "always"
    })
    spells.finalityEviscerate = TRB.Classes.SpellBase:New({
        id = 385949,
        simpleBuff = "always"
    })
    spells.finalityRupture = TRB.Classes.SpellBase:New({
        id = 385951,
        simpleBuff = "always"
    })
    spells.inevitability = TRB.Classes.SpellBase:New({
        id = 382512,
        isTalent = true
    })
    -- Trickster
    spells.coupDeGrace = TRB.Classes.SpellComboPointThreshold:New({
        id = 441776,
        talentId = 441423,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "coupDeGrace",
        isTalent = true,
        isSnowflake = true,
        category = "offensive"
    })
end

---@type TRB.Classes.ThresholdSnowflakes
local subtletySnowflakes = {
	before = { stealth = StealthViaBuff },
	steadySpells = {
		sliceAndDice = TRB.Classes.ThresholdLine.ColorByUsable,
		backstab = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]
			if line.data.talents:IsTalentActive(spells.gloomblade) then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
	},
	spells = {
		gloomblade = function(line)
			if not EchoingReprimand(line) then
				line:ColorByUsable()
			end
		end,
		cheapShot = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]
			if line.state.snapshotData.snapshots[spells.shotInTheDark.id].buff.isActive then
				line:Special("over")
			else
				line:ColorByCooldown()
			end
		end,
		shurikenStorm = function(line)
			SpecialWhileBuffed(line, (line.data.spells --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]).silentStorm)
		end,
		blackPowder = function(line)
			SpecialWhileBuffed(line, (line.data.spells --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]).finalityBlackPowder)
		end,
		eviscerate = function(line)
			if line.state.snapshotData.attributes.coupDeGraceActive then
				line:Hide()
			else
				SpecialWhileBuffed(line, (line.data.spells --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]).finalityEviscerate)
			end
		end,
		coupDeGrace = CoupDeGrace,
	},
	finisher = function(line)
		line:UnusableWithoutComboPoints()
		local spells = line.data.spells --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]
		if line.color ~= line.state.settings.colors.threshold.special.color and line.state.snapshotData.snapshots[spells.goremawsBite.id].buff.isActive
			and (line.snapshot == nil or line.snapshot.cooldown:IsUsable()) and line:IsUsable() then
			line:Over()
		end
	end,
}

---@type TRB.Classes.AudioCueCounterSource
local comboPointCounter = {
	id = "comboPoints",
	label = L["RogueAudioCueSourceComboPoints"],
	description = L["RogueAudioCueSourceComboPointsDescription"],
	sliderLabel = L["RogueComboPointThresholdSliderTitle"],
	defaultName = L["RogueAudioCueComboPointDefaultName"],
	min = 0,
	max = 7,
	step = 1,
	decimals = 0,
	compare = "atLeast",
	requiresCombat = true,
	legacyIds = { "comboPointThreshold1", "comboPointThreshold2" },
	defaultCues = {
		{
			id = "comboPointThreshold1",
			name = L["RogueAudioComboPointThreshold1"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 3,
		},
		{
			id = "comboPointThreshold2",
			name = L["RogueAudioComboPointThreshold2"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 5,
		},
	},
}

local comboPointLabels = { L["ComboPoint1"], L["ComboPoint2"], L["ComboPoint3"], L["ComboPoint4"], L["ComboPoint5"], L["ComboPoint6"], L["ComboPoint7"] }

---A spec's Combo Points bar. It starts with 5 nodes and grows with the talents that raise the maximum.
---@param most integer # the most Combo Points the spec can have
---@return TRB.Templates.ArchetypeSecondary
local function ComboPoints(most)
	return {
		resourceType = "ComboPoints",
		name = L["ResourceComboPoints"],
		colorLabels = {
			header = L["ComboPointColorsHeader"],
			sameColor = L["ComboPointCheckboxUseHighestForAll"],
			sameColorTooltip = L["ComboPointCheckboxUseHighestForAllTooltip"],
			border = L["ComboPointColorPickerBorder"],
			background = L["ComboPointColorPickerBackground"],
		},
		colors = {
			{ key = "base" },
			{
				key = "fiveComboPoints",
				color = "FF99FF00",
				label = L["ComboPointColorPickerFive"],
				checkbox = { key = "override", inColor = true, default = true, label = L["ComboPointCheckboxFiveOverride"], tooltip = L["ComboPointCheckboxFiveOverrideTooltip"] },
			},
			{ key = "penultimate", label = L["ComboPointColorPickerPenultimate"] },
			{ key = "final", label = L["ComboPointColorPickerFinal"] },
			{ key = "echoingReprimand", color = "FF68CCEF", label = L["RogueColorPickerEchoingReprimand"] },
		},
		nodeLabels = { unpack(comboPointLabels, 1, most) },
		maxNodes = 5,
		powerType = Enum.PowerType.ComboPoints,
		variable = "comboPoints",
		labels = { value = L["RogueAssassinationBarTextVariable_comboPoints"], max = L["RogueAssassinationBarTextVariable_comboPointsMax"] },
		audioCueSource = comboPointCounter,
		chargedColor = "echoingReprimand",
		configuration = { maxNodes = 7 },
	}
end

---@type TRB.Classes.AudioCueConfigControl
local rollTheBonesOrHigher = {
	key = "orHigher",
	control = "checkbox",
	label = L["RogueOutlawAudioCheckboxRollTheBonesOrHigher"],
	tooltip = L["RogueOutlawAudioCheckboxRollTheBonesOrHigherTooltip"],
	default = false,
}

-- Roll the Bones' outcomes, each played by its own roll.
---@type TRB.Classes.AudioCueBuiltIn[]
local rollTheBonesCues = {
	{
		id = "oneOfAKind",
		label = L["RogueOutlawAudioOneOfAKind"],
		trigger = L["RogueOutlawAudioTriggerOneOfAKind"],
		tooltip = L["RogueOutlawAudioCheckboxOneOfAKindTooltip"],
		config = { rollTheBonesOrHigher },
	},
	{
		id = "doubleTrouble",
		label = L["RogueOutlawAudioDoubleTrouble"],
		trigger = L["RogueOutlawAudioTriggerDoubleTrouble"],
		tooltip = L["RogueOutlawAudioCheckboxDoubleTroubleTooltip"],
		config = { rollTheBonesOrHigher },
	},
	{
		id = "tripleThreat",
		label = L["RogueOutlawAudioTripleThreat"],
		trigger = L["RogueOutlawAudioTriggerTripleThreat"],
		tooltip = L["RogueOutlawAudioCheckboxTripleThreatTooltip"],
		config = { rollTheBonesOrHigher },
	},
	{
		id = "jackpot",
		label = L["RogueOutlawAudioJackpot"],
		trigger = L["RogueOutlawAudioTriggerJackpot"],
		tooltip = L["RogueOutlawAudioCheckboxJackpotTooltip"],
	},
}

TRB.Templates.Classes:DefineClass("rogue", {
	assassination = {
		archetype = "energy",
		spells = FillAssassinationSpells,
		icons = {
			"blindside",
			{ spell = "crimsonTempest", names = { "crimsonTempest", "ct" } },
			"deathFromAbove", "dismantle", "garrote", "rupture",
			{ spell = "sliceAndDice", names = { "sad", "sliceAndDice" } },
		},
		stealth = true,
		buffs = { "blindside", "echoingReprimand", "improvedGarrote", "sliceAndDice", "subterfuge" },
		thresholdSnowflakes = assassinationSnowflakes,
		secondary = ComboPoints(6),
	},
	outlaw = {
		archetype = "energy",
		spells = FillOutlawSpells,
		icons = {
			"adrenalineRush", "betweenTheEyes", "bladeFlurry", "bladeRush", "deathFromAbove", "dispatch", "dismantle",
			"doubleTrouble", "jackpot", "oneOfAKind", "opportunity", "pistolShot", "rollTheBones",
			{ spell = "rollTheBones", names = { "rtbBuff" }, description = L["RogueOutlawBarTextIcon_rtbBuff"] },
			{ spell = "sliceAndDice", names = { "sad", "sliceAndDice" } },
			"sinisterStrike", "tripleThreat",
		},
		stealth = true,
		buffs = {
			"bladeRush", "doubleTrouble", "echoingReprimand", "jackpot", "oneOfAKind", "opportunity", "sliceAndDice",
			"subterfuge", "tripleThreat",
		},
		barTextValues = OutlawBarTextValues,
		indicators = {
			{
				key = "rollTheBonesEnd",
				gate = true,
				color = "FFFF0000",
				startsOff = true,
				label = L["RogueOutlawIndicatorRollTheBonesEnd"],
				tooltip = L["RogueOutlawIndicatorRollTheBonesEndTooltip"],
				colorLabel = L["RogueOutlawIndicatorRollTheBonesEndColor"],
				endOf = {
					key = "rollTheBones",
					sectionHeader = L["RogueOutlawHeaderEndOfRollTheBonesConfiguration"],
					gcdRadioLabel = L["RogueOutlawCheckboxRollTheBonesGcds"],
					gcdSliderLabel = L["RogueOutlawRollTheBonesGcds"],
					timeRadioLabel = L["RogueOutlawCheckboxRollTheBonesTime"],
					timeSliderLabel = L["RogueOutlawRollTheBonesTime"],
				},
			},
			{
				key = "jackpot",
				gate = true,
				color = "FF00FF00",
				targets = { energyBar = { border = true } },
				label = L["RogueOutlawIndicatorJackpot"],
				tooltip = L["RogueOutlawIndicatorJackpotTooltip"],
				colorLabel = L["RogueOutlawIndicatorJackpotColor"],
			},
			{
				key = "tripleThreat",
				gate = true,
				color = "FF00FF00",
				targets = { energyBar = { border = true } },
				label = L["RogueOutlawIndicatorTripleThreat"],
				tooltip = L["RogueOutlawIndicatorTripleThreatTooltip"],
				colorLabel = L["RogueOutlawIndicatorTripleThreatColor"],
			},
			{
				key = "doubleTrouble",
				gate = true,
				color = "FFFFFF00",
				startsOff = true,
				label = L["RogueOutlawIndicatorDoubleTrouble"],
				tooltip = L["RogueOutlawIndicatorDoubleTroubleTooltip"],
				colorLabel = L["RogueOutlawIndicatorDoubleTroubleColor"],
			},
			{
				key = "oneOfAKind",
				gate = true,
				color = "FFFF8888",
				targets = { energyBar = { border = true } },
				label = L["RogueOutlawIndicatorOneOfAKind"],
				tooltip = L["RogueOutlawIndicatorOneOfAKindTooltip"],
				colorLabel = L["RogueOutlawIndicatorOneOfAKindColor"],
			},
		},
		tickProfiles = OutlawTickProfiles,
		thresholdSnowflakes = outlawSnowflakes,
		secondary = ComboPoints(7),
		audioCues = { builtIns = rollTheBonesCues },
	},
	subtlety = {
		archetype = "energy",
		spells = FillSubtletySpells,
		icons = {
			"deathFromAbove", "dismantle", "flagellation",
			{ spell = "sliceAndDice", names = { "sad", "sliceAndDice" } },
			"shadowTechniques",
			{ spell = "symbolsOfDeath", names = { "sod", "symbolsOfDeath" } },
		},
		stealth = true,
		buffs = {
			"echoingReprimand", "finalityBlackPowder", "finalityEviscerate", "finalityRupture", "flagellation", "shadowBlades",
			"shadowDance", "shotInTheDark", "silentStorm", "sliceAndDice", "subterfuge", "symbolsOfDeath",
		},
		thresholdSnowflakes = subtletySnowflakes,
		secondary = ComboPoints(7),
	},
})
