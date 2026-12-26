local _, TRB = ...
local L = TRB.Localization

-- The resource archetypes World of Warcraft: Forever's class files declare their specs with.

---The Combo Points counter, seeded with cues at 3 and 5, both off.
---@type TRB.Classes.AudioCueCounterSource
local comboPointAudioCueSource = {
	id = "comboPoints",
	label = L["RogueAudioCueSourceComboPoints"],
	description = L["RogueAudioCueSourceComboPointsDescription"],
	sliderLabel = L["RogueComboPointThresholdSliderTitle"],
	defaultName = L["RogueAudioCueComboPointDefaultName"],
	min = 0,
	max = 5,
	step = 1,
	decimals = 0,
	compare = "atLeast",
	requiresCombat = true,
	defaultCues = {
		{
			id = "comboPointThreshold1",
			name = L["RogueAudioComboPointThreshold1"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 3,
		},
		{
			id = "comboPointThreshold2",
			name = L["RogueAudioComboPointThreshold2"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 5,
		},
	},
}

---@type TRB.Templates.ArchetypeSecondary
local comboPointsSecondary = {
	powerType = Enum.PowerType.ComboPoints,
	resourceType = "ComboPoints",
	name = L["ResourceComboPoints"],
	colorLabels = {
		header = L["ComboPointColorsHeader"],
		sameColor = L["ComboPointCheckboxUseHighestForAll"],
		sameColorTooltip = L["ComboPointCheckboxUseHighestForAllTooltip"],
		border = L["ComboPointColorPickerBorder"],
		background = L["ComboPointColorPickerBackground"],
	},
	colors = {
		{ key = "base" },
		{ key = "penultimate", label = L["ComboPointColorPickerPenultimate"] },
		{ key = "final", label = L["ComboPointColorPickerFinal"] },
		{ key = "echoingReprimand", color = "FF68CCEF", label = L["RogueColorPickerEchoingReprimand"] },
	},
	chargedColor = "echoingReprimand",
	nodeLabels = { L["ComboPoint1"], L["ComboPoint2"], L["ComboPoint3"], L["ComboPoint4"], L["ComboPoint5"] },
	variable = "comboPoints",
	maxNodes = 5,
	audioCueSource = comboPointAudioCueSource,
}

---@type TRB.Templates.ArchetypeOvercap
local rageOvercap = {
	color = "FF800000",
	indicatorLabel = L["WarriorIndicatorBorderOvercap"],
	indicatorTooltip = L["WarriorIndicatorOvercapTooltip"],
	indicatorColorLabel = L["WarriorIndicatorOvercapColor"],
	textOverThreshold = L["WarriorColorPickerThresholdOver"],
	textOverThresholdTooltip = L["WarriorCheckboxThresholdOverTooltip"],
	textOvercap = L["WarriorColorPickerOvercap"],
	textOvercapTooltip = L["WarriorCheckboxThresholdOvercapTooltip"],
}

---@type TRB.Templates.ArchetypeOvercap
local energyOvercap = {
	color = "FFFF0000",
	indicatorLabel = L["RogueIndicatorBorderOvercap"],
	indicatorTooltip = L["RogueIndicatorOvercapTooltip"],
	indicatorColorLabel = L["RogueIndicatorOvercapColor"],
	textOverThreshold = L["ColorPickerHaveEnoughEnergyToUseAbilityThreshold"],
	textOverThresholdTooltip = L["CheckboxThresholdOverTooltip"],
	textOvercap = L["RogueColorPickerOvercap"],
	textOvercapTooltip = L["RogueCheckboxThresholdOvercapTooltip"],
	pausedInStealth = true,
}

---@type table<string, TRB.Templates.Archetype>
TRB.Templates.Archetypes = {
	mana = {
		key = "mana",
		powerType = Enum.PowerType.Mana,
		powerToken = "MANA",
		resourceType = "Mana",
		resourceName = L["ResourceMana"],
		variable = "mana",
		defaultMax = 100,
		defaultText = "mana",
		castsSpend = true,
		descriptor = { manaBar = true, otherBars = { "fiveSecondRule" } },
		colors = { textCurrent = "FF4D4DFF", textCasting = "FFFFFFFF", textPassive = "FF8080FF", barBase = "FF0000FF", barBorder = "FF000099", barBackground = "66000000" },
	},
	rage = {
		key = "rage",
		powerType = Enum.PowerType.Rage,
		powerToken = "RAGE",
		resourceType = "Rage",
		resourceName = L["ResourceRage"],
		variable = "rage",
		defaultMax = 100,
		resourceFactor = 10,
		defaultText = "resource",
		colors = { textCurrent = "FFFF0000", textCasting = "FFFFFFFF", textPassive = "FFFF8080", barBase = "FFFF0000", barBorder = "FF990000", barBackground = "66000000" },
		overcap = rageOvercap,
	},
	energy = {
		key = "energy",
		powerType = Enum.PowerType.Energy,
		powerToken = "ENERGY",
		resourceType = "Energy",
		resourceName = L["ResourceEnergy"],
		variable = "energy",
		defaultMax = 100,
		defaultText = "resource",
		colors = { textCurrent = "FFFFFF00", textCasting = "FFFFFFFF", textPassive = "FFD59900", barBase = "FFFFFF00", barBorder = "FFFFD300", barBackground = "66000000" },
		overcap = energyOvercap,
	},
	energyComboPoints = {
		key = "energyComboPoints",
		powerType = Enum.PowerType.Energy,
		powerToken = "ENERGY",
		resourceType = "Energy",
		resourceName = L["ResourceEnergy"],
		variable = "energy",
		defaultMax = 100,
		defaultText = "resource",
		colors = { textCurrent = "FFFFFF00", textCasting = "FFFFFFFF", textPassive = "FFD59900", barBase = "FFFFFF00", barBorder = "FFFFD300", barBackground = "66000000" },
		overcap = energyOvercap,
		secondary = comboPointsSecondary,
		thresholdSnowflakes = { finisher = TRB.Classes.ThresholdLine.UnusableWithoutComboPoints },
	},
}
