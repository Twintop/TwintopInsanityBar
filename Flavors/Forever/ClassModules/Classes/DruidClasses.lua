local _, TRB = ...
local L = TRB.Localization

TRB.Classes = TRB.Classes or {}
TRB.Classes.Forever.Druid = TRB.Classes.Forever.Druid or {}

-- Druid (World of Warcraft: Forever): Mana, Rage, Energy, and Combo Points are four separate bars that follow
-- the shapeshift form. Loads in the Classes stage, before Core's Stage 2 Functions, so of TRB.Functions only the
-- Stage 1 AudioCues registry is called here.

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
TRB.Classes.Forever.Druid.GeneralSpells = setmetatable({}, { __index = TRB.Classes.SpecializationSpellsBase })
TRB.Classes.Forever.Druid.GeneralSpells.__index = TRB.Classes.Forever.Druid.GeneralSpells

function TRB.Classes.Forever.Druid.GeneralSpells:New()
	local base = TRB.Classes.SpecializationSpellsBase
	self = setmetatable(base:New(), TRB.Classes.Forever.Druid.GeneralSpells) --[[@as TRB.Classes.Forever.Druid.GeneralSpells]]

	-- Bear Form and Dire Bear Form (Rage)
	self.maul = TRB.Classes.SpellThreshold:New({
		id = 6807,
		rankIds = { 6807, 6808, 6809, 8972, 9745, 9880, 9881 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "maul",
		baseline = true,
		category = "offensive",
		barTarget = "rage",
	})
	self.primalBite = TRB.Classes.SpellThreshold:New({
		id = 407995,
		rankIds = { 407995, 1238069, 1238070, 1238073 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "primalBite",
		isTalent = true,
		hasCooldown = true,
		category = "offensive",
		barTarget = "rage",
	})
	self.lacerate = TRB.Classes.SpellThreshold:New({
		id = 1328617,
		rankIds = { 1328617, 1235826, 1235827 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "lacerate",
		isTalent = true,
		category = "offensive",
		barTarget = "rage",
	})
	self.demoralizingRoar = TRB.Classes.SpellThreshold:New({
		id = 99,
		rankIds = { 99, 1735, 9490, 9747, 9898 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "demoralizingRoar",
		baseline = true,
		category = "defensive",
		barTarget = "rage",
	})
	self.bash = TRB.Classes.SpellThreshold:New({
		id = 5211,
		rankIds = { 5211, 6798, 8983 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "bash",
		baseline = true,
		hasCooldown = true,
		category = "utility",
		barTarget = "rage",
	})
	self.challengingRoar = TRB.Classes.SpellThreshold:New({
		id = 5209,
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "challengingRoar",
		baseline = true,
		hasCooldown = true,
		category = "defensive",
		barTarget = "rage",
	})
	self.swipe = TRB.Classes.SpellThreshold:New({
		id = 779,
		rankIds = { 779, 780, 769, 9754, 9908 },
		primaryResourceType = Enum.PowerType.Rage,
		settingKey = "swipe",
		baseline = true,
		category = "offensive",
		barTarget = "rage",
	})
	self.feralCharge = TRB.Classes.SpellThreshold:New({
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
	self.claw = TRB.Classes.SpellComboPointThreshold:New({
		id = 1082,
		rankIds = { 1082, 3029, 5201, 9849, 9850 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 1,
		settingKey = "claw",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	self.shred = TRB.Classes.SpellComboPointThreshold:New({
		id = 5221,
		rankIds = { 5221, 6800, 8992, 9829, 9830 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 1,
		settingKey = "shred",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	self.rake = TRB.Classes.SpellComboPointThreshold:New({
		id = 1822,
		rankIds = { 1822, 1823, 1824, 9904 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 1,
		settingKey = "rake",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	self.ravage = TRB.Classes.SpellComboPointThreshold:New({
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
	self.pounce = TRB.Classes.SpellComboPointThreshold:New({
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
	self.rip = TRB.Classes.SpellComboPointThreshold:New({
		id = 1079,
		rankIds = { 1079, 9492, 9493, 9752, 9894, 9896 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPoints = true,
		settingKey = "rip",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	self.ferociousBite = TRB.Classes.SpellComboPointThreshold:New({
		id = 22568,
		rankIds = { 22568, 22827, 22828, 22829, 31018 },
		primaryResourceType = Enum.PowerType.Energy,
		comboPoints = true,
		settingKey = "ferociousBite",
		baseline = true,
		category = "offensive",
		barTarget = "energy",
	})
	self.cower = TRB.Classes.SpellComboPointThreshold:New({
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
	self.bearForm = TRB.Classes.SpellBase:New({
		id = 5487,
	})
	self.direBearForm = TRB.Classes.SpellBase:New({
		id = 9634,
	})
	self.catForm = TRB.Classes.SpellBase:New({
		id = 768,
	})
	self.travelForm = TRB.Classes.SpellBase:New({
		id = 783,
	})
	self.aquaticForm = TRB.Classes.SpellBase:New({
		id = 1066,
	})
	self.moonkinForm = TRB.Classes.SpellBase:New({
		id = 24858,
		isTalent = true,
	})
	self.prowl = TRB.Classes.SpellBase:New({
		id = 5215,
		rankIds = { 5215, 6783, 9913 },
	})

	-- Channels
	self.tranquility = TRB.Classes.SpellBase:New({
		id = 740,
		rankIds = { 740, 8918, 9862, 9863 },
		baseline = true,
		tickProfile = { mode = "fixedCount", baseDuration = 10, tickCount = 5, firstTickAtStart = false },
	})
	self.hurricane = TRB.Classes.SpellBase:New({
		id = 16914,
		rankIds = { 16914, 17401, 17402 },
		baseline = true,
		tickProfile = { mode = "fixedCount", baseDuration = 10, tickCount = 10, firstTickAtStart = false },
	})

	-- Eclipse: each Wrath stores charges and each Starfire spends one.
	self.wrath = TRB.Classes.SpellBase:New({
		id = 5176,
		rankIds = { 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912 },
		baseline = true,
	})
	self.starfire = TRB.Classes.SpellBase:New({
		id = 2912,
		rankIds = { 2912, 8949, 8950, 8951, 9875, 9876, 25298 },
		baseline = true,
	})
	self.eclipse = TRB.Classes.SpellBase:New({
		id = 408248,
		isTalent = true,
		duration = 15,
		maxStacks = 4,
		chargesPerWrath = 2,
		auraId = 408255,
	})

	return self
end

---Fills barTextVariables for the options panel display.
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Forever.Druid.GeneralSpells.FillBarTextVariables(specCacheEntry)
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Forever.Druid.GeneralSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Forever.Druid.GeneralSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#bearForm", icon = spells.bearForm.icon, description = spells.bearForm.name, printInSettings = true },
		{ variable = "#catForm", icon = spells.catForm.icon, description = spells.catForm.name, printInSettings = true },
		{ variable = "#claw", icon = spells.claw.icon, description = spells.claw.name, printInSettings = true },
		{ variable = "#eclipse", icon = spells.eclipse.icon, description = spells.eclipse.name, printInSettings = true },
		{ variable = "#ferociousBite", icon = spells.ferociousBite.icon, description = spells.ferociousBite.name, printInSettings = true },
		{ variable = "#lacerate", icon = spells.lacerate.icon, description = spells.lacerate.name, printInSettings = true },
		{ variable = "#maul", icon = spells.maul.icon, description = spells.maul.name, printInSettings = true },
		{ variable = "#primalBite", icon = spells.primalBite.icon, description = spells.primalBite.name, printInSettings = true },
		{ variable = "#prowl", icon = spells.prowl.icon, description = spells.prowl.name, printInSettings = true },
		{ variable = "#rake", icon = spells.rake.icon, description = spells.rake.name, printInSettings = true },
		{ variable = "#rip", icon = spells.rip.icon, description = spells.rip.name, printInSettings = true },
		{ variable = "#shred", icon = spells.shred.icon, description = spells.shred.name, printInSettings = true },
		{ variable = "#swipe", icon = spells.swipe.icon, description = spells.swipe.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["DruidRestorationBarTextVariable_mana"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["DruidRestorationBarTextVariable_manaPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resourcePercent", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["DruidRestorationBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["DruidRestorationBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$rage", description = L["DruidGuardianBarTextVariable_rage"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$rageMax", description = L["DruidGuardianBarTextVariable_rageMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$energy", description = L["DruidFeralBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["DruidFeralBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = L["DruidFeralBarTextVariable_comboPoints"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = L["DruidFeralBarTextVariable_comboPointsMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$eclipseStacks", description = L["ForeverDruidBarTextVariable_eclipseStacks"], printInSettings = true, color = false, logicType = "number", booleanCheck = true, category = varCategory.RESOURCES },
		{ variable = "$eclipseStacksMax", description = L["ForeverDruidBarTextVariable_eclipseStacksMax"], printInSettings = true, color = false, logicType = "number", category = varCategory.RESOURCES },
		{ variable = "$eclipseTime", description = L["ForeverDruidBarTextVariable_eclipseTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true, category = varCategory.RESOURCES },

		{ variable = "$inStealth", description = L["BarTextVariableInStealth"], printInSettings = true, color = false },
	})
end

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Forever.Druid.GeneralSpells.thresholdSnowflakes = {
	finisher = TRB.Classes.ThresholdLine.UnusableWithoutComboPoints,
}

TRB.Data.barTextVariablesRegistry = TRB.Data.barTextVariablesRegistry or {}
TRB.Data.barTextVariablesRegistry["druid_general"] = TRB.Classes.Forever.Druid.GeneralSpells.FillBarTextVariables

TRB.Data.castbarTickProfilesRegistry = TRB.Data.castbarTickProfilesRegistry or {}
TRB.Data.castbarTickProfilesRegistry["druid_general"] = function()
	return TRB.Forever.Templates.Classes:CastbarTickProfilesFromSpells(TRB.Classes.Forever.Druid.GeneralSpells:New())
end

TRB.Classes.Forever.Druid.BarGroupsFactory = {}
TRB.Classes.Forever.Druid.BarGroupsFactory.__index = TRB.Classes.Forever.Druid.BarGroupsFactory

---Creates BarGroup instances: Mana is the primary bar, Rage and Energy are custom bars, Combo Points the secondary bar.
---@param specId integer
---@return table<string, TRB.Classes.BarGroup>
function TRB.Classes.Forever.Druid.BarGroupsFactory:CreateForSpec(specId)
	local barGroups = {}
	if specId ~= 1 then
		return barGroups
	end
	barGroups.primary = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame", 1, true)
	barGroups.rage = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame_Rage", 1, false)
	barGroups.energy = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame_Energy", 1, false)
	barGroups.secondary = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame_ComboPoint", 5, false)
	barGroups.eclipse = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame_Eclipse", 4, false)
	barGroups.health = TRB.Classes.BarGroup:New(UIParent, "TwintopResourceBarFrame_Health", 1, false)
	return barGroups
end

---Gets the bar group configuration for a spec.
---@param specId integer
---@return table
function TRB.Classes.Forever.Druid.BarGroupsFactory:GetSpecConfiguration(specId)
	if specId ~= 1 then
		return {}
	end
	return {
		primary = { maxNodes = 1, isPrimary = true, resourceType = "Mana" },
		rage = { maxNodes = 1, isPrimary = false, resourceType = "Rage" },
		energy = { maxNodes = 1, isPrimary = false, resourceType = "Energy" },
		secondary = { maxNodes = 5, isPrimary = false, resourceType = "ComboPoints" },
		eclipse = { maxNodes = 4, isPrimary = false, resourceType = "Eclipse" },
		health = { maxNodes = 1, isPrimary = false, resourceType = "Health" },
	}
end

-- Spec descriptor: which bars each shapeshift form shows (see Core\Classes\SpecDescriptor.lua).
do
	local SpecDescriptor = TRB.Classes.SpecDescriptor

	-- Forms drive the per-bar hide conditions only; every bar's visibility is its own settings.
	SpecDescriptor:Declare("druid_general", {
		manaBar = true,
		otherBars = { "fiveSecondRule" },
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
		-- The power curve still counts points left on the last target.
		secondary = { exportable = true, thresholdValueAttribute = "resource2" },
		customBars = { "rage", "energy", "eclipse" },
		talentGatedBars = { eclipse = "eclipse" },
		-- The global panel has no notion of a form-following bar set, so visibility and combo point layout stay spec-owned.
		useGlobalDefaults = { displayBar = false, comboPoints = false },
		barTextAnchorFrames = {
			secondary = {
				{ label = L["ComboPoint1"], frame = "ComboPoint_1" }, { label = L["ComboPoint2"], frame = "ComboPoint_2" }, { label = L["ComboPoint3"], frame = "ComboPoint_3" }, { label = L["ComboPoint4"], frame = "ComboPoint_4" },
				{ label = L["ComboPoint5"], frame = "ComboPoint_5" },
			},
			energy = { { label = L["EnergyBar"], frame = "EnergyBar" } },
			rage = { { label = L["RageBar"], frame = "RageBar" } },
			eclipse = {
				{ label = L["ForeverDruidEclipse1"], frame = "Eclipse_1" }, { label = L["ForeverDruidEclipse2"], frame = "Eclipse_2" }, { label = L["ForeverDruidEclipse3"], frame = "Eclipse_3" }, { label = L["ForeverDruidEclipse4"], frame = "Eclipse_4" },
			},
		},
	})
end

TRB.Functions.AudioCues:Register("druid_general", {
	counters = {
		TRB.Forever.Templates.Classes:ComboPointAudioCueSource(),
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
})
