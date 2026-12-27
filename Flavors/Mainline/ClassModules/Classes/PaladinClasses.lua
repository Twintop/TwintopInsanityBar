local _, TRB = ...
local L = TRB.Localization

-- Key the Midnight Season 2 set is registered under at the bottom of this file.
local midnightSeason2SetKey = "paladin_midnightSeason2"

-- Paladin (Mainline): Mana and Holy Power.

TRB.Classes.Mainline.Paladin = TRB.Classes.Mainline.Paladin or {}

---@class TRB.Classes.Mainline.Paladin.HolySpells : TRB.Classes.SpecializationSpellsBase
---@field flashOfLight TRB.Classes.SpellBase
---@field infusionOfLight TRB.Classes.SpellBase
---@field layingDownArms TRB.Classes.SpellBase
---@field divinePurpose TRB.Classes.SpellBase
---@field divinePurposeAlt TRB.Classes.SpellBase
---@field aurora TRB.Classes.SpellBase
---@field shieldOfTheRighteous TRB.Classes.SpellBase
---@field holyLight TRB.Classes.SpellBase

---Adds the Holy abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Paladin.HolySpells
local function FillHolySpells(spells)
    spells.flashOfLight = TRB.Classes.SpellBase:New({
        id = 19750,
        baseline = true,
		resource = 1
    })

    -- The talent that makes Flash of Light instant.
    spells.infusionOfLight = TRB.Classes.SpellBase:New({
        id = 54149,
        talentId = 53576,
        isTalent = true
    })
    -- Lightsmith: an Armament fading grants Infusion of Light.
    spells.layingDownArms = TRB.Classes.SpellBase:New({
        id = 432866,
        isTalent = true
    })

    spells.divinePurpose = TRB.Classes.SpellBase:New({
        id = 223819,
        talentId = 223817,
        spellId = 223819, -- Id of the buff this spec's talent grants
        isBuff = true,
        duration = 12
    })
    -- Divine Purpose's other class talent node; either one grants the proc.
    spells.divinePurposeAlt = TRB.Classes.SpellBase:New({
        id = 408459,
        isTalent = true
    })
    -- Herald of the Sun: Holy Prism and Divine Toll grant Divine Purpose.
    spells.aurora = TRB.Classes.SpellBase:New({
        id = 439760,
        isTalent = true
    })

	-- Every spec has it, and only Divine Purpose makes it free, so its Holy Power cost tells when the proc is up.
	spells.shieldOfTheRighteous = TRB.Classes.SpellBase:New({
		id = 53600,
		baseline = true
	})

	spells.holyLight = TRB.Classes.SpellBase:New({
		id = 82326,
		resource = 1
	})
end

---Holy's own bar text values.
---@return table[]
local function HolyBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$castingHolyPower", description = L["PaladinHolyBarTextVariable_castingHolyPower"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$holyPowerPlusCasting", description = L["PaladinHolyBarTextVariable_holyPowerPlusCasting"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsPlusCasting", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$divinePurposeTime", timer = "divinePurpose", description = L["PaladinBarTextVariable_divinePurposeTime"], printInSettings = true, color = false },
	}
end

---@class TRB.Classes.Mainline.Paladin.ProtectionSpells : TRB.Classes.SpecializationSpellsBase
---@field infusionOfLight TRB.Classes.SpellBase
---@field flashOfLight TRB.Classes.SpellBase
---@field divinePurpose TRB.Classes.SpellBase
---@field divinePurposeAlt TRB.Classes.SpellBase
---@field shieldOfTheRighteous TRB.Classes.SpellBase

---Adds the Protection abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Paladin.ProtectionSpells
local function FillProtectionSpells(spells)
	spells.flashOfLight = TRB.Classes.SpellBase:New({
		id = 19750,
		baseline = true
	})
	-- The talent that makes Flash of Light instant.
	spells.infusionOfLight = TRB.Classes.SpellBase:New({
		id = 54149,
		talentId = 53576,
		isTalent = true
	})

	spells.divinePurpose = TRB.Classes.SpellBase:New({
		id = 223819,
		talentId = 223817,
		spellId = 223819, -- Id of the buff this spec's talent grants
		isBuff = true,
		duration = 12
	})
	-- Divine Purpose's other class talent node; either one grants the proc.
	spells.divinePurposeAlt = TRB.Classes.SpellBase:New({
		id = 408459,
		isTalent = true
	})

	-- Every spec has it, and only Divine Purpose makes it free, so its Holy Power cost tells when the proc is up.
	spells.shieldOfTheRighteous = TRB.Classes.SpellBase:New({
		id = 53600,
		baseline = true
	})
end

---Protection's own bar text values.
---@return table[]
local function ProtectionBarTextValues()
	return {
		{ variable = "$divinePurposeTime", timer = "divinePurpose", description = L["PaladinBarTextVariable_divinePurposeTime"], printInSettings = true, color = false },
	}
end

---@class TRB.Classes.Mainline.Paladin.RetributionSpells : TRB.Classes.SpecializationSpellsBase
---@field divinePurpose TRB.Classes.SpellBase
---@field divinePurposeAlt TRB.Classes.SpellBase
---@field aurora TRB.Classes.SpellBase
---@field shieldOfTheRighteous TRB.Classes.SpellBase
---@field executionSentence TRB.Classes.SpellBase
---@field judgeJuryAndExecutioner TRB.Classes.SpellBase
---@field avengingWrath TRB.Classes.SpellBase
---@field radiantGlory TRB.Classes.SpellBase
---@field divineWrath TRB.Classes.SpellBase
---@field wakeOfAshes TRB.Classes.SpellBase

---Adds the Retribution abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Paladin.RetributionSpells
local function FillRetributionSpells(spells)
    spells.divinePurpose = TRB.Classes.SpellBase:New({
        id = 223819,
        talentId = 408459,
        spellId = 408458, -- Id of the buff this spec's talent grants
        isBuff = true,
        duration = 12
    })
    -- Divine Purpose's other class talent node; either one grants the proc.
    spells.divinePurposeAlt = TRB.Classes.SpellBase:New({
        id = 223817,
        isTalent = true
    })
    -- Herald of the Sun: Wake of Ashes grants Divine Purpose.
    spells.aurora = TRB.Classes.SpellBase:New({
        id = 439760,
        isTalent = true
    })

	-- Every spec has it, and only Divine Purpose makes it free, so its Holy Power cost tells when the proc is up.
	spells.shieldOfTheRighteous = TRB.Classes.SpellBase:New({
		id = 53600,
		baseline = true
	})

    spells.executionSentence = TRB.Classes.SpellBase:New({
        id = 343527,
        isTalent = true,
        duration = 10
    })

    spells.judgeJuryAndExecutioner = TRB.Classes.SpellBase:New({
        id = 1253174,
        talentId = 406157,
        isTalent = true,
        duration = 15,
        spenderCost = 3 -- Every Retribution Holy Power spender costs 3
    })

    spells.avengingWrath = TRB.Classes.SpellBase:New({
        id = 31884,
        isTalent = true,
        duration = 20
    })

    spells.radiantGlory = TRB.Classes.SpellBase:New({
        id = 458359,
        isTalent = true,
        duration = 8 -- The Avenging Wrath Wake of Ashes grants
    })

    spells.divineWrath = TRB.Classes.SpellBase:New({
        id = 406872,
        isTalent = true,
        durationPerRank = { 3, 4 } -- Seconds added to either Avenging Wrath, by talent rank
    })

    spells.wakeOfAshes = TRB.Classes.SpellBase:New({
        id = 255937,
        isTalent = true
    })
end

---Retribution's own bar text values.
---@return table[]
local function RetributionBarTextValues()
	return {
		{ variable = "$divinePurposeTime", timer = "divinePurpose", description = L["PaladinBarTextVariable_divinePurposeTime"], printInSettings = true, color = false },
		{ variable = "$esTime", timer = "executionSentence", description = L["PaladinRetributionBarTextVariable_esTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
		{ variable = "$jjeTime", timer = "judgeJuryAndExecutioner", description = L["PaladinRetributionBarTextVariable_jjeTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
		{ variable = "$awTime", timer = "avengingWrath", description = L["PaladinRetributionBarTextVariable_awTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
	}
end

---@type TRB.Classes.AudioCueCounterSource
local holyPowerCounter = {
	id = "holyPower",
	label = L["PaladinAudioCueSourceHolyPower"],
	description = L["PaladinAudioCueSourceHolyPowerDescription"],
	sliderLabel = L["PaladinHolyPowerThresholdSliderTitle"],
	defaultName = L["PaladinAudioCueHolyPowerDefaultName"],
	min = 0,
	max = 5,
	step = 1,
	decimals = 0,
	compare = "atLeast",
	requiresCombat = true,
	legacyIds = { "holyPowerThreshold1", "holyPowerThreshold2", "holyPowerThreshold3" },
	defaultCues = {
		{
			id = "holyPowerThreshold1",
			name = L["PaladinAudioHolyPowerThreshold1"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 3,
		},
		{
			id = "holyPowerThreshold2",
			name = L["PaladinAudioHolyPowerThreshold2"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 4,
		},
		{
			id = "holyPowerThreshold3",
			name = L["PaladinAudioHolyPowerThreshold3"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 5,
		},
	},
}

---Declares the Holy Power bar.
---@param ownColor TRB.Templates.BarColor? # a color only this spec has
---@return TRB.Templates.ArchetypeSecondary
local function HolyPower(ownColor)
	return {
		resourceType = "HolyPower",
		name = L["ResourceHolyPower"],
		colorLabels = {
			header = L["PaladinHolyPowerColorsHeader"],
			sameColor = L["PaladinHolyPowerCheckboxUseHighestForAll"],
			sameColorTooltip = L["PaladinHolyPowerCheckboxUseHighestForAllTooltip"],
			border = L["PaladinColorPickerHolyPowerBorderHeader"],
			background = L["PaladinHolyPowerColorPickerBackground"],
		},
		borderColor = "FFAF9942",
		colors = {
			{ key = "base", color = "FFFCE58E", label = L["PaladinHolyPowerColorPickerBase"] },
			{ key = "second", color = "FFFCE58E", label = L["PaladinHolyPowerColorPickerSecond"] },
			{ key = "third", color = "FFFFC800", label = L["PaladinHolyPowerColorPickerThird"] },
			{ key = "penultimate", label = L["PaladinHolyPowerColorPickerPenultimate"] },
			{ key = "final", label = L["PaladinHolyPowerColorPickerFinal"] },
			ownColor,
		},
		nodeLabels = { L["HolyPower1"], L["HolyPower2"], L["HolyPower3"], L["HolyPower4"], L["HolyPower5"] },
		maxNodes = 5,
		powerType = Enum.PowerType.HolyPower,
		colorTarget = "holyPowerBar",
		variable = "holyPower",
		aliases = { "comboPoints" },
		labels = { value = L["PaladinHolyBarTextVariable_holyPower"], max = L["PaladinHolyBarTextVariable_holyPowerMax"] },
		audioCueSource = holyPowerCounter,
	}
end

---@type TRB.Classes.AudioCueBuiltIn
local divinePurposeCue = {
	id = "divinePurpose",
	label = L["PaladinAudioDivinePurpose"],
	trigger = L["PaladinAudioTriggerDivinePurpose"],
	tooltip = L["PaladinAudioCheckboxDivinePurposeTooltip"],
}

-- What may put Avenging Wrath up, for its audio cue and its color indicator.
TRB.Classes.Mainline.Paladin.AvengingWrathSourceOptions = {
	{ value = "cast", label = L["PaladinRetributionAvengingWrathSourceCast"] },
	{ value = "radiantGlory", label = L["PaladinRetributionAvengingWrathSourceRadiantGlory"] },
	{ value = "both", label = L["PaladinRetributionAvengingWrathSourceBoth"] },
}

---@type TRB.Templates.SpecIndicator
local divinePurposeIndicator = {
	key = "divinePurpose",
	buff = "divinePurpose",
	gate = { "divinePurpose", "divinePurposeAlt", "aurora" },
	color = "FF44FF44",
	targets = { holyPowerBar = { background = true, border = true } },
	label = L["PaladinIndicatorDivinePurpose"],
	tooltip = L["PaladinIndicatorDivinePurposeTooltip"],
	colorLabel = L["PaladinIndicatorDivinePurposeColor"],
}

TRB.Templates.Classes:DefineClass("paladin", {
	holy = {
		archetype = "mana",
		spells = FillHolySpells,
		icons = { "flashOfLight", "holyLight" },
		buffs = { "divinePurpose" },
		barTextValues = HolyBarTextValues,
		indicators = {
			{
				key = "infusionOfLight",
				gate = { "infusionOfLight", "layingDownArms", { setBonus = midnightSeason2SetKey, pieces = 4 } },
				color = "FFFCE58E",
				targets = { manaBar = { border = true } },
				label = L["PaladinHolyInfusionOfLight"],
				tooltip = L["PaladinHolyIndicatorInfusionOfLightTooltip"],
				colorLabel = L["PaladinHolyIndicatorInfusionOfLightColor"],
			},
			divinePurposeIndicator,
		},
		secondary = HolyPower({ key = "casting" }),
		audioCues = {
			builtIns = {
				{
					id = "infusionOfLight",
					label = L["PaladinHolyInfusionOfLight"],
					trigger = L["PaladinHolyAudioTriggerInfusionOfLight"],
					tooltip = L["PaladinHolyAudioCheckboxInfusionOfLightTooltip"],
				},
				divinePurposeCue,
			},
		},
	},
	protection = {
		archetype = "mana",
		spells = FillProtectionSpells,
		buffs = { "divinePurpose" },
		barTextValues = ProtectionBarTextValues,
		indicators = {
			{
				key = "infusionOfLight",
				gate = "infusionOfLight",
				color = "FFFCE58E",
				targets = { manaBar = { border = true } },
				label = L["PaladinProtectionCheckboxInfusionOfLight"],
				tooltip = L["PaladinProtectionIndicatorInfusionOfLightTooltip"],
				colorLabel = L["PaladinProtectionIndicatorInfusionOfLightColor"],
			},
			{
				key = "divinePurpose",
				buff = "divinePurpose",
				gate = { "divinePurpose", "divinePurposeAlt" },
				color = "FF44FF44",
				targets = { holyPowerBar = { background = true, border = true } },
				label = L["PaladinIndicatorDivinePurpose"],
				tooltip = L["PaladinIndicatorDivinePurposeTooltip"],
				colorLabel = L["PaladinIndicatorDivinePurposeColor"],
			},
		},
		secondary = HolyPower(),
		audioCues = { builtIns = { divinePurposeCue } },
	},
	retribution = {
		archetype = "mana",
		spells = FillRetributionSpells,
		icons = {
			{ spell = "executionSentence", names = { "es", "executionSentence" } },
			{ spell = "judgeJuryAndExecutioner", names = { "jje", "judgeJuryAndExecutioner" } },
			{ spell = "avengingWrath", names = { "aw", "avengingWrath" } },
		},
		buffs = { "divinePurpose", "executionSentence", "judgeJuryAndExecutioner", "avengingWrath" },
		barTextValues = RetributionBarTextValues,
		indicators = {
			{
				key = "avengingWrathEnd",
				buff = "avengingWrath",
				gate = { "avengingWrath", "radiantGlory" },
				color = "FFFF0000",
				targets = { holyPowerBar = { border = true } },
				label = L["PaladinRetributionIndicatorAvengingWrathEnd"],
				tooltip = L["PaladinRetributionIndicatorAvengingWrathEndTooltip"],
				colorLabel = L["PaladinRetributionIndicatorAvengingWrathEndColor"],
				endOf = {
					key = "avengingWrath",
					sectionHeader = L["PaladinRetributionHeaderEndOfAvengingWrathConfiguration"],
					gcdRadioLabel = L["PaladinRetributionCheckboxAvengingWrathGcds"],
					gcdSliderLabel = L["PaladinRetributionAvengingWrathGcds"],
					timeRadioLabel = L["PaladinRetributionCheckboxAvengingWrathTime"],
					timeSliderLabel = L["PaladinRetributionAvengingWrathTime"],
				},
			},
			divinePurposeIndicator,
			{
				key = "executionSentence",
				buff = "executionSentence",
				color = "FFFFFFFF",
				targets = { holyPowerBar = { border = true } },
				label = L["PaladinRetributionIndicatorExecutionSentence"],
				tooltip = L["PaladinRetributionIndicatorExecutionSentenceTooltip"],
				colorLabel = L["PaladinRetributionIndicatorExecutionSentenceColor"],
			},
			{
				key = "avengingWrath",
				buff = "avengingWrath",
				gate = { "avengingWrath", "radiantGlory" },
				color = "FFFFD700",
				targets = { holyPowerBar = { border = true } },
				label = L["PaladinRetributionIndicatorAvengingWrath"],
				tooltip = L["PaladinRetributionIndicatorAvengingWrathTooltip"],
				colorLabel = L["PaladinRetributionIndicatorAvengingWrathColor"],
			},
		},
		secondary = HolyPower({
			key = "refunding",
			color = "FF33CC33",
			label = L["PaladinRetributionHolyPowerColorPickerRefunding"],
			checkbox = {
				key = "enabled",
				inColor = true,
				default = true,
				label = L["PaladinRetributionHolyPowerRefundingOverlayCheckbox"],
				tooltip = L["PaladinRetributionHolyPowerRefundingOverlayCheckboxTooltip"],
			},
		}),
		audioCues = {
			builtIns = {
				divinePurposeCue,
				{
					id = "avengingWrath",
					label = L["PaladinRetributionAudioAvengingWrath"],
					trigger = L["PaladinRetributionAudioTriggerAvengingWrath"],
					tooltip = L["PaladinRetributionAudioCheckboxAvengingWrathTooltip"],
					config = {
						{
							key = "source",
							control = "dropdown",
							label = L["PaladinRetributionAvengingWrathSource"],
							options = TRB.Classes.Mainline.Paladin.AvengingWrathSourceOptions,
							default = "both",
						},
					},
				},
			},
		},
	},
})

-- Class sets whose bonuses the addon reacts to; Functions\Item.lua counts the equipped pieces of each.
TRB.Data.itemSetRegistry = TRB.Data.itemSetRegistry or {}
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[midnightSeason2SetKey] = {
	headId = 271465,
	shoulderId = 271463,
	chestId = 271468,
	handId = 271466,
	legId = 271464,
}
