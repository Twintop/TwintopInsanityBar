local _, TRB = ...
local L = TRB.Localization

-- Death Knight (Mainline): Runic Power and Runes, with Bone Shield and Coagulating Blood bars for Blood.

---@class TRB.Classes.Mainline.DeathKnight.DeathKnightBaseSpells : TRB.Classes.SpecializationSpellsBase
---@field deathCoil TRB.Classes.SpellThreshold
---@field deathStrike TRB.Classes.SpellThreshold

---Adds the abilities every Death Knight spec has to a new spell set.
---@param spells TRB.Classes.Mainline.DeathKnight.DeathKnightBaseSpells
local function FillDeathKnightBaseSpells(spells)
    -- Baseline
    spells.deathCoil = TRB.Classes.SpellThreshold:New({
        id = 47541,
        primaryResourceType = Enum.PowerType.RunicPower,
        settingKey = "deathCoil",
        category = "offensive",
        isTalent = false,
        baseline = true
    })

    -- Class Talents
    spells.deathStrike = TRB.Classes.SpellThreshold:New({
        id = 49998,
        primaryResourceType = Enum.PowerType.RunicPower,
        settingKey = "deathStrike",
        category = "defensive",
        isTalent = true
    })
end

---@class TRB.Classes.Mainline.DeathKnight.BloodSpells : TRB.Classes.Mainline.DeathKnight.DeathKnightBaseSpells
---@field boneShield TRB.Classes.SpellBase
---@field coagulatingBlood TRB.Classes.SpellBase
---@field improvedBoneShield TRB.Classes.SpellBase
---@field marrowrend TRB.Classes.SpellBase
---@field ossuary TRB.Classes.SpellBase
---@field raiseAlly TRB.Classes.SpellThreshold
---@field vampiricStrike TRB.Classes.SpellBase

---Adds the Blood abilities to a new spell set.
---@param spells TRB.Classes.Mainline.DeathKnight.BloodSpells
local function FillBloodSpells(spells)
    FillDeathKnightBaseSpells(spells)

    -- Death Knight Class Baseline Abilities
    spells.raiseAlly = TRB.Classes.SpellThreshold:New({
        id = 61999,
        primaryResourceType = Enum.PowerType.RunicPower,
        settingKey = "raiseAlly",
        category = "utility",
        isTalent = false,
        baseline = true,
        hasCooldown = true
    })

    spells.boneShield = TRB.Classes.SpellBase:New({
        id = 195181,
        duration = 30,
        maxStacks = 10
    })
    spells.improvedBoneShield = TRB.Classes.SpellBase:New({
        id = 374715,
        maxStacksMod = 2
    })

    -- One application is one percent, so the bar fills against a flat 100.
    spells.coagulatingBlood = TRB.Classes.SpellBase:New({
        id = 463730,
        maxStacks = TRB.Data.maxResource.deathknight.blood.coagulatingBlood
    })

    spells.marrowrend = TRB.Classes.SpellBase:New({
        id = 195182,
        isTalent = true
    })

    spells.ossuary = TRB.Classes.SpellBase:New({
        id = 219786,
        isTalent = true,
        stackThreshold = 5
    })

    -- Replaces Heart Strike. No aura, so the action button glow is the only "it is up" signal.
    spells.vampiricStrike = TRB.Classes.SpellBase:New({
        id = 433895,
        talentId = 433901,
        isTalent = true
    })

    spells.deathStrike.baseline = true
end

---Adds the runes' count, timers, and ready states to a spec's bar text values.
---@param values table[]
---@return table[]
local function AddRuneValues(values)
	local varCategory = TRB.Functions.BarText.VariableCategory
	for _, entry in ipairs({
		{ variable = "$runesReadyCount", description = L["DeathKnightBarTextVariable_runesReadyCount"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune1Time", description = L["DeathKnightBarTextVariable_rune1Time"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune2Time", description = L["DeathKnightBarTextVariable_rune2Time"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune3Time", description = L["DeathKnightBarTextVariable_rune3Time"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune4Time", description = L["DeathKnightBarTextVariable_rune4Time"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune5Time", description = L["DeathKnightBarTextVariable_rune5Time"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune6Time", description = L["DeathKnightBarTextVariable_rune6Time"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune1Ready", description = L["DeathKnightBarTextVariable_rune1Ready"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune2Ready", description = L["DeathKnightBarTextVariable_rune2Ready"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune3Ready", description = L["DeathKnightBarTextVariable_rune3Ready"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune4Ready", description = L["DeathKnightBarTextVariable_rune4Ready"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune5Ready", description = L["DeathKnightBarTextVariable_rune5Ready"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$rune6Ready", description = L["DeathKnightBarTextVariable_rune6Ready"], printInSettings = true, color = false, category = varCategory.RESOURCES },
	}) do
		values[#values + 1] = entry
	end
	return values
end

---Blood's own bar text values.
---@return table[]
local function BloodBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return AddRuneValues({
		{ variable = "$boneShieldStacks", description = L["DeathKnightBarTextVariable_boneShieldStacks"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$boneShieldStacksMax", description = L["DeathKnightBarTextVariable_boneShieldStacksMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$boneShieldTime", description = L["DeathKnightBarTextVariable_boneShieldTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED, category = varCategory.RESOURCES },
		{ variable = "$coagulatingBloodStacks", description = L["DeathKnightBarTextVariable_coagulatingBloodStacks"], printInSettings = true, color = false, secret = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED, category = varCategory.RESOURCES },
		{ variable = "$coagulatingBloodStacksMax", description = L["DeathKnightBarTextVariable_coagulatingBloodStacksMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
	})
end

---@class TRB.Classes.Mainline.DeathKnight.FrostSpells : TRB.Classes.Mainline.DeathKnight.DeathKnightBaseSpells
---@field breathOfSindragosa TRB.Classes.SpellThreshold
---@field frostStrike TRB.Classes.SpellThreshold
---@field glacialAdvance TRB.Classes.SpellThreshold

---Adds the Frost abilities to a new spell set.
---@param spells TRB.Classes.Mainline.DeathKnight.FrostSpells
local function FillFrostSpells(spells)
    FillDeathKnightBaseSpells(spells)

    spells.breathOfSindragosa = TRB.Classes.SpellThreshold:New({
        id = 1249658,
        castId = 1249658,
        primaryResourceType = Enum.PowerType.RunicPower,
        settingKey = "breathOfSindragosa",
        category = "offensive",
        isTalent = true,
        rangeCheck = false,
        hasCooldown = true,
        cooldown = 90
    })
    spells.frostStrike = TRB.Classes.SpellThreshold:New({
        id = 49143,
        primaryResourceType = Enum.PowerType.RunicPower,
        settingKey = "frostStrike",
        category = "offensive",
        isTalent = true
    })
    spells.glacialAdvance = TRB.Classes.SpellThreshold:New({
        id = 194913,
        primaryResourceType = Enum.PowerType.RunicPower,
        settingKey = "glacialAdvance",
        category = "offensive",
        baseline = true,
        rangeCheck = false
    })
end

---Frost's own bar text values.
---@return table[]
local function FrostBarTextValues()
	return AddRuneValues({})
end

---@class TRB.Classes.Mainline.DeathKnight.UnholySpells : TRB.Classes.Mainline.DeathKnight.DeathKnightBaseSpells
---@field epidemic TRB.Classes.SpellThreshold
---@field raiseAlly TRB.Classes.SpellThreshold
---@field zombify TRB.Classes.SpellThreshold
---@field runicCorruption TRB.Classes.SpellBase
---@field vampiricStrike TRB.Classes.SpellBase

---Adds the Unholy abilities to a new spell set.
---@param spells TRB.Classes.Mainline.DeathKnight.UnholySpells
local function FillUnholySpells(spells)
    FillDeathKnightBaseSpells(spells)

    spells.epidemic = TRB.Classes.SpellThreshold:New({
        id = 207317,
        primaryResourceType = Enum.PowerType.RunicPower,
        settingKey = "epidemic",
        category = "offensive",
        baseline = true,
        rangeCheck = false
    })

    spells.raiseAlly = TRB.Classes.SpellThreshold:New({
        id = 61999,
        primaryResourceType = Enum.PowerType.RunicPower,
        settingKey = "raiseAlly",
        category = "utility",
        isTalent = false,
        baseline = true,
        hasCooldown = true
    })

    spells.zombify = TRB.Classes.SpellThreshold:New({
        id = 210128,
        primaryResourceType = Enum.PowerType.RunicPower,
        settingKey = "zombify",
        isPvp = true,
        category = "pvp",
        isTalent = true,
        hasCooldown = true,
        hasCharges = true
    })

    spells.runicCorruption = TRB.Classes.SpellBase:New({
        id = 51460,
        baseline = true
    })

    -- Replaces Scourge Strike. No aura, so the action button glow is the only "it is up" signal.
    spells.vampiricStrike = TRB.Classes.SpellBase:New({
        id = 433895,
        talentId = 433901,
        isTalent = true
    })
end

---Unholy's own bar text values.
---@return table[]
local function UnholyBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return AddRuneValues({
		{ variable = "$runicCorruptionTime", description = L["DeathKnightBarTextVariable_runicCorruptionTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED, category = varCategory.RESOURCES },
	})
end

---The Runes, in a specialization's own default colors.
---@param color string
---@param borderColor string
---@return TRB.Templates.ArchetypeSecondary
local function Runes(color, borderColor)
	return {
		resourceType = "Runes",
		powerType = Enum.PowerType.Runes,
		name = L["ResourceRunes"],
		colorTarget = {
			key = "runesBar",
			label = L["BarNameRunesBar"],
			nodes = { { key = "runesBarRegenerating", label = L["BarNameRunesBarRegenerating"] } },
		},
		colorLabels = {
			header = L["DeathKnightRunesColorsHeader"],
			border = L["DeathKnightColorPickerRunesBorderHeader"],
			background = L["DeathKnightRunesColorPickerBackground"],
		},
		borderColor = borderColor,
		colors = {
			{
				key = "base",
				color = color,
				checkbox = { key = "sortRunes", default = true, label = L["DeathKnightRunesCheckboxSortRunes"], tooltip = L["DeathKnightRunesCheckboxSortRunesTooltip"] },
			},
			{
				key = "cooldown",
				color = "FFCCCCCC",
				label = L["DeathKnightRunesColorPickerCooldown"],
				checkbox = { key = "cooldownEnabled", default = true, label = L["DeathKnightRunesCheckboxShowCooldown"], tooltip = L["DeathKnightRunesCheckboxShowCooldownTooltip"] },
			},
		},
		nodeLabels = { L["Rune1"], L["Rune2"], L["Rune3"], L["Rune4"], L["Rune5"], L["Rune6"] },
		maxNodes = 6,
		endCapMode = "all",
		descriptor = { thresholdValueAttribute = "runesReadyCount" },
	}
end

-- Built-in Color Indicators that more than one spec has.
---@type TRB.Templates.SpecIndicator
local runeRegenOvercapIndicator = {
	key = "runeRegenOvercap",
	gate = true,
	color = "FFFF4500",
	targets = { runesBar = { bar = true } },
	modifiers = { onlyInCombat = true },
	label = L["DeathKnightIndicatorRuneRegenOvercap"],
	tooltip = L["DeathKnightIndicatorRuneRegenOvercapTooltip"],
	colorLabel = L["DeathKnightIndicatorRuneRegenOvercapColor"],
}

---@type TRB.Templates.SpecIndicator
local vampiricStrikeIndicator = {
	key = "vampiricStrike",
	gate = "vampiricStrike",
	color = "FFFF7ECE",
	targets = { runicPowerBar = { border = true } },
	label = L["DeathKnightIndicatorVampiricStrike"],
	tooltip = L["DeathKnightIndicatorVampiricStrikeTooltip"],
	colorLabel = L["DeathKnightIndicatorVampiricStrikeColor"],
}

---@type TRB.Templates.SpecIndicator
local runeRegenOvercapIndicator = {
	key = "runeRegenOvercap",
	gate = true,
	color = "FFFF4500",
	targets = { runesBar = { bar = true } },
	modifiers = { onlyInCombat = true },
	label = L["DeathKnightIndicatorRuneRegenOvercap"],
	tooltip = L["DeathKnightIndicatorRuneRegenOvercapTooltip"],
	colorLabel = L["DeathKnightIndicatorRuneRegenOvercapColor"],
}

---@type TRB.Templates.SpecIndicator
local vampiricStrikeIndicator = {
	key = "vampiricStrike",
	gate = "vampiricStrike",
	color = "FFFF7ECE",
	targets = { runicPowerBar = { border = true } },
	label = L["DeathKnightIndicatorVampiricStrike"],
	tooltip = L["DeathKnightIndicatorVampiricStrikeTooltip"],
	colorLabel = L["DeathKnightIndicatorVampiricStrikeColor"],
}

TRB.Templates.Classes:DefineClass("deathknight", {
	blood = {
		archetype = "runicPower",
		spells = FillBloodSpells,
		icons = { "boneShield", "coagulatingBlood" },
		barTextValues = BloodBarTextValues,
		indicators = { runeRegenOvercapIndicator, vampiricStrikeIndicator },
		secondary = Runes("FFC41E3A", "FF600000"),
		bars = {
			{
				key = "boneShield",
				frameName = "TwintopResourceBarFrame_BoneShield",
				maxNodes = 12,
				-- 12.2 refuses a bar Bone Shield's secret cast count.
				unavailable = TRB.Classes.BarNode.refusesCastCounts,
				resourceType = "BoneShield",
				colorTarget = { key = "boneShield", elements = { "bar", "border", "background" }, plainFill = true },
				colors = {
					{
						key = "ossuary",
						label = L["DeathKnightBloodColorPickerBoneShieldOssuaryRange"],
						checkbox = {
							key = "enabled",
							inColor = true,
							label = L["DeathKnightBloodCheckboxBoneShieldOssuaryRange"],
							tooltip = L["DeathKnightBloodCheckboxBoneShieldOssuaryRangeTooltip"],
						},
					},
					{
						key = "ossuaryThreshold",
						label = L["DeathKnightBloodColorPickerBoneShieldOssuaryThreshold"],
						checkbox = {
							key = "enabled",
							inColor = true,
							label = L["DeathKnightBloodCheckboxBoneShieldOssuaryThreshold"],
							tooltip = L["DeathKnightBloodCheckboxBoneShieldOssuaryThresholdTooltip"],
						},
					},
				},
				nodeLabels = {
					L["BoneShield1"], L["BoneShield2"], L["BoneShield3"], L["BoneShield4"], L["BoneShield5"], L["BoneShield6"],
					L["BoneShield7"], L["BoneShield8"], L["BoneShield9"], L["BoneShield10"], L["BoneShield11"], L["BoneShield12"],
				},
				nodeFrame = "BoneShield",
			},
			{
				key = "coagulatingBlood",
				frameName = "TwintopResourceBarFrame_CoagulatingBlood",
				maxNodes = 1,
				resourceType = "CoagulatingBlood",
				colorTarget = "coagulatingBlood",
				smooth = true,
				anchors = { { label = L["CoagulatingBloodBar"], frame = "CoagulatingBloodBar" } },
			},
		},
		descriptor = { empowerCastbar = true },
	},
	frost = {
		archetype = "runicPower",
		spells = FillFrostSpells,
		barTextValues = FrostBarTextValues,
		indicators = { runeRegenOvercapIndicator },
		secondary = Runes("FF368BC1", "FF00426A"),
	},
	unholy = {
		archetype = "runicPower",
		spells = FillUnholySpells,
		icons = { "runicCorruption" },
		buffs = { "runicCorruption" },
		barTextValues = UnholyBarTextValues,
		indicators = {
			runeRegenOvercapIndicator,
			{
				key = "runicCorruption",
				buff = "runicCorruption",
				gate = true,
				color = "FFFF00FF",
				targets = { runesBarRegenerating = { bar = true } },
				label = L["DeathKnightIndicatorRunicCorruption"],
				tooltip = L["DeathKnightIndicatorRunicCorruptionTooltip"],
				colorLabel = L["DeathKnightIndicatorRunicCorruptionColor"],
				cdm = TRB.Data.constants.cdmDependency.REQUIRED,
			},
			vampiricStrikeIndicator,
		},
		secondary = Runes("FFA6FF49", "FF12721A"),
		descriptor = { pet = { power = "ENERGY" } },
	},
})
