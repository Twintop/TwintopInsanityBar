local _, TRB = ...
local L = TRB.Localization
local OptionsUi = TRB.Functions.OptionsUi
local Settings = TRB.Functions.Settings
local oUi = TRB.Data.constants.optionsUi

-- Priest (Mainline) options: what each specialization adds to its declaration.

local angelicFeatherTextNames = { L["PriestBarTextNameAFCharge1"], L["PriestBarTextNameAFCharge2"], L["PriestBarTextNameAFCharge3"] }
local powerWordTextNames = { L["PriestDisciplineBarTextNamePWRadiance1"], L["PriestDisciplineBarTextNamePWRadiance2"] }
local lightweaverTextNames = {
	L["PriestHolyBarTextNameLWCharge1"], L["PriestHolyBarTextNameLWCharge2"], L["PriestHolyBarTextNameLWCharge3"], L["PriestHolyBarTextNameLWCharge4"],
}

---Adds text to the nodes of one of a specialization's bars.
---@alias TRB.Options.Priest.AddNodeText fun(entries: TRB.Classes.Settings.DisplayTextEntry[], spec: TRB.Templates.SpecDefinition): TRB.Classes.Settings.DisplayTextEntry[]

---Adds the Angelic Feather charges' text: the time left on the one coming back.
---@type TRB.Options.Priest.AddNodeText
local function AddAngelicFeatherText(entries, spec)
	return TRB.Templates.Settings:AddNodeText(entries, spec, "utility", function(node)
		return { name = angelicFeatherTextNames[node], text = "{$afCharges=" .. node - 1 .. "}[$afTime]" }
	end)
end

---Adds the Power Word: Radiance charges' text: the time left on the one coming back.
---@type TRB.Options.Priest.AddNodeText
local function AddPowerWordText(entries, spec)
	return TRB.Templates.Settings:AddNodeText(entries, spec, "secondary", function(node)
		return { name = powerWordTextNames[node], text = "{$pwRadianceTime&$pwRadianceCharges=" .. node - 1 .. "}[$pwRadianceTime]" }
	end)
end

---Adds the Holy Words' text: the time left on the charge coming back.
---@type TRB.Options.Priest.AddNodeText
local function AddHolyWordText(entries, spec)
	local options = {
		{ name = L["PriestHolyBarTextNameHWSerenity1"], text = "{$hwSerenityTime&$hwSerenityCharges=0}[$hwSerenityTime]" },
		{ name = L["PriestHolyBarTextNameHWSerenity2"], text = "{$hwSerenityTime&$hwSerenityCharges=1}[$hwSerenityTime]" },
		{ name = L["PriestHolyBarTextNameHWSanctify1"], text = "{$hwSanctifyTime&$hwSanctifyCharges=0}[$hwSanctifyTime]" },
		{ name = L["PriestHolyBarTextNameHWSanctify2"], text = "{$hwSanctifyTime&$hwSanctifyCharges=1}[$hwSanctifyTime]" },
		{ name = L["PriestHolyBarTextNameHWChastise"], text = "{$hwChastiseTime}[$hwChastiseTime]" },
	}
	return TRB.Templates.Settings:AddNodeText(entries, spec, "holyWords", function(node) return options[node] end)
end

---Adds the Lightweaver charges' text: how many there are and for how long, on the last of them.
---@type TRB.Options.Priest.AddNodeText
local function AddLightweaverText(entries, spec)
	return TRB.Templates.Settings:AddNodeText(entries, spec, "lightweaver", function(node)
		return { name = lightweaverTextNames[node], text = "{$lightweaverStacks=" .. node .. "}[$lightweaverStacks - $lightweaverTime]" }
	end)
end

---Which of Shadow Word: Madness's lines show.
---@type TRB.Templates.PanelBuilder
local function BuildMadnessLineOptions(parent, controls, settings, yCoord)
	local properties = settings.thresholds.specProperties
	controls.swmThresholdSection = OptionsUi.Primitives:BuildSectionHeader(parent, L["PriestShadowSWMThresholdsHeader"], oUi.xCoord, yCoord)
	controls.checkBoxes.dpThresholdOnlyOverShow = OptionsUi.Primitives:BuildCheckboxRow(parent, "TwintopResourceBar_Priest_Shadow_Threshold_Option_shadowWordMadnessOnlyOver",
		L["PriestShadowThresholdCheckboxOnlyCurrentNext"], L["PriestShadowThresholdCheckboxOnlyCurrentNextTooltip"], yCoord - 30,
		function() return properties.shadowWordMadnessThresholdOnlyOverShow end,
		function(checked)
			properties.shadowWordMadnessThresholdOnlyOverShow = checked
			if OptionsUi.GlobalSettings:IsEditingActiveSpec(5, 3) then
				TRB.Functions.Class:TriggerResourceBarUpdates()
			end
		end)
	return yCoord - 60
end

TRB.Templates.Options:Install("priest", {
	discipline = {
		barText = function(spec)
			return AddAngelicFeatherText(AddPowerWordText({}, spec), spec)
		end,
		barTextSeeds = { "angelicFeatherBarTextSeeded", "powerWordBarTextSeeded" },
		defaults = function(settings)
			-- Every combo point bar has a base color, though Power Words are never drawn with it.
			settings.colors.comboPoints.base = { color = "FF000099" }
		end,
	},
	holy = {
		barText = function(spec, classic)
			local entries = { Settings:DefaultBuffTimeBarTextEntry("apotheosisTime", "apotheosis", classic, "CENTER", "CENTER") }
			return AddAngelicFeatherText(AddLightweaverText(AddHolyWordText(entries, spec), spec), spec)
		end,
		barTextSeeds = { "angelicFeatherBarTextSeeded", "holyWordBarTextSeeded", "lightweaverBarTextSeeded" },
	},
	shadow = {
		thresholds = {
			shadowWordMadness = true,
			shadowWordMadness2 = true,
			shadowWordMadness3 = true,
		},
		thresholdLabels = {
			shadowWordMadness2 = L["PriestShadowThresholdShadowWordMadness2Times"],
			shadowWordMadness3 = L["PriestShadowThresholdShadowWordMadness3Times"],
		},
		thresholdColors = { unusable = false },
		flash = { label = L["PriestShadowShadowWordMadness"], shortLabel = L["PriestShadowShadowWordMadnessAbbreviation"] },
		barText = function(spec, classic)
			local entries = { Settings:DefaultBuffTimeBarTextEntry("vfTime", "voidform", classic, "CENTER", "RIGHT") }
			return TRB.Functions.Table:Append(AddAngelicFeatherText(entries, spec), Settings:LoadDefaultManaBarTextSettings(classic))
		end,
		barTextSeeds = { "angelicFeatherBarTextSeeded" },
		defaults = function(settings)
			settings.thresholds.specProperties = { shadowWordMadnessThresholdOnlyOverShow = false }
			settings.colors.text.overThreshold.enabled = true
		end,
		panels = { thresholdSettings = BuildMadnessLineOptions },
	},
})

---Wraps one of the texts above for a list saved before its bar had any.
---@param specName string
---@param addText TRB.Options.Priest.AddNodeText
---@return fun(): TRB.Classes.Settings.DisplayTextEntry[]
local function ForSavedList(specName, addText)
	return function() return addText({}, TRB.Templates.ClassDefinitions.priest.specs[specName]) end
end

TRB.Options.Priest.DisciplineLoadPowerWordBarTextSettings = ForSavedList("discipline", AddPowerWordText)
TRB.Options.Priest.HolyLoadHolyWordBarTextSettings = ForSavedList("holy", AddHolyWordText)
TRB.Options.Priest.HolyLoadLightweaverBarTextSettings = ForSavedList("holy", AddLightweaverText)
-- Every specialization has the same bar.
TRB.Options.Priest.LoadAngelicFeatherBarTextSettings = ForSavedList("discipline", AddAngelicFeatherText)
