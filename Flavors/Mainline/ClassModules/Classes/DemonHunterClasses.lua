local _, TRB = ...
TRB.Classes = TRB.Classes or {}
TRB.Classes.Mainline.DemonHunter = TRB.Classes.Mainline.DemonHunter or {}


---@class TRB.Classes.Mainline.DemonHunter.HavocSpells : TRB.Classes.SpecializationSpellsBase
---@field public demonic TRB.Classes.SpellBase
---@field public metamorphosis TRB.Classes.SpellBase
---@field public blindFury TRB.Classes.SpellBase
---@field public shatteredDestiny TRB.Classes.SpellBase
---@field public throwGlaive TRB.Classes.SpellThreshold
---@field public bladeDance TRB.Classes.SpellThreshold
---@field public chaosStrike TRB.Classes.SpellThreshold
---@field public annihilation TRB.Classes.SpellThreshold
---@field public deathSweep TRB.Classes.SpellThreshold
---@field public chaosNova TRB.Classes.SpellThreshold
---@field public eyeBeam TRB.Classes.SpellThreshold
---@field public abyssalGaze TRB.Classes.SpellThreshold
TRB.Classes.Mainline.DemonHunter.HavocSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.DemonHunter.HavocSpells.__index = TRB.Classes.Mainline.DemonHunter.HavocSpells

function TRB.Classes.Mainline.DemonHunter.HavocSpells:New()
	-- Abilities replaced during Metamorphosis hide in the form they don't exist in.
	local normalForm, demonForm = { normal = true }, { metamorphosis = true }
	---@type TRB.Classes.SpecializationSpellsBase
	local base = TRB.Classes.SpecializationSpellsBase
	self = setmetatable(base:New(), TRB.Classes.Mainline.DemonHunter.HavocSpells) --[[@as TRB.Classes.Mainline.DemonHunter.HavocSpells]]
	--Demon Hunter Class Baseline Abilities	
	self.metamorphosis = TRB.Classes.SpellBase:New({
		id = 162264,
		castId = 200166,
		isTalent = false,
		baseline = true,
		duration = 20
	})
	self.demonic = TRB.Classes.SpellBase:New({
		id = 213410,
		isTalent = true,
		duration = 5,
		channelDuration = 2
	})
	self.shatteredDestiny = TRB.Classes.SpellBase:New({
		id = 388116,
		isTalent = true,
		durationMod = 0.1,
		resourceRequired = 12
	})
	self.throwGlaive = TRB.Classes.SpellThreshold:New({
		id = 185123,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "throwGlaive",
		category = "offensive",
		hasCooldown = true,
		hasCharges = true,
		isTalent = false,
		baseline = true
	})

	--Havoc Baseline Abilities
	self.bladeDance = TRB.Classes.SpellThreshold:New({
		id = 188499,
		primaryResourceType = Enum.PowerType.Fury,
		cooldown = 9,
		settingKey = "bladeDance",
		category = "offensive",
		hasCooldown = true,
		stances = normalForm,
		isTalent = false,
		baseline = true,
		isSnowflake = true,
		rangeCheck = false
	})
	self.chaosStrike = TRB.Classes.SpellThreshold:New({
		id = 162794,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "chaosStrike",
		category = "offensive",
		hasCooldown = false,
		isSnowflake = true,
		stances = normalForm,
		isTalent = false,
		baseline = true
	})
	self.annihilation = TRB.Classes.SpellThreshold:New({
		id = 201427,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "annihilation",
		category = "metamorphosis",
		hasCooldown = false,
		stances = demonForm,
		isTalent = false,
		baseline = true
	})
	self.deathSweep = TRB.Classes.SpellThreshold:New({
		id = 210152,
		primaryResourceType = Enum.PowerType.Fury,
		cooldown = 9,
		settingKey = "deathSweep",
		category = "metamorphosis",
		hasCooldown = true,
		stances = demonForm,
		isTalent = false,
		baseline = true,
		isSnowflake = true,
		rangeCheck = false
	})

	-- Demon Hunter Talent Abilities
	self.chaosNova = TRB.Classes.SpellThreshold:New({
		id = 179057,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "chaosNova",
		category = "utility",
		hasCooldown = true,
		isTalent = true,
		rangeCheck = false
	})

	-- Havoc Talent Abilities
	self.eyeBeam = TRB.Classes.SpellThreshold:New({
		id = 198013,
		primaryResourceType = Enum.PowerType.Fury,
		duration = 2,
		isHasted = true,
		settingKey = "eyeBeam",
		category = "offensive",
		hasCooldown = true,
		isTalent = true,
		isSnowflake = true,
		rangeCheck = false
	})
	self.abyssalGaze = TRB.Classes.SpellThreshold:New({
		id = 452497,
		primaryResourceType = Enum.PowerType.Fury,
		duration = 2,
		settingKey = "abyssalGaze",
		category = "metamorphosis",
		hasCooldown = true,
		isSnowflake = true,
		rangeCheck = false
	})
	self.blindFury = TRB.Classes.SpellBase:New({
		id = 203550,
		tickRate = 0.1,
		resource = 1.5,
		isHasted = true,
		isTalent = true
	})

	return self
end

---Fills barTextVariables for Havoc Demon Hunter options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.DemonHunter.HavocSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.DemonHunter.HavocSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.HavocSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#annihilation", icon = spells.annihilation.icon, description = spells.annihilation.name, printInSettings = true },
		{ variable = "#bladeDance", icon = spells.bladeDance.icon, description = spells.bladeDance.name, printInSettings = true },
		{ variable = "#blindFury", icon = spells.blindFury.icon, description = spells.blindFury.name, printInSettings = true },
		{ variable = "#chaosNova", icon = spells.chaosNova.icon, description = spells.chaosNova.name, printInSettings = true },
		{ variable = "#chaosStrike", icon = spells.chaosStrike.icon, description = spells.chaosStrike.name, printInSettings = true },
		{ variable = "#deathSweep", icon = spells.deathSweep.icon, description = spells.deathSweep.name, printInSettings = true },
		{ variable = "#eyeBeam", icon = spells.eyeBeam.icon, description = spells.eyeBeam.name, printInSettings = true },
		{ variable = "#metamorphosis", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = true },
		{ variable = "#meta", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = false },
		{ variable = "#voidMetamorphosis", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = false },
		{ variable = "#voidMeta", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = false },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$fury", description = L["DemonHunterHavocBarTextVariable_fury"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$furyMax", description = L["DemonHunterHavocBarTextVariable_furyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["DemonHunterHavocBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$metaTime", description = L["DemonHunterHavocBarTextVariable_metaTime"], printInSettings = true, color = false },
		{ variable = "$metamorphosisTime", description = "", printInSettings = false, color = false },
		{ variable = "$voidMetaTime", description = "", printInSettings = false, color = false },
		{ variable = "$voidMetamorphosisTime", description = "", printInSettings = false, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Havoc, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.DemonHunter.HavocSpells.GetCastbarTickProfiles()
	return {
		-- Eye Beam
		[198013] = { mode = "fixedCount", baseDuration = 2, tickCount = 11, firstTickAtStart = true },
		-- Abbysal Gaze
		[452497] = { mode = "fixedCount", baseDuration = 2, tickCount = 11, firstTickAtStart = true },
		-- Illidan's Grasp
		[205630] = { mode = "fixedCount", baseDuration = 5, tickCount = 5 },
	}
end

---Gets built-in castbar tick modifiers for Havoc (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
function TRB.Classes.Mainline.DemonHunter.HavocSpells.GetCastbarTickModifiers()
	-- Blind Fury: each rank lengthens the channel 10% at the same tick rate
	local blindFury = { talentId = 203550, bonusTicks = { 1, 2 }, bonusDuration = { 0.2, 0.4 } }
	return {
		-- Eye Beam
		[198013] = { blindFury },
		-- Abyssal Gaze
		[452497] = { blindFury },
	}
end

---@class TRB.Classes.Mainline.DemonHunter.ThresholdState : TRB.Classes.ThresholdState
---@field public metamorphosis boolean

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.DemonHunter.HavocSpells.thresholdSnowflakes = {
	steadySpells = {
		chaosStrike = TRB.Classes.ThresholdLine.ColorByUsable,
		bladeDance = TRB.Classes.ThresholdLine.ColorByCooldown,
		deathSweep = TRB.Classes.ThresholdLine.ColorByCooldown,
	},
	spells = {
		eyeBeam = function(line)
			if line.state.snapshotData.attributes.eyeBeamOverride then
				line:Hide()
			else
				line:ColorByCooldown()
			end
		end,
		abyssalGaze = function(line)
			if not line.state.snapshotData.attributes.eyeBeamOverride then
				line:Hide()
			else
				line:ColorByCooldown()
			end
		end,
	},
}


---@class TRB.Classes.Mainline.DemonHunter.VengeanceSpells : TRB.Classes.SpecializationSpellsBase
---@field public soulFragments TRB.Classes.SpellBase
---@field public metamorphosis TRB.Classes.SpellBase
---@field public vengefulBeast TRB.Classes.SpellBase
---@field public artOfTheGlaive TRB.Classes.SpellBase
---@field public untetheredRage TRB.Classes.SpellBase
---@field public uncontainedFel TRB.Classes.SpellBase
---@field public soulCleave TRB.Classes.SpellThreshold
---@field public chaosNova TRB.Classes.SpellThreshold
---@field public felDevastation TRB.Classes.SpellThreshold
---@field public spiritBomb TRB.Classes.SpellThreshold
TRB.Classes.Mainline.DemonHunter.VengeanceSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.DemonHunter.VengeanceSpells.__index = TRB.Classes.Mainline.DemonHunter.VengeanceSpells

function TRB.Classes.Mainline.DemonHunter.VengeanceSpells:New()
	---@type TRB.Classes.SpecializationSpellsBase
	local base = TRB.Classes.SpecializationSpellsBase
	self = setmetatable(base:New(), TRB.Classes.Mainline.DemonHunter.VengeanceSpells) --[[@as TRB.Classes.Mainline.DemonHunter.VengeanceSpells]]

	--Resource
	self.soulFragments = TRB.Classes.SpellBase:New({
		id = 203981,
		maxResource = 6
	})

	--Demon Hunter Class Baseline Abilities
	self.metamorphosis = TRB.Classes.SpellBase:New({
		id = 187827,
		castId = 187827,
		isTalent = false,
		baseline = true,
		duration = 15
	})
	self.vengefulBeast = TRB.Classes.SpellBase:New({
		id = 1265818,
		isTalent = true,
		duration = 5
	})

	--Vengeance Baseline Abilities
	self.soulCleave = TRB.Classes.SpellThreshold:New({
		id = 228477,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "soulCleave",
		category = "defensive",
		isTalent = false,
		baseline = true,
		isSnowflake = true,
		rangeCheck = false
	})

	-- Demon Hunter Talent Abilities
	self.chaosNova = TRB.Classes.SpellThreshold:New({
		id = 179057,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "chaosNova",
		category = "utility",
		hasCooldown = true,
		isTalent = true,
		rangeCheck = false
	})

	-- Vengeance Talent Abilities
	self.felDevastation = TRB.Classes.SpellThreshold:New({
		id = 212084,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "felDevastation",
		category = "offensive",
		hasCooldown = true,
		isTalent = true,
		rangeCheck = false
	})
	self.spiritBomb = TRB.Classes.SpellComboPointThreshold:New({
		id = 247454,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "spiritBomb",
		category = "offensive",
		comboPoints = true,
		isTalent = true,
		hasCooldown = true,
		isSnowflake = true,
		rangeCheck = false
	})
	self.untetheredRage = TRB.Classes.SpellBase:New({
		id = 1270444,
		talentId = 1270449,
		isTalent = true,
		duration = 10
	})
	self.uncontainedFel = TRB.Classes.SpellBase:New({
		id = 209261,
		talentId = 209258, -- Last Resort
		isTalent = true,
	})

	-- Aldrachi Reaver
	self.artOfTheGlaive = TRB.Classes.SpellBase:New({
		id = 442290,
		buffId = 444661,
		isTalent = true,
		duration = 30,
		maxStacks = 20
	})

	return self
end

---Fills barTextVariables for Vengeance Demon Hunter options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.DemonHunter.VengeanceSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.DemonHunter.VengeanceSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.VengeanceSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#metamorphosis", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = true },
		{ variable = "#meta", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = false },
		{ variable = "#voidMetamorphosis", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = false },
		{ variable = "#voidMeta", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = false },
		{ variable = "#soulFragments", icon = spells.soulFragments.icon, description = spells.soulFragments.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$fury", description = L["DemonHunterVengeanceBarTextVariable_fury"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$furyMax", description = L["DemonHunterVengeanceBarTextVariable_furyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["DemonHunterVengeanceBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$soulFragments", description = L["DemonHunterVengeanceBarTextVariable_soulFragments"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$soulFragmentsMax", description = L["DemonHunterVengeanceBarTextVariable_soulFragmentsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },

		{ variable = "$metaTime", description = L["DemonHunterVengeanceBarTextVariable_metaTime"], printInSettings = true, color = false },
		{ variable = "$metamorphosisTime", description = "", printInSettings = false, color = false },
		{ variable = "$voidMetaTime", description = "", printInSettings = false, color = false },
		{ variable = "$voidMetamorphosisTime", description = "", printInSettings = false, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Vengeance, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.DemonHunter.VengeanceSpells.GetCastbarTickProfiles()
	return {
		-- Illidan's Grasp
		[205630] = { mode = "fixedCount", baseDuration = 5, tickCount = 5 },
		-- Fel Devastation: haste speeds the ticks but not the channel
		[212084] = { mode = "fixedRate", baseDuration = 2, baseTickRate = 0.2, firstTickAtStart = false },
	}
end

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.DemonHunter.VengeanceSpells.thresholdSnowflakes = {
	steadySpells = {
		soulCleave = TRB.Classes.ThresholdLine.ColorByUsable,
		spiritBomb = TRB.Classes.ThresholdLine.ColorByCooldown,
	},
}


---@class TRB.Classes.Mainline.DemonHunter.DevourerSpells : TRB.Classes.SpecializationSpellsBase
---@field public consume TRB.Classes.SpellBase
---@field public predatorsThirst TRB.Classes.SpellBase
---@field public metamorphosis TRB.Classes.SpellBase -- Void Metamorphosis but keeping it simple naming to re-use existing code
---@field public soulFragments TRB.Classes.SpellBase
---@field public soulGlutton TRB.Classes.SpellBase
---@field public collapsingStar TRB.Classes.SpellBase
---@field public surrenderToTheVoid TRB.Classes.SpellBase
---@field public rollingTorment TRB.Classes.SpellBase
---@field public celestialEcoes TRB.Classes.SpellBase
---@field public starRemnant TRB.Classes.SpellBase
---@field public midnightSeason3SetBonus TRB.Classes.SpellBase
---@field public midnightSeason3SetKey string # Key the set's pieces are registered under in TRB.Data.itemSetRegistry
---@field public collapsingStarThreshold TRB.Classes.SpellThreshold
---@field public voidRay TRB.Classes.SpellThreshold
TRB.Classes.Mainline.DemonHunter.DevourerSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.DemonHunter.DevourerSpells.__index = TRB.Classes.Mainline.DemonHunter.DevourerSpells

function TRB.Classes.Mainline.DemonHunter.DevourerSpells:New()
	---@type TRB.Classes.SpecializationSpellsBase
	local base = TRB.Classes.SpecializationSpellsBase
	self = setmetatable(base:New(), TRB.Classes.Mainline.DemonHunter.DevourerSpells) --[[@as TRB.Classes.Mainline.DemonHunter.DevourerSpells]]
	--Demon Hunter Class Baseline Abilities
	self.consume = TRB.Classes.SpellBase:New({
		id = 473662,
		resource = 8,
		baseline = true
	})
	self.predatorsThirst = TRB.Classes.SpellBase:New({
		id = 1215617,
		resource = 1,
		isTalent = true,
	})
	
	self.metamorphosis = TRB.Classes.SpellBase:New({
		id = 1217607,
		castId = 1217605,
		isTalent = true,
		baseline = true
	})
	self.voidRay = TRB.Classes.SpellThreshold:New({
		id = 473728,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "voidRay",
		category = "offensive",
		hasCooldown = true,
		isTalent = true,
		rangeCheck = false,
		isSnowflake = true,
		-- Its line shows Unusable while channeling, cooldown tracked or not.
		unusableWhileCasting = true,
		resource = 100
	})
	-- Really Void Metamorphosis but splitting out for tracking
	--self.voidMetamorphosis = TRB.Classes.SpellBase:New({
	--	id = 1217607,
	--	isTalent = true
	--})
	self.soulFragments = TRB.Classes.SpellBase:New({
		id = 1225789,
		maxResource = 50
	})
	self.soulGlutton = TRB.Classes.SpellBase:New({
		id = 1247534,
		isTalent = true,
		maxResourceMod = -15
	})
	self.collapsingStar = TRB.Classes.SpellBase:New({
		id = 1227702,
		talentId = 1221167,
		isTalent = true,
		maxResource = 40,
	})
	self.collapsingStarThreshold = TRB.Classes.SpellThreshold:New({
		id = 1221150,
		buffId = 1227702,
		talentId = 1221167,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "collapsingStarThreshold",
		category = "offensive",
		barTarget = "secondary",
		hasCooldown = false,
		isTalent = true,
		rangeCheck = false,
		hasThresholdIcon = false,
		resource = 30
	})
	self.rollingTorment = TRB.Classes.SpellBase:New({
		id = 1244237,
		isTalent = true,
		resourceMod = 5
	})
	self.celestialEcoes = TRB.Classes.SpellBase:New({
		id = 1253415,
		isTalent = true,
		resourceMod = 2
	})
	-- Midnight Season 3 4pc: one stack per Collapsing Star cast; a Consume outside Void Metamorphosis spends one.
	-- The aura is secret in combat, so the stacks are counted by hand.
	self.starRemnant = TRB.Classes.SpellBase:New({
		id = 1334252,
		maxStacks = 5
	})
	-- Midnight Season 3 set bonus (2pc lowers the Soul Fragments a Collapsing Star needs, 4pc grants starRemnant).
	-- The set's piece ids live in TRB.Data.itemSetRegistry at the bottom of this file.
	self.midnightSeason3SetBonus = TRB.Classes.SpellBase:New({
		twoPieceResourceMod = -5
	})

	--PvP
	self.surrenderToTheVoid = TRB.Classes.SpellBase:New({
		id = 1261423,
		isTalent = true,
		isPvp = true,
		maxResourceMod = 50
	})

	return self
end

---Fills barTextVariables for Devourer Demon Hunter options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.DemonHunter.DevourerSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.DemonHunter.DevourerSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.DemonHunter.DevourerSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#collapsingStar", icon = spells.collapsingStar.icon, description = spells.collapsingStar.name, printInSettings = true },
		{ variable = "#metamorphosis", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = true },
		{ variable = "#meta", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = false },
		{ variable = "#voidMetamorphosis", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = false },
		{ variable = "#voidMeta", icon = spells.metamorphosis.icon, description = spells.metamorphosis.name, printInSettings = false },
		{ variable = "#voidRay", icon = spells.voidRay.icon, description = spells.voidRay.name, printInSettings = true },
		{ variable = "#rollingTorment", icon = spells.rollingTorment.icon, description = spells.rollingTorment.name, printInSettings = true },
		{ variable = "#starRemnant", icon = spells.starRemnant.icon, description = spells.starRemnant.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$fury", description = L["DemonHunterDevourerBarTextVariable_fury"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$furyMax", description = L["DemonHunterDevourerBarTextVariable_furyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["DemonHunterDevourerBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$soulFragments", description = L["DemonHunterDevourerBarTextVariable_soulFragments"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$collapsingStar", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$collapsingStars", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$soulFragmentsMax", description = L["DemonHunterDevourerBarTextVariable_soulFragmentsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$collapsingStarMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$collapsingStarsMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$metaTime", description = L["DemonHunterDevourerBarTextVariable_metaTime"], printInSettings = true, color = false },
		{ variable = "$metamorphosisTime", description = "", printInSettings = false, color = false },
		{ variable = "$voidMetaTime", description = "", printInSettings = false, color = false },
		{ variable = "$voidMetamorphosisTime", description = "", printInSettings = false, color = false },
		{ variable = "$voidRayUsable", description = L["DemonHunterDevourerBarTextVariable_voidRayUsable"], printInSettings = true, color = false },
		{ variable = "$collapsingStarUsable", description = L["DemonHunterDevourerBarTextVariable_collapsingStarUsable"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$collapsingStarsUsable", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$rollingTormentFury", description = L["DemonHunterDevourerBarTextVariable_rollingTormentFury"], printInSettings = true, color = false },
		{ variable = "$starRemnantStacks", description = L["DemonHunterDevourerBarTextVariable_starRemnantStacks"], printInSettings = true, color = false },
		{ variable = "$starRemnantMaxStacks", description = L["DemonHunterDevourerBarTextVariable_starRemnantMaxStacks"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Devourer, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.DemonHunter.DevourerSpells.GetCastbarTickProfiles()
	return {
		-- Void Ray
		[473728] = { mode = "fixedCount", baseDuration = 3, tickCount = 20, firstTickAtStart = false },
	}
end

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.DemonHunter.DevourerSpells.thresholdSnowflakes = {
	spells = {
		voidRay = function(line)
			if (line.state --[[@as TRB.Classes.Mainline.DemonHunter.ThresholdState]]).metamorphosis then
				line:Hide()
				return
			end
			line.resourceAmount = line.spell.resource
			if line.state.snapshotData.casting.spellId == line.spell.id then
				line:Unusable()
			else
				line:ColorByCooldown()
			end
		end,
	},
}


--[[
    BarGroups Factory for Demon Hunter
    Creates the appropriate BarGroup instances for each Demon Hunter specialization.
    
    Havoc (specId=1): Primary bar (N=1) only - no secondary resource
    Vengeance (specId=2): Primary bar (N=1) + Soul Fragments (N=1 with 5 threshold dividers, 0-6 discrete fragments via GetSpellCastCount)
    Devourer (specId=3): Primary bar (N=1) + Soul Fragments (N=1, percentage-based from Blizzard UI)
]]

---@class TRB.Classes.Mainline.DemonHunter.BarGroupsFactory
TRB.Classes.Mainline.DemonHunter.BarGroupsFactory = {}
TRB.Classes.Mainline.DemonHunter.BarGroupsFactory.__index = TRB.Classes.Mainline.DemonHunter.BarGroupsFactory

---Creates BarGroup instances for the specified Demon Hunter specialization
---@param specId integer # 1=Havoc, 2=Vengeance, 3=Devourer
---@param parentFrame Frame # The parent frame to attach bar groups to
---@return table<string, TRB.Classes.BarGroup> # Table of bar groups keyed by name
function TRB.Classes.Mainline.DemonHunter.BarGroupsFactory:CreateForSpec(specId, parentFrame)
    local barGroups = {}

    -- Primary bar groups are parented directly to UIParent for proper positioning
    -- Secondary bar groups are parented to the primary's container frame
    if specId == 1 then -- Havoc
        -- Primary fury bar only (no secondary resource)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )

    elseif specId == 2 then -- Vengeance
        -- Primary fury bar
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Soul Fragments (6 nodes, one per fragment, using stepped min/max ranges)
        -- Uses C_Spell.GetSpellCastCount(spiritBomb.id) to get fragment count (0-6)
        barGroups.secondary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_ComboPoint",
            6,
            false -- not primary
        )

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )

    elseif specId == 3 then -- Devourer
        -- Primary fury bar
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Soul Fragments (single percentage bar from Blizzard UI)
        -- Secondary bars are parented to UIParent for independent visibility
        barGroups.secondary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_ComboPoint",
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
    end

    return barGroups
end

---Gets the bar group configuration for a spec
---@param specId integer
---@return table # Configuration describing the bar groups for this spec
function TRB.Classes.Mainline.DemonHunter.BarGroupsFactory:GetSpecConfiguration(specId)
    if specId == 1 then -- Havoc
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Fury"
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            }
        }
    elseif specId == 2 then -- Vengeance
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Fury"
            },
            secondary = {
                maxNodes = 6,
                isPrimary = false,
                resourceType = "SoulFragments",
                -- The count is secret in combat, so a custom threshold line can't follow it and keeps one color.
                usesSecretValue = true
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            }
        }
    elseif specId == 3 then -- Devourer
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Fury"
            },
            secondary = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "SoulFragments",
                fillType = "percentage", -- 0.0 to 1.0 based on Blizzard bar value
                -- Context-switched bar: Soul Fragments normally, Collapsing Star stacks while its
                -- buff is active. Each gets its own custom-threshold target, shown only in its context.
                subTargets = {
                    { key = "soulFragments", resourceType = "SoulFragments", max = 50, decimals = 0, contextAttribute = "devourerCollapsingStarActive", activeWhen = false },
                    { key = "collapsingStar", resourceType = "CollapsingStar", max = 40, decimals = 0, contextAttribute = "devourerCollapsingStarActive", activeWhen = true },
                }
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
TRB.Data.barTextVariablesRegistry["demonhunter_havoc"] = TRB.Classes.Mainline.DemonHunter.HavocSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["demonhunter_vengeance"] = TRB.Classes.Mainline.DemonHunter.VengeanceSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["demonhunter_devourer"] = TRB.Classes.Mainline.DemonHunter.DevourerSpells.FillBarTextVariables

-- Register built-in castbar channel tick profiles for spec default settings
TRB.Data.castbarTickProfilesRegistry = TRB.Data.castbarTickProfilesRegistry or {}
TRB.Data.castbarTickProfilesRegistry["demonhunter_havoc"] = TRB.Classes.Mainline.DemonHunter.HavocSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["demonhunter_vengeance"] = TRB.Classes.Mainline.DemonHunter.VengeanceSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["demonhunter_devourer"] = TRB.Classes.Mainline.DemonHunter.DevourerSpells.GetCastbarTickProfiles

-- Register built-in castbar tick modifiers (talent/buff-conditional bonus ticks)
TRB.Data.castbarTickModifiersRegistry = TRB.Data.castbarTickModifiersRegistry or {}
TRB.Data.castbarTickModifiersRegistry["demonhunter_havoc"] = TRB.Classes.Mainline.DemonHunter.HavocSpells.GetCastbarTickModifiers

-- Register class sets whose bonuses the addon reacts to. Functions\Item.lua counts the equipped pieces of
-- every registered set once per gear change and caches it.
TRB.Classes.Mainline.DemonHunter.DevourerSpells.midnightSeason3SetKey = "demonhunter_devourer_midnightSeason3"
TRB.Data.itemSetRegistry = TRB.Data.itemSetRegistry or {}
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[TRB.Classes.Mainline.DemonHunter.DevourerSpells.midnightSeason3SetKey] = {
	headId = 281838,
	shoulderId = 281836,
	chestId = 281841,
	handId = 281839,
	legId = 281837,
}

-- Spec descriptors: the traits Core needs to know about these specs (see Core\Classes\SpecDescriptor.lua).
-- Everything class-specific that shared code used to hard-code by class/spec id is declared here instead.
do
	local L = TRB.Localization
	local SpecDescriptor = TRB.Classes.SpecDescriptor
	SpecDescriptor:Declare("demonhunter_havoc", {
		thresholdCategories = { metamorphosis = L["ThresholdCategoryMetamorphosis"] },
	})
	SpecDescriptor:Declare("demonhunter_vengeance", {
		-- 12.2 refuses a bar the secret Soul Fragment count.
		unavailableBars = TRB.Classes.BarNode.refusesCastCounts and { secondary = true } or nil,
		secondary = { exportable = true, minMaxMode = "stepped" },
		barTextAnchorFrames = {
			secondary = {
				{ label = L["SoulFragment1"], frame = "ComboPoint_1" }, { label = L["SoulFragment2"], frame = "ComboPoint_2" }, { label = L["SoulFragment3"], frame = "ComboPoint_3" }, { label = L["SoulFragment4"], frame = "ComboPoint_4" },
				{ label = L["SoulFragment5"], frame = "ComboPoint_5" }, { label = L["SoulFragment6"], frame = "ComboPoint_6" },
			},
		},
	})
	SpecDescriptor:Declare("demonhunter_devourer", {
		secondary = { exportable = true, minMaxMode = "resource" },
		secondaryTransitionOnFullAuraUpdate = "devourerTransitionAt",
		barTextAnchorFrames = {
			secondary = {
				{ label = L["SoulFragments"], frame = "ComboPoint_1" },
			},
		},
	})
end
