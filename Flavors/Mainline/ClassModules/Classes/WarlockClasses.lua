local _, TRB = ...
local L = TRB.Localization

-- Warlock (Mainline): Mana and Soul Shards, which Destruction counts in tenths.

---@class TRB.Classes.Mainline.Warlock.AfflictionSpells : TRB.Classes.SpecializationSpellsBase
---@field public seedOfCorruption TRB.Classes.SpellBase
---@field public unstableAffliction TRB.Classes.SpellBase
---@field public darkHarvest TRB.Classes.SpellBase
---@field public shadowOfDeath TRB.Classes.SpellBase
---@field public shardInstability TRB.Classes.SpellBase
---@field public seedsOfTheirDemise TRB.Classes.SpellBase

---Adds the Affliction abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Warlock.AfflictionSpells
local function FillAfflictionSpells(spells)
    spells.seedOfCorruption = TRB.Classes.SpellBase:New({
        id = 27243,
        baseline = true,
        resource = -1
    })
    spells.unstableAffliction = TRB.Classes.SpellBase:New({
        id = 1259790,
        isTalent = true,
        resource = -1
    })
    spells.darkHarvest = TRB.Classes.SpellBase:New({
        id = 1257052,
        isTalent = true
    })
    spells.shadowOfDeath = TRB.Classes.SpellBase:New({
        id = 449638,
        isTalent = true,
        resource = 1
    })
    spells.shardInstability = TRB.Classes.SpellBase:New({
        id = 1260264,
        isTalent = true,
        buffId = 1260269,
        maxStacks = 3,
        simpleBuff = "always"
    })
    -- Hellcaller: Blackened Soul damage can grant Shard Instability.
    spells.seedsOfTheirDemise = TRB.Classes.SpellBase:New({
        id = 440055,
        isTalent = true
    })
end

---Affliction's own bar text values.
---@return table[]
local function AfflictionBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$castingShards", description = L["WarlockDestructionBarTextVariable_castingFragments"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$castingFragments", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$castingSoulShards", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$soulShardsPlusCasting", description = L["WarlockAfflictionBarTextVariable_soulShardsPlusCasting"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsPlusCasting", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		-- The Unstable Affliction glow says the proc is up but carries no numbers; these render "??".
		{ variable = "$shardInstabilityTime", timer = "shardInstability", description = L["WarlockAfflictionBarTextVariable_shardInstabilityTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$shardInstabilityStacks", stacks = "shardInstability", description = L["WarlockAfflictionBarTextVariable_shardInstabilityStacks"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$shardInstabilityMaxStacks", description = L["WarlockAfflictionBarTextVariable_shardInstabilityMaxStacks"], printInSettings = true, color = false },
	}
end

---Gets built-in castbar channel tick profiles for Affliction, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function AfflictionTickProfiles()
	return {
		-- Health Funnel
		[755] = { mode = "fixedCount", baseDuration = 5, tickCount = 5 },
        -- Drain Soul
        [198590] = { mode = "pandemic", baseDuration = 5, tickCount = 5, chains = true },
		-- Drain Life
		[234153] = { mode = "pandemic", baseDuration = 5, tickCount = 5, chains = true },
        -- Dark Harvest
		[1257052] = { mode = "fixedCount", baseDuration = 3, tickCount = 4, firstTickAtStart = true },
        -- Malefic Grasp
        [1261153] = { mode = "pandemic", baseDuration = 4, tickCount = 4, chains = true },
    }
end

---@class TRB.Classes.Mainline.Warlock.DemonologySpells : TRB.Classes.SpecializationSpellsBase
---@field public shadowBolt TRB.Classes.SpellBase
---@field public demonbolt TRB.Classes.SpellBase
---@field public infernalBolt TRB.Classes.SpellBase
---@field public ruination TRB.Classes.SpellBase
---@field public handOfGuldan TRB.Classes.SpellBase
---@field public shadowOfDeath TRB.Classes.SpellBase
---@field public summonFelguard TRB.Classes.SpellBase
---@field public summonDemonicTyrant TRB.Classes.SpellBase
---@field public callDreadstalkers TRB.Classes.SpellBase
---@field public demonicCalling TRB.Classes.SpellBase
---@field public dominionOfArgus TRB.Classes.SpellBase
---@field public dominionOfArgus2 TRB.Classes.SpellBase
---@field public dominionOfArgus3 TRB.Classes.SpellBase
---@field public demonicCore TRB.Classes.SpellBase
---@field public diabolicRitual TRB.Classes.SpellBase
---@field public demonicArt TRB.Classes.SpellBase
---@field public secretsOfTheCoven TRB.Classes.SpellBase

---Adds the Demonology abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Warlock.DemonologySpells
local function FillDemonologySpells(spells)
    spells.shadowBolt = TRB.Classes.SpellBase:New({
        id = 686,
        baseline = true,
        resource = 1
    })
    spells.demonbolt = TRB.Classes.SpellBase:New({
        id = 264178,
        baseline = true,
        resource = 2
    })
    spells.infernalBolt = TRB.Classes.SpellBase:New({
        id = 434506,
        isTalent = true,
        resource = 3,
        duration = 20
    })
    spells.ruination = TRB.Classes.SpellBase:New({
        id = 434635,
        talentId = 428522,
        isTalent = true,
        duration = 20
    })
    spells.handOfGuldan = TRB.Classes.SpellBase:New({
        id = 105174,
        baseline = true,
        resource = -3
    })
    spells.shadowOfDeath = TRB.Classes.SpellBase:New({
        id = 449638,
        isTalent = true,
        resource = 3
    })
    spells.summonFelguard = TRB.Classes.SpellBase:New({
        id = 30146,
        baseline = true,
        resource = -1
    })
    spells.summonDemonicTyrant = TRB.Classes.SpellBase:New({
        id = 265187
    })
    spells.callDreadstalkers = TRB.Classes.SpellBase:New({
        id = 104316,
        isTalent = true,
        resource = -2
    })
    spells.demonicCalling = TRB.Classes.SpellBase:New({
        id = 1276947,
        isTalent = true,
        resourceMod = 1
    })
    --1/4 ranks
    spells.dominionOfArgus = TRB.Classes.SpellBase:New({
        id = 1276166,
        talentId = 1276163,
        isTalent = true,
        duration = 15,
        durationMod = 5,
        resourceMod = 1
    })
    --2/4 and 3/4 ranks
    spells.dominionOfArgus2 = TRB.Classes.SpellBase:New({
        id = 1276166,
        talentId = 1276190,
        isTalent = true,
        duration = 15,
        durationMod = 5,
        resourceMod = 1
    })
    --4/4 ranks
    spells.dominionOfArgus3 = TRB.Classes.SpellBase:New({
        id = 1276166,
        talentId = 1276222,
        isTalent = true,
        duration = 15,
        durationMod = 5,
        resourceMod = 1
    })
    spells.demonicCore = TRB.Classes.SpellBase:New({
        id = 264173,
        duration = 20,
        maxStacks = 4,
        simpleBuff = "always"
    })
    -- One buff per demon (Overlord, Mother of Chaos, Pit Lord); the Cooldown Manager shows all three as one entry.
    spells.diabolicRitual = TRB.Classes.SpellBase:New({
        id = 428514,
        isTalent = true,
        buffIds = { 431944, 432815, 432816 }
    })
    -- Diabolist: Mother of Chaos turns the next Shadow Bolt into Infernal Bolt.
    spells.secretsOfTheCoven = TRB.Classes.SpellBase:New({
        id = 428518,
        isTalent = true
    })
    spells.demonicArt = TRB.Classes.SpellBase:New({
        id = 428524,
        buffIds = { 428524, 432794, 432795 }
    })
end

---Demonology's own bar text values.
---@return table[]
local function DemonologyBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$castingShards", description = L["WarlockDestructionBarTextVariable_castingFragments"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$castingFragments", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$castingSoulShards", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$soulShardsPlusCasting", description = L["WarlockDemonologyBarTextVariable_soulShardsPlusCasting"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsPlusCasting", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		-- The Demonbolt glow stays lit unchanged as stacks come and go; these render "??" without it.
		{ variable = "$demonicCoreTime", timer = "demonicCore", description = L["WarlockDemonologyBarTextVariable_demonicCoreTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$demonicCoreStacks", stacks = "demonicCore", description = L["WarlockDemonologyBarTextVariable_demonicCoreStacks"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$demonicCoreMaxStacks", description = L["WarlockDemonologyBarTextVariable_demonicCoreMaxStacks"], printInSettings = true, color = false },
		{ variable = "$doaTime", timer = "dominionOfArgus", description = L["WarlockDemonologyBarTextVariable_doaTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
		{ variable = "$infernalBoltTime", timer = "infernalBolt", description = L["WarlockDemonologyBarTextVariable_infernalBoltTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
		{ variable = "$ruinationTime", timer = "ruination", description = L["WarlockDemonologyBarTextVariable_ruinationTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
		{ variable = "$demonicArtTime", description = L["WarlockDemonologyBarTextVariable_demonicArtTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$diabolicRitualTime", description = L["WarlockDemonologyBarTextVariable_diabolicRitualTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	}
end

---Gets built-in castbar channel tick profiles for Demonology, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function DemonologyTickProfiles()
	return {
		-- Health Funnel
		[755] = { mode = "fixedCount", baseDuration = 5, tickCount = 5 },
		-- Drain Life
		[234153] = { mode = "pandemic", baseDuration = 5, tickCount = 5, chains = true },
    }
end

---@class TRB.Classes.Mainline.Warlock.DestructionSpells : TRB.Classes.SpecializationSpellsBase
---@field public incinerate TRB.Classes.SpellBase
---@field public diabolicEmbers TRB.Classes.SpellBase
---@field public soulFire TRB.Classes.SpellBase
---@field public infernalBolt TRB.Classes.SpellBase
---@field public chaosBolt TRB.Classes.SpellBase
---@field public ruination TRB.Classes.SpellBase
---@field public secretsOfTheCoven TRB.Classes.SpellBase

---Adds the Destruction abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Warlock.DestructionSpells
local function FillDestructionSpells(spells)
    spells.incinerate = TRB.Classes.SpellBase:New({
        id = 29722,
        baseline = true,
        resource = 2
    })
    spells.diabolicEmbers = TRB.Classes.SpellBase:New({
        id = 387173,
        isTalent = true,
        resourceMod = 2
    })
    spells.soulFire = TRB.Classes.SpellBase:New({
        id = 6353,
        isTalent = true,
        resource = 10
    })
    spells.infernalBolt = TRB.Classes.SpellBase:New({
        id = 434506,
        isTalent = true,
        resource = 20,
        duration = 20
    })
    spells.chaosBolt = TRB.Classes.SpellBase:New({
        id = 116858,
        baseline = true,
        resource = -20
    })
    spells.ruination = TRB.Classes.SpellBase:New({
        id = 434635,
        talentId = 428522,
        isTalent = true,
        duration = 20
    })
    -- Diabolist: Mother of Chaos turns the next Incinerate into Infernal Bolt.
    spells.secretsOfTheCoven = TRB.Classes.SpellBase:New({
        id = 428518,
        isTalent = true
    })
end

---Destruction's own bar text values.
---@return table[]
local function DestructionBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$castingFragments", description = L["WarlockDestructionBarTextVariable_castingFragments"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$castingShards", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$castingSoulShards", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceTotal", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$soulShardsPlusCasting", description = L["WarlockDestructionBarTextVariable_soulShardsPlusCasting"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsPlusCasting", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$infernalBoltTime", timer = "infernalBolt", description = L["WarlockDestructionBarTextVariable_infernalBoltTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
		{ variable = "$ruinationTime", timer = "ruination", description = L["WarlockDestructionBarTextVariable_ruinationTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
	}
end

---Gets built-in castbar channel tick profiles for Destruction, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function DestructionTickProfiles()
	return {
		-- Health Funnel
		[755] = { mode = "fixedCount", baseDuration = 5, tickCount = 5 },
        -- Channel Demonfire
		[196447] = { mode = "fixedCount", baseDuration = 3, tickCount = 15 },
		-- Drain Life
		[234153] = { mode = "pandemic", baseDuration = 5, tickCount = 5, chains = true },
    }
end

---Gets built-in castbar tick modifiers for Discipline (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
local function DestructionTickModifiers()
	return {
		-- Channel Demonfire
		[196447] = {
			-- Raging Demonfirre: +2 bolt while talented
			{ talentId = 387166, bonusTicks = 2 },
		},
	}
end

---The Soul Shards counter, seeded with cues at 3 and 5, both off.
---@param decimals integer # 1 for a spec that counts them in tenths, else 0
---@return TRB.Classes.AudioCueCounterSource
local function SoulShardCounter(decimals)
	return {
		id = "soulShards",
		label = L["WarlockAudioCueSourceSoulShards"],
		description = L["WarlockAudioCueSourceSoulShardsDescription"],
		sliderLabel = L["WarlockSoulShardThresholdSliderTitle"],
		defaultName = L["WarlockAudioCueSoulShardDefaultName"],
		min = 0,
		max = 5,
		step = decimals > 0 and 0.1 or 1,
		decimals = decimals,
		compare = "atLeast",
		requiresCombat = true,
		legacyIds = { "soulShardThreshold1", "soulShardThreshold2" },
		defaultCues = {
			{
				id = "soulShardThreshold1",
				name = L["WarlockAudioSoulShardThreshold1"],
				enabled = false,
				sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
				soundName = L["LSMSoundBoxingArenaGong"],
				thresholdValue = 3,
			},
			{
				id = "soulShardThreshold2",
				name = L["WarlockAudioSoulShardThreshold2"],
				enabled = false,
				sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
				soundName = L["LSMSoundBoxingArenaGong"],
				thresholdValue = 5,
			},
		},
	}
end

---A spec's Soul Shards bar.
---@param decimals integer # 1 for a spec that counts them in tenths, else 0
---@param ownColor TRB.Templates.BarColor? # a color only this spec has
---@return TRB.Templates.ArchetypeSecondary
local function SoulShards(decimals, ownColor)
	return {
		resourceType = "SoulShards",
		name = L["ResourceSoulShards"],
		colorLabels = {
			header = L["WarlockSoulShardsColorsHeader"],
			sameColor = L["WarlockSoulShardsCheckboxUseHighestForAll"],
			sameColorTooltip = L["WarlockSoulShardsCheckboxUseHighestForAllTooltip"],
			border = L["WarlockColorPickerSoulShardsBorderHeader"],
			background = L["WarlockSoulShardsColorPickerBackground"],
		},
		borderColor = "FF4749B5",
		colors = {
			{ key = "base", color = "FF8788EE", label = L["WarlockSoulShardsColorPickerBase"] },
			{ key = "second", color = "FF8788EE", label = L["WarlockSoulShardsColorPickerSecond"] },
			{ key = "third", color = "FF9100D8", label = L["WarlockSoulShardsColorPickerThird"] },
			{ key = "penultimate", label = L["WarlockSoulShardsColorPickerPenultimate"] },
			{ key = "final", label = L["WarlockSoulShardsColorPickerFinal"] },
			{ key = "regenerating" },
			{ key = "casting" },
			{ key = "spending" },
			ownColor,
		},
		nodeLabels = { L["SoulShard1"], L["SoulShard2"], L["SoulShard3"], L["SoulShard4"], L["SoulShard5"] },
		maxNodes = 5,
		powerType = Enum.PowerType.SoulShards,
		colorTarget = "soulShardsBar",
		variable = "soulShards",
		aliases = { "comboPoints" },
		labels = { value = L["WarlockAfflictionBarTextVariable_soulShards"], max = L["WarlockAfflictionBarTextVariable_soulShardsMax"] },
		audioCueSource = SoulShardCounter(decimals),
		descriptor = { thresholdDecimals = decimals > 0 and decimals or nil },
	}
end

---@type TRB.Classes.AudioCueBuiltIn
local infernalBoltCue = {
	id = "infernalBolt",
	label = L["WarlockAudioInfernalBolt"],
	trigger = L["WarlockAudioTriggerInfernalBolt"],
	tooltip = L["WarlockAudioCheckboxInfernalBoltTooltip"],
}
---@type TRB.Classes.AudioCueBuiltIn
local ruinationCue = {
	id = "ruination",
	label = L["WarlockAudioRuination"],
	trigger = L["WarlockAudioTriggerRuination"],
	tooltip = L["WarlockAudioCheckboxRuinationTooltip"],
}

local dominionOfArgusRanks = { "dominionOfArgus", "dominionOfArgus2", "dominionOfArgus3" }

TRB.Templates.Classes:DefineClass("warlock", {
	affliction = {
		archetype = "mana",
		spells = FillAfflictionSpells,
		icons = { "seedOfCorruption", "unstableAffliction", "shadowOfDeath", "shardInstability" },
		buffs = { "shardInstability" },
		barTextValues = AfflictionBarTextValues,
		indicators = {
			{
				key = "shardInstability",
				buff = "shardInstability",
				gate = { "shardInstability", "seedsOfTheirDemise" },
				color = "FF67F100",
				targets = { soulShardsBar = { border = true } },
				label = L["WarlockAfflictionCheckboxShardInstability"],
				tooltip = L["WarlockAfflictionIndicatorShardInstabilityTooltip"],
				colorLabel = L["WarlockAfflictionIndicatorShardInstabilityColor"],
			},
		},
		tickProfiles = AfflictionTickProfiles,
		secondary = SoulShards(0),
	},
	demonology = {
		archetype = "mana",
		spells = FillDemonologySpells,
		icons = {
			"shadowBolt", "demonbolt", "infernalBolt", "ruination", "handOfGuldan", "shadowOfDeath", "summonFelguard",
			"callDreadstalkers", "demonicCore",
			{ spell = "dominionOfArgus", names = { "doa" } },
			{ spell = "demonicArt", names = { "demonicArt" }, description = L["WarlockDemonologyIconDescription_demonicArt"] },
			{ spell = "diabolicRitual", names = { "diabolicRitual" }, description = L["WarlockDemonologyIconDescription_diabolicRitual"] },
		},
		buffs = { "dominionOfArgus", "demonicCore", "infernalBolt", "ruination" },
		barTextValues = DemonologyBarTextValues,
		indicators = {
			{
				key = "dominionOfArgusEnd",
				buff = "dominionOfArgus",
				gate = dominionOfArgusRanks,
				color = "FFFF0000",
				targets = { manaBar = { bar = true } },
				label = L["WarlockDemonologyCheckboxDominionOfArgusEnding"],
				tooltip = L["WarlockDemonologyIndicatorDominionOfArgusEndTooltip"],
				colorLabel = L["WarlockDemonologyIndicatorDominionOfArgusEndColor"],
				endOf = {
					key = "dominionOfArgus",
					gcdSliderMax = 25,
					timeSliderMax = 25,
					sectionHeader = L["WarlockDemonologyHeaderEndOfDominionOfArgusConfiguration"],
					gcdRadioLabel = L["WarlockDemonologyCheckboxDominionOfArgusGcds"],
					gcdSliderLabel = L["WarlockDemonologyDominionOfArgusGcds"],
					timeRadioLabel = L["WarlockDemonologyCheckboxDominionOfArgusTime"],
					timeSliderLabel = L["WarlockDemonologyDominionOfArgusTime"],
				},
			},
			{
				key = "dominionOfArgus",
				buff = "dominionOfArgus",
				gate = dominionOfArgusRanks,
				color = "FFFF00FF",
				targets = { manaBar = { bar = true } },
				label = L["WarlockDemonologyCheckboxDominionOfArgus"],
				tooltip = L["WarlockDemonologyIndicatorDominionOfArgusTooltip"],
				colorLabel = L["WarlockDemonologyIndicatorDominionOfArgusColor"],
			},
			{
				key = "demonicArt",
				gate = "diabolicRitual",
				color = "FFDC97FF",
				targets = { soulShardsBar = { border = true } },
				label = L["WarlockDemonologyCheckboxDemonicArt"],
				tooltip = L["WarlockDemonologyIndicatorDemonicArtTooltip"],
				colorLabel = L["WarlockDemonologyIndicatorDemonicArtColor"],
				cdm = TRB.Data.constants.cdmDependency.REQUIRED,
			},
			{
				key = "demonicCore",
				buff = "demonicCore",
				gate = true,
				color = "FF00FF00",
				targets = { soulShardsBar = { border = true } },
				label = L["WarlockDemonologyCheckboxDemonicCore"],
				tooltip = L["WarlockDemonologyIndicatorDemonicCoreTooltip"],
				colorLabel = L["WarlockDemonologyIndicatorDemonicCoreColor"],
			},
			{
				key = "infernalBolt",
				buff = "infernalBolt",
				gate = "secretsOfTheCoven",
				color = "FFFF00FF",
				targets = { manaBar = { border = true } },
				label = L["WarlockDemonologyCheckboxInfernalBolt"],
				tooltip = L["WarlockDemonologyIndicatorInfernalBoltTooltip"],
				colorLabel = L["WarlockDemonologyIndicatorInfernalBoltColor"],
			},
			{
				key = "ruination",
				buff = "ruination",
				color = "FFBBFFAA",
				targets = { manaBar = { border = true } },
				label = L["WarlockDemonologyCheckboxRuination"],
				tooltip = L["WarlockDemonologyIndicatorRuinationTooltip"],
				colorLabel = L["WarlockDemonologyIndicatorRuinationColor"],
			},
		},
		tickProfiles = DemonologyTickProfiles,
		secondary = SoulShards(0, {
			key = "refunding",
			color = "FF33CC33",
			label = L["WarlockSoulShardsColorPickerRefunding"],
			checkbox = {
				key = "enabled",
				inColor = true,
				default = true,
				label = L["WarlockSoulShardsRefundingOverlayCheckbox"],
				tooltip = L["WarlockSoulShardsRefundingOverlayCheckboxTooltip"],
			},
		}),
		audioCues = {
			builtIns = {
				{
					id = "demonicCore",
					label = L["WarlockAudioDemonicCore"],
					trigger = L["WarlockAudioTriggerDemonicCore"],
					tooltip = L["WarlockAudioCheckboxDemonicCoreTooltip"],
				},
				{
					id = "demonicArt",
					label = L["WarlockAudioDemonicArt"],
					trigger = L["WarlockAudioTriggerDemonicArt"],
					tooltip = L["WarlockAudioCheckboxDemonicArtTooltip"],
				},
				infernalBoltCue,
				ruinationCue,
			},
		},
	},
	destruction = {
		archetype = "mana",
		spells = FillDestructionSpells,
		icons = { "incinerate", "soulFire", "infernalBolt", "chaosBolt", "ruination" },
		buffs = { "infernalBolt", "ruination" },
		barTextValues = DestructionBarTextValues,
		indicators = {
			{
				key = "infernalBolt",
				buff = "infernalBolt",
				gate = "secretsOfTheCoven",
				color = "FF00FF00",
				targets = { manaBar = { border = true } },
				label = L["WarlockDestructionCheckboxInfernalBolt"],
				tooltip = L["WarlockDestructionIndicatorInfernalBoltTooltip"],
				colorLabel = L["WarlockDestructionIndicatorInfernalBoltColor"],
			},
			{
				key = "ruination",
				buff = "ruination",
				color = "FFBBFFAA",
				targets = { manaBar = { border = true } },
				label = L["WarlockDestructionCheckboxRuination"],
				tooltip = L["WarlockDestructionIndicatorRuinationTooltip"],
				colorLabel = L["WarlockDestructionIndicatorRuinationColor"],
			},
		},
		tickProfiles = DestructionTickProfiles,
		tickModifiers = DestructionTickModifiers,
		secondary = SoulShards(1),
		audioCues = { builtIns = { infernalBoltCue, ruinationCue } },
	},
})

TRB.Classes.SpecDescriptor:DeclareForClass("warlock", { pet = { power = "ENERGY" } })
