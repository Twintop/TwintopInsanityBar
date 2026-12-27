local _, TRB = ...
local L = TRB.Localization

-- Demon Hunter (Mainline): Fury, with Soul Fragments as the secondary bar of Vengeance and Devourer.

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

---Adds the Havoc abilities to a new spell set.
---@param spells TRB.Classes.Mainline.DemonHunter.HavocSpells
local function FillHavocSpells(spells)
	-- Abilities replaced during Metamorphosis hide in the form they don't exist in.
	local normalForm, demonForm = { normal = true }, { metamorphosis = true }

	--Demon Hunter Class Baseline Abilities	
	spells.metamorphosis = TRB.Classes.SpellBase:New({
		id = 162264,
		castId = 200166,
		isTalent = false,
		baseline = true,
		duration = 20
	})
	spells.demonic = TRB.Classes.SpellBase:New({
		id = 213410,
		isTalent = true,
		duration = 5,
		channelDuration = 2
	})
	spells.shatteredDestiny = TRB.Classes.SpellBase:New({
		id = 388116,
		isTalent = true,
		durationMod = 0.1,
		resourceRequired = 12
	})
	spells.throwGlaive = TRB.Classes.SpellThreshold:New({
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
	spells.bladeDance = TRB.Classes.SpellThreshold:New({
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
	spells.chaosStrike = TRB.Classes.SpellThreshold:New({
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
	spells.annihilation = TRB.Classes.SpellThreshold:New({
		id = 201427,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "annihilation",
		category = "metamorphosis",
		hasCooldown = false,
		stances = demonForm,
		isTalent = false,
		baseline = true
	})
	spells.deathSweep = TRB.Classes.SpellThreshold:New({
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
	spells.chaosNova = TRB.Classes.SpellThreshold:New({
		id = 179057,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "chaosNova",
		category = "utility",
		hasCooldown = true,
		isTalent = true,
		rangeCheck = false
	})

	-- Havoc Talent Abilities
	spells.eyeBeam = TRB.Classes.SpellThreshold:New({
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
	spells.abyssalGaze = TRB.Classes.SpellThreshold:New({
		id = 452497,
		primaryResourceType = Enum.PowerType.Fury,
		duration = 2,
		settingKey = "abyssalGaze",
		category = "metamorphosis",
		hasCooldown = true,
		isSnowflake = true,
		rangeCheck = false
	})
	spells.blindFury = TRB.Classes.SpellBase:New({
		id = 203550,
		tickRate = 0.1,
		resource = 1.5,
		isHasted = true,
		isTalent = true
	})
end

---Havoc's own bar text values.
---@return table[]
local function HavocBarTextValues()
	return {
		{ variable = "$metaTime", description = L["DemonHunterHavocBarTextVariable_metaTime"], printInSettings = true, color = false, timer = "metamorphosis" },
		{ variable = "$metamorphosisTime", description = "", printInSettings = false, color = false, timer = "metamorphosis" },
		{ variable = "$voidMetaTime", description = "", printInSettings = false, color = false, timer = "metamorphosis" },
		{ variable = "$voidMetamorphosisTime", description = "", printInSettings = false, color = false, timer = "metamorphosis" },
	}
end

---Gets built-in castbar channel tick profiles for Havoc, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function HavocTickProfiles()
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
local function HavocTickModifiers()
	-- Blind Fury: each rank lengthens the channel 10% at the same tick rate
	local blindFury = { talentId = 203550, bonusTicks = { 1, 2 }, bonusDuration = { 0.2, 0.4 } }
	return {
		-- Eye Beam
		[198013] = { blindFury },
		-- Abyssal Gaze
		[452497] = { blindFury },
	}
end

---@type TRB.Classes.ThresholdSnowflakes
local havocSnowflakes = {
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

---Adds the Vengeance abilities to a new spell set.
---@param spells TRB.Classes.Mainline.DemonHunter.VengeanceSpells
local function FillVengeanceSpells(spells)
	--Resource
	spells.soulFragments = TRB.Classes.SpellBase:New({
		id = 203981,
		maxResource = 6
	})

	--Demon Hunter Class Baseline Abilities
	spells.metamorphosis = TRB.Classes.SpellBase:New({
		id = 187827,
		castId = 187827,
		isTalent = false,
		baseline = true,
		duration = 15
	})
	spells.vengefulBeast = TRB.Classes.SpellBase:New({
		id = 1265818,
		isTalent = true,
		duration = 5
	})

	--Vengeance Baseline Abilities
	spells.soulCleave = TRB.Classes.SpellThreshold:New({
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
	spells.chaosNova = TRB.Classes.SpellThreshold:New({
		id = 179057,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "chaosNova",
		category = "utility",
		hasCooldown = true,
		isTalent = true,
		rangeCheck = false
	})

	-- Vengeance Talent Abilities
	spells.felDevastation = TRB.Classes.SpellThreshold:New({
		id = 212084,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "felDevastation",
		category = "offensive",
		hasCooldown = true,
		isTalent = true,
		rangeCheck = false
	})
	spells.spiritBomb = TRB.Classes.SpellComboPointThreshold:New({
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
	spells.untetheredRage = TRB.Classes.SpellBase:New({
		id = 1270444,
		talentId = 1270449,
		isTalent = true,
		duration = 10
	})
	spells.uncontainedFel = TRB.Classes.SpellBase:New({
		id = 209261,
		talentId = 209258, -- Last Resort
		isTalent = true,
	})

	-- Aldrachi Reaver
	spells.artOfTheGlaive = TRB.Classes.SpellBase:New({
		id = 442290,
		buffId = 444661,
		isTalent = true,
		duration = 30,
		maxStacks = 20
	})
end

---Vengeance's own bar text values.
---@return table[]
local function VengeanceBarTextValues()
	return {
		{ variable = "$metaTime", description = L["DemonHunterVengeanceBarTextVariable_metaTime"], printInSettings = true, color = false, timer = "metamorphosis" },
		{ variable = "$metamorphosisTime", description = "", printInSettings = false, color = false, timer = "metamorphosis" },
		{ variable = "$voidMetaTime", description = "", printInSettings = false, color = false, timer = "metamorphosis" },
		{ variable = "$voidMetamorphosisTime", description = "", printInSettings = false, color = false, timer = "metamorphosis" },
	}
end

---Gets built-in castbar channel tick profiles for Vengeance, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function VengeanceTickProfiles()
	return {
		-- Illidan's Grasp
		[205630] = { mode = "fixedCount", baseDuration = 5, tickCount = 5 },
		-- Fel Devastation: haste speeds the ticks but not the channel
		[212084] = { mode = "fixedRate", baseDuration = 2, baseTickRate = 0.2, firstTickAtStart = false },
	}
end

---@type TRB.Classes.ThresholdSnowflakes
local vengeanceSnowflakes = {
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

---Adds the Devourer abilities to a new spell set.
---@param spells TRB.Classes.Mainline.DemonHunter.DevourerSpells
local function FillDevourerSpells(spells)
	--Demon Hunter Class Baseline Abilities
	spells.consume = TRB.Classes.SpellBase:New({
		id = 473662,
		resource = 8,
		baseline = true
	})
	spells.predatorsThirst = TRB.Classes.SpellBase:New({
		id = 1215617,
		resource = 1,
		isTalent = true,
	})
	
	spells.metamorphosis = TRB.Classes.SpellBase:New({
		id = 1217607,
		castId = 1217605,
		isTalent = true,
		baseline = true,
		simpleBuff = "always"
	})
	spells.voidRay = TRB.Classes.SpellThreshold:New({
		id = 473728,
		primaryResourceType = Enum.PowerType.Fury,
		settingKey = "voidRay",
		category = "offensive",
		hasCooldown = true,
		-- Its line hides during Void Metamorphosis.
		stances = { normal = true },
		isTalent = true,
		rangeCheck = false,
		isSnowflake = true,
		-- Its line shows Unusable while channeling, cooldown tracked or not.
		unusableWhileCasting = true,
		resource = 100
	})
	-- Really Void Metamorphosis but splitting out for tracking
	--spells.voidMetamorphosis = TRB.Classes.SpellBase:New({
	--	id = 1217607,
	--	isTalent = true
	--})
	spells.soulFragments = TRB.Classes.SpellBase:New({
		id = 1225789,
		maxResource = 50,
		simpleBuff = "always"
	})
	spells.soulGlutton = TRB.Classes.SpellBase:New({
		id = 1247534,
		isTalent = true,
		maxResourceMod = -15
	})
	spells.collapsingStar = TRB.Classes.SpellBase:New({
		id = 1227702,
		talentId = 1221167,
		isTalent = true,
		maxResource = 40,
		simpleBuff = "always"
	})
	spells.collapsingStarThreshold = TRB.Classes.SpellThreshold:New({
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
	spells.rollingTorment = TRB.Classes.SpellBase:New({
		id = 1244237,
		isTalent = true,
		resourceMod = 5
	})
	spells.celestialEcoes = TRB.Classes.SpellBase:New({
		id = 1253415,
		isTalent = true,
		resourceMod = 2
	})
	-- Midnight Season 3 4pc: one stack per Collapsing Star cast; a Consume outside Void Metamorphosis spends one.
	-- The aura is secret in combat, so the stacks are counted by hand.
	spells.starRemnant = TRB.Classes.SpellBase:New({
		id = 1334252,
		simpleBuff = "always",
		maxStacks = 5
	})
	-- Midnight Season 3 set bonus (2pc lowers the Soul Fragments a Collapsing Star needs, 4pc grants starRemnant).
	-- The set's piece ids live in TRB.Data.itemSetRegistry at the bottom of this file.
	spells.midnightSeason3SetBonus = TRB.Classes.SpellBase:New({
		twoPieceResourceMod = -5
	})

	--PvP
	spells.surrenderToTheVoid = TRB.Classes.SpellBase:New({
		id = 1261423,
		isTalent = true,
		isPvp = true,
		maxResourceMod = 50
	})
end

---Devourer's own bar text values.
---@return table[]
local function DevourerBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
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
	}
end

---Gets built-in castbar channel tick profiles for Devourer, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function DevourerTickProfiles()
	return {
		-- Void Ray
		[473728] = { mode = "fixedCount", baseDuration = 3, tickCount = 20, firstTickAtStart = false },
	}
end

---@type TRB.Classes.ThresholdSnowflakes
local devourerSnowflakes = {
	spells = {
		voidRay = function(line)
			line.resourceAmount = line.spell.resource
			if line.state.snapshotData.casting.spellId == line.spell.id then
				line:Unusable()
			else
				line:ColorByCooldown()
			end
		end,
	},
}

-- Havoc and Vengeance have the same Color Indicators.
---@type TRB.Templates.SpecIndicator[]
local metamorphosisIndicators = {
	{
		key = "metamorphosisEnd",
		buff = "metamorphosis",
		gate = true,
		color = "FFFF0000",
		targets = { furyBar = { bar = true } },
		label = L["DemonHunterHavocColorPickerMetamorphosisEnd"],
		tooltip = L["DemonHunterHavocIndicatorMetamorphosisEndTooltip"],
		colorLabel = L["DemonHunterHavocIndicatorMetamorphosisEndColor"],
		endOf = {
			key = "metamorphosis",
			sectionHeader = L["DemonHunterHavocEndOfMetamorphosisConfigurationHeader"],
			gcdRadioLabel = L["DemonHunterHavocCheckboxMetamorphosisGcds"],
			gcdSliderLabel = L["DemonHunterHavocMetamorphosisGcds"],
			timeRadioLabel = L["DemonHunterHavocCheckboxMetamorphosisTime"],
			timeSliderLabel = L["DemonHunterHavocMetamorphosisTime"],
		},
	},
	{
		key = "metamorphosis",
		buff = "metamorphosis",
		gate = true,
		color = "FF67F100",
		targets = { furyBar = { bar = true } },
		label = L["DemonHunterHavocCheckboxMetamorphosis"],
		tooltip = L["DemonHunterHavocIndicatorMetamorphosisTooltip"],
		colorLabel = L["DemonHunterHavocIndicatorMetamorphosisColor"],
	},
}

TRB.Templates.Classes:DefineClass("demonhunter", {
	havoc = {
		archetype = "fury",
		spells = FillHavocSpells,
		icons = {
			"annihilation", "bladeDance", "blindFury", "chaosNova", "chaosStrike", "deathSweep", "eyeBeam",
			{ spell = "metamorphosis", names = { "metamorphosis", "meta", "voidMetamorphosis", "voidMeta" } },
		},
		barTextValues = HavocBarTextValues,
		buffs = { "metamorphosis" },
		indicators = metamorphosisIndicators,
		tickProfiles = HavocTickProfiles,
		tickModifiers = HavocTickModifiers,
		thresholdSnowflakes = havocSnowflakes,
		descriptor = { thresholdCategories = { metamorphosis = L["ThresholdCategoryMetamorphosis"] } },
	},
	vengeance = {
		archetype = "fury",
		spells = FillVengeanceSpells,
		icons = {
			{ spell = "metamorphosis", names = { "metamorphosis", "meta", "voidMetamorphosis", "voidMeta" } },
			"soulFragments",
		},
		barTextValues = VengeanceBarTextValues,
		buffs = { "metamorphosis", "artOfTheGlaive" },
		indicators = metamorphosisIndicators,
		tickProfiles = VengeanceTickProfiles,
		thresholdSnowflakes = vengeanceSnowflakes,
		secondary = {
			resourceType = "SoulFragments",
			name = L["ResourceSoulFragments"],
			colorLabels = {
				header = L["DemonHunterVengeanceHeaderSoulFragmentColors"],
				border = L["DemonHunterVengeanceColorPickerSoulFragmentBorder"],
				background = L["DemonHunterVengeanceColorPickerUnfilledSoulFragmentBackground"],
			},
			borderColor = "FF4C0065",
			colors = {
				{ key = "base", color = "FF9800D4" },
				{ key = "penultimate", label = L["DemonHunterVengeanceColorPickerSoulFragmentPenultimate"] },
				{ key = "final", label = L["DemonHunterVengeanceColorPickerSoulFragmentFinal"] },
			},
			smooth = true,
			-- 12.2 refuses a bar the secret Soul Fragment count.
			unavailable = TRB.Classes.BarNode.refusesCastCounts,
			nodeLabels = { L["SoulFragment1"], L["SoulFragment2"], L["SoulFragment3"], L["SoulFragment4"], L["SoulFragment5"], L["SoulFragment6"] },
			maxNodes = 6,
			variable = "soulFragments",
			aliases = { "comboPoints" },
			labels = { value = L["DemonHunterVengeanceBarTextVariable_soulFragments"], max = L["DemonHunterVengeanceBarTextVariable_soulFragmentsMax"] },
			secret = true,
			colorTarget = { key = "soulFragmentsBar", elements = { "bar", "border", "background" }, plainFill = true },
			-- The count is secret, so every node gets it and shows its own step of the range.
			descriptor = { minMaxMode = "stepped" },
			-- A custom threshold line can't follow a secret count, so it keeps one color.
			configuration = { usesSecretValue = true },
		},
	},
	devourer = {
		archetype = "fury",
		spells = FillDevourerSpells,
		icons = {
			"collapsingStar",
			{ spell = "metamorphosis", names = { "metamorphosis", "meta", "voidMetamorphosis", "voidMeta" } },
			"voidRay", "rollingTorment", "starRemnant",
		},
		barTextValues = DevourerBarTextValues,
		buffs = { "metamorphosis", "soulFragments", "collapsingStar", "rollingTorment", "starRemnant" },
		indicators = {
			{
				key = "voidMetamorphosisReady",
				gate = true,
				color = "FF431863",
				targets = { soulFragmentsBar = { bar = true } },
				label = L["DemonHunterDevourerCheckboxVoidMetamorphosisReady"],
				tooltip = L["DemonHunterDevourerIndicatorVoidMetamorphosisReadyTooltip"],
				colorLabel = L["DemonHunterDevourerIndicatorVoidMetamorphosisReadyColor"],
			},
			{
				key = "collapsingStarReady",
				gate = "collapsingStar",
				color = "FF431863",
				targets = { soulFragmentsBar = { bar = true } },
				label = L["DemonHunterDevourerCheckboxCollapsingStarReady"],
				tooltip = L["DemonHunterDevourerIndicatorCollapsingStarReadyTooltip"],
				colorLabel = L["DemonHunterDevourerIndicatorCollapsingStarReadyColor"],
			},
			{
				key = "voidMetamorphosis",
				buff = "metamorphosis",
				gate = true,
				color = "FF431863",
				targets = { furyBar = { bar = true } },
				label = L["DemonHunterDevourerCheckboxVoidMetamorphosis"],
				tooltip = L["DemonHunterDevourerIndicatorVoidMetamorphosisTooltip"],
				colorLabel = L["DemonHunterDevourerIndicatorVoidMetamorphosisColor"],
			},
			{
				key = "voidRayReady",
				gate = "voidRay",
				color = "FF008B8B",
				targets = { furyBar = { bar = true } },
				label = L["DemonHunterDevourerCheckboxVoidRayReady"],
				tooltip = L["DemonHunterDevourerIndicatorVoidRayReadyTooltip"],
				colorLabel = L["DemonHunterDevourerIndicatorVoidRayReadyColor"],
			},
		},
		tickProfiles = DevourerTickProfiles,
		thresholdSnowflakes = devourerSnowflakes,
		secondary = {
			resourceType = "SoulFragments",
			name = L["ResourceSoulFragments"],
			tabLabel = L["TabSoulFragmentsCollapsingStar"],
			colorLabels = {
				header = L["DemonHunterDevourerHeaderSoulFragmentColors"],
				border = L["DemonHunterDevourerColorPickerSoulFragmentBorder"],
				background = L["DemonHunterDevourerColorPickerUnfilledSoulFragmentBackground"],
			},
			borderColor = "FF660088",
			colors = {
				{ key = "base", color = "FF9800FF" },
				{ key = "collapsingStar", color = "FF443FAD", label = L["ResourceCollapsingStar"] },
			},
			smooth = true,
			nodeLabels = { L["SoulFragments"] },
			maxNodes = 1,
			colorTarget = { key = "soulFragmentsBar", plainFill = true },
			descriptor = { minMaxMode = "resource" },
			configuration = {
				-- Soul Fragments normally, and Collapsing Star's stacks while its buff is up. Custom thresholds target either one.
				subTargets = {
					{ key = "soulFragments", resourceType = "SoulFragments", max = 50, decimals = 0, contextAttribute = "devourerCollapsingStarActive", activeWhen = false },
					{ key = "collapsingStar", resourceType = "CollapsingStar", max = 40, decimals = 0, contextAttribute = "devourerCollapsingStarActive", activeWhen = true },
				},
			},
		},
		descriptor = { secondaryTransitionOnFullAuraUpdate = "devourerTransitionAt" },
	},
})

-- Class sets whose bonuses the addon reacts to; Functions\Item.lua counts the equipped pieces of each.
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
