local _, TRB = ...
TRB.Classes = TRB.Classes or {}
TRB.Classes.Mainline.Evoker = TRB.Classes.Mainline.Evoker or {}


---@class TRB.Classes.Mainline.Evoker.DevastationSpells : TRB.Classes.SpecializationSpellsBase
---@field public dragonrage TRB.Classes.SpellBase
---@field public animosity TRB.Classes.SpellBase
---@field public fireBreath TRB.Classes.SpellBase
---@field public eternitySurge TRB.Classes.SpellBase
TRB.Classes.Mainline.Evoker.DevastationSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Evoker.DevastationSpells.__index = TRB.Classes.Mainline.Evoker.DevastationSpells

function TRB.Classes.Mainline.Evoker.DevastationSpells:New()
	---@type TRB.Classes.SpecializationSpellsBase
	local base = TRB.Classes.SpecializationSpellsBase
	self = setmetatable(base:New(), TRB.Classes.Mainline.Evoker.DevastationSpells) --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]
    
    self.essenceBurst = TRB.Classes.SpellBase:New({
        id = 359618,
		isBuff = true,
		duration = 15,
		maxStacks = 2,
		-- Buttons the proc lights: Disintegrate (both ids) and Pyre.
		glowButtons = { [356995] = true, [369093] = true, [357211] = true }
    })
	
    -- Devastation Spec Talents
	self.dragonrage = TRB.Classes.SpellBase:New({
		id = 375087,
		isTalent = true,
		isBuff = true,
		hasCooldown = true,
		cooldown = 120,
		duration = 18
	})
	self.animosity = TRB.Classes.SpellBase:New({
		id = 375797,
		isTalent = true,
		durationMod = 5,
		durationPerCastMod = 0.75
	})
	self.fireBreath = TRB.Classes.SpellBase:New({
		id = 382266,
		id2 = 357208,
		baseline = true
	})
	self.eternitySurge = TRB.Classes.SpellBase:New({
		id = 382411,
		talentId = 359073,
		isTalent = true
	})

	return self
end

---Fills barTextVariables for Devastation Evoker options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Evoker.DevastationSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Evoker.DevastationSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.DevastationSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#dragonrage", icon = spells.dragonrage.icon, description = spells.dragonrage.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["EvokerDevastationBarTextVariable_mana"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["EvokerDevastationBarTextVariable_manaPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resourcePercent", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["EvokerDevastationBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		
		{ variable = "$essence", description = L["EvokerDevastationBarTextVariable_essence"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$essenceRegenTime", description = L["EvokerDevastationBarTextVariable_essenceRegenTime"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$essenceMax", description = L["EvokerDevastationBarTextVariable_essenceMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },

		{ variable = "$dragonrageTime", description = L["EvokerDevastationBarTextVariable_dragonrageTime"], printInSettings = true, color = false },

		-- The button glow says the proc is up but carries no numbers; these render "??".
		{ variable = "$essenceBurstTime", description = L["EvokerDevastationBarTextVariable_essenceBurstTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$essenceBurstStacks", description = L["EvokerDevastationBarTextVariable_essenceBurstStacks"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	})
end

---Gets built-in castbar channel tick profiles for Devastation, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Evoker.DevastationSpells.GetCastbarTickProfiles()
	return {
		-- Disintegrate
		[356995] = { mode = "fixedCount", baseDuration = 3.0, tickCount = 4, firstTickAtStart = true, chains = true },
	}
end

---Gets built-in castbar tick modifiers for Devastation (talent/buff-conditional bonus ticks), keyed by
---channel spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.CastbarTickModifier[]>
function TRB.Classes.Mainline.Evoker.DevastationSpells.GetCastbarTickModifiers()
	return {
		-- Disintegrate
		[356995] = {
			-- Azure Celerity: ticks 25% more often over the same channel
			{ talentId = 1219723, bonusTicks = 1 },
		},
	}
end


---@class TRB.Classes.Mainline.Evoker.PreservationSpells : TRB.Classes.Mainline.Healer.HealerSpells
---@field public essenceBurst TRB.Classes.SpellBase
---@field public sparkOfInsight TRB.Classes.SpellBase
---@field public essenceWell TRB.Classes.SpellBase
TRB.Classes.Mainline.Evoker.PreservationSpells = setmetatable({}, {__index = TRB.Classes.Mainline.Healer.HealerSpells})
TRB.Classes.Mainline.Evoker.PreservationSpells.__index = TRB.Classes.Mainline.Evoker.PreservationSpells

function TRB.Classes.Mainline.Evoker.PreservationSpells:New()
	---@type TRB.Classes.Mainline.Healer.HealerSpells
	local base = TRB.Classes.Mainline.Healer.HealerSpells
	self = setmetatable(base:New(), TRB.Classes.Mainline.Evoker.PreservationSpells) --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]
    
    self.essenceBurst = TRB.Classes.SpellBase:New({
        id = 369299,
        talentId = 369297,
		isBuff = true,
		duration = 15,
		maxStacks = 2,
		-- Buttons the proc lights: Disintegrate, Echo, and Emerald Blossom (both ids of each).
		glowButtons = { [356995] = true, [369093] = true, [364343] = true, [364446] = true, [355913] = true, [373766] = true }
    })
    -- A full Temporal Compression grants Essence Burst.
    self.sparkOfInsight = TRB.Classes.SpellBase:New({
        id = 377099,
        isTalent = true
    })
    -- Flameshaper: Dream Breath and Fire Breath can generate Essence Burst.
    self.essenceWell = TRB.Classes.SpellBase:New({
        id = 1265993,
        isTalent = true
    })
	
    --[[self.eruption = TRB.Classes.SpellBase:New({
        id = 395160,
        isTalent = true,
        primaryResourceType = Enum.PowerType.Essence,
        settingKey = "eruption",
    })]]

    -- Evoker Class Talents		
	
	-- Preservation Spec Talents
    
	-- Chronowarden

	return self
end

---Fills barTextVariables for Preservation Evoker options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Evoker.PreservationSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Evoker.PreservationSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.PreservationSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons()
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["EvokerPreservationBarTextVariable_mana"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["EvokerPreservationBarTextVariable_manaPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resourcePercent", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["EvokerPreservationBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$casting", description = L["EvokerPreservationBarTextVariable_casting"], printInSettings = true, color = false, category = varCategory.RESOURCES },
					
		{ variable = "$essence", description = L["EvokerPreservationBarTextVariable_essence"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$essenceRegenTime", description = L["EvokerPreservationBarTextVariable_essenceRegenTime"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$essenceMax", description = L["EvokerPreservationBarTextVariable_essenceMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },

		-- The button glow says the proc is up but carries no numbers; these render "??".
		{ variable = "$essenceBurstTime", description = L["EvokerPreservationBarTextVariable_essenceBurstTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$essenceBurstStacks", description = L["EvokerPreservationBarTextVariable_essenceBurstStacks"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	})
end

---Gets built-in castbar channel tick profiles for Preservation, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Evoker.PreservationSpells.GetCastbarTickProfiles()
	return {
		-- Disintegrate
		[356995] = { mode = "fixedCount", baseDuration = 3.0, tickCount = 4, firstTickAtStart = true, chains = true },
		-- Emerald Communion
		[370960] = { mode = "fixedCount", baseDuration = 5, tickCount = 6, firstTickAtStart = true },
	}
end


---@class TRB.Classes.Mainline.Evoker.AugmentationSpells : TRB.Classes.SpecializationSpellsBase
---@field public ebonMight TRB.Classes.SpellBase
---@field public essenceBurst TRB.Classes.SpellBase
---@field public anachronism TRB.Classes.SpellBase
TRB.Classes.Mainline.Evoker.AugmentationSpells = setmetatable({}, {__index = TRB.Classes.SpecializationSpellsBase})
TRB.Classes.Mainline.Evoker.AugmentationSpells.__index = TRB.Classes.Mainline.Evoker.AugmentationSpells

function TRB.Classes.Mainline.Evoker.AugmentationSpells:New()
	---@type TRB.Classes.SpecializationSpellsBase
	local base = TRB.Classes.SpecializationSpellsBase
	self = setmetatable(base:New(), TRB.Classes.Mainline.Evoker.AugmentationSpells) --[[@as TRB.Classes.Mainline.Evoker.AugmentationSpells]]

    self.essenceBurst = TRB.Classes.SpellBase:New({
        id = 392268,
        talentId = 396187,
		isBuff = true,
		duration = 15,
		maxStacks = 2,
		-- Buttons the proc lights: Eruption, its triggered copy, and its replacement.
		glowButtons = { [395160] = true, [438653] = true, [1259172] = true }
    })
    -- Prescience can grant Essence Burst.
    self.anachronism = TRB.Classes.SpellBase:New({
        id = 407869,
        isTalent = true
    })

    self.ebonMight = TRB.Classes.SpellBase:New({
        id = 395296,
        talentId = 395152,
        isBuff = true,
        isTalent = true
    })
	-- Chronowarden
	return self
end

---Fills barTextVariables for Augmentation Evoker options panel display
---@param specCacheEntry TRB.Classes.SpecCache
function TRB.Classes.Mainline.Evoker.AugmentationSpells.FillBarTextVariables(specCacheEntry)
	local L = TRB.Localization
	if getmetatable(specCacheEntry.spellsData.spells) == TRB.Classes.SpecializationSpellsBase then
		specCacheEntry.spellsData.spells = TRB.Classes.Mainline.Evoker.AugmentationSpells:New()
	end
	specCacheEntry.spellsData:FillSpellData()
	local spells = specCacheEntry.spellsData.spells --[[@as TRB.Classes.Mainline.Evoker.AugmentationSpells]]

	specCacheEntry.barTextVariables.icons = TRB.Functions.BarText:GetCommonIcons({
		{ variable = "#ebonMight", icon = spells.ebonMight.icon, description = spells.ebonMight.name, printInSettings = true },
	})
	local varCategory = TRB.Functions.BarText.VariableCategory
	specCacheEntry.barTextVariables.values = TRB.Functions.BarText:GetCommonValues({
		{ variable = "$mana", description = L["EvokerAugmentationBarTextVariable_mana"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resource", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaPercent", description = L["EvokerAugmentationBarTextVariable_manaPercent"], printInSettings = true, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$resourcePercent", description = "", printInSettings = false, color = false, secret = true, category = varCategory.RESOURCES },
		{ variable = "$manaMax", description = L["EvokerAugmentationBarTextVariable_manaMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$resourceMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		
		{ variable = "$essence", description = L["EvokerAugmentationBarTextVariable_essence"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPoints", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },
		{ variable = "$essenceRegenTime", description = L["EvokerAugmentationBarTextVariable_essenceRegenTime"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$essenceMax", description = L["EvokerAugmentationBarTextVariable_essenceMax"], printInSettings = true, color = false, category = varCategory.RESOURCES },
		{ variable = "$comboPointsMax", description = "", printInSettings = false, color = false, category = varCategory.RESOURCES },

		{ variable = "$ebonMightTime", description = L["EvokerAugmentationBarTextVariable_ebonMightTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED, category = varCategory.RESOURCES },

		-- The button glow says the proc is up but carries no numbers; these render "??".
		{ variable = "$essenceBurstTime", description = L["EvokerAugmentationBarTextVariable_essenceBurstTime"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
		{ variable = "$essenceBurstStacks", description = L["EvokerAugmentationBarTextVariable_essenceBurstStacks"], printInSettings = true, color = false, secret = true, logicType = "number", booleanCheck = true, cdm = TRB.Data.constants.cdmDependency.REQUIRED },
	})
end

---Gets built-in castbar channel tick profiles for Augmentation, keyed by spell id. Fresh tables each call.
---@return table<integer, TRB.Classes.Settings.CastbarTickProfile>
function TRB.Classes.Mainline.Evoker.AugmentationSpells.GetCastbarTickProfiles()
	return {
		-- Disintegrate
		[356995] = { mode = "fixedCount", baseDuration = 3.0, tickCount = 4, firstTickAtStart = true, chains = true },
	}
end


--[[
    BarGroups Factory for Evoker
    Creates the appropriate BarGroup instances for each Evoker specialization.
    
    All specs use Mana as primary resource and Essence as secondary resource.
    Devastation: Primary bar (N=1) + Essence (N=5-6)
    Preservation: Primary bar (N=1) + Essence (N=5-6)
    Augmentation: Primary bar (N=1) + Essence (N=5-6)
]]

---@class TRB.Classes.Mainline.Evoker.BarGroupsFactory
TRB.Classes.Mainline.Evoker.BarGroupsFactory = {}
TRB.Classes.Mainline.Evoker.BarGroupsFactory.__index = TRB.Classes.Mainline.Evoker.BarGroupsFactory

---Creates BarGroup instances for the specified Evoker specialization
---@param specId integer # 1=Devastation, 2=Preservation, 3=Augmentation
---@return table<string, TRB.Classes.BarGroup> # Table of bar groups keyed by name
function TRB.Classes.Mainline.Evoker.BarGroupsFactory:CreateForSpec(specId)
    local barGroups = {}

    -- All Evoker specs have the same bar structure:
    -- Primary Mana bar (1 node) + Essence (up to 6 nodes) + Health (1 node)

    -- Primary Mana bar (1 node)
    -- Primary bar groups are parented directly to UIParent for proper positioning
    barGroups.primary = TRB.Classes.BarGroup:New(
        UIParent,
        "TwintopResourceBarFrame",
        1,
        true -- isPrimary
    )

    -- Essence (up to 6 nodes for all specs)
    -- Secondary bars are parented to UIParent for independent visibility
    barGroups.secondary = TRB.Classes.BarGroup:New(
        UIParent,
        "TwintopResourceBarFrame_ComboPoint",
        6,
        false -- not primary
    )

    -- Dragonrage bar (1 node, Devastation only)
    if specId == 1 then
        barGroups.dragonrage = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_Dragonrage",
            1,
            false -- not primary
        )
    end

    -- Ebon Might bar (1 node, Augmentation only)
    if specId == 3 then
        barGroups.ebonMight = TRB.Classes.BarGroup:New(
            UIParent,
            "TwintopResourceBarFrame_EbonMight",
            1,
            false -- not primary
        )
    end

    -- Health bar (1 node)
    barGroups.health = TRB.Classes.BarGroup:New(
        UIParent,
        "TwintopResourceBarFrame_Health",
        1,
        false -- not primary
    )

    return barGroups
end

---Gets the bar group configuration for a spec
---@param specId integer
---@return table # Configuration describing the bar groups for this spec
function TRB.Classes.Mainline.Evoker.BarGroupsFactory:GetSpecConfiguration(specId)
    -- Every Evoker spec has these
    local config = {
        primary = {
            maxNodes = 1,
            isPrimary = true,
            resourceType = "Mana"
        },
        secondary = {
            maxNodes = 6,
            isPrimary = false,
            resourceType = "Essence"
        },
        health = {
            maxNodes = 1,
            isPrimary = false,
            resourceType = "Health"
        }
    }

    -- Dragonrage bar (1 node, Devastation only)
    if specId == 1 then
        config.dragonrage = {
            maxNodes = 1,
            isPrimary = false,
            resourceType = "Dragonrage"
        }
    end

    -- Ebon Might bar (1 node, Augmentation only)
    if specId == 3 then
        config.ebonMight = {
            maxNodes = 1,
            isPrimary = false,
            resourceType = "EbonMight"
        }
    end

    return config
end

-- Register barTextVariables fillers for cross-class options panel support
TRB.Data.barTextVariablesRegistry = TRB.Data.barTextVariablesRegistry or {}
TRB.Data.barTextVariablesRegistry["evoker_devastation"] = TRB.Classes.Mainline.Evoker.DevastationSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["evoker_preservation"] = TRB.Classes.Mainline.Evoker.PreservationSpells.FillBarTextVariables
TRB.Data.barTextVariablesRegistry["evoker_augmentation"] = TRB.Classes.Mainline.Evoker.AugmentationSpells.FillBarTextVariables

-- Register built-in castbar channel tick profiles for spec default settings
TRB.Data.castbarTickProfilesRegistry = TRB.Data.castbarTickProfilesRegistry or {}
TRB.Data.castbarTickProfilesRegistry["evoker_devastation"] = TRB.Classes.Mainline.Evoker.DevastationSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["evoker_preservation"] = TRB.Classes.Mainline.Evoker.PreservationSpells.GetCastbarTickProfiles
TRB.Data.castbarTickProfilesRegistry["evoker_augmentation"] = TRB.Classes.Mainline.Evoker.AugmentationSpells.GetCastbarTickProfiles

-- Register built-in castbar tick modifiers (talent/buff-conditional bonus ticks)
TRB.Data.castbarTickModifiersRegistry = TRB.Data.castbarTickModifiersRegistry or {}
TRB.Data.castbarTickModifiersRegistry["evoker_devastation"] = TRB.Classes.Mainline.Evoker.DevastationSpells.GetCastbarTickModifiers

-- Register audio cue vocabularies
do
	local L = TRB.Localization

	local function EssenceSource()
		return {
			-- Essence cues fire as Essence runs low, so the lowest threshold is the urgent one.
			id = "essence",
			label = L["EvokerAudioCueSourceEssence"],
			description = L["EvokerAudioCueSourceEssenceDescription"],
			sliderLabel = string.format(L["SecondaryThresholdValueTitle"], L["ResourceEssence"]),
			defaultName = L["EvokerAudioCueEssenceDefaultName"],
			min = 0,
			max = 6,
			step = 1,
			decimals = 0,
			compare = "atMost",
			requiresCombat = false,
			legacyIds = { "secondaryThreshold" },
			defaultCues = {
				{
					id = "secondaryThreshold",
					name = L["EssenceThresholdAudio"],
					enabled = false,
					sound = "Interface\\Addons\\TwintopInsanityBar\\Sounds\\BoxingArenaSound.ogg",
					soundName = L["LSMSoundBoxingArenaGong"],
					thresholdValue = 2,
				},
			},
		}
	end

	local essenceBurst = {
		id = "essenceBurst",
		label = L["EvokerEssenceBurst"],
		trigger = L["EvokerAudioTriggerEssenceBurst"],
		tooltip = L["EvokerAudioCheckboxEssenceBurstTooltip"],
	}

	TRB.Functions.AudioCues:Register("evoker_devastation", {
		builtIns = { essenceBurst },
		counters = { EssenceSource() },
	})

	TRB.Functions.AudioCues:Register("evoker_preservation", {
		builtIns = { essenceBurst },
		counters = { EssenceSource() },
	})

	TRB.Functions.AudioCues:Register("evoker_augmentation", {
		builtIns = {
			essenceBurst,
		},
		counters = { EssenceSource() },
	})
end

-- Spec descriptors: the traits Core needs to know about these specs (see Core\Classes\SpecDescriptor.lua).
-- Everything class-specific that shared code used to hard-code by class/spec id is declared here instead.
do
	local L = TRB.Localization
	local SpecDescriptor = TRB.Classes.SpecDescriptor
	SpecDescriptor:Declare("evoker_devastation", {
		manaBar = true,
		secondary = { exportable = true },
		customBars = { "dragonrage" },
		empowerCastbar = true,
		barTextAnchorFrames = {
			secondary = {
				{ label = L["Essence1"], frame = "ComboPoint_1" }, { label = L["Essence2"], frame = "ComboPoint_2" }, { label = L["Essence3"], frame = "ComboPoint_3" }, { label = L["Essence4"], frame = "ComboPoint_4" },
				{ label = L["Essence5"], frame = "ComboPoint_5" }, { label = L["Essence6"], frame = "ComboPoint_6" },
			},
			dragonrage = { { label = L["DragonrageBar"], frame = "DragonrageBar" } },
		},
	})
	SpecDescriptor:Declare("evoker_preservation", {
		manaBar = true,
		secondary = { exportable = true },
		empowerCastbar = true,
		barTextAnchorFrames = {
			secondary = {
				{ label = L["Essence1"], frame = "ComboPoint_1" }, { label = L["Essence2"], frame = "ComboPoint_2" }, { label = L["Essence3"], frame = "ComboPoint_3" }, { label = L["Essence4"], frame = "ComboPoint_4" },
				{ label = L["Essence5"], frame = "ComboPoint_5" }, { label = L["Essence6"], frame = "ComboPoint_6" },
			},
		},
	})
	SpecDescriptor:Declare("evoker_augmentation", {
		manaBar = true,
		secondary = { exportable = true },
		customBars = { "ebonMight" },
		empowerCastbar = true,
		barTextAnchorFrames = {
			secondary = {
				{ label = L["Essence1"], frame = "ComboPoint_1" }, { label = L["Essence2"], frame = "ComboPoint_2" }, { label = L["Essence3"], frame = "ComboPoint_3" }, { label = L["Essence4"], frame = "ComboPoint_4" },
				{ label = L["Essence5"], frame = "ComboPoint_5" }, { label = L["Essence6"], frame = "ComboPoint_6" },
			},
			ebonMight = { { label = L["EbonMightBar"], frame = "EbonMightBar" } },
		},
	})
end
