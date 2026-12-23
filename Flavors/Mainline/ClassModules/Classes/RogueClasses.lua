local _, TRB = ...

TRB.Classes = TRB.Classes or {}
TRB.Classes.Mainline.Rogue = TRB.Classes.Mainline.Rogue or {}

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
TRB.Classes.Mainline.Rogue.RogueBaseSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Rogue.RogueBaseSpells.__index = TRB.Classes.Mainline.Rogue.RogueBaseSpells

---Creates a new RogueBaseSpells
---@return TRB.Classes.Mainline.Rogue.RogueBaseSpells
function TRB.Classes.Mainline.Rogue.RogueBaseSpells:New()
    ---@type TRB.Classes.SpecializationSpellsBase
    local base = TRB.Classes.SpecializationSpellsBase
    self = setmetatable(base:New(), TRB.Classes.Mainline.Rogue.RogueBaseSpells) --[[@as TRB.Classes.Mainline.Rogue.RogueBaseSpells]]

    -- Rogue Class Baseline Abilities
    self.cheapShot = TRB.Classes.SpellComboPointThreshold:New({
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
    self.crimsonVial = TRB.Classes.SpellThreshold:New({
        id = 185311,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "crimsonVial",
        hasCooldown = true,
        cooldown = 30,
        baseline = true,
        rangeCheck = false,
        category = "defensive"
    })
    self.distract = TRB.Classes.SpellThreshold:New({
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
    self.kidneyShot = TRB.Classes.SpellComboPointThreshold:New({
        id = 408,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "kidneyShot",
        hasCooldown = true,
        cooldown = 20,
        baseline = true,
        category = "offensive"
    })
    self.sliceAndDice = TRB.Classes.SpellComboPointThreshold:New({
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
    self.feint = TRB.Classes.SpellThreshold:New({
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
    self.shiv = TRB.Classes.SpellComboPointThreshold:New({
        id = 5938,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "shiv",
        hasCooldown = true,
        isTalent = true,
        category = "offensive"
    })
    self.sap = TRB.Classes.SpellThreshold:New({ -- Baseline
        id = 6770,
        primaryResourceType = Enum.PowerType.Energy,
        stealth = true,
        settingKey = "sap",
        baseline = true,
        category = "utility"
    })
    self.gouge = TRB.Classes.SpellComboPointThreshold:New({
        id = 1776,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "gouge",
        hasCooldown = true,
        cooldown = 15,
        isTalent = true,
        category = "utility"
    })
    self.subterfuge = TRB.Classes.SpellBase:New({
        id = 115192,
        isTalent = true
    })

    self.adrenalineRush = TRB.Classes.SpellBase:New({
        id = 13750
    })

    -- PvP
    self.deathFromAbove = TRB.Classes.SpellComboPointThreshold:New({
        id = 269513,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "deathFromAbove",
        comboPoints = true,
        hasCooldown = true,
        isPvp = true,
        category = "pvp"
    })
    self.dismantle = TRB.Classes.SpellThreshold:New({
        id = 207777,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "dismantle",
        hasCooldown = true,
        isPvp = true,
        category = "pvp"
    })
    self.echoingReprimand = TRB.Classes.SpellBase:New({
        id = 470671
    })

    return self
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
TRB.Classes.Mainline.Rogue.AssassinationSpells = setmetatable({}, {__index = TRB.Classes.Mainline.Rogue.RogueBaseSpells})
TRB.Classes.Mainline.Rogue.AssassinationSpells.__index = TRB.Classes.Mainline.Rogue.AssassinationSpells

function TRB.Classes.Mainline.Rogue.AssassinationSpells:New()
    ---@type TRB.Classes.Mainline.Rogue.RogueBaseSpells
    local base = TRB.Classes.Mainline.Rogue.RogueBaseSpells
    self = setmetatable(base:New(), TRB.Classes.Mainline.Rogue.AssassinationSpells) --[[@as TRB.Classes.Mainline.Rogue.AssassinationSpells]]

    -- Rogue Class Baseline Abilities
    self.ambush = TRB.Classes.SpellComboPointThreshold:New({
        id = 8676,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 2,
        stealth = true,
        settingKey = "ambush",
        baseline = true,
        category = "offensive"
    })
    self.shiv.baseline = true

    -- Assassination Baseline Abilities
    self.envenom = TRB.Classes.SpellComboPointThreshold:New({
        id = 32645,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "envenom",
        baseline = true,
        category = "offensive"
    })
    self.fanOfKnives = TRB.Classes.SpellComboPointThreshold:New({
        id = 51723,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "fanOfKnives",
        baseline = true,
        rangeCheck = false,
        category = "offensive"
    })
    self.garrote = TRB.Classes.SpellComboPointThreshold:New({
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
    self.mutilate = TRB.Classes.SpellComboPointThreshold:New({
        id = 1329,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 2,
        settingKey = "mutilate",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    self.poisonedKnife = TRB.Classes.SpellComboPointThreshold:New({
        id = 185565,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "poisonedKnife",
        baseline = true,
        category = "offensive"
    })
    self.rupture = TRB.Classes.SpellComboPointThreshold:New({
        id = 1943,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "rupture",
        baseline = true,
        category = "offensive"
    })

    self.crimsonTempest = TRB.Classes.SpellComboPointThreshold:New({
        id = 1247227,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "crimsonTempest",
        isTalent = true,
        rangeCheck = false,
        category = "offensive"
    })
    self.improvedGarrote = TRB.Classes.SpellBase:New({
        id = 381632,
        stealthBuffId = 392401,
        buffId = 392403,
        isTalent = true
    })
    -- TODO: Add Doomblade as a bleed
    self.blindside = TRB.Classes.SpellBase:New({
        id = 121153,
        duration = 10,
        isTalent = true
    })
    self.kingsbane = TRB.Classes.SpellComboPointThreshold:New({
        id = 385627,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "kingsbane",
        hasCooldown = true,
        cooldown = 60,
        isTalent = true,
        category = "offensive"
    })

    return self
end

---Fills barTextVariables for Assassination Rogue options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Rogue.AssassinationSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Rogue.AssassinationSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Rogue.AssassinationSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#blindside", icon = spells.blindside.icon, description = spells.blindside.name, printInSettings = true },
		{ variable = "#crimsonTempest", icon = spells.crimsonTempest.icon, description = spells.crimsonTempest.name, printInSettings = true },
		{ variable = "#ct", icon = spells.crimsonTempest.icon, description = spells.crimsonTempest.name, printInSettings = false },
		{ variable = "#deathFromAbove", icon = spells.deathFromAbove.icon, description = spells.deathFromAbove.name, printInSettings = true },
		{ variable = "#dismantle", icon = spells.dismantle.icon, description = spells.dismantle.name, printInSettings = true },
		{ variable = "#garrote", icon = spells.garrote.icon, description = spells.garrote.name, printInSettings = true },
		{ variable = "#rupture", icon = spells.rupture.icon, description = spells.rupture.name, printInSettings = true },
		{ variable = "#sad", icon = spells.sliceAndDice.icon, description = spells.sliceAndDice.name, printInSettings = true },
		{ variable = "#sliceAndDice", icon = spells.sliceAndDice.icon, description = spells.sliceAndDice.name, printInSettings = false },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$inStealth", description = L["BarTextVariableInStealth"], printInSettings = true, color = false },

		{ variable = "$energy", description = L["RogueAssassinationBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["RogueAssassinationBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		
		{ variable = "$comboPoints", description = L["RogueAssassinationBarTextVariable_comboPoints"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = L["RogueAssassinationBarTextVariable_comboPointsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		--[[
		-- Proc
		{ variable = "$blindsideTime", description = L["RogueAssassinationBarTextVariable_blindsideTime"], printInSettings = true, color = false },]]
	})
end

---Gets built-in castbar channel tick profiles for Assassination, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Rogue.AssassinationSpells.GetCastbarTickProfiles()
	return {}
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
TRB.Classes.Mainline.Rogue.AssassinationSpells.thresholdSnowflakes = {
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
			local improvedGarrote = line.state.snapshotData.snapshots[spells.improvedGarrote.id]
			if (line.state.settings.colors.threshold.special.enabled and improvedGarrote.attributes.isActiveStealth) or improvedGarrote.buff.isActive then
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
TRB.Classes.Mainline.Rogue.OutlawSpells = setmetatable({}, {__index = TRB.Classes.Mainline.Rogue.RogueBaseSpells})
TRB.Classes.Mainline.Rogue.OutlawSpells.__index = TRB.Classes.Mainline.Rogue.OutlawSpells

function TRB.Classes.Mainline.Rogue.OutlawSpells:New()
    ---@type TRB.Classes.Mainline.Rogue.RogueBaseSpells
    local base = TRB.Classes.Mainline.Rogue.RogueBaseSpells
    self = setmetatable(base:New(), TRB.Classes.Mainline.Rogue.OutlawSpells) --[[@as TRB.Classes.Mainline.Rogue.OutlawSpells]]

    -- Rogue Class Baseline Abilities
    self.ambush = TRB.Classes.SpellComboPointThreshold:New({
        id = 8676,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 2,
        stealth = true,
        settingKey = "ambush",
        baseline = true,
        category = "offensive"
    })
    
    -- Outlaw Baseline Abilities
    self.betweenTheEyes = TRB.Classes.SpellComboPointThreshold:New({
        id = 315341,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "betweenTheEyes",
        hasCooldown = true,
        isSnowflake = true,
        cooldown = 45,
        restlessBlades = true,
        cooldownWindowColor = "restlessBlades",
        baseline = true,
        category = "offensive"
    })
    self.dispatch = TRB.Classes.SpellComboPointThreshold:New({
        id = 2098,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "dispatch",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    self.pistolShot = TRB.Classes.SpellComboPointThreshold:New({
        id = 185763,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "pistolShot",
        hasCooldown = false,
        isSnowflake = true,
        baseline = true,
        category = "offensive"
    })
    self.sinisterStrike = TRB.Classes.SpellComboPointThreshold:New({
        id = 193315,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "sinisterStrike",
        hasCooldown = false,
        isSnowflake = true,
        baseline = true,
        category = "offensive"
    })
    self.opportunity = TRB.Classes.SpellBase:New({
        id = 195627,
        baseline = true,
        isTalent = true
    })
    self.bladeFlurry = TRB.Classes.SpellThreshold:New({
        id = 13877,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "bladeFlurry",
        hasCooldown = true,
        cooldown = 30,
        restlessBlades = true,
        cooldownWindowColor = "restlessBlades",
        baseline = true,
        isTalent = true,
        rangeCheck = false,
        category = "offensive"
    })

    -- Outlaw Spec Abilities
    self.adrenalineRush.attributes.restlessBlades = true
    self.adrenalineRush.attributes.cooldownWindowColor = "restlessBlades"
    self.adrenalineRush.isTalent = true

    self.restlessBlades = TRB.Classes.SpellBase:New({
        id = 79096,
        isTalent = true,
        cooldownReductionPerComboPoint = 1
    })
    self.rollTheBones = TRB.Classes.SpellThreshold:New({
        id = 1214909,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "rollTheBones",
        hasCooldown = true,
        cooldown = 45,
        restlessBlades = true,
        cooldownWindowColor = "restlessBlades",
        rangeCheck = false,
        category = "utility"
    })

    -- Roll the Bones outcomes
    self.oneOfAKind = TRB.Classes.SpellBase:New({
        id = 1214933,
        duration = 30,
        outcomeLevel = 1
    })
    self.doubleTrouble = TRB.Classes.SpellBase:New({
        id = 1214934,
        duration = 30,
        outcomeLevel = 2
    })
    self.tripleThreat = TRB.Classes.SpellBase:New({
        id = 1214935,
        duration = 30,
        outcomeLevel = 3,
        restlessBladesBonus = 0.3
    })
    self.jackpot = TRB.Classes.SpellBase:New({
        id = 1214937,
        duration = 30,
        outcomeLevel = 4,
        restlessBladesBonus = 0.3
    })
    self.dragonBoneDice = TRB.Classes.SpellBase:New({
        id = 1259481,
        isTalent = true,
        restlessBladesBonus = 0.1
    })
    self.bladeRush = TRB.Classes.SpellBase:New({
        id = 271877,
        isTalent = true,
        resource = 25,
        duration = 5,
        cooldown = 45,
        restlessBlades = true
    })
    self.keepItRolling = TRB.Classes.SpellBase:New({
        id = 381989,
        isTalent = true,
        duration = 30,
        cooldown = 60 * 7,
        restlessBlades = true
    })
    self.killingSpree = TRB.Classes.SpellComboPointThreshold:New({
        id = 51690,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "killingSpree",
        comboPoints = true,
        hasCooldown = true,
        isTalent = true,
        cooldown = 90,
        restlessBlades = true,
        cooldownWindowColor = "restlessBlades",
        rangeCheck = false,
        category = "offensive"
    })
    self.floatLikeAButterfly = TRB.Classes.SpellBase:New({
        id = 354897,
        isTalent = true
    })
    self.feint.attributes.restlessBlades = true
    self.feint.attributes.cooldownWindowColor = "restlessBlades"
    self.feint.attributes.floatLikeAButterfly = true

    -- Trickster
    self.coupDeGrace = TRB.Classes.SpellComboPointThreshold:New({
        id = 441776,
        talentId = 441423,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "coupDeGrace",
        isTalent = true,
        isSnowflake = true,
        category = "offensive"
    })

    return self
end

---Fills barTextVariables for Outlaw Rogue options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Rogue.OutlawSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Rogue.OutlawSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Rogue.OutlawSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#adrenalineRush", icon = spells.adrenalineRush.icon, description = spells.adrenalineRush.name, printInSettings = true },
		{ variable = "#betweenTheEyes", icon = spells.betweenTheEyes.icon, description = spells.betweenTheEyes.name, printInSettings = true },
		{ variable = "#bladeFlurry", icon = spells.bladeFlurry.icon, description = spells.bladeFlurry.name, printInSettings = true },
		{ variable = "#bladeRush", icon = spells.bladeRush.icon, description = spells.bladeRush.name, printInSettings = true },
		{ variable = "#deathFromAbove", icon = spells.deathFromAbove.icon, description = spells.deathFromAbove.name, printInSettings = true },
		{ variable = "#dispatch", icon = spells.dispatch.icon, description = spells.dispatch.name, printInSettings = true },
		{ variable = "#dismantle", icon = spells.dismantle.icon, description = spells.dismantle.name, printInSettings = true },
		{ variable = "#doubleTrouble", icon = spells.doubleTrouble.icon, description = spells.doubleTrouble.name, printInSettings = true },
		{ variable = "#jackpot", icon = spells.jackpot.icon, description = spells.jackpot.name, printInSettings = true },
		{ variable = "#oneOfAKind", icon = spells.oneOfAKind.icon, description = spells.oneOfAKind.name, printInSettings = true },
		{ variable = "#opportunity", icon = spells.opportunity.icon, description = spells.opportunity.name, printInSettings = true },
		{ variable = "#pistolShot", icon = spells.pistolShot.icon, description = spells.pistolShot.name, printInSettings = true },
		{ variable = "#rollTheBones", icon = spells.rollTheBones.icon, description = spells.rollTheBones.name, printInSettings = true },
		{ variable = "#rtbBuff", icon = spells.rollTheBones.icon, description = L["RogueOutlawBarTextIcon_rtbBuff"], printInSettings = true },
		{ variable = "#sad", icon = spells.sliceAndDice.icon, description = spells.sliceAndDice.name, printInSettings = true },
		{ variable = "#sliceAndDice", icon = spells.sliceAndDice.icon, description = spells.sliceAndDice.name, printInSettings = false },
		{ variable = "#sinisterStrike", icon = spells.sinisterStrike.icon, description = spells.sinisterStrike.name, printInSettings = true },
		{ variable = "#tripleThreat", icon = spells.tripleThreat.icon, description = spells.tripleThreat.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	local logicTypes = TRB.Functions.BarText.VariableLogicType
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$inStealth", description = L["BarTextVariableInStealth"], printInSettings = true, color = false },


		{ variable = "$energy", description = L["RogueOutlawBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["RogueOutlawBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		
		{ variable = "$comboPoints", description = L["RogueOutlawBarTextVariable_comboPoints"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = L["RogueOutlawBarTextVariable_comboPointsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$rtbBuffTime", description = L["RogueOutlawBarTextVariable_rtbOutcomeTime"], printInSettings = true, color = false },
		{ variable = "$rtbBuffName", description = L["RogueOutlawBarTextVariable_rtbOutcomeName"], printInSettings = true, color = false,
			logicType = logicTypes.TEXT, booleanCheck = true, comparisonUsable = false },
		{ variable = "$rtbBuffLevel", description = L["RogueOutlawBarTextVariable_rtbOutcomeLevel"], printInSettings = true, color = false,
			logicType = logicTypes.INTEGER, booleanCheck = true },
		{ variable = "$oneOfAKindTime", description = L["RogueOutlawBarTextVariable_oneOfAKindTime"], printInSettings = true, color = false },
		{ variable = "$doubleTroubleTime", description = L["RogueOutlawBarTextVariable_doubleTroubleTime"], printInSettings = true, color = false },
		{ variable = "$tripleThreatTime", description = L["RogueOutlawBarTextVariable_tripleThreatTime"], printInSettings = true, color = false },
		{ variable = "$jackpotTime", description = L["RogueOutlawBarTextVariable_jackpotTime"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Outlaw, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Rogue.OutlawSpells.GetCastbarTickProfiles()
	return {
		-- Killing Spree
		[51690] = { mode = "fixedCount", baseTickRate = 0.5, tickCountSource = "comboPointsSpent", bonusTicksPerChargedPoint = 2 },
    }
end

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.Rogue.OutlawSpells.thresholdSnowflakes = {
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
TRB.Classes.Mainline.Rogue.SubtletySpells = setmetatable({}, {__index = TRB.Classes.Mainline.Rogue.RogueBaseSpells})
TRB.Classes.Mainline.Rogue.SubtletySpells.__index = TRB.Classes.Mainline.Rogue.SubtletySpells

function TRB.Classes.Mainline.Rogue.SubtletySpells:New()
    ---@type TRB.Classes.Mainline.Rogue.RogueBaseSpells
    local base = TRB.Classes.Mainline.Rogue.RogueBaseSpells
    self = setmetatable(base:New(), TRB.Classes.Mainline.Rogue.SubtletySpells) --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]

    -- Shot in the Dark gives Subtlety a second charge while it lasts.
    self.cheapShot.hasCharges = true

    self.eviscerate = TRB.Classes.SpellComboPointThreshold:New({ -- This is technically a Rogue ability but is missing from the other specs
        id = 196819,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "eviscerate",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })

    -- Subtlety Baseline Abilities
    self.backstab = TRB.Classes.SpellComboPointThreshold:New({
        id = 53,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "backstab",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    self.blackPowder = TRB.Classes.SpellComboPointThreshold:New({
        id = 319175,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "blackPowder",
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    self.shadowstrike = TRB.Classes.SpellComboPointThreshold:New({
        id = 185438,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 2,
        stealth = true,
        settingKey = "shadowstrike",
        baseline = true,
        category = "offensive"
    })
    self.shurikenStorm = TRB.Classes.SpellComboPointThreshold:New({
        id = 197835,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "shurikenStorm",
        baseline = true,
        isSnowflake = true,
        rangeCheck = false,
        category = "offensive"
    })
    self.shurikenToss = TRB.Classes.SpellComboPointThreshold:New({
        id = 114014,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "shurikenToss",
        baseline = true,
        category = "offensive"
    })
    self.shadowTechniques = TRB.Classes.SpellBase:New({
        id = 196911
    })
    self.symbolsOfDeath = TRB.Classes.SpellBase:New({
        id = 212283,
        baseline = true
    })
    self.shadowDance = TRB.Classes.SpellBase:New({
        id = 185422,
        baseline = true
    })

    -- Subtlety Spec Abilities		
    --TODO: Do something with this tracking!	
    self.shadowBlades = TRB.Classes.SpellBase:New({
        id = 121471,
        isTalent = true
    })
    self.gloomblade = TRB.Classes.SpellThreshold:New({
        id = 200758,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "gloomblade",
        isTalent = true,
        isSnowflake = true,
        category = "offensive"
    })
    self.secretTechnique = TRB.Classes.SpellComboPointThreshold:New({
        id = 280719,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "secretTechnique",
        hasCooldown = true,
        baseline = true,
        category = "offensive"
    })
    self.goremawsBite = TRB.Classes.SpellComboPointThreshold:New({
        id = 426591,
        buffId = 426593,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 3,
        settingKey = "goremawsBite",
        hasCooldown = true,
        isTalent = true,
        category = "offensive"
    })
    self.shotInTheDark = TRB.Classes.SpellBase:New({
        id = 257506,
        isTalent = true
    })
    self.flagellation = TRB.Classes.SpellBase:New({
        id = 384631,
        isTalent = true
    })
    self.silentStorm = TRB.Classes.SpellBase:New({
        id = 385727,
    })
    self.finalityBlackPowder = TRB.Classes.SpellBase:New({
        id = 385948,
    })
    self.finalityEviscerate = TRB.Classes.SpellBase:New({
        id = 385949,
    })
    self.finalityRupture = TRB.Classes.SpellBase:New({
        id = 385951,
    })
    self.inevitability = TRB.Classes.SpellBase:New({
        id = 382512,
        isTalent = true
    })
    -- Trickster
    self.coupDeGrace = TRB.Classes.SpellComboPointThreshold:New({
        id = 441776,
        talentId = 441423,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "coupDeGrace",
        isTalent = true,
        isSnowflake = true,
        category = "offensive"
    })
       
    return self
end

---Fills barTextVariables for Subtlety Rogue options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Rogue.SubtletySpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Rogue.SubtletySpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Rogue.SubtletySpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#deathFromAbove", icon = spells.deathFromAbove.icon, description = spells.deathFromAbove.name, printInSettings = true },
		{ variable = "#dismantle", icon = spells.dismantle.icon, description = spells.dismantle.name, printInSettings = true },
		{ variable = "#flagellation", icon = spells.flagellation.icon, description = spells.flagellation.name, printInSettings = true },
		{ variable = "#sad", icon = spells.sliceAndDice.icon, description = spells.sliceAndDice.name, printInSettings = true },
		{ variable = "#sliceAndDice", icon = spells.sliceAndDice.icon, description = spells.sliceAndDice.name, printInSettings = false },
		{ variable = "#shadowTechniques", icon = spells.shadowTechniques.icon, description = spells.shadowTechniques.name, printInSettings = true },
		{ variable = "#sod", icon = spells.symbolsOfDeath.icon, description = spells.symbolsOfDeath.name, printInSettings = true },
		{ variable = "#symbolsOfDeath", icon = spells.symbolsOfDeath.icon, description = spells.symbolsOfDeath.name, printInSettings = false },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$inStealth", description = L["BarTextVariableInStealth"], printInSettings = true, color = false },


		{ variable = "$energy", description = L["RogueSubtletyBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["RogueSubtletyBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		
		{ variable = "$comboPoints", description = L["RogueSubtletyBarTextVariable_comboPoints"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = L["RogueSubtletyBarTextVariable_comboPointsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
	})
end

---Gets built-in castbar channel tick profiles for Subtlety, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Rogue.SubtletySpells.GetCastbarTickProfiles()
	return {}
end

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.Rogue.SubtletySpells.thresholdSnowflakes = {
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


--[[
    BarGroups Factory for Rogue
    Creates the appropriate BarGroup instances for each Rogue specialization.
    
    All Rogue specs use:
    - Primary bar (N=1): Energy
    - Secondary bar (N=5-7): Combo Points
]]

---@class TRB.Classes.Mainline.Rogue.BarGroupsFactory
TRB.Classes.Mainline.Rogue.BarGroupsFactory = {}
TRB.Classes.Mainline.Rogue.BarGroupsFactory.__index = TRB.Classes.Mainline.Rogue.BarGroupsFactory

---Creates BarGroup instances for the specified Rogue specialization
---@param specId integer # 1=Assassination, 2=Outlaw, 3=Subtlety
---@param parentFrame Frame # The parent frame for the primary bar group (typically UIParent)
---@return table<string, TRB.Classes.BarGroup> # Table of bar groups keyed by name
function TRB.Classes.Mainline.Rogue.BarGroupsFactory:CreateForSpec(specId, parentFrame)
    local barGroups = {}

    -- Primary Energy bar (1 node) - all specs
    barGroups.primary = TRB.Classes.BarGroup:New(
        parentFrame,
        "TwintopResourceBarFrame",
        1,
        true -- isPrimary
    )

    -- Combo Points (5 nodes by default, can be up to 7 with talents) - all specs
    -- Secondary bars are parented to UIParent for independent visibility
    barGroups.secondary = TRB.Classes.BarGroup:New(
        UIParent,
        "TwintopResourceBarFrame_ComboPoint",
        5,
        false -- not primary
    )

    -- Health bar (1 node)
    barGroups.health = TRB.Classes.BarGroup:New(
        parentFrame or UIParent,
        "TwintopResourceBarFrame_Health",
        1,
        false -- not primary
    )

    return barGroups
end

---Gets the bar group configuration for a spec
---@param specId integer
---@return table # Configuration describing the bar groups for this spec
function TRB.Classes.Mainline.Rogue.BarGroupsFactory:GetSpecConfiguration(specId)
    return {
        primary = {
            maxNodes = 1,
            isPrimary = true,
            resourceType = "Energy"
        },
        secondary = {
            maxNodes = 7, -- Max possible with talents
            isPrimary = false,
            resourceType = "ComboPoints"
        },
        health = {
            maxNodes = 1,
            isPrimary = false,
            resourceType = "Health"
        }
    }
end

-- Register barTextVariables fillers for cross-class options panel support
TRB.Data.barTextVariablesRegistry = TRB.Data.barTextVariablesRegistry or {}
TRB.Data.barTextVariablesRegistry["rogue_assassination"] = TRB.Classes.Mainline.Rogue.AssassinationSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["rogue_outlaw"] = TRB.Classes.Mainline.Rogue.OutlawSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["rogue_subtlety"] = TRB.Classes.Mainline.Rogue.SubtletySpells.FillBarTextVariables

-- Register built-in castbar channel tick profiles for spec default settings
TRB.Data.castbarTickProfilesRegistry = TRB.Data.castbarTickProfilesRegistry or {}
TRB.Data.castbarTickProfilesRegistry["rogue_assassination"] = TRB.Classes.Mainline.Rogue.AssassinationSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["rogue_outlaw"] = TRB.Classes.Mainline.Rogue.OutlawSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["rogue_subtlety"] = TRB.Classes.Mainline.Rogue.SubtletySpells.GetCastbarTickProfiles

-- Register audio cue vocabularies
do
	local L = TRB.Localization

	local function ComboPointSource()
		return {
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
	end

	local rollTheBonesOrHigher = {
		key = "orHigher",
		control = "checkbox",
		label = L["RogueOutlawAudioCheckboxRollTheBonesOrHigher"],
		tooltip = L["RogueOutlawAudioCheckboxRollTheBonesOrHigherTooltip"],
		default = false,
	}
	-- Roll the Bones' outcomes, each played by its own roll.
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

	for _, specName in ipairs({ "assassination", "outlaw", "subtlety" }) do
		TRB.Functions.AudioCues:Register("rogue_" .. specName, {
			builtIns = specName == "outlaw" and rollTheBonesCues or nil,
			counters = { ComboPointSource() },
		})
	end
end

-- Spec descriptors: the traits Core needs to know about these specs (see Core\Classes\SpecDescriptor.lua).
-- Everything class-specific that shared code used to hard-code by class/spec id is declared here instead.
do
	local L = TRB.Localization
	local SpecDescriptor = TRB.Classes.SpecDescriptor
	SpecDescriptor:Declare("rogue_assassination", {
		secondary = { exportable = true },
		barTextAnchorFrames = {
			secondary = {
				{ label = L["ComboPoint1"], frame = "ComboPoint_1" }, { label = L["ComboPoint2"], frame = "ComboPoint_2" }, { label = L["ComboPoint3"], frame = "ComboPoint_3" }, { label = L["ComboPoint4"], frame = "ComboPoint_4" },
				{ label = L["ComboPoint5"], frame = "ComboPoint_5" }, { label = L["ComboPoint6"], frame = "ComboPoint_6" },
			},
		},
	})
	SpecDescriptor:Declare("rogue_outlaw", {
		secondary = { exportable = true },
		barTextAnchorFrames = {
			secondary = {
				{ label = L["ComboPoint1"], frame = "ComboPoint_1" }, { label = L["ComboPoint2"], frame = "ComboPoint_2" }, { label = L["ComboPoint3"], frame = "ComboPoint_3" }, { label = L["ComboPoint4"], frame = "ComboPoint_4" },
				{ label = L["ComboPoint5"], frame = "ComboPoint_5" }, { label = L["ComboPoint6"], frame = "ComboPoint_6" }, { label = L["ComboPoint7"], frame = "ComboPoint_7" },
			},
		},
	})
	SpecDescriptor:Declare("rogue_subtlety", {
		secondary = { exportable = true },
		barTextAnchorFrames = {
			secondary = {
				{ label = L["ComboPoint1"], frame = "ComboPoint_1" }, { label = L["ComboPoint2"], frame = "ComboPoint_2" }, { label = L["ComboPoint3"], frame = "ComboPoint_3" }, { label = L["ComboPoint4"], frame = "ComboPoint_4" },
				{ label = L["ComboPoint5"], frame = "ComboPoint_5" }, { label = L["ComboPoint6"], frame = "ComboPoint_6" }, { label = L["ComboPoint7"], frame = "ComboPoint_7" },
			},
		},
	})
end
