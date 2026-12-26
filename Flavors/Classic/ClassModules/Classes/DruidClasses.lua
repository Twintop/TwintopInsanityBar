local _, TRB = ...
local L = TRB.Localization

-- Druid (World of Warcraft Classic): Mana, Rage, Energy, and Combo Points each have a bar, and the shapeshift form
-- decides which of them show.

---@class TRB.Classes.Classic.Druid.GeneralSpells : TRB.Classes.SpecializationSpellsBase
---@field public maul TRB.Classes.SpellThreshold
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
---@field public tigersFury TRB.Classes.SpellThreshold
---@field public bearForm TRB.Classes.SpellBase
---@field public direBearForm TRB.Classes.SpellBase
---@field public catForm TRB.Classes.SpellBase
---@field public travelForm TRB.Classes.SpellBase
---@field public aquaticForm TRB.Classes.SpellBase
---@field public moonkinForm TRB.Classes.SpellBase
---@field public prowl TRB.Classes.SpellBase
---@field public tranquility TRB.Classes.SpellBase
---@field public hurricane TRB.Classes.SpellBase

---Adds the Druid's abilities and forms to a new spell set.
---@param spells TRB.Classes.Classic.Druid.GeneralSpells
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
	spells.tigersFury = TRB.Classes.SpellThreshold:New({
		id = 5217,
		rankIds = { 5217, 6793, 9845, 9846 },
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "tigersFury",
		baseline = true,
		rangeCheck = false,
		category = "offensive",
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
end

local energyComboPoints = TRB.Templates.Archetypes.energyComboPoints
local everyFormButCat = { "isDruidHumanoidForm", "isDruidTravelFormAny", "isDruidBearForm", "isDruidMoonkinForm" }

TRB.Templates.Classes:DefineClass("druid", {
	general = {
		archetype = "mana",
		stealth = true,
		icons = {
			"bearForm", "catForm", "claw", "ferociousBite", "maul", "prowl", "rake", "rip", "shred", "swipe",
		},
		spells = FillSpells,
		thresholdSnowflakes = energyComboPoints.thresholdSnowflakes,
		secondary = energyComboPoints.secondary,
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
		},
		-- Each bar starts out hidden in the forms that can't use its resource; the user can untick any of them.
		hiddenWhen = {
			primary = { "isDruidCatForm", "isDruidBearForm", "isDruidMoonkinForm" },
			rage = { "isDruidHumanoidForm", "isDruidTravelFormAny", "isDruidCatForm", "isDruidMoonkinForm" },
			energy = everyFormButCat,
			secondary = everyFormButCat,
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
