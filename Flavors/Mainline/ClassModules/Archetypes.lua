local _, TRB = ...
local L = TRB.Localization

-- The resource archetypes Mainline's class files declare their specs with.

---@type table<string, TRB.Templates.Archetype>
TRB.Templates.Archetypes = {
	focus = {
		key = "focus",
		powerType = Enum.PowerType.Focus,
		powerToken = "FOCUS",
		resourceType = "Focus",
		resourceName = L["ResourceFocus"],
		variable = "focus",
		labels = { value = L["HunterMarksmanshipBarTextVariable_focus"], max = L["HunterMarksmanshipBarTextVariable_focusMax"], casting = L["HunterMarksmanshipBarTextVariable_casting"] },
		defaultMax = 100,
		defaultText = "resource",
		castsSpend = true,
		colors = { textCurrent = "FFAB5124", textCasting = "FFFFFFFF", textPassive = "FF005500", barBase = "FFFF8040", barBorder = "FFAB5124", barBackground = "66000000" },
	},
}
