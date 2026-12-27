local _, TRB = ...
local L = TRB.Localization

-- Key the Midnight Season 2 set is registered under at the bottom of this file.
local midnightSeason2SetKey = "evoker_midnightSeason2"

-- Evoker (Mainline): Mana and Essence, with a Dragonrage bar for Devastation and an Ebon Might bar for Augmentation.

---@class TRB.Classes.Mainline.Evoker.DevastationSpells : TRB.Classes.SpecializationSpellsBase
---@field public dragonrage TRB.Classes.SpellBase
---@field public animosity TRB.Classes.SpellBase
---@field public fireBreath TRB.Classes.SpellBase
---@field public eternitySurge TRB.Classes.SpellBase
---@field public essenceBurst TRB.Classes.SpellBase

---Adds the Devastation abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Evoker.DevastationSpells
local function FillDevastationSpells(spells)
    spells.essenceBurst = TRB.Classes.SpellBase:New({
        id = 359618,
		isBuff = true,
		simpleBuff = "always",
		duration = 15,
		maxStacks = 2,
		-- Buttons the proc lights: Disintegrate (both ids) and Pyre.
		glowButtons = { [356995] = true, [369093] = true, [357211] = true }
    })
	
    -- Devastation Spec Talents
	spells.dragonrage = TRB.Classes.SpellBase:New({
		id = 375087,
		isTalent = true,
		isBuff = true,
		hasCooldown = true,
		cooldown = 120,
		duration = 18
	})
	spells.animosity = TRB.Classes.SpellBase:New({
		id = 375797,
		isTalent = true,
		durationMod = 5,
		durationPerCastMod = 0.75
	})
	spells.fireBreath = TRB.Classes.SpellBase:New({
		id = 382266,
		id2 = 357208,
		baseline = true
	})
	spells.eternitySurge = TRB.Classes.SpellBase:New({
		id = 382411,
		talentId = 359073,
		isTalent = true
	})
end

---Devastation's own bar text values.
---@return table[]
local function DevastationBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$essenceRegenTime", description = L["EvokerDevastationBarTextVariable_essenceRegenTime"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$dragonrageTime", timer = "dragonrage", description = L["EvokerDevastationBarTextVariable_dragonrageTime"], printInSettings = true, color = false },
		-- The button glow says the proc is up but carries no numbers; these render "??".
		{ variable = "$essenceBurstTime", timer = "essenceBurst", description = L["EvokerDevastationBarTextVariable_essenceBurstTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$essenceBurstStacks", stacks = "essenceBurst", description = L["EvokerDevastationBarTextVariable_essenceBurstStacks"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	}
end

---Gets built-in castbar channel tick profiles for Devastation, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function DevastationTickProfiles()
	return {
		-- Disintegrate
		[356995] = { mode = "fixedCount", baseDuration = 3.0, tickCount = 4, firstTickAtStart = true, chains = true },
	}
end

---Gets built-in castbar tick modifiers for Devastation (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
local function DevastationTickModifiers()
	return {
		-- Disintegrate
		[356995] = {
			-- Azure Celerity: ticks 25% more often over the same channel
			{ talentId = 1219723, bonusTicks = 1 },
		},
	}
end

---@class TRB.Classes.Mainline.Evoker.PreservationSpells : TRB.Classes.SpecializationSpellsBase
---@field public essenceBurst TRB.Classes.SpellBase
---@field public sparkOfInsight TRB.Classes.SpellBase
---@field public essenceWell TRB.Classes.SpellBase

---Adds the Preservation abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Evoker.PreservationSpells
local function FillPreservationSpells(spells)
    spells.essenceBurst = TRB.Classes.SpellBase:New({
        id = 369299,
        talentId = 369297,
		isBuff = true,
		simpleBuff = "always",
		duration = 15,
		maxStacks = 2,
		-- Buttons the proc lights: Disintegrate, Echo, and Emerald Blossom (both ids of each).
		glowButtons = { [356995] = true, [369093] = true, [364343] = true, [364446] = true, [355913] = true, [373766] = true }
    })
    -- A full Temporal Compression grants Essence Burst.
    spells.sparkOfInsight = TRB.Classes.SpellBase:New({
        id = 377099,
        isTalent = true
    })
    -- Flameshaper: Dream Breath and Fire Breath can generate Essence Burst.
    spells.essenceWell = TRB.Classes.SpellBase:New({
        id = 1265993,
        isTalent = true
    })
	
    --[[spells.eruption = TRB.Classes.SpellBase:New({
        id = 395160,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Essence,
        settingKey = "eruption",
    })]]

    -- Evoker Class Talents		
	
	-- Preservation Spec Talents
    
	-- Chronowarden
end

---Preservation's own bar text values.
---@return table[]
local function PreservationBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$essenceRegenTime", description = L["EvokerPreservationBarTextVariable_essenceRegenTime"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		-- The button glow says the proc is up but carries no numbers; these render "??".
		{ variable = "$essenceBurstTime", timer = "essenceBurst", description = L["EvokerPreservationBarTextVariable_essenceBurstTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$essenceBurstStacks", stacks = "essenceBurst", description = L["EvokerPreservationBarTextVariable_essenceBurstStacks"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	}
end

---Gets built-in castbar channel tick profiles for Preservation, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function PreservationTickProfiles()
	return {
		-- Disintegrate
		[356995] = { mode = "fixedCount", baseDuration = 3.0, tickCount = 4, firstTickAtStart = true, chains = true },
		-- Emerald Communion
		[370960] = { mode = "fixedCount", baseDuration = 5, tickCount = 6, firstTickAtStart = true },
	}
end

---@class TRB.Classes.Mainline.Evoker.AugmentationSpells : TRB.Classes.SpecializationSpellsBase
---@field public ebonMight TRB.Classes.SpellBase
---@field public essenceBurst TRB.Classes.SpellBase
---@field public anachronism TRB.Classes.SpellBase
---@field public divertedPower TRB.Classes.SpellBase

---Adds the Augmentation abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Evoker.AugmentationSpells
local function FillAugmentationSpells(spells)
    spells.essenceBurst = TRB.Classes.SpellBase:New({
        id = 392268,
        talentId = 396187,
		isBuff = true,
		simpleBuff = "always",
		duration = 15,
		maxStacks = 2,
		-- Buttons the proc lights: Eruption, its triggered copy, and its replacement.
		glowButtons = { [395160] = true, [438653] = true, [1259172] = true }
    })
    -- Prescience can grant Essence Burst.
    spells.anachronism = TRB.Classes.SpellBase:New({
        id = 407869,
        isTalent = true
    })
    -- Scalecommander: Bombardments can grant Essence Burst.
    spells.divertedPower = TRB.Classes.SpellBase:New({
        id = 441219,
        isTalent = true
    })

    spells.ebonMight = TRB.Classes.SpellBase:New({
        id = 395296,
        talentId = 395152,
        isBuff = true,
        isTalent = true
    })
	-- Chronowarden
end

---Augmentation's own bar text values.
---@return table[]
local function AugmentationBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$essenceRegenTime", description = L["EvokerAugmentationBarTextVariable_essenceRegenTime"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$ebonMightTime", timer = "ebonMight", description = L["EvokerAugmentationBarTextVariable_ebonMightTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		-- The button glow says the proc is up but carries no numbers; these render "??".
		{ variable = "$essenceBurstTime", timer = "essenceBurst", description = L["EvokerAugmentationBarTextVariable_essenceBurstTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$essenceBurstStacks", stacks = "essenceBurst", description = L["EvokerAugmentationBarTextVariable_essenceBurstStacks"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	}
end

---Gets built-in castbar channel tick profiles for Augmentation, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function AugmentationTickProfiles()
	return {
		-- Disintegrate
		[356995] = { mode = "fixedCount", baseDuration = 3.0, tickCount = 4, firstTickAtStart = true, chains = true },
	}
end

---@type TRB.Classes.AudioCueCounterSource
local essenceCounter = {
	id = "essence",
	label = L["EvokerAudioCueSourceEssence"],
	description = L["EvokerAudioCueSourceEssenceDescription"],
	sliderLabel = string.format(L["SecondaryThresholdValueTitle"], L["ResourceEssence"]),
	defaultName = L["EvokerAudioCueEssenceDefaultName"],
	min = 0,
	max = 6,
	step = 1,
	decimals = 0,
	compare = "atMost",
	requiresCombat = false,
	legacyIds = { "secondaryThreshold" },
	defaultCues = {
		{
			id = "secondaryThreshold",
			name = L["EssenceThresholdAudio"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 2,
		},
	},
}

---@type TRB.Templates.ArchetypeSecondary
local essence = {
	resourceType = "Essence",
	name = L["ResourceEssence"],
	colorLabels = {
		header = L["EvokerEssenceColorsHeader"],
		sameColor = L["EvokerEssenceCheckboxUseHighestForAll"],
		sameColorTooltip = L["EvokerEssenceCheckboxUseHighestForAllTooltip"],
		border = L["EvokerColorPickerEssenceBorderHeader"],
		background = L["EvokerEssenceColorPickerBackground"],
	},
	borderColor = "FF246759",
	colors = {
		{ key = "base", color = "FF33937F" },
		{ key = "penultimate", label = L["EvokerEssenceColorPickerPenultimate"] },
		{ key = "final", label = L["EvokerEssenceColorPickerFinal"] },
		{ key = "regenerating" },
	},
	nodeLabels = { L["Essence1"], L["Essence2"], L["Essence3"], L["Essence4"], L["Essence5"], L["Essence6"] },
	maxNodes = 6,
	powerType = Enum.PowerType.Essence,
	colorTarget = "essences",
	variable = "essence",
	aliases = { "comboPoints" },
	labels = { value = L["EvokerPreservationBarTextVariable_essence"], max = L["EvokerPreservationBarTextVariable_essenceMax"] },
	audioCueSource = essenceCounter,
}

---@type TRB.Templates.SpecAudioCues
local essenceBurstCue = {
	builtIns = {
		{
			id = "essenceBurst",
			label = L["EvokerEssenceBurst"],
			trigger = L["EvokerAudioTriggerEssenceBurst"],
			tooltip = L["EvokerAudioCheckboxEssenceBurstTooltip"],
		},
	},
}

TRB.Templates.Classes:DefineClass("evoker", {
	devastation = {
		archetype = "mana",
		spells = FillDevastationSpells,
		icons = { "dragonrage" },
		castingLabel = "",
		buffs = { "essenceBurst" },
		barTextValues = DevastationBarTextValues,
		indicators = {
			{
				key = "dragonrageEnd",
				buff = "dragonrage",
				color = "FFFF0000",
				targets = { manaBar = { bar = true } },
				label = L["EvokerDevastationColorPickerDragonrageEnd"],
				tooltip = L["EvokerDevastationIndicatorDragonrageEndTooltip"],
				colorLabel = L["EvokerDevastationIndicatorDragonrageEndColor"],
				endOf = {
					key = "dragonrage",
					sectionHeader = L["EvokerDevastationEndOfDragonrageConfigurationHeader"],
					gcdRadioLabel = L["EvokerDevastationCheckboxDragonrageGcds"],
					gcdSliderLabel = L["EvokerDevastationDragonrageGcds"],
					timeRadioLabel = L["EvokerDevastationCheckboxDragonrageTime"],
					timeSliderLabel = L["EvokerDevastationDragonrageTime"],
				},
			},
			{
				key = "dragonrage",
				buff = "dragonrage",
				color = "FFFF6B00",
				targets = { manaBar = { bar = true } },
				label = L["EvokerDevastationColorPickerDragonrage"],
				tooltip = L["EvokerDevastationIndicatorDragonrageTooltip"],
				colorLabel = L["EvokerDevastationIndicatorDragonrageColor"],
			},
			{
				key = "essenceBurst",
				buff = "essenceBurst",
				gate = true,
				color = "FFFCE58E",
				targets = { manaBar = { border = true } },
				label = L["EvokerEssenceBurst"],
				tooltip = L["EvokerDevastationIndicatorEssenceBurstTooltip"],
				colorLabel = L["EvokerDevastationIndicatorEssenceBurstColor"],
			},
		},
		tickProfiles = DevastationTickProfiles,
		tickModifiers = DevastationTickModifiers,
		secondary = essence,
		bars = {
			{
				key = "dragonrage",
				frameName = "TwintopResourceBarFrame_Dragonrage",
				maxNodes = 1,
				resourceType = "Dragonrage",
				colorTarget = "dragonrageBar",
				smooth = true,
				startsHidden = true,
				anchors = { { label = L["DragonrageBar"], frame = "DragonrageBar" } },
			},
		},
		audioCues = essenceBurstCue,
	},
	preservation = {
		archetype = "mana",
		spells = FillPreservationSpells,
		buffs = { "essenceBurst" },
		barTextValues = PreservationBarTextValues,
		indicators = {
			{
				key = "innervate",
				gate = false,
				color = "FF00FF00",
				targets = { manaBar = { bar = true } },
				label = L["EvokerPreservationCheckboxInnervate"],
				tooltip = L["EvokerPreservationIndicatorInnervateTooltip"],
				colorLabel = L["EvokerPreservationIndicatorInnervateColor"],
			},
			{
				key = "essenceBurst",
				buff = "essenceBurst",
				gate = { "essenceBurst", "sparkOfInsight", "essenceWell", { setBonus = midnightSeason2SetKey, pieces = 4 } },
				color = "FFFCE58E",
				targets = { manaBar = { border = true } },
				label = L["EvokerEssenceBurst"],
				tooltip = L["EvokerPreservationIndicatorEssenceBurstTooltip"],
				colorLabel = L["EvokerPreservationIndicatorEssenceBurstColor"],
			},
		},
		tickProfiles = PreservationTickProfiles,
		secondary = essence,
		audioCues = essenceBurstCue,
	},
	augmentation = {
		archetype = "mana",
		spells = FillAugmentationSpells,
		icons = { "ebonMight" },
		castingLabel = "",
		buffs = { "ebonMight", "essenceBurst" },
		barTextValues = AugmentationBarTextValues,
		indicators = {
			{
				key = "ebonMight",
				buff = "ebonMight",
				color = "FFFF9900",
				targets = { manaBar = { bar = true } },
				startsOff = true,
				label = L["EvokerAugmentationCheckboxEbonMight"],
				tooltip = L["EvokerAugmentationIndicatorEbonMightTooltip"],
				colorLabel = L["EvokerAugmentationIndicatorEbonMightColor"],
				cdm = TRB.Data.constants.cdmDependency.REQUIRED,
			},
			{
				key = "essenceBurst",
				buff = "essenceBurst",
				gate = { "essenceBurst", "anachronism", "divertedPower" },
				color = "FFFCE58E",
				targets = { manaBar = { border = true } },
				label = L["EvokerEssenceBurst"],
				tooltip = L["EvokerAugmentationIndicatorEssenceBurstTooltip"],
				colorLabel = L["EvokerAugmentationIndicatorEssenceBurstColor"],
			},
		},
		tickProfiles = AugmentationTickProfiles,
		secondary = essence,
		bars = {
			{
				key = "ebonMight",
				frameName = "TwintopResourceBarFrame_EbonMight",
				maxNodes = 1,
				resourceType = "EbonMight",
				colorTarget = "ebonMight",
				smooth = true,
				sharesTextures = true,
				anchors = { { label = L["EbonMightBar"], frame = "EbonMightBar" } },
			},
		},
		audioCues = essenceBurstCue,
	},
})

TRB.Classes.SpecDescriptor:DeclareForClass("evoker", { empowerCastbar = true })

-- Class sets whose bonuses the addon reacts to; Functions\Item.lua counts the equipped pieces of each.
TRB.Data.itemSetRegistry = TRB.Data.itemSetRegistry or {}
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[midnightSeason2SetKey] = {
	headId = 271501,
	shoulderId = 271499,
	chestId = 271504,
	handId = 271502,
	legId = 271500,
}
