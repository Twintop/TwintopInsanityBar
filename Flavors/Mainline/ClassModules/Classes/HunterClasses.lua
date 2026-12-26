local _, TRB = ...
local L = TRB.Localization

-- Hunter (Mainline): Focus, with Tip of the Spear stacks as Survival's secondary bar.

---@class TRB.Classes.Mainline.Hunter.HunterBaseSpells : TRB.Classes.SpecializationSpellsBase
---@field public revivePet TRB.Classes.SpellThreshold
---@field public wingClip TRB.Classes.SpellThreshold
---@field public scareBeast TRB.Classes.SpellThreshold

---Adds the abilities every Hunter spec has to a new spell set.
---@param spells TRB.Classes.Mainline.Hunter.HunterBaseSpells
local function FillHunterBaseSpells(spells)
    -- Hunter Class Baseline Abilities
    spells.revivePet = TRB.Classes.SpellThreshold:New({
        id = 982,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "revivePet",
        baseline = true,
		rangeCheck = false,
        category = "utility"
    })
    spells.wingClip = TRB.Classes.SpellThreshold:New({
        id = 195645,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "wingClip",
        baseline = true,
        category = "utility"
    })
    spells.scareBeast = TRB.Classes.SpellThreshold:New({
        id = 1513,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "scareBeast",
        isTalent = true,
        category = "utility"
    })
end

---@class TRB.Classes.Mainline.Hunter.BeastMasterySpells : TRB.Classes.Mainline.Hunter.HunterBaseSpells
---@field public bestialWrath TRB.Classes.SpellBase
---@field public beastCleave TRB.Classes.SpellBase
---@field public cobraShot TRB.Classes.SpellThreshold
---@field public killCommand TRB.Classes.SpellThreshold
---@field public blackArrow TRB.Classes.SpellThreshold
---@field public wildThrash TRB.Classes.SpellThreshold
---@field public wailingArrow TRB.Classes.SpellThreshold
---@field public direBeastHawk TRB.Classes.SpellThreshold
---@field public wailingDead TRB.Classes.SpellBase

---Adds the Beast Mastery abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Hunter.BeastMasterySpells
local function FillBeastMasterySpells(spells)
    FillHunterBaseSpells(spells)

    -- Beast Mastery Spec Baseline Abilities

    -- Beast Mastery Spec Talents
    spells.cobraShot = TRB.Classes.SpellThreshold:New({
        id = 193455,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "cobraShot",
        killCommandCooldownReduction = 2,
        isTalent = true,
        category = "offensive"
    })
    spells.bestialWrath = TRB.Classes.SpellBase:New({
        id = 19574,
        castId = 19574,
        isTalent = true,
        duration = 15
    })

    spells.beastCleave = TRB.Classes.SpellBase:New({
        id = 268877,
        talentId = 115939,
        isTalent = true,
        duration = 10
    })
    spells.killCommand = TRB.Classes.SpellThreshold:New({
        id = 34026,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "killCommand",
        hasCooldown = true,
        hasCharges = true,
        isTalent = true,
        baseline = false,
        isSnowflake = true,
        category = "offensive"
    })
    spells.wildThrash = TRB.Classes.SpellThreshold:New({
        id = 1264359,
        castId = 1264359,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "wildThrash",
        hasCooldown = true,
        isTalent = true,
        cooldown = 8,
        category = "offensive"
    })

    -- Dark Ranger
    spells.blackArrow = TRB.Classes.SpellThreshold:New({
        id = 466930,
        talentId = 466932,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "blackArrow",
        healthMinimum = 0.2,
        healthMaximum = 0.8,
        hasCooldown = true,
        isTalent = true,
        isSnowflake = true,
        baseline = false,
        category = "offensive"
    })
    spells.wailingDead = TRB.Classes.SpellBase:New({
        id = 1264290,
        isTalent = true
    })
    spells.wailingArrow = TRB.Classes.SpellThreshold:New({
        id = 392060,
        talentId = 1264290, -- Use Wailing Dead's talent ID
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "wailingArrow",
        isTalent = true,
        isSnowflake = true,
        category = "offensive"
    })

    -- PvP
    spells.direBeastHawk = TRB.Classes.SpellThreshold:New({
        id = 208652,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "direBeastHawk",
        hasCooldown = true,
        cooldown = 30,
        isPvp = true,
        rangeCheck = false,
        category = "offensive"
    })
end

---Adds the Feign Death bar's timer, which only this class has, to a spec's bar text values.
---@param values table[]
---@return table[]
local function AddFeignDeathValues(values)
	local varCategory = TRB.Functions.BarText.VariableCategory
	values[#values + 1] = { variable = "$feignDeathDuration", description = L["BarTextVariableFeignDeathDuration"], printInSettings = true, color = false, category = varCategory.OTHER, booleanCheck = true }
	values[#values + 1] = { variable = "$feignDeathDurationRemaining", description = L["BarTextVariableFeignDeathDurationRemaining"], printInSettings = true, color = false, category = varCategory.OTHER, booleanCheck = true }
	return values
end

---Beast Mastery's own bar text values.
---@return table[]
local function BeastMasteryBarTextValues()
	return AddFeignDeathValues({
		{ variable = "$beastCleaveTime", description = L["HunterBeastMasteryBarTextVariable_beastCleaveTime"], printInSettings = true, color = false, timer = "beastCleave" },
		{ variable = "$bestialWrathTime", description = L["HunterBeastMasteryBarTextVariable_bestialWrathTime"], printInSettings = true, color = false, timer = "bestialWrath" },
	})
end

---Adds the exotic pets' channels, drawn on the Pet Cast Bar, to a spec's tick profiles.
---@param profiles table<integer, TRB.Classes.Settings.CastbarTickProfile>
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function AddPetChannelTickProfiles(profiles)
	-- Froststorm Breath (Chimaera)
	profiles[92380] = { mode = "fixedCount", baseDuration = 8, tickCount = 4 }
	-- Burrow Attack (Worm)
	profiles[93433] = { mode = "fixedCount", baseDuration = 8, tickCount = 8 }
	-- Feast (Devilsaur)
	profiles[159954] = { mode = "fixedCount", baseDuration = 6, tickCount = 3 }
	return profiles
end

---Gets built-in castbar channel tick profiles for Beast Mastery, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function BeastMasteryTickProfiles()
	return AddPetChannelTickProfiles({})
end

---@param line TRB.Classes.ThresholdLine
local function UsableOrHidden(line)
	if line:IsCooldownUnusable() then
		line:Unusable()
	elseif line:IsUsable() then
		line:Over()
	else
		line:Hide()
	end
end

---Wailing Arrow only draws while Bestial Wrath or Trueshot is up and Wailing Arrow is off cooldown.
---@param line TRB.Classes.ThresholdLine
---@param buffSpell TRB.Classes.SpellBase
local function WailingArrow(line, buffSpell)
	if not line.state.snapshotData.snapshots[buffSpell.id].buff.isActive or line:IsCooldownUnusable() then
		line:Hide()
	else
		line:ColorByUsable()
	end
end

---@type TRB.Classes.ThresholdSnowflakes
local beastMasterySnowflakes = {
	steadySpells = {
		blackArrow = TRB.Classes.ThresholdLine.ColorByUsable,
		killCommand = TRB.Classes.ThresholdLine.ColorByCooldown,
	},
	spells = {
		wailingArrow = function(line)
			WailingArrow(line, (line.data.spells --[[@as TRB.Classes.Mainline.Hunter.BeastMasterySpells]]).bestialWrath)
		end,
	},
}

---@class TRB.Classes.Mainline.Hunter.MarksmanshipSpells : TRB.Classes.Mainline.Hunter.HunterBaseSpells
---@field public steadyShot TRB.Classes.SpellBase
---@field public rapidFire TRB.Classes.SpellBase
---@field public quickDraw TRB.Classes.SpellBase
---@field public doubleTap TRB.Classes.SpellBase
---@field public volley TRB.Classes.SpellBase
---@field public trueshot TRB.Classes.SpellBase
---@field public cantMissWontMiss TRB.Classes.SpellBase
---@field public invigoratingPulse TRB.Classes.SpellBase
---@field public unbreakableBond TRB.Classes.SpellBase
---@field public arcaneShot TRB.Classes.SpellThreshold
---@field public aimedShot TRB.Classes.SpellThreshold
---@field public multiShot TRB.Classes.SpellThreshold
---@field public blackArrow TRB.Classes.SpellThreshold
---@field public killShot TRB.Classes.SpellThreshold
---@field public wailingArrow TRB.Classes.SpellThreshold
---@field public explosiveShot TRB.Classes.SpellThreshold
---@field public wailingDead TRB.Classes.SpellBase

---Adds the Marksmanship abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Hunter.MarksmanshipSpells
local function FillMarksmanshipSpells(spells)
    FillHunterBaseSpells(spells)

    -- Hunter Talent Abilities

    -- Marksmanship Spec Baseline Abilities
    spells.steadyShot = TRB.Classes.SpellBase:New({
        id = 56641,
        resource = 20,
        baseline = true
    })
    spells.arcaneShot = TRB.Classes.SpellThreshold:New({
        id = 185358,
        iconName = "ability_impalingbolt",
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "arcaneShot",
        baseline = true,
        category = "offensive"
    })
    spells.multiShot = TRB.Classes.SpellThreshold:New({
        id = 257620,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "multiShot",
        baseline = true,
        category = "offensive"
    })

    -- Marksmanship Spec Talents
    spells.aimedShot = TRB.Classes.SpellThreshold:New({
        id = 19434,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "aimedShot",
        hasCooldown = true,
        isSnowflake = true,
        isTalent = true,
        hasCharges = true,
        category = "offensive"
    })
    spells.rapidFire = TRB.Classes.SpellBase:New({
        id = 257044,
        resource = 1,
        shots = 7,
        duration = 2, --On cast then every 1/3 sec, hasted
        isTalent = true
    })
    -- Quick Draw: Rapid Fire fires 3 more shots over the same channel
    spells.quickDraw = TRB.Classes.SpellBase:New({
        id = 459794,
        bonusShots = 3,
        isTalent = true
    })
    -- Double Tap: Trueshot and Volley buff the next Rapid Fire to fire 80% more shots
    spells.doubleTap = TRB.Classes.SpellBase:New({
        id = 260402,
        talentId = 473370,
        shotsMultiplier = 1.8,
        duration = 15,
        isTalent = true
    })
    -- Volley: applies Double Tap, alongside Trueshot
    spells.volley = TRB.Classes.SpellBase:New({
        id = 260243,
        isTalent = true
    })
    spells.trueshot = TRB.Classes.SpellBase:New({
        id = 288613,
        castId = 288613,
        resourcePercent = 1.5,
        isTalent = true,
        duration = 15
    })
    spells.killShot = TRB.Classes.SpellThreshold:New({
        id = 53351,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "killShot",
        healthMinimum = 0.2,
        hasCooldown = true,
        hasCharges = true,
        isSnowflake = true,
        category = "execute"
    })
    spells.explosiveShot = TRB.Classes.SpellThreshold:New({
        id = 212431,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "explosiveShot",
        hasCooldown = true,
        cooldown = 30,
        isTalent = true,
        category = "offensive"
    })
    -- Unbreakable Bond: lets Marksmanship keep a pet, which gates the Pet bars
    spells.unbreakableBond = TRB.Classes.SpellBase:New({
        id = 1223323,
        isTalent = true
    })

    -- Dark Ranger
    spells.blackArrow = TRB.Classes.SpellThreshold:New({
        id = 466930,
        talentId = 466932,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "blackArrow",
        healthMinimum = 0.2,
        healthMaximum = 0.8,
        hasCooldown = true,
        hasCharges = true,
        isTalent = true,
        isSnowflake = true,
        baseline = false, -- When subTreeActive = true
        category = "offensive"
    })
    spells.wailingDead = TRB.Classes.SpellBase:New({
        id = 1264290,
        isTalent = true
    })
    spells.wailingArrow = TRB.Classes.SpellThreshold:New({
        id = 392060,
        talentId = 1264290, -- Use Wailing Dead's talent ID
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "wailingArrow",
        isTalent = true,
        isSnowflake = true,
        category = "offensive"
    })

    -- Sentinel
    spells.cantMissWontMiss = TRB.Classes.SpellBase:New({
        id = 1253830,
        isTalent = true,
        duration = 2
    })
    spells.invigoratingPulse = TRB.Classes.SpellBase:New({
        id = 450379,
        isTalent = true,
        resourceMod = 5
    })
end

---Marksmanship's own bar text values.
---@return table[]
local function MarksmanshipBarTextValues()
	return AddFeignDeathValues({
		{ variable = "$trueshotTime", description = L["HunterMarksmanshipBarTextVariable_trueshotTime"], printInSettings = true, color = false, timer = "trueshot" },
		{ variable = "$doubleTapTime", description = L["HunterMarksmanshipBarTextVariable_doubleTapTime"], printInSettings = true, color = false, timer = "doubleTap" },
	})
end

---Gets built-in castbar channel tick profiles for Marksmanship, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function MarksmanshipTickProfiles()
	return AddPetChannelTickProfiles({
		-- Rapid Fire: 7 shots baseline over 2s, one on cast then every 1/3s; Quick Draw and Double Tap
		-- shots come from tick modifiers.
		[257044] = { mode = "fixedCount", baseDuration = 2, tickCount = 7, firstTickAtStart = true },
    })
end

---Gets built-in castbar tick modifiers for Marksmanship (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
local function MarksmanshipTickModifiers()
	return {
		-- Rapid Fire
		[257044] = {
			-- Quick Draw: +3 shots while talented, over the same channel
			{ talentId = 459794, bonusTicks = 3 },
			-- Double Tap: Trueshot/Volley buff this Rapid Fire into 80% more shots
			{ talentId = 473370, buffId = 260402, tickMultiplier = 1.8 },
		},
	}
end

---@type TRB.Classes.ThresholdSnowflakes
local marksmanshipSnowflakes = {
	steadySpells = {
		aimedShot = function(line)
			if line:IsCooldownUnusable() then
				line:Unusable()
			else
				line:Under()
			end
		end,
		killShot = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]
			if line.data.talents:IsTalentActive(spells.blackArrow) then
				line:Hide()
			else
				UsableOrHidden(line)
			end
		end,
		blackArrow = UsableOrHidden,
	},
	spells = {
		wailingArrow = function(line)
			WailingArrow(line, (line.data.spells --[[@as TRB.Classes.Mainline.Hunter.MarksmanshipSpells]]).trueshot)
		end,
	},
}

---@class TRB.Classes.Mainline.Hunter.SurvivalSpells : TRB.Classes.Mainline.Hunter.HunterBaseSpells
---@field public killCommand TRB.Classes.SpellBase
---@field public wildfireBomb TRB.Classes.SpellBase
---@field public takedown TRB.Classes.SpellBase
---@field public tipOfTheSpear TRB.Classes.SpellBase
---@field public cantMissWontMiss TRB.Classes.SpellBase
---@field public boomstick TRB.Classes.SpellThreshold
---@field public hatchetToss TRB.Classes.SpellThreshold
---@field public raptorStrike TRB.Classes.SpellThreshold
---@field public raptorSwipe TRB.Classes.SpellThreshold
---@field public raptorSwipeTalent1 TRB.Classes.SpellBase
---@field public raptorSwipeTalent2 TRB.Classes.SpellBase
---@field public raptorSwipeTalent3 TRB.Classes.SpellBase

---Adds the Survival abilities to a new spell set.
---@param spells TRB.Classes.Mainline.Hunter.SurvivalSpells
local function FillSurvivalSpells(spells)
    FillHunterBaseSpells(spells)

    -- Hunter Talent Abilities	
    spells.killCommand = TRB.Classes.SpellBase:New({
        id = 34026,
        resource = 15,
        isSnowflake = true,
        hasCooldown = true,
        baseline = true,
        isTalent = true
    })

    -- Survival Spec Baseline Abilities

    -- Survival Spec Talents
    spells.boomstick = TRB.Classes.SpellThreshold:New({
        id = 1261193,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "boomstick",
        isTalent = true,
        hasCooldown = true,
        cooldown = 45,
        category = "offensive"
    })
    -- TODO: Implement Boomstick cooldown to also incorporate Lethal Calibration
    spells.hatchetToss = TRB.Classes.SpellThreshold:New({
        id = 193265,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "hatchetToss",
        baseline = true,
        category = "offensive"
    })
    spells.raptorStrike = TRB.Classes.SpellThreshold:New({
        id = 186270,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "raptorStrike",
        isTalent = true,
        category = "offensive",
        isSnowflake = true
    })
    spells.raptorSwipe = TRB.Classes.SpellThreshold:New({
        id = 1262293,
        primaryResourceType = Enum.PowerType.Focus,
        settingKey = "raptorSwipe",
        category = "offensive",
        isSnowflake = true,
        rangeCheck = false
    })
    spells.raptorSwipeTalent1 = TRB.Classes.SpellBase:New({
        talentId = 1259003,
    })
    spells.raptorSwipeTalent2 = TRB.Classes.SpellBase:New({
        talentId = 1259017,
    })
    spells.raptorSwipeTalent3 = TRB.Classes.SpellBase:New({
        talentId = 1259019,
    })
    spells.wildfireBomb = TRB.Classes.SpellThreshold:New({
        id = 259495,
        isTalent = true,
        hasCharges = true,
        hasCooldown = true
    })
    spells.takedown = TRB.Classes.SpellBase:New({
        id = 1250646,
        isTalent = true,
        duration = 8,
    })
    spells.tipOfTheSpear = TRB.Classes.SpellBase:New({
        id = 260286,
        talentId = 260285,
        isTalent = true,
        maxStacks = 3,
        duration = 10
    })

    -- Sentinel
    spells.cantMissWontMiss = TRB.Classes.SpellBase:New({
        id = 1253830,
        isTalent = true,
        duration = 2
    })
end

---Survival's own bar text values.
---@return table[]
local function SurvivalBarTextValues()
	return AddFeignDeathValues({
		{ variable = "$totsTime", description = L["HunterSurvivalBarTextVariable_totsTime"], printInSettings = true, color = false, timer = "tipOfTheSpear" },
		{ variable = "$takedownTime", description = L["HunterSurvivalBarTextVariable_takedownTime"], printInSettings = true, color = false, timer = "takedown" },
	})
end

---Gets built-in castbar channel tick profiles for Survival, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
local function SurvivalTickProfiles()
	return AddPetChannelTickProfiles({
        -- Mending Bandage
		[212640] = { mode = "fixedCount", baseDuration = 6.0, tickCount = 6 },
		-- Boomstick: constant tick count, duration shrinks with haste.
		[1261193] = { mode = "fixedCount", baseDuration = 3.0, tickCount = 4, firstTickAtStart = true },
	})
end

---@type TRB.Classes.ThresholdSnowflakes
local survivalSnowflakes = {
	spells = {
		raptorStrike = function(line)
			if line.state.snapshotData.attributes.raptorStrikeOverride then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
		raptorSwipe = function(line)
			local spells = line.data.spells --[[@as TRB.Classes.Mainline.Hunter.SurvivalSpells]]
			local talentData = line.data.talents
			local talented = talentData:IsTalentActive(spells.raptorSwipeTalent1) or talentData:IsTalentActive(spells.raptorSwipeTalent2) or talentData:IsTalentActive(spells.raptorSwipeTalent3)
			if not talented or not line.state.snapshotData.attributes.raptorStrikeOverride then
				line:Hide()
			else
				line:ColorByUsable()
			end
		end,
	},
}

---@type TRB.Classes.AudioCueCounterSource
local tipOfTheSpearCounter = {
	id = "tipOfTheSpear",
	label = L["HunterSurvivalAudioCueSourceTots"],
	description = L["HunterSurvivalAudioCueSourceTotsDescription"],
	sliderLabel = L["HunterSurvivalTotsThresholdSliderTitle"],
	defaultName = L["HunterSurvivalAudioCueTotsDefaultName"],
	min = 0,
	max = 3,
	step = 1,
	decimals = 0,
	compare = "atLeast",
	requiresCombat = true,
	legacyIds = { "totsThreshold1" },
	defaultCues = {
		{
			id = "totsThreshold1",
			name = L["HunterSurvivalAudioTotsThreshold1"],
			enabled = false,
			sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
			soundName = L["LSMSoundBoxingArenaGong"],
			thresholdValue = 3,
		},
	},
}

TRB.Templates.Classes:DefineClass("hunter", {
	beastMastery = {
		archetype = "focus",
		spells = FillBeastMasterySpells,
		icons = { "beastCleave", "bestialWrath", "cobraShot", "killCommand", "revivePet", "scareBeast" },
		castingLabel = L["HunterBeastMasteryBarTextVariable_casting"],
		castingColors = { "spending" },
		buffs = { "beastCleave", "bestialWrath", "wailingArrow" },
		barTextValues = BeastMasteryBarTextValues,
		indicators = {
			{
				key = "bestialWrathEnd",
				buff = "bestialWrath",
				color = "FFFF0000",
				targets = { focusBar = { bar = true } },
				modifiers = { onlyInCombat = true },
				label = L["HunterBeastMasteryCheckboxBestialWrathEnd"],
				tooltip = L["HunterBeastMasteryIndicatorBestialWrathEndTooltip"],
				colorLabel = L["HunterBeastMasteryIndicatorBestialWrathEndColor"],
				endOf = {
					key = "bestialWrath",
					sectionHeader = L["HunterBeastMasteryHeaderEndOfBestialWrathConfiguration"],
					gcdRadioLabel = L["HunterBeastMasteryCheckboxBestialWrathGcds"],
					gcdSliderLabel = L["HunterBeastMasteryBestialWrathGcds"],
					timeRadioLabel = L["HunterBeastMasteryCheckboxBestialWrathTime"],
					timeSliderLabel = L["HunterBeastMasteryBestialWrathTime"],
				},
			},
			{
				key = "beastCleave",
				buff = "beastCleave",
				color = "FF77FF77",
				targets = { focusBar = { border = true } },
				label = L["HunterBeastMasteryCheckboxBeastCleave"],
				tooltip = L["HunterBeastMasteryIndicatorBeastCleaveTooltip"],
				colorLabel = L["HunterBeastMasteryIndicatorBeastCleaveColor"],
			},
			{
				key = "bestialWrath",
				buff = "bestialWrath",
				color = "FF005500",
				targets = { focusBar = { bar = true } },
				modifiers = { onlyInCombat = true },
				label = L["HunterBeastMasteryCheckboxBestialWrath"],
				tooltip = L["HunterBeastMasteryIndicatorBestialWrathTooltip"],
				colorLabel = L["HunterBeastMasteryIndicatorBestialWrathColor"],
			},
		},
		tickProfiles = BeastMasteryTickProfiles,
		thresholdSnowflakes = beastMasterySnowflakes,
	},
	marksmanship = {
		archetype = "focus",
		spells = FillMarksmanshipSpells,
		icons = {
			"aimedShot", "arcaneShot", "doubleTap", "explosiveShot", "killShot", "multiShot", "rapidFire", "revivePet", "scareBeast",
			"steadyShot", "trueshot",
		},
		buffs = { "doubleTap", "trueshot", "wailingArrow" },
		barTextValues = MarksmanshipBarTextValues,
		indicators = {
			{
				key = "trueshotEnd",
				buff = "trueshot",
				color = "FFFF0000",
				targets = { focusBar = { bar = true } },
				label = L["HunterMarksmanshipCheckboxEndOfTrueshot"],
				tooltip = L["HunterMarksmanshipIndicatorTrueshotEndTooltip"],
				colorLabel = L["HunterMarksmanshipIndicatorTrueshotEndColor"],
				endOf = {
					key = "trueshot",
					sectionHeader = L["HunterMarksmanshipHeaderEndOfTrueshotConfiguration"],
					gcdRadioLabel = L["HunterMarksmanshipCheckboxTrueshotGcds"],
					gcdSliderLabel = L["HunterMarksmanshipTrueshotGcds"],
					timeRadioLabel = L["HunterMarksmanshipCheckboxTrueshotTime"],
					timeSliderLabel = L["HunterMarksmanshipTrueshotTime"],
				},
			},
			{
				key = "trueshot",
				buff = "trueshot",
				color = "FF00B60E",
				targets = { focusBar = { bar = true } },
				label = L["HunterMarksmanshipCheckboxTrueshot"],
				tooltip = L["HunterMarksmanshipIndicatorTrueshotTooltip"],
				colorLabel = L["HunterMarksmanshipIndicatorTrueshotColor"],
			},
		},
		tickProfiles = MarksmanshipTickProfiles,
		tickModifiers = MarksmanshipTickModifiers,
		thresholdSnowflakes = marksmanshipSnowflakes,
		descriptor = {
			talentGatedBars = { petPower = "unbreakableBond", petHealth = "unbreakableBond", petCastbar = "unbreakableBond" },
		},
	},
	survival = {
		archetype = "focus",
		spells = FillSurvivalSpells,
		icons = { "killCommand", "raptorStrike", "revivePet", "scareBeast", "takedown", "tipOfTheSpear", "wildfireBomb", "wingClip" },
		castingColors = { "spending" },
		buffs = { "takedown", "tipOfTheSpear" },
		barTextValues = SurvivalBarTextValues,
		indicators = {
			{
				key = "takedownEnd",
				buff = "takedown",
				color = "FFFF0000",
				targets = { focusBar = { bar = true } },
				label = L["HunterSurvivalCheckboxTakedownEnd"],
				tooltip = L["HunterSurvivalIndicatorTakedownEndTooltip"],
				colorLabel = L["HunterSurvivalIndicatorTakedownEndColor"],
				endOf = {
					key = "takedown",
					sectionHeader = L["HunterSurvivalHeaderEndOfTakedownConfiguration"],
					gcdRadioLabel = L["HunterSurvivalCheckboxTakedownGcds"],
					gcdSliderLabel = L["HunterSurvivalTakedownGcds"],
					timeRadioLabel = L["HunterSurvivalCheckboxTakedownTime"],
					timeSliderLabel = L["HunterSurvivalTakedownTime"],
				},
			},
			{
				key = "takedown",
				buff = "takedown",
				color = "FF005500",
				targets = { focusBar = { bar = true } },
				label = L["HunterSurvivalCheckboxTakedown"],
				tooltip = L["HunterSurvivalIndicatorTakedownTooltip"],
				colorLabel = L["HunterSurvivalIndicatorTakedownColor"],
			},
		},
		tickProfiles = SurvivalTickProfiles,
		thresholdSnowflakes = survivalSnowflakes,
		secondary = {
			resourceType = "TipOfTheSpear",
			name = L["ResourceTipOfTheSpear"],
			colorTarget = "tipOfTheSpearBar",
			sameColorInColors = true,
			colorLabels = {
				header = L["HunterSurvivalTipOfTheSpearColorsHeader"],
				sameColor = L["HunterSurvivalCheckboxTipOfTheSpearSameColor"],
				sameColorTooltip = L["HunterSurvivalCheckboxTipOfTheSpearSameColorTooltip"],
				border = L["HunterSurvivalTipOfTheSpearColorPickerBorder"],
				background = L["HunterSurvivalTipOfTheSpearColorPickerBackground"],
			},
			colors = {
				{ key = "base", label = L["HunterSurvivalTipOfTheSpearColorPickerBase"] },
				{ key = "penultimate", label = L["HunterSurvivalTipOfTheSpearColorPickerPenultimate"] },
				{ key = "final", label = L["HunterSurvivalTipOfTheSpearColorPickerFinal"] },
			},
			nodeLabels = { L["TipOfTheSpear1"], L["TipOfTheSpear2"], L["TipOfTheSpear3"] },
			maxNodes = 3,
			buff = "tipOfTheSpear",
			variable = "tipOfTheSpear",
			aliases = { "comboPoints" },
			labels = { value = L["HunterSurvivalBarTextVariable_tipOfTheSpear"], max = L["HunterSurvivalBarTextVariable_tipOfTheSpearMax"] },
			audioCueSource = tipOfTheSpearCounter,
		},
	},
})

-- Feign Death is a class-scoped Other Bar; claiming it here is what makes Core offer it to Hunter specs.
TRB.Classes.SpecDescriptor:DeclareForClass("hunter", { otherBars = { "feignDeath" }, pet = { power = "FOCUS" } })
