local _, TRB = ...
local L = TRB.Localization
local OptionsUi = TRB.Functions.OptionsUi
local Settings = TRB.Functions.Settings
local oUi = TRB.Data.constants.optionsUi

-- Paladin (Mainline) options: what Retribution adds to its declaration.

TRB.Templates.Options:Install("paladin", {
	retribution = {
		barText = function()
			return {
				Settings:DefaultBarTextEntry({ name = L["PositionMiddle"], text = "{$awTime}[#aw$awTime]" }),
			}
		end,
		defaults = function(settings)
			settings.endOf.avengingWrath.indicatorSource = "both"
		end,
		panels = {
			indicatorColors = function(parent, controls, settings, yCoord)
				yCoord = yCoord - 40
				OptionsUi.Primitives:BuildSectionHeader(parent, L["PaladinRetributionAvengingWrathSource"], oUi.xCoord, yCoord)

				yCoord = yCoord - 30
				controls.dropDown.avengingWrathIndicatorSource = OptionsUi.Primitives:BuildDropdown(parent,
					"TwintopResourceBar_Paladin_Retribution_AvengingWrathIndicatorSource", nil, TRB.Classes.Mainline.Paladin.AvengingWrathSourceOptions,
					function() return settings.endOf.avengingWrath.indicatorSource end,
					function(value) settings.endOf.avengingWrath.indicatorSource = value end,
					oUi.xCoord, yCoord)
				return yCoord - 30
			end,
		},
	},
})
