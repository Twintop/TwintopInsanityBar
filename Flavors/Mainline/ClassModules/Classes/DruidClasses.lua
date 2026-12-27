local _, TRB = ...
TRB.Classes = TRB.Classes or {}
TRB.Classes.Mainline.Druid = TRB.Classes.Mainline.Druid or {}

---@class TRB.Classes.Mainline.Druid.DruidBaseSpells : TRB.Classes.SpecializationSpellsBase
---@field public frenziedRegeneration TRB.Classes.SpellThreshold
---@field public ironfur TRB.Classes.SpellThreshold
---@field public ferociousBiteMinimum TRB.Classes.SpellComboPointThreshold
---@field public ferociousBiteMaximum TRB.Classes.SpellComboPointThreshold
---@field public shred TRB.Classes.SpellComboPointThreshold
---@field public rake TRB.Classes.SpellComboPointThreshold
---@field public rip TRB.Classes.SpellComboPointThreshold
---@field public maim TRB.Classes.SpellComboPointThreshold
TRB.Classes.Mainline.Druid.DruidBaseSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Druid.DruidBaseSpells.__index = TRB.Classes.Mainline.Druid.DruidBaseSpells

function TRB.Classes.Mainline.Druid.DruidBaseSpells:New()
    ---@type TRB.Classes.SpecializationSpellsBase
    local base = TRB.Classes.SpecializationSpellsBase
    self = setmetatable(base:New(), {__index = TRB.Classes.Mainline.Druid.BalanceSpells})

    -- Bear Form abilities
    self.frenziedRegeneration = TRB.Classes.SpellThreshold:New({
        id = 22842,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "frenziedRegeneration",
        hasCooldown = true,
		rangeCheck = false,
        category = "defensive"
    })
    self.ironfur = TRB.Classes.SpellThreshold:New({
        id = 192081,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "ironfur",
		rangeCheck = false,
        baseDuration = 7,
        -- Ironfur's 0.5s cooldown against its longest talented duration bounds how many can be live at once
        maxStacks = 21,
        category = "defensive"
    })

    -- Cat Form abilities
    self.ferociousBiteMinimum = TRB.Classes.SpellComboPointThreshold:New({
        id = 22568,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "ferociousBiteMinimum",
        isSnowflake = true,
        category = "offensive"
    })
    self.ferociousBiteMaximum = TRB.Classes.SpellComboPointThreshold:New({
        id = 22568,
        primaryResourceType = Enum.PowerType.Energy,
        primaryResourceTypeMod = 2,
        comboPoints = true,
        settingKey = "ferociousBiteMaximum",
        isSnowflake = true,
        category = "offensive",
        canHaveAudioCue = false
    })
    self.shred = TRB.Classes.SpellComboPointThreshold:New({
        id = 5221,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "shred",
        isClearcasting = true,
        category = "offensive"
    })
    self.rake = TRB.Classes.SpellComboPointThreshold:New({
        id = 1822,
        debuffId = 155722,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "rake",
        hasSnapshot = true,
        pandemic = true,
        baseDuration = 15,
        bonuses = {
            stealth = true,
            tigersFury = true
        },
        isTalent = true,
        baseline = true,
        category = "offensive"
    })
    self.rip = TRB.Classes.SpellComboPointThreshold:New({
        id = 1079,
        debuffId = 1079,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "rip",
        hasSnapshot = true,
        bonuses = {
            bloodtalons = true,
            tigersFury = true
        },
        isTalent = true,
        baseline = true,
        category = "offensive"
    })
    self.maim = TRB.Classes.SpellComboPointThreshold:New({
        id = 22570,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "maim",
        hasCooldown = true,
        cooldown = 20,
        isTalent = true,
        category = "utility"
    })

    return self
end


---@class TRB.Classes.Mainline.Druid.BalanceSpells : TRB.Classes.Mainline.Druid.DruidBaseSpells
---@field public moonfire TRB.Classes.SpellBase
---@field public starfire TRB.Classes.SpellBase
---@field public sunfire TRB.Classes.SpellBase
---@field public wrath TRB.Classes.SpellBase
---@field public eclipseSolar TRB.Classes.SpellBase
---@field public eclipseLunar TRB.Classes.SpellBase
---@field public celestialAlignment TRB.Classes.SpellBase
---@field public incarnationChosenOfElune TRB.Classes.SpellBase
---@field public stellarFlare TRB.Classes.SpellBase
---@field public wildSurges TRB.Classes.SpellBase
---@field public soulOfTheForest TRB.Classes.SpellBase
---@field public newMoon TRB.Classes.SpellBase
---@field public halfMoon TRB.Classes.SpellBase
---@field public fullMoon TRB.Classes.SpellBase
---@field public boundlessMoonlight TRB.Classes.SpellBase
---@field public theEternalMoon TRB.Classes.SpellBase
---@field public moonGuardian TRB.Classes.SpellBase
---@field public starsurge TRB.Classes.SpellThreshold
---@field public starsurge2 TRB.Classes.SpellThreshold
---@field public starsurge3 TRB.Classes.SpellThreshold
---@field public starfall TRB.Classes.SpellThreshold
---@field public meteorStorm TRB.Classes.SpellBase
---@field public dreamsurge TRB.Classes.SpellBase
---@field public dreamTorrent TRB.Classes.SpellBase
TRB.Classes.Mainline.Druid.BalanceSpells = setmetatable({}, {__index = TRB.Classes.Mainline.Druid.DruidBaseSpells})
TRB.Classes.Mainline.Druid.BalanceSpells.__index = TRB.Classes.Mainline.Druid.BalanceSpells

function TRB.Classes.Mainline.Druid.BalanceSpells:New()
    ---@type TRB.Classes.Mainline.Druid.DruidBaseSpells
    local base = TRB.Classes.Mainline.Druid.DruidBaseSpells
    self = setmetatable(base:New(), TRB.Classes.Mainline.Druid.BalanceSpells) --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]]
    -- Druid Class Baseline Abilities
    self.moonfire = TRB.Classes.SpellBase:New({
        id = 164812,
        resource = 6,
        pandemic = true,
        baseDuration = 22,
        baseline = true
    })

    -- Druid Class Talents
    self.starfire = TRB.Classes.SpellBase:New({
        id = 194153,
        resource = 8,
        baseline = true,
        isTalent = true,
        hasCastCount = true
    })
    self.starsurge = TRB.Classes.SpellThreshold:New({
        id = 78674,
        primaryResourceType = Enum.PowerType.LunarPower,
        settingKey = "starsurge",
        isTalent = true,
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    self.starsurge2 = TRB.Classes.SpellThreshold:New({
        id = 78674,
        primaryResourceType = Enum.PowerType.LunarPower,
        primaryResourceTypeMod = 2,
        settingKey = "starsurge2",
        isTalent = true,
        baseline = true,
        isSnowflake = true,
        category = "offensive",
        canHaveAudioCue = false
    })
    self.starsurge3 = TRB.Classes.SpellThreshold:New({
        id = 78674,
        primaryResourceType = Enum.PowerType.LunarPower,
        primaryResourceTypeMod = 3,
        settingKey = "starsurge3",
        isTalent = true,
        baseline = true,
        isSnowflake = true,
        category = "offensive",
        canHaveAudioCue = false
    })
    self.sunfire = TRB.Classes.SpellBase:New({
        id = 164815,
        resource = 6,
        pandemic = true,
        baseDuration = 18,
        isTalent = true
    })

    -- Balance Spec Baseline Abilities
    self.wrath = TRB.Classes.SpellBase:New({
        id = 190984,
        resource = 6,
        hasCastCount = true
    })
    self.starfall = TRB.Classes.SpellThreshold:New({
        id = 191034,
        primaryResourceType = Enum.PowerType.LunarPower,
        settingKey = "starfall",
        pandemic = true,
        baseDuration = 8,
        isSnowflake = true,
        baseline = true,
        rangeCheck = false,
        category = "offensive"
    })

    -- Balance Spec Talents
    self.eclipseSolar = TRB.Classes.SpellBase:New({
        id = 48517,
        castId = 1233346,
        duration = 15
    })
    self.eclipseLunar = TRB.Classes.SpellBase:New({
        id = 48518,
        castId = 1233272,
        duration = 15
    })
    self.celestialAlignment = TRB.Classes.SpellBase:New({
        id = 383410,
        talentId = 194223,
        castId = 383410,
        isTalent = true,
        duration = 15
    })
    self.stellarFlare = TRB.Classes.SpellBase:New({
        id = 202347,
        resource = 12,
        pandemic = true,
        baseDuration = 24,
        isTalent = true
    })
    self.wildSurges = TRB.Classes.SpellBase:New({
        id = 406890,
        isTalent = true,
        resourceMod = 2
    })
    self.soulOfTheForest = TRB.Classes.SpellBase:New({
        id = 114107,
        modifier = {
            wrath = 0.4,
            starfire = 0.4
        },
        isTalent = true
    })
    self.incarnationChosenOfElune = TRB.Classes.SpellBase:New({
        id = 102560,
        talentId = 394013,
        castId = 390414,
        isTalent = true,
        duration = 20
    })
    self.newMoon = TRB.Classes.SpellBase:New({
        id = 274281,
        resource = 10,
        recharge = 20,
        isTalent = true,
        theEternalMoon = 1
    })
    self.halfMoon = TRB.Classes.SpellBase:New({
        id = 274282,
        resource = 20,
        theEternalMoon = 1
    })
    self.fullMoon = TRB.Classes.SpellBase:New({
        id = 274283,
        resource = 40,
        boundlessMoonlight = 2
    })

    self.meteorStorm = TRB.Classes.SpellBase:New({
        id = 1240262,
        isTalent = true,
        durationMod = 0.5
    })

    -- Keeper of the Grove
    -- Replaces Starsurge at the same cost while its proc is up.
    self.dreamsurge = TRB.Classes.SpellBase:New({
        id = 1320129
    })
    -- Makes Dreamsurge cast a Starfall as well. A Starfall cast event this close to the Dreamsurge's is that same Starfall.
    self.dreamTorrent = TRB.Classes.SpellBase:New({
        id = 1321950,
        isTalent = true,
        starfallPairWindow = 0.3
    })

    -- Elune's Chosen
    self.boundlessMoonlight = TRB.Classes.SpellBase:New({
        id = 424058,
        isTalent = true,
        resourceMod = 3
    })
    self.theEternalMoon = TRB.Classes.SpellBase:New({
        id = 424058,
        isTalent = true,
        moonResourceMod = 3,
        furyResourceMod = 6
    })
    self.moonGuardian = TRB.Classes.SpellBase:New({
        id = 429520,
        isTalent = true,
        resourceMod = 2
    })
    --Set Bonuses

    return self
end

---Fills barTextVariables for Balance Druid options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Druid.BalanceSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Druid.BalanceSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#wrath", icon = spells.wrath.icon, description = spells.wrath.name, printInSettings = true },
		{ variable = "#starfire", icon = spells.starfire.icon, description = spells.starfire.name, printInSettings = true },
		
		{ variable = "#starsurge", icon = spells.starsurge.icon, description = spells.starsurge.name, printInSettings = true },
		{ variable = "#starfall", icon = spells.fullMoon.icon, description = spells.fullMoon.name, printInSettings = true },

		{ variable = "#eclipse", icon = string.format(L["DruidBalanceIcon_eclipse"], spells.incarnationChosenOfElune.icon, spells.celestialAlignment.icon, spells.eclipseSolar.icon, spells.eclipseLunar.icon), description = L["DruidBalanceIconDescription_eclipse"], printInSettings = true },
		{ variable = "#celestialAlignment", icon = spells.celestialAlignment.icon, description = spells.celestialAlignment.name, printInSettings = true },			
		{ variable = "#icoe", icon = spells.incarnationChosenOfElune.icon, description = spells.incarnationChosenOfElune.name, printInSettings = true },			
		{ variable = "#coe", icon = spells.incarnationChosenOfElune.icon, description = spells.incarnationChosenOfElune.name, printInSettings = false },			
		{ variable = "#incarnation", icon = spells.incarnationChosenOfElune.icon, description = spells.incarnationChosenOfElune.name, printInSettings = false },			
		{ variable = "#incarnationChosenOfElune", icon = spells.incarnationChosenOfElune.icon, description = spells.incarnationChosenOfElune.name, printInSettings = false },			
		{ variable = "#solar", icon = spells.eclipseSolar.icon, description = spells.eclipseSolar.name, printInSettings = true },
		{ variable = "#eclipseSolar", icon = spells.eclipseSolar.icon, description = spells.eclipseSolar.name, printInSettings = false },
		{ variable = "#solarEclipse", icon = spells.eclipseSolar.icon, description = spells.eclipseSolar.name, printInSettings = false },
		{ variable = "#lunar", icon = spells.eclipseLunar.icon, description = spells.eclipseLunar.name, printInSettings = true },
		{ variable = "#eclipseLunar", icon = spells.eclipseLunar.icon, description = spells.eclipseLunar.name, printInSettings = false },
		{ variable = "#lunarEclipse", icon = spells.eclipseLunar.icon, description = spells.eclipseLunar.name, printInSettings = false },
		
		{ variable = "#soulOfTheForest", icon = spells.soulOfTheForest.icon, description = spells.soulOfTheForest.name, printInSettings = true },
		
		{ variable = "#stellarFlare", icon = spells.stellarFlare.icon, description = spells.stellarFlare.name, printInSettings = true },

		{ variable = "#newMoon", icon = spells.newMoon.icon, description = spells.newMoon.name, printInSettings = true },
		{ variable = "#halfMoon", icon = spells.halfMoon.icon, description = spells.halfMoon.name, printInSettings = true },
		{ variable = "#fullMoon", icon = spells.fullMoon.icon, description = spells.fullMoon.name, printInSettings = true },
		{ variable = "#moon", icon = string.format(L["DruidBalanceIcon_moon"], spells.newMoon.icon, spells.halfMoon.icon, spells.fullMoon.icon), description = L["DruidBalanceIconDescription_moon"], printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$astralPower", description = L["DruidBalanceBarTextVariable_astralPower"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$astralPowerMax", description = L["DruidBalanceBarTextVariable_astralPowerMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$mana", description = L["DruidRestorationBarTextVariable_mana"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["DruidRestorationBarTextVariable_manaPercent"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["DruidRestorationBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["DruidRestorationBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$energy", description = L["DruidFeralBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["DruidFeralBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = L["DruidFeralBarTextVariable_comboPoints"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = L["DruidFeralBarTextVariable_comboPointsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rage", description = L["DruidGuardianBarTextVariable_rage"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$rageMax", description = L["DruidGuardianBarTextVariable_rageMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$eclipse", description = L["DruidBalanceBarTextVariable_eclipse"], printInSettings = true, color = false, logicType = "boolean" },
		{ variable = "$eclipseTime", description = L["DruidBalanceBarTextVariable_eclipseTime"], printInSettings = true, color = false },
		{ variable = "$lunar", description = L["DruidBalanceBarTextVariable_lunar"], printInSettings = true, color = false, logicType = "boolean" },
		{ variable = "$lunarEclipse", description = "", printInSettings = false, color = false },
		{ variable = "$eclipseLunar", description = "", printInSettings = false, color = false },
		{ variable = "$solar", description = L["DruidBalanceBarTextVariable_solar"], printInSettings = true, color = false, logicType = "boolean" },
		{ variable = "$solarEclipse", description = "", printInSettings = false, color = false },
		{ variable = "$eclipseSolar", description = "", printInSettings = false, color = false },
		{ variable = "$celestialAlignment", description = L["DruidBalanceBarTextVariable_celestialAlignment"], printInSettings = true, color = false, logicType = "boolean" },
		
		{ variable = "$starsurgeUsable", description = L["DruidBalanceBarTextVariable_starsurgeUsable"], printInSettings = true, color = false },
		{ variable = "$starfallUsable", description = L["DruidBalanceBarTextVariable_starfallUsable"], printInSettings = true, color = false },
		{ variable = "$starfallStacks", description = L["DruidBalanceBarTextVariable_starfallStacks"], printInSettings = true, color = false },
		{ variable = "$starfallTime", description = L["DruidBalanceBarTextVariable_starfallTime"], printInSettings = true, color = false },
		{ variable = "$starfallNextStackTime", description = L["DruidBalanceBarTextVariable_starfallNextStackTime"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Balance, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Druid.BalanceSpells.GetCastbarTickProfiles()
	return {
		-- Convoke the Spirits: 16 spells over 4s; Cenarius' Guidance trims it to 12 over 3s (tick modifier)
		[391528] = { mode = "fixedCount", baseDuration = 4, tickCount = 16 },
	}
end

---Gets built-in castbar tick modifiers for Balance (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
function TRB.Classes.Mainline.Druid.BalanceSpells.GetCastbarTickModifiers()
	return {
		-- Convoke the Spirits
		[391528] = {
			-- Cenarius' Guidance: 25% shorter Convoke -- 4s/16 ticks becomes 3s/12
			{ talentId = 393991, bonusTicks = -4, bonusDuration = -1 },
			-- Astral Insight: 25% longer Convoke -- 4s/16 ticks becomes 5s/20
			{ talentId = 429536, bonusTicks = 4, bonusDuration = 1 },
		},
	}
end

---The second and third Starsurge lines step their color on a curve at that cast's multiple of the cost.
---@param line TRB.Classes.ThresholdLine
local function StarsurgeMulticast(line)
	if line.state.settings.thresholds.specProperties.starsurgeThresholdOnlyOverShow then
		line:Hide()
		return
	end
	if not line:IsUsable() then
		line.frameLevel = TRB.Data.constants.frameLevels.thresholdUnder
	end
	local multiplier = line.spell.primaryResourceTypeMod
	line:ApplyCostCurve(multiplier, line.resourceAmount / multiplier)
end

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.Druid.BalanceSpells.thresholdSnowflakes = {
	steadySpells = {
		starsurge = TRB.Classes.ThresholdLine.ColorByUsable,
		starsurge2 = StarsurgeMulticast,
		starsurge3 = StarsurgeMulticast,
		starfall = TRB.Classes.ThresholdLine.ColorByUsable,
	},
}


---@class TRB.Classes.Mainline.Druid.FeralSpells : TRB.Classes.Mainline.Druid.DruidBaseSpells
---@field public clearcasting TRB.Classes.SpellBase
---@field public omenOfClarity TRB.Classes.SpellBase
---@field public lunarInspiration TRB.Classes.SpellBase
---@field public berserk TRB.Classes.SpellBase
---@field public incarnationAvatarOfAshamane TRB.Classes.SpellBase
---@field public circleOfLifeAndDeath TRB.Classes.SpellBase
---@field public apexPredatorsCraving TRB.Classes.SpellBase
---@field public empoweredShapeshifting TRB.Classes.SpellBase
---@field public swipe TRB.Classes.SpellComboPointThreshold
---@field public primalWrath TRB.Classes.SpellComboPointThreshold
---@field public moonfire TRB.Classes.SpellComboPointThreshold
---@field public feralFrenzy TRB.Classes.SpellComboPointThreshold
---@field public franticFrenzy TRB.Classes.SpellComboPointThreshold
---@field public ravageMinimum TRB.Classes.SpellComboPointThreshold
---@field public ravageMaximum TRB.Classes.SpellComboPointThreshold
---@field public frenziedRegeneration TRB.Classes.SpellComboPointThreshold
---@field public halazzisFury TRB.Classes.SpellBase
---@field public midnightSeason2SetBonus TRB.Classes.SpellBase
---@field public midnightSeason2SetKey string # Key the set's pieces are registered under in TRB.Data.itemSetRegistry
---@field public voidSlash TRB.Classes.SpellBase
---@field public midnightSeason3SetKey string # Key the set's pieces are registered under in TRB.Data.itemSetRegistry
TRB.Classes.Mainline.Druid.FeralSpells = setmetatable({}, {__index = TRB.Classes.Mainline.Druid.DruidBaseSpells})
TRB.Classes.Mainline.Druid.FeralSpells.__index = TRB.Classes.Mainline.Druid.FeralSpells

function TRB.Classes.Mainline.Druid.FeralSpells:New()
    ---@type TRB.Classes.Mainline.Druid.DruidBaseSpells
    local base = TRB.Classes.Mainline.Druid.DruidBaseSpells
    self = setmetatable(base:New(),  TRB.Classes.Mainline.Druid.FeralSpells) --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]

    -- Feral Spec Baseline Abilities
    self.swipe = TRB.Classes.SpellComboPointThreshold:New({
        id = 106785,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "swipe",
        isSnowflake = true,
        isTalent = false,
        baseline = true,
        rangeCheck = false,
        category = "offensive"
    })

    -- Feral Spec Talents
    self.clearcasting = TRB.Classes.SpellBase:New({
        id = 135700
    })
    -- The talent that grants Feral's Clearcasting.
    self.omenOfClarity = TRB.Classes.SpellBase:New({
        id = 16864,
        isTalent = true
    })
    self.primalWrath = TRB.Classes.SpellComboPointThreshold:New({
        id = 285381,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "primalWrath",
        isTalent = true,
        rangeCheck = false,
        category = "offensive"
    })
    self.lunarInspiration = TRB.Classes.SpellBase:New({
        id = 155580,
        isTalent = true
    })
    self.moonfire = TRB.Classes.SpellComboPointThreshold:New({
        id = 155625,
        debuffId = 155625,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "moonfire",
        isSnowflake = true,
        hasSnapshot = true,
        pandemic = true,
        baseDuration = 16,
        bonuses = {
            tigersFury = true
        },
        category = "offensive"
    })
    self.berserk = TRB.Classes.SpellBase:New({
        id = 106951,
        castId = 106951,
        isTalent = true,
        energizeId = 343216,
        tickRate = 1.5,
        duration = 15,
        offset = 0
    })
    self.feralFrenzy = TRB.Classes.SpellComboPointThreshold:New({
        id = 274837,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 5,
        settingKey = "feralFrenzy",
        isTalent = true,
        hasCooldown = true,
        isSnowflake = true,
        category = "offensive"
    })
    self.franticFrenzy = TRB.Classes.SpellComboPointThreshold:New({
        id = 1243807,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 5,
        settingKey = "franticFrenzy",
        isTalent = true,
        hasCooldown = true,
        isSnowflake = true,
        rangeCheck = false,
        category = "offensive"
    })
    self.incarnationAvatarOfAshamane = TRB.Classes.SpellBase:New({
        id = 102543,
        castId = 102558,
        castId2 = 102543,
        isTalent = true,
        tickRate = 1.5,
        duration = 20,
        offset = 0.5
    })
    self.circleOfLifeAndDeath = TRB.Classes.SpellBase:New({
        id = 391969,
        isTalent = true,
        modifier = 0.75
    })
    self.apexPredatorsCraving = TRB.Classes.SpellBase:New({
        id = 391882,
        talentId = 391881,
        isTalent = true
    })
    -- Druid of the Claw
    self.empoweredShapeshifting = TRB.Classes.SpellBase:New({
        id = 441689,
        isTalent = true
    })
    self.ravageMinimum = TRB.Classes.SpellComboPointThreshold:New({
        id = 441591,
        buffId = 441585,
        talentId = 441583,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "ravageMinimum",
        isSnowflake = true,
        category = "offensive"
    })
    self.ravageMaximum = TRB.Classes.SpellComboPointThreshold:New({
        id = 441591,
        buffId = 441585,
        talentId = 441583,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Energy,
        primaryResourceTypeMod = 2,
        comboPoints = true,
        settingKey = "ravageMaximum",
        isSnowflake = true,
        category = "offensive",
        canHaveAudioCue = false
    })
    self.frenziedRegeneration = TRB.Classes.SpellThreshold:New({
        id = 22842,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Energy,
        settingKey = "frenziedRegeneration",
        hasCooldown = true,
        isSnowflake = true, -- Only usable in Catform with Empowered Shapeshifting
		rangeCheck = false,
        category = "defensive"
    })
    -- Midnight Season 2 2pc damage buff (Halazzi's Fury), manually tracked (1s per combo point spent during Berserk/Avatar of Ashamane)
    self.halazzisFury = TRB.Classes.SpellBase:New({
        id = 1301600
    })
    -- Midnight Season 2 set bonus (4pc extends Berserk/Avatar of Ashamane by fourPieceDuration, 2pc grants
    -- halazzisFury). The set's piece ids live in TRB.Data.itemSetRegistry at the bottom of this file.
    self.midnightSeason2SetBonus = TRB.Classes.SpellBase:New({
        fourPieceDuration = 10
    })
    -- Midnight Season 3 2pc: replaces Swipe while a charge is up, at its own lower cost.
    self.voidSlash = TRB.Classes.SpellBase:New({
        id = 1326642,
        primaryResourceType = Enum.PowerType.Energy
    })

    return self
end

---Fills barTextVariables for Feral Druid options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Druid.FeralSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Druid.FeralSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#apexPredatorsCraving", icon = spells.apexPredatorsCraving.icon, description = spells.apexPredatorsCraving.name, printInSettings = true },
		{ variable = "#berserk", icon = spells.berserk.icon, description = spells.berserk.name, printInSettings = true },
		{ variable = "#halazzisFury", icon = spells.halazzisFury.icon, description = spells.halazzisFury.name, printInSettings = true },
		{ variable = "#clearcasting", icon = spells.clearcasting.icon, description = spells.clearcasting.name, printInSettings = true },
		{ variable = "#feralFrenzy", icon = spells.feralFrenzy.icon, description = spells.feralFrenzy.name, printInSettings = true },
		{ variable = "#ferociousBite", icon = spells.ferociousBiteMinimum.icon, description = spells.ferociousBiteMinimum.name, printInSettings = true },
		{ variable = "#incarnation", icon = spells.incarnationAvatarOfAshamane.icon, description = spells.incarnationAvatarOfAshamane.name, printInSettings = true },
		{ variable = "#incarnationAvatarOfAshamane", icon = spells.incarnationAvatarOfAshamane.icon, description = spells.incarnationAvatarOfAshamane.name, printInSettings = false },
		{ variable = "#lunarInspiration", icon = spells.lunarInspiration.icon, description = spells.lunarInspiration.name, printInSettings = true },
		{ variable = "#maim", icon = spells.maim.icon, description = spells.maim.name, printInSettings = true },
		{ variable = "#moonfire", icon = spells.moonfire.icon, description = spells.moonfire.name, printInSettings = true },
		{ variable = "#primalWrath", icon = spells.primalWrath.icon, description = spells.primalWrath.name, printInSettings = true },
		{ variable = "#rake", icon = spells.rake.icon, description = spells.rake.name, printInSettings = true },
		{ variable = "#ravage", icon = spells.ravageMinimum.icon, description = spells.ravageMinimum.name, printInSettings = true },
		{ variable = "#rip", icon = spells.rip.icon, description = spells.rip.name, printInSettings = true },
		{ variable = "#shred", icon = spells.shred.icon, description = spells.shred.name, printInSettings = true },
		{ variable = "#swipe", icon = spells.swipe.icon, description = spells.swipe.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$inStealth", description = L["BarTextVariableInStealth"], printInSettings = true, color = false },
        { variable = "$ravageActive", description = "", printInSettings = false, color = false },

		{ variable = "$mana", description = L["DruidRestorationBarTextVariable_mana"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["DruidRestorationBarTextVariable_manaPercent"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["DruidRestorationBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["DruidRestorationBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$energy", description = L["DruidFeralBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["DruidFeralBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = L["DruidFeralBarTextVariable_comboPoints"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = L["DruidFeralBarTextVariable_comboPointsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rage", description = L["DruidGuardianBarTextVariable_rage"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$rageMax", description = L["DruidGuardianBarTextVariable_rageMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		
		{ variable = "$berserkTime", description = L["DruidFeralBarTextVariable_berserkTime"], printInSettings = true, color = false },
		{ variable = "$incarnationTime", description = "", printInSettings = false, color = false },
		{ variable = "$incarnationTicks", description = L["DruidFeralBarTextVariable_incarnationTicks"], printInSettings = true, color = false },
		{ variable = "$incarnationTickTime", description = L["DruidFeralBarTextVariable_incarnationTickTime"], printInSettings = true, color = false },
		{ variable = "$incarnationNextCp", description = L["DruidFeralBarTextVariable_incarnationNextCp"], printInSettings = true, color = false },

		{ variable = "$halazzisFuryTime", description = L["DruidFeralBarTextVariable_halazzisFuryTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },

		{ variable = "$clearcastingActive", description = L["DruidFeralBarTextVariable_clearcastingActive"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Feral, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Druid.FeralSpells.GetCastbarTickProfiles()
	return {
		-- Convoke the Spirits: 16 spells over 4s; Cenarius' Guidance trims it to 12 over 3s (tick modifier)
		[391528] = { mode = "fixedCount", baseDuration = 4, tickCount = 16 },
	}
end

---Gets built-in castbar tick modifiers for Feral (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
function TRB.Classes.Mainline.Druid.FeralSpells.GetCastbarTickModifiers()
	return {
		-- Convoke the Spirits
		[391528] = {
			-- Cenarius' Guidance: 25% shorter Convoke -- 4s/16 ticks becomes 3s/12
			{ talentId = 391548, bonusTicks = -4, bonusDuration = -1 },
		},
	}
end

---@class TRB.Classes.Mainline.Druid.ThresholdState : TRB.Classes.ThresholdState
---@field public apexPredatorsCraving boolean

---@param line TRB.Classes.ThresholdLine
---@return boolean
local function IsRavageActive(line)
	local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]
	return line.state.snapshotData.snapshots[spells.ravageMinimum.id].buff.isActive == true
end

---@param line TRB.Classes.ThresholdLine
local function FinisherMinimum(line)
	if line:IsUsable() or (line.state --[[@as TRB.Classes.Mainline.Druid.ThresholdState]]).apexPredatorsCraving then
		line:Over()
	else
		line:Under()
	end
end

---The maximum-cost line compares against secret Energy, so a curve colors it.
---@param line TRB.Classes.ThresholdLine
local function MaximumCostCurve(line)
	if line:IsUsable() then
		local multiplier = line.spell.primaryResourceTypeMod
		line:ApplyCostCurve(multiplier, line.resourceAmount / multiplier)
	else
		line:Under()
	end
end

---@param line TRB.Classes.ThresholdLine
local function FinisherMaximum(line)
	if (line.state --[[@as TRB.Classes.Mainline.Druid.ThresholdState]]).apexPredatorsCraving then
		line:Over()
	else
		MaximumCostCurve(line)
	end
end

---Another spec's form has none of that form spec's rules, but its shared lines still need theirs.
---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.Druid.DruidBaseSpells.thresholdSnowflakes = {
	steadySpells = {
		ferociousBiteMaximum = MaximumCostCurve,
	},
}

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.Druid.FeralSpells.thresholdSnowflakes = {
	before = {
		-- A Clearcasting-empowered ability keeps the over color and skips every other rule.
		isClearcasting = function(line)
			-- The buff itself can't be read in combat; the flag comes from Shred's cost.
			return line.state.snapshotData.attributes.clearcastingActive == true
		end,
	},
	spells = {
		ferociousBiteMinimum = function(line)
			if IsRavageActive(line) then
				line:Hide()
			else
				FinisherMinimum(line)
			end
		end,
		ferociousBiteMaximum = function(line)
			if IsRavageActive(line) then
				line:Hide()
			else
				FinisherMaximum(line)
			end
		end,
		ravageMinimum = function(line)
			if not IsRavageActive(line) then
				line:Hide()
			else
				FinisherMinimum(line)
			end
		end,
		ravageMaximum = function(line)
			if not IsRavageActive(line) then
				line:Hide()
			else
				FinisherMaximum(line)
			end
		end,
		swipe = function(line)
			-- Void Slash replaces Swipe at a lower cost, so the line moves to what the button costs.
			if line.state.snapshotData.attributes.voidSlashActive then
				local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]
				line.resourceAmount = spells.voidSlash:GetPrimaryResourceCost()
				line.usable = spells.voidSlash:IsUsable()
			end
			line:ColorByUsable()
		end,
	},
	steadySpells = {
		moonfire = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]
			if not line.data.talents:IsTalentActive(spells.lunarInspiration) then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
		frenziedRegeneration = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]
			if not line.data.talents:IsTalentActive(spells.empoweredShapeshifting) then
				line:Hide()
			else
				line:ColorByCooldown()
			end
		end,
		feralFrenzy = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]
			if line.data.talents:IsTalentActive(spells.franticFrenzy) then
				line:Hide()
			else
				line:ColorByCooldown()
			end
		end,
		franticFrenzy = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]
			if not line.data.talents:IsTalentActive(spells.franticFrenzy) then
				line:Hide()
			else
				line:ColorByCooldown()
			end
		end,
	},
}


---@class TRB.Classes.Mainline.Druid.GuardianSpells : TRB.Classes.Mainline.Druid.DruidBaseSpells
---@field public berserk TRB.Classes.SpellBase
---@field public incarnationGuardianOfUrsoc TRB.Classes.SpellBase
---@field public harnessedRage TRB.Classes.SpellBase
---@field public killingBlow TRB.Classes.SpellBase
---@field public mangle TRB.Classes.SpellBase
---@field public ursocsEndurance TRB.Classes.SpellBase
---@field public guardianOfElune TRB.Classes.SpellBase
---@field public maul TRB.Classes.SpellThreshold
---@field public maulKillingBlow TRB.Classes.SpellThreshold
---@field public maulHarnessedRage TRB.Classes.SpellThreshold
---@field public raze TRB.Classes.SpellThreshold
---@field public razeKillingBlow TRB.Classes.SpellThreshold
---@field public razeHarnessedRage TRB.Classes.SpellThreshold
TRB.Classes.Mainline.Druid.GuardianSpells = setmetatable({}, {__index = TRB.Classes.Mainline.Druid.DruidBaseSpells})
TRB.Classes.Mainline.Druid.GuardianSpells.__index = TRB.Classes.Mainline.Druid.GuardianSpells

function TRB.Classes.Mainline.Druid.GuardianSpells:New()
    ---@type TRB.Classes.Mainline.Druid.DruidBaseSpells
    local base = TRB.Classes.Mainline.Druid.DruidBaseSpells
    self = setmetatable(base:New(), TRB.Classes.Mainline.Druid.GuardianSpells) --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]]

    -- Innate Resolve gives Guardian a second charge.
    self.frenziedRegeneration.hasCharges = true

    self.maul = TRB.Classes.SpellThreshold:New({
        id = 6807,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "maul",
        isSnowflake = true,
        category = "offensive"
    })
    self.maulKillingBlow = TRB.Classes.SpellThreshold:New({
        id = 6807,
        spellId = 1252994,
        useSpellIcon = true,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "maulKillingBlow",
        isSnowflake = true,
        category = "offensive",
        canHaveAudioCue = false
    })
    self.maulHarnessedRage = TRB.Classes.SpellThreshold:New({
        id = 6807,
        spellId = 1253035,
        useSpellIcon = true,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "maulHarnessedRage",
        isSnowflake = true,
        category = "offensive",
        canHaveAudioCue = false
    })
    self.raze = TRB.Classes.SpellThreshold:New({
        id = 400254,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "raze",
        category = "offensive"
    })
    self.razeKillingBlow = TRB.Classes.SpellThreshold:New({
        id = 400254,
        spellId = 1252994,
        useSpellIcon = true,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "razeKillingBlow",
        isSnowflake = true,
        category = "offensive",
        canHaveAudioCue = false
    })
    self.razeHarnessedRage = TRB.Classes.SpellThreshold:New({
        id = 400254,
        spellId = 1253035,
        useSpellIcon = true,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "razeHarnessedRage",
        isSnowflake = true,
        category = "offensive",
        canHaveAudioCue = false
    })
    self.berserk = TRB.Classes.SpellBase:New({
        id = 50334,
        castId = 50334,
        isTalent = true,
        duration = 15
    })
    self.incarnationGuardianOfUrsoc = TRB.Classes.SpellBase:New({
        id = 102558,
        castId = 102558,
        isTalent = true,
        duration = 30
    })
    self.harnessedRage = TRB.Classes.SpellBase:New({
        id = 1253035,
        isTalent = true,
        resourceMod = 2
    })
    self.killingBlow = TRB.Classes.SpellBase:New({
        id = 1252994,
        isTalent = true,
        resourceMod = 20
    })
    self.mangle = TRB.Classes.SpellBase:New({
        id = 33917
    })
    self.ursocsEndurance = TRB.Classes.SpellBase:New({
        id = 393611,
        isTalent = true,
        durationMod = 2
    })
    -- Mangle banks this; the next Ironfur or Frenzied Regeneration consumes it.
    self.guardianOfElune = TRB.Classes.SpellBase:New({
        id = 155578,
        isTalent = true,
        duration = 15,
        durationMod = 3
    })

    return self
end

---Fills barTextVariables for Guardian Druid options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Druid.GuardianSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Druid.GuardianSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#berserk", icon = spells.berserk.icon, description = spells.berserk.name, printInSettings = true },
		{ variable = "#ironfur", icon = spells.ironfur.icon, description = spells.ironfur.name, printInSettings = true },
	})

	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["DruidRestorationBarTextVariable_mana"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["DruidRestorationBarTextVariable_manaPercent"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["DruidRestorationBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },

		{ variable = "$energy", description = L["DruidFeralBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["DruidFeralBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = L["DruidFeralBarTextVariable_comboPoints"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = L["DruidFeralBarTextVariable_comboPointsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rage", description = L["DruidGuardianBarTextVariable_rage"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$rageMax", description = L["DruidGuardianBarTextVariable_rageMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		
		{ variable = "$berserkTime", description = L["DruidGuardianBarTextVariable_berserkTime"], printInSettings = true, color = false },
		{ variable = "$incarnationTime", description = "", printInSettings = false, color = false },

		{ variable = "$ironfurStacks", description = L["DruidGuardianBarTextVariable_ironfurStacks"], printInSettings = true, color = false },
		{ variable = "$ironfurTime", description = L["DruidGuardianBarTextVariable_ironfurTime"], printInSettings = true, color = false },
		{ variable = "$ironfurNextStackTime", description = L["DruidGuardianBarTextVariable_ironfurNextStackTime"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Guardian, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Druid.GuardianSpells.GetCastbarTickProfiles()
	return {
		-- Emerald Slumber: the data's 0.9s period fits 8 heals inside 8s; the tooltip shows them every second
		[329042] = { mode = "fixedCount", baseDuration = 8, tickCount = 8 },
		-- Convoke the Spirits: 16 spells over 4s; Cenarius' Guidance trims it to 12 over 3s (tick modifier)
		[391528] = { mode = "fixedCount", baseDuration = 4, tickCount = 16 },
	}
end

---Gets built-in castbar tick modifiers for Guardian (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
function TRB.Classes.Mainline.Druid.GuardianSpells.GetCastbarTickModifiers()
	return {
		-- Convoke the Spirits
		[391528] = {
			-- Cenarius' Guidance: 25% shorter Convoke -- 4s/16 ticks becomes 3s/12
			{ talentId = 393414, bonusTicks = -4, bonusDuration = -1 },
			-- Astral Insight: 25% longer Convoke -- 4s/16 ticks becomes 5s/20
			{ talentId = 429536, bonusTicks = 4, bonusDuration = 1 },
		},
	}
end

---Killing Blow and Harnessed Rage move the line off Maul or Raze's cost; a curve colors it against secret Rage.
---@param line TRB.Classes.ThresholdLine
---@param resourceAmount number
local function ModifiedRageCost(line, resourceAmount)
	line.resourceAmount = resourceAmount
	line:ApplyCostCurve(1, resourceAmount)
end

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.Druid.GuardianSpells.thresholdSnowflakes = {
	steadySpells = {
		maul = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]]
			local talentData = line.data.talents
			if talentData:IsTalentActive(spells.raze) or not talentData:IsTalentActive(spells.maul) then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
		maulKillingBlow = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]]
			local talentData = line.data.talents
			if talentData:IsTalentActive(spells.raze) or not talentData:IsTalentActive(spells.maul) or not talentData:IsTalentActive(spells.killingBlow) then
				line:Hide()
			else
				ModifiedRageCost(line, line.resourceAmount + spells.killingBlow.attributes.resourceMod)
			end
		end,
		maulHarnessedRage = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]]
			local talentData = line.data.talents
			if talentData:IsTalentActive(spells.raze) or not talentData:IsTalentActive(spells.maul) or not talentData:IsTalentActive(spells.harnessedRage) then
				line:Hide()
			else
				ModifiedRageCost(line, line.resourceAmount * spells.harnessedRage.attributes.resourceMod)
			end
		end,
		razeKillingBlow = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]]
			local talentData = line.data.talents
			if not talentData:IsTalentActive(spells.raze) or not talentData:IsTalentActive(spells.killingBlow) then
				line:Hide()
			else
				ModifiedRageCost(line, line.resourceAmount + spells.killingBlow.attributes.resourceMod)
			end
		end,
		razeHarnessedRage = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]]
			local talentData = line.data.talents
			if not talentData:IsTalentActive(spells.raze) or not talentData:IsTalentActive(spells.harnessedRage) then
				line:Hide()
			else
				ModifiedRageCost(line, line.resourceAmount * spells.harnessedRage.attributes.resourceMod)
			end
		end,
	},
}


---@class TRB.Classes.Mainline.Druid.RestorationSpells : TRB.Classes.Mainline.Druid.DruidBaseSpells
---@field public efflorescence TRB.Classes.SpellBase
---@field public lifetreading TRB.Classes.SpellBase
---@field public lifebloom TRB.Classes.SpellBase
---@field public incarnationTreeOfLife TRB.Classes.SpellBase
---@field public swiftmend TRB.Classes.SpellBase
---@field public reforestation TRB.Classes.SpellBase
---@field public potentEnchantments TRB.Classes.SpellBase
---@field public clearcasting TRB.Classes.SpellBase
---@field public omenOfClarity TRB.Classes.SpellBase
---@field public regrowth TRB.Classes.SpellBase
TRB.Classes.Mainline.Druid.RestorationSpells = setmetatable({}, {__index = TRB.Classes.Mainline.Druid.DruidBaseSpells})
TRB.Classes.Mainline.Druid.RestorationSpells.__index = TRB.Classes.Mainline.Druid.RestorationSpells

function TRB.Classes.Mainline.Druid.RestorationSpells:New()
    ---@type TRB.Classes.Mainline.Druid.DruidBaseSpells
    local druidBase = TRB.Classes.Mainline.Druid.DruidBaseSpells
    self = setmetatable(druidBase:New(), TRB.Classes.Mainline.Druid.RestorationSpells) --[[@as TRB.Classes.Mainline.Druid.RestorationSpells]]

    -- Call of the Elder Druid gives Restoration a second charge while it lasts.
    self.frenziedRegeneration.hasCharges = true

    -- Restoration Spec Talents
    self.efflorescence = TRB.Classes.SpellBase:New({
        id = 145205,
        castId = 145205,
        duration = 30,
        isTalent = true
    })
    self.lifetreading = TRB.Classes.SpellBase:New({
        id = 1217941,
        isTalent = true
    })
    self.lifebloom = TRB.Classes.SpellBase:New({
        id = 33763,
        castId = 33763,
        isTalent = true
    })
    self.incarnationTreeOfLife = TRB.Classes.SpellBase:New({
        id = 117679,
        talentId = 33891,
        castId = 33891,
        isTalent = true,
        duration = 30
    })
    self.swiftmend = TRB.Classes.SpellBase:New({
        id = 18562,
        castId = 18562
    })
    -- Every few Swiftmends grant Incarnation: Tree of Life. The ones before leave a stack each, which fires SPELL_UPDATE_COOLDOWN
    -- with the buff's id.
    self.reforestation = TRB.Classes.SpellBase:New({
        id = 392356,
        buffId = 392360,
        isTalent = true,
        duration = 10,
        maxStacks = 3
    })
    -- Lengthens what Reforestation grants.
    self.potentEnchantments = TRB.Classes.SpellBase:New({
        id = 429420,
        isTalent = true,
        durationMod = 6
    })
    self.clearcasting = TRB.Classes.SpellBase:New({
        id = 16870
    })
    -- The talent that grants Restoration's Clearcasting.
    self.omenOfClarity = TRB.Classes.SpellBase:New({
        id = 113043,
        isTalent = true
    })
    -- Clearcasting makes it free and lights its button.
    self.regrowth = TRB.Classes.SpellBase:New({
        id = 8936,
        primaryResourceType = Enum.PowerType.Mana
    })

    return self
end

---Fills barTextVariables for Restoration Druid options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Druid.RestorationSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Druid.RestorationSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.RestorationSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#efflorescence", icon = spells.efflorescence.icon, description = spells.efflorescence.name, printInSettings = true },
		{ variable = "#clearcasting", icon = spells.clearcasting.icon, description = spells.clearcasting.name, printInSettings = true },
		{ variable = "#incarnation", icon = spells.incarnationTreeOfLife.icon, description = spells.incarnationTreeOfLife.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["DruidRestorationBarTextVariable_mana"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["DruidRestorationBarTextVariable_manaPercent"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourcePercent", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["DruidRestorationBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["DruidRestorationBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$energy", description = L["DruidFeralBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["DruidFeralBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = L["DruidFeralBarTextVariable_comboPoints"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = L["DruidFeralBarTextVariable_comboPointsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rage", description = L["DruidGuardianBarTextVariable_rage"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$rageMax", description = L["DruidGuardianBarTextVariable_rageMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$incarnationTime", description = L["DruidRestorationBarTextVariable_incarnationTime"], printInSettings = true, color = false },

		{ variable = "$clearcastingActive", description = L["DruidRestorationBarTextVariable_clearcastingActive"], printInSettings = true, color = false },

		{ variable = "$efflorescenceTime", description = L["DruidRestorationBarTextVariable_efflorescenceTime"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Restoration, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Druid.RestorationSpells.GetCastbarTickProfiles()
	return {
		-- Tranquility
		[740] = { mode = "fixedCount", baseDuration = 6, tickCount = 7, firstTickAtStart = true },
		-- Convoke the Spirits: 16 spells over 4s; Cenarius' Guidance trims it to 12 over 3s (tick modifier)
		[391528] = { mode = "fixedCount", baseDuration = 4, tickCount = 16 },
    }
end

---Gets built-in castbar tick modifiers for Restoration (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
function TRB.Classes.Mainline.Druid.RestorationSpells.GetCastbarTickModifiers()
	return {
		-- Convoke the Spirits
		[391528] = {
			-- Cenarius' Guidance: 25% shorter Convoke -- 4s/16 ticks becomes 3s/12
			{ talentId = 393371, bonusTicks = -4, bonusDuration = -1 },
		},
	}
end

--[[
    BarGroups Factory for Druid
    Creates the appropriate BarGroup instances for each Druid specialization.
    
    Balance: Primary bar (N=1) only
    Feral: Primary bar (N=1) + Combo Points (N=5, can be 6 with talents)
    Guardian: Primary bar (N=1) only
    Restoration: Primary bar (N=1) only
]]

---@class TRB.Classes.Mainline.Druid.BarGroupsFactory
TRB.Classes.Mainline.Druid.BarGroupsFactory = {}
TRB.Classes.Mainline.Druid.BarGroupsFactory.__index = TRB.Classes.Mainline.Druid.BarGroupsFactory

---Creates BarGroup instances for the specified Druid specialization
---@param specId integer # 1=Balance, 2=Feral, 3=Guardian, 4=Restoration
---@return table<string, TRB.Classes.BarGroup> # Table of bar groups keyed by name
function TRB.Classes.Mainline.Druid.BarGroupsFactory:CreateForSpec(specId)
    local barGroups = {}
    
    -- Check if form switching is enabled for non-Feral specs
    local specNames = { [1] = "balance", [2] = "feral", [3] = "guardian", [4] = "restoration" }
    local specName = specNames[specId]
    local druidSettings = TRB.Data.settings and TRB.Data.settings.druid and TRB.Data.settings.druid[specName]
    -- enableFormSwitching defaults to true. Only skip secondary bar if explicitly set to false.
    local enableFormSwitching = true
    if druidSettings and druidSettings.displayBar and druidSettings.displayBar.enableFormSwitching == false then
        enableFormSwitching = false
    end

    -- showComboPoints allows specs to display combo points (Feral defaults to true, others to false)
    local showComboPoints = false
    if druidSettings and druidSettings.displayBar and druidSettings.displayBar.showComboPoints then
        showComboPoints = true
    end
    
    -- Create secondary bar when showComboPoints is enabled (or not explicitly disabled for Feral),
    -- or when form switching could require it.
    local createSecondary = (specId == 2 and showComboPoints ~= false) or enableFormSwitching or showComboPoints

    if specId == 1 then -- Balance
        -- Primary Astral Power bar only (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Combo Points (5 nodes) - for form-based switching to Cat form
        if createSecondary then
            barGroups.secondary = TRB.Classes.BarGroup:New(
                UIParent,
                "TwintopResourceBarFrame_ComboPoint",
                5,
                false -- not primary
            )
        end

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )

        -- Mana bar (1 node) - optional secondary mana display for Balance
        barGroups.mana = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Mana",
            1,
            false -- not primary
        )

    elseif specId == 2 then -- Feral
        -- Primary Energy bar (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Combo Points (5 nodes by default, can be 6 with talents)
        -- Secondary bars are parented to UIParent for independent visibility
        barGroups.secondary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_ComboPoint",
            5,
            false -- not primary
        )

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )

    elseif specId == 3 then -- Guardian
        -- Primary Rage bar only (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Combo Points (5 nodes) - for form-based switching to Cat form
        if createSecondary then
            barGroups.secondary = TRB.Classes.BarGroup:New(
                UIParent,
                "TwintopResourceBarFrame_ComboPoint",
                5,
                false -- not primary
            )
        end

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )

        -- Ironfur bar (1 node) - remaining duration of the tracked Ironfur applications
        barGroups.ironfur = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Ironfur",
            1,
            false -- not primary
        )

    elseif specId == 4 then -- Restoration
        -- Primary Mana bar only (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Combo Points (5 nodes) - for form-based switching to Cat form
        if createSecondary then
            barGroups.secondary = TRB.Classes.BarGroup:New(
                UIParent,
                "TwintopResourceBarFrame_ComboPoint",
                5,
                false -- not primary
            )
        end

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )
    end

    return barGroups
end

---Gets the bar group configuration for a spec
---@param specId integer
---@return table # Configuration describing the bar groups for this spec
function TRB.Classes.Mainline.Druid.BarGroupsFactory:GetSpecConfiguration(specId)
    -- Per-form primary thresholds reuse the central max-resource registry (shared with the options
    -- panels) so form-resource maxes are never hardcoded. Each form maps to a form-spec's resource.
    local maxRes = TRB.Data.maxResource.druid
    if specId == 1 then -- Balance
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "AstralPower",
                -- Form-switched primary bar: each shapeshift form shows a different resource. Custom
                -- thresholds get one sub-target per form-resource, shown only in that form. Mana is
                -- unified across its two physical bars (dedicated bar in Moonkin, primary otherwise).
                subTargetsRequireFormSwitching = true,
                subTargets = {
                    { key = "astralPower", resourceType = "AstralPower", powerType = Enum.PowerType.LunarPower, scale = "raw", max = maxRes.balance.astralPower, maxField = "maxAstralPower", factor = 10, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 1 } },
                    { key = "energy", resourceType = "Energy", powerType = Enum.PowerType.Energy, scale = "raw", max = maxRes.feral.energy, maxField = "maxEnergy", factor = 1, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 2 } },
                    { key = "rage", resourceType = "Rage", powerType = Enum.PowerType.Rage, scale = "raw", max = maxRes.guardian.rage, maxField = "maxRage", factor = 10, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 3 } },
                    { key = "mana", resourceType = "Mana", powerType = Enum.PowerType.Mana, scale = "percent", max = 100, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 1, 4 }, altBarKey = "mana", altWhenContextValue = 1 },
                }
            },
            secondary = {
                maxNodes = 5,
                isPrimary = false,
                resourceType = "ComboPoints"
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            },
            mana = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Mana"
            },
        }
    elseif specId == 2 then -- Feral
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Energy",
                subTargetsRequireFormSwitching = true,
                subTargets = {
                    { key = "energy", resourceType = "Energy", powerType = Enum.PowerType.Energy, scale = "raw", max = maxRes.feral.energy, maxField = "maxEnergy", factor = 1, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 2 } },
                    { key = "rage", resourceType = "Rage", powerType = Enum.PowerType.Rage, scale = "raw", max = maxRes.guardian.rage, maxField = "maxRage", factor = 10, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 3 } },
                    { key = "mana", resourceType = "Mana", powerType = Enum.PowerType.Mana, scale = "percent", max = 100, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 4 } },
                }
            },
            secondary = {
                maxNodes = 5,
                isPrimary = false,
                resourceType = "ComboPoints"
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            }
        }
    elseif specId == 3 then -- Guardian
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Rage",
                subTargetsRequireFormSwitching = true,
                subTargets = {
                    { key = "energy", resourceType = "Energy", powerType = Enum.PowerType.Energy, scale = "raw", max = maxRes.feral.energy, maxField = "maxEnergy", factor = 1, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 2 } },
                    { key = "rage", resourceType = "Rage", powerType = Enum.PowerType.Rage, scale = "raw", max = maxRes.guardian.rage, maxField = "maxRage", factor = 10, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 3 } },
                    { key = "mana", resourceType = "Mana", powerType = Enum.PowerType.Mana, scale = "percent", max = 100, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 4 } },
                }
            },
            secondary = {
                maxNodes = 5,
                isPrimary = false,
                resourceType = "ComboPoints"
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            },
            ironfur = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Ironfur"
            }
        }
    elseif specId == 4 then -- Restoration
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Mana",
                subTargetsRequireFormSwitching = true,
                subTargets = {
                    { key = "energy", resourceType = "Energy", powerType = Enum.PowerType.Energy, scale = "raw", max = maxRes.feral.energy, maxField = "maxEnergy", factor = 1, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 2 } },
                    { key = "rage", resourceType = "Rage", powerType = Enum.PowerType.Rage, scale = "raw", max = maxRes.guardian.rage, maxField = "maxRage", factor = 10, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 3 } },
                    { key = "mana", resourceType = "Mana", powerType = Enum.PowerType.Mana, scale = "percent", max = 100, decimals = 0, contextAttribute = "druidDisplaySpecId", contextValues = { 4 } },
                }
            },
            secondary = {
                maxNodes = 5,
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

    return {}
end

-- Register barTextVariables fillers for cross-class options panel support
TRB.Data.barTextVariablesRegistry = TRB.Data.barTextVariablesRegistry or {}
TRB.Data.barTextVariablesRegistry["druid_balance"] = TRB.Classes.Mainline.Druid.BalanceSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["druid_feral"] = TRB.Classes.Mainline.Druid.FeralSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["druid_guardian"] = TRB.Classes.Mainline.Druid.GuardianSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["druid_restoration"] = TRB.Classes.Mainline.Druid.RestorationSpells.FillBarTextVariables

-- Register built-in castbar channel tick profiles for spec default settings
TRB.Data.castbarTickProfilesRegistry = TRB.Data.castbarTickProfilesRegistry or {}
TRB.Data.castbarTickProfilesRegistry["druid_balance"] = TRB.Classes.Mainline.Druid.BalanceSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["druid_feral"] = TRB.Classes.Mainline.Druid.FeralSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["druid_guardian"] = TRB.Classes.Mainline.Druid.GuardianSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["druid_restoration"] = TRB.Classes.Mainline.Druid.RestorationSpells.GetCastbarTickProfiles

-- Register built-in castbar tick modifiers (talent/buff-conditional bonus ticks)
TRB.Data.castbarTickModifiersRegistry = TRB.Data.castbarTickModifiersRegistry or {}
TRB.Data.castbarTickModifiersRegistry["druid_balance"] = TRB.Classes.Mainline.Druid.BalanceSpells.GetCastbarTickModifiers
TRB.Data.castbarTickModifiersRegistry["druid_feral"] = TRB.Classes.Mainline.Druid.FeralSpells.GetCastbarTickModifiers
TRB.Data.castbarTickModifiersRegistry["druid_guardian"] = TRB.Classes.Mainline.Druid.GuardianSpells.GetCastbarTickModifiers
TRB.Data.castbarTickModifiersRegistry["druid_restoration"] = TRB.Classes.Mainline.Druid.RestorationSpells.GetCastbarTickModifiers

-- Register class sets whose bonuses the addon reacts to. Functions\Item.lua counts the equipped pieces of
-- every registered set once per gear change and caches it.
TRB.Classes.Mainline.Druid.FeralSpells.midnightSeason2SetKey = "druid_feral_midnightSeason2"
TRB.Data.itemSetRegistry = TRB.Data.itemSetRegistry or {}
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[TRB.Classes.Mainline.Druid.FeralSpells.midnightSeason2SetKey] = {
	headId = 271528,
	shoulderId = 271526,
	chestId = 271531,
	handId = 271529,
	legId = 271527,
}
TRB.Classes.Mainline.Druid.FeralSpells.midnightSeason3SetKey = "druid_feral_midnightSeason3"
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[TRB.Classes.Mainline.Druid.FeralSpells.midnightSeason3SetKey] = {
	headId = 281829,
	shoulderId = 281827,
	chestId = 281832,
	handId = 281830,
	legId = 281828,
}

-- Register audio cue vocabularies
do
	local L = TRB.Localization

	TRB.Functions.AudioCues:Register("druid_balance", {
		builtIns = {
			{
				id = "ssReady",
				label = L["DruidBalanceAudioStarsurgeReady"],
				trigger = L["DruidBalanceAudioTriggerStarsurgeReady"],
				tooltip = L["DruidBalanceAudioStarsurgeCheckboxTooltip"],
			},
			{
				id = "sfReady",
				label = L["DruidBalanceAudioStarfallReady"],
				trigger = L["DruidBalanceAudioTriggerStarfallReady"],
				tooltip = L["DruidBalanceAudioStarfallCheckboxTooltip"],
			},
		},
	})

	TRB.Functions.AudioCues:Register("druid_feral", {
		builtIns = {
			{
				id = "apexPredatorsCraving",
				label = L["DruidFeralAudioApexPredatorsCravingProc"],
				trigger = L["DruidFeralAudioTriggerApexPredatorsCraving"],
				tooltip = L["DruidFeralCheckboxApexPredatorsCravingProcTooltip"],
			},
		},
		counters = {
			{
				id = "comboPoints",
				label = L["DruidFeralAudioCueSourceComboPoints"],
				description = L["DruidFeralAudioCueSourceComboPointsDescription"],
				sliderLabel = L["DruidFeralComboPointThresholdSliderTitle"],
				defaultName = L["DruidFeralAudioCueComboPointDefaultName"],
				min = 0,
				max = 5,
				step = 1,
				decimals = 0,
				compare = "atLeast",
				requiresCombat = true,
				legacyIds = { "comboPointThreshold1", "comboPointThreshold2" },
				defaultCues = {
					{
						id = "comboPointThreshold1",
						name = L["DruidFeralAudioComboPointThreshold1"],
						enabled = false,
						sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
						soundName = L["LSMSoundBoxingArenaGong"],
						thresholdValue = 3,
					},
					{
						id = "comboPointThreshold2",
						name = L["DruidFeralAudioComboPointThreshold2"],
						enabled = false,
						sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
						soundName = L["LSMSoundBoxingArenaGong"],
						thresholdValue = 5,
					},
				},
			},
		},
	})
end

-- Spec descriptors: the traits Core needs to know about these specs (see Core\Classes\SpecDescriptor.lua).
-- Everything class-specific that shared code used to hard-code by class/spec id is declared here instead.
do
	local L = TRB.Localization
	local SpecDescriptor = TRB.Classes.SpecDescriptor
	-- Druid display follows the shapeshift form: cat form shows Feral's combo points, bear form Guardian's
	-- rage, moonkin Balance's astral power, everything else the mana bar. Core asks these hooks instead of
	-- knowing any of that.
	local FERAL, GUARDIAN, BALANCE, RESTORATION = 2, 3, 1, 4

	---Which spec's settings the current form displays, honoring the spec's enableFormSwitching option.
	---@param specId integer
	---@param formName string
	---@param activeSpecSettings table?
	---@return integer
	local function GetDisplaySpecId(specId, formName, activeSpecSettings)
		local displayBar = activeSpecSettings and activeSpecSettings.displayBar
		if displayBar and displayBar.enableFormSwitching == false then
			return specId
		end
		if formName == "cat" then
			return FERAL
		elseif formName == "bear" then
			return GUARDIAN
		elseif formName == "moonkin" then
			return specId == BALANCE and BALANCE or RESTORATION
		end
		return RESTORATION
	end

	---Whether a form-dependent bar is eligible to show right now. Secondary (combo points) is native in
	---cat form; in other forms the showComboPoints checkbox decides (defaults on for Feral, off otherwise).
	---The mana bar shows only for Balance while the primary bar shows Astral Power.
	---@param barKey string
	---@param activeSpecSettings table?
	---@return boolean?
	local function IsBarEligibleForLayout(barKey, activeSpecSettings)
		if barKey ~= "secondary" and barKey ~= "mana" then
			return nil
		end
		local specId = TRB.Data.character.specId
		local currentForm = TRB.Data.character.currentShapeshiftForm or "humanoid"
		local displaySpecId = GetDisplaySpecId(specId, currentForm, activeSpecSettings)
		local displayBar = activeSpecSettings and activeSpecSettings.displayBar
		if barKey == "secondary" then
			if displaySpecId == FERAL then
				return true
			elseif specId == FERAL then
				return not displayBar or displayBar.showComboPoints ~= false
			else
				return displayBar ~= nil and displayBar.showComboPoints == true
			end
		end
		return specId == BALANCE and displaySpecId == BALANCE
	end

	---Non-Feral specs borrow Feral's combo point configuration while form switching or showComboPoints is on.
	---@param activeSpecSettings table?
	---@return boolean
	local function IsSharedSecondaryActive(activeSpecSettings)
		local displayBar = activeSpecSettings and activeSpecSettings.displayBar
		local enableFormSwitching = not (displayBar and displayBar.enableFormSwitching == false)
		local showComboPoints = displayBar ~= nil and displayBar.showComboPoints == true
		return enableFormSwitching or showComboPoints
	end

	SpecDescriptor:DeclareForClass("druid", {
		forms = {
			IsBarEligibleForLayout = IsBarEligibleForLayout,
			exportDisplayBarKeys = { "enableFormSwitching", "showComboPoints" },
			defaultForm = "humanoid",
			visibilityGroupTitle = L["ShowBarVisibilityGroupDruidForms"],
			visibilityConditions = {
				{ key = "isDruidHumanoidForm", label = L["ShowBarVisibilityConditionDruidHumanoidForm"], forms = { humanoid = true } },
				{ key = "isDruidTravelFormAny", label = L["ShowBarVisibilityConditionDruidTravelFormAny"], forms = { travel = true, aquatic = true, flight = true, swiftFlight = true } },
				{ key = "isDruidStagForm", label = L["ShowBarVisibilityConditionDruidStagForm"], forms = { travel = true } },
				{ key = "isDruidFlightForm", label = L["ShowBarVisibilityConditionDruidFlightForm"], forms = { flight = true } },
				{ key = "isDruidSwiftFlightForm", label = L["ShowBarVisibilityConditionDruidSwiftFlightForm"], forms = { swiftFlight = true } },
				{ key = "isDruidAquaticForm", label = L["ShowBarVisibilityConditionDruidAquaticForm"], forms = { aquatic = true } },
				{ key = "isDruidCatForm", label = L["ShowBarVisibilityConditionDruidCatForm"], forms = { cat = true } },
				{ key = "isDruidBearForm", label = L["ShowBarVisibilityConditionDruidBearForm"], forms = { bear = true } },
				{ key = "isDruidMoonkinForm", label = L["ShowBarVisibilityConditionDruidMoonkinForm"], forms = { moonkin = true } },
			},
		},
		formIndependentBars = { "totems" },
	})
	for _, specName in ipairs({ "balance", "guardian", "restoration" }) do
		SpecDescriptor:Declare("druid_" .. specName, {
			secondary = { sharedFrom = "druid_feral", IsSharedActive = IsSharedSecondaryActive },
		})
	end

	SpecDescriptor:Declare("druid_balance", {
		manaBar = true,
		customBars = { "mana" },
		barTextAnchorFrames = {
			secondary = {
				{ label = L["ComboPoint1"], frame = "ComboPoint_1" }, { label = L["ComboPoint2"], frame = "ComboPoint_2" }, { label = L["ComboPoint3"], frame = "ComboPoint_3" }, { label = L["ComboPoint4"], frame = "ComboPoint_4" },
				{ label = L["ComboPoint5"], frame = "ComboPoint_5" },
			},
			astralPower = { { label = L["AstralPowerBar"], frame = "AstralPowerBar" } },
			energy = { { label = L["EnergyBar"], frame = "EnergyBar" } },
			mana = { { label = L["ManaBar"], frame = "ManaBar" } },
			rage = { { label = L["RageBar"], frame = "RageBar" } },
		},
	})
	SpecDescriptor:Declare("druid_feral", {
		manaBar = true,
		barTextAnchorFrames = {
			secondary = {
				{ label = L["ComboPoint1"], frame = "ComboPoint_1" }, { label = L["ComboPoint2"], frame = "ComboPoint_2" }, { label = L["ComboPoint3"], frame = "ComboPoint_3" }, { label = L["ComboPoint4"], frame = "ComboPoint_4" },
				{ label = L["ComboPoint5"], frame = "ComboPoint_5" },
			},
			energy = { { label = L["EnergyBar"], frame = "EnergyBar" } },
			mana = { { label = L["ManaBar"], frame = "ManaBar" } },
			rage = { { label = L["RageBar"], frame = "RageBar" } },
		},
	})
	SpecDescriptor:Declare("druid_guardian", {
		manaBar = true,
		customBars = { "ironfur" },
		formIndependentBars = { "ironfur", "totems" },
		barTextAnchorFrames = {
			secondary = {
				{ label = L["ComboPoint1"], frame = "ComboPoint_1" }, { label = L["ComboPoint2"], frame = "ComboPoint_2" }, { label = L["ComboPoint3"], frame = "ComboPoint_3" }, { label = L["ComboPoint4"], frame = "ComboPoint_4" },
				{ label = L["ComboPoint5"], frame = "ComboPoint_5" },
			},
			energy = { { label = L["EnergyBar"], frame = "EnergyBar" } },
			ironfur = { { label = L["IronfurBar"], frame = "IronfurBar" } },
			mana = { { label = L["ManaBar"], frame = "ManaBar" } },
			rage = { { label = L["RageBar"], frame = "RageBar" } },
		},
	})
	SpecDescriptor:Declare("druid_restoration", {
		manaBar = true,
		barTextAnchorFrames = {
			secondary = {
				{ label = L["ComboPoint1"], frame = "ComboPoint_1" }, { label = L["ComboPoint2"], frame = "ComboPoint_2" }, { label = L["ComboPoint3"], frame = "ComboPoint_3" }, { label = L["ComboPoint4"], frame = "ComboPoint_4" },
				{ label = L["ComboPoint5"], frame = "ComboPoint_5" },
			},
			energy = { { label = L["EnergyBar"], frame = "EnergyBar" } },
			mana = { { label = L["ManaBar"], frame = "ManaBar" } },
			rage = { { label = L["RageBar"], frame = "RageBar" } },
		},
	})
end
