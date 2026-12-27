local _, TRB = ...
local L = TRB.Localization

-- Priest (Mainline): Mana with Power Word: Radiance's charges for Discipline and the Holy Words for Holy, and Insanity with a mana bar for Shadow.

TRB.Classes.Mainline.Priest = TRB.Classes.Mainline.Priest or {}

---@class TRB.Classes.Mainline.Priest.HolyWordSpell : TRB.Classes.SpellBase
---@field public holyWordKey string? # Holy Word spell key that has its cooldown reduced on cast.
---@field public holyWordReduction number? # How much the associated Holy Word will have its cooldown reduced.
---@field public holyWordModifier number? # Modification of the reduction when included with related casts.
TRB.Classes.Mainline.Priest.HolyWordSpell = setmetatable({}, {__index = TRB.Classes.SpellBase})
TRB.Classes.Mainline.Priest.HolyWordSpell.__index = TRB.Classes.Mainline.Priest.HolyWordSpell

---Creates a new HolyWordSpell object
---@param spellAttributes { [string]: any } # Attributes associated with the spell
---@return TRB.Classes.Mainline.Priest.HolyWordSpell
function TRB.Classes.Mainline.Priest.HolyWordSpell:New(spellAttributes)
	---@type TRB.Classes.SpellBase
	local spellBase = TRB.Classes.SpellBase
	self = setmetatable(spellBase:New(spellAttributes), {__index = TRB.Classes.Mainline.Priest.HolyWordSpell})

	table.insert(self.classTypes, "TRB.Classes.Mainline.Priest.HolyWordSpell")
	
	self.holyWordModifier = 1
	self.holyWordReduction = 0

	for key, value in pairs(spellAttributes) do
		if  (key == "holyWordReduction" and type(value) == "number") or
			(key == "holyWordModifier"  and type(value) == "number") or
			(key == "holyWordKey") then
			self[key] = value
			self.attributes[key] = nil
		end
	end

	return self
end

---@class TRB.Classes.Mainline.Priest.HealerSpells : TRB.Classes.SpecializationSpellsBase
---@field public flashHeal TRB.Classes.SpellBase
---@field public surgeOfLight TRB.Classes.SpellBase
---@field public angelicFeather TRB.Classes.SpellBase
---@field public powerWordShield TRB.Classes.SpellBase
---@field public voidbinding TRB.Classes.SpellBase
---@field public prayerOfMending TRB.Classes.SpellBase

---Adds the abilities Discipline and Holy share to a new spell set.
---@param spells TRB.Classes.Mainline.Priest.HealerSpells
local function FillHealerSpells(spells)
	-- Priest Class Baseline Abilities
	spells.flashHeal = TRB.Classes.SpellBase:New({
		id = 2061,
		isTalent = false,
		baseline = true,
		primaryResourceType = Enum.PowerType.Mana
	})
	spells.surgeOfLight = TRB.Classes.SpellBase:New({
		id = 114255,
		talentId = 109186,
		isBuff = true,
		duration = 20,
		maxStacks = 2,
		-- One screen overlay per stack; used only to tell a full loss from a spend
		overlayIds = {
			[114255] = true,
			[128654] = true
		}
	})

	-- Priest Class Talent Abilities
	spells.angelicFeather = TRB.Classes.SpellBase:New({
		id = 121536,
		isTalent = true,
		hasCharges = true,
		maxCharges = 3,
		duration = 20
	})

	spells.powerWordShield = TRB.Classes.SpellBase:New({
		id = 17,
		isTalent = false,
		baseline = true
	})

	spells.voidbinding = TRB.Classes.SpellBase:New({
		id = 462661,
		versPercent = 0.2,
		cdrPercent = 0.3,
		duration = 30
	})
	-- Voidbinding is read off its description's healing; Holy replaces this with its Holy Word version.
	spells.prayerOfMending = TRB.Classes.SpellBase:New({
		id = 33076
	})
end

---@class TRB.Classes.Mainline.Priest.DisciplineSpells : TRB.Classes.Mainline.Priest.HealerSpells
---@field public powerWordRadiance TRB.Classes.SpellBase
---@field public lightsPromise TRB.Classes.SpellBase
---@field public brightPupil TRB.Classes.SpellBase
---@field public evangelism TRB.Classes.SpellBase
---@field public harshDiscipline TRB.Classes.SpellBase
---@field public masterTheDarkness TRB.Classes.SpellBase
---@field public masterTheDarkness2 TRB.Classes.SpellBase
---@field public masterTheDarkness3 TRB.Classes.SpellBase

---Adds the Discipline abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Priest.DisciplineSpells
local function FillDisciplineSpells(spells)
	FillHealerSpells(spells)

	-- Priest Class Baseline Abilities
	
	-- Discipline Baseline Abilities

	-- Priest Talent Abilities

	-- Discipline Talent Abilities
	spells.powerWordRadiance = TRB.Classes.SpellBase:New({
		id = 194509,
		isTalent = true,
		hasCharges = true,
		duration = 18
	})
	spells.lightsPromise = TRB.Classes.SpellBase:New({
		id = 322115,
		isTalent = true
	})
	spells.brightPupil = TRB.Classes.SpellBase:New({
		id = 390684,
		isTalent = true,
		durationMod = -3
	})
	spells.evangelism = TRB.Classes.SpellBase:New({
		id = 472433,
		isTalent = true
	})
	spells.harshDiscipline = TRB.Classes.SpellBase:New({
		id = 373183,
		talentId = 373180,
		isTalent = true,
		isBuff = true,
		duration = 30,
		maxStacks = 2
	})

	-- Voidweaver
	
	-- One talent node with three entries; any of them grants Void Shield.
	spells.masterTheDarkness = TRB.Classes.SpellBase:New({
		id = 1253593,
		talentId = 1253590,
		buffId = 1253591,
		isBuff = true,
		duration = 60
	})
	spells.masterTheDarkness2 = TRB.Classes.SpellBase:New({
		id = 1253593,
		talentId = 1253827,
		buffId = 1253591,
		isBuff = true,
		duration = 60
	})
	spells.masterTheDarkness3 = TRB.Classes.SpellBase:New({
		id = 1253593,
		talentId = 1253845,
		buffId = 1253591,
		isBuff = true,
		duration = 60
	})
end

---Adds Angelic Feather's charges and recharge time to a spec's bar text values.
---@param values table[]
---@return table[]
local function AddAngelicFeatherValues(values)
	local varCategory = TRB.Functions.BarText.VariableCategory
	for _, entry in ipairs({
		{ variable = "$afTime", description = L["PriestBarTextVariable_afTime"], printInSettings = true, color = false },
		{ variable = "$afCharges", description = L["PriestBarTextVariable_afCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$afMaxCharges", description = L["PriestBarTextVariable_afMaxCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
	}) do
		values[#values + 1] = entry
	end
	return values
end

---Adds Surge of Light's stacks and time to a spec's bar text values.
---@param values table[]
---@return table[]
local function AddSurgeOfLightValues(values)
	for _, entry in ipairs({
		-- Tracked in Lua off SPELL_UPDATE_USES, so these stay plain numbers rather than secrets.
		{ variable = "$surgeOfLight", description = L["PriestBarTextVariable_surgeOfLight"], printInSettings = false, color = false },
		{ variable = "$surgeOfLightStacks", stacks = "surgeOfLight", description = L["PriestBarTextVariable_surgeOfLightStacks"], printInSettings = true, color = false },
		{ variable = "$surgeOfLightStacksMax", description = L["PriestBarTextVariable_surgeOfLightStacksMax"], printInSettings = true, color = false },
		{ variable = "$surgeOfLightTime", timer = "surgeOfLight", description = L["PriestBarTextVariable_surgeOfLightTime"], printInSettings = true, color = false },
	}) do
		values[#values + 1] = entry
	end
	return values
end

---Discipline's own bar text values.
---@return table[]
local function DisciplineBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return AddSurgeOfLightValues(AddAngelicFeatherValues({
		{ variable = "$pwRadianceTime", description = L["PriestDisciplineBarTextVariable_pwRadianceTime"], printInSettings = true, color = false },
		{ variable = "$radianceTime", description = "", printInSettings = false, color = false },
		{ variable = "$powerWordRadianceTime", description = "", printInSettings = false, color = false },
		{ variable = "$pwRadianceCharges", description = L["PriestDisciplineBarTextVariable_pwRadianceCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$radianceCharges", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$powerWordRadianceCharges", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$voidShieldTime", timer = "masterTheDarkness", description = L["PriestDisciplineBarTextVariable_voidShieldTime"], printInSettings = true, color = false },
		{ variable = "$masterTheDarknessTime", timer = "masterTheDarkness", description = "", printInSettings = false, color = false },
		{ variable = "$harshDisciplineTime", timer = "harshDiscipline", description = L["PriestDisciplineBarTextVariable_harshDisciplineTime"], printInSettings = true, color = false },
		{ variable = "$harshDisciplineStacks", stacks = "harshDiscipline", description = L["PriestDisciplineBarTextVariable_harshDisciplineStacks"], printInSettings = true, color = false },
		{ variable = "$harshDisciplineMaxStacks", description = L["PriestDisciplineBarTextVariable_harshDisciplineMaxStacks"], printInSettings = true, color = false },
	}))
end

---Gets built-in castbar channel tick profiles for Discipline, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function DisciplineTickProfiles()
	return {
		-- Penance: 3 bolts baseline over 2s; Castigation/Harsh Discipline bolts come from tick modifiers.
		[47757] = { mode = "fixedCount", baseDuration = 2, tickCount = 3, firstTickAtStart = true },
		[47758] = { mode = "fixedCount", baseDuration = 2, tickCount = 3, firstTickAtStart = true },
		-- Ultimate Penitence
		[421434] = { mode = "fixedCount", baseDuration = 6, tickCount = 25, firstTickAtStart = true },
	}
end

---Gets built-in castbar tick modifiers for Discipline (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
local function DisciplineTickModifiers()
	return {
		-- Penance
		[47757] = {
			-- Castigation: +1 bolt while talented
			{ talentId = 193134, bonusTicks = 1 },
			-- Harsh Discipline: Penance after Power Word: Radiance fires +1 bolt per talent rank
			{ talentId = 373180, buffId = 373183, bonusTicks = { 1, 2 } },
		},
		[47758] = {
			-- Castigation: +1 bolt while talented
			{ talentId = 193134, bonusTicks = 1 },
			-- Harsh Discipline: Penance after Power Word: Radiance fires +1 bolt per talent rank
			{ talentId = 373180, buffId = 373183, bonusTicks = { 1, 2 } },
		},
	}
end

---@class TRB.Classes.Mainline.Priest.HolySpells : TRB.Classes.Mainline.Priest.HealerSpells
---@field public flashHeal TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public prayerOfHealing TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public halo TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public apotheosis TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public prayerOfMending TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public smite TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public holyFire TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public lightOfTheNaaru TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public energyCycle TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public benediction TRB.Classes.Mainline.Priest.HolyWordSpell
---@field public benediction2 TRB.Classes.SpellBase
---@field public benediction3 TRB.Classes.SpellBase
---@field public holyWordSerenity TRB.Classes.SpellBase
---@field public holyWordChastise TRB.Classes.SpellBase
---@field public holyWordSanctify TRB.Classes.SpellBase
---@field public ultimateSerenity TRB.Classes.SpellBase
---@field public miracleWorker TRB.Classes.SpellBase
---@field public holyCelerity TRB.Classes.SpellBase
---@field public prophetsInsight TRB.Classes.SpellBase
---@field public voiceOfHarmony TRB.Classes.SpellBase
---@field public lightweaver TRB.Classes.SpellBase
---@field public eternalSanctity TRB.Classes.SpellBase
---@field public manifestedPower TRB.Classes.SpellBase
---@field public powerSurge TRB.Classes.SpellBase
---@field public energyConservation TRB.Classes.SpellBase
---@field public sustainedPotency TRB.Classes.SpellBase
---@field public spiritwell TRB.Classes.SpellBase
---@field public epiphany TRB.Classes.SpellBase
---@field public guidingLight TRB.Classes.SpellBase
---@field public wasteNoTime TRB.Classes.SpellBase
---@field public holyNova TRB.Classes.Mainline.Priest.HolyWordSpell

---Adds the Holy abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Priest.HolySpells
local function FillHolySpells(spells)
	FillHealerSpells(spells)

	-- Holy Word: Chastise
	spells.holyWordChastise = TRB.Classes.SpellBase:New({
		id = 88625,
		cooldown = 60,
		hasCooldown = true,
		isTalent = true
	})
	spells.smite = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 585,
		holyWordKey = "holyWordChastise",
		holyWordReduction = 4,
		isTalent = false,
		baseline = true
	})
	spells.holyFire = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 14914,
		holyWordKey = "holyWordChastise",
		holyWordReduction = 4, -- Per rank of Voice of Harmony
		isTalent = true
	})
	spells.holyNova = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 132157,
		holyWordKey = "holyWordChastise",
		holyWordReduction = 4,
		isTalent = true
	})

	-- Holy Word: Sanctify
	spells.holyWordSanctify = TRB.Classes.SpellBase:New({
		id = 34861,
		duration = 60,
		isTalent = true,
		hasCharges = true
	})
	spells.prayerOfHealing = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 596,
		holyWordKey = "holyWordSanctify",
		holyWordReduction = 6,
		isTalent = true
	})
	spells.halo = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 120517,
		isTalent = true,
		resource = 5,
		holyWordKey = "holyWordSanctify",
		holyWordReduction = 4,
	})
	spells.energyCycle = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 453828,
		holyWordKey = "holyWordSanctify",
		holyWordReduction = 4,
		isTalent = true
	})
	spells.spiritwell = TRB.Classes.SpellBase:New({
		id = 1247178,
		isTalent = true
	})

	-- Holy Word: Serenity
	spells.holyWordSerenity = TRB.Classes.SpellBase:New({
		id = 2050,
		duration = 60,
		hasCharges = true
	})
	spells.flashHeal = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 2061,
		holyWordKey = "holyWordSerenity",
		holyWordReduction = 6,
		isTalent = false,
		baseline = true,
		primaryResourceType = Enum.PowerType.Mana
	})
	spells.prayerOfMending = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 33076,
		holyWordKey = "holyWordSerenity",
		holyWordReduction = 4, -- Per rank of Voice of Harmony
		duration = 12,
		hasCharges = true,
		isHasted = true,
		maxCharges = 1,
		chargeSettleDelay = 0.3, -- How long after a charge event the game's count is trusted
	})
	spells.benediction = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 1262763,
		talentId = 1262755,
		isTalent = true,
		holyWordKey = "holyWordSerenity",
		holyWordReduction = 6,
		duration = 30,
	})
	-- Benediction's apex node keeps a separate entry for ranks 2-3 and for rank 4; only the active one is recorded.
	spells.benediction2 = TRB.Classes.SpellBase:New({
		id = 1262758,
		isTalent = true
	})
	spells.benediction3 = TRB.Classes.SpellBase:New({
		id = 1262760,
		isTalent = true
	})

	-- Holy Baseline Abilities

	-- Holy Talent Abilities
	spells.ultimateSerenity = TRB.Classes.SpellBase:New({
		id = 1246517,
		isTalent = true
	})
	spells.miracleWorker = TRB.Classes.SpellBase:New({
		id = 235587,
		isTalent = true
	})
	spells.holyCelerity = TRB.Classes.SpellBase:New({
		id = 1215275,
		isTalent = true,
		durationMod = -15
	})
	spells.prophetsInsight = TRB.Classes.SpellBase:New({
		id = 1272359,
		isTalent = true,
		durationMod = -5
	})
	spells.lightOfTheNaaru = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 196985,
		holyWordModifier = 0.1, -- Per rank
		isTalent = true
	})
	spells.voiceOfHarmony = TRB.Classes.SpellBase:New({
		id = 390994,
		isTalent = true
	})
	spells.apotheosis = TRB.Classes.Mainline.Priest.HolyWordSpell:New({
		id = 200183,
		holyWordModifier = 3, -- 200% more
		duration = 20,
		simpleBuff = "sometimes",
		isTalent = true
	})
	spells.lightweaver = TRB.Classes.SpellBase:New({
		id = 390993,
		talentId = 390992,
		isTalent = true,
		duration = 20,
		maxStacks = 4
	})
	spells.eternalSanctity = TRB.Classes.SpellBase:New({
		id = 1215245,
		isTalent = true,
		durationMod = 12
	})
	spells.epiphany = TRB.Classes.SpellBase:New({
		id = 414556,
		talentId = 414553,
		isTalent = true,
		duration = 20,
		maxChargesMod = 1
	})
	-- Set Bonuses

	-- Oracle
	spells.guidingLight = TRB.Classes.SpellBase:New({
		id = 1248423,
		isTalent = true,
		maxChargesMod = 1
	})
	spells.wasteNoTime = TRB.Classes.SpellBase:New({
		id = 440681,
		isTalent = true,
		durationMod = -1.5
	})

	-- Archon
	spells.manifestedPower = TRB.Classes.SpellBase:New({
		id = 453783,
		isTalent = true
	})
	spells.powerSurge = TRB.Classes.SpellBase:New({
		id = 453109,
		isTalent = true,
		resourcePerTick = 15,
		tickRate = 5,
		ticks = 3,
		duration = 10,
		hasTicks = true
	})
	spells.energyConservation = TRB.Classes.SpellBase:New({
		id = 1272308,
		ticks = 1,
		isTalent = true
	})
	spells.sustainedPotency = TRB.Classes.SpellBase:New({
		id = 454001,
		buffId = 454002,
		isTalent = true,
		duration = 120,
		maxStacks = 6,
		pauseDuration = 20,
		durationMod = 1
	})
end

---Holy's own bar text values.
---@return table[]
local function HolyBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return AddSurgeOfLightValues(AddAngelicFeatherValues({
		{ variable = "$hwChastiseTime", description = L["PriestHolyBarTextVariable_hwChastiseTime"], printInSettings = true, color = false },
		{ variable = "$chastiseTime", description = "", printInSettings = false, color = false },
		{ variable = "$holyWordChastiseTime", description = "", printInSettings = false, color = false },
		{ variable = "$hwSanctifyTime", description = L["PriestHolyBarTextVariable_hwSanctifyTime"], printInSettings = true, color = false },
		{ variable = "$sanctifyTime", description = "", printInSettings = false, color = false },
		{ variable = "$holyWordSanctifyTime", description = "", printInSettings = false, color = false },
		{ variable = "$hwSanctifyCharges", description = L["PriestHolyBarTextVariable_hwSanctifyCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$sanctifyCharges", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$holyWordSanctifyCharges", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$hwSerenityTime", description = L["PriestHolyBarTextVariable_hwSerenityTime"], printInSettings = true, color = false },
		{ variable = "$serenityTime", description = "", printInSettings = false, color = false },
		{ variable = "$holyWordSerenityTime", description = "", printInSettings = false, color = false },
		{ variable = "$hwSerenityCharges", description = L["PriestHolyBarTextVariable_hwSerenityCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$serenityCharges", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$holyWordSerenityCharges", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$apotheosisTime", timer = "apotheosis", description = L["PriestHolyBarTextVariable_apotheosisTime"], printInSettings = true, color = false },
		{ variable = "$lightweaverStacks", stacks = "lightweaver", description = L["PriestHolyBarTextVariable_lightweaverStacks"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$lightweaverTime", timer = "lightweaver", description = L["PriestHolyBarTextVariable_lightweaverTime"], printInSettings = true, color = false },
		{ variable = "$benediction", description = L["PriestHolyBarTextVariable_benediction"], printInSettings = true, color = false, logicType = "boolean" },
		-- Counted in Lua from casts, since the game's charge count is secret in combat.
		{ variable = "$pomCharges", description = L["PriestHolyBarTextVariable_pomCharges"], printInSettings = true, color = false },
		{ variable = "$prayerOfMendingCharges", description = "", printInSettings = false, color = false },
		{ variable = "$pomMaxCharges", description = L["PriestHolyBarTextVariable_pomMaxCharges"], printInSettings = true, color = false },
		{ variable = "$prayerOfMendingMaxCharges", description = "", printInSettings = false, color = false },
		{ variable = "$pomTime", description = L["PriestHolyBarTextVariable_pomTime"], printInSettings = true, color = false },
		{ variable = "$prayerOfMendingTime", description = "", printInSettings = false, color = false },
		{ variable = "$pomFullTime", description = L["PriestHolyBarTextVariable_pomFullTime"], printInSettings = true, color = false },
		{ variable = "$prayerOfMendingFullTime", description = "", printInSettings = false, color = false },
		{ variable = "$epiphany", description = L["PriestHolyBarTextVariable_epiphany"], printInSettings = true, color = false, logicType = "boolean" },
		{ variable = "$epiphanyTime", timer = "epiphany", description = L["PriestHolyBarTextVariable_epiphanyTime"], printInSettings = true, color = false },
	}))
end

---Gets built-in castbar channel tick profiles for Holy, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function HolyTickProfiles()
	return {
		-- Divine Hymn
		[64843] = { mode = "fixedCount", baseDuration = 5, tickCount = 5, firstTickAtStart = true },
	}
end

---@class TRB.Classes.Mainline.Priest.ShadowSpells : TRB.Classes.SpecializationSpellsBase
---@field public angelicFeather TRB.Classes.SpellBase
---@field public mindBlast TRB.Classes.SpellBase
---@field public mindFlay TRB.Classes.SpellBase
---@field public surgeOfInsanity TRB.Classes.SpellBase
---@field public vampiricTouch TRB.Classes.SpellBase
---@field public voidform TRB.Classes.SpellBase
---@field public improvedVoidform TRB.Classes.SpellBase
---@field public ancientMadness TRB.Classes.SpellBase
---@field public voidVolley TRB.Classes.SpellBase
---@field public crushingVoid TRB.Classes.SpellBase
---@field public halo TRB.Classes.SpellBase
---@field public manifestedPower TRB.Classes.SpellBase
---@field public mindFlayInsanity TRB.Classes.SpellBase
---@field public powerSurge TRB.Classes.SpellBase
---@field public energyConservation TRB.Classes.SpellBase
---@field public voidTorrent TRB.Classes.SpellBase
---@field public voidBlast TRB.Classes.SpellBase
---@field public voidInfusion TRB.Classes.SpellBase
---@field public entropicRift TRB.Classes.SpellBase
---@field public darkeningHorizon TRB.Classes.SpellBase
---@field public mindgames TRB.Classes.SpellBase
---@field public screamsOfTheVoid TRB.Classes.SpellBase
---@field public shadowWordPain TRB.Classes.SpellBase
---@field public tentacleSlam TRB.Classes.SpellBase
---@field public maddeningTentacles TRB.Classes.SpellBase
---@field public sustainedPotency TRB.Classes.SpellBase
---@field public resonantEnergy TRB.Classes.SpellBase
---@field public shadowyInsight TRB.Classes.SpellBase
---@field public voidEmpowerment TRB.Classes.SpellBase
---@field public mindDevourer TRB.Classes.SpellBase
---@field public midnightSeason2SetKey string # Key the set's pieces are registered under in TRB.Data.itemSetRegistry
---@field public shadowWordMadness TRB.Classes.SpellThreshold
---@field public shadowWordMadness2 TRB.Classes.SpellThreshold
---@field public shadowWordMadness3 TRB.Classes.SpellThreshold

---Adds the Shadow abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Priest.ShadowSpells
local function FillShadowSpells(spells)
	-- Priest Class Talent Abilities
	spells.angelicFeather = TRB.Classes.SpellBase:New({
		id = 121536,
		isTalent = true,
		hasCharges = true,
		maxCharges = 3,
		duration = 20
	})

	-- Priest Class Baseline Abilities
	spells.mindBlast = TRB.Classes.SpellBase:New({
		id = 8092,
		resource = 6,
		isTalent = false,
		baseline = true,
		hasCharges = true
	})
	spells.shadowWordPain = TRB.Classes.SpellBase:New({
		id = 589,
		resource = 3,
		baseDuration = 16,
		pandemic = true,
		isTalent = false,
		baseline = true,
		miseryPandemic = 21,
		miseryPandemicTime = 21 * 0.3,
	})

	-- Shadow Baseline Abilities
	spells.mindFlay = TRB.Classes.SpellBase:New({
		id = 15407,
		resource = 3,
		isTalent = false,
		baseline = true
	})
	spells.surgeOfInsanity = TRB.Classes.SpellBase:New({
		id = 391399,
		isTalent = true,
		resourceMod = 1.3
	})
	spells.vampiricTouch = TRB.Classes.SpellBase:New({
		id = 34914,
		resource = 4,
		baseDuration = 21,
		pandemic = true,
		isTalent = false,
		baseline = true
	})

	-- Priest Talent Abilities

	-- Shadow Talent Abilities			
	spells.shadowWordMadness = TRB.Classes.SpellThreshold:New({
		id = 335467,
		castId = 335467,
		primaryResourceType = Enum.PowerType.Insanity,
		settingKey = "shadowWordMadness",
		isTalent = true,
		isSnowflake = true,
		category = "offensive"
	})
	spells.shadowWordMadness2 = TRB.Classes.SpellThreshold:New({
		id = 335467,
		primaryResourceType = Enum.PowerType.Insanity,
		primaryResourceTypeMod = 2,
		settingKey = "shadowWordMadness2",
		isTalent = true,
		isSnowflake = true,
		category = "offensive",
		canHaveAudioCue = false
	})
	spells.shadowWordMadness3 = TRB.Classes.SpellThreshold:New({
		id = 335467,
		primaryResourceType = Enum.PowerType.Insanity,
		primaryResourceTypeMod = 3,
		settingKey = "shadowWordMadness3",
		isTalent = true,
		isSnowflake = true,
		category = "offensive",
		canHaveAudioCue = false
	})
	spells.mindDevourer = TRB.Classes.SpellBase:New({
		id = 373204,
		talentId = 373202,
		isTalent = true
	})
	spells.voidform = TRB.Classes.SpellBase:New({
		id = 228260,
		buffId = 194249,
		isTalent = true,
		resource = 10,
		duration = 20,
		simpleBuff = "sometimes"
	})
	spells.improvedVoidform = TRB.Classes.SpellBase:New({
		id = 341240,
		isTalent = true
	})
	spells.ancientMadness = TRB.Classes.SpellBase:New({
		id = 1231346,
		isTalent = true,
		durationMod = 1.5,
		maxCasts = 5
	})
	-- Charges are granted by events rather than read from the aura, so every source's count lives here.
	spells.voidVolley = TRB.Classes.SpellBase:New({
		id = 1242173,
		castId = 1242173,
		resource = 10,
		isTalent = true,
		duration = 30,
		maxChargesOutOfVoidform = 4,
		voidformCharges = 3,
		improvedVoidformCharges = 2,
		crushingVoidCharges = 1,
		tentacleSlamCharges = 1
	})
	spells.crushingVoid = TRB.Classes.SpellBase:New({
		id = 1279354,
		isTalent = true
	})
	spells.screamsOfTheVoid = TRB.Classes.SpellBase:New({
		id = 375767,
		isTalent = true,
		duration = 3
	})
	spells.tentacleSlam = TRB.Classes.SpellBase:New({
		id = 1227280,
		castId = 1227280,
		isTalent = true,
		delay = 0.75
	})
	spells.maddeningTentacles = TRB.Classes.SpellBase:New({
		id = 1279353,
		isTalent = true
	})
	spells.shadowyInsight = TRB.Classes.SpellBase:New({
		id = 375981,
		talentId = 375888,
		isTalent = true
	})
	-- Voidweaver: summoning an Entropic Rift grants Shadowy Insight.
	spells.voidEmpowerment = TRB.Classes.SpellBase:New({
		id = 450138,
		isTalent = true
	})

	-- Archon
	spells.halo = TRB.Classes.SpellBase:New({
		id = 120644,
		isTalent = true,
		resource = 5
	})
	spells.manifestedPower = TRB.Classes.SpellBase:New({
		id = 453783,
		isTalent = true
	})
	spells.mindFlayInsanity = TRB.Classes.SpellBase:New({
		id = 391401,
		buffId = 391401,
		castId = 391403,
		resource = 4,
		duration = 30
	})
	spells.powerSurge = TRB.Classes.SpellBase:New({
		id = 453109,
		isTalent = true,
		resourcePerTick = 10,
		tickRate = 5,
		ticks = 2,
		duration = 10,
		hasTicks = true
	})
	spells.energyConservation = TRB.Classes.SpellBase:New({
		id = 1272308,
		ticks = 1,
		isTalent = true
	})
	spells.sustainedPotency = TRB.Classes.SpellBase:New({
		id = 454001,
		isTalent = true,
		duration = 120,
		maxStacks = 6,
		pauseDuration = 20,
		durationMod = 1
	})
	spells.resonantEnergy = TRB.Classes.SpellBase:New({
		id = 453845,
		isTalent = true,
		duration = 10,
		maxStacks = 4
	})

	-- Voidweaver
	spells.voidTorrent = TRB.Classes.SpellBase:New({
		id = 263165,
		resource = 6,
		isTalent = true
	})
	spells.voidBlast = TRB.Classes.SpellBase:New({
		id = 450983,
		talentId = 450405,
		resource = 6,
		isTalent = true,
		hasCharges = true
	})
	spells.voidInfusion = TRB.Classes.SpellBase:New({
		id = 450612,
		resourceMod = 2,
		isTalent = true
	})
	spells.entropicRift = TRB.Classes.SpellBase:New({
		id = 450193,
		isTalent = true,
		duration = 8
	})
	spells.darkeningHorizon = TRB.Classes.SpellBase:New({
		id = 449912,
		isTalent = true,
		duration = 1,
		maxExtensions = 3
	})

	-- PvP Talents
	spells.mindgames = TRB.Classes.SpellBase:New({
		id = 375901,
		isTalent = true,
		resource = 10,
		isPvp = true
	})

    --Set Bonuses
	-- 4pc grants a Void Volley stack on Tentacle Slam; the piece ids are registered at the bottom of this file.
end

---Shadow's own bar text values.
---@return table[]
local function ShadowBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return AddAngelicFeatherValues({
		{ variable = "$mana", description = L["PriestHolyBarTextVariable_mana"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["PriestHolyBarTextVariable_manaPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["PriestHolyBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$mfiTime", timer = "mindFlayInsanity", description = L["PriestShadowBarTextVariable_mfiTime"], printInSettings = true, color = false },
		{ variable = "$mfiStacks", stacks = "mindFlayInsanity", description = L["PriestShadowBarTextVariable_mfiStacks"], printInSettings = true, color = false },
		{ variable = "$sotvTime", timer = "screamsOfTheVoid", description = L["PriestShadowBarTextVariable_sotvTime"], printInSettings = true, color = false },
		{ variable = "$resonantEnergyStacks", stacks = "resonantEnergy", description = L["PriestShadowBarTextVariable_resonantEnergyStacks"], printInSettings = true, color = false },
		{ variable = "$resonantEnergyTime", timer = "resonantEnergy", description = L["PriestShadowBarTextVariable_resonantEnergyTime"], printInSettings = true, color = false },
		{ variable = "$voidVolleyCharges", stacks = "voidVolley", description = L["PriestShadowBarTextVariable_voidVolleyCharges"], printInSettings = true, color = false },
		{ variable = "$voidVolleyTime", timer = "voidVolley", description = L["PriestShadowBarTextVariable_voidVolleyTime"], printInSettings = true, color = false },
		{ variable = "$entropicRiftTime", timer = "entropicRift", description = L["PriestShadowBarTextVariable_entropicRiftTime"], printInSettings = true, color = false },
		{ variable = "$entropicRiftExtensionsRemaining", description = L["PriestShadowBarTextVariable_entropicRiftExtensionsRemaining"], printInSettings = true, color = false },
		{ variable = "$vfTime", timer = "voidform", description = L["PriestShadowBarTextVariable_vfTime"], printInSettings = true, color = false },
		{ variable = "$shadowWordMadnessUsable", description = L["PriestShadowBarTextVariable_shadowWordMadnessUsable"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Shadow, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function ShadowTickProfiles()
	return {
		-- Mind Flay
		[15407] = { mode = "fixedCount", baseDuration = 4.5, tickCount = 6, chains = true },
		-- Void Torrent
		[263165] = { mode = "fixedRate", baseDuration = 3.0, baseTickRate = 1, firstTickAtStart = true },
		-- Mind Flay: Insanity
		[391403] = { mode = "fixedCount", baseDuration = 1.5, tickCount = 4, chains = true },
	}
end

---The second and third Shadow Word: Madness lines step their color on a curve at that cast's multiple of the cost.
---@param line TRB.Classes.ThresholdLine
local function ShadowWordMadnessMulticast(line)
	if line.resourceAmount > line.bar.maxResource or line.state.settings.thresholds.specProperties.shadowWordMadnessThresholdOnlyOverShow then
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
local shadowSnowflakes = {
	spells = {
		shadowWordMadness = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Priest.ShadowSpells]]
			local mindDevourer = line.state.snapshotData.snapshots[spells.mindDevourer.id].buff
			if line.resourceAmount > TRB.Data.character.maxResource then
				line:Hide()
			elseif (mindDevourer.endTime ~= nil and line.state.currentTime < mindDevourer.endTime) or line.spell:IsFree() then
				line:Over()
			else
				line:ColorByUsable()
			end
		end,
	},
	steadySpells = {
		shadowWordMadness2 = ShadowWordMadnessMulticast,
		shadowWordMadness3 = ShadowWordMadnessMulticast,
	},
}

---Default colors of the Angelic Feather bar.
---@return table
function TRB.Classes.Mainline.Priest.DefaultAngelicFeatherUtilityBarColors()
	return {
		border = { color = "FFD6AA00" },
		background = { color = "66000000" },
		sameColor = false,
		nodeColors = {
			angelicFeather1 = { color = "FFFFE77A", enabled = true },
			angelicFeather2 = { color = "FFFFE34B", enabled = true },
			angelicFeather3 = { color = "FFEEC800", enabled = true },
		},
	}
end

-- Priests put Angelic Feather's charges on the utility bar, which every class could use for something else.
local utilityBarType = TRB.Classes.BarTypeRegistry:GetInstance():Get("utility")
if utilityBarType then
	utilityBarType.displayName = L["ResourceAngelicFeather"]
	utilityBarType.nodeColors = {
		{ key = "angelicFeather1", displayName = L["AngelicFeatherCharge1"], hasEnabled = false },
		{ key = "angelicFeather2", displayName = L["AngelicFeatherCharge2"], hasEnabled = false },
		{ key = "angelicFeather3", displayName = L["AngelicFeatherCharge3"], hasEnabled = false },
	}
	utilityBarType.defaultColorsFunc = TRB.Classes.Mainline.Priest.DefaultAngelicFeatherUtilityBarColors
end

---@type TRB.Templates.SpecBar
local angelicFeatherBar = {
	key = "utility",
	name = L["TabAngelicFeather"],
	frameName = "TwintopResourceBarFrame_Utility",
	maxNodes = 3,
	resourceType = "AngelicFeather",
	talent = "angelicFeather",
	startsHidden = true,
	nodeLabels = { L["AngelicFeatherCharge1"], L["AngelicFeatherCharge2"], L["AngelicFeatherCharge3"] },
	nodeFrame = "Angelic_Feather_Charge",
}

---@type TRB.Classes.AudioCueConfigControl
local surgeOfLightPlayOnDrop = {
	key = "playOnDrop",
	control = "checkbox",
	label = L["AudioCuePlayOnDropCheckbox"],
	tooltip = L["PriestAudioCheckboxSurgeOfLightPlayOnDropTooltip"],
	default = false,
}
---@type TRB.Classes.AudioCueConfigControl
local surgeOfLightNeedsSpiritwell = {
	key = "requireSpiritwellTalent",
	control = "checkbox",
	label = L["PriestAudioCheckboxSurgeOfLightSpiritwellOnly"],
	tooltip = L["PriestAudioCheckboxSurgeOfLightSpiritwellOnlyTooltip"],
	default = false,
}

---The cue for Surge of Light's first stack.
---@param config TRB.Classes.AudioCueConfigControl[]
---@return TRB.Classes.AudioCueBuiltIn
local function SurgeOfLightCue(config)
	return {
		id = "surgeOfLight",
		label = L["PriestAudioSurgeOfLight"],
		trigger = L["PriestAudioTriggerSurgeOfLight"],
		tooltip = L["PriestAudioCheckboxSurgeOfLightTooltip"],
		config = config,
	}
end

---The cue for Surge of Light's second stack.
---@param config TRB.Classes.AudioCueConfigControl[]?
---@return TRB.Classes.AudioCueBuiltIn
local function SurgeOfLight2Cue(config)
	return {
		id = "surgeOfLight2",
		label = L["PriestAudioSurgeOfLight2"],
		trigger = L["PriestAudioTriggerSurgeOfLight2"],
		tooltip = L["PriestAudioCheckboxSurgeOfLight2Tooltip"],
		config = config,
	}
end

---@type TRB.Classes.AudioCueCounterSource
local lightweaverCounter = {
	id = "lightweaverStacks",
	label = L["PriestHolyAudioCueSourceLightweaver"],
	description = L["PriestHolyAudioCueSourceLightweaverDescription"],
	sliderLabel = L["PriestHolyAudioLightweaverThresholdSliderTitle"],
	defaultName = L["PriestHolyAudioCueLightweaverDefaultName"],
	min = 1,
	max = 4,
	step = 1,
	decimals = 0,
	compare = "exact",
	requiresCombat = false,
	legacyIds = { "lightweaver", "lightweaverMaxStacks" },
	defaultCues = {
		{
			id = "lightweaver",
			name = L["PriestHolyAudioLightweaverThreshold1"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\AirHorn.ogg",
			soundName = L["LSMSoundAirHorn"],
			thresholdValue = 1,
		},
		{
			id = "lightweaverMaxStacks",
			name = L["PriestHolyAudioLightweaverThreshold2"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\AirHorn.ogg",
			soundName = L["LSMSoundAirHorn"],
			thresholdValue = 4,
		},
	},
}

-- Archon's Manifested Power grants Surge of Light with each Halo.
local surgeOfLightGate = { "surgeOfLight", "manifestedPower" }

---Counts Power Word: Radiance's charges again after the options turned its bar on or off.
local function RefreshPowerWordsBar()
	TRB.Functions.Character:ResetCaches()
	TRB.Functions.Class:CheckCharacter()
end

TRB.Templates.Classes:DefineClass("priest", {
	discipline = {
		archetype = "mana",
		spells = FillDisciplineSpells,
		icons = {
			{ spell = "powerWordRadiance", names = { "pwRadiance", "powerWordRadiance" } },
			{ spell = "angelicFeather", names = { "af", "angelicFeather" } },
			{ spell = "masterTheDarkness", names = { "voidShield", "masterTheDarkness" } },
			"harshDiscipline", "surgeOfLight",
		},
		buffs = { "angelicFeather", "harshDiscipline", "masterTheDarkness", "powerWordRadiance", "surgeOfLight", "voidbinding" },
		barTextValues = DisciplineBarTextValues,
		indicators = {
			{
				key = "voidShield",
				buff = "masterTheDarkness",
				gate = { "masterTheDarkness", "masterTheDarkness2", "masterTheDarkness3" },
				color = "FFC2A3E0",
				targets = { manaBar = { border = true } },
				label = L["PriestDisciplineCheckboxVoidShield"],
				tooltip = L["PriestDisciplineIndicatorVoidShieldTooltip"],
				colorLabel = L["PriestDisciplineIndicatorVoidShieldColor"],
			},
			{
				key = "surgeOfLight2",
				buff = "surgeOfLight",
				stacks = 2,
				color = "FFAF9942",
				targets = { manaBar = { border = true } },
				label = L["PriestDisciplineCheckboxSurgeOfLight2"],
				tooltip = L["PriestDisciplineIndicatorSurgeOfLight2Tooltip"],
				colorLabel = L["PriestDisciplineIndicatorSurgeOfLight2Color"],
			},
			{
				key = "surgeOfLight",
				buff = "surgeOfLight",
				stacks = 1,
				color = "FFFCE58E",
				targets = { manaBar = { border = true } },
				label = L["PriestDisciplineCheckboxSurgeOfLight"],
				tooltip = L["PriestDisciplineIndicatorSurgeOfLightTooltip"],
				colorLabel = L["PriestDisciplineIndicatorSurgeOfLightColor"],
			},
		},
		tickProfiles = DisciplineTickProfiles,
		tickModifiers = DisciplineTickModifiers,
		secondary = {
			resourceType = "PowerWords",
			colorTarget = "powerWordsBar",
			name = L["PriestDisciplinePowerWords"],
			colorLabels = {
				header = L["PriestDisciplinePowerWordColorsHeader"],
				border = L["PriestDisciplineColorPowerWordBorder"],
				background = L["PriestDisciplineColorPowerWordUnfilled"],
			},
			colors = {
				{
					key = "powerWordRadiance",
					color = "FFFFDD22",
					label = L["PriestDisciplineColorPowerWordRadiance"],
					checkbox = {
						key = "enabled",
						inColor = true,
						default = true,
						label = L["PriestDisciplineCheckboxEnablePowerWordRadiance"],
						tooltip = L["PriestDisciplineCheckboxEnablePowerWordRadianceTooltip"],
						onChange = RefreshPowerWordsBar,
					},
				},
			},
			smooth = true,
			frameName = "TwintopResourceBarFrame_Secondary",
			nodeLabels = { L["PowerWordRadianceCharge1"], L["PowerWordRadianceCharge2"] },
			nodeFrame = "PowerWord_Radiance",
			maxNodes = 2,
			configuration = { allowContainerAnchor = false },
		},
		bars = { angelicFeatherBar },
		audioCues = { builtIns = { SurgeOfLightCue({ surgeOfLightPlayOnDrop }), SurgeOfLight2Cue() } },
	},
	holy = {
		archetype = "mana",
		spells = FillHolySpells,
		icons = {
			"flashHeal", "apotheosis",
			{ spell = "holyFire", names = { "hf", "holyFire" } },
			{ spell = "holyWordChastise", names = { "hwChastise", "chastise", "holyWordChastise" } },
			{ spell = "holyWordSanctify", names = { "hwSanctify", "sanctify", "holyWordSanctify" } },
			{ spell = "holyWordSerenity", names = { "hwSerenity", "serenity", "holyWordSerenity" } },
			"lightweaver", "smite",
			{ spell = "angelicFeather", names = { "af", "angelicFeather" } },
			"surgeOfLight",
			{ spell = "prayerOfMending", names = { "pom", "prayerOfMending" } },
			"epiphany",
		},
		buffs = {
			"angelicFeather", "apotheosis", "benediction", "epiphany", "holyWordSanctify", "holyWordSerenity", "lightweaver", "prayerOfMending",
			"surgeOfLight", "sustainedPotency", "voidbinding",
		},
		barTextValues = HolyBarTextValues,
		indicators = {
			{
				key = "benediction",
				buff = "benediction",
				gate = { "benediction", "benediction2", "benediction3" },
				color = "FFC4933F",
				targets = { lightweaverBar = { background = true }, manaBar = { bar = true } },
				label = L["PriestHolyCheckboxBenedictionIndicator"],
				tooltip = L["PriestHolyIndicatorBenedictionTooltip"],
				colorLabel = L["PriestHolyIndicatorBenedictionColor"],
			},
			{
				key = "holyWordSerenity",
				gate = "holyWordSerenity",
				color = "FF00FF00",
				targets = { holyWordsBar = { bar = true }, manaBar = { bar = true } },
				label = L["PriestHolyCheckboxHolyWordSerenityCooldown"],
				tooltip = L["PriestHolyIndicatorHolyWordSerenityTooltip"],
				colorLabel = L["PriestHolyIndicatorHolyWordSerenityColor"],
			},
			{
				key = "holyWordSanctify",
				gate = "holyWordSanctify",
				color = "FF55FF55",
				targets = { holyWordsBar = { bar = true }, manaBar = { bar = true } },
				label = L["PriestHolyCheckboxHolyWordSanctifyCooldown"],
				tooltip = L["PriestHolyIndicatorHolyWordSanctifyTooltip"],
				colorLabel = L["PriestHolyIndicatorHolyWordSanctifyColor"],
			},
			{
				key = "holyWordChastise",
				gate = "holyWordChastise",
				color = "FFAAFFAA",
				startsOff = true,
				label = L["PriestHolyCheckboxHolyWordChastiseCooldown"],
				tooltip = L["PriestHolyIndicatorHolyWordChastiseTooltip"],
				colorLabel = L["PriestHolyIndicatorHolyWordChastiseColor"],
			},
			{
				key = "apotheosisEnd",
				buff = "apotheosis",
				color = "FFFF0000",
				targets = { manaBar = { bar = true } },
				label = L["PriestHolyCheckboxApotheosisEndIndicator"],
				tooltip = L["PriestHolyIndicatorApotheosisEndTooltip"],
				colorLabel = L["PriestHolyIndicatorApotheosisEndColor"],
				endOf = {
					key = "apotheosis",
					sectionHeader = L["PriestHolyHeaderEndOfApotheosisConfiguration"],
					gcdRadioLabel = L["PriestHolyCheckboxApotheosisGcds"],
					gcdSliderLabel = L["PriestHolyApotheosisGcds"],
					timeRadioLabel = L["PriestHolyCheckboxApotheosisTime"],
					timeSliderLabel = L["PriestHolyApotheosisTime"],
				},
			},
			{
				key = "apotheosis",
				buff = "apotheosis",
				color = "FFFADA5E",
				targets = { manaBar = { bar = true } },
				label = L["PriestHolyCheckboxApotheosis"],
				tooltip = L["PriestHolyIndicatorApotheosisTooltip"],
				colorLabel = L["PriestHolyIndicatorApotheosisColor"],
			},
			{
				key = "surgeOfLight2",
				buff = "surgeOfLight",
				stacks = 2,
				gate = surgeOfLightGate,
				color = "FFAF9942",
				targets = { manaBar = { border = true } },
				label = L["PriestCheckboxSurgeOfLight2"],
				tooltip = L["PriestHolyIndicatorSurgeOfLight2Tooltip"],
				colorLabel = L["PriestHolyIndicatorSurgeOfLight2Color"],
			},
			{
				key = "surgeOfLight",
				buff = "surgeOfLight",
				stacks = 1,
				gate = surgeOfLightGate,
				color = "FFFCE58E",
				targets = { manaBar = { border = true } },
				label = L["PriestCheckboxSurgeOfLight"],
				tooltip = L["PriestHolyIndicatorSurgeOfLightTooltip"],
				colorLabel = L["PriestHolyIndicatorSurgeOfLightColor"],
			},
			{
				key = "lightweaver",
				buff = "lightweaver",
				color = "FF00FFFF",
				targets = { manaBar = { border = true } },
				label = L["PriestHolyCheckboxLightweaver"],
				tooltip = L["PriestHolyIndicatorLightweaverTooltip"],
				colorLabel = L["PriestHolyIndicatorLightweaverColor"],
			},
			{
				key = "epiphany",
				buff = "epiphany",
				color = "FFFF8AD8",
				label = L["PriestHolyCheckboxEpiphany"],
				tooltip = L["PriestHolyIndicatorEpiphanyTooltip"],
				colorLabel = L["PriestHolyIndicatorEpiphanyColor"],
				startsRemoved = true,
			},
		},
		tickProfiles = HolyTickProfiles,
		bars = {
			{
				key = "holyWords",
				colorTarget = {
					key = "holyWordsBar",
					elements = {
						"bar", "border", "background",
						{ key = "endCapSerenity", label = L["PriestHolyEndCapSerenity"] },
						{ key = "endCapSanctify", label = L["PriestHolyEndCapSanctify"] },
						{ key = "endCapChastise", label = L["PriestHolyEndCapChastise"] },
					},
				},
				smooth = true,
				frameName = "TwintopResourceBarFrame_HolyWords",
				maxNodes = 5,
				resourceType = "HolyWords",
				allowContainerAnchor = false,
				anchors = {
					{ label = L["HolyWordSerenityCharge1"], frame = "HolyWord_Serenity_1" },
					{ label = L["HolyWordSerenityCharge2"], frame = "HolyWord_Serenity_2" },
					{ label = L["HolyWordSanctifyCharge1"], frame = "HolyWord_Sanctify_1" },
					{ label = L["HolyWordSanctifyCharge2"], frame = "HolyWord_Sanctify_2" },
					{ label = L["HolyWordChastiseCharge1"], frame = "HolyWord_Chastise_1" },
				},
			},
			{
				key = "lightweaver",
				name = L["TabLightweaver"],
				colorTarget = "lightweaverBar",
				startsHidden = true,
				frameName = "TwintopResourceBarFrame_Lightweaver",
				maxNodes = 4,
				resourceType = "Lightweaver",
				talent = "lightweaver",
				nodeLabels = { L["LightweaverCharge1"], L["LightweaverCharge2"], L["LightweaverCharge3"], L["LightweaverCharge4"] },
				nodeFrame = "Lightweaver_Charge",
			},
			angelicFeatherBar,
		},
		audioCues = {
			builtIns = {
				SurgeOfLightCue({ surgeOfLightNeedsSpiritwell, surgeOfLightPlayOnDrop }),
				SurgeOfLight2Cue({ surgeOfLightNeedsSpiritwell }),
				{
					id = "benediction",
					label = L["PriestHolyAudioBenediction"],
					trigger = L["PriestHolyAudioTriggerBenediction"],
					tooltip = L["PriestHolyAudioCheckboxBenedictionTooltip"],
				},
				{
					id = "epiphany",
					label = L["PriestHolyAudioEpiphany"],
					trigger = L["PriestHolyAudioTriggerEpiphany"],
					tooltip = L["PriestHolyAudioCheckboxEpiphanyTooltip"],
				},
				{
					id = "lightweaverExpiring",
					label = L["PriestHolyAudioLightweaverExpiring"],
					trigger = L["PriestHolyAudioTriggerLightweaverExpiring"],
					tooltip = L["PriestHolyAudioCheckboxLightweaverExpiringTooltip"],
					sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\AirHorn.ogg",
					soundName = L["LSMSoundAirHorn"],
					config = {
						{
							key = "thresholdValue",
							control = "slider",
							label = L["PriestHolyAudioLightweaverExpiringSliderTitle"],
							min = 0,
							max = 20,
							step = 0.5,
							decimals = 1,
							default = 5,
						},
					},
				},
				{
					id = "holyWordChastiseReady",
					label = L["PriestHolyAudioHolyWordChastiseReady"],
					trigger = L["PriestHolyAudioTriggerHolyWordChastiseReady"],
					tooltip = L["PriestHolyAudioCheckboxHolyWordChastiseReadyTooltip"],
					requiresCombat = true,
				},
				{
					id = "holyWordSerenityCharge1",
					label = L["PriestHolyAudioHolyWordSerenityCharge1"],
					trigger = L["PriestHolyAudioTriggerHolyWordSerenityCharge1"],
					tooltip = L["PriestHolyAudioCheckboxHolyWordSerenityCharge1Tooltip"],
					requiresCombat = true,
				},
				{
					id = "holyWordSerenityCharge2",
					label = L["PriestHolyAudioHolyWordSerenityCharge2"],
					trigger = L["PriestHolyAudioTriggerHolyWordSerenityCharge2"],
					tooltip = L["PriestHolyAudioCheckboxHolyWordSerenityCharge2Tooltip"],
					requiresCombat = true,
				},
				{
					id = "holyWordSanctifyCharge1",
					label = L["PriestHolyAudioHolyWordSanctifyCharge1"],
					trigger = L["PriestHolyAudioTriggerHolyWordSanctifyCharge1"],
					tooltip = L["PriestHolyAudioCheckboxHolyWordSanctifyCharge1Tooltip"],
					requiresCombat = true,
				},
				{
					id = "holyWordSanctifyCharge2",
					label = L["PriestHolyAudioHolyWordSanctifyCharge2"],
					trigger = L["PriestHolyAudioTriggerHolyWordSanctifyCharge2"],
					tooltip = L["PriestHolyAudioCheckboxHolyWordSanctifyCharge2Tooltip"],
					requiresCombat = true,
				},
			},
			counters = { lightweaverCounter },
		},
	},
	shadow = {
		archetype = "insanity",
		spells = FillShadowSpells,
		icons = {
			{ spell = "shadowWordMadness", names = { "swm", "shadowWordMadness" } },
			"entropicRift", "halo",
			{ spell = "mindDevourer", names = { "mDev", "mindDevourer" } },
			"mindgames",
			{ spell = "mindBlast", names = { "mb", "mindBlast" } },
			{ spell = "mindFlayInsanity", names = { "mfi", "mindFlayInsanity" } },
			{ spell = "mindFlay", names = { "mf", "mindFlay" } },
			{ spell = "resonantEnergy", names = { "re", "resonantEnergy" } },
			{ spell = "screamsOfTheVoid", names = { "sotv", "screamsOfTheVoid" } },
			{ spell = "shadowyInsight", names = { "si", "shadowyInsight" } },
			{ spell = "voidform", names = { "vf", "voidform" } },
			{ spell = "voidTorrent", names = { "voit", "voidTorrent" } },
			{ spell = "voidVolley", names = { "vv", "voidVolley" } },
			{ spell = "vampiricTouch", names = { "vt", "vampiricTouch" } },
			{ spell = "angelicFeather", names = { "af", "angelicFeather" } },
		},
		buffs = {
			"angelicFeather", "entropicRift", "mindDevourer", "mindFlayInsanity", "resonantEnergy", "screamsOfTheVoid", "sustainedPotency", "voidVolley",
			"voidform",
		},
		barTextValues = ShadowBarTextValues,
		indicators = {
			{
				key = "instantMindBlast",
				gate = { "shadowyInsight", "voidEmpowerment" },
				color = "FFC2A3E0",
				targets = { insanityBar = { bar = true } },
				label = L["PriestShadowCheckboxInstantMindBlast"],
				tooltip = L["PriestShadowIndicatorInstantMindBlastTooltip"],
				colorLabel = L["PriestShadowIndicatorInstantMindBlastColor"],
			},
			{
				key = "voidformEnd",
				buff = "voidform",
				color = "FFFF0000",
				targets = { insanityBar = { bar = true } },
				label = L["PriestShadowCheckboxVoidformEnd"],
				tooltip = L["PriestShadowIndicatorVoidformEndTooltip"],
				colorLabel = L["PriestShadowIndicatorVoidformEndColor"],
				endOf = {
					key = "voidform",
					sectionHeader = L["PriestShadowHeaderEndOfVoidformConfiguration"],
					gcdRadioLabel = L["PriestShadowCheckboxVoidformGcds"],
					gcdSliderLabel = L["PriestShadowVoidformGcds"],
					timeRadioLabel = L["PriestShadowCheckboxVoidformTime"],
					timeSliderLabel = L["PriestShadowVoidformTime"],
				},
			},
			{
				key = "shadowWordMadnessUsable",
				gate = "shadowWordMadness",
				color = "FF5C2F89",
				targets = { insanityBar = { bar = true } },
				label = L["PriestShadowCheckboxShadowWordMadnessUsable"],
				tooltip = L["PriestShadowIndicatorShadowWordMadnessUsableTooltip"],
				colorLabel = L["PriestShadowIndicatorShadowWordMadnessUsableColor"],
			},
			{
				key = "voidform",
				buff = "voidform",
				color = "FF431863",
				targets = { insanityBar = { bar = true } },
				label = L["PriestShadowCheckboxVoidform"],
				tooltip = L["PriestShadowIndicatorVoidformTooltip"],
				colorLabel = L["PriestShadowIndicatorVoidformColor"],
			},
			{
				key = "mindDevourer",
				gate = "mindDevourer",
				color = "FF00C3FF",
				targets = { insanityBar = { border = true } },
				label = L["PriestShadowCheckboxMindDevourer"],
				tooltip = L["PriestShadowIndicatorMindDevourerTooltip"],
				colorLabel = L["PriestShadowIndicatorMindDevourerColor"],
			},
			{
				key = "entropicRift",
				buff = "entropicRift",
				gate = "voidTorrent",
				color = "FF8A004C",
				targets = { insanityBar = { border = true } },
				label = L["PriestShadowCheckboxEntropicRift"],
				tooltip = L["PriestShadowIndicatorEntropicRiftTooltip"],
				colorLabel = L["PriestShadowIndicatorEntropicRiftColor"],
			},
			{
				key = "borderMindFlayInsanity",
				buff = "mindFlayInsanity",
				gate = { "surgeOfInsanity", "manifestedPower" },
				color = "FF00FF00",
				targets = { insanityBar = { border = true } },
				label = L["PriestShadowCheckboxMindFlayInsanity"],
				tooltip = L["PriestShadowIndicatorMindFlayInsanityTooltip"],
				colorLabel = L["PriestShadowIndicatorMindFlayInsanityColor"],
			},
			{
				key = "resonantEnergy",
				gate = "resonantEnergy",
				color = "FFB3E0FF",
				targets = { insanityBar = { border = true } },
				label = L["PriestShadowCheckboxResonantEnergy"],
				tooltip = L["PriestShadowIndicatorResonantEnergyTooltip"],
				colorLabel = L["PriestShadowIndicatorResonantEnergyColor"],
				minStacks = {
					key = "resonantEnergy",
					default = 4,
					max = 4,
					sectionHeader = L["PriestShadowHeaderResonantEnergyConfiguration"],
					sliderLabel = L["PriestShadowResonantEnergyStacks"],
				},
			},
		},
		tickProfiles = ShadowTickProfiles,
		thresholdSnowflakes = shadowSnowflakes,
		bars = {
			{
				key = "mana",
				frameName = "TwintopResourceBarFrame_Mana",
				maxNodes = 1,
				anchors = { { label = L["ManaBar"], frame = "ManaBar" } },
				powerToken = "MANA",
				variable = "mana",
				textColor = { key = "manaBar", color = "FF0000FF", label = L["ManaBarTextColor"] },
				colorTarget = "manaBar",
				smooth = true,
				startsHidden = true,
				sharesTextures = true,
			},
			angelicFeatherBar,
		},
		audioCues = {
			builtIns = {
				{
					id = "mdProc",
					label = L["PriestShadowAudioMindDevourer"],
					trigger = L["PriestShadowAudioTriggerMindDevourer"],
					tooltip = L["PriestShadowAudioCheckboxMindDevourerTooltip"],
				},
				{
					id = "dpReady",
					label = L["PriestShadowAudioShadowWordMadness"],
					trigger = L["PriestShadowAudioTriggerShadowWordMadness"],
					tooltip = L["PriestShadowAudioCheckboxShadowWordMadnessTooltip"],
				},
			},
		},
		descriptor = { manaBar = true },
	},
})

TRB.Classes.SpecDescriptor:DeclareForClass("priest", {
	slashCommands = {
		-- /trb holywords, handled in Priest.lua, which only loads for Priests
		holywords = function()
			TRB.Functions.Class:PrintHolyWordDiagnostics()
		end,
		-- /trb mending, handled in Priest.lua
		mending = function(subcommand)
			if subcommand ~= nil and subcommand ~= "" then
				print("|cFFFF8800TRB Mending:|r Unknown argument '" .. subcommand .. "'. Usage: /trb mending")
				return
			end
			TRB.Functions.Class:PrintMendingDiagnostics()
		end,
	},
})

-- Class sets whose bonuses the addon reacts to; Functions\Item.lua counts the equipped pieces of each.
TRB.Classes.Mainline.Priest.ShadowSpells.midnightSeason2SetKey = "priest_shadow_midnightSeason2"
TRB.Data.itemSetRegistry = TRB.Data.itemSetRegistry or {}
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[TRB.Classes.Mainline.Priest.ShadowSpells.midnightSeason2SetKey] = {
	headId = 271555,
	shoulderId = 271553,
	chestId = 271558,
	handId = 271556,
	legId = 271554,
}
