local _, TRB = ...
local L = TRB.Localization

-- Priest (World of Warcraft: Forever): Mana; there is no Insanity in this game.

---@class TRB.Classes.Forever.Priest.GeneralSpells : TRB.Classes.SpecializationSpellsBase
---@field public darkInspiration TRB.Classes.SpellBase
---@field public improvedInnerFire TRB.Classes.SpellBase
---@field public innerFire TRB.Classes.SpellBase
---@field public mindBlast TRB.Classes.SpellBase
---@field public mindFlay TRB.Classes.SpellBase
---@field public penance TRB.Classes.SpellBase
---@field public penanceDamage TRB.Classes.SpellBase
---@field public penanceHeal TRB.Classes.SpellBase
---@field public shadowform TRB.Classes.SpellBase
---@field public starshards TRB.Classes.SpellBase

---Adds the Priest's channeled abilities and tracked buffs to a new spell set.
---@param spells TRB.Classes.Forever.Priest.GeneralSpells
local function FillSpells(spells)
	-- Mind Blast and a fully channeled Mind Flay start or refresh it.
	spells.darkInspiration = TRB.Classes.SpellBase:New({
		id = 1326159,
		isTalent = true,
		isBuff = true,
		duration = 10,
		auraId = 1326168,
	})
	spells.improvedInnerFire = TRB.Classes.SpellBase:New({
		id = 14747,
		isTalent = true,
		maxStacksPerRank = { 4, 8, 12 },
	})
	-- maxStacks is every rank's charge count before Improved Inner Fire.
	spells.innerFire = TRB.Classes.SpellBase:New({
		id = 588,
		rankIds = { 588, 7128, 602, 1006, 10951, 10952 },
		baseline = true,
		isBuff = true,
		duration = 600,
		maxStacks = 20,
	})
	spells.mindBlast = TRB.Classes.SpellBase:New({
		id = 8092,
		rankIds = { 8092, 8102, 8103, 8104, 8105, 8106, 10945, 10946, 10947 },
		baseline = true,
	})
	spells.mindFlay = TRB.Classes.SpellBase:New({
		id = 15407,
		rankIds = { 15407, 17311, 17312, 17313, 17314, 18807 },
		isTalent = true,
		tickProfile = { mode = "fixedCount", baseDuration = 3, tickCount = 3, firstTickAtStart = false },
	})
	-- Which ID the channel events report is unconfirmed, so the cast and both channel auras carry the profile.
	local penanceTicks = { mode = "fixedCount", baseDuration = 2, tickCount = 3, firstTickAtStart = true }
	spells.penance = TRB.Classes.SpellBase:New({
		id = 402174,
		rankIds = { 402174, 1240720, 1240721, 1316995 },
		isTalent = true,
		tickProfile = penanceTicks,
	})
	spells.penanceDamage = TRB.Classes.SpellBase:New({
		id = 402261,
		rankIds = { 402261, 1240734, 1240736, 1316994 },
		tickProfile = penanceTicks,
	})
	spells.penanceHeal = TRB.Classes.SpellBase:New({
		id = 402277,
		rankIds = { 402277, 1240732, 1240733, 1316992 },
		tickProfile = penanceTicks,
	})
	-- Tracked by its shapeshift form, which reads in combat where its aura can't.
	spells.shadowform = TRB.Classes.SpellBase:New({
		id = 15473,
		isTalent = true,
		isBuff = true,
		formId = 28,
		simpleBuff = "always",
	})
	spells.starshards = TRB.Classes.SpellBase:New({
		id = 10797,
		rankIds = { 10797, 19296, 19299, 19302, 19303, 19304, 19305 },
		baseline = true,
		tickProfile = { mode = "fixedCount", baseDuration = 6, tickCount = 6, firstTickAtStart = false },
	})
end

---The Inner Fire and Dark Inspiration bar text values, appended to the mana archetype's.
---@return table[]
local function BarTextValues()
	return {
		{ variable = "$innerFireStacks", description = L["ForeverPriestBarTextVariable_innerFireStacks"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
		{ variable = "$innerFireStacksMax", description = L["ForeverPriestBarTextVariable_innerFireStacksMax"], printInSettings = true, color = false, logicType = "number" },
		{ variable = "$innerFireTime", description = L["ForeverPriestBarTextVariable_innerFireTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
		{ variable = "$darkInspirationTime", description = L["ForeverPriestBarTextVariable_darkInspirationTime"], printInSettings = true, color = false, logicType = "number", booleanCheck = true },
	}
end

TRB.Forever.Templates.Classes:DefineClass("priest", {
	general = {
		archetype = "mana",
		spells = FillSpells,
		icons = { "darkInspiration", "innerFire" },
		buffs = { "darkInspiration", "innerFire", "shadowform" },
		barTextValues = BarTextValues,
		-- Inner Fire has no default targets: it is up almost all the time, so its row starts Disabled.
		indicators = {
			{
				key = "innerFire",
				buff = "innerFire",
				color = "FFFF8000",
				label = L["ForeverPriestCheckboxInnerFire"],
				tooltip = L["ForeverPriestIndicatorInnerFireTooltip"],
				colorLabel = L["ForeverPriestIndicatorInnerFireColor"],
			},
			{
				key = "darkInspiration",
				buff = "darkInspiration",
				color = "FFFFD080",
				startsRemoved = true,
				label = L["ForeverPriestCheckboxDarkInspiration"],
				tooltip = L["ForeverPriestIndicatorDarkInspirationTooltip"],
				colorLabel = L["ForeverPriestIndicatorDarkInspirationColor"],
			},
			{
				key = "shadowform",
				buff = "shadowform",
				color = "FF763BAF",
				targets = { resourceBar = { bar = true, border = false, background = false } },
				label = L["ForeverPriestCheckboxShadowform"],
				tooltip = L["ForeverPriestIndicatorShadowformTooltip"],
				colorLabel = L["ForeverPriestIndicatorShadowformColor"],
				copies = {
					{
						key = "shadowformBorder",
						color = "FF431863",
						targets = { resourceBar = { bar = false, border = true, background = false } },
					},
					{
						key = "shadowformText",
						color = "FFC2A3E0",
						targets = { text = { current = true } },
					},
					{
						key = "shadowformNotActive",
						color = "FFFF0000",
						targets = { resourceBar = { bar = true, border = false, background = false } },
						modifiers = { notActive = true },
					},
				},
			},
		},
	},
})

TRB.Classes.SpecDescriptor:DeclareForClass("priest", { rangedAttack = true })
