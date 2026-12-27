-- Checks a bar that is drawn in the resource bar's place in a shapeshift form (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local CAT, BEAR, TRAVEL = 1, 5, 3
local hooks = {}
local world = { formId = nil, now = 5000, sounds = 0, usable = true }

function hooks.afterInstall(ctx)
	-- On Mainline, Restoration, whose resource is Mana as well.
	local isLiveDruid = ctx.classId == 11 and not ctx.tocRel:find("^Flavors/")
	parity.Install(ctx, { spec = isLiveDruid and 4 or 1, holdDeferredSetup = true })
	local costs = {}
	for _, powerType in pairs(desktop.Enum.PowerType) do
		costs[#costs + 1] = { type = powerType, cost = 30, minCost = 30 }
	end
	-- Files alias these at load, so they are replaced before any file loads.
	desktop.GetShapeshiftFormID = function() return world.formId end
	desktop.GetTime = function() return world.now end
	desktop.C_Spell.IsSpellUsable = function() return world.usable, not world.usable end
	desktop.C_Spell.GetSpellPowerCost = function() return costs end
	desktop.IsPlayerSpell = function() return true end
	desktop.PlaySoundFile = function() world.sounds = world.sounds + 1 end
end

-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
	ctx.TRB.Classes.SpellBase.IsKnown = function() return true end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
	end
	local function same(label, value, expected)
		check(label, value == expected, tostring(value) .. " instead of " .. tostring(expected))
	end
	if ctx.classId ~= 11 then
		check("Only Druids have bars to try this on", true)
		return
	end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end

	local Bar, BarText, Threshold = TRB.Functions.Bar, TRB.Functions.BarText, TRB.Functions.Threshold
	local PowerType = desktop.Enum.PowerType
	local powers = { [PowerType.Mana] = 640, [PowerType.Energy] = 55, [PowerType.Rage] = 35, [PowerType.ComboPoints] = 2 }
	local maximums = { [PowerType.Mana] = 1000, [PowerType.Energy] = 100, [PowerType.Rage] = 100, [PowerType.ComboPoints] = 5 }
	desktop.UnitPower = function(_, powerType) return powers[powerType] or 0 end
	desktop.UnitPowerMax = function(_, powerType) return maximums[powerType] or 100 end
	for _, token in ipairs({ "MANA", "ENERGY", "RAGE", "COMBO_POINTS" }) do
		stubs.fireEventWith("UNIT_POWER_UPDATE", "player", token)
	end

	local compositeKey = TRB.Data.character.compositeKey
	local settings = TRB.Data.specCache[compositeKey].settings
	local descriptor = assert(TRB.Functions.Character:GetActiveSpecDescriptor())
	local barGroups = TRB.Frames.barGroups
	local primary = barGroups.primary
	local place = primary:GetNode(1)
	local energy, rage = settings.bars.energy, settings.bars.rage
	settings.bar.width, settings.bar.height, settings.bar.border, settings.bar.fillDirection = 300, 30, 2, "leftRight"
	energy.width, energy.height, energy.border, energy.fillDirection = 200, 16, 1, "rightLeft"
	rage.width, rage.height, rage.border, rage.fillDirection = 250, 24, 3, "leftRight"
	for _, bar in ipairs({ energy, rage }) do
		bar.anchor.matchWidth, bar.anchor.matchHeight = false, false
	end
	for _, entry in pairs(settings.displayBar) do
		if type(entry) == "table" then
			entry.alwaysShow, entry.smooth = true, false
		end
	end
	settings.colors.bar.base.color = "FF110000"
	settings.colors.bars.energy.bar.color, settings.colors.bars.rage.bar.color = "FF220000", "FF330000"
	for _, entry in pairs(settings.thresholds.thresholdDictionary) do
		entry.enabled = true
	end
	Threshold:RedrawThresholdLines()

	-- What the stubs don't keep: a frame's fill color and alpha, and what a container hangs on.
	local color, alpha, anchoredTo = nil, 1, {}
	place.frame.SetStatusBarColor = function(_, r) color = math.floor(r * 255 + 0.5) end
	place.frame.SetAlpha = function(_, value) alpha = value end
	for barKey, group in pairs(barGroups) do
		if type(group) == "table" and group.containerFrame ~= nil then
			group.containerFrame.SetPoint = function(_, _, relativeTo) anchoredTo[barKey] = relativeTo end
		end
	end
	-- Nor do they move a frame down to its new parent's level.
	for _, textFrame in ipairs(TRB.Frames.textFrames) do
		local SetParent = textFrame.SetParent
		textFrame.SetParent = function(self, parent)
			self:SetFrameLevel(1)
			return SetParent(self, parent)
		end
	end
	local overlays = 0
	local UpdateCastingResourceOverlay = Bar.UpdateCastingResourceOverlay
	function Bar:UpdateCastingResourceOverlay(node, ...)
		overlays = overlays + (node == place and 1 or 0)
		return UpdateCastingResourceOverlay(self, node, ...)
	end
	local layouts = 0
	local ApplyBarGroupsLayout = Bar.ApplyBarGroupsLayout
	function Bar:ApplyBarGroupsLayout(...)
		layouts = layouts + 1
		return ApplyBarGroupsLayout(self, ...)
	end

	-- What a class whose bars take the resource bar's place does on a new form, as Mainline's Druid does.
	if TRB.Flavor.id ~= "mainline" then
		TRB.Functions.Forms:OnChange(function()
			TRB.Functions.BarVisibility:MarkDirty()
			TRB.Data.lookupDirty = true
			if Bar:SwitchPlace() then
				TRB.Functions.Class:TriggerResourceBarUpdates()
			end
		end)
	end
	local function Tick()
		world.now = world.now + 0.05
		TRB.Functions.Class:TriggerResourceBarUpdates()
	end
	local function Shift(formId)
		world.formId = formId
		stubs.fireEventWith("UPDATE_SHAPESHIFT_FORM")
		Tick()
	end
	---Changes a setting as the options do.
	local function Edit(change)
		change()
		Bar:SwitchPlace(true)
		Threshold:RefreshThresholdAudio()
		TRB.Functions.BarVisibility:MarkDirty()
		Tick()
	end
	---Whether a Bar Text Area on a bar is drawn on a node, above the threshold lines.
	local function HasTextOn(anchorKey, node)
		for i, entry in ipairs(settings.displayText.barText) do
			local textFrame = TRB.Frames.textFrames[i]
			if entry.enabled and entry.position.relativeToFrame == anchorKey and textFrame:GetParent() == node:GetFrame() and textFrame.font:IsShown() then
				return textFrame:GetFrameLevel() == TRB.Data.constants.frameLevels.barText
			end
		end
		return false
	end
	---How many Bar Text Areas on bars that don't show are shown all the same.
	local function StrayTexts()
		local stray = {}
		for i, entry in ipairs(settings.displayText.barText) do
			local _, _, isAnchorVisible = BarText:GetAnchorFrame(entry.position.relativeToFrame)
			if entry.enabled and not isAnchorVisible and TRB.Frames.textFrames[i]:IsShown() then
				stray[#stray + 1] = entry.position.relativeToFrame
			end
		end
		return table.concat(stray, " ")
	end
	---What the place shows: its size, border, fill direction, value, range, and fill color.
	local function Place()
		return string.format("%dx%d %d %s %d/%d %02x", place.width, place.height, place.border, place.fillDirection, place.frame:GetValue(), place.rangeMax or -1, color or 0)
	end
	local function ShownLines(node)
		local count = 0
		for _, frame in ipairs(node:GetThresholds()) do
			if frame.trbShown then
				count = count + 1
			end
		end
		return count
	end
	local MANA_BAR, ENERGY_BAR, RAGE_BAR = "300x30 2 leftRight 640/1000 11", "200x16 1 rightLeft 55/100 22", "250x24 3 leftRight 35/100 33"

	-- A class that declares nothing, and one whose bars all have a place of their own.
	Shift(CAT)
	local before = layouts
	Shift(BEAR)
	local ownRage = barGroups.rage:GetNode(1)
	local rageLines = ShownLines(ownRage)
	Shift(nil)
	powers[PowerType.Rage] = 47
	stubs.fireEventWith("UNIT_POWER_UPDATE", "player", "RAGE")
	Tick()
	if TRB.Flavor.id == "mainline" then
		same("A bar that its form hides isn't drawn", ownRage.frame:GetValue(), 35)
	else
		same("A bar that its form hides stays current", ownRage.frame:GetValue(), 47)
	end
	Shift(BEAR)
	same("and shows the right value as soon as it is back", ownRage.frame:GetValue(), 47)
	powers[PowerType.Rage] = 35
	stubs.fireEventWith("UNIT_POWER_UPDATE", "player", "RAGE")
	Shift(nil)
	check("Without a bar in place, a new form lays nothing out", layouts == before and barGroups.standIn == nil)
	descriptor.inPlaceBars = { cat = "energy", bear = "rage" }
	before = layouts
	Shift(CAT)
	check("Nor does it while no bar has the setting on", barGroups.standIn == nil and energy.inPlace ~= true and barGroups.energy.isVisible)
	local energyLines = ShownLines(barGroups.energy:GetNode(1))
	-- The first pass after the declaration dresses the place once, for the bar it already has.
	Shift(nil)
	before = layouts
	Shift(CAT)
	Shift(nil)
	check("And the resource bar keeps its place", layouts == before, layouts - before)
	if TRB.Flavor.id == "mainline" then
		powers[PowerType.Energy], powers[PowerType.Mana] = 42, 610
		Shift(CAT)
		same("A power that moved without an event is read with the form", barGroups.energy:GetNode(1).frame:GetValue(), 42)
		Shift(nil)
		same("and so is the resource bar's own", place.frame:GetValue(), 610)
		powers[PowerType.Energy], powers[PowerType.Mana] = 55, 640
		Shift(CAT)
		Shift(nil)
	end

	Edit(function() energy.inPlace, rage.inPlace = true, true end)
	same("The resource bar has its place in its own form", Place(), MANA_BAR)
	check("and the others aren't drawn", barGroups.standIn == nil and not barGroups.energy.isVisible and not barGroups.rage.isVisible)
	local _, height = TRB.Functions.EditMode:CalculateWrapperLayout(settings, false, "primary")
	Edit(function() settings.displayBar.energy.neverShow, settings.displayBar.rage.neverShow = true, true end)
	local _, without = TRB.Functions.EditMode:CalculateWrapperLayout(settings, false, "primary")
	same("nor do they take any room", height, without)
	Edit(function() settings.displayBar.energy.neverShow, settings.displayBar.rage.neverShow = false, false end)
	local ownLines = ShownLines(place)

	before = layouts
	Shift(CAT)
	same("Cat Form brings Energy into the place", Place(), ENERGY_BAR)
	check("with one layout", layouts == before + 1, layouts - before)
	check("The place shows and Energy's own frames don't", primary.isVisible and not barGroups.energy.isVisible and not barGroups.rage.isVisible)
	same("The place's frame has Energy's width", primary.containerFrame:GetWidth(), 200)
	check("Energy's lines are on the place", energyLines > 0 and ShownLines(place) == energyLines, ShownLines(place) .. " of " .. energyLines)
	local frame, _, isVisible = BarText:GetAnchorFrame("EnergyBar")
	check("Text on the Energy bar is on the place", frame == place:GetFrame() and isVisible)
	frame, _, isVisible = BarText:GetAnchorFrame("Resource")
	check("and so is text on the resource bar", frame == place:GetFrame() and isVisible)
	---Whether text on an anchor turns with a bar's Fill Direction.
	local function TurnsWith(anchorKey, barKey)
		return BarText:IsEntryAnchoredToBarGroup({ position = { relativeToFrame = anchorKey } }, barKey, TRB.Data.character.classId, TRB.Data.character.specId)
	end
	check("Each still turns with its own bar", TurnsWith("EnergyBar", "energy") and not TurnsWith("EnergyBar", "primary")
		and TurnsWith("Resource", "primary") and not TurnsWith("Resource", "energy"))
	frame, _, isVisible = BarText:GetAnchorFrame("ManaBar")
	check("but not text on the Mana bar", frame == nil or not isVisible)
	check("Bar Text Areas follow", HasTextOn("EnergyBar", place) and not HasTextOn("ManaBar", place))
	same("and those on hidden bars hide, so that they are drawn once their bar shows", StrayTexts(), "")
	for i in ipairs(settings.displayText.barText) do
		BarText:RepositionBarTextEntry(i)
	end
	check("and stay above its lines when the options move one", HasTextOn("EnergyBar", place))
	local lineFrames = #place:GetThresholds()

	overlays = 0
	Tick()
	same("The resource's own casts show on it", overlays, 1)

	powers[PowerType.Energy] = 80
	stubs.fireEventWith("UNIT_POWER_UPDATE", "player", "ENERGY")
	Tick()
	same("The place follows Energy", place.frame:GetValue(), 80)
	powers[PowerType.Mana] = 700
	stubs.fireEventWith("UNIT_POWER_UPDATE", "player", "MANA")
	Tick()
	same("and not Mana", place.frame:GetValue(), 80)
	powers[PowerType.Mana], powers[PowerType.Energy] = 640, 55
	stubs.fireEventWith("UNIT_POWER_UPDATE", "player", "MANA")
	stubs.fireEventWith("UNIT_POWER_UPDATE", "player", "ENERGY")
	Tick()

	Shift(BEAR)
	same("Bear Form brings Rage into it", Place(), RAGE_BAR)
	same("with Rage's lines", ShownLines(place), rageLines)
	Shift(nil)
	same("The resource bar gets its place back", Place(), MANA_BAR)
	same("with its own lines alone", ShownLines(place), ownLines)
	frame, _, isVisible = BarText:GetAnchorFrame("EnergyBar")
	check("Text on the Energy bar is gone with it", (frame == nil or not isVisible) and not HasTextOn("EnergyBar", place))
	if TRB.Flavor.id == "mainline" then
		TRB.Data.character.isMounted = true
		Shift(TRAVEL)
		check("A shapeshift straight from a mount ends it at once, also without another bar in the place", TRB.Data.character.isMounted == false and Place() == MANA_BAR)
		Shift(nil)
	end
	Shift(CAT)
	Shift(BEAR)
	Shift(CAT)
	same("Another visit makes no more line frames", #place:GetThresholds(), lineFrames)
	local linePoints = {}
	for _, line in ipairs(place:GetThresholds()) do
		line.SetPoint = function(_, _, _, _, x) linePoints[line] = x end
	end
	---Where the lines on the place are, and how high.
	local function LinePlaces()
		local places = {}
		for _, line in ipairs(place:GetThresholds()) do
			if line.trbShown then
				places[#places + 1] = string.format("%s:%s", tostring(linePoints[line]), line:GetHeight())
			end
		end
		return table.concat(places, " ")
	end
	Threshold:RedrawThresholdLines()
	Tick()
	local energyPlaces = LinePlaces()
	Shift(BEAR)
	local ragePlaces = LinePlaces()
	Shift(CAT)
	same("Energy's lines are where they belong again after Rage's", LinePlaces(), energyPlaces)
	check("which are other places", ragePlaces ~= energyPlaces and not ragePlaces:find("nil", 1, true), ragePlaces)
	TRB.Data.cache.thresholdLineCounts.primary = 2 -- as if the resource bar had lines of its own, but fewer
	TRB.Functions.Class:RecreateThresholds(settings, barGroups)
	TRB.Data.cache.thresholdLineCounts.primary = nil
	same("and a loading screen leaves them", #place:GetThresholds(), lineFrames)

	Shift(nil)
	Bar:PulsePrimaryBar(barGroups, { flashAlpha = 0, flashPeriod = 1 })
	local flashAlpha = alpha
	Shift(CAT)
	check("A flash of the resource bar ends with its form", flashAlpha < 1 and alpha == 1, flashAlpha .. " and " .. alpha)

	-- Settings of the bar in the place.
	Edit(function() energy.anchor.matchWidth = true end)
	same("Matching the width takes the resource bar's", Place(), "300x16 1 rightLeft 55/100 22")
	Edit(function() energy.anchor.matchHeight = true end)
	same("Matching the height too takes its border and fill direction along", Place(), "300x30 2 leftRight 55/100 22")
	local info = Threshold:GetCustomThresholdTargetInfo(settings, barGroups, "energy")
	check("for custom lines on it, too", info ~= nil and info.fillDirection == "leftRight" and info.border == 2)
	local matchedPlaces = LinePlaces()
	check("and for its own lines", matchedPlaces:find("^%d") ~= nil and matchedPlaces:find("-", 1, true) == nil, matchedPlaces)
	Edit(function() settings.bar.width = 280 end)
	same("and follows the resource bar's own edits", Place(), "280x30 2 leftRight 55/100 22")
	Edit(function() settings.bar.width, energy.anchor.matchWidth, energy.anchor.matchHeight = 300, false, false end)
	same("Unchecked, the bar has its own again", Place(), ENERGY_BAR)
	Edit(function() settings.displayBar.energy.smooth = true end)
	local isSmoothInCat = place.smooth
	Shift(nil)
	check("Smooth is each bar's own", isSmoothInCat == true and place.smooth == false)
	Shift(CAT)
	Edit(function() settings.displayBar.energy.smooth = false end)
	Edit(function() settings.displayBar.energy.neverShow = true end)
	check("Never Show on the bar hides the place in its form", not primary.isVisible and Bar:IsBarNeverShow(settings, "primary"))
	Shift(nil)
	check("but not in the resource bar's", primary.isVisible and not Bar:IsBarNeverShow(settings, "primary"))
	Edit(function() settings.displayBar.energy.neverShow, settings.displayBar.primary.neverShow = false, true end)
	check("Never Show on the resource bar hides it in its form", not primary.isVisible)
	Shift(CAT)
	check("but not the bar in its place", primary.isVisible and Place() == ENERGY_BAR, Place())
	Edit(function() settings.displayBar.primary.neverShow = false end)

	-- What hangs on it.
	Edit(function() settings.comboPoints.anchor.barKey = "energy" end)
	check("A bar anchored to the one in the place hangs on the place", anchoredTo.secondary == primary:GetAnchorFrame(), tostring(anchoredTo.secondary and anchoredTo.secondary:GetName()))
	Shift(nil)
	check("also in the other forms", anchoredTo.secondary == primary:GetAnchorFrame(), tostring(anchoredTo.secondary and anchoredTo.secondary:GetName()))
	same("A bar that matches it has the place's width", Bar:ResolveBarWidth(settings, "energy"), 300)
	same("and height", Bar:ResolveBarHeight(settings, "energy"), 30)
	Edit(function() settings.bar.anchor.barKey = "secondary" end)
	local forest = Bar:BuildAnchorForest(settings, barGroups)
	check("A resource bar that hangs on what hangs on the place is the root", forest.primary ~= nil and forest.secondary == nil)
	Edit(function() settings.bar.anchor.barKey = "screen" end)

	-- Room given up by form.
	local forms = assert(descriptor.forms)
	local hidden = settings.displayBar.secondary.hideConditions
	Edit(function() settings.comboPoints.anchor.barKey = "screen" end)
	local wrapper = TRB.Functions.EditMode:GetOrCreateWrapperFrame("secondary")
	local wrapperShown = true
	wrapper.Show = function() wrapperShown = true end
	wrapper.Hide = function() wrapperShown = false end
	wipe(hidden)
	hidden.isDruidHumanoidForm = true
	forms.freesSpace = { mana = true }
	Bar:RefreshWrapperPositioning()
	check("A bar its form hides keeps its room", Bar:IsBarVisibleForLayout(settings, "secondary") and wrapperShown)
	forms.freesSpace = { secondary = true }
	Bar:RefreshWrapperPositioning()
	check("unless the class says it gives it up", not Bar:IsBarVisibleForLayout(settings, "secondary") and not wrapperShown)
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	check("also right after the bars are laid out", not wrapperShown)
	before = layouts
	Shift(TRAVEL)
	check("in that form alone, also where the next one keeps the resource bar in its place", wrapperShown and layouts == before)
	Shift(nil)
	check("and it goes again with the form", not wrapperShown and layouts == before)
	Shift(CAT)
	check("and comes back with another bar in the place", Bar:IsBarVisibleForLayout(settings, "secondary") and wrapperShown)
	forms.freesSpace = nil
	wipe(hidden)

	-- Sounds.
	for _, spell in ipairs(TRB.Data.cache.thresholdSpells) do
		if spell.barTarget == "energy" and spell.canHaveAudioCue then
			settings.thresholds.thresholdDictionary[spell.settingKey].audio = { enabled = true, sound = "sound", soundName = "sound" }
		end
	end
	Shift(nil)
	Threshold:RefreshThresholdAudio()
	TRB.Data.character.inCombat = true
	---How many sounds a form's lines make once their abilities come to be usable.
	local function SoundsIn(formId)
		Shift(formId)
		powers[PowerType.Energy], world.usable = 0, false
		stubs.fireEventWith("UNIT_POWER_UPDATE", "player", "ENERGY")
		TRB.Classes.SpellBase.InvalidateSpellUsable()
		Tick()
		world.sounds = 0
		powers[PowerType.Energy], world.usable = 55, true
		stubs.fireEventWith("UNIT_POWER_UPDATE", "player", "ENERGY")
		TRB.Classes.SpellBase.InvalidateSpellUsable()
		Tick()
		return world.sounds
	end
	local inCat, inBear = SoundsIn(CAT), SoundsIn(BEAR)
	check("Only the lines of a bar that is drawn make a sound", inCat > 0 and inBear == 0, inCat .. " and " .. inBear)
	TRB.Data.character.inCombat = false

	-- A custom line.
	local Settings = TRB.Functions.Settings
	local thresholds, lineKey = settings.thresholds, Settings:GetCustomThresholdDictionaryKey("driver")
	thresholds.customThresholds = thresholds.customThresholds or {}
	thresholds.customThresholds.driver = Settings:NormalizeCustomThresholdLine({ guid = "driver", name = "Driver", barTarget = "energy", value = 40 }, "driver")
	thresholds.thresholdDictionary[lineKey] = Settings:DefaultThresholdDictionaryEntry(true)
	local function IsCustomLineOnPlace()
		Threshold:UpdateCustomThresholdLines(settings, barGroups)
		local line = TRB.Frames.customThresholds["energy_" .. lineKey]
		return line ~= nil and line.trbShown == true and line:GetParent() == primary.containerFrame
	end
	Shift(CAT)
	info = Threshold:GetCustomThresholdTargetInfo(settings, barGroups, "energy")
	check("A custom line on Energy is on the place", info ~= nil and info.group == primary and info.fillDirection == "rightLeft" and info.border == 1 and IsCustomLineOnPlace())
	Shift(BEAR)
	info = Threshold:GetCustomThresholdTargetInfo(settings, barGroups, "energy")
	check("and nowhere in another form", (info == nil or info.group == nil) and not IsCustomLineOnPlace())
	Shift(CAT)
	check("and back with its own", IsCustomLineOnPlace())
	thresholds.customThresholds.driver, thresholds.thresholdDictionary[lineKey] = nil, nil

	-- A talent change that takes lines away.
	Shift(CAT)
	local cache = TRB.Data.cache
	local thresholdSpells, lineCounts = cache.thresholdSpells, cache.thresholdLineCounts
	local fewer, taken = {}, nil
	for _, spell in ipairs(thresholdSpells) do
		if taken == nil and spell.barTarget == "energy" then
			taken = spell
		else
			fewer[#fewer + 1] = spell
		end
	end
	cache.thresholdSpells = fewer
	Tick()
	same("A line that a talent change takes away leaves nothing on the bar", ShownLines(place), energyLines - 1)
	cache.thresholdSpells, cache.thresholdLineCounts = {}, {}
	Tick()
	same("nor does the last one", ShownLines(place), 0)
	cache.thresholdSpells, cache.thresholdLineCounts = thresholdSpells, lineCounts
	Tick()
	same("and they all come back", ShownLines(place), energyLines)

	-- Preview Mode shows every bar, and the place once.
	TRB.Functions.Preview:SetActive(true)
	Tick()
	check("Preview Mode shows the place and not the bars that take it", TRB.Functions.Preview:IsActive() and primary.isVisible and not barGroups.energy.isVisible and not barGroups.rage.isVisible)
	TRB.Functions.Preview:SetActive(false)
	Tick()

	-- Off again, with the resource bar on in every form.
	Shift(CAT)
	Edit(function()
		energy.inPlace = false
		wipe(settings.displayBar.primary.hideConditions)
	end)
	local own = barGroups.energy:GetNode(1)
	check("With the setting off, the bar has frames of its own", barGroups.standIn == nil and barGroups.energy.isVisible and own.width == 200 and own.height == 16)
	same("and its lines are on them", ShownLines(own), energyLines)
	same("The resource bar has its place in that form too", Place(), MANA_BAR)
	frame, _, isVisible = BarText:GetAnchorFrame("EnergyBar")
	check("Its text is on its own frames", frame == own:GetFrame() and isVisible)

	-- The resource bar hangs on the Health bar, and that one on a bar that goes into the place and comes out again.
	local containers = { [barGroups.health:GetAnchorFrame()] = barGroups.health.containerFrame, [barGroups.energy:GetAnchorFrame()] = barGroups.energy.containerFrame, [primary:GetAnchorFrame()] = primary.containerFrame }
	local hangsOn, circles = {}, 0
	for _, group in ipairs({ barGroups.health, barGroups.energy, primary }) do
		local container = group.containerFrame
		local SetPoint, ClearAllPoints = container.SetPoint, container.ClearAllPoints
		container.SetPoint = function(self, point, relativeTo, ...)
			local target = containers[relativeTo] or relativeTo
			hangsOn[self] = target
			for _ = 1, 3 do
				target = hangsOn[target]
			end
			if target ~= nil then
				circles = circles + 1
			end
			return SetPoint(self, point, relativeTo, ...)
		end
		container.ClearAllPoints = function(self)
			hangsOn[self] = nil
			return ClearAllPoints(self)
		end
	end
	local healthAnchor, ownAnchor, energyAnchor = settings.healthBar.anchor, settings.bar.anchor, energy.anchor
	local healthKey, ownKey, energyKey = healthAnchor.barKey, ownAnchor.barKey, energyAnchor.barKey
	Edit(function() energyAnchor.barKey, healthAnchor.barKey, ownAnchor.barKey = "screen", "energy", "health" end)
	Edit(function() energy.inPlace = true end)
	check("The resource bar carries what hangs on the bar in its place", barGroups.barKeyToRoot.health == "primary")
	Edit(function() energy.inPlace = false end)
	check("and hangs on it again once that bar is out", barGroups.barKeyToRoot.primary == "energy" and hangsOn[primary.containerFrame] == barGroups.health.containerFrame)
	same("without a circle on the way", circles, 0)
	Edit(function() energyAnchor.barKey, healthAnchor.barKey, ownAnchor.barKey = energyKey, healthKey, ownKey end)

	-- The options.
	TRB.Details.addonData.optionsPanelFinished = true
	TRB.Options:ConstructOptionsPanel()
	local Tabs = TRB.Functions.OptionsUi.Tabs
	for prefix, panel in pairs(Tabs.sectionedPanels) do
		if prefix ~= "Global" then
			Tabs:EnsureTabConstructed(panel, "energyBar")
			Tabs:EnsureTabConstructed(panel, "rageBar")
			Tabs:EnsureTabConstructed(panel, "resourceBar")
		end
	end
	local L = TRB.Localization
	local controls = TRB.Frames.interfaceSettingsFrameContainer.controls[compositeKey]
	local inPlace = controls.energyInPlace
	check("Only a bar that can take the place offers to", inPlace ~= nil and controls.manaInPlace == nil)
	local anchorTo = desktop[(inPlace:GetName():gsub("InPlace$", "AnchorTo"))]
	local fillDirection = desktop[(inPlace:GetName():gsub("InPlace$", "FillDirection"))]
	local matchWidth, matchHeight = controls.energyMatchWidth, controls.energyMatchHeight
	local usable = {}
	for _, checkbox in ipairs({ matchWidth, matchHeight }) do
		checkbox.SetEnabled = function(_, enabled) usable[checkbox] = enabled end
	end
	for _, control in ipairs({ anchorTo, fillDirection, controls.energyBorder }) do
		control.Enable = function() usable[control] = true end
		control.Disable = function() usable[control] = false end
	end
	local function Click(checkbox, checked)
		checkbox.GetChecked = function() return checked end
		checkbox:GetScript("OnClick")(checkbox)
		Tick()
	end
	check("Its position applies while the setting is off", anchorTo.trbDisabledReason == nil and controls.energyXPos.trbDisabledReason == nil)
	same("and is grayed out from the start on a tab that opens with it on", desktop[(controls.rageInPlace:GetName():gsub("InPlace$", "AnchorTo"))].trbDisabledReason, L["DisabledReasonInPlace"])
	Click(inPlace, true)
	check("The checkbox puts the bar in the place at once", energy.inPlace == true and barGroups.standIn == "energy" and Place() == ENERGY_BAR, Place())
	check("and grays out its position, not its size", anchorTo.trbDisabledReason == L["DisabledReasonInPlace"] and controls.energyXPos.trbDisabledReason == L["DisabledReasonInPlace"]
		and controls.energyWidth.trbDisabledReason == nil and controls.energyBorder.trbDisabledReason == nil)
	check("so that its anchor can't be picked", usable[anchorTo] == false and usable[fillDirection] == true and usable[controls.energyBorder] == true)
	energy.anchor.barKey = "screen"
	Click(matchWidth, true)
	check("Matching works whatever the bar is anchored to", usable[matchWidth] == true and usable[matchHeight] == true and place.width == 300)
	check("and grays out the width alone", controls.energyWidth.trbDisabledReason ~= nil and controls.energyBorder.trbDisabledReason == nil and fillDirection.trbDisabledReason == nil)
	Click(matchHeight, true)
	check("Matching both grays out the border and the fill direction", controls.energyBorder.trbDisabledReason ~= nil and fillDirection.trbDisabledReason ~= nil and place.border == 2
		and usable[controls.energyBorder] == false and usable[fillDirection] == false)
	Click(inPlace, false)
	check("Without the place, a bar on the screen matches nothing", not energy.anchor.matchWidth and not energy.anchor.matchHeight and usable[matchWidth] == false)
	check("and has its own position again", anchorTo.trbDisabledReason == nil and fillDirection.trbDisabledReason == nil and barGroups.standIn == nil and barGroups.energy.isVisible
		and usable[anchorTo] == true and usable[fillDirection] == true and usable[controls.energyBorder] == true)
	Shift(BEAR)
	Click(inPlace, true)
	TRB.Data.character.inCombat = true
	local whileInPlace = SoundsIn(BEAR)
	Click(inPlace, false)
	local onItsOwn = SoundsIn(BEAR)
	check("Its lines sound again at once, also in another form", whileInPlace == 0 and onItsOwn > 0, whileInPlace .. " and " .. onItsOwn)
	TRB.Data.character.inCombat = false
end

return hooks
