local _, TRB = ...
local L = TRB.Localization
local Settings = TRB.Functions.Settings

-- Evoker (Mainline) options: what each spec adds to its declaration.

---Adds the Essence nodes' text: the time left on the one regenerating.
---@param entries TRB.Classes.Settings.DisplayTextEntry[]
---@param spec TRB.Templates.SpecDefinition
---@return TRB.Classes.Settings.DisplayTextEntry[] entries
local function AddEssenceText(entries, spec)
	return TRB.Templates.Settings:AddNodeText(entries, spec, "secondary", function(node)
		return { text = "{$essence=" .. (node - 1) .. "}[$essenceRegenTime]" }
	end)
end

TRB.Templates.Options:Install("evoker", {
	devastation = {
		barText = function(spec, classic)
			return AddEssenceText({
				Settings:DefaultBuffTimeBarTextEntry("dragonrageTime", "dragonrage", classic, "CENTER", "CENTER"),
				Settings:DefaultBarTextEntry({ text = "{$dragonrageTime}[$dragonrageTime]", frame = "DragonrageBar", frameName = L["DragonrageBar"] }),
			}, spec)
		end,
		barTextSeeds = { "dragonrageBarTextSeeded" },
	},
	preservation = {
		barText = function(spec)
			return AddEssenceText({}, spec)
		end,
	},
	augmentation = {
		barText = function(spec)
			return AddEssenceText({
				Settings:DefaultBarTextEntry({ text = "{$ebonMightTime}[$ebonMightTime]", frame = "EbonMightBar", frameName = L["EbonMightBar"] }),
			}, spec)
		end,
		barTextSeeds = { "ebonMightBarTextSeeded" },
	},
})
