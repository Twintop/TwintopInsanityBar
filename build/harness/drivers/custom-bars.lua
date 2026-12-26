-- Checks Custom Bars: sources, the registry and scope of an added bar, its group, fill, and visibility entry, its bar
-- text anchor, and the options tab's add, edit, and delete.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
-- What the stubbed client UI was asked for.
local drv = { tables = {}, menus = {}, buttons = {}, durations = 0 }

-- Each button is a menu of its own, as a submenu's parent is.
function drv.NewMenu(label, callback)
	local menu = { label = label, callback = callback, buttons = {} }
	function menu:CreateTitle() end
	function menu:CreateButton(childLabel, childCallback)
		local child = drv.NewMenu(childLabel, childCallback)
		self.buttons[#self.buttons + 1] = child
		return child
	end
	function menu:CreateRadio(childLabel, isSelected, onPick, data)
		local child = drv.NewMenu(childLabel, function() onPick(data) end)
		child.isSelected = function() return isSelected(data) end
		self.buttons[#self.buttons + 1] = child
		return child
	end
	function menu:SetScrollMode() end
	return menu
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	-- Brewmaster's and Evoker's ticks read these on the way through a layout pass.
	desktop.UnitStagger = function() return 0 end
	desktop.UnitPartialPower = function() return 0 end
	-- A confirmation is accepted at once.
	desktop.StaticPopup_Show = function(which, _, _, data)
		local dialog = desktop.StaticPopupDialogs[which]
		if dialog ~= nil and dialog.OnAccept ~= nil then
			dialog.OnAccept(nil, data)
		end
	end
	desktop.MenuUtil = setmetatable({
		CreateContextMenu = function(owner, generator)
			local root = drv.NewMenu()
			generator(owner, root)
			drv.menus[#drv.menus + 1] = root
			return root
		end,
	}, { __index = desktop.MenuUtil })
	-- A stub frame has nothing under it; the default answer for an unknown Get is the number 0.
	local meta = getmetatable(desktop.CreateFrame("Frame"))
	local index = meta.__index
	meta.__index = function(self, key)
		if key == "GetChildren" or key == "GetRegions" then
			return function() end
		end
		return index(self, key)
	end
	desktop.C_DurationUtil = {
		CreateDuration = function()
			drv.durations = drv.durations + 1
			drv.lastDuration = { SetTimeSpan = function(self, startTime, endTime) self.startTime, self.endTime = startTime, endTime end }
			return drv.lastDuration
		end,
	}
end

function hooks.afterLoad(ctx)
	local TRB = ctx.TRB
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup before optionsPanelFinished.
	TRB.Functions.News.Init = function() end

	local ScrollingTable = TRB.Details.addonData.libs.ScrollingTable
	rawset(ScrollingTable, "CreateST", function(self, columns, rowCount, rowHeight, color, parent)
		local st = { rows = {}, columns = columns, parent = parent }
		st.frame = desktop.CreateFrame("Frame")
		function st:SetData(data) self.rows = data end
		function st:GetSelection() return self.sel end
		function st:SetSelection(index) self.sel = index end
		function st:ClearSelection() self.sel = nil end
		function st:RegisterEvents(events)
			local merged = rawget(self, "events") or {}
			for name, handler in pairs(events) do
				merged[name] = handler
			end
			self.events = merged
		end
		local plain = { filtered = true, data = true, scrollframe = true, displayRows = true, rowHeight = true }
		setmetatable(st, { __index = function(_, key) if plain[key] then return nil end return function() end end })
		drv.tables[#drv.tables + 1] = st
		return st
	end)

	local Primitives = TRB.Functions.OptionsUi.Primitives
	-- The menu a dropdown is given after it is built, which is the Tracks dropdown's tiers.
	local buildDropdown = Primitives.BuildDropdown
	Primitives.BuildDropdown = function(self, parent, name, ...)
		local dropdown = buildDropdown(self, parent, name, ...)
		rawset(dropdown, "SetupMenu", function(_, generator)
			drv.lastDropdownMenu = { name = name, generator = generator }
		end)
		return dropdown
	end
	local buildButton = Primitives.BuildButton
	Primitives.BuildButton = function(self, parent, text, ...)
		local button = buildButton(self, parent, text, ...)
		drv.buttons[text] = button
		return button
	end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local errors = 0
	local function check(label, ok)
		print((ok and "PASS " or "FAIL ") .. label)
		if not ok then
			errors = errors + 1
		end
	end
	---Runs a step, reporting an error as a failure.
	local function try(label, step)
		local ok, message = pcall(step)
		if not ok then
			check(label .. " (" .. tostring(message) .. ")", false)
		end
		return ok
	end
	local function Drain(label)
		for i = 1, 20 do
			local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. label .. "_" .. i, ctx.addonName)
			if timerFailures == 0 then
				return
			end
		end
	end

	TRB.Functions.Bar.UpdateHealthBar = function() end
	-- Only the Druid's Never Show check runs the real update.
	local triggerUpdates = TRB.Functions.Class.TriggerResourceBarUpdates
	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	Drain("SETUP")

	local CustomBars = TRB.Functions.CustomBars
	local registry = TRB.Classes.BarTypeRegistry
	local definitions = registry:GetInstance()
	local BarVisibility = TRB.Functions.BarVisibility
	local BarText = TRB.Functions.BarText
	local BarNode = TRB.Classes.BarNode
	local character = TRB.Data.character
	local classId, specId = character.classId, character.specId
	local spec = TRB.Data.settings[character.className][character.specName]
	local snapshots = TRB.Data.snapshotData.snapshots

	-- A live Druid's humanoid form draws Restoration's bars, so the character starts in its own specialization's form.
	local isLiveDruid = TRB.Flavor.id == "mainline" and classId == 11
	local function SetForm(formId)
		desktop.GetShapeshiftFormID = function() return formId end
		stubs.fireEvents("UPDATE_SHAPESHIFT_FORM", ctx.addonName)
	end
	if isLiveDruid then
		check("a Druid in humanoid form draws Restoration's bars", CustomBars:IsDisplayedSpec(classId, 4) and not CustomBars:IsDisplayedSpec(classId, specId))
		try("shift to Moonkin Form", function() SetForm(31) end)
	end
	check("the character's own specialization is the one drawn", CustomBars:IsDisplayedSpec(classId, specId)
		and not CustomBars:IsDisplayedSpec(classId, specId + 50))

	-- A timer and a count that behave the same on every class and flavor.
	local timerSpell = TRB.Classes.SpellBase:New({
		id = 990001,
		duration = 10
	})
	timerSpell.name = "Driver Timer"
	local stackSpell = TRB.Classes.SpellBase:New({
		id = 990002,
		maxStacks = 3
	})
	stackSpell.name = "Driver Stacks"
	snapshots[timerSpell.id] = TRB.Classes.Snapshot:New(timerSpell)
	snapshots[stackSpell.id] = TRB.Classes.Snapshot:New(stackSpell)

	local function FindSource(kind, spellId)
		for _, source in ipairs(CustomBars:GetSources(classId, specId)) do
			if source.kind == kind and source.spellId == spellId then
				return source
			end
		end
		return nil
	end
	local timerSource = FindSource("buffTime", timerSpell.id)
	local stackSource = FindSource("buffStacks", stackSpell.id)
	check("a tracked spell with a duration is offered as a timer", timerSource ~= nil and FindSource("buffStacks", timerSpell.id) == nil)
	check("a tracked spell with a stack cap is offered as a count", stackSource ~= nil and FindSource("buffTime", stackSpell.id) == nil)
	check("another class's specialization offers nothing", #CustomBars:GetSources(classId, specId + 50) == 0)
	if timerSource == nil or stackSource == nil then
		print(string.format("DRIVER custom-bars: %d failures", errors))
		return
	end

	local function Relayout()
		TRB.Functions.Character:FillSpecializationCacheSettings(character.className, character.specName)
		local settings = TRB.Data.specCache[character.compositeKey].settings
		TRB.Functions.Bar:ApplyBarGroupsLayout(settings, TRB.Frames.barGroups)
		return settings
	end
	local showContext = TRB.Classes.BarVisibilityContext:New({ specSupported = true })
	---Whether the visibility pass would show an entry's bar.
	local function Shows(entry)
		return entry ~= nil and BarVisibility:ShouldShowBar(showContext, entry) == true
	end
	local function EntryFor(group)
		local entries = BarVisibility:BeginEntries()
		CustomBars:AppendVisibilityEntries(entries, TRB.Frames.barGroups)
		for _, entry in ipairs(entries) do
			if entry.barGroup == group then
				return entry
			end
		end
		return nil
	end

	-- A timer bar.
	local timerGuid = CustomBars:Add(spec, classId, specId, timerSource)
	local timerKey = CustomBars:GetBarKey(timerGuid)
	local timerDef = definitions:Get(timerKey)
	check("an added bar is registered as its specialization's", timerDef ~= nil and timerDef.isUserBar and timerDef.ownerClassId == classId
		and timerDef.ownerSpecId == specId and timerDef.displayName == "Driver Timer")
	check("it has the standard bar data", spec.bars[timerKey] ~= nil and spec.colors.bars[timerKey] ~= nil and spec.displayBar[timerKey] ~= nil
		and spec.textures[timerKey .. "Bar"] ~= nil and spec.textures[timerKey .. "Border"] ~= nil and spec.textures[timerKey .. "Background"] ~= nil)
	check("it is in scope on its own specialization only", registry:IsBarInScope(timerKey, classId, specId)
		and not registry:IsBarInScope(timerKey, classId, specId + 50) and not registry:IsBarInScope(timerKey, nil, nil))
	check("it never follows Global Options", not registry:IsGlobalScopeBar(timerKey) and TRB.Data.settings.core.bars[timerKey] == nil
		and TRB.Data.settings.core.displayBar[timerKey] == nil)
	check("its options live under Custom Bars", registry:GetBarGroup(timerKey, classId, specId) == "customBars")
	check("it is exported with its specialization", definitions:GetBarTypesForSpec(classId, specId)[timerKey] ~= nil)

	local anchorName = CustomBars:GetAnchorName(timerKey)
	---The bar text entries bound to a bar, with their index in the spec's list.
	local function BoundText(name)
		local found = {}
		for index, textEntry in ipairs(spec.displayText.barText) do
			if textEntry.position ~= nil and textEntry.position.relativeToFrame == name then
				found[#found + 1] = { index = index, entry = textEntry }
			end
		end
		return found
	end
	local timerText = BoundText(anchorName)
	check("a timer bar gets its time as centered default bar text", #timerText == 1 and timerText[1].entry.text == "{$abilityTime}[$abilityTime]"
		and timerText[1].entry.position.relativeTo == "CENTER" and timerText[1].entry.fontJustifyHorizontal == "CENTER")

	local barGroups
	local timerGroup
	if try("lay out the timer bar", Relayout) then
		barGroups = TRB.Frames.barGroups
		timerGroup = barGroups[timerKey]
	end
	check("the timer bar is built with one node", timerGroup ~= nil and timerGroup.maxNodes == 1)
	if timerGroup == nil then
		print(string.format("DRIVER custom-bars: %d failures", errors))
		return
	end

	local binds, clears = 0, 0
	local setTimer, clearTimer = BarNode.SetTimerDuration, BarNode.ClearTimerDuration
	BarNode.SetTimerDuration = function(self, ...)
		binds = binds + 1
		return setTimer(self, ...)
	end
	BarNode.ClearTimerDuration = function(self, ...)
		clears = clears + 1
		return clearTimer(self, ...)
	end

	local timerBuff = snapshots[timerSpell.id].buff
	try("render an idle timer", function() CustomBars:Render() end)
	local entry = EntryFor(timerGroup)
	check("an idle timer is never bound and its bar is hidden", binds == 0 and not Shows(entry))
	timerBuff:InitializeCustom(10)
	try("render a running timer", function() CustomBars:Render() end)
	entry = EntryFor(timerGroup)
	check("a running timer is bound once and its bar shows", binds == 1 and Shows(entry))
	try("render it again", function() CustomBars:Render() end)
	check("an unchanged timer isn't bound again", binds == 1)
	timerBuff:InitializeCustom(20)
	try("render a refreshed timer", function() CustomBars:Render() end)
	check("a refreshed timer is bound again", binds == 2)

	-- The bar's own bar text variables, which text bound to it reaches as $abilityTime.
	local timeVar = "$" .. timerKey .. "Time"
	---The index of a bound entry in the list the text frames were built from, which leads with Global Bar Text.
	local function FrameIndexOf(name)
		for index, textEntry in ipairs(TRB.Data.specCache[character.compositeKey].settings.displayText.barText) do
			if textEntry.position ~= nil and textEntry.position.relativeToFrame == name then
				return index
			end
		end
		return nil
	end
	local function RenderedText(name)
		local index = FrameIndexOf(name)
		local frame = index ~= nil and TRB.Frames.textFrames ~= nil and TRB.Frames.textFrames[index] or nil
		return frame ~= nil and frame.font ~= nil and rawget(frame.font, "__text") or nil
	end
	---Draws the bar text with the bar's group and node counted as shown.
	local function DrawText(group)
		group.isVisible = true
		group.nodes[1].isVisible = true
		TRB.Data.lookupDirty = true
		BarText:UpdateResourceBarText(TRB.Data.specCache[character.compositeKey].settings, true)
	end
	if #timerText == 1 then
		try("build the text frames", function() BarText:CreateBarTextFrames() end)
		try("draw a running timer's text", function() DrawText(timerGroup) end)
		local shown = RenderedText(anchorName)
		check("text bound to a running timer shows its time", TRB.Data.activeVariables ~= nil and TRB.Data.activeVariables[timeVar] == true
			and TRB.Functions.Class:IsValidVariableForSpec(timeVar) == true and TRB.Data.lookup[timeVar] ~= nil and TRB.Data.lookup[timeVar] ~= ""
			and type(shown) == "string" and shown:find(TRB.Data.lookup[timeVar], 1, true) ~= nil)
		check("a running timer keeps bar text counting down", CustomBars:HasActiveTimer())
	end
	local clearsBefore = clears
	timerBuff.endTime = desktop.GetTime() - 1
	try("render an expired timer", function() CustomBars:Render() end)
	entry = EntryFor(timerGroup)
	check("an expired timer is cleared and its bar is hidden", clears > clearsBefore and not Shows(entry))
	check("a new bar shows When Active, offered with the standard conditions", spec.displayBar[timerKey].alwaysShow == false
		and spec.displayBar[timerKey].conditions.whenActive == true and BarVisibility:GetProfileKeyForBar(timerKey) == "timerEnvironment")
	spec.displayBar[timerKey].alwaysShow = true
	try("recompose with Always Show", Relayout)
	try("render under Always Show", function() CustomBars:Render() end)
	check("with Always Show, an idle bar shows", Shows(EntryFor(barGroups[timerKey])))
	spec.displayBar[timerKey].neverShow = true
	try("recompose with Never Show", Relayout)
	check("with Never Show, it never does", not Shows(EntryFor(barGroups[timerKey])))
	spec.displayBar[timerKey].alwaysShow, spec.displayBar[timerKey].neverShow = false, false
	try("recompose with When Active", Relayout)
	try("render under When Active", function() CustomBars:Render() end)
	check("back on When Active, an idle bar is hidden again", not Shows(EntryFor(barGroups[timerKey])))
	timerGroup = barGroups[timerKey]
	if #timerText == 1 then
		try("draw an idle timer's text", function() DrawText(timerGroup) end)
		check("text bound to an idle timer is empty", TRB.Data.lookup[timeVar] == "" and not TRB.Functions.Class:IsValidVariableForSpec(timeVar)
			and not CustomBars:HasActiveTimer())
		check("the unbound names render empty on any other bar", TRB.Data.lookup["$abilityTime"] == "" and TRB.Data.lookup["$abilityStacks"] == ""
			and TRB.Data.lookup["$abilityStacksMax"] == "" and not TRB.Functions.Class:IsValidVariableForSpec("$abilityTime"))
	end
	BarNode.SetTimerDuration, BarNode.ClearTimerDuration = setTimer, clearTimer

	-- A count bar.
	local stackGuid = CustomBars:Add(spec, classId, specId, stackSource)
	local stackKey = CustomBars:GetBarKey(stackGuid)
	local stackDef = definitions:Get(stackKey)
	check("a count bar is segmented by default", stackDef ~= nil and stackDef.isMultiNode and stackDef.maxNodes == 3 and stackDef.minMaxMode == "stepped")
	try("lay out the count bar", Relayout)
	local stackGroup = barGroups[stackKey]
	check("the count bar is built with a node per stack", stackGroup ~= nil and stackGroup.maxNodes == 3)
	local stackAnchor = CustomBars:GetAnchorName(stackKey)
	local stackText = BoundText(stackAnchor)
	check("a count bar gets its stacks as centered default bar text", #stackText == 1 and stackText[1].entry.text == "{$abilityStacks}[$abilityStacks]"
		and stackText[1].entry.position.relativeTo == "CENTER")

	local values = {}
	local setValue = BarNode.SetValue
	BarNode.SetValue = function(self, value, ...)
		values[self] = value
		return setValue(self, value, ...)
	end
	local stackBuff = snapshots[stackSpell.id].buff
	stackBuff:InitializeCustom(10, nil, true, 2)
	try("render two stacks", function() CustomBars:Render() end)
	local allTwo = stackGroup ~= nil
	for i = 1, 3 do
		allTwo = allTwo and stackGroup ~= nil and values[stackGroup.nodes[i]] == math.min(2, i)
	end
	entry = EntryFor(stackGroup)
	check("each segment fills up to the count, and the bar shows", allTwo and Shows(entry) and entry ~= nil and entry.showNodesCount == 3)
	if #stackText == 1 and stackGroup ~= nil then
		try("build the count's text frame", function() BarText:CreateBarTextFrames() end)
		try("draw the count's text", function() DrawText(stackGroup) end)
		local shown = RenderedText(stackAnchor)
		check("text bound to a count shows its stacks and knows its maximum", TRB.Data.lookup["$" .. stackKey .. "Stacks"] == "2"
			and TRB.Data.lookup["$" .. stackKey .. "StacksMax"] == "3" and type(shown) == "string" and shown:find("2", 1, true) ~= nil
			and TRB.Functions.Class:IsValidVariableForSpec("$" .. stackKey .. "Stacks") == true
			and TRB.Functions.Class:IsValidVariableForSpec("$" .. stackKey .. "StacksMax") == true)
		CustomBars:SetSource(spec, classId, specId, spec.customBars.bars[stackGuid], timerSource)
		check("changing what a bar tracks swaps its untouched default text", BoundText(stackAnchor)[1].entry.text == "{$abilityTime}[$abilityTime]"
			and spec.customBars.bars[stackGuid].name == "Driver Timer")
		CustomBars:SetSource(spec, classId, specId, spec.customBars.bars[stackGuid], stackSource)
		check("and back again", BoundText(stackAnchor)[1].entry.text == "{$abilityStacks}[$abilityStacks]"
			and spec.customBars.bars[stackGuid].name == "Driver Stacks")
		try("lay out after the source changes", Relayout)
		try("render after the source changes", function() CustomBars:Render() end)
		stackGroup = barGroups[stackKey]
	end

	-- End Cap.
	local stackColors = spec.colors.bars[stackKey]
	check("a new bar has an End Cap entry, off by default", stackColors.endCap ~= nil and stackColors.endCap.enabled == false
		and stackGroup ~= nil and stackGroup.nodes[1].endCapConfig == nil)
	stackColors.endCap.enabled = true
	try("apply the End Cap", function() TRB.Functions.Bar:ApplyBarGroupsAppearance(Relayout(), barGroups) end)
	stackGroup = barGroups[stackKey]
	check("turning the End Cap on reaches the bar's nodes", stackGroup ~= nil and stackGroup.nodes[1].endCapConfig ~= nil
		and stackGroup.nodes[3].endCapConfig ~= nil)
	stackColors.endCap.enabled = false

	spec.customBars.bars[stackGuid].segmented = false
	try("lay out the count bar unsegmented", Relayout)
	stackGroup = barGroups[stackKey]
	check("an unsegmented count bar is rebuilt with one node", stackGroup ~= nil and stackGroup.maxNodes == 1 and not stackDef.isMultiNode
		and stackDef.minMaxMode == "custom")
	try("render the unsegmented count", function() CustomBars:Render() end)
	check("its one node takes the count", stackGroup ~= nil and values[stackGroup.nodes[1]] == 2 and stackGroup.nodes[1].rangeMax == 3)
	-- A cooldown and a charge count, read through the cooldown tracker.
	local SECRET = setmetatable({}, { __tostring = function() return "SECRET" end })
	local cooldownSpell = TRB.Classes.SpellBase:New({
		id = 990003,
		hasCooldown = true
	})
	cooldownSpell.name = "Driver Cooldown"
	-- Its duration is its recharge, as a charge ability's is.
	local chargeSpell = TRB.Classes.SpellBase:New({
		id = 990004,
		duration = 20,
		hasCharges = true
	})
	chargeSpell.name = "Driver Charges"
	-- A charge ability that also names a buff, whose duration is the buff's.
	local chargeBuffSpell = TRB.Classes.SpellBase:New({
		id = 990005,
		buffId = 990015,
		duration = 6,
		hasCharges = true
	})
	chargeBuffSpell.name = "Driver Charge Buff"
	-- Charges a class module counts by hand, with nothing in the spell saying so.
	local manualSpell = TRB.Classes.SpellBase:New({
		id = 990006,
		duration = 30
	})
	manualSpell.name = "Driver Manual Charges"
	snapshots[cooldownSpell.id] = TRB.Classes.Snapshot:New(cooldownSpell)
	snapshots[chargeSpell.id] = TRB.Classes.Snapshot:New(chargeSpell)
	snapshots[chargeBuffSpell.id] = TRB.Classes.Snapshot:New(chargeBuffSpell)
	snapshots[manualSpell.id] = TRB.Classes.Snapshot:New(manualSpell)
	local savedApi = {
		GetSpellCooldown = desktop.C_Spell.GetSpellCooldown,
		GetSpellCharges = desktop.C_Spell.GetSpellCharges,
		GetSpellCooldownDuration = desktop.C_Spell.GetSpellCooldownDuration,
		GetSpellChargeDuration = desktop.C_Spell.GetSpellChargeDuration,
		issecretvalue = desktop.issecretvalue,
	}
	local cooldownReading = nil
	local chargeReading = { currentCharges = 1, maxCharges = 2, isActive = false }
	local cooldownObject = {
		GetRemainingDuration = function() return 9 end,
		FormatRemainingDuration = function(_, formatter) return formatter:FormatNumber(9) end,
	}
	local rechargeObject = {
		GetRemainingDuration = function() return 5 end,
		FormatRemainingDuration = function(_, formatter) return formatter:FormatNumber(5) end,
	}
	desktop.C_Spell.GetSpellChargeDuration = function(id)
		if id == chargeSpell.id then
			return rechargeObject
		end
		return savedApi.GetSpellChargeDuration(id)
	end
	desktop.C_Spell.GetSpellCooldown = function(id)
		if id == cooldownSpell.id then
			return cooldownReading
		elseif id == chargeSpell.id then
			return nil
		end
		return savedApi.GetSpellCooldown(id)
	end
	desktop.C_Spell.GetSpellCharges = function(id)
		if id == chargeSpell.id then
			return chargeReading
		elseif id == manualSpell.id or id == chargeBuffSpell.id then
			return nil
		end
		return savedApi.GetSpellCharges(id)
	end
	desktop.C_Spell.GetSpellCooldownDuration = function(id, ...)
		if id == cooldownSpell.id then
			return cooldownObject
		end
		return savedApi.GetSpellCooldownDuration(id, ...)
	end
	desktop.issecretvalue = function(value) return value == SECRET end

	local cooldownSource = FindSource("cooldownTime", cooldownSpell.id)
	local chargeSource = FindSource("charges", chargeSpell.id)
	local rechargeSource = FindSource("rechargeTime", chargeSpell.id)
	check("a tracked cooldown is offered as a Cooldown, and a charge ability as Charges and a Recharge", cooldownSource ~= nil
		and chargeSource ~= nil and rechargeSource ~= nil and FindSource("cooldownTime", chargeSpell.id) == nil
		and FindSource("rechargeTime", cooldownSpell.id) == nil)
	check("a charge ability's duration is its recharge, so it is never offered as a Duration", FindSource("buffTime", chargeSpell.id) == nil)
	check("unless the spell also names a buff", FindSource("buffTime", chargeBuffSpell.id) ~= nil and FindSource("rechargeTime", chargeBuffSpell.id) ~= nil)
	check("a spell with a duration and no charges is a Duration", FindSource("buffTime", manualSpell.id) ~= nil
		and FindSource("rechargeTime", manualSpell.id) == nil)
	local manualCooldown = snapshots[manualSpell.id].cooldown
	manualCooldown:InitializeManualCharges(2, 1)
	local manualSource = FindSource("rechargeTime", manualSpell.id)
	check("charges a class module counts by hand make it a charge ability", manualSource ~= nil and FindSource("charges", manualSpell.id) ~= nil
		and FindSource("buffTime", manualSpell.id) == nil)
	-- A hand-counted single charge on a spell that declares a cooldown, as Holy Word: Chastise is.
	local singleSpell = TRB.Classes.SpellBase:New({
		id = 990007,
		cooldown = 60,
		hasCooldown = true
	})
	singleSpell.name = "Driver Single Charge"
	snapshots[singleSpell.id] = TRB.Classes.Snapshot:New(singleSpell)
	local listedBefore = FindSource("cooldownTime", singleSpell.id) ~= nil and FindSource("buffTime", singleSpell.id) == nil
	local singleCooldown = snapshots[singleSpell.id].cooldown
	singleCooldown:InitializeManualCharges(1, 0)
	local singleSource = FindSource("cooldownTime", singleSpell.id)
	check("a hand-counted single charge is a Cooldown, counted or not, and never a Duration", listedBefore and singleSource ~= nil
		and FindSource("buffTime", singleSpell.id) == nil and FindSource("charges", singleSpell.id) == nil
		and FindSource("rechargeTime", singleSpell.id) == nil)
	if singleSource ~= nil then
		local singleGuid = CustomBars:Add(spec, classId, specId, singleSource)
		local singleKey = CustomBars:GetBarKey(singleGuid)
		try("lay out the single charge bar", Relayout)
		singleCooldown.manualCooldownDuration = 60
		singleCooldown.manualCooldownExpires = desktop.GetTime() + 20
		try("render the single charge's cooldown", function() CustomBars:Render() end)
		check("its Cooldown bar runs on the hand-counted cooldown", Shows(EntryFor(barGroups[singleKey])))
		singleCooldown.manualCharges = 1
		try("render the single charge ready", function() CustomBars:Render() end)
		check("and hides when it is ready", not Shows(EntryFor(barGroups[singleKey])))
		CustomBars:Delete(spec, classId, specId, singleGuid)
	end
	snapshots[singleSpell.id] = nil
	local totalSource = FindSource("totalRechargeTime", manualSpell.id)
	check("only hand-counted charges are offered a Total Recharge", totalSource ~= nil and FindSource("totalRechargeTime", chargeSpell.id) == nil)
	if cooldownSource ~= nil and chargeSource ~= nil and rechargeSource ~= nil and manualSource ~= nil then
		local cooldownGuid = CustomBars:Add(spec, classId, specId, cooldownSource)
		local chargeGuid = CustomBars:Add(spec, classId, specId, chargeSource)
		local rechargeGuid = CustomBars:Add(spec, classId, specId, rechargeSource)
		local manualGuid = CustomBars:Add(spec, classId, specId, manualSource)
		local cooldownKey, chargeKey = CustomBars:GetBarKey(cooldownGuid), CustomBars:GetBarKey(chargeGuid)
		local rechargeKey, manualKey = CustomBars:GetBarKey(rechargeGuid), CustomBars:GetBarKey(manualGuid)
		check("a recharge bar gets its time as default bar text", #BoundText(CustomBars:GetAnchorName(rechargeKey)) == 1
			and BoundText(CustomBars:GetAnchorName(rechargeKey))[1].entry.text == "{$abilityTime}[$abilityTime]")
		local chargingAnchor = CustomBars:GetRechargingAnchorName(chargeKey)
		local chargingText = BoundText(chargingAnchor)
		check("a charges bar that fills its recharging charge gets the recharge time centered on that charge", #chargingText == 1
			and chargingText[1].entry.text == "{$abilityTime}[$abilityTime]" and chargingText[1].entry.position.relativeTo == "CENTER"
			and #BoundText(CustomBars:GetAnchorName(chargeKey)) == 0)
		local chargingAnchored = false
		for _, anchor in ipairs(BarText:GetAnchorCatalog(classId, specId).entries) do
			chargingAnchored = chargingAnchored or (anchor.frame == chargingAnchor and anchor.groupKey == "customBars")
		end
		check("bar text can be bound to its recharging charge", chargingAnchored
			and BarText:IsEntryInScope({ position = { relativeToFrame = chargingAnchor } }, classId, specId)
			and not BarText:IsEntryInScope({ position = { relativeToFrame = chargingAnchor } }, classId, specId + 50))
		local trackedSpells = {}
		CustomBars:AppendCooldownSpells(trackedSpells)
		check("the tracked cooldowns join the cooldown tracker, and hand-counted charges stay out", #trackedSpells == 3)
		try("track the cooldowns", function() TRB.Functions.ThresholdCooldowns:Enable() end)
		check("a tracked charge spell is read once on joining", snapshots[chargeSpell.id].cooldown.charges == 1 and snapshots[chargeSpell.id].cooldown.maxCharges == 2)
		try("lay out the cooldown bars", Relayout)
		local cooldownGroup, chargeGroup = barGroups[cooldownKey], barGroups[chargeKey]
		check("a charge bar is built with a node per charge", chargeGroup ~= nil and chargeGroup.maxNodes == 2 and cooldownGroup ~= nil and cooldownGroup.maxNodes == 1)

		try("render the charges", function() CustomBars:Render() end)
		entry = EntryFor(chargeGroup)
		check("each charge segment takes the count", chargeGroup ~= nil and values[chargeGroup.nodes[1]] == 1 and values[chargeGroup.nodes[2]] == 1
			and Shows(entry))
		chargeReading.currentCharges = SECRET
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		local writes = 0
		BarNode.SetValue = function(self, value, ...)
			if value == SECRET then
				writes = writes + 1
			end
			return setValue(self, value, ...)
		end
		try("render a secret count", function()
			CustomBars:Render()
			CustomBars:Render()
		end)
		entry = EntryFor(chargeGroup)
		-- 12.2 refuses a bar a secret count that carries no capability, so there the nodes hold the hand count and nothing
		-- secret is written.
		local refused = BarNode.IsRefusedValue(SECRET)
		check(refused and "a secret count this client refuses is never written, and its bar stays shown"
			or "a secret count is written once, not on every tick, and its bar stays shown", writes == (refused and 0 or 2) and Shows(entry))
		chargeReading.isActive = true
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		try("render after a charge event", function()
			CustomBars:Render()
			CustomBars:Render()
		end)
		check(refused and "nor when a charge event says it changed" or "and again when a charge event says it changed",
			writes == (refused and 0 or 4))
		chargeReading.isActive = false
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		try("render after the recharge ends", function() CustomBars:Render() end)

		-- A maximum learned after the bar was built rebuilds it, and the text frames with it.
		local textBuilds = 0
		local createBarTextFrames = BarText.CreateBarTextFrames
		BarText.CreateBarTextFrames = function(...)
			textBuilds = textBuilds + 1
			return createBarTextFrames(...)
		end
		chargeReading.currentCharges, chargeReading.maxCharges = 1, 3
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		try("render a raised maximum", function() CustomBars:Render() end)
		check("a raised maximum rebuilds the bar and its text frames", barGroups[chargeKey] ~= nil and barGroups[chargeKey].maxNodes == 3
			and textBuilds > 0 and spec.customBars.bars[chargeGuid].maxCount == 3)
		BarText.CreateBarTextFrames = createBarTextFrames
		chargeReading.currentCharges, chargeReading.maxCharges = SECRET, 2
		chargeReading.isActive = true
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		try("render the maximum back", function() CustomBars:Render() end)
		chargeReading.isActive = false
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		try("render settled", function() CustomBars:Render() end)
		chargeGroup = barGroups[chargeKey]

		binds, clears = 0, 0
		BarNode.SetTimerDuration = function(self, ...)
			binds = binds + 1
			return setTimer(self, ...)
		end
		BarNode.ClearTimerDuration = function(self, ...)
			clears = clears + 1
			return clearTimer(self, ...)
		end
		try("render an idle cooldown", function() CustomBars:Render() end)
		entry = EntryFor(cooldownGroup)
		check("a ready cooldown is never bound and its bar is hidden", binds == 0 and not Shows(entry))
		cooldownReading = { isActive = true, isOnGCD = false, isEnabled = true, modRate = 1, startTime = desktop.GetTime(), duration = 30 }
		stubs.fireEvents("SPELL_UPDATE_COOLDOWN:" .. cooldownSpell.id, ctx.addonName)
		try("render a running cooldown", function()
			CustomBars:Render()
			CustomBars:Render()
		end)
		entry = EntryFor(cooldownGroup)
		check("a running cooldown is bound once and its bar shows", binds == 1 and Shows(entry))
		cooldownReading = { isActive = false, isOnGCD = false, isEnabled = true, modRate = 1, startTime = 0, duration = 0 }
		stubs.fireEvents("SPELL_UPDATE_COOLDOWN:" .. cooldownSpell.id, ctx.addonName)
		clearsBefore = clears
		try("render a finished cooldown", function() CustomBars:Render() end)
		entry = EntryFor(cooldownGroup)
		check("a finished cooldown is cleared and its bar is hidden", clears > clearsBefore and not Shows(entry))

		-- Recharges: one the tracker reads, one a class module counts.
		local rechargeGroup, manualGroup = barGroups[rechargeKey], barGroups[manualKey]
		check("the recharge bars are built", rechargeGroup ~= nil and manualGroup ~= nil)
		binds = 0
		check("a charge ability that isn't recharging hides its recharge bar", not Shows(EntryFor(rechargeGroup)))
		chargeReading.isActive = true
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		try("render a running recharge", function()
			CustomBars:Render()
			CustomBars:Render()
		end)
		check("a running recharge is bound once and its bar shows", binds == 1 and Shows(EntryFor(rechargeGroup)))
		chargeReading.isActive = false
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		clearsBefore = clears
		try("render a finished recharge", function() CustomBars:Render() end)
		check("a finished recharge is cleared and its bar is hidden", clears > clearsBefore and not Shows(EntryFor(rechargeGroup)))

		binds = 0
		check("a hand-counted recharge that isn't timed yet is hidden", not Shows(EntryFor(manualGroup)))
		manualCooldown.manualCooldownDuration = 30
		manualCooldown.manualCooldownExpires = desktop.GetTime() + 12
		try("render a hand-counted recharge", function()
			CustomBars:Render()
			CustomBars:Render()
		end)
		check("a hand-counted recharge is bound once and its bar shows", binds == 1 and Shows(EntryFor(manualGroup)))
		manualCooldown.manualCooldownExpires = manualCooldown.manualCooldownExpires - 4
		try("render a shortened recharge", function() CustomBars:Render() end)
		check("a shortened recharge is bound again", binds == 2)
		manualCooldown.manualCharges = 2
		try("render a full set of charges", function() CustomBars:Render() end)
		check("with every charge back, its bar is hidden", not Shows(EntryFor(manualGroup)))

		-- Total Recharge: the running recharge plus a full one for each charge queued behind it.
		if totalSource ~= nil then
			local totalGuid = CustomBars:Add(spec, classId, specId, totalSource)
			local totalKey = CustomBars:GetBarKey(totalGuid)
			try("lay out the total recharge bar", Relayout)
			local now = desktop.GetTime()
			manualCooldown.manualCharges = 0
			manualCooldown.manualCooldownDuration = 30
			manualCooldown.manualCooldownExpires = now + 12
			binds = 0
			drv.lastDuration = nil
			try("render a total recharge", function()
				CustomBars:Render()
				CustomBars:Render()
			end)
			-- The recharge and total recharge bars each build one.
			local total = nil
			for _, runtimeEntry in ipairs(CustomBars:GetRuntime()) do
				if runtimeEntry.key == totalKey then
					total = runtimeEntry
				end
			end
			check("with no charges left, the total runs the recharge and one more, against two", total ~= nil and total.active
				and math.abs(total.endTime - (now + 42)) < 0.001 and total.duration == 60 and Shows(EntryFor(barGroups[totalKey])))
			manualCooldown.manualCharges = 1
			try("render the last recharge", function() CustomBars:Render() end)
			check("with one charge back, it runs only the recharge left", total ~= nil and math.abs(total.endTime - (now + 12)) < 0.001
				and total.duration == 60)
			manualCooldown.manualCharges = 2
			try("render a finished total recharge", function() CustomBars:Render() end)
			check("with every charge back, the total recharge bar is hidden", not Shows(EntryFor(barGroups[totalKey])))
			CustomBars:Delete(spec, classId, specId, totalGuid)
		end

		-- Charges with the recharging charge filling.
		local BarGroup = TRB.Classes.BarGroup
		local recharges = {}
		local setRecharge = BarGroup.SetChargeRechargeDuration
		BarGroup.SetChargeRechargeDuration = function(self, durationObject)
			recharges[self] = durationObject or false
			return setRecharge(self, durationObject)
		end
		chargeGroup = barGroups[chargeKey]
		check("a segmented charges bar fills its recharging charge by default", CustomBars:FillsRecharge(spec.customBars.bars[chargeGuid])
			and chargeGroup ~= nil and chargeGroup.chargeTracker ~= nil)
		chargeReading.currentCharges = 0
		chargeReading.isActive = true
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		try("render a recharging charge", function() CustomBars:Render() end)
		check("the recharging charge runs on the game's recharge, and the bar shows with no charges left", recharges[chargeGroup] == rechargeObject
			and Shows(EntryFor(chargeGroup)))
		try("draw the recharging charges bar's text", function() DrawText(chargeGroup) end)
		check("a charges bar's time is its next charge's recharge", TRB.Functions.Class:IsValidVariableForSpec("$" .. chargeKey .. "Time") == true
			and CustomBars:HasActiveTimer())
		chargeReading.currentCharges = 2
		chargeReading.isActive = false
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		try("render full charges", function() CustomBars:Render() end)
		check("with every charge back, nothing fills", recharges[chargeGroup] == false
			and not TRB.Functions.Class:IsValidVariableForSpec("$" .. chargeKey .. "Time"))
		CustomBars:Change(spec, classId, specId, spec.customBars.bars[chargeGuid], function(bar)
			bar.fillRecharge = false
		end)
		local movedText = BoundText(CustomBars:GetAnchorName(chargeKey))
		check("turning the fill off moves its untouched default text to the bar, as its charges", #BoundText(chargingAnchor) == 0
			and #movedText == 1 and movedText[1].entry.text == "{$abilityStacks}[$abilityStacks]")
		chargeReading.currentCharges = 1
		chargeReading.isActive = true
		stubs.fireEvents("SPELL_UPDATE_CHARGES", ctx.addonName)
		try("recompose with the fill off", Relayout)
		try("render with the fill off", function() CustomBars:Render() end)
		check("with the option off, the recharging charge stays empty", not CustomBars:FillsRecharge(spec.customBars.bars[chargeGuid])
			and recharges[barGroups[chargeKey]] == false)
		BarGroup.SetChargeRechargeDuration = setRecharge
		BarNode.SetTimerDuration, BarNode.ClearTimerDuration = setTimer, clearTimer

		CustomBars:Delete(spec, classId, specId, cooldownGuid)
		CustomBars:Delete(spec, classId, specId, chargeGuid)
		CustomBars:Delete(spec, classId, specId, rechargeGuid)
		CustomBars:Delete(spec, classId, specId, manualGuid)
		try("lay out without the cooldown bars", Relayout)
		try("render without them", function() CustomBars:Render() end)
		local stillTracked = {}
		CustomBars:AppendCooldownSpells(stillTracked)
		check("deleted bars leave the cooldown tracker", #stillTracked == 0 and barGroups[cooldownKey] == nil and barGroups[chargeKey] == nil)
		check("and take the text bound to them, on the bar or its recharging charge", #BoundText(CustomBars:GetAnchorName(chargeKey)) == 0
			and #BoundText(chargingAnchor) == 0 and #BoundText(CustomBars:GetAnchorName(rechargeKey)) == 0)
	end
	desktop.C_Spell.GetSpellCooldown = savedApi.GetSpellCooldown
	desktop.C_Spell.GetSpellCharges = savedApi.GetSpellCharges
	desktop.C_Spell.GetSpellCooldownDuration = savedApi.GetSpellCooldownDuration
	desktop.C_Spell.GetSpellChargeDuration = savedApi.GetSpellChargeDuration
	snapshots[chargeBuffSpell.id], snapshots[manualSpell.id] = nil, nil
	desktop.issecretvalue = savedApi.issecretvalue
	BarNode.SetValue = setValue

	-- Bar text.
	local anchored = nil
	for _, anchor in ipairs(BarText:GetAnchorCatalog(classId, specId).entries) do
		if anchor.frame == anchorName then
			anchored = anchor
		end
	end
	check("bar text can be bound to the bar, on the Custom Bars tab", anchored ~= nil and anchored.groupKey == "customBars")
	local globalHasIt = false
	for _, anchor in ipairs(BarText:GetAnchorCatalog(nil, nil).entries) do
		globalHasIt = globalHasIt or anchor.frame == anchorName
	end
	check("Global Bar Text can't be bound to it", not globalHasIt)
	check("its anchor resolves to the bar's frame", BarText:GetAnchorFrame(anchorName) == timerGroup:GetNode(1):GetFrame())
	check("text bound to it stays on its specialization", BarText:IsEntryInScope({ position = { relativeToFrame = anchorName } }, classId, specId)
		and not BarText:IsEntryInScope({ position = { relativeToFrame = anchorName } }, classId, specId + 50))

	-- Retiring a built frame frees the names under it, and only the ones still pointing at it.
	do
		local function Named(name, children, regions)
			return {
				GetName = function() return name end,
				GetChildren = function() return unpack(children or {}) end,
				GetRegions = function() return unpack(regions or {}) end,
			}
		end
		local label = Named("TRBDriverCheckboxText")
		local checkbox = Named("TRBDriverCheckbox", nil, { label })
		local replaced = Named("TRBDriverReplaced")
		local unnamed = Named(nil, { checkbox, replaced })
		local other = {}
		rawset(desktop, "TRBDriverCheckboxText", label)
		rawset(desktop, "TRBDriverCheckbox", checkbox)
		rawset(desktop, "TRBDriverReplaced", other)
		TRB.Functions.OptionsUi.Primitives:ReleaseFrameNames(unnamed)
		check("retiring a frame frees its children's and their regions' names", rawget(desktop, "TRBDriverCheckboxText") == nil
			and rawget(desktop, "TRBDriverCheckbox") == nil)
		check("a name something else took since is left alone", rawget(desktop, "TRBDriverReplaced") == other)
		rawset(desktop, "TRBDriverReplaced", nil)
	end

	local function RuntimeEntry(key)
		for _, runtimeEntry in ipairs(CustomBars:GetRuntime()) do
			if runtimeEntry.key == key then
				return runtimeEntry
			end
		end
		return nil
	end

	-- The real visibility pass takes the bars in and shows or hides them.
	do
		local appended = 0
		local append = CustomBars.AppendVisibilityEntries
		CustomBars.AppendVisibilityEntries = function(self, entries, groups)
			local before = #entries
			append(self, entries, groups)
			appended = #entries - before
		end
		-- What the pass asks of the timer bar; a layout pass's transition would hold every bar hidden.
		local alpha = nil
		local passGroup = barGroups[timerKey]
		local setTargetAlpha = passGroup.SetTargetAlpha
		passGroup.SetTargetAlpha = function(self, target, ...)
			alpha = target
			return setTargetAlpha(self, target, ...)
		end
		try("end the render transition", function() TRB.Functions.Bar:EndRenderTransition("driver") end)
		local function Pass()
			BarVisibility:ProcessBars(BarVisibility:GetGameStateContext(false), BarVisibility:BeginEntries(), TRB.Data.snapshotData,
				TRB.Data.specCache[character.compositeKey].settings)
		end
		timerBuff:InitializeCustom(10)
		try("render a running timer for the visibility pass", function() CustomBars:Render() end)
		try("run the visibility pass", Pass)
		check("the visibility pass takes in every custom bar and shows a running one", appended == #CustomBars:GetRuntime() and appended > 0
			and alpha ~= nil and alpha > 0)
		timerBuff.endTime = desktop.GetTime() - 1
		try("render an expired timer for the visibility pass", function() CustomBars:Render() end)
		try("run the visibility pass again", Pass)
		check("and hides it once it stops", alpha == 0)
		passGroup.SetTargetAlpha = nil
		CustomBars.AppendVisibilityEntries = append
	end

	-- A paused buff holds its bar.
	do
		timerBuff:InitializeCustom(10)
		try("render before the pause", function() CustomBars:Render() end)
		timerBuff:SetPauseMaxDuration(5)
		timerBuff:GetRemainingTime()
		timerBuff:EnterPauseMode()
		try("render a paused buff", function() CustomBars:Render() end)
		local paused = RuntimeEntry(timerKey)
		check("a paused buff's bar holds its time and stays shown", timerBuff.isPaused == true and paused ~= nil and paused.active
			and paused.pausedRemaining ~= nil and paused.endTime == nil and Shows(EntryFor(barGroups[timerKey])))
		local lookup = {}
		CustomBars:WriteLookup(lookup)
		check("and its text shows the held time", lookup["$" .. timerKey .. "Time"] ~= nil and lookup["$" .. timerKey .. "Time"] ~= "")
		timerBuff:ExitPauseMode()
		try("render after the pause", function() CustomBars:Render() end)
		check("and runs again when the pause ends", paused ~= nil and paused.pausedRemaining == nil and paused.endTime ~= nil)
		timerBuff:SetPauseMaxDuration(nil)
		timerBuff.endTime = desktop.GetTime() - 1
		try("render the expired timer", function() CustomBars:Render() end)
	end

	-- A rename takes the bound text's names along, unless one was changed by hand.
	do
		local timerBar = spec.customBars.bars[timerGuid]
		local textEntry = BoundText(anchorName)[1].entry
		local label = TRB.Localization["CustomBarsAnchorLabel"]
		CustomBars:Rename(spec, classId, specId, timerBar, "Renamed")
		check("renaming a bar renames its untouched bar text and its anchor", textEntry.name == string.format(label, "Renamed")
			and textEntry.position.relativeToFrameName == string.format(label, "Renamed") and timerDef.displayName == "Renamed")
		textEntry.name = "Mine"
		CustomBars:Rename(spec, classId, specId, timerBar, "Driver Timer")
		check("a bar text name changed by hand is kept, and its anchor still follows", textEntry.name == "Mine"
			and textEntry.position.relativeToFrameName == string.format(label, "Driver Timer"))
		textEntry.name = string.format(label, "Driver Timer")
	end

	-- A count bar's maximum is saved, for a login where it can't be read.
	check("a count bar saves the maximum it read", spec.customBars.bars[stackGuid].maxCount == 3)

	-- A cooldown its class module times itself stays out of the tracker and runs on the module's timing.
	do
		local handSpell = TRB.Classes.SpellBase:New({
			id = 990008,
			hasCooldown = true,
			handTimedCooldown = true
		})
		handSpell.name = "Driver Hand Timed"
		snapshots[handSpell.id] = TRB.Classes.Snapshot:New(handSpell)
		local handSource = FindSource("cooldownTime", handSpell.id)
		check("a hand-timed cooldown is offered as a Cooldown", handSource ~= nil)
		if handSource ~= nil then
			local handGuid = CustomBars:Add(spec, classId, specId, handSource)
			local handKey = CustomBars:GetBarKey(handGuid)
			try("lay out the hand-timed bar", Relayout)
			local trackedSpells = {}
			CustomBars:AppendCooldownSpells(trackedSpells)
			check("it stays out of the cooldown tracker", #trackedSpells == 0)
			try("render it idle", function() CustomBars:Render() end)
			check("and is hidden until the module times it", not Shows(EntryFor(barGroups[handKey])))
			snapshots[handSpell.id].cooldown:InitializeCustom(30, desktop.GetTime())
			try("render it running", function() CustomBars:Render() end)
			local hand = RuntimeEntry(handKey)
			check("then runs on the module's timing", hand ~= nil and hand.active and hand.duration == 30 and Shows(EntryFor(barGroups[handKey])))
			CustomBars:Delete(spec, classId, specId, handGuid)
			check("and deleting its bar leaves the module's cooldown running", snapshots[handSpell.id].cooldown.isCustom == true
				and snapshots[handSpell.id].cooldown.startTime ~= nil)
			try("lay out without it", Relayout)
		end
		snapshots[handSpell.id] = nil
	end

	-- An import replaces the bar text list, except for what belongs to the bars the user added.
	do
		local plain = { position = { relativeToFrame = "UIParent" } }
		local orphan = { position = { relativeToFrame = CustomBars:GetAnchorName(CustomBars:GetBarKey("driver-missing")) } }
		local replacement = { position = { relativeToFrame = anchorName } }
		local result = CustomBars:ReconcileImportedText(spec, { plain, orphan, replacement }, spec.displayText.barText)
		local has = {}
		for _, textEntry in ipairs(result) do
			has[textEntry] = true
		end
		local ownTimerText, ownStackText = BoundText(anchorName)[1].entry, BoundText(stackAnchor)[1].entry
		check("imported text bound to a bar that isn't here is dropped", has[plain] and has[replacement] and not has[orphan])
		check("the character's own text on a custom bar is kept, unless the import carries that bar's text", has[ownStackText]
			and not has[ownTimerText] and #result == 3)
	end

	-- An ability named by spell ID: the client says what it can be tracked as, and its cooldown is read like any other.
	do
		-- 990033 is another rank of the typed cooldown: the same name under another ID.
		local names = { [990030] = "Driver Typed Cooldown", [990031] = "Driver Typed Charges", [990032] = "Driver Typed Passive",
			[990033] = "Driver Typed Cooldown" }
		local api = {
			GetSpellName = desktop.C_Spell.GetSpellName,
			GetSpellCharges = desktop.C_Spell.GetSpellCharges,
			GetSpellCooldown = desktop.C_Spell.GetSpellCooldown,
			GetSpellCooldownDuration = desktop.C_Spell.GetSpellCooldownDuration,
			GetSpellBaseCooldown = desktop.GetSpellBaseCooldown,
		}
		local typedCharges = { currentCharges = 1, maxCharges = 3, isActive = false }
		local typedCooldown = nil
		rawset(desktop.C_Spell, "GetSpellName", function(id) return names[id] or api.GetSpellName(id) end)
		rawset(desktop.C_Spell, "GetSpellCharges", function(id)
			if names[id] ~= nil then
				return id == 990031 and typedCharges or nil
			end
			return api.GetSpellCharges(id)
		end)
		rawset(desktop.C_Spell, "GetSpellCooldown", function(id)
			if names[id] ~= nil then
				return id == 990030 and typedCooldown or nil
			end
			return api.GetSpellCooldown(id)
		end)
		rawset(desktop.C_Spell, "GetSpellCooldownDuration", function(id, ...)
			if id == 990030 then
				return {
					GetRemainingDuration = function() return 9 end,
					FormatRemainingDuration = function(_, formatter) return formatter:FormatNumber(9) end,
				}
			end
			return api.GetSpellCooldownDuration(id, ...)
		end)
		-- The second value is the spell's global cooldown: none for the typed cooldown, the usual one for the charges.
		desktop.GetSpellBaseCooldown = function(id)
			if id == 990030 then
				return 30000, 0
			end
			return 0, 1500
		end

		local typedCooldownSources = CustomBars:GetSpellIdSources(990030)
		local typedChargeSources = CustomBars:GetSpellIdSources(990031)
		check("a typed ability is offered by what the client says it has: a Cooldown, or Charges and a Recharge, or nothing",
			#typedCooldownSources == 1 and typedCooldownSources[1].kind == "cooldownTime" and typedCooldownSources[1].provider == "spell"
			and #typedChargeSources == 2 and typedChargeSources[1].kind == "charges" and typedChargeSources[2].kind == "rechargeTime"
			and #CustomBars:GetSpellIdSources(990032) == 0)
		if #typedCooldownSources == 1 and #typedChargeSources == 2 then
			local typedCooldownGuid = CustomBars:Add(spec, classId, specId, typedCooldownSources[1])
			local typedChargeGuid = CustomBars:Add(spec, classId, specId, typedChargeSources[1])
			local typedCooldownKey, typedChargeKey = CustomBars:GetBarKey(typedCooldownGuid), CustomBars:GetBarKey(typedChargeGuid)
			check("its bar is saved with the spell ID, and a charges bar takes the client's maximum",
				spec.customBars.bars[typedCooldownGuid].source.provider == "spell" and spec.customBars.bars[typedCooldownGuid].source.spellId == 990030
				and definitions:Get(typedChargeKey) ~= nil and definitions:Get(typedChargeKey).maxNodes == 3)
			local typedSpells, typedSnapshots = {}, {}
			CustomBars:AppendCooldownSpells(typedSpells, typedSnapshots)
			check("both join the cooldown tracker with snapshots of their own", #typedSpells == 2 and typedSnapshots[typedSpells[1]] ~= nil
				and typedSnapshots[typedSpells[2]] ~= nil and snapshots[990030] == nil)
			local offGcdById = {}
			for _, typedSpell in ipairs(typedSpells) do
				offGcdById[typedSpell.id] = typedSpell.attributes.offGcd
			end
			check("an ability with no global cooldown is tracked as off it, and one with it isn't", offGcdById[990030] == true
				and offGcdById[990031] == false)
			-- A bar on the same spell without charges, as before a talent gave it them, reads it apart.
			local unchargedGuid = CustomBars:Add(spec, classId, specId,
				{ kind = "cooldownTime", spellId = 990031, spellName = "Driver Typed Charges", provider = "spell" })
			local bothSpells = {}
			CustomBars:AppendCooldownSpells(bothSpells)
			local chargedRead, unchargedRead = false, false
			for _, typedSpell in ipairs(bothSpells) do
				if typedSpell.id == 990031 then
					chargedRead = chargedRead or typedSpell.hasCharges == true
					unchargedRead = unchargedRead or typedSpell.hasCharges ~= true
				end
			end
			check("bars on one spell with and without charges read it apart", #bothSpells == 3 and chargedRead and unchargedRead)
			CustomBars:Delete(spec, classId, specId, unchargedGuid)
			-- The spec's own tracking of a ranked spell of the typed cooldown's name, whose rank 990033 it claims by ID.
			names[990034] = "Driver Typed Cooldown"
			snapshots[990034] = TRB.Classes.Snapshot:New(TRB.Classes.SpellBase:New({ id = 990034, rankIds = { 990034, 990033 },
				hasCooldown = true }))
			local rankedGuid = CustomBars:Add(spec, classId, specId, { kind = "cooldownTime", spellId = 990034, spellName = "Driver Typed Cooldown" })
			try("lay out the typed bars", Relayout)
			try("render the typed bars", function() CustomBars:Render() end)
			check("a ready typed cooldown is hidden, and typed charges show", not Shows(EntryFor(barGroups[typedCooldownKey]))
				and barGroups[typedChargeKey] ~= nil and barGroups[typedChargeKey].maxNodes == 3 and Shows(EntryFor(barGroups[typedChargeKey])))
			typedCooldown = { isActive = true, isOnGCD = false, isEnabled = true, modRate = 1, startTime = desktop.GetTime(), duration = 30 }
			stubs.fireEvents("SPELL_UPDATE_COOLDOWN:990033", ctx.addonName)
			try("render a running typed cooldown", function()
				CustomBars:Render()
				CustomBars:Render()
			end)
			check("a typed cooldown shows when the event names another rank of it, which the spec's own tracking also claims",
				Shows(EntryFor(barGroups[typedCooldownKey])))
			CustomBars:Delete(spec, classId, specId, rankedGuid)
			snapshots[990034] = nil
			names[990034] = nil
			local listed = 0
			for _, source in ipairs(CustomBars:GetSources(classId, specId)) do
				if source.provider == "spell" then
					listed = listed + 1
				end
			end
			check("abilities the specialization's bars name are listed with its sources", listed == 3)
			local typedSnapshot = typedSnapshots[typedSpells[1].id == 990030 and typedSpells[1] or typedSpells[2]]
			CustomBars:Delete(spec, classId, specId, typedCooldownGuid)
			CustomBars:Delete(spec, classId, specId, typedChargeGuid)
			try("lay out without the typed bars", Relayout)
			try("render without them", function() CustomBars:Render() end)
			local stillTyped = {}
			CustomBars:AppendCooldownSpells(stillTyped)
			local startedBefore = typedSnapshot.cooldown.startTime
			typedCooldown = { isActive = true, isOnGCD = false, isEnabled = true, modRate = 1, startTime = desktop.GetTime() + 5, duration = 30 }
			stubs.fireEvents("SPELL_UPDATE_COOLDOWN:990030", ctx.addonName)
			check("deleted typed bars leave the cooldown tracker", #stillTyped == 0 and typedSnapshot.cooldown.startTime == startedBefore)
			typedCooldown = nil
		end
		rawset(desktop.C_Spell, "GetSpellName", api.GetSpellName)
		rawset(desktop.C_Spell, "GetSpellCharges", api.GetSpellCharges)
		rawset(desktop.C_Spell, "GetSpellCooldown", api.GetSpellCooldown)
		rawset(desktop.C_Spell, "GetSpellCooldownDuration", api.GetSpellCooldownDuration)
		desktop.GetSpellBaseCooldown = api.GetSpellBaseCooldown
	end

	-- A buff named by spell ID, where the player's auras are never secret: read by name, so any rank counts.
	if TRB.Flavor.playerAuras then
		local Aura = TRB.Functions.Aura
		local names = { [990050] = "Driver Typed Buff", [990051] = "Driver Typed Plain Buff" }
		local api = {
			GetSpellName = desktop.C_Spell.GetSpellName,
			GetMax = desktop.C_Spell.GetSpellMaxCumulativeAuraApplications,
			GetAura = desktop.C_UnitAuras.GetAuraDataBySpellName,
		}
		local live, plainLive = nil, nil
		-- The stub calls every spell harmful; only the typed debuff is.
		local isSpellHarmful = desktop.C_Spell.IsSpellHarmful
		rawset(desktop.C_Spell, "IsSpellHarmful", function(id) return id == 990052 end)
		rawset(desktop.C_Spell, "GetSpellName", function(id) return names[id] or api.GetSpellName(id) end)
		rawset(desktop.C_Spell, "GetSpellMaxCumulativeAuraApplications", function(id) return id == 990050 and 5 or 0 end)
		rawset(desktop.C_UnitAuras, "GetAuraDataBySpellName", function(unit, name, filter)
			if name == "Driver Typed Buff" then
				return live
			elseif name == "Driver Typed Plain Buff" then
				return plainLive
			end
			return api.GetAura(unit, name, filter)
		end)

		local buffSources = CustomBars:GetAuraIdSources(990050)
		check("a typed buff is offered as a Duration, and as Stacks when the client says it stacks", #buffSources == 2
			and buffSources[1].kind == "buffTime" and buffSources[2].kind == "buffStacks" and buffSources[1].provider == "aura"
			and #CustomBars:GetAuraIdSources(990051) == 1)
		if #buffSources == 2 then
			local buffTimeGuid = CustomBars:Add(spec, classId, specId, buffSources[1])
			local buffStackGuid = CustomBars:Add(spec, classId, specId, buffSources[2])
			local buffTimeKey, buffStackKey = CustomBars:GetBarKey(buffTimeGuid), CustomBars:GetBarKey(buffStackGuid)
			check("its stacks bar takes the client's maximum", definitions:Get(buffStackKey) ~= nil and definitions:Get(buffStackKey).maxNodes == 5)
			try("lay out the typed buff bars", Relayout)
			try("render with the buff down", function() CustomBars:Render() end)
			check("with the buff down both bars are hidden", not Shows(EntryFor(barGroups[buffTimeKey])) and not Shows(EntryFor(barGroups[buffStackKey])))
			local now = desktop.GetTime()
			live = { auraInstanceID = 77, name = "Driver Typed Buff", isHelpful = true, expirationTime = now + 20, duration = 30, applications = 3 }
			Aura:UpdateConditionAuras({ addedAuras = { live } })
			try("render with the buff up", function() CustomBars:Render() end)
			local lookup = {}
			CustomBars:WriteLookup(lookup)
			local timeEntry = RuntimeEntry(buffTimeKey)
			check("a gained buff runs its Duration bar on the buff's own time", timeEntry ~= nil and timeEntry.active
				and math.abs(timeEntry.endTime - (now + 20)) < 0.001 and timeEntry.duration == 30 and lookup["$" .. buffTimeKey .. "Time"] ~= ""
				and Shows(EntryFor(barGroups[buffTimeKey])))
			check("and its Stacks bar shows the buff's stacks", lookup["$" .. buffStackKey .. "Stacks"] == "3"
				and lookup["$" .. buffStackKey .. "StacksMax"] == "5" and Shows(EntryFor(barGroups[buffStackKey])))
			live = { auraInstanceID = 77, name = "Driver Typed Buff", isHelpful = true, expirationTime = now + 30, duration = 30, applications = 4 }
			Aura:UpdateConditionAuras({ updatedAuraInstanceIDs = { 77 } })
			try("render a refreshed buff", function() CustomBars:Render() end)
			CustomBars:WriteLookup(lookup)
			check("a refresh or a new stack is followed", timeEntry ~= nil and math.abs(timeEntry.endTime - (now + 30)) < 0.001
				and lookup["$" .. buffStackKey .. "Stacks"] == "4")
			live = nil
			Aura:UpdateConditionAuras({ removedAuraInstanceIDs = { 77 } })
			try("render with the buff gone", function() CustomBars:Render() end)
			check("and both bars hide when it drops", not Shows(EntryFor(barGroups[buffTimeKey])) and not Shows(EntryFor(barGroups[buffStackKey])))
			-- A buff with no duration, such as a stance or form, fills its Duration bar while it is up.
			local plainGuid = CustomBars:Add(spec, classId, specId, CustomBars:GetAuraIdSources(990051)[1])
			local plainKey = CustomBars:GetBarKey(plainGuid)
			try("lay out the untimed buff bar", Relayout)
			plainLive = { auraInstanceID = 78, name = "Driver Typed Plain Buff", isHelpful = true, expirationTime = 0, duration = 0, applications = 0 }
			Aura:UpdateConditionAuras({ addedAuras = { plainLive } })
			try("render the untimed buff", function() CustomBars:Render() end)
			local plainEntry = RuntimeEntry(plainKey)
			check("an untimed buff's Duration bar is full and active while it is up", plainEntry ~= nil and plainEntry.active
				and plainEntry.untimed == true and Shows(EntryFor(barGroups[plainKey])))
			plainLive = nil
			Aura:UpdateConditionAuras({ removedAuraInstanceIDs = { 78 } })
			try("render the untimed buff gone", function() CustomBars:Render() end)
			check("and empties and hides when it drops", plainEntry ~= nil and not plainEntry.active and not Shows(EntryFor(barGroups[plainKey])))
			CustomBars:Delete(spec, classId, specId, plainGuid)
			CustomBars:Delete(spec, classId, specId, buffTimeGuid)
			CustomBars:Delete(spec, classId, specId, buffStackGuid)
			try("lay out without the typed buff bars", Relayout)
			try("render without them", function() CustomBars:Render() end)
			local followed, followedDebuffs = {}, {}
			CustomBars:AppendAuraSpellIds(followed, followedDebuffs)
			-- Up again, a buff nothing follows reads as down.
			live = { auraInstanceID = 79, name = "Driver Typed Buff", isHelpful = true, expirationTime = now + 30, duration = 30, applications = 1 }
			stubs.fireEventWith("UNIT_AURA", "player", { isFullUpdate = true })
			check("deleted buff bars stop being followed", #followed == 0 and #followedDebuffs == 0 and Aura:GetFollowedAura(990050) == false)
			live = nil

			-- A harmful spell is the player's own debuff on the target.
			names[990052] = "Driver Typed Debuff"
			local onTarget = nil
			local asked = nil
			local getAura = desktop.C_UnitAuras.GetAuraDataBySpellName
			-- Another player's copy of the debuff, which the client returns only without the PLAYER filter.
			local othersCopy = nil
			rawset(desktop.C_UnitAuras, "GetAuraDataBySpellName", function(unit, name, filter)
				if name == "Driver Typed Debuff" then
					asked = unit .. ":" .. filter
					if filter:find("PLAYER", 1, true) == nil then
						return othersCopy or onTarget
					end
					return onTarget
				end
				return getAura(unit, name, filter)
			end)
			local debuffGuid = CustomBars:Add(spec, classId, specId, CustomBars:GetAuraIdSources(990052)[1])
			local debuffKey = CustomBars:GetBarKey(debuffGuid)
			try("lay out the typed debuff bar", Relayout)
			try("render with the debuff off the target", function() CustomBars:Render() end)
			local buffIds, debuffIds = {}, {}
			CustomBars:AppendAuraSpellIds(buffIds, debuffIds)
			check("a harmful spell is followed on the target as the player's own debuff", #buffIds == 0 and #debuffIds == 1
				and asked == "target:HARMFUL|PLAYER" and not Shows(EntryFor(barGroups[debuffKey])))
			local debuffNow = desktop.GetTime()
			onTarget = { auraInstanceID = 88, name = "Driver Typed Debuff", isHarmful = true, expirationTime = debuffNow + 18, duration = 18, applications = 0 }
			stubs.fireEventWith("UNIT_AURA", "target", { addedAuras = { onTarget } })
			try("render with the debuff on the target", function() CustomBars:Render() end)
			local debuffEntry = RuntimeEntry(debuffKey)
			check("its bar runs on the debuff's own time once it is applied", debuffEntry ~= nil and debuffEntry.active
				and math.abs(debuffEntry.endTime - (debuffNow + 18)) < 0.001 and Shows(EntryFor(barGroups[debuffKey])))
			onTarget = { auraInstanceID = 88, name = "Driver Typed Debuff", isHarmful = true, expirationTime = debuffNow + 24, duration = 18, applications = 0 }
			stubs.fireEventWith("UNIT_AURA", "target", { updatedAuraInstanceIDs = { 88 } })
			try("render a refreshed debuff", function() CustomBars:Render() end)
			check("a refresh is followed", debuffEntry ~= nil and math.abs(debuffEntry.endTime - (debuffNow + 24)) < 0.001)
			-- Another player's copy coming and going leaves the player's own alone.
			othersCopy = { auraInstanceID = 90, name = "Driver Typed Debuff", isHarmful = true, expirationTime = debuffNow + 6, duration = 18, applications = 0 }
			stubs.fireEventWith("UNIT_AURA", "target", { addedAuras = { othersCopy } })
			try("render with another player's copy added", function() CustomBars:Render() end)
			local keptOwn = debuffEntry ~= nil and debuffEntry.active and math.abs(debuffEntry.endTime - (debuffNow + 24)) < 0.001
			othersCopy = nil
			stubs.fireEventWith("UNIT_AURA", "target", { removedAuraInstanceIDs = { 90 } })
			try("render beside another player's copy", function() CustomBars:Render() end)
			check("another player's copy neither replaces nor clears the player's own", keptOwn and debuffEntry ~= nil and debuffEntry.active
				and math.abs(debuffEntry.endTime - (debuffNow + 24)) < 0.001)
			-- An aura that isn't followed leaves bar text alone, since a raid boss's auras change constantly.
			TRB.Data.lookupDirty = false
			stubs.fireEventWith("UNIT_AURA", "target", { addedAuras = { { auraInstanceID = 91, name = "Driver Someone Else's", isHarmful = true } } })
			check("an aura change on the target that isn't followed doesn't rebuild bar text", TRB.Data.lookupDirty == false)
			-- A disabled spec stops listening to the target; enabled, it listens again.
			Aura:DisableUnitAura()
			local _, whileDisabled = stubs.fireEventWith("UNIT_AURA", "target", { isFullUpdate = true })
			Aura:EnableUnitAura()
			local _, whileEnabled = stubs.fireEventWith("UNIT_AURA", "target", { isFullUpdate = true })
			check("a disabled spec stops following the target, and an enabled one follows it again", whileDisabled == 0 and whileEnabled == 1)
			onTarget = nil
			stubs.fireEventWith("UNIT_AURA", "target", { removedAuraInstanceIDs = { 88 } })
			try("render with the debuff dropped", function() CustomBars:Render() end)
			check("and a drop", debuffEntry ~= nil and not debuffEntry.active and not Shows(EntryFor(barGroups[debuffKey])))
			onTarget = { auraInstanceID = 92, name = "Driver Typed Debuff", isHarmful = true, expirationTime = debuffNow + 18, duration = 18, applications = 0 }
			stubs.fireEventWith("UNIT_AURA", "target", { addedAuras = { onTarget } })
			onTarget = nil
			stubs.fireEvents("PLAYER_TARGET_CHANGED", ctx.addonName)
			try("render after changing target", function() CustomBars:Render() end)
			check("and follows a target change", not Shows(EntryFor(barGroups[debuffKey])))
			-- A spell ID Color Indicator on the same spell follows the same debuff.
			local debuffCondition = { source = Aura.CONDITION_SOURCE, state = Aura.ConditionState.ACTIVE, spellID = 990052 }
			local buffCondition = { source = Aura.CONDITION_SOURCE, state = Aura.ConditionState.ACTIVE, spellID = 990050 }
			spec.colors.shared.indicatorColors.driver_debuff = { custom = { conditions = { debuffCondition, buffCondition } } }
			CustomBars:Delete(spec, classId, specId, debuffGuid)
			try("follow the indicator's spells", function() Aura:RefreshConditionSpells() end)
			local offTarget = Aura:ReadCondition(debuffCondition)
			onTarget = { auraInstanceID = 89, name = "Driver Typed Debuff", isHarmful = true, expirationTime = debuffNow + 18, duration = 18, applications = 0 }
			stubs.fireEvents("UNIT_AURA", ctx.addonName)
			check("a spell ID Color Indicator on a harmful spell follows the player's debuff on the target, with no custom bar on it",
				offTarget == false and Aura:IsConditionMet(debuffCondition) and Aura:ReadCondition(buffCondition) == false)
			onTarget = nil
			stubs.fireEvents("PLAYER_TARGET_CHANGED", ctx.addonName)
			check("and drops when the target changes", Aura:ReadCondition(debuffCondition) == false)
			spec.colors.shared.indicatorColors.driver_debuff = nil
			try("stop following the indicator's spells", function() Aura:RefreshConditionSpells() end)
			check("a spell nothing follows any more reads as unknown", Aura:ReadCondition(debuffCondition) == nil)
			try("lay out without the debuff bar", Relayout)
			try("render without it", function() CustomBars:Render() end)
			rawset(desktop.C_UnitAuras, "GetAuraDataBySpellName", getAura)
		end
		rawset(desktop.C_Spell, "GetSpellName", api.GetSpellName)
		rawset(desktop.C_Spell, "GetSpellMaxCumulativeAuraApplications", api.GetMax)
		rawset(desktop.C_UnitAuras, "GetAuraDataBySpellName", api.GetAura)
		rawset(desktop.C_Spell, "IsSpellHarmful", isSpellHarmful)
	end

	-- Abilities picked from the Cooldown Manager's layout, where the client has one: read by spell, like a typed one.
	check("the Cooldown Manager is a source only where the client has one",
		(CustomBars:GetProviderLabel("cdm") ~= "") == (TRB.Flavor.cooldownManager == true))
	if TRB.Flavor.cooldownManager then
		local CDM = TRB.Functions.CooldownManager
		local api = { GetSpellCharges = desktop.C_Spell.GetSpellCharges, GetSpellName = desktop.C_Spell.GetSpellName,
			GetSpellTexture = desktop.C_Spell.GetSpellTexture, GetOverrideSpell = desktop.C_Spell.GetOverrideSpell,
			GetCVarBool = desktop.C_CVar.GetCVarBool }
		-- 990064 has charges only by the layout's word; 990065 is replaced by a talent with 990066, which has charges.
		local names = { [990060] = "Driver Shown Ability", [990061] = "Driver Hidden Charges", [990062] = "Driver Unlearned", [990063] = "Driver Instant",
			[990064] = "Driver Layout Charges", [990065] = "Driver Base", [990066] = "Driver Override", [990067] = "Driver Buff", [990068] = "Driver Secret" }
		local getSpellBaseCooldown = desktop.GetSpellBaseCooldown
		desktop.GetSpellBaseCooldown = function(id)
			if id == 990060 or id == 990062 then
				return 30000, 1500
			end
			return 0, 1500
		end
		rawset(desktop.C_Spell, "GetSpellName", function(id) return names[id] or api.GetSpellName(id) end)
		rawset(desktop.C_Spell, "GetSpellTexture", function(id)
			if names[id] ~= nil then
				return id - 989949
			end
			return api.GetSpellTexture(id)
		end)
		rawset(desktop.C_Spell, "GetSpellCharges", function(id)
			if names[id] ~= nil then
				return (id == 990061 or id == 990066) and { currentCharges = 2, maxCharges = 2, isActive = false } or nil
			end
			return api.GetSpellCharges(id)
		end)
		rawset(desktop.C_Spell, "GetOverrideSpell", function(id)
			if id == 990065 then
				return 990066
			end
			return id
		end)
		-- A ready layout, run through the real reader: displayed, not displayed, and not learned abilities, a buff,
		-- and an entry whose category is secret.
		local categories = desktop.Enum.CooldownViewerCategory
		local hiddenActive, hiddenPassive = categories.HiddenActive, categories.HiddenPassive
		rawset(categories, "HiddenActive", -1)
		rawset(categories, "HiddenPassive", -2)
		rawset(desktop.C_CVar, "GetCVarBool", function(name, ...)
			if name == "cooldownViewerEnabled" then
				return true
			end
			return api.GetCVarBool(name, ...)
		end)
		local layout = {
			orderedCooldownIDs = { 71, 72, 73, 74, 75, 76, 77, 78 },
			cooldownInfoByID = {
				[71] = { category = categories.Essential, spellID = 990060, isKnown = true, charges = false },
				[72] = { category = -1, spellID = 990061, isKnown = true, charges = true },
				[73] = { category = categories.Utility, spellID = 990062, isKnown = false, charges = false },
				[74] = { category = categories.Essential, spellID = 990063, isKnown = true, charges = false },
				[75] = { category = categories.TrackedBuff, spellID = 990067, isKnown = true },
				[76] = { category = SECRET, spellID = 990068, isKnown = true },
				[77] = { category = categories.Essential, spellID = 990064, isKnown = true, charges = true },
				[78] = { category = categories.Essential, spellID = 990065, overrideSpellID = 990066, isKnown = true, charges = false },
			},
		}
		local dataProvider = { displayDataDirty = false, GetDisplayData = function() return layout end }
		local getDataProvider = desktop.CooldownViewerSettings.GetDataProvider
		desktop.CooldownViewerSettings.GetDataProvider = function() return dataProvider end
		local entries = CDM:GetAbilityEntries() or {}
		local entriesById = {}
		for _, entry in ipairs(entries) do
			entriesById[entry.cooldownID] = entry
		end
		check("the layout's abilities are read in order, without its buffs or an entry whose category is secret", #entries == 6
			and entries[1].cooldownID == 71 and entries[2].cooldownID == 72 and entriesById[75] == nil and entriesById[76] == nil)
		check("each is read as displayed, not displayed, or not learned, with its charges and icon", entriesById[71] ~= nil
			and entriesById[71].displayed == true and entriesById[71].known == true and entriesById[71].icon == 111
			and entriesById[72] ~= nil and entriesById[72].displayed == false and entriesById[72].hasCharges == true
			and entriesById[73] ~= nil and entriesById[73].known == false and entriesById[73].displayed == true)
		check("one a talent replaces is named by the replacement and keeps its own spell", entriesById[78] ~= nil
			and entriesById[78].name == "Driver Override" and entriesById[78].spellID == 990065)
		local byKey = {}
		for _, source in ipairs(CustomBars:GetSources(classId, specId)) do
			if source.provider == "cdm" then
				byKey[source.spellId .. ":" .. source.kind] = source
			end
		end
		local shown, hiddenCharges = byKey["990060:cooldownTime"], byKey["990061:charges"]
		local unlearned = byKey["990062:cooldownTime"]
		check("a Cooldown Manager ability is offered as a Cooldown, or as Charges and a Recharge", shown ~= nil and shown.cooldownID == 71
			and shown.icon == "|T111:0|t" and hiddenCharges ~= nil and byKey["990061:rechargeTime"] ~= nil and byKey["990061:cooldownTime"] == nil)
		check("one the layout alone says has charges is offered its charges", byKey["990064:charges"] ~= nil and byKey["990064:cooldownTime"] == nil)
		check("one a talent replaces is offered what the replacement has", byKey["990065:charges"] ~= nil
			and byKey["990065:charges"].spellName == "Driver Override" and byKey["990065:cooldownTime"] == nil)
		check("an ability with no cooldown of its own and no charges isn't offered", byKey["990063:cooldownTime"] == nil
			and byKey["990063:charges"] == nil)
		check("under headings for displayed, not displayed, and not learned", shown ~= nil and hiddenCharges ~= nil and unlearned ~= nil
			and shown.section == TRB.Localization["CustomBarsCdmSectionAbilities"]
			and hiddenCharges.section == TRB.Localization["CustomBarsCdmSectionAbilitiesNotDisplayed"]
			and unlearned.section == TRB.Localization["CustomBarsCdmSectionAbilitiesNotLearned"])
		local replaced = byKey["990065:charges"]
		if replaced ~= nil then
			local replacedGuid = CustomBars:Add(spec, classId, specId, replaced)
			local replacedBar = spec.customBars.bars[replacedGuid]
			try("lay out the replaced ability's bar", Relayout)
			local replacedSpells = {}
			CustomBars:AppendCooldownSpells(replacedSpells)
			check("a replaced ability's bar is saved with its own spell, but read and named by the replacement",
				replacedBar.source.spellId == 990065 and #replacedSpells == 1 and replacedSpells[1].id == 990066
				and replacedSpells[1].hasCharges == true
				and CustomBars:GetSourceLabel(classId, specId, replacedBar.source):find("Driver Override", 1, true) ~= nil)
			CustomBars:Delete(spec, classId, specId, replacedGuid)
			try("lay out without it", Relayout)
		end
		check("another specialization is offered nothing from the layout", (function()
			for _, source in ipairs(CustomBars:GetSources(classId, specId + 50)) do
				if source.provider == "cdm" then
					return false
				end
			end
			return true
		end)())
		if hiddenCharges ~= nil then
			local cdmGuid = CustomBars:Add(spec, classId, specId, hiddenCharges)
			local cdmKey = CustomBars:GetBarKey(cdmGuid)
			local cdmBar = spec.customBars.bars[cdmGuid]
			try("lay out the Cooldown Manager bar", Relayout)
			try("render the Cooldown Manager bar", function() CustomBars:Render() end)
			local cdmSpells, cdmSnapshots = {}, {}
			CustomBars:AppendCooldownSpells(cdmSpells, cdmSnapshots)
			check("a not displayed ability's bar is saved with its entry and read by its spell", cdmBar.source.provider == "cdm"
				and cdmBar.source.cooldownID == 72 and cdmBar.source.spellId == 990061 and #cdmSpells == 1 and cdmSnapshots[cdmSpells[1]] ~= nil
				and barGroups[cdmKey] ~= nil and barGroups[cdmKey].maxNodes == 2 and Shows(EntryFor(barGroups[cdmKey]))
				and CustomBars:GetSourceLabel(classId, specId, cdmBar.source):find(TRB.Localization["CustomBarsProviderShortCdm"], 1, true) ~= nil)
			CustomBars:Delete(spec, classId, specId, cdmGuid)
			try("lay out without it", Relayout)
			try("render without it", function() CustomBars:Render() end)
		end
		desktop.CooldownViewerSettings.GetDataProvider = getDataProvider
		rawset(categories, "HiddenActive", hiddenActive)
		rawset(categories, "HiddenPassive", hiddenPassive)
		rawset(desktop.C_CVar, "GetCVarBool", api.GetCVarBool)
		rawset(desktop.C_Spell, "GetOverrideSpell", api.GetOverrideSpell)
		rawset(desktop.C_Spell, "GetSpellTexture", api.GetSpellTexture)
		desktop.GetSpellBaseCooldown = getSpellBaseCooldown
		rawset(desktop.C_Spell, "GetSpellName", api.GetSpellName)
		rawset(desktop.C_Spell, "GetSpellCharges", api.GetSpellCharges)

		-- The layout's buffs: read from the buff viewers by cooldownID, filled by the viewer or the aura engine.
		local AuraEngine = TRB.Functions.AuraEngine
		local saved = {
			GetLayoutStatus = CDM.GetLayoutStatus, GetLayoutEntries = CDM.GetLayoutEntries, GetLayoutEntry = CDM.GetLayoutEntry,
			IsCooldownActive = CDM.IsCooldownActive, GetCooldownSourceKind = CDM.GetCooldownSourceKind, ReadCooldown = CDM.ReadCooldown,
			GetAbilityEntries = CDM.GetAbilityEntries, IsSpellAuraActive = CDM.IsSpellAuraActive, IsTracked = CDM.IsTracked, Read = CDM.Read,
			IsInTrackedBars = CDM.IsInTrackedBars, GetAuraSpellIds = CDM.GetAuraSpellIds,
		}
		local attach, park = AuraEngine.Attach, AuraEngine.Park
		local getMax = desktop.C_Spell.GetSpellMaxCumulativeAuraApplications
		local layout = {
			{ cooldownID = 81, spellID = 990070, name = "Driver Bar Buff", icon = 121, group = CDM.LayoutGroup.DISPLAYED, state = CDM.EntryState.TRACKED, displayed = true, isPotion = false },
			{ cooldownID = 82, spellID = 990071, name = "Driver Icon Buff", icon = 122, group = CDM.LayoutGroup.DISPLAYED, state = CDM.EntryState.TRACKED, displayed = true, isPotion = false },
			{ cooldownID = 83, name = "Trinket 1: Driver", icon = 123, group = CDM.LayoutGroup.NOT_DISPLAYED, state = CDM.EntryState.NOT_DISPLAYED, displayed = false, isPotion = false },
		}
		local viewerKind = { [81] = CDM.SourceKind.BUFF_BAR, [82] = CDM.SourceKind.BUFF_ICON }
		-- Where the layout puts each, which holds while its viewer is hidden.
		local inTrackedBars = { [81] = true }
		CDM.IsInTrackedBars = function(_, cooldownID) return inTrackedBars[cooldownID] == true end
		-- 85's spell is the harmful ability that applies it; the aura itself, a stacking buff, is only linked.
		CDM.GetAuraSpellIds = function(_, cooldownID, spellId)
			if cooldownID == 85 then
				return { 990074, 990073 }
			end
			return { spellId }
		end
		local up = { [81] = false, [82] = false }
		local signals = { [CDM.Signal.DURATION] = 30, [CDM.Signal.REMAINING] = 12, [CDM.Signal.APPLICATIONS] = 3, [CDM.Signal.REMAINING_TEXT] = "12.3" }
		local attached, parked = {}, {}
		CDM.GetLayoutStatus = function() return CDM.LayoutStatus.READY end
		CDM.GetLayoutEntries = function() return layout end
		rawset(CDM, "GetAbilityEntries", function() return {} end)
		-- A DoT whose buff entry isn't displayed, while its ability sits in a cooldown viewer.
		local dotUp = nil
		CDM.IsSpellAuraActive = function(_, spellId)
			if spellId == 990072 then
				return dotUp
			end
			return nil
		end
		CDM.IsTracked = function(_, spellId) return spellId == 990072 end
		local isEntryTracked = CDM.IsEntryTracked
		CDM.IsEntryTracked = function(_, layoutEntry) return layoutEntry.state == CDM.EntryState.TRACKED or layoutEntry.spellID == 990072 end
		CDM.Read = function(_, spellId, signal)
			if spellId == 990072 and signal == CDM.Signal.REMAINING_TEXT then
				return true, "9.9", false
			end
			return false, nil, false
		end
		layout[#layout + 1] = { cooldownID = 84, spellID = 990072, name = "Driver Dot", icon = 124, group = CDM.LayoutGroup.NOT_DISPLAYED,
			state = CDM.EntryState.NOT_DISPLAYED, displayed = false, isPotion = false }
		CDM.GetLayoutEntry = function(_, cooldownID)
			for _, layoutEntry in ipairs(layout) do
				if layoutEntry.cooldownID == cooldownID then
					return layoutEntry
				end
			end
			return nil
		end
		CDM.IsCooldownActive = function(_, cooldownID) return up[cooldownID] end
		CDM.GetCooldownSourceKind = function(_, cooldownID) return viewerKind[cooldownID] end
		CDM.ReadCooldown = function(_, cooldownID, signal)
			if viewerKind[cooldownID] == nil then
				return false, nil, false
			end
			return true, signals[signal], false
		end
		local attachedTo = {}
		rawset(AuraEngine, "Attach", function(_, node, unit, filter, spellId)
			attached[node] = spellId
			attachedTo[node] = unit .. ":" .. filter
			node.engineDriven = true
			return true
		end)
		local isSpellHarmful = desktop.C_Spell.IsSpellHarmful
		rawset(desktop.C_Spell, "IsSpellHarmful", function(id) return id == 990071 or id == 990073 end)
		rawset(AuraEngine, "Park", function(_, node)
			parked[node] = true
			attached[node] = nil
			node.engineDriven = nil
		end)
		rawset(desktop.C_Spell, "GetSpellMaxCumulativeAuraApplications", function(id) return (id == 990070 or id == 990074) and 4 or 0 end)
		layout[#layout + 1] = { cooldownID = 85, spellID = 990073, name = "Driver Linked Buff", icon = 125, group = CDM.LayoutGroup.DISPLAYED,
			state = CDM.EntryState.TRACKED, displayed = true, isPotion = false }

		local buffByKey = {}
		for _, source in ipairs(CustomBars:GetSources(classId, specId)) do
			if source.provider == "cdm" then
				buffByKey[source.cooldownID .. ":" .. source.kind] = source
			end
		end
		check("a Cooldown Manager buff is offered as a Duration, and as Stacks when the client says it stacks", buffByKey["81:buffTime"] ~= nil
			and buffByKey["81:buffStacks"] ~= nil and buffByKey["82:buffTime"] ~= nil and buffByKey["82:buffStacks"] == nil)
		check("one whose aura is a linked spell, not the ability applying it, is offered that aura's stacks", buffByKey["85:buffStacks"] ~= nil)
		check("an entry with no spell of its own, such as a trinket buff, is a Duration keyed by its entry", buffByKey["83:buffTime"] ~= nil
			and buffByKey["83:buffTime"].spellId == -83 and buffByKey["83:buffStacks"] == nil
			and buffByKey["83:buffTime"].section == TRB.Localization["CustomIndicatorPickerNotDisplayed"]
			and buffByKey["81:buffTime"].section == TRB.Localization["CustomIndicatorPickerDisplayed"])
		if buffByKey["81:buffTime"] ~= nil and buffByKey["81:buffStacks"] ~= nil and buffByKey["82:buffTime"] ~= nil and buffByKey["83:buffTime"] ~= nil then
			local barTimeGuid = CustomBars:Add(spec, classId, specId, buffByKey["81:buffTime"])
			local barStackGuid = CustomBars:Add(spec, classId, specId, buffByKey["81:buffStacks"])
			local iconTimeGuid = CustomBars:Add(spec, classId, specId, buffByKey["82:buffTime"])
			local trinketGuid = CustomBars:Add(spec, classId, specId, buffByKey["83:buffTime"])
			local barTimeKey, barStackKey = CustomBars:GetBarKey(barTimeGuid), CustomBars:GetBarKey(barStackGuid)
			local iconTimeKey, trinketKey = CustomBars:GetBarKey(iconTimeGuid), CustomBars:GetBarKey(trinketGuid)
			check("a buff timer is written as values, so Smooth applies, and its stacks can be secret",
				definitions:Get(barTimeKey).timerDrivenFill == false and definitions:Get(barStackKey).usesSecretValue == true
				and definitions:Get(barStackKey).maxNodes == 4)
			local barSpells = {}
			CustomBars:AppendCooldownSpells(barSpells)
			check("buff bars stay out of the cooldown tracker", #barSpells == 0)
			try("lay out the Cooldown Manager buff bars", Relayout)
			local ranges, written = {}, {}
			local setMinMax, setNodeValue = BarNode.SetMinMax, BarNode.SetValue
			BarNode.SetMinMax = function(self, min, max)
				ranges[self] = max
				return setMinMax(self, min, max)
			end
			BarNode.SetValue = function(self, value, ...)
				written[self] = value
				return setNodeValue(self, value, ...)
			end
			try("render with the buffs down", function() CustomBars:Render() end)
			local lookup = {}
			CustomBars:WriteLookup(lookup)
			check("a buff that is down hides its bars, and the junk its entry holds is not drawn", not Shows(EntryFor(barGroups[barTimeKey]))
				and not Shows(EntryFor(barGroups[barStackKey])) and lookup["$" .. barStackKey .. "Stacks"] == "0"
				and lookup["$" .. barTimeKey .. "Time"] == "")
			up[81], up[82] = true, true
			try("render with the buffs up", function() CustomBars:Render() end)
			CustomBars:WriteLookup(lookup)
			local barTimeNode, barStackGroup = barGroups[barTimeKey].nodes[1], barGroups[barStackKey]
			check("a buff in Tracked Bars is written the viewer's remaining time against its length", ranges[barTimeNode] == 30
				and written[barTimeNode] == 12 and attached[barTimeNode] == nil and Shows(EntryFor(barGroups[barTimeKey]))
				and lookup["$" .. barTimeKey .. "Time"] == "12.3")
			check("and its stacks fill the segments", written[barStackGroup.nodes[1]] == 1 and written[barStackGroup.nodes[3]] == 3 and written[barStackGroup.nodes[4]] == 3
				and lookup["$" .. barStackKey .. "Stacks"] == "3" and lookup["$" .. barStackKey .. "StacksMax"] == "4" and Shows(EntryFor(barStackGroup)))
			local iconNode = barGroups[iconTimeKey].nodes[1]
			check("an aura in Tracked Buffs is filled by the aura engine from its spell, and shows while it is up", attached[iconNode] == 990071
				and Shows(EntryFor(barGroups[iconTimeKey])))
			check("a harmful spell's aura is looked for on the target, as the player's own debuff", attachedTo[iconNode] == "target:HARMFUL|PLAYER")
			-- Unknown text follows Global Options' Cooldown Manager value when unavailable.
			local core = TRB.Data.settings.core
			local savedUnknownDisplay = core.cdmUnknownDisplay
			local unknownTexts = {}
			for _, display in ipairs({ "nothing", "questionMarks", "zero" }) do
				core.cdmUnknownDisplay = display
				CustomBars:WriteLookup(lookup)
				unknownTexts[display] = lookup["$" .. trinketKey .. "Time"]
			end
			core.cdmUnknownDisplay = savedUnknownDisplay
			check("an entry no viewer shows is never active, has no spell for the engine, and reads as each unknown choice", not Shows(EntryFor(barGroups[trinketKey]))
				and attached[barGroups[trinketKey].nodes[1]] == nil and unknownTexts.nothing == "" and unknownTexts.questionMarks == "??"
				and unknownTexts.zero == TRB.Functions.BarText:ZeroTimerText() and unknownTexts.zero ~= "")
			local barNote, barOptionsNote = CustomBars:GetSourceNotes(classId, specId, spec.customBars.bars[barTimeGuid].source)
			local _, iconOptionsNote = CustomBars:GetSourceNotes(classId, specId, spec.customBars.bars[iconTimeGuid].source)
			local trinketNote, trinketOptionsNote = CustomBars:GetSourceNotes(classId, specId, spec.customBars.bars[trinketGuid].source)
			check("the options say what a buff's place in the Cooldown Manager costs its bar", barNote == nil and barOptionsNote == nil
				and iconOptionsNote == TRB.Localization["CustomBarsCdmEngineNote"] and trinketNote == TRB.Localization["CustomBarsCdmNotTracked"]
				and trinketOptionsNote == TRB.Localization["CustomBarsCdmNotDisplayedNote"])
			-- With its viewer hidden, as one set to show only in combat is, the layout still says where it is.
			viewerKind[81] = nil
			local _, hiddenOptionsNote = CustomBars:GetSourceNotes(classId, specId, spec.customBars.bars[barTimeGuid].source)
			viewerKind[81] = CDM.SourceKind.BUFF_BAR
			local otherNote, otherOptionsNote = CustomBars:GetSourceNotes(classId, specId + 50, spec.customBars.bars[trinketGuid].source)
			check("a buff in Tracked Bars gets no note while its viewer is hidden, and another specialization's panel gets none",
				hiddenOptionsNote == nil and otherNote == nil and otherOptionsNote == nil)
			-- The linked aura is the one the engine looks for, and it isn't harmful, though the ability is.
			local linkedGuid = CustomBars:Add(spec, classId, specId, buffByKey["85:buffTime"])
			local linkedKey = CustomBars:GetBarKey(linkedGuid)
			try("lay out the linked buff bar", Relayout)
			up[85] = true
			try("render the linked buff", function() CustomBars:Render() end)
			local linkedNode = barGroups[linkedKey].nodes[1]
			check("an aura linked to the ability applying it is filled from the aura's own spell, on the player",
				attached[linkedNode] == 990074 and attachedTo[linkedNode] == "player:HELPFUL")
			CustomBars:Delete(spec, classId, specId, linkedGuid)
			up[85] = nil
			-- The DoT: no buff viewer shows it, so its ability's cooldown viewer item answers.
			local dotGuid = CustomBars:Add(spec, classId, specId, buffByKey["84:buffTime"])
			local dotKey = CustomBars:GetBarKey(dotGuid)
			try("lay out the DoT bar", Relayout)
			dotUp = false
			try("render the DoT down", function() CustomBars:Render() end)
			local dotDownShows = Shows(EntryFor(barGroups[dotKey]))
			dotUp = true
			try("render the DoT up", function() CustomBars:Render() end)
			CustomBars:WriteLookup(lookup)
			local dotNote, dotOptionsNote = CustomBars:GetSourceNotes(classId, specId, spec.customBars.bars[dotGuid].source)
			check("an aura no buff viewer shows follows its ability's cooldown viewer item: active state, time text, and no Not Tracked",
				not dotDownShows and Shows(EntryFor(barGroups[dotKey])) and lookup["$" .. dotKey .. "Time"] == "9.9"
				and attached[barGroups[dotKey].nodes[1]] == 990072 and dotNote == nil
				and dotOptionsNote == TRB.Localization["CustomBarsCdmEngineNote"])
			-- Deleting another bar rebuilds every bar's runtime, which must not lose which node the engine fills.
			CustomBars:Delete(spec, classId, specId, dotGuid)
			try("lay out without the DoT bar", Relayout)
			try("render after the rebuild", function() CustomBars:Render() end)
			local keptAfterRebuild = attached[iconNode] == 990071 and parked[iconNode] == nil
			viewerKind[82] = CDM.SourceKind.BUFF_BAR
			inTrackedBars[82] = true
			try("render after moving the buff to Tracked Bars", function() CustomBars:Render() end)
			check("after a rebuild, the engine keeps its node, and moving the buff to Tracked Bars takes the node back from it",
				keptAfterRebuild and parked[iconNode] == true and iconNode.engineDriven == nil and written[iconNode] == 12)
			-- A bar the engine fills that is switched to something it doesn't fill is taken back too.
			viewerKind[82], inTrackedBars[82] = CDM.SourceKind.BUFF_ICON, nil
			try("render back in Tracked Buffs", function() CustomBars:Render() end)
			parked[iconNode] = nil
			local engineBefore = iconNode.engineDriven == true
			CustomBars:SetSource(spec, classId, specId, spec.customBars.bars[iconTimeGuid],
				{ kind = "cooldownTime", spellId = 990060, spellName = "Driver Shown Ability", provider = "spell" })
			try("lay out the switched bar", Relayout)
			try("render the switched bar", function() CustomBars:Render() end)
			local switchedNode = barGroups[iconTimeKey].nodes[1]
			check("a bar switched from an engine-filled buff to something else is taken back from the engine", engineBefore
				and (switchedNode ~= iconNode or parked[iconNode] == true) and switchedNode.engineDriven ~= true)
			up[81] = false
			try("render after the buff drops", function() CustomBars:Render() end)
			check("a dropped buff empties and hides its bar", written[barTimeNode] == 0 and not Shows(EntryFor(barGroups[barTimeKey])))
			BarNode.SetMinMax, BarNode.SetValue = setMinMax, setNodeValue
			for _, guid in ipairs({ barTimeGuid, barStackGuid, iconTimeGuid, trinketGuid }) do
				CustomBars:Delete(spec, classId, specId, guid)
			end
			try("lay out without the buff bars", Relayout)
			try("render without them", function() CustomBars:Render() end)
		end
		for name, fn in pairs(saved) do
			CDM[name] = fn
		end
		AuraEngine.Attach, AuraEngine.Park = attach, park
		CDM.IsEntryTracked = isEntryTracked

		-- The real readers against fake viewer items, with what goes secret in combat secret.
		do
			local barViewer, essentialViewer = desktop.BuffBarCooldownViewer, desktop.EssentialCooldownViewer
			local viewerApi = { barShown = barViewer.IsShown, barItems = barViewer.GetItemFrames, essentialShown = essentialViewer.IsShown,
				essentialItems = essentialViewer.GetItemFrames }
			local function Text(value) return { GetText = function() return value end } end
			local barItem = {
				GetCooldownID = function() return 86 end, GetSpellID = function() return 990075 end, GetBaseSpellID = function() return 990075 end,
				IsActive = function() return SECRET end, auraDataCached = { applications = SECRET },
				Bar = { GetValue = function() return SECRET end, GetMinMaxValues = function() return 0, SECRET end, Duration = Text(SECRET) },
				Icon = { Applications = Text(SECRET) },
			}
			local dotItem = {
				GetCooldownID = function() return 87 end, GetSpellID = function() return 990076 end, GetBaseSpellID = function() return 990076 end,
				IsActive = function() return true end, auraDataCached = { applications = 0 },
				Cooldown = { GetCountdownFontString = function() return Text("7.1") end, GetCooldownTimes = function() return 0, 0 end },
			}
			barViewer.IsShown = function() return true end
			barViewer.GetItemFrames = function() return { barItem } end
			essentialViewer.IsShown = function() return true end
			essentialViewer.GetItemFrames = function() return { dotItem } end
			local attachReal, parkReal = AuraEngine.Attach, AuraEngine.Park
			local engineIds = {}
			rawset(AuraEngine, "Attach", function(_, node, _, _, spellId)
				engineIds[node] = spellId
				node.engineDriven = true
				return true
			end)
			rawset(AuraEngine, "Park", function(_, node) node.engineDriven = nil end)
			local isSecretValue = desktop.issecretvalue
			desktop.issecretvalue = function(value) return value == SECRET end
			CDM:MarkIndexDirty()
			-- The client's string.format takes a secret and hands back a secret string.
			local stringFormat = desktop.string.format
			local function SecretFormat(fmt, ...)
				for index = 1, select("#", ...) do
					if select(index, ...) == SECRET then
						return SECRET
					end
				end
				return stringFormat(fmt, ...)
			end
			desktop.string.format = SecretFormat
			local secretSource = { kind = "buffTime", spellId = 990075, cooldownID = 86, spellName = "Driver Secret Buff", provider = "cdm" }
			local secretStacks = { kind = "buffStacks", spellId = 990075, cooldownID = 86, spellName = "Driver Secret Buff", provider = "cdm" }
			local dotSource = { kind = "buffTime", spellId = 990076, cooldownID = 88, spellName = "Driver Viewer Dot", provider = "cdm" }
			local secretGuid = CustomBars:Add(spec, classId, specId, secretSource)
			local secretStackGuid = CustomBars:Add(spec, classId, specId, secretStacks)
			local viewerDotGuid = CustomBars:Add(spec, classId, specId, dotSource)
			local secretKey, secretStackKey = CustomBars:GetBarKey(secretGuid), CustomBars:GetBarKey(secretStackGuid)
			local viewerDotKey = CustomBars:GetBarKey(viewerDotGuid)
			try("lay out bars read from the viewers", Relayout)
			local ranges, values = {}, {}
			local setMinMax, setNodeValue = BarNode.SetMinMax, BarNode.SetValue
			BarNode.SetMinMax = function(self, min, max)
				ranges[self] = max
				return setMinMax(self, min, max)
			end
			BarNode.SetValue = function(self, value, ...)
				values[self] = value
				return setNodeValue(self, value, ...)
			end
			try("render secret viewer values", function() CustomBars:Render() end)
			local lookup = {}
			try("write secret viewer values to bar text", function() CustomBars:WriteLookup(lookup) end)
			BarNode.SetMinMax, BarNode.SetValue = setMinMax, setNodeValue
			local secretNode = barGroups[secretKey] ~= nil and barGroups[secretKey].nodes[1] or nil
			-- 12.2 refuses a bar a secret time that carries no capability, so there the aura engine fills the bar instead.
			local timeRefused = BarNode.IsRefusedValue(SECRET)
			local timeDrawn = secretNode ~= nil and ranges[secretNode] == SECRET and values[secretNode] == SECRET
			if timeRefused then
				timeDrawn = secretNode ~= nil and ranges[secretNode] ~= SECRET and values[secretNode] ~= SECRET and engineIds[secretNode] == 990075
			end
			check(timeRefused and "the real readers find a Tracked Bars buff by its entry, and a secret time this client refuses is left to the aura engine"
				or "the real readers find a Tracked Bars buff by its entry, and its secret time is written through to the bar",
				CDM:GetCooldownSourceKind(86) == CDM.SourceKind.BUFF_BAR and CDM:IsCooldownActive(86) == true
				and timeDrawn and lookup["$" .. secretKey .. "Time"] == SECRET)
			check("and its secret stacks reach the bar text uncompared", lookup["$" .. secretStackKey .. "Stacks"] == SECRET)
			local viewerDotNode = barGroups[viewerDotKey] ~= nil and barGroups[viewerDotKey].nodes[1] or nil
			check("an aura only a cooldown viewer item shows is read from that item by the real readers",
				CDM:IsSpellAuraActive(990076) == true and lookup["$" .. viewerDotKey .. "Time"] == "7.1"
				and viewerDotNode ~= nil and engineIds[viewerDotNode] == 990076)
			-- The real engine takes a parked node back with the container it already built, not a new one.
			if viewerDotNode ~= nil and AuraEngine:IsAvailable() then
				local createFrame = desktop.CreateFrame
				local built = 0
				desktop.CreateFrame = function(frameType, ...)
					if frameType ~= "AuraContainer" then
						return createFrame(frameType, ...)
					end
					built = built + 1
					local container = {}
					for _, method in ipairs({ "SetUnit", "ClearAllPoints", "SetPoint", "SetSize", "SetEnabled", "Hide", "Show", "AddAuraSlot",
						"SetAuraSlotCandidateFilters" }) do
						container[method] = function() end
					end
					return container
				end
				viewerDotNode.engineDriven = nil
				attachReal(AuraEngine, viewerDotNode, "player", "HELPFUL", 990076)
				parkReal(AuraEngine, viewerDotNode)
				local drivenWhileParked = viewerDotNode.engineDriven
				attachReal(AuraEngine, viewerDotNode, "player", "HELPFUL", 990076)
				check("a parked node is handed back to its own fill, and the engine takes it again with the container it built",
					built == 1 and drivenWhileParked == nil and viewerDotNode.engineDriven == true)
				AuraEngine:Detach(viewerDotNode)
				desktop.CreateFrame = createFrame
			end
			for _, guid in ipairs({ secretGuid, secretStackGuid, viewerDotGuid }) do
				CustomBars:Delete(spec, classId, specId, guid)
			end
			try("lay out without the viewer bars", Relayout)
			AuraEngine.Attach, AuraEngine.Park = attachReal, parkReal
			desktop.issecretvalue = isSecretValue
			desktop.string.format = stringFormat
			barViewer.IsShown, barViewer.GetItemFrames = viewerApi.barShown, viewerApi.barItems
			essentialViewer.IsShown, essentialViewer.GetItemFrames = viewerApi.essentialShown, viewerApi.essentialItems
			CDM:MarkIndexDirty()
		end

		-- A custom Color Indicator's or Buff Alert's condition falls back the same way.
		local isCooldownActive, isSpellAuraActive, getAbilities = CDM.IsCooldownActive, CDM.IsSpellAuraActive, CDM.GetAbilityEntries
		local auraUp = nil
		rawset(CDM, "IsCooldownActive", function(_, cooldownID) return cooldownID == 91 and true or nil end)
		rawset(CDM, "IsSpellAuraActive", function(_, spellId)
			if spellId == 990080 then
				return auraUp
			end
			return nil
		end)
		local shownCondition = { source = CDM.CONDITION_SOURCE, state = CDM.ConditionState.ACTIVE, cooldownID = 91, spellID = 990081 }
		local dotCondition = { source = CDM.CONDITION_SOURCE, state = CDM.ConditionState.ACTIVE, cooldownID = 92, spellID = 990080 }
		local noSpellCondition = { source = CDM.CONDITION_SOURCE, state = CDM.ConditionState.ACTIVE, cooldownID = 93 }
		local unknownBefore = CDM:ReadCondition(dotCondition)
		auraUp = true
		local metWhenUp = CDM:IsConditionMet(dotCondition)
		auraUp = false
		check("a condition on an aura no buff viewer shows follows its ability's cooldown viewer item", unknownBefore == nil and metWhenUp
			and CDM:ReadCondition(dotCondition) == false and CDM:IsConditionMet(shownCondition) and CDM:ReadCondition(noSpellCondition) == nil)
		rawset(CDM, "GetAbilityEntries", function()
			return { { cooldownID = 61, spellID = 990080, name = "Driver Dot Ability", known = true, displayed = true, hasCharges = false },
				{ cooldownID = 62, spellID = 990082, name = "Driver Hidden Ability", known = true, displayed = false, hasCharges = false } }
		end)
		local function Passive(spellID, state)
			return { cooldownID = 1, spellID = spellID, state = state, group = CDM.LayoutGroup.NOT_DISPLAYED, displayed = false, isPotion = false }
		end
		check("an entry under Not Displayed counts as tracked when its ability is displayed in a cooldown viewer",
			CDM:IsEntryTracked(Passive(990080, CDM.EntryState.NOT_DISPLAYED)) and not CDM:IsEntryTracked(Passive(990082, CDM.EntryState.NOT_DISPLAYED))
			and not CDM:IsEntryTracked(Passive(990080, CDM.EntryState.NOT_LEARNED)) and not CDM:IsEntryTracked(Passive(nil, CDM.EntryState.NOT_DISPLAYED))
			and CDM:IsEntryTracked(Passive(990083, CDM.EntryState.TRACKED)))
		CDM.IsCooldownActive, CDM.IsSpellAuraActive = isCooldownActive, isSpellAuraActive
		rawset(CDM, "GetAbilityEntries", getAbilities)
		rawset(desktop.C_Spell, "IsSpellHarmful", isSpellHarmful)
		rawset(desktop.C_Spell, "GetSpellMaxCumulativeAuraApplications", getMax)
	end

	-- Another provider's bars draw and read through it, and a bar whose provider is missing is left alone.
	do
		local drawn, looked = 0, 0
		---@type TRB.Classes.CustomBarProvider
		local driverProvider = {
			label = "Driver",
			GetSources = function()
				return { { kind = "buffTime", spellId = 990020, spellName = "Driver Provided", label = "Driver Provided" } }
			end,
			GetSourceName = function() return "Driver Named" end,
			ReadMax = function() return nil end,
			WriteLookup = function()
				looked = looked + 1
				return "7", "", ""
			end,
			Render = function(runtimeEntry)
				drawn = drawn + 1
				runtimeEntry.active = true
				return false
			end,
		}
		CustomBars:RegisterProvider("driver", driverProvider)
		local provided, ownTimer = nil, nil
		for _, source in ipairs(CustomBars:GetSources(classId, specId)) do
			if source.provider == "driver" then
				provided = source
			elseif source.kind == timerSource.kind and source.spellId == timerSource.spellId then
				ownTimer = source
			end
		end
		check("a provider's sources are listed under its name, and the spec's own under none", provided ~= nil and provided.spellId == 990020
			and ownTimer ~= nil and ownTimer.provider == nil)
		if provided ~= nil then
			-- A damaged saved bar with no source is skipped without stopping the rest.
			spec.customBars.bars["driver-damaged"] = { guid = "driver-damaged" }
			local providedGuid = CustomBars:Add(spec, classId, specId, provided)
			local providedKey = CustomBars:GetBarKey(providedGuid)
			local providedBar = spec.customBars.bars[providedGuid]
			try("lay out the provided bar", Relayout)
			try("render the provided bar", function() CustomBars:Render() end)
			local lookup = {}
			CustomBars:WriteLookup(lookup)
			check("its bar is saved with the provider, and draws, reads, and is named through it", providedBar.source.provider == "driver" and drawn > 0
				and looked > 0 and lookup["$" .. providedKey .. "Time"] == "7" and Shows(EntryFor(barGroups[providedKey]))
				and CustomBars:GetSourceLabel(classId, specId, providedBar.source):find("Driver Named", 1, true) ~= nil)
			check("a damaged saved bar beside it is skipped", RuntimeEntry(providedKey) ~= nil
				and RuntimeEntry(CustomBars:GetBarKey("driver-damaged")) == nil)
			spec.customBars.bars["driver-damaged"] = nil
			CustomBars:RegisterProvider("driver", nil)
			try("lay out without the provider", Relayout)
			try("render without the provider", function() CustomBars:Render() end)
			check("with its provider missing, the bar isn't built and stays in the save", definitions:Get(providedKey) == nil
				and barGroups[providedKey] == nil and spec.customBars.bars[providedGuid] == providedBar and RuntimeEntry(providedKey) == nil)
			CustomBars:RegisterProvider("driver", driverProvider)
			CustomBars:Delete(spec, classId, specId, providedGuid)
			CustomBars:RegisterProvider("driver", nil)
			try("lay out after deleting it", Relayout)
		end
	end

	-- A stored profile's bars, as another class's are, have no definition to export by.
	do
		local stored = TRB.Functions.Table:DeepCopy(spec)
		local storedKey = CustomBars:GetBarKey("driver-stored")
		stored.customBars.bars["driver-stored"] = { name = "Stored", source = { kind = "buffTime", spellId = timerSpell.id } }
		stored.bars[storedKey] = { width = 10 }
		stored.colors.bars[storedKey] = { bar = { color = "FFFFFFFF" } }
		stored.displayBar[storedKey] = { alwaysShow = true }
		stored.textures[storedKey .. "Bar"] = "Driver"
		local exported = TRB.Functions.IO:BuildSpecProfileExportConfiguration("Driver", classId, specId, stored)
		local _, classExport = next(exported ~= nil and exported.profiles.list.Driver or {})
		local _, specExport = next(classExport or {})
		check("a bar with no definition exports with its bar data", definitions:Get(storedKey) == nil and specExport ~= nil
			and specExport.customBars.bars["driver-stored"] ~= nil and specExport.bars[storedKey] ~= nil and specExport.colors.bars[storedKey] ~= nil
			and specExport.displayBar[storedKey] ~= nil and specExport.textures[storedKey .. "Bar"] == "Driver")
	end

	-- The Visibility tab counts and names a custom bar's threshold, which the visibility pass applies.
	local timerVisibility = spec.displayBar[timerKey]
	local savedVisibility = { conditions = timerVisibility.conditions, alwaysShow = timerVisibility.alwaysShow,
		neverShow = timerVisibility.neverShow, resourceConditionType = timerVisibility.resourceConditionType }
	timerVisibility.conditions = {}
	timerVisibility.alwaysShow, timerVisibility.neverShow = false, false
	timerVisibility.resourceConditionType = "resourcePercent"
	local visibilityTablesBefore = #drv.tables
	local visibilityBuilt = try("build the Custom Bars Visibility tab", function()
		TRB.Functions.OptionsUi.Visibility:ConstructGroupPanel(desktop.CreateFrame("Frame"), classId, specId, "customBars")
	end)
	local visibilityRow = nil
	for index = visibilityTablesBefore + 1, #drv.tables do
		for _, row in ipairs(drv.tables[index].rows) do
			if row.cols[1].value == timerKey then
				visibilityRow = row
			end
		end
	end
	local visibilityApi = TRB.Functions.OptionsUi.Visibility:GetApi(classId, specId, "customBars")
	if visibilityApi ~= nil then
		try("select the timer bar's Visibility row", function() visibilityApi.SelectByDisplayBarKey(timerKey) end)
	end
	local visibilityClassName, visibilitySpecName = TRB.Functions.Character:GetClassAndSpecializationNames(classId, specId)
	local showDropdown = rawget(desktop, "TwintopResourceBar_" .. visibilityClassName .. "_" .. visibilitySpecName .. "_barVisibility_customBars_SelectedBarVisibility")
	check("a custom bar with only a threshold reads 1 Selected, and its Show dropdown names the threshold", visibilityBuilt and visibilityRow ~= nil
		and visibilityRow.cols[3].value == string.format(TRB.Localization["ShowBarVisibilitySelectedCount"], 1)
		and showDropdown ~= nil and showDropdown:GetText() == TRB.Localization["BarVisibilityThresholdResourcePercent"])
	timerVisibility.conditions, timerVisibility.alwaysShow = savedVisibility.conditions, savedVisibility.alwaysShow
	timerVisibility.neverShow, timerVisibility.resourceConditionType = savedVisibility.neverShow, savedVisibility.resourceConditionType

	-- The options tab.
	local tablesBefore = #drv.tables
	local built = try("build the Bars tab", function()
		TRB.Functions.OptionsUi.CustomBars:ConstructPanel(desktop.CreateFrame("Frame"), classId, specId)
	end)
	local barsTable = drv.tables[tablesBefore + 1]
	check("the Bars tab lists both bars", built and barsTable ~= nil and #barsTable.rows == 2)
	if built and barsTable ~= nil then
		local addButton = drv.buttons[TRB.Localization["CustomBarsAdd"]]
		local menusBefore = #drv.menus
		try("click Add Bar", function() addButton.__scripts.OnClick(addButton) end)
		local menu = drv.menus[menusBefore + 1]
		---Every entry that does something, in menu order.
		local function Leaves(parent, into)
			for _, button in ipairs(parent.buttons) do
				if button.callback ~= nil then
					into[#into + 1] = button
				end
				Leaves(button, into)
			end
			return into
		end
		local leaves = menu ~= nil and Leaves(menu, {}) or {}
		local tracked = menu ~= nil and menu.buttons[1] or nil --[[@as table?]]
		local typed = menu ~= nil and menu.buttons[2] or nil --[[@as table?]]
		local typedProviders = CustomBars:GetTypedProviders()
		check("a buff can be named by spell ID only where the player's auras are never secret", #typedProviders == (TRB.Flavor.playerAuras and 2 or 1))
		check("Add Bar opens on where a bar's value comes from: the specialization's tracking, then a spell ID", menu ~= nil
			and #menu.buttons == 1 + #typedProviders
			and tracked ~= nil and typed ~= nil and tracked.label == TRB.Localization["CustomBarsAddGroupSnapshot"] and tracked.callback == nil
			and typed.label == TRB.Localization["CustomBarsAddGroupSpellId"]
			and typed.buttons[1] ~= nil and typed.buttons[1].label == TRB.Localization["CustomBarsAddSpellId"])
		local stackSpellMenu = nil
		for _, button in ipairs(tracked ~= nil and tracked.buttons or {}) do
			if button.label:sub(-13) == "Driver Stacks" then
				stackSpellMenu = button
			end
		end
		local iconSpell = TRB.Classes.SpellBase:New({
			id = 990040,
			duration = 5
		})
		iconSpell.name = "Driver Icon"
		iconSpell.icon = "|T12345:0|t"
		snapshots[iconSpell.id] = TRB.Classes.Snapshot:New(iconSpell)
		try("click Add Bar with an icon spell", function() addButton.__scripts.OnClick(addButton) end)
		local iconLabel = nil
		for _, button in ipairs(drv.menus[#drv.menus].buttons[1].buttons) do
			if button.label:sub(-11) == "Driver Icon" then
				iconLabel = button.label
			end
		end
		check("a spell is listed with its icon", iconLabel == "|T12345:0|t Driver Icon")
		snapshots[iconSpell.id] = nil
		check("then each spell, then what to track of it", stackSpellMenu ~= nil and stackSpellMenu.callback == nil and #stackSpellMenu.buttons == 1
			and stackSpellMenu.buttons[1].label == CustomBars:GetKindLabel("buffStacks")
			and #leaves == #CustomBars:GetSources(classId, specId) + #typedProviders)
		if #leaves > 0 then
			try("pick the first source", function() leaves[1].callback() end)
		end
		check("picking one adds a bar and lists it", #barsTable.rows == 3)

		local function RowOf(guid)
			for index, row in ipairs(barsTable.rows) do
				if row.cols[1].value == guid then
					return index
				end
			end
			return nil
		end
		-- A click on a bar in Preview Mode opens that bar's row.
		barsTable.sel = nil
		try("open the stack bar from its key", function() TRB.Functions.OptionsUi.CustomBars:OpenBar(classId, specId, stackKey) end)
		check("opening a bar by its key selects its row", barsTable.sel ~= nil and barsTable.sel == RowOf(stackGuid))
		-- The open bar's Tracks dropdown has the same tiers, with what it tracks now marked.
		local tracksMenu = drv.lastDropdownMenu
		local tracksRoot = drv.NewMenu()
		if tracksMenu ~= nil then
			try("open the Tracks dropdown", function() tracksMenu.generator(nil, tracksRoot) end)
		end
		local trackedGroup = tracksRoot.buttons[1]
		local toTimer, current = nil, nil
		for _, spellMenu in ipairs(trackedGroup ~= nil and trackedGroup.buttons or {}) do
			for _, kindRadio in ipairs(spellMenu.buttons) do
				if spellMenu.label:sub(-12) == "Driver Timer" then
					toTimer = kindRadio
				elseif kindRadio.isSelected ~= nil and kindRadio.isSelected() then
					current = spellMenu.label
				end
			end
		end
		check("the Tracks dropdown is tiered like Add Bar and marks what the bar tracks", tracksMenu ~= nil and tracksMenu.name:sub(-7) == "_Tracks"
			and #tracksRoot.buttons == 1 + #CustomBars:GetTypedProviders() and trackedGroup.label == TRB.Localization["CustomBarsAddGroupSnapshot"]
			and toTimer ~= nil and toTimer.label == CustomBars:GetKindLabel("buffTime") and current ~= nil and current:sub(-13) == "Driver Stacks")
		if toTimer ~= nil then
			try("pick another source from the Tracks dropdown", function() toTimer.callback() end)
			check("picking from it changes what the bar tracks", spec.customBars.bars[stackGuid].source.kind == "buffTime"
				and spec.customBars.bars[stackGuid].source.spellId == timerSpell.id)
			CustomBars:SetSource(spec, classId, specId, spec.customBars.bars[stackGuid], stackSource)
		end
		local timerRow = RowOf(timerGuid)
		check("the table names what each bar tracks and where that comes from", timerRow ~= nil
			and barsTable.rows[timerRow].cols[3].value == CustomBars:GetSourceLabel(classId, specId, timerSource)
			and CustomBars:GetSourceLabel(classId, specId, timerSource) == string.format(TRB.Localization["CustomBarsSourceViaFormat"], "Driver Timer",
				CustomBars:GetKindLabel("buffTime"), TRB.Localization["CustomBarsProviderShortSnapshot"])
			and CustomBars:GetSourceLabel(classId, specId, { kind = "cooldownTime", spellId = 990030, spellName = "Driver Typed", provider = "spell" })
				:find(TRB.Localization["CustomBarsProviderShortSpellId"], 1, true) ~= nil)
		if timerRow ~= nil then
			try("open the timer bar", function() barsTable.events.OnClick(nil, nil, barsTable.rows, nil, timerRow, timerRow, 2, barsTable, "LeftButton") end)
			try("delete the timer bar", function() barsTable.events.OnClick(nil, nil, barsTable.rows, nil, timerRow, timerRow, 4, barsTable, "LeftButton") end)
		end
		check("deleting a bar removes its row, definition, and settings", #barsTable.rows == 2 and definitions:Get(timerKey) == nil
			and spec.customBars.bars[timerGuid] == nil and spec.bars[timerKey] == nil and spec.colors.bars[timerKey] == nil
			and spec.displayBar[timerKey] == nil and spec.textures[timerKey .. "Bar"] == nil and #BoundText(anchorName) == 0)
		check("and its bar", barGroups[timerKey] == nil)
	end

	-- A live Druid's form draws another specialization's bars: its custom bars, and the text bound to them.
	if isLiveDruid then
		local FERAL = 2
		local feral = TRB.Data.settings.druid.feral
		local function RecomposeFeral()
			TRB.Functions.Character:FillSpecializationCacheSettings("druid", "feral")
		end
		local function RuntimeByKey()
			local byKey = {}
			for _, runtimeEntry in ipairs(CustomBars:GetRuntime()) do
				byKey[runtimeEntry.key] = runtimeEntry
			end
			return byKey
		end
		local sharedGuid = CustomBars:Add(feral, classId, FERAL, timerSource)
		-- Nothing the character tracks has this spell.
		local lackingGuid = CustomBars:Add(feral, classId, FERAL, { kind = "buffTime", spellId = 990098, spellName = "Driver Feral Only" })
		local sharedKey, lackingKey = CustomBars:GetBarKey(sharedGuid), CustomBars:GetBarKey(lackingGuid)
		local sharedAnchor = CustomBars:GetAnchorName(sharedKey)
		local BORDER = "FF0A0B0C"
		feral.colors.bars[sharedKey].border = BORDER
		feral.bars[sharedKey].width = 123
		try("recompose Feral", RecomposeFeral)
		try("render in Moonkin Form", function() CustomBars:Render() end)
		check("another specialization's bars aren't drawn in the character's own form", barGroups[sharedKey] == nil and barGroups[stackKey] ~= nil
			and FrameIndexOf(sharedAnchor) == nil)

		local borders = {}
		local setBorderColor = BarNode.SetBorderColor
		BarNode.SetBorderColor = function(self, color, ...)
			borders[self] = color
			return setBorderColor(self, color, ...)
		end
		try("shift to Cat Form", function() SetForm(1) end)
		try("render in Cat Form", function() CustomBars:Render() end)
		barGroups = TRB.Frames.barGroups
		local byKey = RuntimeByKey()
		check("a form that draws another specialization's bars draws its custom bars, not the character's own", CustomBars:IsDisplayedSpec(classId, FERAL)
			and byKey[sharedKey] ~= nil and byKey[lackingKey] ~= nil and byKey[stackKey] == nil
			and barGroups[sharedKey] ~= nil and barGroups[lackingKey] ~= nil and barGroups[stackKey] == nil)
		if byKey[sharedKey] ~= nil and byKey[lackingKey] ~= nil and barGroups[sharedKey] ~= nil and barGroups[lackingKey] ~= nil then
			local ownSettings = TRB.Data.specCache[character.compositeKey].settings
			check("with that specialization's layout and colors", barGroups.layoutSettings.bars[sharedKey].width == 123
				and borders[barGroups[sharedKey].nodes[1]] == BORDER)
			-- Edit Mode, Preview Mode, and the character's own options lay out and color with the character's settings.
			try("lay out and color with the character's settings", function()
				TRB.Functions.Bar:ApplyBarGroupsLayout(ownSettings, barGroups)
				TRB.Functions.Bar:ApplyBarGroupsAppearance(ownSettings, barGroups)
			end)
			check("a pass given the character's settings leaves them", barGroups.layoutSettings.bars[sharedKey] ~= nil
				and barGroups.layoutSettings.bars[sharedKey].width == 123 and borders[barGroups[sharedKey].nodes[1]] == BORDER)

			-- Preview Mode places the character's own bars.
			try("turn Preview Mode on", function() TRB.Functions.Preview:SetActive(true) end)
			try("render in Preview Mode", function() CustomBars:Render() end)
			local inPreview = RuntimeByKey()
			check("Preview Mode shows the character's own custom bars in any form", inPreview[stackKey] ~= nil and inPreview[sharedKey] == nil
				and barGroups[stackKey] ~= nil and barGroups[sharedKey] == nil and FrameIndexOf(sharedAnchor) == nil)
			try("turn Preview Mode off", function() TRB.Functions.Preview:SetActive(false) end)
			try("render after Preview Mode", function() CustomBars:Render() end)
			byKey = RuntimeByKey()
			check("and the form's return when it ends, where their specialization puts them", byKey[sharedKey] ~= nil and byKey[stackKey] == nil
				and barGroups[sharedKey] ~= nil and barGroups[stackKey] == nil and barGroups.layoutSettings.bars[sharedKey] ~= nil
				and barGroups.layoutSettings.bars[sharedKey].width == 123 and borders[barGroups[sharedKey].nodes[1]] == BORDER
				and FrameIndexOf(sharedAnchor) ~= nil)
		end
		BarNode.SetBorderColor = setBorderColor
		if byKey[sharedKey] ~= nil and byKey[lackingKey] ~= nil and barGroups[sharedKey] ~= nil and barGroups[lackingKey] ~= nil then
			timerBuff:InitializeCustom(10)
			try("render a running timer in Cat Form", function() CustomBars:Render() end)
			check("one tracking something the character has runs", byKey[sharedKey].active and Shows(EntryFor(barGroups[sharedKey])))
			check("one tracking something the character lacks never does anything", not byKey[lackingKey].active
				and not Shows(EntryFor(barGroups[lackingKey])))
			feral.displayBar[sharedKey].neverShow = true
			try("recompose Feral with Never Show", RecomposeFeral)
			check("its visibility is that specialization's", not Shows(EntryFor(barGroups[sharedKey])))
			feral.displayBar[sharedKey].neverShow = false
			try("recompose Feral without it", RecomposeFeral)

			check("the text bound to it is drawn without joining the character's own list", FrameIndexOf(sharedAnchor) ~= nil
				and #BoundText(sharedAnchor) == 0)
			try("draw its text", function() DrawText(barGroups[sharedKey]) end)
			local sharedTime = TRB.Data.lookup["$" .. sharedKey .. "Time"]
			local shown = RenderedText(sharedAnchor)
			check("and shows the bar's time", sharedTime ~= nil and sharedTime ~= "" and type(shown) == "string" and shown:find(sharedTime, 1, true) ~= nil)
			try("recompose the character's settings", function()
				TRB.Functions.Character:FillSpecializationCacheSettings(character.className, character.specName)
			end)
			check("recomposing the character's settings keeps that text drawn", FrameIndexOf(sharedAnchor) ~= nil)
			local ownEntries = #spec.displayText.barText
			table.insert(spec.displayText.barText, TRB.Functions.Settings:LoadDefaultOtherBarTextSettings("UIParent", "Driver Own", "$haste", "CENTER", 12))
			try("rebuild the text frames after adding the character's own text", function() BarText:CreateBarTextFrames() end)
			check("the character's own new text is drawn ahead of it", FrameIndexOf("UIParent") ~= nil and FrameIndexOf(sharedAnchor) ~= nil
				and FrameIndexOf("UIParent") < FrameIndexOf(sharedAnchor))
			table.remove(spec.displayText.barText, ownEntries + 1)

			-- Preview Mode passes the character's own specialization with the bar it was clicked on.
			local opened = nil
			local optionsFrame = TRB.Options.OptionsFrame
			local selectCategory = optionsFrame.SelectCategory
			optionsFrame.SelectCategory = function(_, navKey) opened = navKey end
			try("open its options from Preview Mode", function() TRB.Functions.OptionsUi.Tabs:OpenBarTab(classId, specId, sharedKey) end)
			optionsFrame.SelectCategory = selectCategory
			check("a click on it in Preview Mode opens its own specialization's options", opened == "druid_feral")

			CustomBars:Delete(feral, classId, FERAL, lackingGuid)
			try("recompose Feral after deleting a bar", RecomposeFeral)
			try("render after deleting it", function() CustomBars:Render() end)
			check("deleting one of them while it shows drops its bar", barGroups[lackingKey] == nil and barGroups[sharedKey] ~= nil)
		end

		try("shift back to Moonkin Form", function() SetForm(31) end)
		try("render back in Moonkin Form", function() CustomBars:Render() end)
		barGroups = TRB.Frames.barGroups
		byKey = RuntimeByKey()
		check("back in its own form, the character's bars return and the other specialization's leave", byKey[stackKey] ~= nil and byKey[sharedKey] == nil
			and barGroups[stackKey] ~= nil and barGroups[sharedKey] == nil and FrameIndexOf(sharedAnchor) == nil)
		for guid in pairs(feral.customBars.bars) do
			CustomBars:Delete(feral, classId, FERAL, guid)
		end
		try("recompose Feral with no custom bars", RecomposeFeral)
		timerBuff.endTime = desktop.GetTime() - 1

		-- Custom bars have their own visibility, so a live Druid's indicators resolve with the resource bar set to Never Show.
		local Color = TRB.Functions.Color
		local isIndicatorPassCurrent, resolves = Color.IsIndicatorPassCurrent, 0
		Color.IsIndicatorPassCurrent = function(...)
			resolves = resolves + 1
			return isIndicatorPassCurrent(...)
		end
		local function ResolvesOnUpdate()
			resolves = 0
			local transition = TRB.Functions.Bar.IsRenderTransitionActive
			TRB.Functions.Bar.IsRenderTransitionActive = function() return false end
			try("run the Druid's update", function() triggerUpdates() end)
			TRB.Functions.Bar.IsRenderTransitionActive = transition
			return resolves > 0
		end
		-- The update reads the composed visibility, which a Use Global bar takes from the global settings.
		local primaryVisibility = TRB.Data.specCache[character.compositeKey].settings.displayBar.primary
		local shownResolves = ResolvesOnUpdate()
		local neverShow = primaryVisibility.neverShow
		primaryVisibility.neverShow = true
		local hiddenResolves = ResolvesOnUpdate()
		primaryVisibility.neverShow = neverShow
		Color.IsIndicatorPassCurrent = isIndicatorPassCurrent
		check("a Druid's indicators resolve with the resource bar shown and set to Never Show", shownResolves and hiddenResolves)
	end

	-- Color Indicators: a displayed custom bar is a target, painted over its own colors while a row is met.
	do
		local Color = TRB.Functions.Color
		local Glow = TRB.Functions.Glow
		local BarGroup = TRB.Classes.BarGroup
		local ROW_COLOR = "FF112233"
		-- Charges a class module counts by hand, as Prayer of Mending's are.
		local countedSpell = TRB.Classes.SpellBase:New({
			id = 990040,
			duration = 30
		})
		countedSpell.name = "Driver Indicated Charges"
		snapshots[countedSpell.id] = TRB.Classes.Snapshot:New(countedSpell)
		local countedCooldown = snapshots[countedSpell.id].cooldown
		countedCooldown:InitializeManualCharges(2, 2)
		local countedSource = FindSource("charges", countedSpell.id)
		check("hand-counted charges are offered for the indicated bar", countedSource ~= nil)
		local paintedGuid = CustomBars:Add(spec, classId, specId, timerSource)
		local countedGuid = countedSource ~= nil and CustomBars:Add(spec, classId, specId, countedSource) or nil
		local paintedKey = CustomBars:GetBarKey(paintedGuid)
		local countedKey = countedGuid ~= nil and CustomBars:GetBarKey(countedGuid) or nil
		try("lay out the indicated bars", Relayout)
		barGroups = TRB.Frames.barGroups
		try("render the indicated bars", function() CustomBars:Render() end)
		local userBars = TRB.Data.resolvedIndicators.userBars
		local paintedGroup = barGroups[paintedKey]
		local countedGroup = countedKey ~= nil and barGroups[countedKey] or nil
		check("each displayed custom bar is a Color Indicator target, and no other key is", userBars[paintedKey] ~= nil
			and countedKey ~= nil and userBars[countedKey] ~= nil and userBars.primary == nil and Color:GetResolvedIndicators("primary") == nil)

		local targetDefs = TRB.Functions.OptionsUi.Indicators:BuildBarTargetDefs(spec, classId, specId, { { key = "driverOwnBar", label = "Own" } })
		local paintedDef, paintedIndex = nil, nil
		for index, barDef in ipairs(targetDefs) do
			if barDef.key == paintedKey then
				paintedDef, paintedIndex = barDef, index
			end
		end
		check("the target menus list it by name under Custom Bars, after the spec's own and the shared bars, with no gradient on its fill", paintedDef ~= nil
			and paintedDef.label == spec.customBars.bars[paintedGuid].name and paintedDef.group == "customBars" and targetDefs[1].group == nil
			and paintedDef.elements == nil and paintedDef.gradientExcluded.bar == true
			and paintedDef.gradientExcluded.border == nil and targetDefs[1].key == "driverOwnBar" and paintedIndex > 2)
		check("settings with no custom bars list only the shared bars", #TRB.Functions.OptionsUi.Indicators:BuildBarTargetDefs({}, classId, specId, {})
			== #targetDefs - 1 - #CustomBars:GetOrdered(spec))

		if paintedGroup ~= nil and countedGroup ~= nil and countedKey ~= nil then
			local fills, borders, backgrounds, glowed = {}, {}, {}, {}
			local rechargeFill = nil
			local setColor, setBorder, setBackground = BarNode.SetColor, BarNode.SetBorderColor, BarNode.SetBackgroundColorFromString
			local setRechargeAppearance, applyGlow = BarGroup.SetChargeRechargeAppearance, Glow.ApplyIndicatorGlow
			BarNode.SetColor = function(self, color, ...)
				fills[self] = color
				return setColor(self, color, ...)
			end
			BarNode.SetBorderColor = function(self, color, ...)
				borders[self] = color
				return setBorder(self, color, ...)
			end
			BarNode.SetBackgroundColorFromString = function(self, color, ...)
				backgrounds[self] = color
				return setBackground(self, color, ...)
			end
			BarGroup.SetChargeRechargeAppearance = function(self, texture, colorEntries)
				if self == countedGroup and colorEntries ~= nil then
					rechargeFill = colorEntries[1]
				end
				return setRechargeAppearance(self, texture, colorEntries)
			end
			Glow.ApplyIndicatorGlow = function(self, node, barKey)
				glowed[barKey] = (glowed[barKey] or 0) + 1
				return applyGlow(self, node, barKey)
			end

			local row = { color = ROW_COLOR, color2 = ROW_COLOR, gradientDirection = "disabled", enabled = true, targets = {
				[paintedKey] = { bar = true, border = true, background = true },
				[countedKey] = { bar = true },
			} }
			local shared = { nodeOrder = { "driverRow" }, gradientOrder = {}, indicatorColors = { driverRow = row } }
			---What the spec's update does each tick, with the row met or not.
			local function Resolve(met)
				try("resolve the Color Indicators", function() Color:ApplyIndicatorColors(shared, { driverRow = met }, nil) end)
			end
			local function Render(label)
				try(label, function() CustomBars:Render() end)
			end
			local own, ownCounted = spec.colors.bars[paintedKey], spec.colors.bars[countedKey]
			local paintedNode = paintedGroup.nodes[1]
			local firstCharge, secondCharge = countedGroup.nodes[1], countedGroup.nodes[2]

			timerBuff:InitializeCustom(10)
			Render("render before any row is met")
			check("with no row met, the bars are left alone", glowed[paintedKey] == nil and glowed[countedKey] == nil)
			Resolve(true)
			Render("render a met row")
			check("a met row paints the fill, border, and background it targets", fills[paintedNode] == ROW_COLOR and borders[paintedNode] == ROW_COLOR
				and backgrounds[paintedNode] == ROW_COLOR)
			check("on a segmented bar it paints every node, and only the element it targets", firstCharge ~= nil and secondCharge ~= nil
				and fills[firstCharge] == ROW_COLOR and fills[secondCharge] == ROW_COLOR and borders[firstCharge] == ownCounted.border.color
				and backgrounds[secondCharge] == ownCounted.background.color)
			countedCooldown.manualCharges = 1
			countedCooldown.manualCooldownDuration = 30
			countedCooldown.manualCooldownExpires = desktop.GetTime() + 12
			Resolve(true)
			Render("render a recharging charge under a met row")
			check("and the recharging charge's fill", rechargeFill ~= nil and rechargeFill.color == ROW_COLOR)

			Resolve(false)
			Render("render an unmet row")
			check("an unmet row gives every element its own color back", fills[paintedNode] == own.bar.color and borders[paintedNode] == own.border.color
				and backgrounds[paintedNode] == own.background.color and fills[firstCharge] == ownCounted.bar.color
				and rechargeFill ~= nil and rechargeFill.color == ownCounted.bar.color)
			local settled = (glowed[paintedKey] or 0) + (glowed[countedKey] or 0)
			Resolve(false)
			Render("render with nothing targeting them")
			Render("and again")
			check("then a bar no row targets isn't painted again", (glowed[paintedKey] or 0) + (glowed[countedKey] or 0) == settled)
			wipe(borders)
			-- A layout alone keeps each bar's running record, where a rebuilt settings table starts a new one.
			try("lay the idle bars out again", function() TRB.Functions.Bar:ApplyBarGroupsLayout(CustomBars:GetDisplayedSettings(), barGroups) end)
			Render("render after a layout")
			check("until a layout, which has each painted once more", borders[paintedNode] == own.border.color and borders[firstCharge] == ownCounted.border.color)
			wipe(borders)
			Render("render after that")
			check("and then left alone again", borders[paintedNode] == nil and borders[firstCharge] == nil)

			-- A gradient row's color follows the resource, so its bar is painted on every tick while it is met.
			local gradientShared = { nodeOrder = {}, gradientOrder = { "driverGradient" }, indicatorColors = { driverGradient = { color = ROW_COLOR,
				enabled = true, isGradient = true, targets = { [paintedKey] = { border = true } } } } }
			local setCurve, curves = BarNode.SetBorderColorCurve, 0
			BarNode.SetBorderColorCurve = function(self, ...)
				curves = curves + (self == paintedNode and 1 or 0)
				return setCurve(self, ...)
			end
			TRB.Data.resource = TRB.Data.resource or desktop.Enum.PowerType.Mana
			try("resolve a gradient row", function() Color:ApplyIndicatorColors(gradientShared, { driverGradient = true }, nil) end)
			Render("render a met gradient row")
			Render("and again")
			BarNode.SetBorderColorCurve = setCurve
			check("a met gradient row paints its bar on every tick", curves == 2)
			Resolve(false)
			Render("render after the gradient row ends")
			check("and the bar's own border comes back after it", borders[paintedNode] == own.border.color)

			row.targets[paintedKey] = { glows = { driverGlow = true } }
			Resolve(true)
			Render("render a row with a Border Glow")
			local claimed = Color:GetResolvedGlow(paintedKey)
			check("a row's Border Glows reach the bar's node, with the row's color", (glowed[paintedKey] or 0) > 0 and claimed ~= nil
				and claimed.color == ROW_COLOR and claimed.glows.driverGlow == true and fills[paintedNode] == own.bar.color)
			Resolve(false)
			Render("render after the glow's row ends")

			-- A met row reads no default colors, which are a fresh table per call, since the bar's data holds them all.
			local Settings = TRB.Functions.Settings
			local defaultColors, defaultReads = Settings.DefaultCustomBarColors, 0
			Settings.DefaultCustomBarColors = function(...)
				defaultReads = defaultReads + 1
				return defaultColors(...)
			end
			row.targets[paintedKey] = { bar = true }
			Resolve(true)
			Render("render a met row reading the bar's own colors")
			Settings.DefaultCustomBarColors = defaultColors
			check("a met row builds no default colors on a bar whose data holds them", defaultReads == 0)

			-- An aura bar's fill is drawn by the aura engine, which re-reads the new color in the same frame.
			local AuraEngine = TRB.Functions.AuraEngine
			local reattach, reattached = AuraEngine.Reattach, {}
			rawset(AuraEngine, "Reattach", function(_, node) reattached[node] = true end)
			paintedNode.engineDriven = true
			Resolve(true)
			Render("render a met row on an engine-filled bar")
			paintedNode.engineDriven = nil
			AuraEngine.Reattach = reattach
			check("painting an engine-filled bar's fill hands the new color to the aura engine", reattached[paintedNode] == true)
			Resolve(false)
			Render("render after the fill's row ends")

			-- An End Cap that follows the border takes the border's color back once the row on it ends.
			own.endCap.enabled = true
			own.endCap.useBorderColor = true
			try("apply the indicated bar's End Cap", function() TRB.Functions.Bar:ApplyBarGroupsAppearance(Relayout(), TRB.Frames.barGroups) end)
			barGroups = TRB.Frames.barGroups
			local cappedNode = barGroups[paintedKey] ~= nil and barGroups[paintedKey].nodes[1] or nil
			local capSlot = cappedNode ~= nil and cappedNode.overlaySlots.endCap or nil
			local OverlaySlot = TRB.Classes.OverlaySlot
			local setCap, capColors = OverlaySlot.SetEndCapColor, {}
			OverlaySlot.SetEndCapColor = function(self, color, ...)
				capColors[self] = color
				return setCap(self, color, ...)
			end
			row.targets[paintedKey] = { endCap = true }
			Resolve(true)
			Render("render a met row on a border-following End Cap")
			local capWhileMet = capSlot ~= nil and capColors[capSlot] or nil
			Resolve(false)
			Render("render after the End Cap's row ends")
			Render("and again")
			OverlaySlot.SetEndCapColor = setCap
			check("a border-following End Cap takes the row's color, then the border's back once the row ends", capSlot ~= nil
				and capWhileMet == ROW_COLOR and capColors[capSlot] == own.border.color)
			own.endCap.enabled = false
			own.endCap.useBorderColor = false
			try("take the indicated bar's End Cap off", function() TRB.Functions.Bar:ApplyBarGroupsAppearance(Relayout(), TRB.Frames.barGroups) end)
			barGroups = TRB.Frames.barGroups

			-- A deleted bar leaves no row pointing at it.
			if type(spec.colors.shared) == "table" and type(spec.colors.shared.indicatorColors) == "table" then
				spec.colors.shared.indicatorColors.driverRow = row
				CustomBars:Delete(spec, classId, specId, paintedGuid)
				check("deleting a bar takes it out of every row's targets, and leaves the other bars'", row.targets[paintedKey] == nil
					and row.targets[countedKey] ~= nil)
				spec.colors.shared.indicatorColors.driverRow = nil
				try("lay out without the deleted bar", Relayout)
				Render("render without the deleted bar")
				check("and it stops being a target", userBars[paintedKey] == nil and userBars[countedKey] ~= nil)
			end

			BarNode.SetColor, BarNode.SetBorderColor, BarNode.SetBackgroundColorFromString = setColor, setBorder, setBackground
			BarGroup.SetChargeRechargeAppearance, Glow.ApplyIndicatorGlow = setRechargeAppearance, applyGlow
		end
		if countedGuid ~= nil then
			CustomBars:Delete(spec, classId, specId, countedGuid)
		end
		timerBuff.endTime = desktop.GetTime() - 1
		snapshots[countedSpell.id] = nil
	end

	-- Clean up, so nothing custom is left for a later check.
	for guid in pairs(spec.customBars.bars) do
		CustomBars:Delete(spec, classId, specId, guid)
	end
	try("lay out with no custom bars", Relayout)
	local leftover = false
	for key in pairs(barGroups) do
		leftover = leftover or registry:IsUserBar(key)
	end
	check("deleting every bar leaves no group or definition", not leftover and #registry:GetUserBarKeys(classId, specId) == 0)

	print(string.format("DRIVER custom-bars: %d failures", errors))
end

return hooks
