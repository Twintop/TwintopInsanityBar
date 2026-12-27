local _, TRB = ...
local L = TRB.Localization
local Settings = TRB.Functions.Settings

-- Warrior (Mainline) options: what each specialization adds to its declaration.

local whirlwindTextNames = {
	L["WarriorFuryBarTextNameWWCharge1"], L["WarriorFuryBarTextNameWWCharge2"], L["WarriorFuryBarTextNameWWCharge3"], L["WarriorFuryBarTextNameWWCharge4"],
}

---Adds the Whirlwind charges' text: how many are left, and for how long.
---@param entries TRB.Classes.Settings.DisplayTextEntry[]
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Classes.Settings.DisplayTextEntry[] entries
local function AddWhirlwindText(entries, spec)
	return TRB.Templates.Settings:AddNodeText(entries, spec, "secondary", function(node)
		return { name = whirlwindTextNames[node], text = "{$wwCharges=" .. node .. "}[$wwCharges - $wwTime]" }
	end)
end

TRB.Templates.Options:Install("warrior", {
	arms = {
		thresholds = {
			cleave = true,
			executeMaximum = true,
			executeMinimum = false,
			hamstring = false,
			impendingVictory = true,
			mortalStrike = true,
			rend = false,
			shieldBlock = false,
			slam = false,
			thunderClap = false,
			whirlwind = true,
		},
		thresholdLabels = {
			executeMaximum = L["WarriorArmsThresholdExecuteMaximum"],
			executeMinimum = L["WarriorArmsThresholdExecuteMinimum"],
		},
		thresholdTooltips = {
			executeMaximum = L["WarriorArmsThresholdExecuteMaximumTooltip"],
			executeMinimum = L["WarriorArmsThresholdExecuteMinimumTooltip"],
			shieldBlock = L["WarriorArmsThresholdShieldBlockTooltip"],
		},
	},
	fury = {
		thresholds = {
			executeMaximum = true,
			executeMinimum = true,
			hamstring = false,
			impendingVictory = true,
			rampage = true,
			shieldBlock = false,
			slam = false,
			thunderClap = false,
		},
		thresholdLabels = {
			executeMaximum = L["WarriorFuryThresholdExecuteMaximum"],
			executeMinimum = L["WarriorFuryThresholdExecuteMinimum"],
		},
		thresholdTooltips = {
			executeMaximum = L["WarriorFuryThresholdExecuteMaximumTooltip"],
			executeMinimum = L["WarriorFuryThresholdExecuteMinimumTooltip"],
			shieldBlock = L["WarriorFuryThresholdShieldBlockTooltip"],
		},
		barText = function(spec)
			local entries = AddWhirlwindText({}, spec)
			entries[#entries + 1] = Settings:DefaultBarTextEntry({ text = "{$enrageTime}[$enrageTime]", frame = "EnrageBar", frameName = L["EnrageBar"] })
			return entries
		end,
		barTextSeeds = { "enrageBarTextSeeded", "whirlwindBarTextSeeded" },
	},
	protection = {
		thresholds = {
			executeMaximum = true,
			executeMinimum = false,
			hamstring = false,
			ignorePain = true,
			impendingVictory = true,
			revenge = true,
			shieldBlock = true,
			slam = false,
			whirlwind = false,
		},
		thresholdLabels = {
			executeMaximum = L["WarriorProtectionThresholdExecuteMaximum"],
			executeMinimum = L["WarriorProtectionThresholdExecuteMinimum"],
		},
		thresholdTooltips = {
			executeMaximum = L["WarriorProtectionThresholdExecuteMaximumTooltip"],
			executeMinimum = L["WarriorProtectionThresholdExecuteMinimumTooltip"],
			shieldBlock = L["WarriorProtectionThresholdShieldBlockTooltip"],
		},
		barText = function(spec)
			local options = {
				{ text = "{$ignorePainTime}[$ignorePainTime]" },
				{ text = "$ignorePainAbsorb%", justify = "CENTER" },
				{ text = "{$shieldBlockTime}[$shieldBlockTime -] $shieldBlockCharges/$shieldBlockMaxCharges" },
			}
			return TRB.Templates.Settings:AddNodeText({}, spec, "defensives", function(node) return options[node] end)
		end,
	},
})

---The Whirlwind charges' default bar text, for a list saved before the bar had any.
---@return TRB.Classes.Settings.DisplayTextEntry[]
function TRB.Options.Warrior.FuryLoadWhirlwindBarTextSettings()
	return AddWhirlwindText({}, TRB.Templates.ClassDefinitions.warrior.specs.fury)
end
