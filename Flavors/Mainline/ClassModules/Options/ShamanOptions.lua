local _, TRB = ...
local L = TRB.Localization
local Settings = TRB.Functions.Settings
local Table = TRB.Functions.Table

-- Shaman (Mainline) options: what each specialization adds to its declaration.

---Default bar text with Ascendance's time in the middle.
---@type fun(spec: TRB.Templates.SpecDefinition, classic: boolean?): TRB.Classes.Settings.DisplayTextEntry[]
local function LoadAscendanceBarText(_, classic)
	return { Settings:DefaultBuffTimeBarTextEntry("ascendanceTime", "ascendance", classic, "CENTER", "CENTER") }
end

TRB.Templates.Options:Install("shaman", {
	elemental = {
		thresholds = {
			earthShock = true,
			earthquake = true,
			earthquakeTargeted = true,
			elementalBlast = true,
		},
		thresholdLabels = {
			earthquakeTargeted = L["ShamanElementalThresholdEarthquakeTargeted"],
		},
		thresholdColors = { unusable = false },
		flash = { label = L["ShamanElementalEarthShockElementalBlast"], shortLabel = L["ShamanElementalEarthShockElementalBlastAbbreviation"] },
		spendingOverlay = "FFAAAAAA",
		barText = function(_, classic)
			local entries = { Settings:DefaultBuffTimeBarTextEntry("ascendanceTime", "ascendance", classic, "CENTER", "RIGHT") }
			Table:Append(entries, Settings:LoadDefaultManaBarTextSettings(classic))
			return Table:Append(entries, Settings:LoadDefaultElementalBlastBuffsBarTextSettings())
		end,
		barTextSeeds = { "elementalBlastBuffsBarTextSeeded" },
	},
	enhancement = {
		barText = LoadAscendanceBarText,
	},
	restoration = {
		barText = LoadAscendanceBarText,
	},
})
