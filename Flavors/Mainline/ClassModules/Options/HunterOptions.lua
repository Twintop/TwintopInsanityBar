local _, TRB = ...
local L = TRB.Localization
local Settings = TRB.Functions.Settings

-- Hunter (Mainline) options: what each spec adds to its declaration.

---The bar text of a spec's major buff, and Feign Death's.
---@param buff string
---@param classic boolean?
---@return TRB.Classes.Settings.DisplayTextEntry[]
local function BuffAndFeignDeathText(buff, classic)
	return {
		Settings:DefaultBuffTimeBarTextEntry(buff .. "Time", buff, classic),
		Settings:LoadDefaultFeignDeathBarTextSettings(),
	}
end

TRB.Templates.Options:Install("hunter", {
	beastMastery = {
		thresholds = {
			blackArrow = true,
			cobraShot = false,
			direBeastHawk = true,
			killCommand = true,
			revivePet = false,
			scareBeast = false,
			wailingArrow = true,
			wildThrash = true,
			wingClip = false,
		},
		thresholdTooltips = {
			wailingArrow = L["HunterBeastMasteryThresholdCheckboxWailingArrowTooltip"],
		},
		barText = function(_, classic)
			return BuffAndFeignDeathText("bestialWrath", classic)
		end,
		flash = { label = L["HunterBeastMasteryBestialWrath"] },
	},
	marksmanship = {
		thresholds = {
			aimedShot = true,
			arcaneShot = true,
			blackArrow = true,
			explosiveShot = true,
			killShot = true,
			multiShot = true,
			revivePet = false,
			scareBeast = false,
			wailingArrow = true,
			wingClip = false,
		},
		thresholdLabels = {
			arcaneShot = L["HunterMarksmanshipThresholdCheckboxArcaneShotChimeraShot"],
			killShot = L["HunterMarksmanshipThresholdCheckboxKillShot"],
		},
		thresholdTooltips = {
			aimedShot = L["HunterMarksmanshipThresholdCheckboxAimedShotTooltip"],
			explosiveShot = L["HunterMarksmanshipThresholdCheckboxExplosiveShotTooltip"],
			killShot = L["HunterMarksmanshipThresholdCheckboxKillShotTooltip"],
			wailingArrow = L["HunterMarksmanshipThresholdCheckboxWailingArrowTooltip"],
		},
		barText = function(_, classic)
			return BuffAndFeignDeathText("trueshot", classic)
		end,
		spendingOverlay = "FFAAAAAA",
	},
	survival = {
		thresholds = {
			boomstick = true,
			hatchetToss = true,
			raptorStrike = true,
			raptorSwipe = true,
			revivePet = false,
			scareBeast = false,
			wingClip = false,
		},
		barText = function(_, classic)
			return BuffAndFeignDeathText("takedown", classic)
		end,
	},
})
