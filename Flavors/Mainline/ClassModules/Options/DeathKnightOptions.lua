local _, TRB = ...
local L = TRB.Localization
local OptionsUi = TRB.Functions.OptionsUi
local Settings = TRB.Functions.Settings

-- Death Knight (Mainline) options: what each specialization adds to its declaration.

---Adds the Runes' text: the time left until each is ready.
---@param entries TRB.Classes.Settings.DisplayTextEntry[]
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Classes.Settings.DisplayTextEntry[] entries
local function AddRuneText(entries, spec)
	return TRB.Templates.Settings:AddNodeText(entries, spec, "secondary", function(node)
		local variable = "$rune" .. node .. "Time"
		return { text = "{" .. variable .. "}[" .. variable .. "]" }
	end)
end

TRB.Templates.Options:Install("deathknight", {
	blood = {
		thresholds = {
			deathCoil = true,
			deathStrike = true,
			raiseAlly = false,
		},
		barText = function(spec)
			return AddRuneText({
				Settings:DefaultBarTextEntry({ name = L["ResourceBoneShield"], text = "$boneShieldStacks", frame = "Container::boneShield", frameName = L["BoneShieldContainer"] }),
				Settings:DefaultBarTextEntry({ name = L["ResourceCoagulatingBlood"], text = "$coagulatingBloodStacks", frame = "CoagulatingBloodBar", frameName = L["CoagulatingBloodBar"] }),
			}, spec)
		end,
		barTextSeeds = { "boneShieldBarTextSeeded", "coagulatingBloodBarTextSeeded" },
		panels = {
			coagulatingBloodBar = function(parent, controls, settings, yCoord)
				return OptionsUi.Colors:GenerateCustomBarMaxValueOptions(parent, controls, settings, 6, 1, yCoord - 60, "coagulatingBlood",
					L["ResourceCoagulatingBlood"], 1, TRB.Data.maxResource.deathknight.blood.coagulatingBlood)
			end,
		},
	},
	frost = {
		thresholds = {
			breathOfSindragosa = true,
			deathCoil = false,
			deathStrike = false,
			frostStrike = true,
			glacialAdvance = true,
		},
		barText = function(spec)
			return AddRuneText({}, spec)
		end,
	},
	unholy = {
		thresholds = {
			deathCoil = true,
			deathStrike = true,
			epidemic = true,
			raiseAlly = false,
			zombify = true,
		},
		barText = function(spec)
			return AddRuneText({}, spec)
		end,
	},
})
