local _, TRB = ...
local L = TRB.Localization

-- Druid (World of Warcraft: Forever): Mana, Rage, Energy, and Combo Points each have a bar, and the shapeshift form
-- decides which of them show. Eclipse's charges have one as well.

---@class TRB.Classes.Forever.Druid.GeneralSpells : TRB.Classes.SpecializationSpellsBase
---@field public maul TRB.Classes.SpellThreshold
---@field public primalBite TRB.Classes.SpellThreshold
---@field public lacerate TRB.Classes.SpellThreshold
---@field public demoralizingRoar TRB.Classes.SpellThreshold
---@field public bash TRB.Classes.SpellThreshold
---@field public challengingRoar TRB.Classes.SpellThreshold
---@field public swipe TRB.Classes.SpellThreshold
---@field public feralCharge TRB.Classes.SpellThreshold
---@field public claw TRB.Classes.SpellComboPointThreshold
---@field public shred TRB.Classes.SpellComboPointThreshold
---@field public rake TRB.Classes.SpellComboPointThreshold
---@field public ravage TRB.Classes.SpellComboPointThreshold
---@field public pounce TRB.Classes.SpellComboPointThreshold
---@field public rip TRB.Classes.SpellComboPointThreshold
---@field public ferociousBite TRB.Classes.SpellComboPointThreshold
---@field public cower TRB.Classes.SpellComboPointThreshold
---@field public bearForm TRB.Classes.SpellBase
---@field public direBearForm TRB.Classes.SpellBase
---@field public catForm TRB.Classes.SpellBase
---@field public travelForm TRB.Classes.SpellBase
---@field public aquaticForm TRB.Classes.SpellBase
---@field public moonkinForm TRB.Classes.SpellBase
---@field public prowl TRB.Classes.SpellBase
---@field public tranquility TRB.Classes.SpellBase
---@field public hurricane TRB.Classes.SpellBase
---@field public wrath TRB.Classes.SpellBase
---@field public starfire TRB.Classes.SpellBase
---@field public eclipse TRB.Classes.SpellBase

---Adds the Druid's abilities and forms, and Eclipse, to a new spell set.
---@param spells TRB.Classes.Forever.Druid.GeneralSpells
local function FillSpells(spells)
	-- Bear Form and Dire Bear Form (Rage)
	spells.maul = TRB.Classes.SpellThreshold:New({
		id = 6807,
		rankIds = { 6807, 6808, 6809, 8972, 9745, 9880, 9881 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "maul",
		baseline = true,
		category = "offensive",
		barTarget = "rage",
	})
	spells.primalBite = TRB.Classes.SpellThreshold:New({
		id = 407995,
		rankIds = { 407995, 1238069, 1238070, 1238073 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "primalBite",
		isTalent = true,
		hasCooldown = true,
		category = "offensive",
		barTarget = "rage",
	})
	spells.lacerate = TRB.Classes.SpellThreshold:New({
		id = 1328617,
		rankIds = { 1328617, 1235826, 1235827 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "lacerate",
		isTalent = true,
		category = "offensive",
		barTarget = "rage",
	})
	spells.demoralizingRoar = TRB.Classes.SpellThreshold:New({
		id = 99,
		rankIds = { 99, 1735, 9490, 9747, 9898 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "demoralizingRoar",
		baseline = true,
		category = "defensive",
		barTarget = "rage",
	})
	spells.bash = TRB.Classes.SpellThreshold:New({
		id = 5211,
		rankIds = { 5211, 6798, 8983 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "bash",
		baseline = true,
		hasCooldown = true,
		category = "utility",
		barTarget = "rage",
	})
	spells.challengingRoar = TRB.Classes.SpellThreshold:New({
		id = 5209,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "challengingRoar",
		baseline = true,
		hasCooldown = true,
		category = "defensive",
		barTarget = "rage",
	})
	spells.swipe = TRB.Classes.SpellThreshold:New({
		id = 779,
		rankIds = { 779, 780, 769, 9754, 9908 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "swipe",
		baseline = true,
		category = "offensive",
		barTarget = "rage",
	})
	spells.feralCharge = TRB.Classes.SpellThreshold:New({
		id = 16979,
		talentId = 1238122,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "feralCharge",
		isTalent = true,
		hasCooldown = true,
		category = "utility",
		barTarget = "rage",
	})

	-- Cat Form (Energy and Combo Points)
	spells.claw = TRB.Classes.SpellComboPointThreshold:New({
		id = 1082,
		rankIds = { 1082, 3029, 5201, 9849, 9850 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 1,
		settingKey = "claw",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	spells.shred = TRB.Classes.SpellComboPointThreshold:New({
		id = 5221,
		rankIds = { 5221, 6800, 8992, 9829, 9830 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 1,
		settingKey = "shred",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	spells.rake = TRB.Classes.SpellComboPointThreshold:New({
		id = 1822,
		rankIds = { 1822, 1823, 1824, 9904 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 1,
		settingKey = "rake",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	spells.ravage = TRB.Classes.SpellComboPointThreshold:New({
		id = 6785,
		rankIds = { 6785, 6787, 9866, 9867 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 1,
		settingKey = "ravage",
		baseline = true,
		stealth = true,
		category = "offensive",
		barTarget = "energy",
	})
	spells.pounce = TRB.Classes.SpellComboPointThreshold:New({
		id = 9005,
		rankIds = { 9005, 9823, 9827 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 1,
		settingKey = "pounce",
		baseline = true,
		stealth = true,
		category = "utility",
		barTarget = "energy",
	})
	spells.rip = TRB.Classes.SpellComboPointThreshold:New({
		id = 1079,
		rankIds = { 1079, 9492, 9493, 9752, 9894, 9896 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPoints = true,
		settingKey = "rip",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	spells.ferociousBite = TRB.Classes.SpellComboPointThreshold:New({
		id = 22568,
		rankIds = { 22568, 22827, 22828, 22829, 31018 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPoints = true,
		settingKey = "ferociousBite",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	spells.cower = TRB.Classes.SpellComboPointThreshold:New({
		id = 8998,
		rankIds = { 8998, 9000, 9892 },
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "cower",
		baseline = true,
		hasCooldown = true,
		category = "defensive",
		barTarget = "energy",
	})

	-- Shapeshift forms
	spells.bearForm = TRB.Classes.SpellBase:New({
		id = 5487,
	})
	spells.direBearForm = TRB.Classes.SpellBase:New({
		id = 9634,
	})
	spells.catForm = TRB.Classes.SpellBase:New({
		id = 768,
	})
	spells.travelForm = TRB.Classes.SpellBase:New({
		id = 783,
	})
	spells.aquaticForm = TRB.Classes.SpellBase:New({
		id = 1066,
	})
	spells.moonkinForm = TRB.Classes.SpellBase:New({
		id = 24858,
		isTalent = true,
	})
	spells.prowl = TRB.Classes.SpellBase:New({
		id = 5215,
		rankIds = { 5215, 6783, 9913 },
	})

	-- Channels
	spells.tranquility = TRB.Classes.SpellBase:New({
		id = 740,
		rankIds = { 740, 8918, 9862, 9863 },
		baseline = true,
		tickProfile = { mode = "fixedCount", baseDuration = 10, tickCount = 5, firstTickAtStart = false },
	})
	spells.hurricane = TRB.Classes.SpellBase:New({
		id = 16914,
		rankIds = { 16914, 17401, 17402 },
		baseline = true,
		tickProfile = { mode = "fixedCount", baseDuration = 10, tickCount = 10, firstTickAtStart = false },
	})

	-- Eclipse: each Wrath stores charges and each Starfire spends one.
	spells.wrath = TRB.Classes.SpellBase:New({
		id = 5176,
		rankIds = { 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912 },
		baseline = true,
	})
	spells.starfire = TRB.Classes.SpellBase:New({
		id = 2912,
		rankIds = { 2912, 8949, 8950, 8951, 9875, 9876, 25298 },
		baseline = true,
	})
	spells.eclipse = TRB.Classes.SpellBase:New({
		id = 408248,
		isTalent = true,
		duration = 15,
		maxStacks = 4,
		chargesPerWrath = 2,
		auraId = 408255,
	})
end

---The Eclipse bar text values, listed after the resources'.
---@return table[]
local function BarTextValues()
	local category = TRB.Functions.BarText.VariableCategory.RESOURCES
	return {
		{ variable = "$eclipseStacks", stacks = "eclipse", description = L["ForeverDruidBarTextVariable_eclipseStacks"], printInSettings = true, color = false, logicType = "number", booleanCheck = true, category = category },
		{ variable = "$eclipseStacksMax", description = L["ForeverDruidBarTextVariable_eclipseStacksMax"], printInSettings = true, color = false, logicType = "number", category = category },
		{ variable = "$eclipseTime", timer = "eclipse", description = L["ForeverDruidBarTextVariable_eclipseTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true, category = category },
	}
end

-- Combo Points without the color of a Rogue's charged ones.
local energyComboPoints = TRB.Templates.Archetypes.energyComboPoints
local comboPoints = {}
for key, value in pairs(energyComboPoints.secondary) do
	comboPoints[key] = value
end
comboPoints.chargedColor = nil
comboPoints.colors = {
	{ key = "base" },
	{ key = "penultimate", label = L["ComboPointColorPickerPenultimate"] },
	{ key = "final", label = L["ComboPointColorPickerFinal"] },
}

local everyFormButCat = { "isDruidHumanoidForm", "isDruidTravelFormAny", "isDruidBearForm", "isDruidMoonkinForm" }

TRB.Templates.Classes:DefineClass("druid", {
	general = {
		archetype = "mana",
		stealth = true,
		icons = {
			"bearForm", "catForm", "claw", "eclipse", "ferociousBite", "lacerate", "maul", "primalBite",
			"prowl", "rake", "rip", "shred", "swipe",
		},
		spells = FillSpells,
		buffs = { "eclipse" },
		barTextValues = BarTextValues,
		thresholdSnowflakes = energyComboPoints.thresholdSnowflakes,
		secondary = comboPoints,
		secondaryAnchor = "energy",
		bars = {
			{
				key = "rage",
				archetype = "rage",
				percent = false,
				frameName = "TwintopResourceBarFrame_Rage",
				smooth = true,
				anchors = { { label = L["RageBar"], frame = "RageBar" } },
			},
			{
				key = "energy",
				archetype = "energy",
				percent = false,
				frameName = "TwintopResourceBarFrame_Energy",
				smooth = true,
				anchors = { { label = L["EnergyBar"], frame = "EnergyBar" } },
			},
			{
				key = "eclipse",
				talent = "eclipse",
				resourceType = "Eclipse",
				frameName = "TwintopResourceBarFrame_Eclipse",
				maxNodes = 4,
				nodeLabels = { L["ForeverDruidEclipse1"], L["ForeverDruidEclipse2"], L["ForeverDruidEclipse3"], L["ForeverDruidEclipse4"] },
				nodeFrame = "Eclipse",
				colorTarget = "eclipseBar",
				tabWidth = "small",
			},
		},
		-- Each bar starts out hidden in the forms that can't use its resource; the user can untick any of them.
		hiddenWhen = {
			primary = { "isDruidCatForm", "isDruidBearForm", "isDruidMoonkinForm" },
			rage = { "isDruidHumanoidForm", "isDruidTravelFormAny", "isDruidCatForm", "isDruidMoonkinForm" },
			energy = everyFormButCat,
			secondary = everyFormButCat,
			eclipse = { "isDruidTravelFormAny", "isDruidCatForm", "isDruidBearForm" },
		},
		audioCues = {
			counters = {
				{
					id = "eclipse",
					label = L["ForeverDruidAudioCueSourceEclipse"],
					description = L["ForeverDruidAudioCueSourceEclipseDescription"],
					sliderLabel = L["ForeverDruidEclipseThresholdSliderTitle"],
					defaultName = L["ForeverDruidAudioCueEclipseDefaultName"],
					min = 0,
					max = 4,
					step = 1,
					decimals = 0,
					compare = "atLeast",
					requiresCombat = true,
					defaultCues = {
						{
							id = "eclipseThreshold1",
							name = L["ForeverDruidAudioEclipseThreshold1"],
							enabled = false,
							sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
							soundName = L["LSMSoundBoxingArenaGong"],
							thresholdValue = 2,
						},
						{
							id = "eclipseThreshold2",
							name = L["ForeverDruidAudioEclipseThreshold2"],
							enabled = false,
							sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
							soundName = L["LSMSoundBoxingArenaGong"],
							thresholdValue = 4,
						},
					},
				},
			},
		},
		descriptor = {
			forms = {
				defaultForm = "humanoid",
				visibilityGroupTitle = L["ShowBarVisibilityGroupDruidForms"],
				visibilityConditions = {
					{ key = "isDruidHumanoidForm", label = L["ShowBarVisibilityConditionDruidHumanoidForm"], forms = { humanoid = true } },
					{ key = "isDruidTravelFormAny", label = L["ShowBarVisibilityConditionDruidTravelFormAny"], forms = { travel = true, aquatic = true } },
					{ key = "isDruidStagForm", label = L["ShowBarVisibilityConditionDruidStagForm"], forms = { travel = true } },
					{ key = "isDruidAquaticForm", label = L["ShowBarVisibilityConditionDruidAquaticForm"], forms = { aquatic = true } },
					{ key = "isDruidCatForm", label = L["ShowBarVisibilityConditionDruidCatForm"], forms = { cat = true } },
					{ key = "isDruidBearForm", label = L["ShowBarVisibilityConditionDruidBearForm"], forms = { bear = true } },
					{ key = "isDruidMoonkinForm", label = L["ShowBarVisibilityConditionDruidMoonkinForm"], forms = { moonkin = true } },
				},
			},
			-- The global panel has no notion of a form-following bar set, so visibility and combo point layout stay spec-owned.
			useGlobalDefaults = { displayBar = false, comboPoints = false },
		},
	},
})
