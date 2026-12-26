local _, TRB = ...
local L = TRB.Localization
local OptionsUi = TRB.Functions.OptionsUi
local Settings = TRB.Functions.Settings
local oUi = TRB.Data.constants.optionsUi

-- Mage (Mainline) options: what each specialization adds to its declaration.

local barTypes = TRB.Classes.BarTypeRegistry:GetInstance()

-- When one of Shatter's custom stacks has a color of its own.
local shatterIndicatorModes = {
	{ value = "disabled", label = L["Disabled"] },
	{ value = "spellslinger", label = L["MageFrostShatterCustomIndicatorModeSpellslinger"] },
	{ value = "frostfire", label = L["MageFrostShatterCustomIndicatorModeFrostfire"] },
	{ value = "enabled", label = L["Enabled"] },
}

---The number of stacks each of Arcane Salvo's colors starts at.
---@type TRB.Templates.PanelBuilder
local function BuildSalvoRangeOptions(parent, controls, settings, yCoord)
	local barType = barTypes:Get("arcaneSalvo")
	OptionsUi.CustomBarColors:GenerateCustomBarRangeValueOptions(parent, controls, settings, 8, 1, yCoord - 60, barType, barType.thresholdMax)
end

---The color of the Fire Blast charge that is coming back.
---@type TRB.Templates.BarRowBuilder
local function BuildRechargingColor(parent, controls, _, yCoord)
	return OptionsUi.CustomBarColors:GenerateCustomBarPartialFillColorOptions(parent, controls, TRB.Data.settings.mage.fire, 8, 2, yCoord,
		barTypes:Get("fireBlastCharges"), L["MageFireFireBlast"])
end

---Redraws the bars after one of Shatter's colors changed, when Frost is being played.
local function RedrawShatter()
	if OptionsUi.GlobalSettings:IsEditingActiveSpec(8, 3) then
		TRB.Data.cache.colors.bar = {}
		TRB.Data.lookupDirty = true
		TRB.Functions.Class:TriggerResourceBarUpdates()
	end
end

---Whether Shatter shows Ice Lance's charges or its single stacks, beside its fill color, and the colors of its custom stacks.
---@type TRB.Templates.BarRowBuilder
local function BuildShatterRows(parent, controls, colors, yCoord)
	local barSettings = TRB.Data.settings.mage.frost.bars.shatter
	controls.checkBoxes.shatterChargeView = OptionsUi.Primitives:BuildCheckboxRow(parent, "TwintopResourceBar_Mage_Frost_shatterChargeView",
		L["MageFrostCheckboxShatterChargeView"], L["MageFrostCheckboxShatterChargeViewTooltip"], yCoord + 60,
		function() return barSettings.chargeView end,
		function(checked)
			barSettings.chargeView = checked
			OptionsUi.Layout:RefreshCustomBarSizeTitles(controls, barTypes:Get("shatter"), barSettings)
			if OptionsUi.GlobalSettings:IsEditingActiveSpec(8, 3) and TRB.Frames.barGroups ~= nil then
				-- The number of nodes changes with it.
				TRB.Templates.Runtime.installed.LayOutBars()
				TRB.Functions.Bar:HideResourceBar()
				TRB.Functions.Class:TriggerResourceBarUpdates()
				TRB.Functions.BarText:CreateBarTextFrames()
				TRB.Data.lookupDirty = true
				TRB.Functions.BarText:UpdateResourceBarText(TRB.Data.specCache.mage_frost.settings, true)
			end
		end)

	local pickers = {}
	controls.colors.bars.shatter.customIndicators = pickers
	for i, indicator in ipairs(colors.customIndicators) do
		controls.dropDown["shatterCustomIndicator" .. i] = OptionsUi.Primitives:BuildDropdown(parent, "TwintopResourceBar_Mage_Frost_shatterCustomIndicator" .. i, nil, shatterIndicatorModes,
			function() return indicator.mode or "disabled" end,
			function(value)
				indicator.mode = value
				RedrawShatter()
			end,
			oUi.xCoord, yCoord)
		OptionsUi.ColorPickers:BuildGradientColorRow(parent, pickers, colors.customIndicators, i, string.format(L["MageFrostShatterCustomIndicatorColor"], i), yCoord, 8, 3)
		yCoord = yCoord - 35
	end
	return yCoord
end

---The number of stacks each of Shatter's custom colors is for.
---@type TRB.Templates.PanelBuilder
local function BuildShatterStackOptions(parent, controls, settings, yCoord)
	yCoord = yCoord - 30
	OptionsUi.Primitives:BuildSectionHeader(parent, L["MageFrostHeaderShatterCustomIndicators"], oUi.xCoord, yCoord)
	OptionsUi.Primitives:BuildLabel(parent, L["MageFrostShatterCustomIndicatorNote"], oUi.xCoord, yCoord - 30, oUi.dropdownWidth * 2, 42)
	yCoord = yCoord - 80
	for i, indicator in ipairs(settings.colors.bars.shatter.customIndicators) do
		local isLeft = i % 2 == 1
		local slider = OptionsUi.Primitives:BuildSlider(parent, string.format(L["MageFrostShatterCustomIndicatorStacks"], i), 1, barTypes:Get("shatter").maxNodes, indicator.value, 1, 0,
			oUi.sliderWidth, oUi.sliderHeight, isLeft and oUi.xCoord or oUi.xCoord2, yCoord)
		controls["shatterCustomIndicator" .. i .. "Stacks"] = slider
		slider:SetScript("OnValueChanged", function(self, value)
			value = OptionsUi.Primitives:EditBoxSetTextMinMax(self, value)
			indicator.value = TRB.Functions.Number:RoundTo(value, 0, nil, true)
			RedrawShatter()
		end)
		if not isLeft then
			yCoord = yCoord - 60
		end
	end
end

TRB.Templates.Options:Install("mage", {
	arcane = {
		barText = function(_, classic)
			return {
				Settings:DefaultBuffTimeBarTextEntry("arcaneSurgeTime", "arcaneSurge", classic, "CENTER", "CENTER"),
				Settings:DefaultBarTextEntry({ text = "$arcaneSalvoStacks", frame = "ArcaneSalvoBar", frameName = L["ArcaneSalvoBar"], name = L["ResourceMageArcaneSalvo"] }),
			}
		end,
		barTextSeeds = { "arcaneSalvoBarTextSeeded" },
		panels = { arcaneSalvoBar = BuildSalvoRangeOptions },
	},
	fire = {
		barText = function(_, classic)
			local entries = { Settings:DefaultBuffTimeBarTextEntry("combustionTime", "combustion", classic, "CENTER", "CENTER") }
			return TRB.Functions.Table:Append(entries, Settings:LoadDefaultFireBlastChargeBarTextSettings())
		end,
		barRows = { fireBlastCharges = BuildRechargingColor },
	},
	frost = {
		barText = function()
			return { Settings:DefaultBarTextEntry({ text = "$shatterStacks", frame = "Container::shatter", frameName = L["ShatterContainer"], name = L["ResourceMageShatter"] }) }
		end,
		barTextSeeds = { "shatterBarTextSeeded" },
		barRows = { shatter = BuildShatterRows },
		panels = { shatterBar = BuildShatterStackOptions },
	},
})
