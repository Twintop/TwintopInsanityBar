local _, TRB = ...
local L = TRB.Localization

-- Monk (Mainline): Energy with Stagger and brew bars for Brewmaster, Mana for Mistweaver, and Energy with Chi for Windwalker.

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

---Adds the Brewmaster abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Monk.BrewmasterSpells
local function FillBrewmasterSpells(spells)
	-- Baseline Abilities
	spells.cracklingJadeLightning = TRB.Classes.SpellThreshold:New({
		id = 117952,
		castId = 117952,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "cracklingJadeLightning",
		isTalent = false,
		baseline = true,
		hasCooldown = true,
		category = "offensive"
	})
	spells.expelHarm = TRB.Classes.SpellComboPointThreshold:New({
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
	spells.spinningCraneKick = TRB.Classes.SpellThreshold:New({
		id = 322729,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "spinningCraneKick",
		isTalent = false,
		baseline = true,
		category = "offensive"
	})
	spells.tigerPalm = TRB.Classes.SpellComboPointThreshold:New({
		id = 100780,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "tigerPalm",
		isTalent = false,
		baseline = true,
		isSnowflake = true,
		category = "offensive"
	})
	spells.vivify = TRB.Classes.SpellThreshold:New({
		id = 116670,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "vivify",
		isTalent = false,
		baseline = true,
		rangeCheck = false,
		category = "utility"
	})

	-- Monk Class Talents
	spells.detox = TRB.Classes.SpellThreshold:New({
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
	spells.disable = TRB.Classes.SpellThreshold:New({
		id = 116095,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "disable",
		hasCooldown = false,
		isTalent = true,
		category = "utility"
	})
	spells.fortifyingBrew = TRB.Classes.SpellBase:New({
		id = 115203,
		talentId = 388917,
		isTalent = true,
		hasCooldown = true,
		offGcd = true
	})
	spells.paralysis = TRB.Classes.SpellThreshold:New({
		id = 115078,
		castId = 115078,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "paralysis",
		hasCooldown = true,
		cooldown = 45,
		isTalent = true,
		category = "utility"
	})
	spells.soothingMist = TRB.Classes.SpellThreshold:New({
		id = 115175,
		primaryResourceType = Enum.PowerType.Energy,
		primaryResourceTypeProperty = "costPerSec",
		settingKey = "soothingMist",
		isTalent = true,
		rangeCheck = false,
		category = "utility"
	})

	-- Brewmaster Spec Talents
	spells.blackOxBrew = TRB.Classes.SpellBase:New({
		id = 115399,
		isTalent = true,
		hasCooldown = true,
		offGcd = true
	})
	spells.celestialBrew = TRB.Classes.SpellBase:New({
		id = 322507,
		isTalent = true,
		hasCooldown = true,
		hasCharges = true,
		maxCharges = 1
	})
	spells.celestialInfusion = TRB.Classes.SpellBase:New({
		id = 1241059,
		isTalent = true,
		hasCooldown = true,
		hasCharges = true,
		maxCharges = 1
	})
	spells.fortifyingBrewDetermination = TRB.Classes.SpellBase:New({
		id = 322960,
		isTalent = true
	})
	spells.invokeNiuzao = TRB.Classes.SpellBase:New({
		id = 132578,
		isTalent = true,
		hasCooldown = true,
		cooldown = 180,
		duration = 25
	})
	spells.kegSmash = TRB.Classes.SpellThreshold:New({
		id = 121253,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "kegSmash",
		hasCooldown = true,
		hasCharges = true,
		isTalent = true,
		category = "offensive"
	})
	spells.pressTheAdvantage = TRB.Classes.SpellBase:New({
		id = 418359,
		isTalent = true
	})
	spells.purifyingBrew = TRB.Classes.SpellBase:New({
		id = 119582,
		isTalent = true,
		hasCooldown = true,
		hasCharges = true,
		maxCharges = 2
	})

	-- Master of Harmony
	spells.endlessDraught = TRB.Classes.SpellBase:New({
		id = 450892,
		isTalent = true,
		maxChargesMod = 1
	})
end

---Brewmaster's own bar text values.
---@return table[]
local function BrewmasterBarTextValues()
	local varCategory = TRB.Functions.BarText.VariableCategory
	return {
		{ variable = "$stagger", description = L["MonkBrewmasterBarTextVariable_stagger"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$staggerPercent", description = L["MonkBrewmasterBarTextVariable_staggerPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$niuzaoTime", timer = "invokeNiuzao", description = L["MonkBrewmasterBarTextVariable_niuzaoTime"], printInSettings = true, color = false },
		{ variable = "$purifyingBrewCharges", description = L["MonkBrewmasterBarTextVariable_purifyingBrewCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$purifyingBrewTime", description = L["MonkBrewmasterBarTextVariable_purifyingBrewTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$celestialBrewCharges", description = L["MonkBrewmasterBarTextVariable_celestialBrewCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$celestialBrewTime", description = L["MonkBrewmasterBarTextVariable_celestialBrewTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$celestialInfusionCharges", description = L["MonkBrewmasterBarTextVariable_celestialInfusionCharges"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$celestialInfusionTime", description = L["MonkBrewmasterBarTextVariable_celestialInfusionTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$fortifyingBrewTime", description = L["MonkBrewmasterBarTextVariable_fortifyingBrewTime"], printInSettings = true, color = false, secret = true },
		{ variable = "$blackOxBrewTime", description = L["MonkBrewmasterBarTextVariable_blackOxBrewTime"], printInSettings = true, color = false, secret = true },
	}
end

---Gets built-in castbar channel tick profiles for Brewmaster, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function BrewmasterTickProfiles()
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
local brewmasterSnowflakes = {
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

---@class TRB.Classes.Mainline.Monk.MistweaverSpells : TRB.Classes.SpecializationSpellsBase
---@field public risingSunKick TRB.Classes.SpellBase
---@field public soothingMist TRB.Classes.SpellBase
---@field public vivaciousVivification TRB.Classes.SpellBase
---@field public sereneSurge TRB.Classes.SpellBase
---@field public envelopingMist TRB.Classes.SpellBase
---@field public vivify TRB.Classes.SpellBase
---@field public heartOfTheJadeSerpent TRB.Classes.SpellBase
---@field public rushingWindKick TRB.Classes.SpellBase
---@field public sheilunsGift TRB.Classes.SpellBase

---Adds the Mistweaver abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Monk.MistweaverSpells
local function FillMistweaverSpells(spells)
	spells.risingSunKick = TRB.Classes.SpellBase:New({
		id = 107428,
		baseline = true,
	})
	spells.vivify = TRB.Classes.SpellBase:New({
		id = 116670,
		baseline = true,
	})

	-- Monk Class Talents		
	spells.soothingMist = TRB.Classes.SpellBase:New({
		id = 115175,
		isTalent = true,
		primaryResourceType = Enum.PowerType.Mana,
		primaryResourceTypeProperty = "costPerSec"
	})
	spells.vivaciousVivification = TRB.Classes.SpellBase:New({
		id = 392883,
		talentId = 388812,
		isTalent = true,
		duration = 20
	})
	spells.sereneSurge = TRB.Classes.SpellBase:New({
		id = 1266735,
		talentId = 1266734,
		isTalent = true,
		duration = 20
	})

	-- Mistweaver Spec Talents
	spells.envelopingMist = TRB.Classes.SpellBase:New({
		id = 124682,
		isTalent = true,
	})
	spells.rushingWindKick = TRB.Classes.SpellBase:New({
		id = 467307,
		isTalent = true,
	})

	-- Conduit of the Celestials
	spells.heartOfTheJadeSerpent = TRB.Classes.SpellBase:New({
		id = 443421,
		talentId = 443294,
		isTalent = true,
	})

	spells.sheilunsGift = TRB.Classes.SpellBase:New({
		id = 399491,
		isTalent = true,
	})
end

---Gets built-in castbar channel tick profiles for Mistweaver, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function MistweaverTickProfiles()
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

---Adds the Windwalker abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Monk.WindwalkerSpells
local function FillWindwalkerSpells(spells)
	-- Monk Class Baseline Abilities
	spells.blackoutKick = TRB.Classes.SpellComboPoint:New({
		id = 100784,
		comboPoints = 1,
		isTalent = false,
		baseline = true
	})
	spells.cracklingJadeLightning = TRB.Classes.SpellThreshold:New({
		id = 117952,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "cracklingJadeLightning",
		isTalent = false,
		baseline = true,
		category = "offensive"
	})
	spells.expelHarm = TRB.Classes.SpellComboPointThreshold:New({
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
	spells.spinningCraneKick = TRB.Classes.SpellComboPoint:New({
		id = 101546,
		comboPoints = 2,
		isTalent = false,
		baseline = true
	})
	spells.tigerPalm = TRB.Classes.SpellComboPointThreshold:New({
		id = 100780,
		primaryResourceType = Enum.PowerType.Energy,
		comboPointsGenerated = 2,
		settingKey = "tigerPalm",
		isTalent = false,
		baseline = true,
		category = "offensive"
	})
	spells.vivify = TRB.Classes.SpellThreshold:New({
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
	spells.combatWisdom = TRB.Classes.SpellBase:New({
		id = 121817,
		isTalent = true
	})
	spells.risingSunKick = TRB.Classes.SpellComboPoint:New({
		id = 107428,
		comboPoints = 2,
		isTalent = true,
		baseline = true
	})
	spells.detox = TRB.Classes.SpellThreshold:New({
		id = 218164,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "detox",
		hasCooldown = true,
		cooldown = 8,
		isTalent = true,
		category = "utility"
	})
	spells.disable = TRB.Classes.SpellThreshold:New({
		id = 116095,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "disable",
		hasCooldown = false,
		isTalent = true,
		category = "utility"
	})
	spells.paralysis = TRB.Classes.SpellThreshold:New({
		id = 115078,
		primaryResourceType = Enum.PowerType.Energy,
		settingKey = "paralysis",
		hasCooldown = true,
		cooldown = 45,
		isTalent = true,
		category = "utility"
	})
	spells.ancientArts = TRB.Classes.SpellBase:New({
		id = 344359,
		cooldownMod = -15,
		isTalent = true,
	})
	spells.soothingMist = TRB.Classes.SpellThreshold:New({
		id = 115175,
		primaryResourceType = Enum.PowerType.Energy,
		primaryResourceTypeProperty = "costPerSec",
		settingKey = "soothingMist",
		isTalent = true,
		rangeCheck = false,
		category = "utility"
	})

	-- Windwalker Spec Talent Abilities

	spells.fistsOfFury = TRB.Classes.SpellComboPoint:New({
		id = 113656,
		comboPoints = 3,
		isTalent = true
	})

	-- Talents
	spells.strikeOfTheWindlord = TRB.Classes.SpellBase:New({
		id = 392983,
		hasCooldown = true,
		handTimedCooldown = true,
		isTalent = true,
		cooldown = 30 -- Tooltip lies and says it is 35 as of 2026-03-02
	})
	spells.whirlingDragonPunch = TRB.Classes.SpellBase:New({
		id = 152175,
		hasCooldown = true,
		handTimedCooldown = true,
		isTalent = true,
		cooldown = 30 -- Tooltip lies and says it is 35 as of 2026-03-02
	})
	spells.communionWithWind = TRB.Classes.SpellBase:New({
		id = 451576,
		isTalent = true,
		cooldownMod = -5
	})
	spells.danceOfChiJi = TRB.Classes.SpellBase:New({
		id = 322729,
		talentId = 325201,
		isTalent = true
	})
	-- Strike of the Windlord and Whirling Dragon Punch can activate Dance of Chi-Ji.
	spells.revolvingWhirl = TRB.Classes.SpellBase:New({
		id = 451524,
		isTalent = true
	})
	spells.hitCombo = TRB.Classes.SpellBase:New({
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
	spells.zenith = TRB.Classes.SpellBase:New({
		id = 1249625,
		isTalent = true
	})
	spells.zenithStomp = TRB.Classes.SpellBase:New({
		id = 1272696,
		talentId = 1272694,
		isTalent = true
	})

	-- Conduit of the Celestials
	spells.heartOfTheJadeSerpent = TRB.Classes.SpellBase:New({
		id = 443421,
		talentId = 443294,
		isTalent = true,
		duration = 6 -- 8 seconds on the buff (443421), less the 2 the Windwalker passive (1258122) takes off
	})
	spells.yulonsAvatar = TRB.Classes.SpellBase:New({
		id = 1262667,
		isTalent = true,
		heartOfTheJadeSerpentDuration = 4
	})
end

---Windwalker's own bar text values.
---@return table[]
local function WindwalkerBarTextValues()
	return {
		{ variable = "$hitComboStacks", stacks = "hitCombo", description = L["MonkWindwalkerBarTextVariable_hitComboStacks"], printInSettings = true, color = false },
		{ variable = "$hitComboTime", timer = "hitCombo", description = L["MonkWindwalkerBarTextVariable_hitComboTime"], printInSettings = true, color = false },
	}
end

---Gets built-in castbar channel tick profiles for Windwalker, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function WindwalkerTickProfiles()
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
local windwalkerSnowflakes = {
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

---@type TRB.Classes.AudioCueCounterSource
local chiCounter = {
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
}

---@type TRB.Classes.AudioCueCounterSource
local hitComboCounter = {
	id = "hitComboStacks",
	label = L["MonkWindwalkerAudioCueSourceHitCombo"],
	description = L["MonkWindwalkerAudioCueSourceHitComboDescription"],
	sliderLabel = L["MonkWindwalkerAudioHitComboThresholdSliderTitle"],
	defaultName = L["MonkWindwalkerAudioCueHitComboDefaultName"],
	min = 0,
	max = 5,
	step = 1,
	decimals = 0,
	compare = "exact",
	requiresCombat = true,
}

TRB.Templates.Classes:DefineClass("monk", {
	brewmaster = {
		archetype = "energy",
		spells = FillBrewmasterSpells,
		icons = {
			"blackOxBrew", "celestialBrew", "celestialInfusion", "fortifyingBrew",
			{ spell = "invokeNiuzao", names = { "niuzao" }, description = L["MonkBrewmasterBarTextIcon_niuzao"] },
			"purifyingBrew",
		},
		castingLabel = L["MonkBrewmasterBarTextVariable_casting"],
		barTextValues = BrewmasterBarTextValues,
		indicators = {
			{
				key = "invokeNiuzaoEnd",
				buff = "invokeNiuzao",
				color = "FFFF0000",
				targets = { energyBar = { bar = true } },
				label = L["MonkBrewmasterCheckboxInvokeNiuzaoEnd"],
				tooltip = L["MonkBrewmasterIndicatorInvokeNiuzaoEndTooltip"],
				colorLabel = L["MonkBrewmasterIndicatorInvokeNiuzaoEndColor"],
				endOf = {
					key = "invokeNiuzao",
					sectionHeader = L["MonkBrewmasterEndOfInvokeNiuzaoConfigurationHeader"],
					gcdRadioLabel = L["MonkBrewmasterCheckboxInvokeNiuzaoGcds"],
					gcdSliderLabel = L["MonkBrewmasterInvokeNiuzaoGcds"],
					timeRadioLabel = L["MonkBrewmasterCheckboxInvokeNiuzaoTime"],
					timeSliderLabel = L["MonkBrewmasterInvokeNiuzaoTime"],
				},
			},
			{
				key = "invokeNiuzao",
				buff = "invokeNiuzao",
				color = "FF8B6914",
				targets = { energyBar = { bar = true } },
				label = L["MonkBrewmasterCheckboxInvokeNiuzao"],
				tooltip = L["MonkBrewmasterIndicatorInvokeNiuzaoTooltip"],
				colorLabel = L["MonkBrewmasterIndicatorInvokeNiuzaoColor"],
			},
		},
		tickProfiles = BrewmasterTickProfiles,
		thresholdSnowflakes = brewmasterSnowflakes,
		bars = {
			{
				key = "stagger",
				frameName = "TwintopResourceBarFrame_Stagger",
				maxNodes = 1,
				resourceType = "Stagger",
				-- Its fill always follows how heavy Stagger is.
				colorTarget = { key = "staggerBar", elements = { "border", "background", "endCap" } },
				anchors = { { label = L["Stagger"], frame = "ComboPoint_1" } },
				textColor = { key = "stagger", color = "FFFFFFFF", label = L["MonkBrewmasterIndicatorTargetStaggerText"], plain = true, ownOptions = true },
				smooth = true,
			},
			{
				key = "brews",
				frameName = "TwintopResourceBarFrame_Brews",
				maxNodes = 6,
				resourceType = "Brews",
				colorTarget = {
					nodes = {
						{ key = "brewsPurifyingBrewBar", label = L["PurifyingBrew"] },
						{ key = "brewsCelestialBrewBar", label = L["CelestialBrew"] },
						{ key = "brewsCelestialInfusionBar", label = L["CelestialInfusion"] },
						{ key = "brewsFortifyingBrewBar", label = L["FortifyingBrew"] },
						{ key = "brewsBlackOxBrewBar", label = L["BlackOxBrew"] },
					},
				},
				anchors = {
					{ label = L["PurifyingBrewCharge1"], frame = "PurifyingBrew_1" },
					{ label = L["PurifyingBrewCharge2"], frame = "PurifyingBrew_2" },
					{ label = L["CelestialBrewCharge1"], frame = "CelestialBrew_1" },
					{ label = L["CelestialBrewCharge2"], frame = "CelestialBrew_2" },
					{ label = L["CelestialInfusionCharge1"], frame = "CelestialInfusion_1" },
					{ label = L["CelestialInfusionCharge2"], frame = "CelestialInfusion_2" },
					{ label = L["FortifyingBrew"], frame = "FortifyingBrew" },
					{ label = L["BlackOxBrew"], frame = "BlackOxBrew" },
				},
			},
		},
		descriptor = { cooldownSpells = { "purifyingBrew", "celestialBrew", "celestialInfusion", "fortifyingBrew", "blackOxBrew" } },
	},
	mistweaver = {
		archetype = "mana",
		spells = FillMistweaverSpells,
		icons = {
			{ spell = "heartOfTheJadeSerpent", names = { "hotjs" } },
		},
		buffs = { "vivaciousVivification", "sereneSurge" },
		indicators = {
			{
				key = "vivaciousVivification",
				gate = { "vivaciousVivification", "sereneSurge" },
				color = "FF00FFBB",
				targets = { manaBar = { bar = true } },
				modifiers = { onlyInCombat = true },
				label = L["MonkMistweaverCheckboxVivify"],
				tooltip = L["MonkMistweaverIndicatorVivaciousVivificationTooltip"],
				colorLabel = L["MonkMistweaverIndicatorVivaciousVivificationColor"],
			},
			-- Parked: nothing tracks it for Mistweaver yet.
			{
				key = "heartOfTheJadeSerpent",
				gate = false,
				color = "FF00FFBB",
				targets = { manaBar = { bar = true } },
			},
			{
				key = "heartOfTheJadeSerpentReady",
				gate = false,
				color = "FF008461",
				targets = { manaBar = { bar = true } },
			},
		},
		tickProfiles = MistweaverTickProfiles,
	},
	windwalker = {
		archetype = "energy",
		spells = FillWindwalkerSpells,
		icons = {
			"blackoutKick",
			{ spell = "cracklingJadeLightning", names = { "cracklingJadeLightning", "cjl" } },
			"danceOfChiJi", "detox", "disable", "expelHarm",
			{ spell = "fistsOfFury", names = { "fistsOfFury", "fof" } },
			"hitCombo",
			{ spell = "heartOfTheJadeSerpent", names = { "hotjs" } },
			"paralysis",
			{ spell = "risingSunKick", names = { "risingSunKick", "rsk" } },
			{ spell = "spinningCraneKick", names = { "spinningCraneKick", "sck" } },
			"strikeOfTheWindlord", "tigerPalm", "vivify",
		},
		buffs = { "danceOfChiJi", "heartOfTheJadeSerpent", "hitCombo" },
		barTextValues = WindwalkerBarTextValues,
		indicators = {
			{
				key = "heartOfTheJadeSerpentReady",
				gate = "heartOfTheJadeSerpent",
				color = "FF008461",
				targets = { energyBar = { border = true } },
				modifiers = { onlyInCombat = true },
				label = L["MonkWindwalkerCheckboxHeartOfTheJadeSerpentReady"],
				tooltip = L["MonkWindwalkerIndicatorHeartOfTheJadeSerpentReadyTooltip"],
				colorLabel = L["MonkWindwalkerIndicatorHeartOfTheJadeSerpentReadyColor"],
			},
			{
				key = "heartOfTheJadeSerpent",
				buff = "heartOfTheJadeSerpent",
				color = "FF00FFBB",
				targets = { energyBar = { border = true } },
				label = L["MonkWindwalkerCheckboxHeartOfTheJadeSerpent"],
				tooltip = L["MonkWindwalkerIndicatorHeartOfTheJadeSerpentTooltip"],
				colorLabel = L["MonkWindwalkerIndicatorHeartOfTheJadeSerpentColor"],
			},
			{
				key = "danceOfChiJi",
				gate = { "danceOfChiJi", "revolvingWhirl" },
				color = "FF00FF00",
				targets = { energyBar = { border = true } },
				label = L["MonkWindwalkerCheckboxDanceOfChiJi"],
				tooltip = L["MonkWindwalkerIndicatorDanceOfChiJiTooltip"],
				colorLabel = L["MonkWindwalkerIndicatorDanceOfChiJiColor"],
			},
			{
				key = "hitCombo",
				gate = "hitCombo",
				color = "FFFFC000",
				targets = { energyBar = { border = true } },
				label = L["MonkWindwalkerCheckboxHitCombo"],
				tooltip = L["MonkWindwalkerIndicatorHitComboTooltip"],
				colorLabel = L["MonkWindwalkerIndicatorHitComboColor"],
				minStacks = {
					key = "hitCombo",
					default = 5,
					max = 5,
					sectionHeader = L["MonkWindwalkerHeaderHitComboConfiguration"],
					sliderLabel = L["MonkWindwalkerHitComboStacks"],
				},
			},
		},
		tickProfiles = WindwalkerTickProfiles,
		thresholdSnowflakes = windwalkerSnowflakes,
		secondary = {
			resourceType = "Chi",
			name = L["ResourceChi"],
			colorLabels = {
				header = L["ChiColorsHeader"],
				sameColor = L["ChiCheckboxUseHighestForAll"],
				sameColorTooltip = L["ChiCheckboxUseHighestForAllTooltip"],
				border = L["ChiColorPickerBorder"],
				background = L["ChiColorPickerBackground"],
			},
			borderColor = "FF00FF98",
			colors = {
				{ key = "base", color = "FFB5FFEB" },
				{ key = "penultimate", label = L["ChiColorPickerPenultimate"] },
				{ key = "final", label = L["ChiColorPickerFinal"] },
			},
			nodeLabels = { L["Chi1"], L["Chi2"], L["Chi3"], L["Chi4"], L["Chi5"], L["Chi6"] },
			maxNodes = 5,
			powerType = Enum.PowerType.Chi,
			colorTarget = "chiBar",
			variable = "chi",
			aliases = { "comboPoints" },
			labels = { value = L["MonkWindwalkerBarTextVariable_chi"], max = L["MonkWindwalkerBarTextVariable_chiMax"] },
			audioCueSource = chiCounter,
		},
		audioCues = {
			builtIns = {
				{
					id = "danceOfChiJi",
					label = L["MonkWindwalkerAudioDanceOfChiJi"],
					trigger = L["MonkWindwalkerAudioTriggerDanceOfChiJi"],
					tooltip = L["MonkWindwalkerAudioDanceOfChiJiTooltip"],
					sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\AirHorn.ogg",
					soundName = L["LSMSoundAirHorn"],
				},
			},
			counters = { hitComboCounter },
		},
		descriptor = { empowerCastbar = true },
	},
})
