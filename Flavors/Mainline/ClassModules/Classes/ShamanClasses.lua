local _, TRB = ...
local L = TRB.Localization

-- Shaman (Mainline): Maelstrom with a mana bar and Elemental Blast's buffs for Elemental, else Mana, with Maelstrom Weapon stacks for Enhancement.

TRB.Classes.Mainline.Shaman = TRB.Classes.Mainline.Shaman or {}

---@class TRB.Classes.Mainline.Shaman.OverloadSpell : TRB.Classes.SpellBase
---@field public overload number
TRB.Classes.Mainline.Shaman.OverloadSpell = setmetatable({}, {__index = TRB.Classes.SpellBase})
TRB.Classes.Mainline.Shaman.OverloadSpell.__index = TRB.Classes.Mainline.Shaman.OverloadSpell

---Creates a new OverloadSpell object
---@param spellAttributes { [string]: any } # Attributes associated with the spell
---@return TRB.Classes.Mainline.Shaman.OverloadSpell
function TRB.Classes.Mainline.Shaman.OverloadSpell:New(spellAttributes)
    ---@type TRB.Classes.SpellBase
    local base = TRB.Classes.SpellBase
    self = setmetatable(base:New(spellAttributes), {__index = TRB.Classes.Mainline.Shaman.OverloadSpell})

    table.insert(self.classTypes, "TRB.Classes.Mainline.Shaman.OverloadSpell")

    self.overload = 0

    for key, value in pairs(spellAttributes) do
        if  (key == "overload" and type(value) == "number") then
            self[key] = value
            self.attributes[key] = nil
        end
    end

    return self
end

---@class TRB.Classes.Mainline.Shaman.ElementalSpells : TRB.Classes.SpecializationSpellsBase
---@field public frostShock TRB.Classes.SpellBase
---@field public hex TRB.Classes.SpellBase
---@field public inundate TRB.Classes.SpellBase
---@field public stormkeeper TRB.Classes.SpellBase
---@field public stormwell TRB.Classes.SpellBase
---@field public echoesOfGreatSundering TRB.Classes.SpellBase
---@field public ascendance TRB.Classes.SpellBase
---@field public preeminence TRB.Classes.SpellBase
---@field public tempest TRB.Classes.SpellBase
---@field public arcDischarge TRB.Classes.SpellBase
---@field public midnightSeason1SetBonus TRB.Classes.SpellBase
---@field public midnightSeason1SetKey string # Key the set's pieces are registered under in TRB.Data.itemSetRegistry
---@field public lightningBolt TRB.Classes.Mainline.Shaman.OverloadSpell
---@field public lavaBurst TRB.Classes.Mainline.Shaman.OverloadSpell
---@field public chainLightning TRB.Classes.Mainline.Shaman.OverloadSpell
---@field public icefury TRB.Classes.Mainline.Shaman.OverloadSpell
---@field public earthShock TRB.Classes.SpellThreshold
---@field public earthquake TRB.Classes.SpellThreshold
---@field public earthquakeTargeted TRB.Classes.SpellThreshold
---@field public elementalBlast TRB.Classes.SpellThreshold
---@field public elementalBlastCriticalStrike TRB.Classes.SpellBase
---@field public elementalBlastHaste TRB.Classes.SpellBase
---@field public elementalBlastMastery TRB.Classes.SpellBase
---@field public powerOfTheMaelstrom TRB.Classes.SpellBase

---Adds the Elemental abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Shaman.ElementalSpells
local function FillElementalSpells(spells)
    -- Shaman Class Baseline Abilities
    spells.lightningBolt = TRB.Classes.Mainline.Shaman.OverloadSpell:New({
        id = 188196,
        resource = 6,
        overload = 2,
        baseline = true
    })

    -- Elemental Baseline Abilities
    spells.inundate = TRB.Classes.SpellBase:New({
        id = 378776,
        resource = 8,
        baseline = true
    })

    -- Shaman Class Talent Abilities
    spells.lavaBurst = TRB.Classes.Mainline.Shaman.OverloadSpell:New({
        id = 51505,
        resource = 8,
        overload = 3,
        isTalent = true,
        baseline = true
    })
    spells.chainLightning = TRB.Classes.Mainline.Shaman.OverloadSpell:New({
        id = 188443,
        resource = 2,
        overload = 1,
        isTalent = true,
        baseline = true
    })
    spells.frostShock = TRB.Classes.SpellBase:New({
        id = 196840,
        resource = 10,
        isTalent = true
    })
    spells.hex = TRB.Classes.SpellBase:New({
        id = 51514,
        resource = 8,
        isTalent = true
    })

    -- Elemental Talent Abilities
    spells.earthShock = TRB.Classes.SpellThreshold:New({
        id = 8042,
        primaryResourceType = Enum.PowerType.Maelstrom,
        settingKey = "earthShock",
        isTalent = true,
        category = "offensive"
    })
    spells.earthquake = TRB.Classes.SpellThreshold:New({
        id = 61882,
        primaryResourceType = Enum.PowerType.Maelstrom,
        settingKey = "earthquake",
        isTalent = true,
        isSnowflake = true,
		rangeCheck = false,
        category = "offensive"
    })
    spells.earthquakeTargeted = TRB.Classes.SpellThreshold:New({
        id = 462620,
        primaryResourceType = Enum.PowerType.Maelstrom,
        settingKey = "earthquakeTargeted",
        isTalent = true,
        isSnowflake = true,
        category = "offensive"
    })
    spells.icefury = TRB.Classes.Mainline.Shaman.OverloadSpell:New({
        id = 462818,
        resource = 10,
        isTalent = true
    })
    spells.stormkeeper = TRB.Classes.SpellBase:New({
        id = 191634,
        stacks = 2,
        maxStacks = 4,
        duration = 15
    })
    spells.stormwell = TRB.Classes.SpellBase:New({
        id = 1264762,
        isTalent = true,
        resource = 10
    })
    spells.tempest = TRB.Classes.SpellBase:New({
        id = 452201,
        spellId = 452201,
        castId = 452201,
        talentId = 454009,
        isTalent = true,
        maxStacks = 2,
        duration = 30,
        cdmSpellId = 454015
    })
    spells.arcDischarge = TRB.Classes.SpellBase:New({
        id = 455096,
        isTalent = true,
        stormkeeperStacks = 1
    })
    spells.powerOfTheMaelstrom = TRB.Classes.SpellBase:New({
        id = 191877,
        simpleBuff = "always",
        isTalent = true
    })
    spells.elementalBlast = TRB.Classes.SpellThreshold:New({
        id = 117014,
        primaryResourceType = Enum.PowerType.Maelstrom,
        settingKey = "elementalBlast",
        isTalent = true,
        category = "offensive"
    })
    spells.elementalBlastCriticalStrike = TRB.Classes.SpellBase:New({
        id = 118522,
        simpleBuff = "always"
    })
    spells.elementalBlastHaste = TRB.Classes.SpellBase:New({
        id = 173183,
        simpleBuff = "always"
    })
    spells.elementalBlastMastery = TRB.Classes.SpellBase:New({
        id = 173184,
        simpleBuff = "always"
    })
    spells.echoesOfGreatSundering = TRB.Classes.SpellBase:New({
        id = 384088,
        isTalent = true
    })
    spells.ascendance = TRB.Classes.SpellBase:New({
        id = 114050,
        castId = 114050,
        isTalent = true,
        duration = 15
    })
    spells.preeminence = TRB.Classes.SpellBase:New({
        id = 462443,
        isTalent = true,
        duration = 3
    })
    -- Midnight Season 1 4pc: Stormkeeper grants one more charge and holds one more.
    spells.midnightSeason1SetBonus = TRB.Classes.SpellBase:New({
        fourPieceStacks = 1,
        fourPieceMaxStacks = 1
    })
end

---Elemental's own bar text values.
---@return table[]
local function ElementalBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$mana", description = L["ShamanElementalBarTextVariable_mana"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["ShamanElementalBarTextVariable_manaPercent"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["ShamanElementalBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$ascendanceTime", timer = "ascendance", description = L["ShamanElementalBarTextVariable_ascendanceTime"], printInSettings = true, color = false },
		{ variable = "$stormkeeperStacks", stacks = "stormkeeper", description = L["ShamanElementalBarTextVariable_stormkeeperStacks"], printInSettings = true, color = false },
		{ variable = "$stormkeeperStacksMax", description = L["ShamanElementalBarTextVariable_stormkeeperStacksMax"], printInSettings = true, color = false },
		{ variable = "$stormkeeperTime", timer = "stormkeeper", description = L["ShamanElementalBarTextVariable_stormkeeperTime"], printInSettings = true, color = false },
		-- Stacks are plain: the override says it is up and CDM's stack text only says whether it is at two.
		{ variable = "$tempestStacks", description = L["ShamanBarTextVariable_tempestStacks"], printInSettings = true, color = false, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$tempestStacksMax", description = L["ShamanBarTextVariable_tempestStacksMax"], printInSettings = true, color = false },
		{ variable = "$tempestTime", description = L["ShamanBarTextVariable_tempestTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$ebCritTime", timer = "elementalBlastCriticalStrike", description = L["ShamanElementalBarTextVariable_ebCritTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$ebHasteTime", timer = "elementalBlastHaste", description = L["ShamanElementalBarTextVariable_ebHasteTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$ebMasteryTime", timer = "elementalBlastMastery", description = L["ShamanElementalBarTextVariable_ebMasteryTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$earthShockUsable", description = L["ShamanElementalBarTextVariable_earthShockUsable"], printInSettings = true, color = false },
		{ variable = "$elementalBlastUsable", description = L["ShamanElementalBarTextVariable_elementalBlastUsable"], printInSettings = true, color = false },
		{ variable = "$earthquakeUsable", description = L["ShamanElementalBarTextVariable_earthquakeUsable"], printInSettings = true, color = false },
	}
end

---Gets built-in castbar channel tick profiles for Elemental, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function ElementalTickProfiles()
	return {
		-- Lightning Lasso
		[305485] = { mode = "fixedCount", baseDuration = 5, tickCount = 5, },
    }
end

---@type TRB.Classes.ThresholdSnowflakes
local elementalSnowflakes = {
	steadySpells = {
		earthquake = TRB.Classes.ThresholdLine.ColorByUsable,
		earthquakeTargeted = TRB.Classes.ThresholdLine.ColorByUsable,
	},
}

---@class TRB.Classes.Mainline.Shaman.EnhancementSpells : TRB.Classes.SpecializationSpellsBase
---@field public maelstromWeapon TRB.Classes.SpellBase
---@field public doomWinds TRB.Classes.SpellBase
---@field public ascendance TRB.Classes.SpellBase
---@field public tempest TRB.Classes.SpellBase
---@field public lightningBolt TRB.Classes.SpellBase
TRB.Classes.Mainline.Shaman.EnhancementSpells =setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Shaman.EnhancementSpells.__index = TRB.Classes.Mainline.Shaman.EnhancementSpells

---Adds the Enhancement abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Shaman.EnhancementSpells
local function FillEnhancementSpells(spells)
    spells.maelstromWeapon = TRB.Classes.SpellBase:New({
        id = 344179,
        maxStacks = 10,
        duration = 30
    })
    spells.doomWinds = TRB.Classes.SpellBase:New({
        id = 384352,
        castId = 384352,
        isTalent = true,
        duration = 10
    })
    spells.ascendance = TRB.Classes.SpellBase:New({
        id = 114051,
        castId = 114051,
        isTalent = true,
        duration = 15
    })
    spells.tempest = TRB.Classes.SpellBase:New({
        id = 452201,
        spellId = 452201,
        castId = 452201,
        talentId = 454009,
        isTalent = true,
        maxStacks = 2,
        duration = 30,
        cdmSpellId = 454015
    })
    -- Tempest's override is announced against Lightning Bolt.
    spells.lightningBolt = TRB.Classes.SpellBase:New({
        id = 188196,
        baseline = true
    })
end

---Enhancement's own bar text values.
---@return table[]
local function EnhancementBarTextValues()
	return {
		{ variable = "$ascendanceTime", timer = "ascendance", description = L["ShamanEnhancementBarTextVariable_ascendanceTime"], printInSettings = true, color = false },
		{ variable = "$tempestStacks", description = L["ShamanBarTextVariable_tempestStacks"], printInSettings = true, color = false, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$tempestStacksMax", description = L["ShamanBarTextVariable_tempestStacksMax"], printInSettings = true, color = false },
		{ variable = "$tempestTime", description = L["ShamanBarTextVariable_tempestTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	}
end

---Gets built-in castbar channel tick profiles for Enhancement, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function EnhancementTickProfiles()
	return {
		-- Lightning Lasso
		[305485] = { mode = "fixedCount", baseDuration = 5, tickCount = 5, },
    }
end

---@class TRB.Classes.Mainline.Shaman.RestorationSpells : TRB.Classes.SpecializationSpellsBase
---@field public ascendance TRB.Classes.SpellBase
---@field public preeminence TRB.Classes.SpellBase

---Adds the Restoration abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Shaman.RestorationSpells
local function FillRestorationSpells(spells)
    spells.ascendance = TRB.Classes.SpellBase:New({
        id = 114052,
        castId = 114052,
        isTalent = true,
        duration = 15
    })
    spells.preeminence = TRB.Classes.SpellBase:New({
        id = 462443,
        isTalent = true,
        duration = 3
    })
end

---Restoration's own bar text values.
---@return table[]
local function RestorationBarTextValues()
	return {
		{ variable = "$ascendanceTime", timer = "ascendance", description = L["ShamanRestorationBarTextVariable_ascendanceTime"], printInSettings = true, color = false },
	}
end

---Gets built-in castbar channel tick profiles for Restoration, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function RestorationTickProfiles()
	return {
		-- Lightning Lasso
		[305485] = { mode = "fixedCount", baseDuration = 5, tickCount = 5, },
    }
end

---@type TRB.Classes.AudioCueCounterSource
local maelstromWeaponCounter = {
	id = "maelstromWeapon",
	label = L["ShamanAudioCueSourceMaelstromWeapon"],
	description = L["ShamanAudioCueSourceMaelstromWeaponDescription"],
	sliderLabel = L["ShamanMaelstromWeaponThresholdSliderTitle"],
	defaultName = L["ShamanAudioCueMaelstromWeaponDefaultName"],
	min = 0,
	max = 10,
	step = 1,
	decimals = 0,
	compare = "atLeast",
	requiresCombat = true,
	legacyIds = { "maelstromWeaponThreshold1", "maelstromWeaponThreshold2" },
	defaultCues = {
		{
			id = "maelstromWeaponThreshold1",
			name = L["ShamanAudioMaelstromWeaponThreshold1"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 5,
		},
		{
			id = "maelstromWeaponThreshold2",
			name = L["ShamanAudioMaelstromWeaponThreshold2"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 10,
		},
	},
}

---@type TRB.Classes.AudioCueBuiltIn
local tempestCue = {
	id = "tempest",
	label = L["ShamanAudioTempest"],
	trigger = L["ShamanAudioTriggerTempest"],
	tooltip = L["ShamanAudioCheckboxTempestTooltip"],
	config = {
		{
			key = "playOnDrop",
			control = "checkbox",
			label = L["AudioCuePlayOnDropCheckbox"],
			tooltip = L["ShamanAudioCheckboxTempestPlayOnDropTooltip"],
			default = false,
		},
	},
}

---@type TRB.Classes.AudioCueBuiltIn
local tempest2Cue = {
	id = "tempest2",
	label = L["ShamanAudioTempest2"],
	trigger = L["ShamanAudioTriggerTempest2"],
	tooltip = L["ShamanAudioCheckboxTempest2Tooltip"],
	cdm = TRB.Data.constants.cdmDependency.REQUIRED,
}

TRB.Templates.Classes:DefineClass("shaman", {
	elemental = {
		archetype = "maelstrom",
		spells = FillElementalSpells,
		icons = {
			"ascendance", "chainLightning", "elementalBlast", "earthShock", "earthquake",
			{ spell = "echoesOfGreatSundering", names = { "eogs" } },
			"frostShock", "icefury", "lavaBurst", "lightningBolt", "stormkeeper", "tempest",
		},
		buffs = {
			"ascendance", "chainLightning", "echoesOfGreatSundering", "elementalBlastCriticalStrike", "elementalBlastHaste",
			"elementalBlastMastery", "icefury", "powerOfTheMaelstrom", "stormkeeper",
		},
		indicators = {
			{
				key = "ascendanceEnd",
				buff = "ascendance",
				color = "FFFF0000",
				targets = { maelstromBar = { bar = true } },
				label = L["ShamanElementalCheckboxAscendanceEnd"],
				tooltip = L["ShamanElementalIndicatorAscendanceEndTooltip"],
				colorLabel = L["ShamanElementalIndicatorAscendanceEndColor"],
				endOf = {
					key = "ascendance",
					sectionHeader = L["ShamanHeaderEndOfAscendanceConfiguration"],
					gcdRadioLabel = L["ShamanCheckboxAscendanceGcds"],
					gcdSliderLabel = L["ShamanAscendanceGcds"],
					timeRadioLabel = L["ShamanCheckboxAscendanceTime"],
					timeSliderLabel = L["ShamanAscendanceTime"],
				},
			},
			{
				key = "earthShock",
				gate = { "earthShock", "elementalBlast" },
				color = "FF00096A",
				targets = { maelstromBar = { bar = true } },
				label = L["ShamanElementalCheckboxEarthShock"],
				tooltip = L["ShamanElementalIndicatorEarthShockTooltip"],
				colorLabel = L["ShamanElementalIndicatorEarthShockColor"],
			},
			{
				key = "earthquake",
				gate = { "earthquake", "earthquakeTargeted" },
				color = "FF5C4033",
				targets = { maelstromBar = { bar = true } },
				startsOff = true,
				label = L["ShamanElementalCheckboxEarthquakeBarColor"],
				tooltip = L["ShamanElementalIndicatorEarthquakeTooltip"],
				colorLabel = L["ShamanElementalIndicatorEarthquakeColor"],
			},
			{
				key = "ascendance",
				buff = "ascendance",
				color = "FFFA8128",
				targets = { maelstromBar = { bar = true } },
				label = L["ShamanElementalCheckboxAscendance"],
				tooltip = L["ShamanElementalIndicatorAscendanceTooltip"],
				colorLabel = L["ShamanElementalIndicatorAscendanceColor"],
			},
			{
				key = "tempest2",
				gate = "tempest",
				color = "FFC040FF",
				targets = { maelstromBar = { border = true } },
				label = L["ShamanIndicatorTempest2"],
				tooltip = L["ShamanIndicatorTempest2Tooltip"],
				colorLabel = L["ShamanIndicatorTempest2Color"],
				cdm = TRB.Data.constants.cdmDependency.REQUIRED,
			},
			{
				key = "tempest",
				gate = "tempest",
				color = "FF4F7CFF",
				targets = { maelstromBar = { border = true } },
				label = L["ShamanIndicatorTempest"],
				tooltip = L["ShamanIndicatorTempestTooltip"],
				colorLabel = L["ShamanIndicatorTempestColor"],
			},
		},
		barTextValues = ElementalBarTextValues,
		tickProfiles = ElementalTickProfiles,
		thresholdSnowflakes = elementalSnowflakes,
		bars = {
			{
				key = "mana",
				frameName = "TwintopResourceBarFrame_Mana",
				maxNodes = 1,
				powerToken = "MANA",
				variable = "mana",
				textColor = { key = "manaBar", color = "FF0000FF", label = L["ManaBarTextColor"] },
				colorTarget = "manaBar",
				anchors = { { label = L["ManaBar"], frame = "ManaBar" } },
				smooth = true,
				startsHidden = true,
				sharesTextures = true,
			},
			{
				key = "elementalBlastBuffs",
				name = L["TabElementalBlastBuffs"],
				frameName = "TwintopResourceBarFrame_ElementalBlastBuffs",
				maxNodes = 3,
				resourceType = "ElementalBlastBuffs",
				talent = "elementalBlast",
				colorTarget = {
					nodes = {
						{ key = "elementalBlastCriticalStrikeBar", label = L["ElementalBlastCriticalStrike"] },
						{ key = "elementalBlastHasteBar", label = L["ElementalBlastHaste"] },
						{ key = "elementalBlastMasteryBar", label = L["ElementalBlastMastery"] },
					},
					elements = { "bar", "border", "background" },
					plainFill = true,
				},
				startsHidden = true,
				allowContainerAnchor = false,
				anchors = {
					{ label = L["ElementalBlastCriticalStrike"], frame = "ElementalBlastCriticalStrike" },
					{ label = L["ElementalBlastHaste"], frame = "ElementalBlastHaste" },
					{ label = L["ElementalBlastMastery"], frame = "ElementalBlastMastery" },
				},
			},
		},
		audioCues = {
			builtIns = {
				{
					id = "esReady",
					label = L["ShamanElementalAudioEarthShockReady"],
					trigger = L["ShamanElementalAudioTriggerEarthShockReady"],
					tooltip = L["ShamanElementalAudioCheckboxEarthShockTooltip"],
				},
				tempestCue,
				tempest2Cue,
			},
		},
		descriptor = { manaBar = true },
	},
	enhancement = {
		archetype = "mana",
		spells = FillEnhancementSpells,
		icons = { "ascendance", "tempest" },
		buffs = { "ascendance", "maelstromWeapon" },
		-- Doom Winds also starts Ascendance.
		indicators = {
			{
				key = "ascendanceEnd",
				buff = "ascendance",
				gate = { "ascendance", "doomWinds" },
				color = "FFFF0000",
				targets = { manaBar = { bar = true } },
				label = L["ShamanManaCheckboxAscendanceEnd"],
				tooltip = L["ShamanElementalIndicatorAscendanceEndTooltip"],
				colorLabel = L["ShamanElementalIndicatorAscendanceEndColor"],
				endOf = {
					key = "ascendance",
					sectionHeader = L["ShamanHeaderEndOfAscendanceConfiguration"],
					gcdRadioLabel = L["ShamanCheckboxAscendanceGcds"],
					gcdSliderLabel = L["ShamanAscendanceGcds"],
					timeRadioLabel = L["ShamanCheckboxAscendanceTime"],
					timeSliderLabel = L["ShamanAscendanceTime"],
				},
			},
			{
				key = "ascendance",
				buff = "ascendance",
				gate = { "ascendance", "doomWinds" },
				color = "FFFA8128",
				targets = { manaBar = { bar = true } },
				label = L["ShamanManaCheckboxAscendance"],
				tooltip = L["ShamanElementalIndicatorAscendanceTooltip"],
				colorLabel = L["ShamanElementalIndicatorAscendanceColor"],
			},
			{
				key = "tempest2",
				gate = "tempest",
				color = "FFC040FF",
				targets = { maelstromWeaponBar = { border = true } },
				label = L["ShamanIndicatorTempest2"],
				tooltip = L["ShamanIndicatorTempest2Tooltip"],
				colorLabel = L["ShamanIndicatorTempest2Color"],
				cdm = TRB.Data.constants.cdmDependency.REQUIRED,
			},
			{
				key = "tempest",
				gate = "tempest",
				color = "FF4F7CFF",
				targets = { maelstromWeaponBar = { border = true } },
				label = L["ShamanIndicatorTempest"],
				tooltip = L["ShamanIndicatorTempestTooltip"],
				colorLabel = L["ShamanIndicatorTempestColor"],
			},
		},
		castingLabel = false,
		barTextValues = EnhancementBarTextValues,
		tickProfiles = EnhancementTickProfiles,
		secondary = {
			resourceType = "MaelstromWeapon",
			name = L["ResourceMaelstromWeapon"],
			nodeLabels = {
				L["Maelstrom1"], L["Maelstrom2"], L["Maelstrom3"], L["Maelstrom4"], L["Maelstrom5"],
				L["Maelstrom6"], L["Maelstrom7"], L["Maelstrom8"], L["Maelstrom9"], L["Maelstrom10"],
			},
			maxNodes = 10,
			colorTarget = "maelstromWeaponBar",
			colorLabels = {
				header = L["ShamanEnhancementMaelstromWeaponColorsHeader"],
				sameColor = L["MaelstromWeaponCheckboxUseHighestForAll"],
				sameColorTooltip = L["MaelstromWeaponCheckboxUseHighestForAllTooltip"],
				border = L["MaelstromWeaponColorPickerBorder"],
				background = L["MaelstromWeaponColorPickerBackground"],
			},
			borderColor = "FF0071DF",
			colors = {
				{ key = "base", color = "FF55E2FF" },
				{ key = "fiveStack", color = "FF00B400", label = L["ShamanEnhancementMaelstromWeaponColorPickerFiveStack"] },
				{
					key = "overflowBase",
					color = "FF0077DD",
					label = L["ShamanEnhancementMaelstromWeaponColorPickerOverflowBase"],
					checkbox = {
						key = "compressedView",
						default = true,
						label = L["ShamanEnhancementCheckboxMaelstromWeaponCompressedView"],
						tooltip = L["ShamanEnhancementCheckboxMaelstromWeaponCompressedViewTooltip"],
						onChange = function() TRB.Templates.Runtime.installed.RebuildSecondary() end,
					},
				},
				{ key = "penultimate", label = L["MaelstromWeaponColorPickerPenultimate"] },
				{ key = "final", label = L["MaelstromWeaponColorPickerFinal"] },
			},
			variable = "maelstromWeapon",
			aliases = { "comboPoints" },
			labels = { value = L["ShamanEnhancementBarTextVariable_maelstromWeapon"], max = L["ShamanEnhancementBarTextVariable_maelstromWeaponMax"] },
			audioCueSource = maelstromWeaponCounter,
			descriptor = { compressedStacksAttribute = "maelstromWeaponStacks" },
		},
		audioCues = { builtIns = { tempestCue, tempest2Cue } },
	},
	restoration = {
		archetype = "mana",
		spells = FillRestorationSpells,
		icons = { "ascendance" },
		buffs = { "ascendance" },
		indicators = {
			{
				key = "ascendanceEnd",
				buff = "ascendance",
				color = "FFFF0000",
				targets = { manaBar = { bar = true } },
				label = L["ShamanManaCheckboxAscendanceEnd"],
				tooltip = L["ShamanElementalIndicatorAscendanceEndTooltip"],
				colorLabel = L["ShamanElementalIndicatorAscendanceEndColor"],
				endOf = {
					key = "ascendance",
					sectionHeader = L["ShamanHeaderEndOfAscendanceConfiguration"],
					gcdRadioLabel = L["ShamanCheckboxAscendanceGcds"],
					gcdSliderLabel = L["ShamanAscendanceGcds"],
					timeRadioLabel = L["ShamanCheckboxAscendanceTime"],
					timeSliderLabel = L["ShamanAscendanceTime"],
				},
			},
			{
				key = "ascendance",
				buff = "ascendance",
				color = "FFFA8128",
				targets = { manaBar = { bar = true } },
				label = L["ShamanManaCheckboxAscendance"],
				tooltip = L["ShamanElementalIndicatorAscendanceTooltip"],
				colorLabel = L["ShamanElementalIndicatorAscendanceColor"],
			},
		},
		barTextValues = RestorationBarTextValues,
		tickProfiles = RestorationTickProfiles,
	},
})

TRB.Classes.SpecDescriptor:DeclareForClass("shaman", { totems = { placement = "spec" } })

-- Class sets whose bonuses the addon reacts to; Functions\Item.lua counts the equipped pieces of each.
TRB.Classes.Mainline.Shaman.ElementalSpells.midnightSeason1SetKey = "shaman_elemental_midnightSeason1"
TRB.Data.itemSetRegistry = TRB.Data.itemSetRegistry or {}
---@type TRB.Classes.ItemSetDefinition
TRB.Data.itemSetRegistry[TRB.Classes.Mainline.Shaman.ElementalSpells.midnightSeason1SetKey] = {
	headId = 249979,
	shoulderId = 249977,
	chestId = 249982,
	handId = 249980,
	legId = 249978,
}
