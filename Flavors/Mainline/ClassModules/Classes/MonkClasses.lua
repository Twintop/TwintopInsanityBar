local _, TRB = ...
TRB.Classes = TRB.Classes or {}
TRB.Classes.Mainline.Monk = TRB.Classes.Mainline.Monk or {}


---@class TRB.Classes.Mainline.Monk.BrewmasterSpells : TRB.Classes.SpecializationSpellsBase
--Baseline
---@field public cracklingJadeLightning TRB.Classes.SpellThreshold
---@field public expelHarm TRB.Classes.SpellThreshold
---@field public spinningCraneKick TRB.Classes.SpellThreshold
---@field public tigerPalm TRB.Classes.SpellThreshold
---@field public vivify TRB.Classes.SpellThreshold
--Class Talents
---@field public detox TRB.Classes.SpellThreshold
---@field public disable TRB.Classes.SpellThreshold
---@field public fortifyingBrew TRB.Classes.SpellBase
---@field public paralysis TRB.Classes.SpellThreshold
---@field public soothingMist TRB.Classes.SpellThreshold
--Spec Talents
---@field public blackOxBrew TRB.Classes.SpellBase
---@field public celestialBrew TRB.Classes.SpellBase
---@field public celestialInfusion TRB.Classes.SpellBase
---@field public fortifyingBrewDetermination TRB.Classes.SpellBase
---@field public invokeNiuzao TRB.Classes.SpellBase
---@field public kegSmash TRB.Classes.SpellThreshold
---@field public pressTheAdvantage TRB.Classes.SpellBase
---@field public purifyingBrew TRB.Classes.SpellBase
--Master of Harmony
---@field public endlessDraught TRB.Classes.SpellBase
TRB.Classes.Mainline.Monk.BrewmasterSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Monk.BrewmasterSpells.__index = TRB.Classes.Mainline.Monk.BrewmasterSpells

function TRB.Classes.Mainline.Monk.BrewmasterSpells:New()
	---@type TRB.Classes.SpecializationSpellsBase
	local base = TRB.Classes.SpecializationSpellsBase
	self = setmetatable(base:New(), TRB.Classes.Mainline.Monk.BrewmasterSpells) --[[@as TRB.Classes.Mainline.Monk.BrewmasterSpells]]

	-- Baseline Abilities
	self.cracklingJadeLightning = TRB.Classes.SpellThreshold:New({
		id = 117952,
		castId = 117952,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "cracklingJadeLightning",
		isTalent = false,
		baseline = true,
		hasCooldown = true,
		category = "offensive"
	})
	self.expelHarm = TRB.Classes.SpellComboPointThreshold:New({
		id = 322101,
		castId = 322101,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "expelHarm",
		hasCooldown = true,
		cooldown = 5,
		isTalent = false,
		baseline = true,
		rangeCheck = false,
		category = "defensive"
	})
	self.spinningCraneKick = TRB.Classes.SpellThreshold:New({
		id = 322729,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "spinningCraneKick",
		isTalent = false,
		baseline = true,
		category = "offensive"
	})
	self.tigerPalm = TRB.Classes.SpellComboPointThreshold:New({
		id = 100780,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "tigerPalm",
		isTalent = false,
		baseline = true,
		isSnowflake = true,
		category = "offensive"
	})
	self.vivify = TRB.Classes.SpellThreshold:New({
		id = 116670,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "vivify",
		isTalent = false,
		baseline = true,
		rangeCheck = false,
		category = "utility"
	})

	-- Monk Class Talents
	self.detox = TRB.Classes.SpellThreshold:New({
		id = 218164,
		castId = 218164,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "detox",
		hasCooldown = true,
		cooldown = 8,
		isTalent = true,
		rangeCheck = false,
		category = "utility"
	})
	self.disable = TRB.Classes.SpellThreshold:New({
		id = 116095,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "disable",
		hasCooldown = false,
		isTalent = true,
		category = "utility"
	})
	self.fortifyingBrew = TRB.Classes.SpellBase:New({
		id = 115203,
		talentId = 388917,
		isTalent = true,
		hasCooldown = true,
		offGcd = true
	})
	self.paralysis = TRB.Classes.SpellThreshold:New({
		id = 115078,
		castId = 115078,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "paralysis",
		hasCooldown = true,
		cooldown = 45,
		isTalent = true,
		category = "utility"
	})
	self.soothingMist = TRB.Classes.SpellThreshold:New({
		id = 115175,
		primaryResourceType = Enum.PowerType.Energy,
		primaryResourceTypeProperty = "costPerSec",
		settingKey = "soothingMist",
		isTalent = true,
		rangeCheck = false,
		category = "utility"
	})

	-- Brewmaster Spec Talents
	self.blackOxBrew = TRB.Classes.SpellBase:New({
		id = 115399,
		isTalent = true,
		hasCooldown = true,
		offGcd = true
	})
	self.celestialBrew = TRB.Classes.SpellBase:New({
		id = 322507,
		isTalent = true,
		hasCooldown = true,
		hasCharges = true,
		maxCharges = 1
	})
	self.celestialInfusion = TRB.Classes.SpellBase:New({
		id = 1241059,
		isTalent = true,
		hasCooldown = true,
		hasCharges = true,
		maxCharges = 1
	})
	self.fortifyingBrewDetermination = TRB.Classes.SpellBase:New({
		id = 322960,
		isTalent = true
	})
	self.invokeNiuzao = TRB.Classes.SpellBase:New({
		id = 132578,
		isTalent = true,
		hasCooldown = true,
		cooldown = 180,
		duration = 25
	})
	self.kegSmash = TRB.Classes.SpellThreshold:New({
		id = 121253,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "kegSmash",
		hasCooldown = true,
		hasCharges = true,
		isTalent = true,
		category = "offensive"
	})
	self.pressTheAdvantage = TRB.Classes.SpellBase:New({
		id = 418359,
		isTalent = true
	})
	self.purifyingBrew = TRB.Classes.SpellBase:New({
		id = 119582,
		isTalent = true,
		hasCooldown = true,
		hasCharges = true,
		maxCharges = 2
	})

	-- Master of Harmony
	self.endlessDraught = TRB.Classes.SpellBase:New({
		id = 450892,
		isTalent = true,
		maxChargesMod = 1
	})

	return self
end

---Fills barTextVariables for Brewmaster Monk options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Monk.BrewmasterSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Monk.BrewmasterSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.BrewmasterSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#blackOxBrew", icon = spells.blackOxBrew.icon, description = spells.blackOxBrew.name, printInSettings = true },
		{ variable = "#celestialBrew", icon = spells.celestialBrew.icon, description = spells.celestialBrew.name, printInSettings = true },
		{ variable = "#celestialInfusion", icon = spells.celestialInfusion.icon, description = spells.celestialInfusion.name, printInSettings = true },
		{ variable = "#fortifyingBrew", icon = spells.fortifyingBrew.icon, description = spells.fortifyingBrew.name, printInSettings = true },
		{ variable = "#niuzao", icon = spells.invokeNiuzao.icon, description = L["MonkBrewmasterBarTextIcon_niuzao"], printInSettings = true },
		{ variable = "#purifyingBrew", icon = spells.purifyingBrew.icon, description = spells.purifyingBrew.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$energy", description = L["MonkBrewmasterBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["MonkBrewmasterBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["MonkBrewmasterBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },

		{ variable = "$stagger", description = L["MonkBrewmasterBarTextVariable_stagger"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$staggerPercent", description = L["MonkBrewmasterBarTextVariable_staggerPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },

		{ variable = "$niuzaoTime", description = L["MonkBrewmasterBarTextVariable_niuzaoTime"], printInSettings = true, color = false },

		{ variable = "$purifyingBrewCharges", description = L["MonkBrewmasterBarTextVariable_purifyingBrewCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$purifyingBrewTime", description = L["MonkBrewmasterBarTextVariable_purifyingBrewTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$celestialBrewCharges", description = L["MonkBrewmasterBarTextVariable_celestialBrewCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$celestialBrewTime", description = L["MonkBrewmasterBarTextVariable_celestialBrewTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$celestialInfusionCharges", description = L["MonkBrewmasterBarTextVariable_celestialInfusionCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$celestialInfusionTime", description = L["MonkBrewmasterBarTextVariable_celestialInfusionTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$fortifyingBrewTime", description = L["MonkBrewmasterBarTextVariable_fortifyingBrewTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$blackOxBrewTime", description = L["MonkBrewmasterBarTextVariable_blackOxBrewTime"], printInSettings = true, color = false, secret = true },
	})
end

---Gets built-in castbar channel tick profiles for Brewmaster, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Monk.BrewmasterSpells.GetCastbarTickProfiles()
	return {
		-- Soothing Mist
		[115175] = { mode = "fixedCount", baseDuration = 8, tickCount = 8, chains = true },
		-- Crackling Jade Lightning
		[117952] = { mode = "fixedCount", baseDuration = 3, tickCount = 5, firstTickAtStart = true, chains = true },
		-- Spinning Crane Kick
		[322729] = { mode = "fixedCount", baseDuration = 1.5, tickCount = 4, firstTickAtStart = true },
	}
end

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.Monk.BrewmasterSpells.thresholdSnowflakes = {
	steadySpells = {
		tigerPalm = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Monk.BrewmasterSpells]]
			-- Press the Advantage is passive and replaces Tiger Palm, so there's nothing left to cast.
			if line.data.talents:IsTalentActive(spells.pressTheAdvantage) then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
	},
}


---@class TRB.Classes.Mainline.Monk.MistweaverSpells : TRB.Classes.Mainline.Healer.HealerSpells
---@field public risingSunKick TRB.Classes.SpellBase
---@field public soothingMist TRB.Classes.SpellBase
---@field public vivaciousVivification TRB.Classes.SpellBase
---@field public sereneSurge TRB.Classes.SpellBase
---@field public envelopingMist TRB.Classes.SpellBase
---@field public vivify TRB.Classes.SpellBase
---@field public heartOfTheJadeSerpent TRB.Classes.SpellBase
---@field public rushingWindKick TRB.Classes.SpellBase
---@field public sheilunsGift TRB.Classes.SpellBase
TRB.Classes.Mainline.Monk.MistweaverSpells = setmetatable({}, {__index = TRB.Classes.Mainline.Healer.HealerSpells})
TRB.Classes.Mainline.Monk.MistweaverSpells.__index = TRB.Classes.Mainline.Monk.MistweaverSpells

function TRB.Classes.Mainline.Monk.MistweaverSpells:New()
	---@type TRB.Classes.Mainline.Healer.HealerSpells
	local base = TRB.Classes.Mainline.Healer.HealerSpells
	self = setmetatable(base:New(), TRB.Classes.Mainline.Monk.MistweaverSpells) --[[@as TRB.Classes.Mainline.Monk.MistweaverSpells]]

	self.risingSunKick = TRB.Classes.SpellBase:New({
		id = 107428,
		baseline = true,
	})
	self.vivify = TRB.Classes.SpellBase:New({
		id = 116670,
		baseline = true,
	})

	-- Monk Class Talents		
	self.soothingMist = TRB.Classes.SpellBase:New({
		id = 115175,
		isTalent = true,
		primaryResourceType = Enum.PowerType.Mana,
		primaryResourceTypeProperty = "costPerSec"
	})
	self.vivaciousVivification = TRB.Classes.SpellBase:New({
		id = 392883,
		talentId = 388812,
		isTalent = true,
		duration = 20
	})
	self.sereneSurge = TRB.Classes.SpellBase:New({
		id = 1266735,
		talentId = 1266734,
		isTalent = true,
		duration = 20
	})

	-- Mistweaver Spec Talents
	self.envelopingMist = TRB.Classes.SpellBase:New({
		id = 124682,
		isTalent = true,
	})
	self.rushingWindKick = TRB.Classes.SpellBase:New({
		id = 467307,
		isTalent = true,
	})

	-- Conduit of the Celestials
	self.heartOfTheJadeSerpent = TRB.Classes.SpellBase:New({
		id = 443421,
		talentId = 443294,
		isTalent = true,
	})

	self.sheilunsGift = TRB.Classes.SpellBase:New({
		id = 399491,
		isTalent = true,
	})

	return self
end

---Fills barTextVariables for Mistweaver Monk options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Monk.MistweaverSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Monk.MistweaverSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.MistweaverSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#hotjs", icon = spells.heartOfTheJadeSerpent.icon, description = spells.heartOfTheJadeSerpent.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["MonkMistweaverBarTextVariable_mana"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["MonkMistweaverBarTextVariable_manaPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resourcePercent", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["MonkMistweaverBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["MonkMistweaverBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },
	})
end

---Gets built-in castbar channel tick profiles for Mistweaver, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Monk.MistweaverSpells.GetCastbarTickProfiles()
	return {
		-- Spinning Crane Kick
		[101546] = { mode = "fixedCount", baseDuration = 1.5, tickCount = 4, firstTickAtStart = true },
		-- Soothing Mist
		[115175] = { mode = "fixedCount", baseDuration = 12, tickCount = 12, chains = true },
		-- Crackling Jade Lightning
		[117952] = { mode = "fixedCount", baseDuration = 4, tickCount = 5, firstTickAtStart = true, chains = true },
		-- Celestial Conduit
		[443028] = { mode = "fixedCount", baseDuration = 4, tickCount = 5, firstTickAtStart = true },
	}
end


---@class TRB.Classes.Mainline.Monk.WindwalkerSpells : TRB.Classes.SpecializationSpellsBase
---@field public ancientArts TRB.Classes.SpellBase
---@field public strikeOfTheWindlord TRB.Classes.SpellBase
---@field public danceOfChiJi TRB.Classes.SpellBase
---@field public revolvingWhirl TRB.Classes.SpellBase
---@field public combatWisdom TRB.Classes.SpellBase
---@field public heartOfTheJadeSerpent TRB.Classes.SpellBase
---@field public yulonsAvatar TRB.Classes.SpellBase
---@field public communionWithWind TRB.Classes.SpellBase
---@field public whirlingDragonPunch TRB.Classes.SpellBase
---@field public hitCombo TRB.Classes.SpellBase
---@field public zenith TRB.Classes.SpellBase
---@field public zenithStomp TRB.Classes.SpellBase
---@field public blackoutKick TRB.Classes.SpellComboPoint
---@field public spinningCraneKick TRB.Classes.SpellComboPoint
---@field public risingSunKick TRB.Classes.SpellComboPoint
---@field public fistsOfFury TRB.Classes.SpellComboPoint
---@field public cracklingJadeLightning TRB.Classes.SpellThreshold
---@field public vivify TRB.Classes.SpellThreshold
---@field public detox TRB.Classes.SpellThreshold
---@field public disable TRB.Classes.SpellThreshold
---@field public paralysis TRB.Classes.SpellThreshold
---@field public soothingMist TRB.Classes.SpellThreshold
---@field public expelHarm TRB.Classes.SpellComboPointThreshold
---@field public tigerPalm TRB.Classes.SpellComboPointThreshold
TRB.Classes.Mainline.Monk.WindwalkerSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Monk.WindwalkerSpells.__index = TRB.Classes.Mainline.Monk.WindwalkerSpells

function TRB.Classes.Mainline.Monk.WindwalkerSpells:New()
	---@type TRB.Classes.SpecializationSpellsBase
	local base = TRB.Classes.SpecializationSpellsBase
	self = setmetatable(base:New(), TRB.Classes.Mainline.Monk.WindwalkerSpells) --[[@as TRB.Classes.Mainline.Monk.WindwalkerSpells]]

	-- Monk Class Baseline Abilities
	self.blackoutKick = TRB.Classes.SpellComboPoint:New({
		id = 100784,
		comboPoints = 1,
		isTalent = false,
		baseline = true
	})
	self.cracklingJadeLightning = TRB.Classes.SpellThreshold:New({
		id = 117952,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "cracklingJadeLightning",
		isTalent = false,
		baseline = true,
		category = "offensive"
	})
	self.expelHarm = TRB.Classes.SpellComboPointThreshold:New({
		id = 322101,
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 1,
		settingKey = "expelHarm",
		hasCooldown = true,
		cooldown = 15,
		isTalent = false,
		baseline = true,
		isSnowflake = true,
		rangeCheck = false,
		category = "defensive"
	})
	self.spinningCraneKick = TRB.Classes.SpellComboPoint:New({
		id = 101546,
		comboPoints = 2,
		isTalent = false,
		baseline = true
	})
	self.tigerPalm = TRB.Classes.SpellComboPointThreshold:New({
		id = 100780,
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 2,
		settingKey = "tigerPalm",
		isTalent = false,
		baseline = true,
		category = "offensive"
	})
	self.vivify = TRB.Classes.SpellThreshold:New({
		id = 116670,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "vivify",
		isTalent = false,
		baseline = true,
		rangeCheck = false,
		category = "utility"
	})

	-- Windwalker Spec Baseline Abilities

	-- Monk Class Talents
	self.combatWisdom = TRB.Classes.SpellBase:New({
		id = 121817,
		isTalent = true
	})
	self.risingSunKick = TRB.Classes.SpellComboPoint:New({
		id = 107428,
		comboPoints = 2,
		isTalent = true,
		baseline = true
	})
	self.detox = TRB.Classes.SpellThreshold:New({
		id = 218164,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "detox",
		hasCooldown = true,
		cooldown = 8,
		isTalent = true,
		category = "utility"
	})
	self.disable = TRB.Classes.SpellThreshold:New({
		id = 116095,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "disable",
		hasCooldown = false,
		isTalent = true,
		category = "utility"
	})
	self.paralysis = TRB.Classes.SpellThreshold:New({
		id = 115078,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "paralysis",
		hasCooldown = true,
		cooldown = 45,
		isTalent = true,
		category = "utility"
	})
	self.ancientArts = TRB.Classes.SpellBase:New({
		id = 344359,
		cooldownMod = -15,
		isTalent = true,
	})
	self.soothingMist = TRB.Classes.SpellThreshold:New({
		id = 115175,
		primaryResourceType = Enum.PowerType.Energy,
		primaryResourceTypeProperty = "costPerSec",
		settingKey = "soothingMist",
		isTalent = true,
		rangeCheck = false,
		category = "utility"
	})

	-- Windwalker Spec Talent Abilities

	self.fistsOfFury = TRB.Classes.SpellComboPoint:New({
		id = 113656,
		comboPoints = 3,
		isTalent = true
	})

	-- Talents
	self.strikeOfTheWindlord = TRB.Classes.SpellBase:New({
		id = 392983,
		hasCooldown = true,
		handTimedCooldown = true,
		isTalent = true,
		cooldown = 30 -- Tooltip lies and says it is 35 as of 2026-03-02
	})
	self.whirlingDragonPunch = TRB.Classes.SpellBase:New({
		id = 152175,
		hasCooldown = true,
		handTimedCooldown = true,
		isTalent = true,
		cooldown = 30 -- Tooltip lies and says it is 35 as of 2026-03-02
	})
	self.communionWithWind = TRB.Classes.SpellBase:New({
		id = 451576,
		isTalent = true,
		cooldownMod = -5
	})
	self.danceOfChiJi = TRB.Classes.SpellBase:New({
		id = 322729,
		talentId = 325201,
		isTalent = true
	})
	-- Strike of the Windlord and Whirling Dragon Punch can activate Dance of Chi-Ji.
	self.revolvingWhirl = TRB.Classes.SpellBase:New({
		id = 451524,
		isTalent = true
	})
	self.hitCombo = TRB.Classes.SpellBase:New({
		id = 196741,
		talentId = 196740,
		isTalent = true,
		duration = 30,
		maxStacks = 5,
		-- Casts that trigger Mastery: Combo Strikes; repeating the last one drops Hit Combo.
		comboStrikeIds = {
			[100780] = true,	-- Tiger Palm
			[100784] = true,	-- Blackout Kick
			[101546] = true,	-- Spinning Crane Kick
			[107428] = true,	-- Rising Sun Kick
			[113656] = true,	-- Fists of Fury
			[117952] = true,	-- Crackling Jade Lightning
			[152175] = true,	-- Whirling Dragon Punch
			[322109] = true,	-- Touch of Death
			[392983] = true,	-- Strike of the Windlord
			[443028] = true,	-- Celestial Conduit
			[467307] = true,	-- Rushing Wind Kick
			[1217413] = true,	-- Slicing Winds
			[1249625] = true,	-- Zenith
			[1272696] = true,	-- Zenith Stomp
		}
	})
	self.zenith = TRB.Classes.SpellBase:New({
		id = 1249625,
		isTalent = true
	})
	self.zenithStomp = TRB.Classes.SpellBase:New({
		id = 1272696,
		talentId = 1272694,
		isTalent = true
	})

	-- Conduit of the Celestials
	self.heartOfTheJadeSerpent = TRB.Classes.SpellBase:New({
		id = 443421,
		talentId = 443294,
		isTalent = true,
		duration = 6 -- 8 seconds on the buff (443421), less the 2 the Windwalker passive (1258122) takes off
	})
	self.yulonsAvatar = TRB.Classes.SpellBase:New({
		id = 1262667,
		isTalent = true,
		heartOfTheJadeSerpentDuration = 4
	})

	return self
end

---Fills barTextVariables for Windwalker Monk options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Monk.WindwalkerSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Monk.WindwalkerSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.WindwalkerSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#blackoutKick", icon = spells.blackoutKick.icon, description = spells.blackoutKick.name, printInSettings = true },
		{ variable = "#cracklingJadeLightning", icon = spells.cracklingJadeLightning.icon, description = spells.cracklingJadeLightning.name, printInSettings = true },
		{ variable = "#cjl", icon = spells.cracklingJadeLightning.icon, description = spells.cracklingJadeLightning.name, printInSettings = false },
		{ variable = "#danceOfChiJi", icon = spells.danceOfChiJi.icon, description = spells.danceOfChiJi.name, printInSettings = true },
		{ variable = "#detox", icon = spells.detox.icon, description = spells.detox.name, printInSettings = true },
		{ variable = "#disable", icon = spells.disable.icon, description = spells.disable.name, printInSettings = true },
		{ variable = "#expelHarm", icon = spells.expelHarm.icon, description = spells.expelHarm.name, printInSettings = true },
		{ variable = "#fistsOfFury", icon = spells.fistsOfFury.icon, description = spells.fistsOfFury.name, printInSettings = true },
		{ variable = "#fof", icon = spells.fistsOfFury.icon, description = spells.fistsOfFury.name, printInSettings = false },
		{ variable = "#hitCombo", icon = spells.hitCombo.icon, description = spells.hitCombo.name, printInSettings = true },
		{ variable = "#hotjs", icon = spells.heartOfTheJadeSerpent.icon, description = spells.heartOfTheJadeSerpent.name, printInSettings = true },
		{ variable = "#paralysis", icon = spells.paralysis.icon, description = spells.paralysis.name, printInSettings = true },
		{ variable = "#risingSunKick", icon = spells.risingSunKick.icon, description = spells.risingSunKick.name, printInSettings = true },
		{ variable = "#rsk", icon = spells.risingSunKick.icon, description = spells.risingSunKick.name, printInSettings = false },
		{ variable = "#spinningCraneKick", icon = spells.spinningCraneKick.icon, description = spells.spinningCraneKick.name, printInSettings = true },
		{ variable = "#sck", icon = spells.spinningCraneKick.icon, description = spells.spinningCraneKick.name, printInSettings = false },
		{ variable = "#strikeOfTheWindlord", icon = spells.strikeOfTheWindlord.icon, description = spells.strikeOfTheWindlord.name, printInSettings = true },
		{ variable = "#tigerPalm", icon = spells.tigerPalm.icon, description = spells.tigerPalm.name, printInSettings = true },
		{ variable = "#vivify", icon = spells.vivify.icon, description = spells.vivify.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$energy", description = L["MonkWindwalkerBarTextVariable_energy"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$energyMax", description = L["MonkWindwalkerBarTextVariable_energyMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["MonkWindwalkerBarTextVariable_casting"], printInSettings = false, color = false, category = varCategory.RESOURCES },
		
		{ variable = "$chi", description = L["MonkWindwalkerBarTextVariable_chi"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$chiMax", description = L["MonkWindwalkerBarTextVariable_chiMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },

		{ variable = "$hitComboStacks", description = L["MonkWindwalkerBarTextVariable_hitComboStacks"], printInSettings = true, color = false },
		{ variable = "$hitComboTime", description = L["MonkWindwalkerBarTextVariable_hitComboTime"], printInSettings = true, color = false },
	})
end

---Gets built-in castbar channel tick profiles for Windwalker, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Monk.WindwalkerSpells.GetCastbarTickProfiles()
	return {
		-- Spinning Crane Kick
		[101546] = { mode = "fixedCount", baseDuration = 1.5, tickCount = 4, firstTickAtStart = true },
		-- Soothing Mist
		[115175] = { mode = "fixedCount", baseDuration = 8, tickCount = 8, chains = true },
		-- Crackling Jade Lightning
		[117952] = { mode = "fixedCount", baseDuration = 4, tickCount = 5, firstTickAtStart = true, chains = true },
		-- Fists of Fury
		[113656] = { mode = "fixedCount", baseDuration = 4, tickCount = 5, firstTickAtStart = true },
		-- Celestial Conduit
		[443028] = { mode = "fixedCount", baseDuration = 4, tickCount = 5, firstTickAtStart = true },
	}
end

---@type TRB.Classes.ThresholdSnowflakes
TRB.Classes.Mainline.Monk.WindwalkerSpells.thresholdSnowflakes = {
	steadySpells = {
		expelHarm = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Monk.WindwalkerSpells]]
			if line.data.talents:IsTalentActive(spells.combatWisdom) then
				line:Hide()
			else
				line:ColorByCooldown()
			end
		end,
	},
	finisher = TRB.Classes.ThresholdLine.UnusableWithoutComboPoints,
}


--[[
    BarGroups Factory for Monk
    Creates the appropriate BarGroup instances for each Monk specialization.
    
    Brewmaster: Primary bar (N=1) + Stagger bar (N=1 with thresholds)
    Mistweaver: Primary bar (N=1) only
    Windwalker: Primary bar (N=1) + Chi (N=5-6)
]]

---@class TRB.Classes.Mainline.Monk.BarGroupsFactory
TRB.Classes.Mainline.Monk.BarGroupsFactory = {}
TRB.Classes.Mainline.Monk.BarGroupsFactory.__index = TRB.Classes.Mainline.Monk.BarGroupsFactory

---Creates BarGroup instances for the specified Monk specialization
---@param specId integer # 1=Brewmaster, 2=Mistweaver, 3=Windwalker
---@return table<string, TRB.Classes.BarGroup> # Table of bar groups keyed by name
function TRB.Classes.Mainline.Monk.BarGroupsFactory:CreateForSpec(specId)
    local barGroups = {}

    if specId == 1 then -- Brewmaster
        -- Primary Energy bar (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Stagger bar (1 node with thresholds) - custom bar type
        barGroups.stagger = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Stagger",
            1,
            false -- not primary
        )

        -- Brews bar (up to 6 nodes) - custom bar type
        barGroups.brews = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Brews",
            6,
            false -- not primary
        )

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )

    elseif specId == 2 then -- Mistweaver
        -- Primary Mana bar only (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )

    elseif specId == 3 then -- Windwalker
        -- Primary Energy bar (1 node)
        barGroups.primary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame",
            1,
            true -- isPrimary
        )

        -- Chi (5 nodes by default, can be 6 with talents)
        -- Secondary bars are parented to UIParent for independent visibility
        barGroups.secondary = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_ComboPoint",
            5,
            false -- not primary
        )

        -- Health bar (1 node)
        barGroups.health = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Health",
            1,
            false -- not primary
        )
    end

    return barGroups
end

---Gets the bar group configuration for a spec
---@param specId integer
---@return table # Configuration describing the bar groups for this spec
function TRB.Classes.Mainline.Monk.BarGroupsFactory:GetSpecConfiguration(specId)
    if specId == 1 then -- Brewmaster
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Energy"
            },
            stagger = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Stagger",
                isCustomBar = true
            },
            brews = {
                maxNodes = 6,
                isPrimary = false,
                resourceType = "Brews",
                isCustomBar = true
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            }
        }
    elseif specId == 2 then -- Mistweaver
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Mana"
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            }
        }
    elseif specId == 3 then -- Windwalker
        return {
            primary = {
                maxNodes = 1,
                isPrimary = true,
                resourceType = "Energy"
            },
            secondary = {
                maxNodes = 5,
                isPrimary = false,
                resourceType = "Chi"
            },
            health = {
                maxNodes = 1,
                isPrimary = false,
                resourceType = "Health"
            }
        }
    end

    return {}
end

-- Register barTextVariables fillers for cross-class options panel support
TRB.Data.barTextVariablesRegistry = TRB.Data.barTextVariablesRegistry or {}
TRB.Data.barTextVariablesRegistry["monk_brewmaster"] = TRB.Classes.Mainline.Monk.BrewmasterSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["monk_mistweaver"] = TRB.Classes.Mainline.Monk.MistweaverSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["monk_windwalker"] = TRB.Classes.Mainline.Monk.WindwalkerSpells.FillBarTextVariables

-- Register built-in castbar channel tick profiles for spec default settings
TRB.Data.castbarTickProfilesRegistry = TRB.Data.castbarTickProfilesRegistry or {}
TRB.Data.castbarTickProfilesRegistry["monk_brewmaster"] = TRB.Classes.Mainline.Monk.BrewmasterSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["monk_mistweaver"] = TRB.Classes.Mainline.Monk.MistweaverSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["monk_windwalker"] = TRB.Classes.Mainline.Monk.WindwalkerSpells.GetCastbarTickProfiles

-- Register audio cue vocabularies
do
	local L = TRB.Localization

	TRB.Functions.AudioCues:Register("monk_windwalker", {
		builtIns = {
			{
				id = "danceOfChiJi",
				label = L["MonkWindwalkerAudioDanceOfChiJi"],
				trigger = L["MonkWindwalkerAudioTriggerDanceOfChiJi"],
				tooltip = L["MonkWindwalkerAudioDanceOfChiJiTooltip"],
			},
		},
		counters = {
			{
				id = "chi",
				label = L["MonkAudioCueSourceChi"],
				description = L["MonkAudioCueSourceChiDescription"],
				sliderLabel = L["MonkChiThresholdSliderTitle"],
				defaultName = L["MonkAudioCueChiDefaultName"],
				min = 0,
				max = 6,
				step = 1,
				decimals = 0,
				compare = "atLeast",
				requiresCombat = true,
				legacyIds = { "chiThreshold1", "chiThreshold2", "chiThreshold3" },
				defaultCues = {
					{
						id = "chiThreshold1",
						name = L["MonkAudioChiThreshold1"],
						enabled = false,
						sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
						soundName = L["LSMSoundBoxingArenaGong"],
						thresholdValue = 3,
					},
					{
						id = "chiThreshold2",
						name = L["MonkAudioChiThreshold2"],
						enabled = false,
						sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
						soundName = L["LSMSoundBoxingArenaGong"],
						thresholdValue = 5,
					},
					{
						id = "chiThreshold3",
						name = L["MonkAudioChiThreshold3"],
						enabled = false,
						sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
						soundName = L["LSMSoundBoxingArenaGong"],
						thresholdValue = 6,
					},
				},
			},
			{
				id = "hitComboStacks",
				label = L["MonkWindwalkerAudioCueSourceHitCombo"],
				description = L["MonkWindwalkerAudioCueSourceHitComboDescription"],
				sliderLabel = L["MonkWindwalkerAudioHitComboThresholdSliderTitle"],
				defaultName = L["MonkWindwalkerAudioCueHitComboDefaultName"],
				-- Exact, not atLeast: stacks only climb by one or reset, so 0 can mean the buff was lost.
				min = 0,
				max = 5,
				step = 1,
				decimals = 0,
				compare = "exact",
				requiresCombat = true,
			},
		},
	})
end

-- Spec descriptors: the traits Core needs to know about these specs (see Core\Classes\SpecDescriptor.lua).
-- Everything class-specific that shared code used to hard-code by class/spec id is declared here instead.
do
	local L = TRB.Localization
	local SpecDescriptor = TRB.Classes.SpecDescriptor
	SpecDescriptor:Declare("monk_brewmaster", {
		customBars = { "stagger", "brews" },
		cooldownSpells = { "purifyingBrew", "celestialBrew", "celestialInfusion", "fortifyingBrew", "blackOxBrew" },
		barTextAnchorFrames = {
			stagger = { { label = L["Stagger"], frame = "ComboPoint_1" } },
			brews = {
				{ label = L["PurifyingBrewCharge1"], frame = "PurifyingBrew_1" }, { label = L["PurifyingBrewCharge2"], frame = "PurifyingBrew_2" },
				{ label = L["CelestialBrewCharge1"], frame = "CelestialBrew_1" }, { label = L["CelestialBrewCharge2"], frame = "CelestialBrew_2" },
				{ label = L["CelestialInfusionCharge1"], frame = "CelestialInfusion_1" }, { label = L["CelestialInfusionCharge2"], frame = "CelestialInfusion_2" },
				{ label = L["FortifyingBrew"], frame = "FortifyingBrew" }, { label = L["BlackOxBrew"], frame = "BlackOxBrew" },
			},
		},
	})
	SpecDescriptor:Declare("monk_mistweaver", {
		manaBar = true,
	})
	SpecDescriptor:Declare("monk_windwalker", {
		secondary = { exportable = true },
		empowerCastbar = true,
		barTextAnchorFrames = {
			secondary = {
				{ label = L["Chi1"], frame = "ComboPoint_1" }, { label = L["Chi2"], frame = "ComboPoint_2" }, { label = L["Chi3"], frame = "ComboPoint_3" }, { label = L["Chi4"], frame = "ComboPoint_4" },
				{ label = L["Chi5"], frame = "ComboPoint_5" }, { label = L["Chi6"], frame = "ComboPoint_6" },
			},
		},
	})
end
