-- Checks the shapeshift forms that stay with a bar on Global Options or a preset (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
-- The rows each options table was last given, by the frame it is in.
local tableRows = {}

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 2, holdDeferredSetup = true })
end

-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
	rawset(ctx.TRB.Details.addonData.libs.ScrollingTable, "CreateST", function(_, _, _, _, _, parent)
		local st = { frame = desktop.CreateFrame("Frame") }
		function st:SetData(rows) tableRows[parent] = rows end
		return setmetatable(st, { __index = function() return function() end end })
	end)
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
	end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end
	local descriptor = TRB.Functions.Character:GetActiveSpecDescriptor()
	if descriptor == nil or descriptor.forms == nil or not descriptor.forms.conditionsStayWithBar then
		check("Only a class whose bars keep their forms has something to try", true)
		return
	end

	local BarVisibility, Character = TRB.Functions.BarVisibility, TRB.Functions.Character
	local Copy = function(value) return TRB.Functions.Table:DeepCopy(value) end
	local character = TRB.Data.character
	local className, specName = character.className, character.specName
	local core = TRB.Data.settings.core
	local spec = TRB.Data.settings[className][specName]
	local CAT, BEAR, MOONKIN = "isDruidCatForm", "isDruidBearForm", "isDruidMoonkinForm"

	-- A bar Global Options have no entry for, which follows the resource bar's.
	local FOLLOWER = "driverBar"
	TRB.Classes.BarTypeRegistry:GetInstance():Register(TRB.Classes.BarTypeDefinition:New({
		key = FOLLOWER, displayName = "Follower", globalKey = "primary", minMaxMode = "custom",
	}))
	spec.displayBar[FOLLOWER] = Copy(spec.displayBar.primary)
	local entry = spec.displayBar[FOLLOWER]

	---Gives an entry hide conditions of its own, and nothing it follows.
	local function Reset(conditions)
		for key in pairs(entry.hideConditions) do
			entry.hideConditions[key] = false
		end
		for _, key in ipairs(conditions) do
			entry.hideConditions[key] = true
		end
		entry.presetId, entry.useGlobal, entry.neverShow, entry.alwaysShow = nil, false, false, true
	end
	---What the bar shows with now.
	local function Shown()
		Character:FillSpecializationCacheSettings(className, specName)
		return TRB.Data.specCache[character.compositeKey].settings.displayBar[FOLLOWER]
	end
	---The hide conditions that are on, as one string.
	local function Hides(source)
		local keys = {}
		for key, value in pairs(source.hideConditions) do
			if value == true then
				keys[#keys + 1] = key
			end
		end
		table.sort(keys)
		return table.concat(keys, " ")
	end
	local function same(label, value, expected)
		check(label, value == expected, tostring(value) .. " instead of " .. tostring(expected))
	end

	-- Global Options.
	local coreEntry = core.displayBar.primary
	coreEntry.presetId = nil
	coreEntry.hideConditions = { inVehicle = true }
	coreEntry.fadeDelay, coreEntry.neverShow = 7, false
	Reset({ CAT, "isDead" })
	same("A bar of its own shows its own entry", Hides(Shown()), "isDead isDruidCatForm")
	entry.useGlobal = true
	check("A bar can follow another bar's Global Options entry", BarVisibility:IsEntryGlobal(FOLLOWER, core.displayBar, spec.displayBar, false) and Shown().fadeDelay == 7)
	same("On Global Options it keeps its forms and nothing else", Hides(Shown()), "inVehicle isDruidCatForm")
	coreEntry.hideConditions[BEAR] = true
	same("A form on Global Options is added to them", Hides(Shown()), "inVehicle isDruidBearForm isDruidCatForm")
	check("and Global Options stay as they are", coreEntry.hideConditions[CAT] == nil)
	coreEntry.neverShow = true
	check("Never Show is Global Options' there", Shown().neverShow == true)
	coreEntry.neverShow, coreEntry.hideConditions[BEAR] = false, false
	Character:FillSpecializationCacheSettings(className, specName)

	-- Presets.
	local source = Copy(coreEntry)
	source.hideConditions = { onTaxi = true, [MOONKIN] = true }
	local preset = BarVisibility:NewPreset(source, "standard", "Driver")
	same("A preset made from Global Options takes its forms along", Hides(preset), "isDruidMoonkinForm onTaxi")
	Reset({ CAT, "isDead" })
	BarVisibility:LinkEntry(entry, preset.guid, true)
	same("On a preset the bar's own entry keeps its forms", Hides(entry), "isDruidCatForm onTaxi")
	check("a form it doesn't hide in stays off, not unset", entry.hideConditions[BEAR] == false)
	same("and it hides in the preset's too", Hides(Shown()), "isDruidCatForm isDruidMoonkinForm onTaxi")
	preset.hideConditions = { inPetBattle = true }
	BarVisibility:PushPresetToEntries(preset.guid)
	same("Editing the preset leaves them alone", Hides(entry), "inPetBattle isDruidCatForm")
	local coreHealth = core.displayBar.health
	coreHealth.presetId = nil
	coreHealth.hideConditions[CAT] = true
	BarVisibility:LinkEntry(coreHealth, preset.guid)
	same("A bar of Global Options takes a preset whole", Hides(coreHealth), "inPetBattle")
	coreHealth.presetId = nil
	preset.hideConditions = { inPetBattle = true, [MOONKIN] = true }
	BarVisibility:PushPresetToEntries(preset.guid)
	same("Counted once as in use", BarVisibility:CountPresetUses(preset.guid), 1)
	BarVisibility:UnlinkEntry(entry, true)
	same("Leaving the preset keeps what the bar was showing", Hides(entry), "inPetBattle isDruidCatForm isDruidMoonkinForm")
	check("and the preset is gone", entry.presetId == nil)
	coreEntry.presetId, entry.useGlobal = preset.guid, true
	local usesOnGlobal = BarVisibility:CountPresetUses(preset.guid)
	entry.useGlobal = false
	same("On Global Options a bar counts for the preset of the entry it follows", usesOnGlobal - BarVisibility:CountPresetUses(preset.guid), 1)
	coreEntry.presetId = nil
	Reset({ CAT })
	BarVisibility:LinkEntry(entry, preset.guid, true)
	BarVisibility:UnlinkPreset(preset.guid)
	same("Deleting the preset keeps what the bar was showing too", Hides(entry), "inPetBattle isDruidCatForm isDruidMoonkinForm")

	local fromBar = BarVisibility:NewPreset(entry, "standard", "Driver 2", true)
	same("A preset made from the bar leaves the forms out", Hides(fromBar), "inPetBattle")
	local other = Copy(entry)
	other.hideConditions = { [BEAR] = true, isDead = true }
	BarVisibility:CopyPresetFields(other, entry, true)
	same("Copying from another bar leaves them out too", Hides(entry), "isDead isDruidCatForm isDruidMoonkinForm")

	-- Imports: another player's preset under the same id, and a bar with forms of its own.
	entry.presetId = fromBar.guid
	entry.hideConditions = { inPetBattle = true, [BEAR] = true }
	---@param flags table? # what else the imported settings have next to their bars
	local function KeptPreset(flags)
		return BarVisibility:GetImportedPresetId(entry, FOLLOWER, BarVisibility:GetPresets(), flags or {})
	end
	same("An imported bar keeps its preset whatever its forms", KeptPreset(), fromBar.guid)
	local oldFlag = descriptor.forms.exportDisplayBarKeys ~= nil and descriptor.forms.exportDisplayBarKeys[1] or nil
	if oldFlag ~= nil then
		same("but its forms count in settings from before they stayed with the bar", KeptPreset({ [oldFlag] = true }), nil)
	end
	entry.hideConditions.isDead = true
	same("and so does anything else that differs", KeptPreset(), nil)

	-- A new install's bars take the shipped presets.
	local shipped = BarVisibility:GetPresetsOrdered("standard", TRB.Functions.Settings:DefaultVisibilityPresets())[1]
	core.visibilityPresets = { [shipped.guid] = shipped }
	Reset({ CAT })
	BarVisibility:CopyPresetFields(shipped, entry, true)
	entry.presetId, spec.displayBar.presetAutoLink = nil, nil
	TRB.Functions.Settings:AutoLinkVisibilityPresets(TRB.Data.settings)
	same("A bar that hides in a form of its own is linked to the preset it matches", entry.presetId, shipped.guid)
	if oldFlag ~= nil then
		entry.presetId, spec.displayBar.presetAutoLink, spec.displayBar[oldFlag] = nil, nil, true
		TRB.Functions.Settings:AutoLinkVisibilityPresets(TRB.Data.settings)
		same("but not in settings from before, where the preset would have hidden it in its own forms alone", entry.presetId, nil)
		spec.displayBar[oldFlag] = nil
	end

	-- The secondary bar on Global Options keeps its place on a bar that Global Options can't name.
	local flags = core.global[className][specName]
	spec.bars[FOLLOWER] = Copy(spec.bar)
	spec.comboPoints = spec.comboPoints or Copy(core.comboPoints)
	spec.comboPoints.anchor = { barKey = FOLLOWER, anchorPoint = "TOP", attachPoint = "BOTTOM", xOffset = 3, yOffset = 4, matchWidth = true, matchHeight = true }
	core.comboPoints.width, core.comboPoints.anchor = 33, { barKey = "primary", anchorPoint = "BOTTOM", attachPoint = "TOP", xOffset = 0, yOffset = 0, matchWidth = false, matchHeight = false }
	flags.comboPoints = true
	local function Anchor()
		Character:FillSpecializationCacheSettings(className, specName)
		local points = TRB.Data.specCache[character.compositeKey].settings.comboPoints
		local anchor = points.anchor
		return table.concat({ points.width, anchor.barKey, anchor.yOffset, tostring(anchor.matchWidth), tostring(anchor.matchHeight) }, " ")
	end
	same("Combo Points on Global Options stay on a bar that follows the resource bar", Anchor(), "33 driverBar 4 false false")
	spec.comboPoints.anchor.barKey = "health"
	same("and go where Global Options say otherwise", Anchor(), "33 primary 0 false false")

	-- The options.
	TRB.Details.addonData.optionsPanelFinished = true
	TRB.Options:ConstructOptionsPanel()
	local Tabs = TRB.Functions.OptionsUi.Tabs
	for prefix, panel in pairs(Tabs.sectionedPanels) do
		if prefix ~= "Global" then
			Tabs:EnsureTabConstructed(panel, "barVisibility")
		end
	end
	local L = TRB.Localization
	local controls = TRB.Frames.interfaceSettingsFrameContainer.controls[character.compositeKey]
	local dropdown = controls.dropDown.selectedOwnForms
	check("The class's Visibility tab has the forms above the cover", dropdown ~= nil)
	local api = TRB.Functions.OptionsUi.Visibility:GetApi(character.classId, character.specId, nil)
	-- The stubs' table has no rows to scroll to.
	TRB.Functions.OptionsUi.Primitives.ScrollTableToRow = function() end
	local isOffered, isSelectedNow, generator = nil, nil, nil
	dropdown.SetShown = function(_, isShown) isOffered = isShown end
	dropdown.SetupMenu = function(_, fn) generator = fn end
	core.displayBar.health.hideConditions = {}
	local health = spec.displayBar.health
	health.useGlobal, health.presetId = true, nil
	health.hideConditions = { [CAT] = true }
	api.Refresh()
	api.SelectByDisplayBarKey("health")
	check("A bar on Global Options offers its forms", isOffered == true and generator ~= nil)
	---Opens the menu and clicks a form.
	local function Click(label)
		local titles, clicked = {}, false
		local root = {}
		root.CreateTitle = function(_, title) titles[#titles + 1] = title end
		root.CreateDivider = function() end
		root.CreateCheckbox = function(_, name, isSelected, toggle)
			if name == label then
				clicked = true
				toggle()
				isSelectedNow = isSelected()
			end
		end
		---@diagnostic disable-next-line: need-check-nil
		generator(dropdown, root)
		return clicked and titles[1] or nil
	end
	same("Its menu lists the class's forms", Click(L["ShowBarVisibilityConditionDruidBearForm"]), L["ShowBarVisibilityGroupDruidForms"])
	check("A click changes the bar's own entry", isSelectedNow == true and health.hideConditions[BEAR] == true and core.displayBar.health.hideConditions[BEAR] == nil)
	local live = TRB.Data.specCache[character.compositeKey].settings.displayBar.health
	check("and what shows", live.hideConditions[BEAR] == true and live.hideConditions[CAT] == true)
	health.useGlobal = false
	api.Refresh()
	api.SelectByDisplayBarKey("health")
	check("A bar of its own has them in the usual menu", isOffered == false)

	-- A bar of the class that follows the resource bar's entry: its row, its cover, and the menus.
	local Visibility = TRB.Functions.OptionsUi.Visibility
	entry = spec.displayBar.rage
	coreEntry.hideConditions = { inVehicle = true }
	local cover, actions = controls.barVisibilityDetailCover, controls.buttons.barActions
	---Opens the bar's row and returns its cells.
	local function Row()
		api.Refresh()
		api.SelectByDisplayBarKey("rage")
		for _, row in ipairs(tableRows[controls.barVisibilityContainer]) do
			if row.cols[1].value == "rage" then
				return row.cols
			end
		end
		return {}
	end
	local function Press(button)
		button:GetScript("OnClick")(button)
	end
	local function NewMenu()
		local menu = { entries = {} }
		function menu:CreateTitle() end
		function menu:CreateDivider() end
		function menu:SetScrollMode() end
		function menu:CreateButton(label, onClick)
			local child = NewMenu()
			child.onClick = onClick
			self.entries[label] = child
			return child
		end
		function menu:CreateCheckbox(label, _, toggle) self:CreateButton(label, toggle) end
		return menu
	end
	local menu = NewMenu()
	desktop.MenuUtil = { CreateContextMenu = function(owner, fill)
		menu = NewMenu()
		fill(owner, menu)
	end }
	---Opens a button's menu and clicks the last of these labels, each inside the one before it.
	local function Pick(button, ...)
		Press(button)
		local item = menu
		for _, label in ipairs({ ... }) do
			item = item.entries[label]
		end
		item.onClick()
	end
	---@type table?
	local popup = nil
	desktop.StaticPopup_Show = function(_, _, _, data) popup = data end

	Reset({ CAT })
	entry.useGlobal = true
	local cells = Row()
	same("A bar that follows another bar's entry names that one", cells[5].value, string.format(L["BarVisibilitySettingsSourceGlobalNamed"], string.format(L["BarVisibilityBarNamePrimary"], L["Resource"])))
	entry.hideConditions[BEAR] = true
	check("Its row counts the forms it hides in", Row()[4].value ~= cells[4].value)
	entry.hideConditions[BEAR] = false
	Row()
	local opened, OpenGlobalVisibility = nil, Visibility.OpenGlobalVisibility
	Visibility.OpenGlobalVisibility = function(_, key) opened = key end
	Press(cover.openButton)
	Visibility.OpenGlobalVisibility = OpenGlobalVisibility
	same("Its cover opens that entry on Global Options", opened, "primary")
	Press(cover.customizeButton)
	same("and gives the bar settings of its own, its forms included", Hides(entry), "inVehicle isDruidCatForm")
	check("off Global Options", entry.useGlobal == false)

	local globalPanel = Tabs.sectionedPanels.Global
	Tabs:EnsureTabConstructed(globalPanel, "barVisibility")
	local globalApi, allBox = Visibility:GetApi(nil, nil, nil), TRB.Frames.interfaceSettingsFrameContainer.controls.global.checkBoxes.enableAllDisplayBar
	globalApi.Refresh()
	local count = allBox.specCount:GetText()
	entry.useGlobal = true
	globalApi.Refresh()
	check("Global Options count such a bar", allBox.specCount:GetText() ~= count, count)
	entry.useGlobal = false
	Press(allBox)
	check("and their box for every specialization reaches it", entry.useGlobal == true)

	-- Presets.
	preset.hideConditions = { inPetBattle = true }
	core.visibilityPresets[preset.guid] = preset
	Reset({ CAT })
	Row()
	Pick(actions, L["BarVisibilityLinkToPreset"], "Driver")
	same("Picking a preset keeps the bar's forms", Hides(entry), "inPetBattle isDruidCatForm")
	same("on that preset", entry.presetId, preset.guid)
	Row()
	Press(cover.customizeButton)
	same("Customize keeps them too", Hides(entry), "inPetBattle isDruidCatForm")
	same("without the preset", entry.presetId, nil)
	Row()
	Pick(actions, L["BarVisibilitySaveAsPreset"])
	---@diagnostic disable-next-line: need-check-nil
	popup.onAccept("Driver 3")
	local saved = nil
	for _, other in pairs(core.visibilityPresets) do
		saved = other.name == "Driver 3" and other or saved
	end
	same("Save as a Preset leaves them out", saved ~= nil and Hides(saved), "inPetBattle")
	preset.alwaysShow, preset.conditions = false, {}
	BarVisibility:LinkEntry(entry, preset.guid, true)
	entry.neverShow = true
	Visibility:SetBarEnabled(character.classId, character.specId, "rage", true)
	same("and so does turning on a bar whose preset never shows it", Hides(entry), "inPetBattle isDruidCatForm")
	check("which then always shows", entry.alwaysShow == true and entry.presetId == nil and not entry.neverShow)

	-- Copies.
	health.hideConditions, health.useGlobal = { [BEAR] = true, isDead = true }, false
	Row()
	Pick(actions, L["BarVisibilityCopyFrom"], L["BarVisibilityBarNameHealth"])
	same("Copying from another bar in its menu leaves the forms alone", Hides(entry), "isDead isDruidCatForm")
	Pick(actions, L["BarVisibilityCopyFrom"], L["BarVisibilityCopyFromGlobal"])
	same("and Global Options' are those of the entry it would follow", Hides(entry), "inVehicle isDruidCatForm")
	local apply = controls.buttons.applyToBars
	Pick(apply, L["BarVisibilityApplyChooseBars"], Row()[2].value)
	Pick(apply, L["BarVisibilityApplyCopyFrom"], L["BarVisibilityBarNameHealth"])
	same("So does Apply to Bars", Hides(entry), "isDead isDruidCatForm")
	Pick(apply, L["BarVisibilityApplyLinkTo"], "Driver")
	same("with a preset as well", Hides(entry), "inPetBattle isDruidCatForm")
	entry = spec.displayBar[FOLLOWER]

	-- An exported specialization, imported again.
	local stored = {}
	desktop.C_EncodingUtil = {
		SerializeJSON = function(value)
			stored[#stored + 1] = Copy(value)
			return tostring(#stored)
		end,
		DeserializeJSON = function(text) return Copy(stored[tonumber(text)]) end,
		CompressString = function(text) return text end,
		DecompressString = function(text) return text end,
		EncodeBase64 = function(text) return text end,
		DecodeBase64 = function(text) return text end,
	}
	if desktop.rawget(desktop.Enum, "CompressionMethod") == nil then
		desktop.rawset(desktop.Enum, "CompressionMethod", { Deflate = 0 })
	end
	---The preset that a bar on it keeps, though the bar also hides in a form.
	local function ImportedPreset(isOld)
		local displayBar = TRB.Data.settings[className][specName].displayBar
		if oldFlag ~= nil then
			displayBar[oldFlag] = isOld or nil
		end
		BarVisibility:LinkEntry(displayBar.health, shipped.guid, true)
		displayBar.health.hideConditions[CAT] = true
		local text = desktop.Twintop_API.ExportConfiguration(character.classId, character.specId)
		if TRB.Functions.IO:Import(text) ~= 1 then
			return "a failed import"
		end
		return TRB.Data.settings[className][specName].displayBar.health.presetId
	end
	same("An imported specialization's bar keeps its preset", ImportedPreset(false), shipped.guid)
	if oldFlag ~= nil then
		same("but not in an export from before the forms stayed with the bar", ImportedPreset(true), nil)
		local imported = { displayBar = { health = Copy(TRB.Data.settings[className][specName].displayBar.health) } }
		imported.displayBar.health.presetId = shipped.guid
		BarVisibility:SettleImportedPresetLinks(imported, core.visibilityPresets)
		same("An imported profile's bar keeps it too", imported.displayBar.health.presetId, shipped.guid)
		imported.displayBar[oldFlag] = true
		BarVisibility:SettleImportedPresetLinks(imported, core.visibilityPresets)
		same("and not in a profile from before", imported.displayBar.health.presetId, nil)
	end
end

return hooks
