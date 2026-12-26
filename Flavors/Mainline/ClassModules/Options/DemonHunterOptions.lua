local _, TRB = ...
local L = TRB.Localization
local Settings = TRB.Functions.Settings

-- Demon Hunter (Mainline) options: what each specialization adds to its declaration.

---How long Metamorphosis lasts, on the resource bar.
---@return TRB.Classes.Settings.DisplayTextEntry
local function MetamorphosisText()
	return Settings:DefaultBarTextEntry({ text = "{$metamorphosisTime>0}[#meta$metamorphosisTime]", point = "RIGHT" })
end

TRB.Templates.Options:Install("demonhunter", {
	havoc = {
		thresholds = {
			abyssalGaze = true,
			annihilation = true,
			bladeDance = true,
			chaosNova = false,
			chaosStrike = true,
			deathSweep = true,
			eyeBeam = true,
			throwGlaive = false,
		},
		thresholdLabels = {
			chaosNova = L["DemonHunterHavocThresholdCheckboxChaosNova"],
			throwGlaive = L["DemonHunterHavocThresholdCheckboxThrowGlaive"],
		},
		thresholdTooltips = {
			abyssalGaze = L["DemonHunterHavocThresholdCheckboxAbyssalGazeTooltip"],
			annihilation = L["DemonHunterHavocThresholdCheckboxAnnihilationTooltip"],
			bladeDance = L["DemonHunterHavocThresholdCheckboxBladeDanceTooltip"],
			chaosNova = L["DemonHunterHavocThresholdCheckboxChaosNovaTooltip"],
			chaosStrike = L["DemonHunterHavocThresholdCheckboxChaosStrikeTooltip"],
			deathSweep = L["DemonHunterHavocThresholdCheckboxDeathSweepTooltip"],
			eyeBeam = L["DemonHunterHavocThresholdCheckboxEyeBeamTooltip"],
			throwGlaive = L["DemonHunterHavocThresholdCheckboxThrowGlaiveTooltip"],
		},
		barText = function() return { MetamorphosisText() } end,
	},
	vengeance = {
		thresholds = {
			chaosNova = true,
			felDevastation = true,
			soulCleave = true,
			spiritBomb = true,
		},
		thresholdTooltips = {
			felDevastation = L["DemonHunterVengeanceThresholdCheckboxFelDevastationTooltip"],
		},
		barText = function() return { MetamorphosisText() } end,
	},
	devourer = {
		thresholds = {
			collapsingStarThreshold = true,
			voidRay = true,
		},
		thresholdTooltips = {
			collapsingStarThreshold = L["DemonHunterDevourerThresholdCheckboxCollapsingStarTooltip"],
			voidRay = L["DemonHunterDevourerThresholdCheckboxVoidRayTooltip"],
		},
		thresholdColors = { outOfRange = false },
		defaults = function(settings)
			-- Its class module draws this line, by stacks and from a full entry.
			settings.thresholds.thresholdDictionary.collapsingStarThreshold = Settings:DefaultThresholdDictionaryEntry(true)
		end,
		barText = function()
			return {
				Settings:DefaultBarTextEntry({ text = "$soulFragments", frame = "ComboPoint_1", frameName = L["SoulFragments"] }),
				MetamorphosisText(),
			}
		end,
	},
})
