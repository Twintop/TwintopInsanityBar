local _, TRB = ...
local L = TRB.Localization

-- Druid (Mainline): each specialization has its own resource, a bar for each resource the other shapeshift forms use, and
-- Combo Points.

---@class TRB.Classes.Mainline.Druid.DruidBaseSpells : TRB.Classes.SpecializationSpellsBase
---@field public frenziedRegeneration TRB.Classes.SpellThreshold
---@field public ironfur TRB.Classes.SpellThreshold
---@field public ferociousBiteMinimum TRB.Classes.SpellComboPointThreshold
---@field public ferociousBiteMaximum TRB.Classes.SpellComboPointThreshold
---@field public shred TRB.Classes.SpellComboPointThreshold
---@field public rake TRB.Classes.SpellComboPointThreshold
---@field public rip TRB.Classes.SpellComboPointThreshold
---@field public maim TRB.Classes.SpellComboPointThreshold

---Adds the Cat Form and Bear Form abilities every specialization has to a new spell set.
---@param spells TRB.Classes.Mainline.Druid.DruidBaseSpells
---@param energyBar string? # The bar that shows Energy; nil is the resource bar
---@param rageBar string? # The bar that shows Rage; nil is the resource bar
local function AddFormAbilities(spells, energyBar, rageBar)
    -- Bear Form abilities
    spells.frenziedRegeneration = TRB.Classes.SpellThreshold:New({
        id = 22842,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "frenziedRegeneration",
        hasCooldown = true,
		rangeCheck = false,
        category = "defensive",
        barTarget = rageBar
    })
    spells.ironfur = TRB.Classes.SpellThreshold:New({
        id = 192081,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "ironfur",
		rangeCheck = false,
        baseDuration = 7,
        -- Ironfur's 0.5s cooldown against its longest talented duration bounds how many can be live at once
        maxStacks = 21,
        category = "defensive",
        barTarget = rageBar
    })

    -- Cat Form abilities
    spells.ferociousBiteMinimum = TRB.Classes.SpellComboPointThreshold:New({
        id = 22568,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "ferociousBiteMinimum",
        isSnowflake = true,
        category = "offensive",
        barTarget = energyBar
    })
    spells.ferociousBiteMaximum = TRB.Classes.SpellComboPointThreshold:New({
        id = 22568,
        primaryResourceType = Enum.PowerType.Energy,
        primaryResourceTypeMod = 2,
        comboPoints = true,
        settingKey = "ferociousBiteMaximum",
        isSnowflake = true,
        category = "offensive",
        canHaveAudioCue = false,
        barTarget = energyBar
    })
    spells.shred = TRB.Classes.SpellComboPointThreshold:New({
        id = 5221,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "shred",
        isClearcasting = true,
        category = "offensive",
        barTarget = energyBar
    })
    spells.rake = TRB.Classes.SpellComboPointThreshold:New({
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
        category = "offensive",
        barTarget = energyBar
    })
    spells.rip = TRB.Classes.SpellComboPointThreshold:New({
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
        category = "offensive",
        barTarget = energyBar
    })
    spells.maim = TRB.Classes.SpellComboPointThreshold:New({
        id = 22570,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "maim",
        hasCooldown = true,
        cooldown = 20,
        isTalent = true,
        category = "utility",
        barTarget = energyBar
    })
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

---Adds Balance's abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Druid.BalanceSpells
local function FillBalanceSpells(spells)
    AddFormAbilities(spells, "energy", "rage")

    -- Druid Class Baseline Abilities
    spells.moonfire = TRB.Classes.SpellBase:New({
        id = 164812,
        resource = 6,
        pandemic = true,
        baseDuration = 22,
        baseline = true
    })

    -- Druid Class Talents
    spells.starfire = TRB.Classes.SpellBase:New({
        id = 194153,
        resource = 8,
        baseline = true,
        isTalent = true,
        hasCastCount = true
    })
    spells.starsurge = TRB.Classes.SpellThreshold:New({
        id = 78674,
        primaryResourceType = Enum.PowerType.LunarPower,
        settingKey = "starsurge",
        isTalent = true,
        baseline = true,
        isSnowflake = true,
        category = "offensive"
    })
    spells.starsurge2 = TRB.Classes.SpellThreshold:New({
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
    spells.starsurge3 = TRB.Classes.SpellThreshold:New({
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
    spells.sunfire = TRB.Classes.SpellBase:New({
        id = 164815,
        resource = 6,
        pandemic = true,
        baseDuration = 18,
        isTalent = true
    })

    -- Balance Spec Baseline Abilities
    spells.wrath = TRB.Classes.SpellBase:New({
        id = 190984,
        resource = 6,
        hasCastCount = true
    })
    spells.starfall = TRB.Classes.SpellThreshold:New({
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
    spells.eclipseSolar = TRB.Classes.SpellBase:New({
        id = 48517,
        castId = 1233346,
        duration = 15
    })
    spells.eclipseLunar = TRB.Classes.SpellBase:New({
        id = 48518,
        castId = 1233272,
        duration = 15
    })
    spells.celestialAlignment = TRB.Classes.SpellBase:New({
        id = 383410,
        talentId = 194223,
        castId = 383410,
        isTalent = true,
        duration = 15
    })
    spells.stellarFlare = TRB.Classes.SpellBase:New({
        id = 202347,
        resource = 12,
        pandemic = true,
        baseDuration = 24,
        isTalent = true
    })
    spells.wildSurges = TRB.Classes.SpellBase:New({
        id = 406890,
        isTalent = true,
        resourceMod = 2
    })
    spells.soulOfTheForest = TRB.Classes.SpellBase:New({
        id = 114107,
        modifier = {
            wrath = 0.4,
            starfire = 0.4
        },
        isTalent = true
    })
    spells.incarnationChosenOfElune = TRB.Classes.SpellBase:New({
        id = 102560,
        talentId = 394013,
        castId = 390414,
        isTalent = true,
        duration = 20
    })
    spells.newMoon = TRB.Classes.SpellBase:New({
        id = 274281,
        resource = 10,
        recharge = 20,
        isTalent = true,
        theEternalMoon = 1
    })
    spells.halfMoon = TRB.Classes.SpellBase:New({
        id = 274282,
        resource = 20,
        theEternalMoon = 1
    })
    spells.fullMoon = TRB.Classes.SpellBase:New({
        id = 274283,
        resource = 40,
        boundlessMoonlight = 2
    })

    spells.meteorStorm = TRB.Classes.SpellBase:New({
        id = 1240262,
        isTalent = true,
        durationMod = 0.5
    })

    -- Keeper of the Grove
    -- Replaces Starsurge at the same cost while its proc is up.
    spells.dreamsurge = TRB.Classes.SpellBase:New({
        id = 1320129
    })
    -- Makes Dreamsurge cast a Starfall as well. A Starfall cast event this close to the Dreamsurge's is that same Starfall.
    spells.dreamTorrent = TRB.Classes.SpellBase:New({
        id = 1321950,
        isTalent = true,
        starfallPairWindow = 0.3
    })

    -- Elune's Chosen
    spells.boundlessMoonlight = TRB.Classes.SpellBase:New({
        id = 424058,
        isTalent = true,
        resourceMod = 3
    })
    spells.theEternalMoon = TRB.Classes.SpellBase:New({
        id = 424113,
        isTalent = true,
        moonResourceMod = 3,
        furyResourceMod = 6
    })
    spells.moonGuardian = TRB.Classes.SpellBase:New({
        id = 429520,
        isTalent = true,
        resourceMod = 2
    })
    --Set Bonuses
end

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

---Adds Feral's abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Druid.FeralSpells
local function FillFeralSpells(spells)
    AddFormAbilities(spells, nil, "rage")

    -- Feral Spec Baseline Abilities
    spells.swipe = TRB.Classes.SpellComboPointThreshold:New({
        id = 106785,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 1,
        settingKey = "swipe",
        isClearcasting = true,
        isSnowflake = true,
        isTalent = false,
        baseline = true,
        rangeCheck = false,
        category = "offensive"
    })

    -- Feral Spec Talents
    spells.clearcasting = TRB.Classes.SpellBase:New({
        id = 135700
    })
    -- The talent that grants Feral's Clearcasting.
    spells.omenOfClarity = TRB.Classes.SpellBase:New({
        id = 16864,
        isTalent = true
    })
    spells.primalWrath = TRB.Classes.SpellComboPointThreshold:New({
        id = 285381,
        primaryResourceType = Enum.PowerType.Energy,
        comboPoints = true,
        settingKey = "primalWrath",
        isTalent = true,
        rangeCheck = false,
        category = "offensive"
    })
    spells.lunarInspiration = TRB.Classes.SpellBase:New({
        id = 155580,
        isTalent = true
    })
    spells.moonfire = TRB.Classes.SpellComboPointThreshold:New({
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
    spells.berserk = TRB.Classes.SpellBase:New({
        id = 106951,
        castId = 106951,
        isTalent = true,
        energizeId = 343216,
        tickRate = 1.5,
        duration = 15,
        offset = 0
    })
    spells.feralFrenzy = TRB.Classes.SpellComboPointThreshold:New({
        id = 274837,
        primaryResourceType = Enum.PowerType.Energy,
        comboPointsGenerated = 5,
        settingKey = "feralFrenzy",
        isTalent = true,
        hasCooldown = true,
        isSnowflake = true,
        category = "offensive"
    })
    spells.franticFrenzy = TRB.Classes.SpellComboPointThreshold:New({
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
    spells.incarnationAvatarOfAshamane = TRB.Classes.SpellBase:New({
        id = 102543,
        castId = 102558,
        castId2 = 102543,
        isTalent = true,
        tickRate = 1.5,
        duration = 20,
        offset = 0.5
    })
    spells.circleOfLifeAndDeath = TRB.Classes.SpellBase:New({
        id = 391969,
        isTalent = true,
        modifier = 0.75
    })
    spells.apexPredatorsCraving = TRB.Classes.SpellBase:New({
        id = 391882,
        talentId = 391881,
        isTalent = true
    })
    -- Druid of the Claw
    spells.empoweredShapeshifting = TRB.Classes.SpellBase:New({
        id = 441689,
        isTalent = true
    })
    spells.ravageMinimum = TRB.Classes.SpellComboPointThreshold:New({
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
    spells.ravageMaximum = TRB.Classes.SpellComboPointThreshold:New({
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
    spells.frenziedRegeneration = TRB.Classes.SpellThreshold:New({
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
    spells.halazzisFury = TRB.Classes.SpellBase:New({
        id = 1301600
    })
    -- Midnight Season 2 set bonus (4pc extends Berserk/Avatar of Ashamane by fourPieceDuration, 2pc grants
    -- halazzisFury). The set's piece ids live in TRB.Data.itemSetRegistry at the bottom of this file.
    spells.midnightSeason2SetBonus = TRB.Classes.SpellBase:New({
        fourPieceDuration = 10
    })
    -- Midnight Season 3 2pc: replaces Swipe while a charge is up, at its own lower cost.
    spells.voidSlash = TRB.Classes.SpellBase:New({
        id = 1326642,
        primaryResourceType = Enum.PowerType.Energy
    })
end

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

---Adds Guardian's abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Druid.GuardianSpells
local function FillGuardianSpells(spells)
    AddFormAbilities(spells, "energy", nil)

    -- Innate Resolve gives Guardian a second charge.
    spells.frenziedRegeneration.hasCharges = true

    spells.maul = TRB.Classes.SpellThreshold:New({
        id = 6807,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "maul",
        isSnowflake = true,
        category = "offensive"
    })
    spells.maulKillingBlow = TRB.Classes.SpellThreshold:New({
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
    spells.maulHarnessedRage = TRB.Classes.SpellThreshold:New({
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
    spells.raze = TRB.Classes.SpellThreshold:New({
        id = 400254,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Rage,
        settingKey = "raze",
        category = "offensive"
    })
    spells.razeKillingBlow = TRB.Classes.SpellThreshold:New({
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
    spells.razeHarnessedRage = TRB.Classes.SpellThreshold:New({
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
    spells.berserk = TRB.Classes.SpellBase:New({
        id = 50334,
        castId = 50334,
        isTalent = true,
        duration = 15
    })
    spells.incarnationGuardianOfUrsoc = TRB.Classes.SpellBase:New({
        id = 102558,
        castId = 102558,
        isTalent = true,
        duration = 30
    })
    spells.harnessedRage = TRB.Classes.SpellBase:New({
        id = 1253035,
        isTalent = true,
        resourceMod = 2
    })
    spells.killingBlow = TRB.Classes.SpellBase:New({
        id = 1252994,
        isTalent = true,
        resourceMod = 20
    })
    spells.mangle = TRB.Classes.SpellBase:New({
        id = 33917
    })
    spells.ursocsEndurance = TRB.Classes.SpellBase:New({
        id = 393611,
        isTalent = true,
        durationMod = 2
    })
    -- Mangle banks this; the next Ironfur or Frenzied Regeneration consumes it.
    spells.guardianOfElune = TRB.Classes.SpellBase:New({
        id = 155578,
        isTalent = true,
        duration = 15,
        durationMod = 3
    })
end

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

---Adds Restoration's abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Druid.RestorationSpells
local function FillRestorationSpells(spells)
    AddFormAbilities(spells, "energy", "rage")

    -- Call of the Elder Druid gives Restoration a second charge while it lasts.
    spells.frenziedRegeneration.hasCharges = true

    -- Restoration Spec Talents
    spells.efflorescence = TRB.Classes.SpellBase:New({
        id = 145205,
        castId = 145205,
        duration = 30,
        isTalent = true
    })
    spells.lifetreading = TRB.Classes.SpellBase:New({
        id = 1217941,
        isTalent = true
    })
    spells.lifebloom = TRB.Classes.SpellBase:New({
        id = 33763,
        castId = 33763,
        isTalent = true
    })
    spells.incarnationTreeOfLife = TRB.Classes.SpellBase:New({
        id = 117679,
        talentId = 33891,
        castId = 33891,
        isTalent = true,
        duration = 30
    })
    spells.swiftmend = TRB.Classes.SpellBase:New({
        id = 18562,
        castId = 18562
    })
    -- Every few Swiftmends grant Incarnation: Tree of Life. The ones before leave a stack each, which fires SPELL_UPDATE_COOLDOWN
    -- with the buff's id.
    spells.reforestation = TRB.Classes.SpellBase:New({
        id = 392356,
        buffId = 392360,
        isTalent = true,
        duration = 10,
        maxStacks = 3
    })
    -- Lengthens what Reforestation grants.
    spells.potentEnchantments = TRB.Classes.SpellBase:New({
        id = 429420,
        isTalent = true,
        durationMod = 6
    })
    spells.clearcasting = TRB.Classes.SpellBase:New({
        id = 16870
    })
    -- The talent that grants Restoration's Clearcasting.
    spells.omenOfClarity = TRB.Classes.SpellBase:New({
        id = 113043,
        isTalent = true
    })
    -- Clearcasting makes it free and lights its button.
    spells.regrowth = TRB.Classes.SpellBase:New({
        id = 8936,
        primaryResourceType = Enum.PowerType.Mana
    })
end

---Balance's own bar text values, listed after the resources'.
---@return table[]
local function BalanceBarTextValues()
	return {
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
	}
end

---Feral's own bar text values, listed after the resources'.
---@return table[]
local function FeralBarTextValues()
	return {
		{ variable = "$ravageActive", description = "", printInSettings = false, color = false },
		{ variable = "$berserkTime", description = L["DruidFeralBarTextVariable_berserkTime"], printInSettings = true, color = false },
		{ variable = "$incarnationTime", description = "", printInSettings = false, color = false },
		{ variable = "$incarnationTicks", description = L["DruidFeralBarTextVariable_incarnationTicks"], printInSettings = true, color = false },
		{ variable = "$incarnationTickTime", description = L["DruidFeralBarTextVariable_incarnationTickTime"], printInSettings = true, color = false },
		{ variable = "$incarnationNextCp", description = L["DruidFeralBarTextVariable_incarnationNextCp"], printInSettings = true, color = false },
		{ variable = "$halazzisFuryTime", timer = "halazzisFury", description = L["DruidFeralBarTextVariable_halazzisFuryTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
		{ variable = "$clearcastingActive", description = L["DruidFeralBarTextVariable_clearcastingActive"], printInSettings = true, color = false },
	}
end

---Guardian's own bar text values, listed after the resources'.
---@return table[]
local function GuardianBarTextValues()
	return {
		{ variable = "$berserkTime", description = L["DruidGuardianBarTextVariable_berserkTime"], printInSettings = true, color = false },
		{ variable = "$incarnationTime", description = "", printInSettings = false, color = false },
		{ variable = "$ironfurStacks", description = L["DruidGuardianBarTextVariable_ironfurStacks"], printInSettings = true, color = false },
		{ variable = "$ironfurTime", description = L["DruidGuardianBarTextVariable_ironfurTime"], printInSettings = true, color = false },
		{ variable = "$ironfurNextStackTime", description = L["DruidGuardianBarTextVariable_ironfurNextStackTime"], printInSettings = true, color = false },
	}
end

---Restoration's own bar text values, listed after the resources'.
---@return table[]
local function RestorationBarTextValues()
	return {
		{ variable = "$incarnationTime", timer = "incarnationTreeOfLife", description = L["DruidRestorationBarTextVariable_incarnationTime"], printInSettings = true, color = false },
		{ variable = "$clearcastingActive", description = L["DruidRestorationBarTextVariable_clearcastingActive"], printInSettings = true, color = false },
		{ variable = "$efflorescenceTime", timer = "efflorescence", description = L["DruidRestorationBarTextVariable_efflorescenceTime"], printInSettings = true, color = false },
	}
end

---Balance's channels, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function BalanceTickProfiles()
	return {
		-- Convoke the Spirits: 16 spells over 4s; Cenarius' Guidance trims it to 12 over 3s (tick modifier)
		[391528] = { mode = "fixedCount", baseDuration = 4, tickCount = 16 },
	}
end

---The talents that change Balance's channels, keyed by the channel's spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
local function BalanceTickModifiers()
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

---Feral's channels, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function FeralTickProfiles()
	return {
		-- Convoke the Spirits: 16 spells over 4s; Cenarius' Guidance trims it to 12 over 3s (tick modifier)
		[391528] = { mode = "fixedCount", baseDuration = 4, tickCount = 16 },
	}
end

---The talents that change Feral's channels, keyed by the channel's spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
local function FeralTickModifiers()
	return {
		-- Convoke the Spirits
		[391528] = {
			-- Cenarius' Guidance: 25% shorter Convoke -- 4s/16 ticks becomes 3s/12
			{ talentId = 391548, bonusTicks = -4, bonusDuration = -1 },
		},
	}
end

---Guardian's channels, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function GuardianTickProfiles()
	return {
		-- Emerald Slumber: the data's 0.9s period fits 8 heals inside 8s; the tooltip shows them every second
		[329042] = { mode = "fixedCount", baseDuration = 8, tickCount = 8 },
		-- Convoke the Spirits: 16 spells over 4s; Cenarius' Guidance trims it to 12 over 3s (tick modifier)
		[391528] = { mode = "fixedCount", baseDuration = 4, tickCount = 16 },
	}
end

---The talents that change Guardian's channels, keyed by the channel's spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
local function GuardianTickModifiers()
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

---Restoration's channels, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function RestorationTickProfiles()
	return {
		-- Tranquility
		[740] = { mode = "fixedCount", baseDuration = 6, tickCount = 7, firstTickAtStart = true },
		-- Convoke the Spirits: 16 spells over 4s; Cenarius' Guidance trims it to 12 over 3s (tick modifier)
		[391528] = { mode = "fixedCount", baseDuration = 4, tickCount = 16 },
	}
end

---The talents that change Restoration's channels, keyed by the channel's spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
local function RestorationTickModifiers()
	return {
		-- Convoke the Spirits
		[391528] = {
			-- Cenarius' Guidance: 25% shorter Convoke -- 4s/16 ticks becomes 3s/12
			{ talentId = 393371, bonusTicks = -4, bonusDuration = -1 },
		},
	}
end

---@class TRB.Classes.Mainline.Druid.ThresholdState : TRB.Classes.ThresholdState
---@field public apexPredatorsCraving boolean
---@field public isClearcasting boolean
---@field public isVoidSlashUp boolean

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

---The rules a specialization without its own has for the form abilities.
---@type TRB.Classes.ThresholdSnowflakes
local formSnowflakes = {
	steadySpells = {
		ferociousBiteMaximum = MaximumCostCurve,
	},
}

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
local balanceSnowflakes = {
	steadySpells = {
		starsurge = TRB.Classes.ThresholdLine.ColorByUsable,
		starsurge2 = StarsurgeMulticast,
		starsurge3 = StarsurgeMulticast,
		starfall = TRB.Classes.ThresholdLine.ColorByUsable,
		ferociousBiteMaximum = MaximumCostCurve,
	},
}

---@type TRB.Classes.ThresholdSnowflakes
local feralSnowflakes = {
	before = {
		-- A Clearcasting-empowered ability keeps the over color and skips every other rule.
		isClearcasting = function(line)
			return (line.state --[[@as TRB.Classes.Mainline.Druid.ThresholdState]]).isClearcasting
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
			if (line.state --[[@as TRB.Classes.Mainline.Druid.ThresholdState]]).isVoidSlashUp then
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

---Killing Blow and Harnessed Rage move the line off Maul or Raze's cost; a curve colors it against secret Rage.
---@param line TRB.Classes.ThresholdLine
---@param resourceAmount number
local function ModifiedRageCost(line, resourceAmount)
	line.resourceAmount = resourceAmount
	line:ApplyCostCurve(1, resourceAmount)
end

---@type TRB.Classes.ThresholdSnowflakes
local guardianSnowflakes = {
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
		ferociousBiteMaximum = MaximumCostCurve,
	},
}

---@type TRB.Classes.AudioCueCounterSource
local comboPointCounter = {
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
}

---The Combo Points bar every specialization has.
---@param isFeral boolean # Feral also colors the Combo Points that Berserk is about to generate
---@return TRB.Templates.ArchetypeSecondary
local function ComboPoints(isFeral)
	---@type TRB.Templates.BarColor[]
	local colors = {
		{ key = "base", color = "FFFFFF00", label = L["ResourceComboPoints"] },
		{ key = "penultimate", label = L["ComboPointColorPickerPenultimate"] },
		{ key = "final", label = L["ComboPointColorPickerFinal"] },
	}
	if isFeral then
		colors[1].checkbox = {
			key = "generation",
			default = true,
			label = L["DruidFeralCheckboxShowIncomingGeneration"],
			tooltip = L["DruidFeralCheckboxShowIncomingGeneration"],
		}
		colors[4] = { key = "regenerating" }
	end
	return {
		resourceType = "ComboPoints",
		name = L["ResourceComboPoints"],
		colorTarget = "comboPoints",
		colorLabels = {
			header = L["ComboPointColorsHeader"],
			sameColor = L["ComboPointCheckboxUseHighestForAll"],
			sameColorTooltip = L["ComboPointCheckboxUseHighestForAllTooltip"],
			border = L["ComboPointColorPickerBorder"],
			background = L["ComboPointColorPickerBackground"],
		},
		colors = colors,
		borderColor = "FFFF7C0A",
		backgroundColor = "66000000",
		nodeLabels = { L["ComboPoint1"], L["ComboPoint2"], L["ComboPoint3"], L["ComboPoint4"], L["ComboPoint5"] },
		maxNodes = 5,
		powerType = Enum.PowerType.ComboPoints,
		variable = "comboPoints",
		labels = { value = L["DruidFeralBarTextVariable_comboPoints"], max = L["DruidFeralBarTextVariable_comboPointsMax"] },
		audioCueSource = comboPointCounter,
		-- Feral's custom lines dim their icon by the power's curve; the others' gray it by the plain count.
		descriptor = not isFeral and { thresholdValueAttribute = "resource2" } or nil,
	}
end

---@type TRB.Templates.SpecBar
local energyBar = {
	key = "energy",
	archetype = "energy",
	percent = false,
	frameName = "TwintopResourceBarFrame_Energy",
	smooth = true,
	sharesTextures = true,
	aliasesResource = true,
	inPlaceForms = { "cat" },
	anchors = { { label = L["EnergyBar"], frame = "EnergyBar" } },
}

---@type TRB.Templates.SpecBar
local rageBar = {
	key = "rage",
	archetype = "rage",
	percent = false,
	frameName = "TwintopResourceBarFrame_Rage",
	smooth = true,
	sharesTextures = true,
	aliasesResource = true,
	inPlaceForms = { "bear" },
	anchors = { { label = L["RageBar"], frame = "RageBar" } },
}

local casterForms = { "humanoid", "travel", "aquatic", "flight", "swiftFlight", "treeOfLife", "treant" }

---The Mana bar of the forms that cast without a resource of their own.
---@param textColor string
---@param forms string[]
---@return TRB.Templates.SpecBar
local function CasterManaBar(textColor, forms)
	return {
		key = "formMana",
		archetype = "mana",
		resourceType = "CasterFormMana",
		name = L["ResourceManaCasterForms"],
		frameName = "TwintopResourceBarFrame_FormMana",
		smooth = true,
		sharesTextures = true,
		aliasesResource = true,
		inPlaceForms = forms,
		textColor = { key = "manaBar", color = textColor, label = L["ManaBarTextColor"] },
		-- Balance's class module puts its text on the Moonkin Form bar instead while that one shows.
		anchors = { { label = L["ManaBar"], frame = "ManaBar" } },
	}
end

local everyCasterForm = { "isDruidHumanoidForm", "isDruidTravelFormAny", "isDruidTreeOfLifeForm", "isDruidTreantForm" }

---The caster forms' conditions and the ones given.
---@param ... string
---@return string[]
local function CasterFormsAnd(...)
	local conditions = { ... }
	for _, condition in ipairs(everyCasterForm) do
		conditions[#conditions + 1] = condition
	end
	return conditions
end

local everyFormButCat = CasterFormsAnd("isDruidBearForm", "isDruidMoonkinForm")
local everyFormButBear = CasterFormsAnd("isDruidCatForm", "isDruidMoonkinForm")
local everyFormButMoonkin = CasterFormsAnd("isDruidCatForm", "isDruidBearForm")

---@type TRB.Classes.SpecDescriptor
local druidDescriptor = {
	manaBar = true,
	forms = {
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
			{ key = "isDruidTreeOfLifeForm", label = L["ShowBarVisibilityConditionDruidTreeOfLifeForm"], forms = { treeOfLife = true } },
			{ key = "isDruidTreantForm", label = L["ShowBarVisibilityConditionDruidTreantForm"], forms = { treant = true } },
		},
		conditionsStayWithBar = true,
		freesSpace = { secondary = true, mana = true },
		-- A specialization saved by an older version keeps these until it is brought over, so an export has to carry them.
		exportDisplayBarKeys = { "enableFormSwitching", "showComboPoints" },
	},
}

TRB.Templates.Classes:DefineClass("druid", {
	balance = {
		archetype = "astralPower",
		anchors = { { label = L["AstralPowerBar"], frame = "AstralPowerBar" } },
		spells = FillBalanceSpells,
		icons = {
			"wrath", "starfire", "starsurge", "starfall",
			{ spell = "celestialAlignment", names = { "eclipse" }, description = L["DruidBalanceIconDescription_eclipse"] },
			"celestialAlignment",
			{ spell = "incarnationChosenOfElune", names = { "icoe", "coe", "incarnation", "incarnationChosenOfElune" } },
			{ spell = "eclipseSolar", names = { "solar", "eclipseSolar", "solarEclipse" } },
			{ spell = "eclipseLunar", names = { "lunar", "eclipseLunar", "lunarEclipse" } },
			"soulOfTheForest", "stellarFlare", "newMoon", "halfMoon", "fullMoon",
			{ spell = "newMoon", names = { "moon" }, description = L["DruidBalanceIconDescription_moon"] },
		},
		buffs = { "celestialAlignment", "eclipseLunar", "eclipseSolar", "incarnationChosenOfElune", "newMoon", "starfall" },
		indicators = {
			{
				key = "eclipseEnd",
				gate = true,
				color = "FFFF0000",
				targets = { astralPowerBar = { bar = true } },
				label = L["DruidBalanceCheckboxEclipseEnding"],
				tooltip = L["DruidBalanceIndicatorEclipseEndTooltip"],
				colorLabel = L["DruidBalanceIndicatorEclipseEndColor"],
				endOf = {
					key = "eclipse",
					sectionHeader = L["DruidBalanceHeaderEndOfEclipseConfiguration"],
					gcdRadioLabel = L["DruidBalanceCheckboxEclipseGcds"],
					gcdSliderLabel = L["DruidBalanceEclipseGcds"],
					timeRadioLabel = L["DruidBalanceCheckboxEclipseTime"],
					timeSliderLabel = L["DruidBalanceEclipseTime"],
				},
			},
			{
				key = "celestial",
				gate = true,
				color = "FF4A95CE",
				targets = { astralPowerBar = { bar = true } },
				label = L["DruidBalanceCheckboxCelestial"],
				tooltip = L["DruidBalanceIndicatorCelestialTooltip"],
				colorLabel = L["DruidBalanceColorPickerCelestialAlignment"],
			},
			{
				key = "solar",
				gate = true,
				color = "FFFFEE00",
				targets = { astralPowerBar = { bar = true } },
				label = L["DruidBalanceCheckboxSolar"],
				tooltip = L["DruidBalanceIndicatorSolarTooltip"],
				colorLabel = L["DruidBalanceColorPickerEclipseSolar"],
			},
			{
				key = "lunar",
				gate = true,
				color = "FF144D72",
				targets = { astralPowerBar = { bar = true } },
				label = L["DruidBalanceCheckboxLunar"],
				tooltip = L["DruidBalanceIndicatorLunarTooltip"],
				colorLabel = L["DruidBalanceColorPickerEclipseLunar"],
			},
			{
				key = "touchTheCosmos",
				gate = true,
				color = "FFD65CFF",
				targets = { astralPowerBar = { border = true } },
				label = L["DruidBalanceIndicatorTouchTheCosmos"],
				tooltip = L["DruidBalanceIndicatorTouchTheCosmosTooltip"],
				colorLabel = L["DruidBalanceIndicatorTouchTheCosmosColor"],
			},
		},
		barTextValues = BalanceBarTextValues,
		tickProfiles = BalanceTickProfiles,
		tickModifiers = BalanceTickModifiers,
		thresholdSnowflakes = balanceSnowflakes,
		secondary = ComboPoints(false),
		secondaryAnchor = "energy",
		bars = {
			CasterManaBar("FF0000FF", casterForms),
			energyBar,
			rageBar,
			-- Moonkin Form's Mana, which has no bar text variables since the caster forms' bar has them.
			{
				key = "mana",
				frameName = "TwintopResourceBarFrame_Mana",
				maxNodes = 1,
				resourceType = "Mana",
				powerToken = "MANA",
				colorTarget = "manaBar",
				smooth = true,
				startsHidden = true,
				sharesTextures = true,
			},
		},
		hiddenWhen = {
			primary = everyFormButMoonkin,
			formMana = { "isDruidCatForm", "isDruidBearForm", "isDruidMoonkinForm" },
			energy = everyFormButCat,
			rage = everyFormButBear,
			secondary = everyFormButCat,
			mana = everyFormButMoonkin,
		},
		audioCues = {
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
		},
		descriptor = druidDescriptor,
	},
	feral = {
		archetype = "energy",
		anchors = { { label = L["EnergyBar"], frame = "EnergyBar" } },
		spells = FillFeralSpells,
		icons = {
			"apexPredatorsCraving", "berserk", "halazzisFury", "clearcasting", "feralFrenzy",
			{ spell = "ferociousBiteMinimum", names = { "ferociousBite" } },
			{ spell = "incarnationAvatarOfAshamane", names = { "incarnation", "incarnationAvatarOfAshamane" } },
			"lunarInspiration", "maim", "moonfire", "primalWrath", "rake",
			{ spell = "ravageMinimum", names = { "ravage" } },
			"rip", "shred", "swipe",
		},
		stealth = true,
		castingLabel = L["DruidRestorationBarTextVariable_casting"],
		castingColors = {},
		buffs = {
			"apexPredatorsCraving", "berserk", "clearcasting", "halazzisFury", "incarnationAvatarOfAshamane", "ravageMinimum",
		},
		indicators = {
			{
				key = "apexPredator",
				gate = "apexPredatorsCraving",
				color = "FFE75480",
				targets = { energyBar = { bar = true } },
				label = L["DruidFeralCheckboxApexPredator"],
				tooltip = L["DruidFeralIndicatorApexPredatorTooltip"],
				colorLabel = L["DruidFeralIndicatorApexPredatorColor"],
			},
			{
				key = "ravage",
				buff = "ravageMinimum",
				color = "FFF4B183",
				targets = { comboPoints = { bar = true } },
				label = L["DruidFeralCheckboxRavage"],
				tooltip = L["DruidFeralIndicatorRavageTooltip"],
				colorLabel = L["DruidFeralIndicatorRavageColor"],
			},
			{
				key = "clearcasting",
				gate = "omenOfClarity",
				color = "FF4A95CE",
				targets = { energyBar = { bar = true } },
				label = L["DruidFeralCheckboxClearcasting"],
				tooltip = L["DruidFeralIndicatorClearcastingTooltip"],
				colorLabel = L["DruidFeralIndicatorClearcastingColor"],
			},
			{
				key = "halazzisFury",
				buff = "halazzisFury",
				gate = true,
				color = "FF00FFFF",
				targets = { energyBar = { border = true } },
				label = L["DruidFeralCheckboxHalazzisFury"],
				tooltip = L["DruidFeralIndicatorHalazzisFuryTooltip"],
				colorLabel = L["DruidFeralIndicatorHalazzisFuryColor"],
			},
			{
				key = "maxBite",
				gate = true,
				color = "FF009900",
				targets = { energyBar = { bar = true } },
				isGradient = true,
				label = L["DruidFeralCheckboxMaxBite"],
				tooltip = L["DruidFeralIndicatorMaxBiteTooltip"],
				colorLabel = L["DruidFeralIndicatorMaxBiteColor"],
			},
		},
		barTextValues = FeralBarTextValues,
		tickProfiles = FeralTickProfiles,
		tickModifiers = FeralTickModifiers,
		thresholdSnowflakes = feralSnowflakes,
		secondary = ComboPoints(true),
		bars = {
			CasterManaBar("FF4D4DFF", { "moonkin", unpack(casterForms) }),
			rageBar,
		},
		hiddenWhen = {
			primary = everyFormButCat,
			formMana = { "isDruidCatForm", "isDruidBearForm" },
			rage = everyFormButBear,
			secondary = everyFormButCat,
		},
		audioCues = {
			builtIns = {
				{
					id = "apexPredatorsCraving",
					label = L["DruidFeralAudioApexPredatorsCravingProc"],
					trigger = L["DruidFeralAudioTriggerApexPredatorsCraving"],
					tooltip = L["DruidFeralCheckboxApexPredatorsCravingProcTooltip"],
					sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\AirHorn.ogg",
					soundName = L["LSMSoundAirHorn"],
				},
			},
		},
		descriptor = druidDescriptor,
	},
	guardian = {
		archetype = "rage",
		anchors = { { label = L["RageBar"], frame = "RageBar" } },
		spells = FillGuardianSpells,
		icons = { "berserk", "ironfur" },
		castingLabel = false,
		buffs = { "berserk", "guardianOfElune", "incarnationGuardianOfUrsoc", "ironfur" },
		indicators = {
			{
				key = "berserkEnd",
				gate = { "berserk", "incarnationGuardianOfUrsoc" },
				color = "FFFF5555",
				targets = { rageBar = { bar = true } },
				label = L["DruidGuardianCheckboxBerserkEnding"],
				tooltip = L["DruidGuardianIndicatorBerserkEndTooltip"],
				colorLabel = L["DruidGuardianIndicatorBerserkEndColor"],
				endOf = {
					key = "berserk",
					sectionHeader = L["DruidGuardianEndOfBerserkConfigurationHeader"],
					gcdRadioLabel = L["DruidGuardianCheckboxBerserkGcds"],
					gcdSliderLabel = L["DruidGuardianBerserkGcds"],
					timeRadioLabel = L["DruidGuardianCheckboxBerserkTime"],
					timeSliderLabel = L["DruidGuardianBerserkTime"],
				},
			},
			{
				key = "berserk",
				gate = { "berserk", "incarnationGuardianOfUrsoc" },
				color = "FFFFCC55",
				targets = { rageBar = { bar = true } },
				label = L["DruidGuardianCheckboxBerserkActive"],
				tooltip = L["DruidGuardianIndicatorBerserkTooltip"],
				colorLabel = L["DruidGuardianIndicatorBerserkColor"],
			},
		},
		barTextValues = GuardianBarTextValues,
		tickProfiles = GuardianTickProfiles,
		tickModifiers = GuardianTickModifiers,
		thresholdSnowflakes = guardianSnowflakes,
		secondary = ComboPoints(false),
		secondaryAnchor = "energy",
		bars = {
			CasterManaBar("FF4D4DFF", { "moonkin", unpack(casterForms) }),
			energyBar,
			{
				key = "ironfur",
				frameName = "TwintopResourceBarFrame_Ironfur",
				maxNodes = 1,
				resourceType = "Ironfur",
				colorTarget = "ironfurBar",
				anchors = { { label = L["IronfurBar"], frame = "IronfurBar" } },
			},
		},
		hiddenWhen = {
			primary = everyFormButBear,
			formMana = { "isDruidCatForm", "isDruidBearForm" },
			energy = everyFormButCat,
			secondary = everyFormButCat,
			ironfur = everyFormButBear,
		},
		descriptor = druidDescriptor,
	},
	restoration = {
		archetype = "mana",
		anchors = { { label = L["ManaBar"], frame = "ManaBar" } },
		spells = FillRestorationSpells,
		icons = {
			"efflorescence", "clearcasting",
			{ spell = "incarnationTreeOfLife", names = { "incarnation" } },
		},
		buffs = { "clearcasting", "efflorescence", "incarnationTreeOfLife" },
		indicators = {
			{
				key = "incarnationEnd",
				gate = { "incarnationTreeOfLife", "reforestation" },
				color = "FFDD5500",
				targets = { manaBar = { bar = true } },
				label = L["DruidRestorationCheckboxIncarnationEnding"],
				tooltip = L["DruidRestorationIndicatorIncarnationEndTooltip"],
				colorLabel = L["DruidRestorationIndicatorIncarnationEndColor"],
				endOf = {
					key = "incarnation",
					sectionHeader = L["DruidRestorationEndOfIncarnationConfigurationHeader"],
					gcdRadioLabel = L["DruidRestorationCheckboxIncarnationGcds"],
					gcdSliderLabel = L["DruidRestorationIncarnationGcds"],
					timeRadioLabel = L["DruidRestorationCheckboxIncarnationTime"],
					timeSliderLabel = L["DruidRestorationIncarnationTime"],
				},
			},
			{
				key = "incarnation",
				gate = { "incarnationTreeOfLife", "reforestation" },
				color = "FF005500",
				targets = { manaBar = { bar = true } },
				label = L["DruidRestorationCheckboxIncarnation"],
				tooltip = L["DruidRestorationIndicatorIncarnationTooltip"],
				colorLabel = L["DruidRestorationIndicatorIncarnationColor"],
			},
			{
				key = "noEfflorescence",
				gate = "efflorescence",
				color = "FFFF0000",
				targets = { manaBar = { bar = true } },
				modifiers = { onlyInCombat = true },
				label = L["DruidRestorationCheckboxNoEfflorescence"],
				tooltip = L["DruidRestorationIndicatorNoEfflorescenceTooltip"],
				colorLabel = L["DruidRestorationIndicatorNoEfflorescenceColor"],
			},
			{
				key = "clearcasting",
				gate = "omenOfClarity",
				color = "FF4A95CE",
				targets = { manaBar = { bar = true } },
				label = L["DruidRestorationCheckboxClearcasting"],
				tooltip = L["DruidRestorationIndicatorClearcastingTooltip"],
				colorLabel = L["DruidRestorationIndicatorClearcastingColor"],
			},
		},
		barTextValues = RestorationBarTextValues,
		tickProfiles = RestorationTickProfiles,
		tickModifiers = RestorationTickModifiers,
		thresholdSnowflakes = formSnowflakes,
		secondary = ComboPoints(false),
		secondaryAnchor = "energy",
		bars = { energyBar, rageBar },
		hiddenWhen = {
			primary = { "isDruidCatForm", "isDruidBearForm" },
			energy = everyFormButCat,
			rage = everyFormButBear,
			secondary = everyFormButCat,
		},
		descriptor = druidDescriptor,
	},
})

-- Class sets whose bonuses the addon reacts to; Functions\Item.lua counts the equipped pieces of each.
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
