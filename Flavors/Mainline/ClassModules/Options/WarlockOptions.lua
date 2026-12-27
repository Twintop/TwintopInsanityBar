local _, TRB = ...
local Settings = TRB.Functions.Settings

-- Warlock (Mainline) options: what each specialization adds to its declaration.

TRB.Templates.Options:Install("warlock", {
	demonology = {
		barText = function(_, classic)
			return { Settings:DefaultBuffTimeBarTextEntry("doaTime", "doa", classic, "CENTER", "CENTER") }
		end,
	},
	destruction = {
		defaults = function(settings)
			settings.precision.secondary = 0
		end,
	},
})
