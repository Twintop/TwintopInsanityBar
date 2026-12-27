local _, TRB = ...
local L = TRB.Localization

-- Mage (Mainline): Mana, with Arcane Charges, Fire Blast's charges, or Icicles as the secondary bar.

---@class TRB.Classes.Mainline.Mage.ArcaneSpells : TRB.Classes.SpecializationSpellsBase
---@field arcaneSurge TRB.Classes.SpellBase
---@field arcaneMissiles TRB.Classes.SpellBase
---@field arcaneExplosion TRB.Classes.SpellBase
---@field arcanePulse TRB.Classes.SpellBase
---@field arcaneSalvo TRB.Classes.SpellBase
---@field spellfireSalvo TRB.Classes.SpellBase
---@field midnightSeason3SetKey string # Key the set's pieces are registered under in TRB.Data.itemSetRegistry
---@field clearcasting TRB.Classes.SpellBase
---@field improvedClearcasting TRB.Classes.SpellBase
---@field prismaticBolt TRB.Classes.SpellBase
---@field prismaticBolt2 TRB.Classes.SpellBase
---@field prismaticBolt3 TRB.Classes.SpellBase
---@field overpoweredMissiles TRB.Classes.SpellBase

---Adds the Arcane abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Mage.ArcaneSpells
local function FillArcaneSpells(spells)
    -- Mage Class Baseline Abilities

    -- Arcane Baseline Abilities
    spells.arcaneSurge = TRB.Classes.SpellBase:New({
        id = 365350,
        duration = 15
    })
    -- Arcane Missiles' button glows while any Clearcasting is up, and each of these three casts spends one.
    spells.arcaneMissiles = TRB.Classes.SpellBase:New({
        id = 5143
    })
    spells.arcaneExplosion = TRB.Classes.SpellBase:New({
        id = 1449
    })
    spells.arcanePulse = TRB.Classes.SpellBase:New({
        id = 1243460
    })

    -- Mage Class Talents

    -- Arcane Spec Talents

    -- Stacks are read off Arcane Barrage's cast count, so the bar tracks that spell, not the talent.
    spells.arcaneSalvo = TRB.Classes.SpellBase:New({
        id = 44425,
        talentId = 384452,
        isTalent = true,
        maxStacks = 20,
        -- What the Midnight Season 3 two-piece adds to the maximum.
        midnightSeason3MaxStacksMod = 5
    })
    spells.spellfireSalvo = TRB.Classes.SpellBase:New({
        id = 1260616,
        isTalent = true,
        maxStacksMod = 5
    })
    -- The stacks are secret in combat, so they are counted: each gain fires SPELL_UPDATE_COOLDOWN on gainEventId.
    spells.clearcasting = TRB.Classes.SpellBase:New({
        id = 1277420,
        gainEventId = 263725,
        maxStacks = 1,
        -- The Cooldown Manager tracks the buff under its own id, not the overlay's.
        cdmSpellId = 79684,
        simpleBuff = "always"
    })
    spells.improvedClearcasting = TRB.Classes.SpellBase:New({
        id = 321420,
        isTalent = true,
        maxStacksMod = 2
    })
    -- Glows on the Arcane Blast button it replaces.
    -- One talent node with three entries; any of them grants the proc.
    spells.prismaticBolt = TRB.Classes.SpellBase:New({
        id = 1295924,
        talentId = 1295923,
        duration = 60
    })
    spells.prismaticBolt2 = TRB.Classes.SpellBase:New({
        id = 1295924,
        talentId = 1295944,
        duration = 60
    })
    spells.prismaticBolt3 = TRB.Classes.SpellBase:New({
        id = 1295924,
        talentId = 1295946,
        duration = 60
    })
    -- Lights no button: each gain fires SPELL_UPDATE_COOLDOWN on its id, and the next Arcane Missiles spends it.
    spells.overpoweredMissiles = TRB.Classes.SpellBase:New({
        id = 1277009,
        talentId = 1244329,
        duration = 30,
        simpleBuff = "always"
    })
end

---Arcane's own bar text values.
---@return table[]
local function ArcaneBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		-- Duration is read from the spell description at cast time, so this stays a plain number.
		{ variable = "$arcaneSurgeTime", description = L["MageArcaneBarTextVariable_arcaneSurgeTime"], printInSettings = true, color = false, timer = "arcaneSurge" },
		-- Stack count comes from Arcane Barrage's cast count, which is secret in combat.
		{ variable = "$arcaneSalvoStacks", description = L["MageArcaneBarTextVariable_arcaneSalvoStacks"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$arcaneSalvoStacksMax", description = L["MageArcaneBarTextVariable_arcaneSalvoStacksMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		-- Stacks are counted from events, so they stay plain numbers; the time only exists in the Cooldown Manager.
		{ variable = "$clearcastingStacks", description = L["MageArcaneBarTextVariable_clearcastingStacks"], printInSettings = true, color = false, stacks = "clearcasting" },
		{ variable = "$clearcastingStacksMax", description = L["MageArcaneBarTextVariable_clearcastingStacksMax"], printInSettings = true, color = false },
		{ variable = "$clearcastingTime", description = L["MageArcaneBarTextVariable_clearcastingTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED, timer = "clearcasting" },
		{ variable = "$prismaticBoltTime", description = L["MageArcaneBarTextVariable_prismaticBoltTime"], printInSettings = true, color = false, timer = "prismaticBolt" },
		{ variable = "$overpoweredMissilesTime", description = L["MageArcaneBarTextVariable_overpoweredMissilesTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED, timer = "overpoweredMissiles" },
	}
end

---Gets built-in castbar channel tick profiles for Arcane, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function ArcaneTickProfiles()
	return {
		-- Arcane Missiles
		[5143] = { mode = "fixedCount", baseDuration = 2, tickCount = 5, firstTickAtStart = true, chains = true },
		-- Evocation
		[12051] = { mode = "fixedCount", baseDuration = 3, tickCount = 7, firstTickAtStart = true },
		-- Kleptomania
		[198100] = { mode = "fixedCount", baseDuration = 4, tickCount = 9, firstTickAtStart = true },
		-- Arcanosphere
		[353128] = { mode = "fixedCount", baseDuration = 4, tickCount = 4 },
	}
end

-- Keys the sets are registered under at the bottom of this file.
local arcaneMidnightSeason2SetKey = "mage_arcane_midnightSeason2"
local midnightSeason1SetKey = "mage_midnightSeason1"

---Gets built-in castbar tick modifiers for Arcane (talent/set/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
local function ArcaneTickModifiers()
	return {
		-- Arcane Missiles
		[5143] = {
			-- Amplification: +2 missiles while talented
			{ talentId = 236628, bonusTicks = 2 },
			-- Midnight Season 2 (2pc): +1 missile over the same channel duration
			{ setBonus = arcaneMidnightSeason2SetKey, setBonusPieces = 2, bonusTicks = 1 },
		},
	}
end

---@class TRB.Classes.Mainline.Mage.FireSpells : TRB.Classes.SpecializationSpellsBase
---@field fireBlast TRB.Classes.SpellBase
---@field flameOn TRB.Classes.SpellBase
---@field ferventFlickering TRB.Classes.SpellBase
---@field combustion TRB.Classes.SpellBase
---@field firedUp TRB.Classes.SpellBase
---@field heatingUp TRB.Classes.SpellBase
---@field hotStreak TRB.Classes.SpellBase
---@field frostfireBolt TRB.Classes.SpellBase
---@field frostfireEmpowerment TRB.Classes.SpellBase

---Adds the Fire abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Mage.FireSpells
local function FillFireSpells(spells)
    spells.fireBlast = TRB.Classes.SpellBase:New({
        id = 108853,
        talentId = 1246833,
        isTalent = true,
        hasCharges = true
    })

    -- Flame On: grants +1 Fire Blast charge
    spells.flameOn = TRB.Classes.SpellBase:New({
        id = 205029,
        talentId = 205029,
        isTalent = true,
    })

    -- Fervent Flickering: grants +1 Fire Blast charge
    spells.ferventFlickering = TRB.Classes.SpellBase:New({
        id = 387044,
        talentId = 387044,
        isTalent = true,
    })

    -- Savor the Moment's per-sphere extension is read off the spell description at cast.
    spells.combustion = TRB.Classes.SpellBase:New({
        id = 190319,
        isTalent = true,
        duration = 10
    })
    -- The last rank of the Fired Up node: every Fired Up during Combustion extends it. Each gain fires
    -- SPELL_UPDATE_COOLDOWN on the buff's id.
    spells.firedUp = TRB.Classes.SpellBase:New({
        id = 1257348,
        buffId = 1257350,
        isTalent = true,
        combustionExtension = 1
    })
    -- Haste is secret, so the GCD's share of its unhasted base stands in for it.
    spells.heatingUp = TRB.Classes.SpellBase:New({
        id = 48107,
        duration = 10,
        isHasted = true,
        baseGcd = 1.5,
        simpleBuff = "always"
    })
    spells.hotStreak = TRB.Classes.SpellBase:New({
        id = 48108,
        duration = 15,
        simpleBuff = "always",
        -- Buttons the proc lights: Pyroblast and Flamestrike, each with what can take its place.
        glowButtons = { [11366] = true, [460475] = true, [1262863] = true, [2120] = true, [460476] = true, [1254851] = true }
    })
    -- Frostfire Empowerment glows on the Frostfire Bolt button.
    spells.frostfireBolt = TRB.Classes.SpellBase:New({
        id = 431044,
        isTalent = true
    })
    spells.frostfireEmpowerment = TRB.Classes.SpellBase:New({
        id = 431177,
        talentId = 431176,
        duration = 20,
        simpleBuff = "always"
    })
end

---Fire's own bar text values.
---@return table[]
local function FireBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$fireBlastCharges", description = L["MageFireBarTextVariable_fireBlastCharges"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$fbCharges", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$fireBlastChargesMax", description = L["MageFireBarTextVariable_fireBlastChargesMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$fbChargesMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$fireBlastTime", description = L["MageFireBarTextVariable_fireBlastTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$fbTime", description = "", printInSettings = false, color = false, secret = true },
		-- Timed in Lua from the cast, the activation overlay, and the glows, so these stay plain numbers.
		{ variable = "$combustionTime", description = L["MageFireBarTextVariable_combustionTime"], printInSettings = true, color = false, timer = "combustion" },
		{ variable = "$heatingUpTime", description = L["MageFireBarTextVariable_heatingUpTime"], printInSettings = true, color = false },
		{ variable = "$hotStreakTime", description = L["MageFireBarTextVariable_hotStreakTime"], printInSettings = true, color = false },
		{ variable = "$frostfireEmpowermentTime", description = L["MageBarTextVariable_frostfireEmpowermentTime"], printInSettings = true, color = false },
	}
end

---@class TRB.Classes.Mainline.Mage.FrostSpells : TRB.Classes.SpecializationSpellsBase
---@field icicles TRB.Classes.SpellBase
---@field shatter TRB.Classes.SpellBase
---@field iceLance TRB.Classes.SpellBase
---@field glacialSpike TRB.Classes.SpellBase
---@field flashFreeze TRB.Classes.SpellBase
---@field everlastingFrost TRB.Classes.SpellBase
---@field crystallineRefraction TRB.Classes.SpellBase
---@field wintertide TRB.Classes.SpellBase
---@field fingersOfFrost TRB.Classes.SpellBase
---@field brainFreeze TRB.Classes.SpellBase
---@field flurry TRB.Classes.SpellBase
---@field thermalVoid TRB.Classes.SpellBase
---@field polishedFocus TRB.Classes.SpellBase
---@field summonWaterElemental TRB.Classes.SpellBase
---@field splinteringSorcery TRB.Classes.SpellBase
---@field frostfireBolt TRB.Classes.SpellBase
---@field frostfireEmpowerment TRB.Classes.SpellBase

---Adds the Frost abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Mage.FrostSpells
local function FillFrostSpells(spells)
    spells.icicles = TRB.Classes.SpellBase:New({
        id = 205473,
        talentId = 1246832,
        isTalent = true,
        maxStacks = 5,
        simpleBuff = "always"
    })
    spells.shatter = TRB.Classes.SpellBase:New({
        id = 1246769,
        maxStacks = 20,
        stackThreshold = 5
    })
    spells.iceLance = TRB.Classes.SpellBase:New({
        id = 30455
    })
    spells.glacialSpike = TRB.Classes.SpellBase:New({
        id = 199786
    })
    -- Flash Freeze: every Glacial Spike grants a Fingers of Frost charge
    spells.flashFreeze = TRB.Classes.SpellBase:New({
        id = 379993,
        isTalent = true
    })
    -- Frozen Orb grants Fingers of Frost.
    spells.everlastingFrost = TRB.Classes.SpellBase:New({
        id = 385167,
        isTalent = true
    })
    -- Ray of Frost generates Fingers of Frost.
    spells.crystallineRefraction = TRB.Classes.SpellBase:New({
        id = 1247544,
        isTalent = true
    })
    -- Frozen Orb can grant Brain Freeze.
    spells.wintertide = TRB.Classes.SpellBase:New({
        id = 378406,
        isTalent = true
    })
    spells.fingersOfFrost = TRB.Classes.SpellBase:New({
        id = 44544,
        talentId = 112965,
        duration = 15,
        maxStacks = 2
    })
    spells.brainFreeze = TRB.Classes.SpellBase:New({
        id = 190446,
        talentId = 190447,
        simpleBuff = "always"
    })
    -- Brain Freeze glows on the Flurry button.
    spells.flurry = TRB.Classes.SpellBase:New({
        id = 44614
    })
    -- Lights Ice Lance like Fingers of Frost does, until the next Ice Lance. Each gain fires SPELL_UPDATE_COOLDOWN on its id.
    spells.thermalVoid = TRB.Classes.SpellBase:New({
        id = 1247730,
        talentId = 1247729,
        duration = 8
    })
    spells.polishedFocus = TRB.Classes.SpellBase:New({
        id = 1261082,
        isTalent = true,
        stackThresholdMod = 1
    })
    -- Summon Water Elemental: grants Frost's pet, which gates the Pet bars
    spells.summonWaterElemental = TRB.Classes.SpellBase:New({
        id = 31687,
        isTalent = true
    })
    -- Hero talent tree markers: a talented entry in each tree stands in for the tree itself.
    spells.splinteringSorcery = TRB.Classes.SpellBase:New({
        id = 443739,
        isTalent = true
    })
    spells.frostfireBolt = TRB.Classes.SpellBase:New({
        id = 431044,
        isTalent = true
    })
    -- Frostfire Empowerment glows on the Frostfire Bolt button.
    spells.frostfireEmpowerment = TRB.Classes.SpellBase:New({
        id = 431177,
        talentId = 431176,
        duration = 20,
        simpleBuff = "always"
    })
end

---Frost's own bar text values.
---@return table[]
local function FrostBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		-- Stack count exists only on the Cooldown Manager's item for Shatter; the max is spell data.
		{ variable = "$shatterStacks", description = L["MageFrostBarTextVariable_shatterStacks"], printInSettings = true, color = false, secret = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED, category = varCategory.RESOURCES },
		{ variable = "$shatterStacksMax", description = L["MageFrostBarTextVariable_shatterStacksMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		-- Tracked in Lua off SPELL_UPDATE_USES, so these stay plain numbers rather than secrets.
		{ variable = "$fingersOfFrostStacks", description = L["MageFrostBarTextVariable_fingersOfFrostStacks"], printInSettings = true, color = false, stacks = "fingersOfFrost" },
		{ variable = "$fingersOfFrostStacksMax", description = L["MageFrostBarTextVariable_fingersOfFrostStacksMax"], printInSettings = true, color = false },
		{ variable = "$fingersOfFrostTime", description = L["MageFrostBarTextVariable_fingersOfFrostTime"], printInSettings = true, color = false, timer = "fingersOfFrost" },
		{ variable = "$brainFreezeTime", description = L["MageFrostBarTextVariable_brainFreezeTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED, timer = "brainFreeze" },
		-- Timed in Lua from the glow, so it stays a plain number.
		{ variable = "$frostfireEmpowermentTime", description = L["MageBarTextVariable_frostfireEmpowermentTime"], printInSettings = true, color = false },
	}
end

---Gets built-in castbar channel tick profiles for Frost, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function FrostTickProfiles()
	return {
		-- Water Jet, the Water Elemental's channel on the Pet Cast Bar
		[135029] = { mode = "fixedCount", baseDuration = 4, tickCount = 5, firstTickAtStart = true },
		-- Ray of Frost
		[205021] = { mode = "fixedCount", baseDuration = 4, tickCount = 8 },
    }
end

-- Class sets whose bonuses the addon reacts to; Functions\Item.lua counts the equipped pieces of each.
TRB.Data.itemSetRegistry = TRB.Data.itemSetRegistry or {}
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[arcaneMidnightSeason2SetKey] = {
	headId = 271564,
	shoulderId = 271562,
	chestId = 271567,
	handId = 271565,
	legId = 271563,
}
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[midnightSeason1SetKey] = {
	headId = 250060,
	shoulderId = 250058,
	chestId = 250063,
	handId = 250061,
	legId = 250059,
}

---@type TRB.Classes.AudioCueCounterSource
local arcaneChargeCounter = {
	id = "arcaneCharges",
	label = L["MageAudioCueSourceArcaneCharges"],
	description = L["MageAudioCueSourceArcaneChargesDescription"],
	sliderLabel = L["MageArcaneChargeThresholdSliderTitle"],
	defaultName = L["MageAudioCueArcaneChargeDefaultName"],
	min = 0,
	max = 4,
	step = 1,
	decimals = 0,
	compare = "atLeast",
	requiresCombat = true,
	legacyIds = { "arcaneChargeThreshold1", "arcaneChargeThreshold2" },
	defaultCues = {
		{
			id = "arcaneChargeThreshold1",
			name = L["MageAudioArcaneChargeThreshold1"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 2,
		},
		{
			id = "arcaneChargeThreshold2",
			name = L["MageAudioArcaneChargeThreshold2"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 4,
		},
	},
}

---@type TRB.Classes.AudioCueCounterSource
local icicleCounter = {
	id = "icicles",
	label = L["MageAudioCueSourceIcicles"],
	description = L["MageAudioCueSourceIciclesDescription"],
	sliderLabel = L["MageIciclesThresholdSliderTitle"],
	defaultName = L["MageAudioCueIciclesDefaultName"],
	min = 0,
	max = 5,
	step = 1,
	decimals = 0,
	compare = "atLeast",
	requiresCombat = true,
	legacyIds = { "iciclesThreshold1" },
	defaultCues = {
		{
			id = "iciclesThreshold1",
			name = L["MageAudioIciclesThreshold1"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 3,
		},
	},
}

---The option that also plays a stack's audio cue when the count falls back to it.
---@param tooltip string
---@return TRB.Classes.AudioCueConfigControl[]
local function PlayOnDrop(tooltip)
	return {
		{
			key = "playOnDrop",
			control = "checkbox",
			label = L["AudioCuePlayOnDropCheckbox"],
			tooltip = tooltip,
			default = false,
		},
	}
end

---@type TRB.Classes.AudioCueBuiltIn
local frostfireEmpowermentCue = {
	id = "frostfireEmpowerment",
	label = L["MageAudioFrostfireEmpowerment"],
	trigger = L["MageAudioTriggerFrostfireEmpowerment"],
	tooltip = L["MageAudioCheckboxFrostfireEmpowermentTooltip"],
}

-- Flash Freeze, Everlasting Frost, Crystalline Refraction, and two pieces of the Season 1 set grant charges of their own.
local fingersOfFrostGate = { "fingersOfFrost", "flashFreeze", "everlastingFrost", "crystallineRefraction", { setBonus = midnightSeason1SetKey, pieces = 2 } }

---@type TRB.Templates.SpecIndicator
local frostfireEmpowermentIndicator = {
	key = "frostfireEmpowerment",
	buff = "frostfireEmpowerment",
	color = "FF33FF99",
	targets = { manaBar = { border = true } },
	label = L["MageIndicatorFrostfireEmpowerment"],
	tooltip = L["MageIndicatorFrostfireEmpowermentTooltip"],
	colorLabel = L["MageIndicatorFrostfireEmpowermentColor"],
}

TRB.Templates.Classes:DefineClass("mage", {
	arcane = {
		archetype = "mana",
		spells = FillArcaneSpells,
		icons = { "arcaneSurge", "arcaneSalvo", "clearcasting", "prismaticBolt", "overpoweredMissiles" },
		buffs = { "arcaneSurge", "clearcasting", "overpoweredMissiles", "prismaticBolt" },
		barTextValues = ArcaneBarTextValues,
		indicators = {
			{
				key = "arcaneSurgeEnd",
				buff = "arcaneSurge",
				color = "FFFF0000",
				targets = { manaBar = { bar = true } },
				label = L["MageArcaneIndicatorArcaneSurgeEnd"],
				tooltip = L["MageArcaneIndicatorArcaneSurgeEndTooltip"],
				colorLabel = L["MageArcaneIndicatorArcaneSurgeEndColor"],
				endOf = {
					key = "arcaneSurge",
					sectionHeader = L["MageArcaneHeaderEndOfArcaneSurgeConfiguration"],
					gcdRadioLabel = L["MageArcaneCheckboxArcaneSurgeGcds"],
					gcdSliderLabel = L["MageArcaneArcaneSurgeGcds"],
					timeRadioLabel = L["MageArcaneCheckboxArcaneSurgeTime"],
					timeSliderLabel = L["MageArcaneArcaneSurgeTime"],
				},
			},
			{
				key = "arcaneSurge",
				buff = "arcaneSurge",
				color = "FF9B4DFF",
				targets = { manaBar = { bar = true } },
				label = L["MageArcaneIndicatorArcaneSurge"],
				tooltip = L["MageArcaneIndicatorArcaneSurgeTooltip"],
				colorLabel = L["MageArcaneIndicatorArcaneSurgeColor"],
			},
			{
				key = "overpoweredMissiles",
				buff = "overpoweredMissiles",
				color = "FF87CEFA",
				targets = { manaBar = { border = true } },
				label = L["MageArcaneIndicatorOverpoweredMissiles"],
				tooltip = L["MageArcaneIndicatorOverpoweredMissilesTooltip"],
				colorLabel = L["MageArcaneIndicatorOverpoweredMissilesColor"],
			},
			{
				key = "prismaticBolt",
				buff = "prismaticBolt",
				gate = { "prismaticBolt", "prismaticBolt2", "prismaticBolt3" },
				color = "FFFF7AE6",
				targets = { manaBar = { border = true } },
				label = L["MageArcaneIndicatorPrismaticBolt"],
				tooltip = L["MageArcaneIndicatorPrismaticBoltTooltip"],
				colorLabel = L["MageArcaneIndicatorPrismaticBoltColor"],
			},
			{
				key = "clearcasting3",
				buff = "clearcasting",
				stacks = 3,
				gate = "improvedClearcasting",
				color = "FF5A1F8C",
				targets = { manaBar = { border = true } },
				label = L["MageArcaneIndicatorClearcasting3"],
				tooltip = L["MageArcaneIndicatorClearcasting3Tooltip"],
				colorLabel = L["MageArcaneIndicatorClearcasting3Color"],
			},
			{
				key = "clearcasting2",
				buff = "clearcasting",
				stacks = 2,
				gate = "improvedClearcasting",
				color = "FF9A5CE6",
				targets = { manaBar = { border = true } },
				label = L["MageArcaneIndicatorClearcasting2"],
				tooltip = L["MageArcaneIndicatorClearcasting2Tooltip"],
				colorLabel = L["MageArcaneIndicatorClearcasting2Color"],
			},
			{
				key = "clearcasting",
				buff = "clearcasting",
				stacks = 1,
				gate = true,
				color = "FFCFA8FF",
				targets = { manaBar = { border = true } },
				label = L["MageArcaneIndicatorClearcasting"],
				tooltip = L["MageArcaneIndicatorClearcastingTooltip"],
				colorLabel = L["MageArcaneIndicatorClearcastingColor"],
			},
		},
		tickProfiles = ArcaneTickProfiles,
		tickModifiers = ArcaneTickModifiers,
		secondary = {
			resourceType = "ArcaneCharges",
			name = L["ResourceArcaneCharges"],
			colorTarget = "arcaneChargesBar",
			colorLabels = {
				header = L["MageArcaneChargesColorsHeader"],
				sameColor = L["MageArcaneChargesCheckboxUseHighestForAll"],
				sameColorTooltip = L["MageArcaneChargesCheckboxUseHighestForAllTooltip"],
				border = L["MageColorPickerArcaneChargesBorderHeader"],
				background = L["MageArcaneChargesColorPickerBackground"],
			},
			borderColor = "FF00AAFF",
			colors = {
				{ key = "base", color = "FF1A1AFA" },
				{ key = "penultimate", label = L["MageArcaneChargesColorPickerPenultimate"] },
				{ key = "final", label = L["MageArcaneChargesColorPickerFinal"] },
			},
			nodeLabels = { L["ArcaneCharge1"], L["ArcaneCharge2"], L["ArcaneCharge3"], L["ArcaneCharge4"] },
			maxNodes = 4,
			powerType = Enum.PowerType.ArcaneCharges,
			variable = "arcaneCharges",
			aliases = { "comboPoints" },
			labels = { value = L["MageArcaneBarTextVariable_arcaneCharges"], max = L["MageArcaneBarTextVariable_arcaneChargesMax"] },
			audioCueSource = arcaneChargeCounter,
		},
		bars = {
			{
				key = "arcaneSalvo",
				frameName = "TwintopResourceBarFrame_ArcaneSalvo",
				maxNodes = 1,
				-- 12.2 refuses a bar Arcane Salvo's secret cast count.
				unavailable = TRB.Classes.BarNode.refusesCastCounts,
				resourceType = "ArcaneSalvo",
				colorTarget = "arcaneSalvo",
				smooth = true,
				anchors = { { label = L["ArcaneSalvoBar"], frame = "ArcaneSalvoBar" } },
			},
		},
		audioCues = {
			builtIns = {
				{
					id = "clearcasting",
					label = L["MageArcaneAudioClearcasting"],
					trigger = L["MageArcaneAudioTriggerClearcasting"],
					tooltip = L["MageArcaneAudioCheckboxClearcastingTooltip"],
					config = PlayOnDrop(L["MageArcaneAudioCheckboxClearcastingPlayOnDropTooltip"]),
				},
				{
					id = "clearcasting2",
					label = L["MageArcaneAudioClearcasting2"],
					trigger = L["MageArcaneAudioTriggerClearcasting2"],
					tooltip = L["MageArcaneAudioCheckboxClearcasting2Tooltip"],
					config = PlayOnDrop(L["MageArcaneAudioCheckboxClearcasting2PlayOnDropTooltip"]),
				},
				{
					id = "clearcasting3",
					label = L["MageArcaneAudioClearcasting3"],
					trigger = L["MageArcaneAudioTriggerClearcasting3"],
					tooltip = L["MageArcaneAudioCheckboxClearcasting3Tooltip"],
				},
				{
					id = "prismaticBolt",
					label = L["MageArcaneAudioPrismaticBolt"],
					trigger = L["MageArcaneAudioTriggerPrismaticBolt"],
					tooltip = L["MageArcaneAudioCheckboxPrismaticBoltTooltip"],
				},
				{
					id = "overpoweredMissiles",
					label = L["MageArcaneAudioOverpoweredMissiles"],
					trigger = L["MageArcaneAudioTriggerOverpoweredMissiles"],
					tooltip = L["MageArcaneAudioCheckboxOverpoweredMissilesTooltip"],
				},
			},
		},
	},
	fire = {
		archetype = "mana",
		spells = FillFireSpells,
		icons = { "combustion", "heatingUp", "hotStreak", "frostfireEmpowerment" },
		buffs = { "combustion", "fireBlast", "frostfireEmpowerment", "heatingUp", "hotStreak" },
		barTextValues = FireBarTextValues,
		indicators = {
			{
				key = "combustionEnd",
				buff = "combustion",
				color = "FFFF0000",
				targets = { manaBar = { bar = true } },
				label = L["MageFireIndicatorCombustionEnd"],
				tooltip = L["MageFireIndicatorCombustionEndTooltip"],
				colorLabel = L["MageFireIndicatorCombustionEndColor"],
				endOf = {
					key = "combustion",
					sectionHeader = L["MageFireHeaderEndOfCombustionConfiguration"],
					gcdRadioLabel = L["MageFireCheckboxCombustionGcds"],
					gcdSliderLabel = L["MageFireCombustionGcds"],
					timeRadioLabel = L["MageFireCheckboxCombustionTime"],
					timeSliderLabel = L["MageFireCombustionTime"],
				},
			},
			{
				key = "hotStreak",
				buff = "hotStreak",
				gate = true,
				color = "FFFF4500",
				targets = { manaBar = { border = true } },
				label = L["MageFireIndicatorHotStreak"],
				tooltip = L["MageFireIndicatorHotStreakTooltip"],
				colorLabel = L["MageFireIndicatorHotStreakColor"],
			},
			frostfireEmpowermentIndicator,
			{
				key = "heatingUp",
				buff = "heatingUp",
				gate = true,
				color = "FFFFA500",
				targets = { manaBar = { border = true } },
				label = L["MageFireIndicatorHeatingUp"],
				tooltip = L["MageFireIndicatorHeatingUpTooltip"],
				colorLabel = L["MageFireIndicatorHeatingUpColor"],
			},
			{
				key = "combustion",
				buff = "combustion",
				color = "FFFF7F00",
				targets = { manaBar = { bar = true } },
				label = L["MageFireIndicatorCombustion"],
				tooltip = L["MageFireIndicatorCombustionTooltip"],
				colorLabel = L["MageFireIndicatorCombustionColor"],
			},
		},
		secondary = {
			resourceType = "FireBlastCharges",
			colorTarget = "fireBlastChargesBar",
			name = L["MageFireBlastCharges"],
			tabLabel = L["TabFireBlastCharges"],
			maxNodes = 3,
			anchors = {
				{ label = L["MageFireBlastCharges"], frame = "FireBlastChargesBar" },
				{ label = L["MageFireFireBlastCharge1"], frame = "FireBlastCharge_1" },
				{ label = L["MageFireFireBlastCharge2"], frame = "FireBlastCharge_2" },
				{ label = L["MageFireFireBlastCharge3"], frame = "FireBlastCharge_3" },
				{ label = L["MageFireFireBlastChargeRecharging"], frame = "FireBlastCharge_Recharging" },
			},
			-- The count is secret, so every node gets it and shows its own step of the range.
			descriptor = { minMaxMode = "stepped", colorsBarKey = "fireBlastCharges" },
			configuration = { usesSecretValue = true },
		},
		audioCues = {
			builtIns = {
				{
					id = "hotStreak",
					label = L["MageFireAudioHotStreak"],
					trigger = L["MageFireAudioTriggerHotStreak"],
					tooltip = L["MageFireAudioCheckboxHotStreakTooltip"],
				},
				{
					id = "heatingUp",
					label = L["MageFireAudioHeatingUp"],
					trigger = L["MageFireAudioTriggerHeatingUp"],
					tooltip = L["MageFireAudioCheckboxHeatingUpTooltip"],
				},
				frostfireEmpowermentCue,
			},
		},
	},
	frost = {
		archetype = "mana",
		spells = FillFrostSpells,
		icons = { "shatter", "fingersOfFrost", "brainFreeze", "frostfireEmpowerment" },
		buffs = { "icicles", "fingersOfFrost", "brainFreeze", "frostfireEmpowerment" },
		barTextValues = FrostBarTextValues,
		indicators = {
			{
				key = "brainFreeze",
				buff = "brainFreeze",
				gate = { "brainFreeze", "wintertide" },
				color = "FFBFA0FF",
				targets = { manaBar = { border = true } },
				label = L["MageFrostIndicatorBrainFreeze"],
				tooltip = L["MageFrostIndicatorBrainFreezeTooltip"],
				colorLabel = L["MageFrostIndicatorBrainFreezeColor"],
			},
			{
				key = "fingersOfFrost2",
				buff = "fingersOfFrost",
				stacks = 2,
				gate = fingersOfFrostGate,
				color = "FF296373",
				targets = { manaBar = { border = true } },
				label = L["MageFrostIndicatorFingersOfFrost2"],
				tooltip = L["MageFrostIndicatorFingersOfFrost2Tooltip"],
				colorLabel = L["MageFrostIndicatorFingersOfFrost2Color"],
			},
			{
				key = "fingersOfFrost",
				buff = "fingersOfFrost",
				stacks = 1,
				gate = fingersOfFrostGate,
				color = "FF00C8FF",
				targets = { manaBar = { border = true } },
				label = L["MageFrostIndicatorFingersOfFrost"],
				tooltip = L["MageFrostIndicatorFingersOfFrostTooltip"],
				colorLabel = L["MageFrostIndicatorFingersOfFrostColor"],
			},
			frostfireEmpowermentIndicator,
		},
		tickProfiles = FrostTickProfiles,
		secondary = {
			resourceType = "Icicles",
			name = L["ResourceIcicles"],
			colorTarget = "iciclesBar",
			sameColorInColors = true,
			colorLabels = {
				header = L["MageFrostIciclesColorsHeader"],
				sameColor = L["MageFrostCheckboxSameColorIcicles"],
				sameColorTooltip = L["MageFrostCheckboxSameColorIciclesTooltip"],
				border = L["MageFrostColorPickerIciclesBorder"],
				background = L["MageFrostColorPickerIciclesBackground"],
			},
			borderColor = "FF0071DF",
			colors = {
				{ key = "base", color = "FF55E2FF", label = L["MageFrostColorPickerIciclesBase"] },
				{ key = "penultimate", label = L["MageFrostColorPickerIciclesPenultimate"] },
				{ key = "final", label = L["MageFrostColorPickerIciclesFinal"] },
			},
			buff = "icicles",
			nodeLabels = { L["Icicle1"], L["Icicle2"], L["Icicle3"], L["Icicle4"], L["Icicle5"] },
			maxNodes = 5,
			variable = "icicles",
			aliases = { "comboPoints" },
			labels = { value = L["MageFrostBarTextVariable_icicles"], max = L["MageFrostBarTextVariable_iciclesMax"] },
			audioCueSource = icicleCounter,
		},
		bars = {
			{
				key = "shatter",
				frameName = "TwintopResourceBarFrame_Shatter",
				maxNodes = 20,
				resourceType = "Shatter",
				colorTarget = "shatterBar",
				colors = {
					{
						key = "threshold",
						label = L["MageFrostColorPickerShatterThreshold"],
						checkbox = {
							key = "enabled",
							inColor = true,
							label = L["MageFrostCheckboxShatterThresholdMultiples"],
							tooltip = L["MageFrostCheckboxShatterThresholdMultiplesTooltip"],
						},
					},
				},
				nodeLabels = {
					L["Shatter1"], L["Shatter2"], L["Shatter3"], L["Shatter4"], L["Shatter5"], L["Shatter6"], L["Shatter7"], L["Shatter8"], L["Shatter9"], L["Shatter10"],
					L["Shatter11"], L["Shatter12"], L["Shatter13"], L["Shatter14"], L["Shatter15"], L["Shatter16"], L["Shatter17"], L["Shatter18"], L["Shatter19"], L["Shatter20"],
				},
				nodeFrame = "Shatter",
			},
		},
		audioCues = {
			builtIns = {
				{
					id = "fingersOfFrostCharge1",
					label = L["MageFrostAudioFingersOfFrostCharge1"],
					trigger = L["MageFrostAudioTriggerFingersOfFrostCharge1"],
					tooltip = L["MageFrostAudioCheckboxFingersOfFrostCharge1Tooltip"],
					config = PlayOnDrop(L["MageFrostAudioCheckboxFingersOfFrostPlayOnDropTooltip"]),
				},
				{
					id = "fingersOfFrostCharge2",
					label = L["MageFrostAudioFingersOfFrostCharge2"],
					trigger = L["MageFrostAudioTriggerFingersOfFrostCharge2"],
					tooltip = L["MageFrostAudioCheckboxFingersOfFrostCharge2Tooltip"],
				},
				{
					id = "brainFreeze",
					label = L["MageFrostAudioBrainFreeze"],
					trigger = L["MageFrostAudioTriggerBrainFreeze"],
					tooltip = L["MageFrostAudioCheckboxBrainFreezeTooltip"],
				},
				frostfireEmpowermentCue,
			},
		},
		descriptor = {
			pet = { power = "MANA" },
			talentGatedBars = { petPower = "summonWaterElemental", petHealth = "summonWaterElemental", petCastbar = "summonWaterElemental" },
		},
	},
})

-- Midnight Season 3 (12.2), Fury of the Flights: the Arcane two-piece raises the Arcane Salvo maximum.
TRB.Classes.Mainline.Mage.ArcaneSpells.midnightSeason3SetKey = "mage_arcane_midnightSeason3"
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[TRB.Classes.Mainline.Mage.ArcaneSpells.midnightSeason3SetKey] = {
	headId = 281865,
	shoulderId = 281863,
	chestId = 281868,
	handId = 281866,
	legId = 281864,
}
