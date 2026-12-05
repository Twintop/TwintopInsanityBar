local _, TRB = ...

TRB.Classes = TRB.Classes or {}
TRB.Classes.Mainline.Mage = TRB.Classes.Mainline.Mage or {}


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
TRB.Classes.Mainline.Mage.ArcaneSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Mage.ArcaneSpells.__index = TRB.Classes.Mainline.Mage.ArcaneSpells

function TRB.Classes.Mainline.Mage.ArcaneSpells:New()
    ---@type TRB.Classes.SpecializationSpellsBase
    local base = TRB.Classes.SpecializationSpellsBase
    self = setmetatable(base:New(), TRB.Classes.Mainline.Mage.ArcaneSpells) --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]
    -- Mage Class Baseline Abilities

    -- Arcane Baseline Abilities
    self.arcaneSurge = TRB.Classes.SpellBase:New({
        id = 365350,
        duration = 15
    })
    -- Arcane Missiles' button glows while any Clearcasting is up, and each of these three casts spends one.
    self.arcaneMissiles = TRB.Classes.SpellBase:New({
        id = 5143
    })
    self.arcaneExplosion = TRB.Classes.SpellBase:New({
        id = 1449
    })
    self.arcanePulse = TRB.Classes.SpellBase:New({
        id = 1243460
    })

    -- Mage Class Talents

    -- Arcane Spec Talents

    -- Stacks are read off Arcane Barrage's cast count, so the bar tracks that spell, not the talent.
    self.arcaneSalvo = TRB.Classes.SpellBase:New({
        id = 44425,
        talentId = 384452,
        isTalent = true,
        maxStacks = 20,
        -- What the Midnight Season 3 two-piece adds to the maximum.
        midnightSeason3MaxStacksMod = 5
    })
    self.spellfireSalvo = TRB.Classes.SpellBase:New({
        id = 1260616,
        isTalent = true,
        maxStacksMod = 5
    })
    -- The stack count is a secret in combat, so it is counted in Lua: each gain names the buff on
    -- SPELL_UPDATE_COOLDOWN, each spending cast takes one, and Arcane Missiles' glow says whether any is up.
    self.clearcasting = TRB.Classes.SpellBase:New({
        id = 1277420,
        gainEventId = 263725,
        maxStacks = 1,
        -- The Cooldown Manager tracks the buff under its own id, not the overlay's.
        cdmSpellId = 79684
    })
    self.improvedClearcasting = TRB.Classes.SpellBase:New({
        id = 321420,
        isTalent = true,
        maxStacksMod = 2
    })
    -- Glows on the Arcane Blast button it replaces.
    -- One talent node with three entries; any of them grants the proc.
    self.prismaticBolt = TRB.Classes.SpellBase:New({
        id = 1295924,
        talentId = 1295923,
        duration = 60
    })
    self.prismaticBolt2 = TRB.Classes.SpellBase:New({
        id = 1295924,
        talentId = 1295944,
        duration = 60
    })
    self.prismaticBolt3 = TRB.Classes.SpellBase:New({
        id = 1295924,
        talentId = 1295946,
        duration = 60
    })
    -- Lights no button: its gain names the buff on SPELL_UPDATE_COOLDOWN, and the next Arcane Missiles spends it.
    self.overpoweredMissiles = TRB.Classes.SpellBase:New({
        id = 1277009,
        talentId = 1244329,
        duration = 30
    })

    return self
end

---Fills barTextVariables for Arcane Mage options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Mage.ArcaneSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Mage.ArcaneSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.ArcaneSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#arcaneSurge", icon = spells.arcaneSurge.icon, description = spells.arcaneSurge.name, printInSettings = true },
		{ variable = "#arcaneSalvo", icon = spells.arcaneSalvo.icon, description = spells.arcaneSalvo.name, printInSettings = true },
		{ variable = "#clearcasting", icon = spells.clearcasting.icon, description = spells.clearcasting.name, printInSettings = true },
		{ variable = "#prismaticBolt", icon = spells.prismaticBolt.icon, description = spells.prismaticBolt.name, printInSettings = true },
		{ variable = "#overpoweredMissiles", icon = spells.overpoweredMissiles.icon, description = spells.overpoweredMissiles.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["MageBarTextVariable_mana"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["MageBarTextVariable_manaPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resourcePercent", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["MageBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["MageBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },
					
		{ variable = "$arcaneCharges", description = L["MageArcaneBarTextVariable_arcaneCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$arcaneChargesMax", description = L["MageArcaneBarTextVariable_arcaneChargesMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },

		-- Duration is read from the spell description at cast time, so this stays a plain number.
		{ variable = "$arcaneSurgeTime", description = L["MageArcaneBarTextVariable_arcaneSurgeTime"], printInSettings = true, color = false },

		-- Stack count comes from Arcane Barrage's cast count, which is secret in combat.
		{ variable = "$arcaneSalvoStacks", description = L["MageArcaneBarTextVariable_arcaneSalvoStacks"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$arcaneSalvoStacksMax", description = L["MageArcaneBarTextVariable_arcaneSalvoStacksMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		-- Stacks come from the activation overlays, so they stay plain numbers; the time only exists in the Cooldown Manager.
		{ variable = "$clearcastingStacks", description = L["MageArcaneBarTextVariable_clearcastingStacks"], printInSettings = true, color = false },
		{ variable = "$clearcastingStacksMax", description = L["MageArcaneBarTextVariable_clearcastingStacksMax"], printInSettings = true, color = false },
		{ variable = "$clearcastingTime", description = L["MageArcaneBarTextVariable_clearcastingTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },

		{ variable = "$prismaticBoltTime", description = L["MageArcaneBarTextVariable_prismaticBoltTime"], printInSettings = true, color = false },

		{ variable = "$overpoweredMissilesTime", description = L["MageArcaneBarTextVariable_overpoweredMissilesTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	})
end

---Gets built-in castbar channel tick profiles for Arcane, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Mage.ArcaneSpells.GetCastbarTickProfiles()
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

-- Key the Midnight Season 2 Arcane set is registered under at the bottom of this file.
local arcaneMidnightSeason2SetKey = "mage_arcane_midnightSeason2"

---Gets built-in castbar tick modifiers for Arcane (talent/set/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
function TRB.Classes.Mainline.Mage.ArcaneSpells.GetCastbarTickModifiers()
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
---@field pyroblast TRB.Classes.SpellBase
---@field flamestrike TRB.Classes.SpellBase
---@field frostfireBolt TRB.Classes.SpellBase
---@field frostfireEmpowerment TRB.Classes.SpellBase
TRB.Classes.Mainline.Mage.FireSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Mage.FireSpells.__index = TRB.Classes.Mainline.Mage.FireSpells

function TRB.Classes.Mainline.Mage.FireSpells:New()
    ---@type TRB.Classes.SpecializationSpellsBase
    local base = TRB.Classes.SpecializationSpellsBase
    self = setmetatable(base:New(), TRB.Classes.Mainline.Mage.FireSpells) --[[@as TRB.Classes.Mainline.Mage.FireSpells]]
    
    self.fireBlast = TRB.Classes.SpellBase:New({
        id = 108853,
        talentId = 1246833,
        isTalent = true,
        hasCharges = true
    })

    -- Flame On: grants +1 Fire Blast charge
    self.flameOn = TRB.Classes.SpellBase:New({
        id = 205029,
        talentId = 205029,
        isTalent = true,
    })

    -- Fervent Flickering: grants +1 Fire Blast charge
    self.ferventFlickering = TRB.Classes.SpellBase:New({
        id = 387044,
        talentId = 387044,
        isTalent = true,
    })

    -- Savor the Moment's per-sphere extension is read off the spell description at cast.
    self.combustion = TRB.Classes.SpellBase:New({
        id = 190319,
        isTalent = true,
        duration = 10
    })
    -- The last rank of the Fired Up node: every Fired Up during Combustion extends it. Each gain fires
    -- SPELL_UPDATE_COOLDOWN on the buff's id.
    self.firedUp = TRB.Classes.SpellBase:New({
        id = 1257348,
        buffId = 1257350,
        isTalent = true,
        combustionExtension = 1
    })
    -- Haste is secret, so the GCD's share of its unhasted base stands in for it.
    self.heatingUp = TRB.Classes.SpellBase:New({
        id = 48107,
        duration = 10,
        isHasted = true,
        baseGcd = 1.5
    })
    self.hotStreak = TRB.Classes.SpellBase:New({
        id = 48108,
        duration = 15
    })
    -- Hot Streak glows on both buttons, each named by its base spell or by what replaced it.
    self.pyroblast = TRB.Classes.SpellBase:New({
        id = 11366,
        glowIds = { 11366, 460475, 1262863 }
    })
    self.flamestrike = TRB.Classes.SpellBase:New({
        id = 2120,
        glowIds = { 2120, 460476, 1254851 }
    })
    -- Frostfire Empowerment glows on the Frostfire Bolt button.
    self.frostfireBolt = TRB.Classes.SpellBase:New({
        id = 431044,
        isTalent = true
    })
    self.frostfireEmpowerment = TRB.Classes.SpellBase:New({
        id = 431177,
        talentId = 431176,
        duration = 20
    })

    return self
end

---Fills barTextVariables for Fire Mage options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Mage.FireSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Mage.FireSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FireSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#combustion", icon = spells.combustion.icon, description = spells.combustion.name, printInSettings = true },
		{ variable = "#heatingUp", icon = spells.heatingUp.icon, description = spells.heatingUp.name, printInSettings = true },
		{ variable = "#hotStreak", icon = spells.hotStreak.icon, description = spells.hotStreak.name, printInSettings = true },
		{ variable = "#frostfireEmpowerment", icon = spells.frostfireEmpowerment.icon, description = spells.frostfireEmpowerment.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["MageBarTextVariable_mana"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["MageBarTextVariable_manaPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resourcePercent", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["MageBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["MageBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$fireBlastCharges", description = L["MageFireBarTextVariable_fireBlastCharges"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCE },
        { variable = "$fbCharges", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCE },
        { variable = "$fireBlastChargesMax", description = L["MageFireBarTextVariable_fireBlastChargesMax"], printInSettings = true, color = false, category = varCategory.RESOURCE },
        { variable = "$fbChargesMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCE },
		{ variable = "$fireBlastTime", description = L["MageFireBarTextVariable_fireBlastTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$fbTime", description = "", printInSettings = false, color = false, secret = true },

		-- Timed in Lua from the cast and the activation overlays, so these stay plain numbers.
		{ variable = "$combustionTime", description = L["MageFireBarTextVariable_combustionTime"], printInSettings = true, color = false },
		{ variable = "$heatingUpTime", description = L["MageFireBarTextVariable_heatingUpTime"], printInSettings = true, color = false },
		{ variable = "$hotStreakTime", description = L["MageFireBarTextVariable_hotStreakTime"], printInSettings = true, color = false },
		{ variable = "$frostfireEmpowermentTime", description = L["MageBarTextVariable_frostfireEmpowermentTime"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Fire, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Mage.FireSpells.GetCastbarTickProfiles()
	return {}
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
TRB.Classes.Mainline.Mage.FrostSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Mage.FrostSpells.__index = TRB.Classes.Mainline.Mage.FrostSpells

function TRB.Classes.Mainline.Mage.FrostSpells:New()
    ---@type TRB.Classes.SpecializationSpellsBase
    local base = TRB.Classes.SpecializationSpellsBase
    self = setmetatable(base:New(), TRB.Classes.Mainline.Mage.FrostSpells) --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]

    self.icicles = TRB.Classes.SpellBase:New({
        id = 205473,
        talentId = 1246832,
        isTalent = true,
        maxStacks = 5
    })
    self.shatter = TRB.Classes.SpellBase:New({
        id = 1246769,
        maxStacks = 20,
        stackThreshold = 5
    })
    self.iceLance = TRB.Classes.SpellBase:New({
        id = 30455
    })
    self.glacialSpike = TRB.Classes.SpellBase:New({
        id = 199786
    })
    -- Flash Freeze: every Glacial Spike grants a Fingers of Frost charge
    self.flashFreeze = TRB.Classes.SpellBase:New({
        id = 379993,
        isTalent = true
    })
    -- Frozen Orb grants Fingers of Frost.
    self.everlastingFrost = TRB.Classes.SpellBase:New({
        id = 385167,
        isTalent = true
    })
    -- Ray of Frost generates Fingers of Frost.
    self.crystallineRefraction = TRB.Classes.SpellBase:New({
        id = 1247544,
        isTalent = true
    })
    -- Frozen Orb can grant Brain Freeze.
    self.wintertide = TRB.Classes.SpellBase:New({
        id = 378406,
        isTalent = true
    })
    self.fingersOfFrost = TRB.Classes.SpellBase:New({
        id = 44544,
        talentId = 112965,
        duration = 15,
        maxStacks = 2
    })
    self.brainFreeze = TRB.Classes.SpellBase:New({
        id = 190446,
        talentId = 190447
    })
    -- Brain Freeze glows on the Flurry button.
    self.flurry = TRB.Classes.SpellBase:New({
        id = 44614
    })
    -- Lights Ice Lance like Fingers of Frost does, until the next Ice Lance. Its gain names the buff on
    -- SPELL_UPDATE_COOLDOWN.
    self.thermalVoid = TRB.Classes.SpellBase:New({
        id = 1247730,
        talentId = 1247729,
        duration = 8
    })
    self.polishedFocus = TRB.Classes.SpellBase:New({
        id = 1261082,
        isTalent = true,
        stackThresholdMod = 1
    })
    -- Summon Water Elemental: grants Frost's pet, which gates the Pet bars
    self.summonWaterElemental = TRB.Classes.SpellBase:New({
        id = 31687,
        isTalent = true
    })
    -- Hero talent tree markers: a talented entry in each tree stands in for the tree itself.
    self.splinteringSorcery = TRB.Classes.SpellBase:New({
        id = 443739,
        isTalent = true
    })
    self.frostfireBolt = TRB.Classes.SpellBase:New({
        id = 431044,
        isTalent = true
    })
    -- Frostfire Empowerment glows on the Frostfire Bolt button.
    self.frostfireEmpowerment = TRB.Classes.SpellBase:New({
        id = 431177,
        talentId = 431176,
        duration = 20
    })

    return self
end

---Fills barTextVariables for Frost Mage options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Mage.FrostSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Mage.FrostSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Mage.FrostSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#shatter", icon = spells.shatter.icon, description = spells.shatter.name, printInSettings = true },
		{ variable = "#fingersOfFrost", icon = spells.fingersOfFrost.icon, description = spells.fingersOfFrost.name, printInSettings = true },
		{ variable = "#brainFreeze", icon = spells.brainFreeze.icon, description = spells.brainFreeze.name, printInSettings = true },
		{ variable = "#frostfireEmpowerment", icon = spells.frostfireEmpowerment.icon, description = spells.frostfireEmpowerment.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["MageBarTextVariable_mana"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["MageBarTextVariable_manaPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resourcePercent", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["MageBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["MageBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$icicles", description = L["MageFrostBarTextVariable_icicles"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$iciclesMax", description = L["MageFrostBarTextVariable_iciclesMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },

		-- Stack count exists only on the Cooldown Manager's item for Shatter; the max is spell data.
		{ variable = "$shatterStacks", description = L["MageFrostBarTextVariable_shatterStacks"], printInSettings = true, color = false, secret = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$shatterStacksMax", description = L["MageFrostBarTextVariable_shatterStacksMax"], printInSettings = true, color = false },

		-- Tracked in Lua off SPELL_UPDATE_USES, so these stay plain numbers rather than secrets.
		{ variable = "$fingersOfFrostStacks", description = L["MageFrostBarTextVariable_fingersOfFrostStacks"], printInSettings = true, color = false },
		{ variable = "$fingersOfFrostStacksMax", description = L["MageFrostBarTextVariable_fingersOfFrostStacksMax"], printInSettings = true, color = false },
		{ variable = "$fingersOfFrostTime", description = L["MageFrostBarTextVariable_fingersOfFrostTime"], printInSettings = true, color = false },

		{ variable = "$brainFreezeTime", description = L["MageFrostBarTextVariable_brainFreezeTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },

		-- Timed in Lua from the glow, so it stays a plain number.
		{ variable = "$frostfireEmpowermentTime", description = L["MageBarTextVariable_frostfireEmpowermentTime"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Frost, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Mage.FrostSpells.GetCastbarTickProfiles()
	return {
		-- Water Jet, the Water Elemental's channel on the Pet Cast Bar
		[135029] = { mode = "fixedCount", baseDuration = 4, tickCount = 5, firstTickAtStart = true },
		-- Ray of Frost
		[205021] = { mode = "fixedCount", baseDuration = 4, tickCount = 8 },
    }
end


--[[
    BarGroups Factory for Mage
    Creates the appropriate BarGroup instances for each Mage specialization.
    
    Arcane: Primary bar (N=1) + Arcane Charges (N=4) + Arcane Salvo (N=1, 0-25 via GetSpellCastCount)
    Fire: Primary bar (N=1) + Fire Blast Charges (N=3)
    Frost: Primary bar (N=1) + Icicles (N=5)
]]

---@class TRB.Classes.Mainline.Mage.BarGroupsFactory
TRB.Classes.Mainline.Mage.BarGroupsFactory = {}
TRB.Classes.Mainline.Mage.BarGroupsFactory.__index = TRB.Classes.Mainline.Mage.BarGroupsFactory

---Creates BarGroup instances for the specified Mage specialization
---@param specId integer # 1=Arcane, 2=Fire, 3=Frost
---@param parentFrame Frame # The parent frame to attach bar groups to
---@return table<string, TRB.Classes.BarGroup> # Table of bar groups keyed by name
function TRB.Classes.Mainline.Mage.BarGroupsFactory:CreateForSpec(specId, parentFrame)
    local barGroups = {}

    if specId == 1 then -- Arcane
        -- Primary mana bar (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Arcane Charges (4 nodes)
        -- Secondary bars are parented to UIParent for independent visibility
        barGroups.secondary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_ComboPoint",
            4,
            false -- not primary
        )

        -- Arcane Salvo stacks (single node filled by the secret cast count)
        barGroups.arcaneSalvo = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_ArcaneSalvo",
            1,
            false -- not primary
        )

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )

    elseif specId == 2 then -- Fire
        -- Primary mana bar (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Fire Blast Charges (up to 3 nodes: 1 base + 2 from talents)
        barGroups.secondary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_ComboPoint",
            3,
            false -- not primary
        )

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )

    elseif specId == 3 then -- Frost
        -- Primary mana bar (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Icicles (5 nodes)
        barGroups.secondary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_ComboPoint",
            5,
            false -- not primary
        )

        -- Shatter stacks on the current target
        barGroups.shatter = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Shatter",
            20,
            false -- not primary
        )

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
function TRB.Classes.Mainline.Mage.BarGroupsFactory:GetSpecConfiguration(specId)
    if specId == 1 then -- Arcane
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Mana"
            },
            secondary = {
                maxNodes = 4,
                isPrimary = false,
                resourceType = "ArcaneCharges"
            },
            arcaneSalvo = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "ArcaneSalvo",
                usesSecretValue = true
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            }
        }
    elseif specId == 2 then -- Fire
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Mana"
            },
            secondary = {
                maxNodes = 3,
                isPrimary = false,
                resourceType = "FireBlastCharges",
                -- Fire Blast charges come from the spell's cooldown charge count (secret in combat),
                -- so the count cannot be compared or curve-evaluated in Lua. Custom thresholds on
                -- this bar are restricted to the static color mode (and the icon stays full color).
                usesSecretValue = true
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            }
        }
    elseif specId == 3 then -- Frost
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Mana"
            },
            secondary = {
                maxNodes = 5,
                isPrimary = false,
                resourceType = "Icicles"
            },
            shatter = {
                maxNodes = 20,
                isPrimary = false,
                resourceType = "Shatter",
                usesSecretValue = true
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
TRB.Data.barTextVariablesRegistry["mage_arcane"] = TRB.Classes.Mainline.Mage.ArcaneSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["mage_fire"] = TRB.Classes.Mainline.Mage.FireSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["mage_frost"] = TRB.Classes.Mainline.Mage.FrostSpells.FillBarTextVariables

-- Register built-in castbar channel tick profiles for spec default settings
TRB.Data.castbarTickProfilesRegistry = TRB.Data.castbarTickProfilesRegistry or {}
TRB.Data.castbarTickProfilesRegistry["mage_arcane"] = TRB.Classes.Mainline.Mage.ArcaneSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["mage_fire"] = TRB.Classes.Mainline.Mage.FireSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["mage_frost"] = TRB.Classes.Mainline.Mage.FrostSpells.GetCastbarTickProfiles

-- Register built-in castbar tick modifiers (talent/set/buff-conditional bonus ticks)
TRB.Data.castbarTickModifiersRegistry = TRB.Data.castbarTickModifiersRegistry or {}
TRB.Data.castbarTickModifiersRegistry["mage_arcane"] = TRB.Classes.Mainline.Mage.ArcaneSpells.GetCastbarTickModifiers

-- Register class sets whose bonuses the addon reacts to. Functions\Item.lua counts the equipped pieces of
-- every registered set once per gear change and caches it.
TRB.Data.itemSetRegistry = TRB.Data.itemSetRegistry or {}
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[arcaneMidnightSeason2SetKey] = {
	headId = 271564,
	shoulderId = 271562,
	chestId = 271567,
	handId = 271565,
	legId = 271563,
}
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

-- Register audio cue vocabularies
do
	local L = TRB.Localization

	TRB.Functions.AudioCues:Register("mage_arcane", {
		builtIns = {
			{
				id = "clearcasting",
				label = L["MageArcaneAudioClearcasting"],
				trigger = L["MageArcaneAudioTriggerClearcasting"],
				tooltip = L["MageArcaneAudioCheckboxClearcastingTooltip"],
				config = {
					{
						key = "playOnDrop",
						control = "checkbox",
						label = L["AudioCuePlayOnDropCheckbox"],
						tooltip = L["MageArcaneAudioCheckboxClearcastingPlayOnDropTooltip"],
						default = false,
					},
				},
			},
			{
				id = "clearcasting2",
				label = L["MageArcaneAudioClearcasting2"],
				trigger = L["MageArcaneAudioTriggerClearcasting2"],
				tooltip = L["MageArcaneAudioCheckboxClearcasting2Tooltip"],
				config = {
					{
						key = "playOnDrop",
						control = "checkbox",
						label = L["AudioCuePlayOnDropCheckbox"],
						tooltip = L["MageArcaneAudioCheckboxClearcasting2PlayOnDropTooltip"],
						default = false,
					},
				},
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
		counters = {
			{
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
			},
		},
	})

	TRB.Functions.AudioCues:Register("mage_fire", {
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
			{
				id = "frostfireEmpowerment",
				label = L["MageAudioFrostfireEmpowerment"],
				trigger = L["MageAudioTriggerFrostfireEmpowerment"],
				tooltip = L["MageAudioCheckboxFrostfireEmpowermentTooltip"],
			},
		},
	})

	TRB.Functions.AudioCues:Register("mage_frost", {
		builtIns = {
			{
				id = "fingersOfFrostCharge1",
				label = L["MageFrostAudioFingersOfFrostCharge1"],
				trigger = L["MageFrostAudioTriggerFingersOfFrostCharge1"],
				tooltip = L["MageFrostAudioCheckboxFingersOfFrostCharge1Tooltip"],
				config = {
					{
						key = "playOnDrop",
						control = "checkbox",
						label = L["AudioCuePlayOnDropCheckbox"],
						tooltip = L["MageFrostAudioCheckboxFingersOfFrostPlayOnDropTooltip"],
						default = false,
					},
				},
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
			{
				id = "frostfireEmpowerment",
				label = L["MageAudioFrostfireEmpowerment"],
				trigger = L["MageAudioTriggerFrostfireEmpowerment"],
				tooltip = L["MageAudioCheckboxFrostfireEmpowermentTooltip"],
			},
		},
		counters = {
			{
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
			},
		},
	})
end

-- Spec descriptors: the traits Core needs to know about these specs (see Core\Classes\SpecDescriptor.lua).
-- Everything class-specific that shared code used to hard-code by class/spec id is declared here instead.
do
	local L = TRB.Localization
	local SpecDescriptor = TRB.Classes.SpecDescriptor
	SpecDescriptor:Declare("mage_arcane", {
		manaBar = true,
		secondary = { exportable = true },
		customBars = { "arcaneSalvo" },
		-- 12.2 refuses a bar Arcane Salvo's secret stack count.
		unavailableBars = TRB.Classes.BarNode.refusesSecretCounts and { arcaneSalvo = true } or nil,
		barTextAnchorFrames = {
			secondary = {
				{ label = L["ArcaneCharge1"], frame = "ComboPoint_1" }, { label = L["ArcaneCharge2"], frame = "ComboPoint_2" }, { label = L["ArcaneCharge3"], frame = "ComboPoint_3" }, { label = L["ArcaneCharge4"], frame = "ComboPoint_4" },
			},
			arcaneSalvo = { { label = L["ArcaneSalvoBar"], frame = "ArcaneSalvoBar" } },
		},
	})
	SpecDescriptor:Declare("mage_fire", {
		manaBar = true,
		-- 12.2 refuses a bar Fire Blast's secret charge count.
		unavailableBars = TRB.Classes.BarNode.refusesSecretCounts and { secondary = true } or nil,
		secondary = { minMaxMode = "stepped" },
		barTextAnchorFrames = {
			secondary = {
				{ label = L["MageFireBlastCharges"], frame = "FireBlastChargesBar" }, { label = L["MageFireFireBlastCharge1"], frame = "FireBlastCharge_1" }, { label = L["MageFireFireBlastCharge2"], frame = "FireBlastCharge_2" }, { label = L["MageFireFireBlastCharge3"], frame = "FireBlastCharge_3" },
				{ label = L["MageFireFireBlastChargeRecharging"], frame = "FireBlastCharge_Recharging" },
			},
		},
	})
	SpecDescriptor:Declare("mage_frost", {
		manaBar = true,
		secondary = { exportable = true },
		customBars = { "shatter" },
		-- 12.2 refuses a bar Shatter's secret stack count.
		unavailableBars = TRB.Classes.BarNode.refusesSecretCounts and { shatter = true } or nil,
		pet = { power = "MANA" },
		talentGatedBars = { petPower = "summonWaterElemental", petHealth = "summonWaterElemental", petCastbar = "summonWaterElemental" },
		barTextAnchorFrames = {
			secondary = {
				{ label = L["Icicle1"], frame = "ComboPoint_1" }, { label = L["Icicle2"], frame = "ComboPoint_2" }, { label = L["Icicle3"], frame = "ComboPoint_3" }, { label = L["Icicle4"], frame = "ComboPoint_4" },
				{ label = L["Icicle5"], frame = "ComboPoint_5" },
			},
			shatter = {
				{ label = L["Shatter1"], frame = "Shatter_1" }, { label = L["Shatter2"], frame = "Shatter_2" }, { label = L["Shatter3"], frame = "Shatter_3" }, { label = L["Shatter4"], frame = "Shatter_4" },
				{ label = L["Shatter5"], frame = "Shatter_5" }, { label = L["Shatter6"], frame = "Shatter_6" }, { label = L["Shatter7"], frame = "Shatter_7" }, { label = L["Shatter8"], frame = "Shatter_8" },
				{ label = L["Shatter9"], frame = "Shatter_9" }, { label = L["Shatter10"], frame = "Shatter_10" }, { label = L["Shatter11"], frame = "Shatter_11" }, { label = L["Shatter12"], frame = "Shatter_12" },
				{ label = L["Shatter13"], frame = "Shatter_13" }, { label = L["Shatter14"], frame = "Shatter_14" }, { label = L["Shatter15"], frame = "Shatter_15" }, { label = L["Shatter16"], frame = "Shatter_16" },
				{ label = L["Shatter17"], frame = "Shatter_17" }, { label = L["Shatter18"], frame = "Shatter_18" }, { label = L["Shatter19"], frame = "Shatter_19" }, { label = L["Shatter20"], frame = "Shatter_20" },
			},
		},
	})
end
