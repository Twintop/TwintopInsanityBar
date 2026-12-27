-- Checks what Mainline's Druid works out itself in each of its four specializations (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local CAT, BEAR, MOONKIN, TREANT, TREE = 1, 5, 31, 36, 2
local BALANCE, FERAL, GUARDIAN, RESTORATION = 1, 2, 3, 4
local hooks = {}
---@type table<string, any>
local world = { spec = BALANCE, formId = nil, now = 5000, setPieces = 4, lacks = {}, costs = {}, unusable = {}, lit = {}, sounds = 0, reads = 0 }
-- The conditions of the last Color Indicator pass.
---@type table<string, boolean?>, table<string, boolean?>
local met, unavailable = {}, {}

function hooks.afterInstall(ctx)
	parity.Install(ctx, { holdDeferredSetup = true })
	-- Files alias these at load, so they are replaced before any file loads.
	desktop.GetSpecialization = function() return world.spec end
	desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
	desktop.GetShapeshiftFormID = function() return world.formId end
	desktop.GetTime = function() return world.now end
	desktop.PlaySoundFile = function() world.sounds = world.sounds + 1 end
	desktop.C_DurationUtil = {
		CreateDuration = function()
			return { SetTimeSpan = function(self, startTime, endTime) self.startTime, self.endTime = startTime, endTime end }
		end,
	}
	desktop.C_Spell.IsSpellUsable = function(id) return not world.unusable[id], false end
	desktop.C_SpellActivationOverlay = { IsSpellOverlayed = function(id) return world.lit[id] == true end }
	desktop.C_Spell.GetSpellPowerCost = function(id)
		local costs = {}
		if world.hasNoCosts then
			return costs
		end
		for _, powerType in pairs(desktop.Enum.PowerType) do
			costs[#costs + 1] = { type = powerType, cost = world.costs[id] or 25, minCost = world.costs[id] or 25 }
		end
		return costs
	end
end

function hooks.afterLoad(ctx)
	local TRB = ctx.TRB
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
	TRB.Functions.News.Init = function() end
	TRB.Classes.Talents.IsTalentActive = function(_, spell) return not world.lacks[spell.id] end
	TRB.Functions.Item.HasSetBonus = function(_, key, pieces) return key ~= nil and world.setPieces >= pieces end
	local Color = TRB.Functions.Color
	local IsIndicatorPassCurrent = Color.IsIndicatorPassCurrent
	Color.IsIndicatorPassCurrent = function(self, sharedColors, conditions, colors, claimed, rowsOff)
		met, unavailable = conditions, rowsOff or {}
		return IsIndicatorPassCurrent(self, sharedColors, conditions, colors, claimed, rowsOff)
	end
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
	if ctx.classId ~= 11 or TRB.Flavor.id ~= "mainline" then
		check("Only Mainline's Druid has something to try", true)
		return
	end
	local function Settle()
		for i = 1, 20 do
			local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. i, ctx.addonName)
			if timerFailures == 0 then
				break
			end
		end
	end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	Settle()

	local Bar, BarText, Class, Threshold = TRB.Functions.Bar, TRB.Functions.BarText, TRB.Functions.Class, TRB.Functions.Threshold
	local PowerType = desktop.Enum.PowerType
	local tokens = { MANA = PowerType.Mana, ENERGY = PowerType.Energy, RAGE = PowerType.Rage, LUNAR_POWER = PowerType.LunarPower, COMBO_POINTS = PowerType.ComboPoints }
	local powers = { [PowerType.Mana] = 640, [PowerType.Energy] = 55, [PowerType.Rage] = 35, [PowerType.LunarPower] = 45, [PowerType.ComboPoints] = 2 }
	local maximums = { [PowerType.Mana] = 1000, [PowerType.ComboPoints] = 5 }
	desktop.UnitPower = function(_, powerType) return powers[powerType] or 0 end
	desktop.UnitPowerMax = function(_, powerType) return maximums[powerType] or 100 end

	-- What a bar with stepped colors was last given.
	local curves = {}
	local PaintCurvedNode = Bar.PaintCurvedNode
	function Bar:PaintCurvedNode(node, barKey, fill, border, background, fillCurve, borderCurve, backgroundCurve, ...)
		curves[node] = { fill = fill, bar = fillCurve, border = borderCurve, background = backgroundCurve }
		return PaintCurvedNode(self, node, barKey, fill, border, background, fillCurve, borderCurve, backgroundCurve, ...)
	end
	local values = {}
	local SetBarNodeValue = Bar.SetBarNodeValue
	function Bar:SetBarNodeValue(settings, key, node, value, maximum, ...)
		values[node] = { value, maximum }
		return SetBarNodeValue(self, settings, key, node, value, maximum, ...)
	end

	local settings, specSettings, spells, snapshots, barGroups
	local function Tick(seconds)
		world.now = world.now + (seconds or 0.05)
		Class:TriggerResourceBarUpdates()
	end
	local function SetPower(token, value)
		powers[tokens[token]] = value
		stubs.fireEventWith("UNIT_POWER_UPDATE", "player", token)
	end
	local function Shift(formId)
		world.formId = formId
		stubs.fireEventWith("UPDATE_SHAPESHIFT_FORM")
		Tick()
	end
	local function Cast(spellId)
		stubs.fireEventWith("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spellId)
		Tick(0)
	end
	---Changes what an ability costs, or whether it can be used, as an aura would.
	local function SetCost(spellId, cost, isUnusable)
		world.costs[spellId], world.unusable[spellId] = cost, isUnusable
		wipe(TRB.Data.cache.values.resource)
		TRB.Classes.SpellBase.InvalidateSpellUsable()
		Tick()
	end
	local function Switch(spec, formId)
		world.spec = spec
		stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
		Settle()
		local cache = TRB.Data.specCache[TRB.Data.character.compositeKey]
		settings, spells, snapshots, barGroups = cache.settings, TRB.Data.spellsData.spells, TRB.Data.snapshotData.snapshots, TRB.Frames.barGroups
		specSettings = TRB.Data.settings.druid[TRB.Data.character.specName]
		for _, entry in pairs(settings.displayBar) do
			if type(entry) == "table" then
				entry.alwaysShow, entry.smooth = true, false
			end
		end
		-- The bars for the forms that use another power go into the resource bar's place.
		for _, key in ipairs({ "energy", "rage", "formMana" }) do
			if settings.bars[key] ~= nil then
				settings.bars[key].inPlace = true
			end
		end
		Bar:SwitchPlace(true)
		TRB.Functions.BarVisibility:MarkDirty()
		TRB.Data.character.inCombat = true
		Shift(formId)
	end
	-- Which of the bars that show another power than the resource's step their colors at its Overcap.
	local overcaps = {}
	local Color = TRB.Functions.Color
	local ApplyNodeGradientColors = Color.ApplyNodeGradientColors
	function Color:ApplyNodeGradientColors(node, target, colors, gradients, powerType, overcap, max)
		overcaps[target] = max ~= nil
		return ApplyNodeGradientColors(self, node, target, colors, gradients, powerType, overcap, max)
	end
	local function Overcapping()
		return (overcaps.energyBar and "energy" or "") .. (overcaps.rageBar and "rage" or "")
	end
	-- What the lines go by, and how often the resource bar flashed.
	local lineState, flashes = nil, 0
	local UpdateSpellThresholds = Threshold.UpdateSpellThresholds
	function Threshold:UpdateSpellThresholds(bar, state, ...)
		lineState = state
		return UpdateSpellThresholds(self, bar, state, ...)
	end
	local PulsePrimaryBar = Bar.PulsePrimaryBar
	function Bar:PulsePrimaryBar(...)
		flashes = flashes + 1
		return PulsePrimaryBar(self, ...)
	end
	---What a bar text variable shows and what a condition compares, after a refresh.
	local function Text(variable)
		local inUse = TRB.Data.activeVariables
		TRB.Data.activeVariables = nil
		TRB.Functions.RefreshLookupData(true)
		TRB.Data.activeVariables = inUse
		return TRB.Data.lookup[variable], TRB.Data.lookupLogic[variable]
	end
	local function Compared(variable)
		local _, value = Text(variable)
		return value
	end
	---Which of these variables a condition finds.
	local function Valid(...)
		local found = {}
		for _, variable in ipairs({ ... }) do
			if Class:IsValidVariableForSpec(variable) then
				found[#found + 1] = variable
			end
		end
		return table.concat(found, " ")
	end
	---Whether a text with this variable alone has a timer to follow.
	local function IsTimed(variable)
		local inUse = TRB.Data.activeVariables
		TRB.Data.activeVariables = { [variable] = true }
		local isTimed = Class:HasActiveTimers()
		TRB.Data.activeVariables = inUse
		return isTimed
	end
	---Which of these indicators are met.
	local function Met(...)
		local found = {}
		for _, key in ipairs({ ... }) do
			if met[key] == true then
				found[#found + 1] = key
			end
		end
		return table.concat(found, " ")
	end
	local function Remaining(key)
		return math.floor(snapshots[spells[key].id].buff:GetRemainingTime(world.now) * 10 + 0.5) / 10
	end
	---What Clearcasting does to the ability that tells of it: Shred costs nothing, and Regrowth costs nothing and is lit.
	local function SetClearcasting(isActive)
		local ability = world.spec == RESTORATION and spells.regrowth or spells.shred
		world.lit[ability.id] = isActive
		SetCost(ability.id, isActive and 0 or nil)
	end
	-- Whether something had marked the text when it was last drawn.
	local isTextMarked
	local UpdateResourceBarText = BarText.UpdateResourceBarText
	function BarText:UpdateResourceBarText(...)
		isTextMarked = TRB.Data.lookupDirty
		return UpdateResourceBarText(self, ...)
	end
	local function Die()
		stubs.fireEvents("PLAYER_DEAD", ctx.addonName)
	end

	-- Without the setting, the options don't offer it.
	local withoutSetting = {}
	for specName, piece in pairs(TRB.Data.settings.druid) do
		for _, barKey in pairs(TRB.Functions.Character:GetSpecRegistryEntry("druid_" .. specName).descriptor.inPlaceBars) do
			if piece.bars[barKey].inPlace ~= false then
				withoutSetting[#withoutSetting + 1] = specName .. " " .. barKey
			end
		end
	end
	same("A new install offers the resource bar's place to the bar of every form, turned off", table.concat(withoutSetting, ", "), "")

	-- What the resource bar is called where other bars can take its place, and what its text shows.
	local L = TRB.Localization
	local texts, names, percents = {}, {}, {}
	for specId, specName in ipairs({ "balance", "feral", "guardian", "restoration" }) do
		local piece = TRB.Data.settings.druid[specName]
		local anchors = TRB.Classes.SpecDescriptor:GetByKey("druid_" .. specName).barTextAnchorFrames.primary or { {} }
		for _, entry in ipairs(piece.displayText.barText) do
			if entry.position.relativeToFrame == anchors[1].frame and not entry.text:find("{", 1, true) then
				texts[#texts + 1] = anchors[1].frame .. " " .. entry.text
			end
		end
		names[#names + 1] = Bar:GetBarDisplayName("primary", 11, specId) == L["AnchorBarPrimary"] and "own" or "power"
		for _, target in ipairs(Threshold:GetCustomThresholdBarTargets(piece, 11, specId)) do
			if target.barKey == "formMana" then
				percents[#percents + 1] = tostring(target.isPercent)
			end
		end
	end
	same("A new install's text for the resource is on the bar by its own name and shows that power", table.concat(texts, ", "), "AstralPowerBar $astralPower, EnergyBar $energy, RageBar $rage, ManaBar $manaPercent%, ManaBar $mana")
	same("The options don't name the resource bar after one power", table.concat(names, " "), "own own own own")
	same("A custom line on the caster forms' Mana bar is a percent", table.concat(percents, " "), "true true true")

	-- Balance.
	Switch(BALANCE, MOONKIN)
	local casting = TRB.Data.snapshotData.casting
	---The Astral Power that a cast is going to generate.
	local function Generates(key)
		casting:Reset()
		Class:SpellCast("UNIT_SPELLCAST_START", spells[key].id)
		return math.floor((casting.resourceRaw or 0) * 10 + 0.5) / 10
	end
	world.lacks = { [spells.wildSurges.id] = true, [spells.moonGuardian.id] = true, [spells.soulOfTheForest.id] = true }
	local wrath, starfire = Generates("wrath"), Generates("starfire")
	local withoutMoons = world.lacks
	world.lacks[spells.boundlessMoonlight.id], world.lacks[spells.theEternalMoon.id] = true, true
	check("A cast that generates Astral Power says how much", wrath > 0 and starfire > 0 and Generates("newMoon") == 10 and Generates("halfMoon") == 20 and Generates("fullMoon") == 40)
	withoutMoons[spells.boundlessMoonlight.id] = nil
	same("Boundless Moonlight adds two Minor Moons to Full Moon", Generates("newMoon") + Generates("halfMoon") * 100 + Generates("fullMoon") * 10000, 10 + 2000 + 460000)
	withoutMoons[spells.theEternalMoon.id] = nil
	same("and The Eternal Moon one to each of the others", Generates("newMoon") + Generates("halfMoon") * 100 + Generates("fullMoon") * 10000, 13 + 2300 + 460000)
	world.lacks = { [spells.moonGuardian.id] = true, [spells.soulOfTheForest.id] = true, [spells.theEternalMoon.id] = true }
	same("Wild Surges adds to Wrath", Generates("wrath"), wrath + 2)
	same("and to no moon", Generates("newMoon"), 10)
	world.lacks = { [spells.wildSurges.id] = true, [spells.soulOfTheForest.id] = true }
	check("Moon Guardian adds to Starfire alone", Generates("starfire") == starfire + 2 and Generates("wrath") == wrath)
	world.lacks = { [spells.wildSurges.id] = true, [spells.moonGuardian.id] = true, [spells.incarnationChosenOfElune.id] = true }
	Cast(spells.eclipseSolar.castId)
	check("Soul of the Forest adds to the cast of the Eclipse that is up", math.abs(Generates("wrath") - wrath * 1.4) < 0.01 and Generates("starfire") == starfire, Generates("wrath") .. " and " .. Generates("starfire"))
	casting:Reset()
	Class:SpellCast("UNIT_SPELLCAST_CHANNEL_START", spells.wrath.id)
	check("Only a cast that takes time generates", (casting.resourceRaw or 0) == 0)
	Tick()
	same("Solar Eclipse alone", Met("solar", "lunar", "celestial", "eclipseEnd"), "solar")
	same("as text finds it", Valid("$eclipse", "$eclipseTime", "$solar", "$lunar", "$celestialAlignment"), "$eclipse $eclipseTime $solar")
	check("The text has its icon and time", Text("#eclipse") == spells.eclipseSolar.icon and math.abs(Compared("$eclipseTime") - Remaining("eclipseSolar")) < 0.1, Compared("$eclipseTime"))
	Cast(spells.eclipseLunar.castId)
	same("Both Eclipses count as Celestial Alignment", Met("solar", "lunar", "celestial"), "celestial")
	Tick(spells.eclipseSolar.duration)
	same("An Eclipse ends with its time", Met("solar", "lunar", "celestial", "eclipseEnd"), "")
	Cast(spells.eclipseLunar.castId)
	same("Lunar Eclipse alone", Met("solar", "lunar", "celestial"), "lunar")
	local endOf = specSettings.endOf.eclipse
	endOf.mode, endOf.timeMax, endOf.celestialAlignmentOnly = "time", 3, false
	Tick(Remaining("eclipseLunar") - 2)
	same("Its last seconds are the ending", Met("eclipseEnd"), "eclipseEnd")
	endOf.celestialAlignmentOnly = true
	Tick()
	same("unless only Celestial Alignment's count", Met("eclipseEnd"), "")
	Cast(spells.celestialAlignment.talentId)
	same("Celestial Alignment starts with either of its spells", Remaining("celestialAlignment"), spells.celestialAlignment.duration)
	same("and comes before the Eclipses", Valid("$celestialAlignment") .. Met("celestial", "eclipseEnd"), "$celestialAlignmentcelestial")
	Tick(spells.celestialAlignment.duration - 2)
	same("Its ending counts", Met("eclipseEnd"), "eclipseEnd")
	Cast(spells.incarnationChosenOfElune.castId)
	same("Incarnation starts with its cast", Remaining("incarnationChosenOfElune"), spells.incarnationChosenOfElune.duration)
	check("and keeps the text current", Class:HasActiveTimers() and Valid("$celestialAlignment") ~= "")

	world.lacks = { [spells.meteorStorm.id] = true }
	Cast(spells.starfall.id)
	Tick(1)
	Cast(spells.starfall.id)
	local full = spells.starfall.baseDuration
	check("Each Starfall runs by itself", Text("$starfallStacks") == 2 and math.abs(Compared("$starfallTime") - full) < 0.2 and math.abs(Compared("$starfallNextStackTime") - full + 1) < 0.2,
		Compared("$starfallTime") .. " and " .. Compared("$starfallNextStackTime"))
	Tick(full - 0.5)
	same("until its own time is over", Text("$starfallStacks"), 1)
	Tick(1)
	same("and text finds the last one gone", Valid("$starfallStacks", "$starfallTime", "$starfallNextStackTime"), "")
	world.lacks = {}
	Cast(spells.starfall.id)
	check("Meteor Storm shortens Starfall", math.abs(Remaining("starfall") - full * spells.meteorStorm.attributes.durationMod) < 0.2, Remaining("starfall"))

	SetCost(spells.starsurge.id, 30, true)
	SetCost(spells.starfall.id, 50, true)
	same("Neither spender can be used", Valid("$starsurgeUsable", "$starfallUsable") .. Met("touchTheCosmos"), "")
	specSettings.colors.bar.flashEnabled = true
	flashes = 0
	Tick()
	same("The bar only flashes for Starsurge", flashes, 0)
	SetCost(spells.starsurge.id, 30, false)
	same("Starsurge can", Valid("$starsurgeUsable", "$starfallUsable") .. Met("touchTheCosmos"), "$starsurgeUsable")
	check("which flashes the bar", flashes > 0)
	specSettings.colors.bar.flashEnabled = false
	SetCost(spells.starsurge.id, 0, false)
	same("Touch the Cosmos makes it free", Met("touchTheCosmos"), "touchTheCosmos")
	SetCost(spells.starsurge.id, 30, true)
	SetCost(spells.starfall.id, 0, false)
	same("or Starfall", Valid("$starsurgeUsable", "$starfallUsable") .. Met("touchTheCosmos"), "$starfallUsabletouchTheCosmos")
	local textColors = settings.colors.text
	textColors.overThreshold.enabled, textColors.overThreshold.color = true, "FF123456"
	check("Either colors Astral Power's text", Text("$astralPower"):lower():find("123456", 1, true) ~= nil, Text("$astralPower"))
	SetCost(spells.starfall.id, 50, true)
	check("and neither doesn't", Text("$astralPower"):lower():find("123456", 1, true) == nil, Text("$astralPower"))
	for _, id in ipairs({ "ssReady", "sfReady" }) do
		specSettings.audio[id].enabled, specSettings.audio[id].sound = true, "sound"
	end
	Tick()
	world.sounds = 0
	SetCost(spells.starsurge.id, 30, false)
	local surge = world.sounds
	SetCost(spells.starfall.id, 50, false)
	check("Each spender has its sound once it can be used", surge == 1 and world.sounds == 2, surge .. " and " .. world.sounds)

	-- What $resource stands for, and where text goes.
	---Which power $resource shows in a form.
	local function ResourceIn(formId)
		Shift(formId)
		local shown, logic = Text("$resource")
		local shownMax, logicMax = Text("$resourceMax")
		for _, variable in ipairs({ "$astralPower", "$energy", "$rage", "$mana" }) do
			if TRB.Data.lookup[variable] ~= nil and shown == TRB.Data.lookup[variable] and logic == TRB.Data.lookupLogic[variable] then
				return variable .. ((shownMax == TRB.Data.lookupLogic[variable .. "Max"] and logicMax == shownMax) and "" or " with another maximum")
			end
		end
		return tostring(shown)
	end
	local function Resources()
		return table.concat({ ResourceIn(CAT), ResourceIn(BEAR), ResourceIn(MOONKIN), ResourceIn(nil) }, " ")
	end
	---Where text on an anchor is: on which bar, and whether it shows.
	local function Anchored(anchor, formId)
		Shift(formId)
		local frame, isEnabled, isVisible = Class:GetBarTextFrame(anchor)
		for key, group in pairs(barGroups) do
			if type(group) == "table" and group.GetNode ~= nil then
				for i = 1, 5 do
					local node = group:GetNode(i)
					if node and node:GetFrame() == frame then
						return key .. i .. (isEnabled and isVisible and " shown" or " hidden")
					end
				end
			end
		end
		return "nowhere"
	end
	same("Balance's $resource is the power of the form", Resources(), "$energy $rage $astralPower $mana")
	---What $resource and its maximum are while the text has nothing else.
	local function ResourceAlone(formId, token, value)
		Shift(formId)
		SetPower(token, value)
		local inUse = TRB.Data.activeVariables
		TRB.Data.activeVariables = { ["$resource"] = true, ["$resourceMax"] = true }
		TRB.Functions.RefreshLookupData(true)
		TRB.Data.activeVariables = inUse
		return tostring(TRB.Data.lookupLogic["$resource"]) .. "/" .. tostring(TRB.Data.lookupLogic["$resourceMax"])
	end
	same("also when no other text needs that power", ResourceAlone(CAT, "ENERGY", 41) .. " " .. ResourceAlone(BEAR, "RAGE", 23) .. " " .. ResourceAlone(nil, "MANA", 640), "41/100 23/100 640/1000")
	settings.displayBar.mana.neverShow = false
	TRB.Functions.BarVisibility:MarkDirty()
	same("In Moonkin Form text on the Mana bar goes to that form's", Anchored("ManaBar", MOONKIN), "mana1 shown")
	same("and else to the caster forms'", Anchored("ManaBar", nil), "primary1 shown")
	settings.displayBar.mana.neverShow = true
	TRB.Functions.BarVisibility:MarkDirty()
	check("Without that bar, it hides in Moonkin Form", Anchored("ManaBar", MOONKIN):find(" shown") == nil, Anchored("ManaBar", MOONKIN))
	same("Text on a Combo Point shows in Cat Form", Anchored("ComboPoint3", CAT), "secondary3 shown")
	settings.displayBar.secondary.hideConditions.isDruidBearForm = false
	same("and hides with Energy, even while the points show", Anchored("ComboPoint3", BEAR), "secondary3 hidden")
	settings.displayBar.secondary.hideConditions.isDruidBearForm = true
	settings.displayBar.energy.hideConditions.isDruidCatForm = true
	same("In Cat Form the points can have it without that bar", Anchored("ComboPoint1", CAT), "secondary1 shown")
	settings.displayBar.energy.neverShow = true
	same("unless that one never shows", Anchored("ComboPoint1", CAT), "secondary1 hidden")
	settings.displayBar.energy.neverShow, settings.displayBar.energy.hideConditions.isDruidCatForm = false, false

	-- Overcap colors rest while another bar has the place.
	Shift(MOONKIN)
	same("Astral Power's Overcap colors show in its place", Met("borderOvercap"), "borderOvercap")
	Shift(CAT)
	check("and rest without it", barGroups.standIn == "energy" and Met("borderOvercap") == "")
	settings.displayBar.energy.hideConditions.isDruidMoonkinForm, settings.displayBar.rage.hideConditions.isDruidMoonkinForm = false, false
	for _, key in ipairs({ "energy", "rage" }) do
		settings.bars[key].inPlace = false
	end
	Bar:SwitchPlace(true)
	overcaps = {}
	Tick()
	same("Energy's show in Cat Form", Overcapping(), "energy")
	TRB.Data.character.isStealthed = true
	Tick()
	same("and not in stealth", Overcapping(), "")
	TRB.Data.character.isStealthed = false
	Shift(MOONKIN)
	check("nor where the bar shows in another form", barGroups.energy.isVisible and barGroups.rage.isVisible and Overcapping() == "", Overcapping())
	overcaps = {}
	Shift(BEAR)
	same("Rage's show in Bear Form", Overcapping(), "rage")

	-- Room, which only Combo Points and Moonkin Form's Mana bar give up.
	Shift(BEAR)
	check("Combo Points give up their room outside Cat Form", not Bar:IsBarVisibleForLayout(settings, "secondary"))
	Shift(CAT)
	check("and have it there", Bar:IsBarVisibleForLayout(settings, "secondary"))

	-- Edit Mode, entered in a form that hides Combo Points with a place of their own.
	local EditMode, comboPoints = TRB.Functions.EditMode, Bar:GetBarSettings(settings, "secondary")
	local anchor, IsInEditMode = comboPoints.anchor, EditMode.IsInEditMode
	comboPoints.anchor = { barKey = "screen", anchorPoint = "CENTER", attachPoint = "CENTER", xOffset = 0, yOffset = 100 }
	Shift(BEAR)
	Bar:ApplyBarGroupsLayout(settings, barGroups)
	local wrapper = EditMode:GetWrapperFrame("secondary")
	check("The wrapper of Combo Points hides outside Cat Form", wrapper ~= nil and not wrapper:IsShown())
	EditMode.IsInEditMode = function() return true end
	EditMode:OnEditModeEnter()
	Tick()
	check("and shows in Edit Mode, with its bar", wrapper:IsShown() and barGroups.secondary.isVisible)
	EditMode.IsInEditMode = IsInEditMode
	EditMode:OnEditModeExit()
	Tick()
	check("and hides again after it", not wrapper:IsShown() and not barGroups.secondary.isVisible)
	Shift(CAT)
	check("and is back in Cat Form", wrapper:IsShown())
	comboPoints.anchor = anchor
	Bar:ApplyBarGroupsLayout(settings, barGroups)

	-- Feral.
	world.hasNoCosts = true
	Switch(FERAL, CAT)
	same("Until the client names a cost, no bite counts as free", Met("apexPredator"), "")
	world.hasNoCosts = false
	wipe(TRB.Data.cache.values.resource)
	same("Feral's $resource is Mana in Moonkin Form", Resources(), "$energy $rage $mana $mana")
	same("$manaPercent is compared on a scale to 100", Compared("$manaPercent"), 64)
	Shift(CAT)
	SetClearcasting(true)
	same("Clearcasting comes with a free Shred", Met("clearcasting") .. Valid("$clearcastingActive"), "clearcasting$clearcastingActive")
	local feral, line = TRB.Templates.Runtime.installed.specs.feral, { state = {} }
	local function KeepsOver()
		feral.RefreshThresholdState(line.state)
		return feral.spec.thresholdSnowflakes.before.isClearcasting(line)
	end
	check("and keeps Shred's and Swipe's lines Over", KeepsOver() and spells.shred.attributes.isClearcasting and spells.swipe.attributes.isClearcasting)
	Tick()
	Tick()
	same("and stays while nothing changes", Met("clearcasting") .. tostring(isTextMarked), "clearcastingfalse")
	SetClearcasting(false)
	same("and goes with it", Met("clearcasting") .. Valid("$clearcastingActive"), "")
	check("and lets go of their lines", not KeepsOver())
	check("and its end marks the text", isTextMarked)
	world.lacks = { [spells.omenOfClarity.id] = true }
	SetClearcasting(true)
	same("Without the talent, a free Shred is something else", Met("clearcasting"), "")
	world.lacks = {}
	SetClearcasting(false)
	local bite, ravage = spells.ferociousBiteMinimum.id, spells.ravageMinimum.id
	stubs.fireEventWith("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", 1, ravage)
	Tick()
	stubs.fireEventWith("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", bite, 1)
	Tick()
	same("Another ability's replacement isn't Ravage", Met("ravage"), "")
	TRB.Data.lookupDirty = false
	stubs.fireEventWith("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", bite, ravage)
	check("Ravage marks the text", TRB.Data.lookupDirty)
	Tick(100)
	same("Ravage is up while it takes Ferocious Bite's place", Met("ravage") .. Valid("$ravageActive"), "ravage$ravageActive")
	stubs.fireEventWith("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", bite, nil)
	Tick()
	same("and no longer", Met("ravage") .. Valid("$ravageActive"), "")

	-- Berserk, its Combo Points, and Halazzi's Fury.
	local place = barGroups.primary:GetNode(1)
	local rate = spells.berserk:GetTickRate()
	world.setPieces = 0
	world.lacks = { [spells.incarnationAvatarOfAshamane.id] = true }
	Cast(spells.berserk.castId)
	same("Berserk has its own duration", Remaining("berserk"), spells.berserk.duration)
	Tick(rate / 2)
	local count, untilNext = Compared("$incarnationTicks"), Compared("$incarnationTickTime")
	same("The Combo Points to come are counted", count, math.ceil((spells.berserk.duration - rate / 2) / rate))
	check("with the time until the next", math.abs(untilNext - rate / 2) < 0.11, untilNext)
	same("and which one it is", Compared("$incarnationNextCp"), 3)
	same("Berserk's text goes by both names", Text("$berserkTime") .. Valid("$berserkTime", "$incarnationTime", "$incarnationTicks"), Text("$incarnationTime") .. "$berserkTime $incarnationTime")
	local points = barGroups.secondary
	local third = points:GetNode(3)
	check("The next Combo Point fills up", values[third][1] > 0 and values[third][2] == rate * 1000 and values[points:GetNode(4)][1] == 0)
	local filled = values[third][1]
	Tick()
	check("from one update to the next", math.abs(values[third][1] - filled - 50) < 0.01, values[third][1])
	specSettings.colors.comboPoints.regenerating.enabled = true
	SetPower("COMBO_POINTS", 1)
	Tick()
	SetPower("COMBO_POINTS", 2)
	Tick()
	check("in its own color if it has one", curves[third].fill == specSettings.colors.comboPoints.regenerating)
	settings.displayBar.secondary.hideConditions.isDruidBearForm = false
	Shift(BEAR)
	check("In Bear Form no Combo Point fills up", points.isVisible and values[third][1] == 0, values[third][1])
	settings.displayBar.secondary.hideConditions.isDruidBearForm = true
	Shift(CAT)
	specSettings.colors.comboPoints.generation = false
	SetPower("COMBO_POINTS", 1)
	Tick()
	same("unless that is off", values[points:GetNode(2)][1], 0)
	specSettings.colors.comboPoints.generation = true
	SetPower("COMBO_POINTS", 5)
	Tick()
	same("At the maximum none is next", Compared("$incarnationNextCp"), 0)
	SetPower("COMBO_POINTS", 0)
	Tick(20)
	same("Without the set, Halazzi's Fury never comes", Met("halazzisFury") .. Compared("$incarnationTicks"), "0")
	check("and its indicator is off", unavailable.halazzisFury == true)
	world.setPieces = 2
	Tick()
	check("until the set is worn", not unavailable.halazzisFury)
	Cast(spells.berserk.castId)
	SetPower("COMBO_POINTS", 5)
	Tick()
	SetPower("COMBO_POINTS", 0)
	Tick(5)
	Cast(spells.berserk.castId)
	SetPower("COMBO_POINTS", 5)
	Tick()
	SetPower("COMBO_POINTS", 0)
	Tick()
	SetPower("COMBO_POINTS", 3)
	Tick()
	SetPower("COMBO_POINTS", 1)
	Tick(5)
	same("During Berserk Halazzi's Fury waits", Met("halazzisFury"), "")
	Tick(15)
	same("Halazzi's Fury lasts a second for each Combo Point spent", Remaining("halazzisFury"), 7)
	Tick()
	same("and shows", Met("halazzisFury"), "halazzisFury")
	check("and its text counts down", IsTimed("$halazzisFuryTime") and not IsTimed("$energy"))
	SetPower("COMBO_POINTS", 0)
	Tick(7)
	same("until it is over", Met("halazzisFury"), "")
	world.setPieces, world.lacks = 4, { [spells.berserk.id] = true }
	local incarnation = spells.incarnationAvatarOfAshamane
	for _, castId in ipairs({ incarnation.castId, incarnation.attributes.castId2 }) do
		Tick(1)
		Cast(castId)
		same("Incarnation starts with the spell " .. castId .. " and four pieces lengthen it", Remaining("incarnationAvatarOfAshamane"), incarnation.duration + 10)
	end
	same("Its text goes by both names", Valid("$berserkTime", "$incarnationTime", "$incarnationTicks", "$incarnationTickTime"), "$berserkTime $incarnationTime $incarnationTicks $incarnationTickTime")
	check("and stays current", Class:HasActiveTimers())
	Tick(incarnation.duration + 10 - 0.25)
	check("Past its offset, the last Combo Point is due", Compared("$incarnationTicks") == 1 and Compared("$incarnationTickTime") == 0, Compared("$incarnationTicks"))
	Tick(1)
	SetPower("COMBO_POINTS", 5)
	Cast(incarnation.castId)
	SetPower("COMBO_POINTS", 0)
	Tick()
	SetClearcasting(true)
	Die()
	same("Death ends Clearcasting at once", Valid("$clearcastingActive"), "")
	SetClearcasting(false)
	Tick(60)
	same("and what Incarnation had counted", Met("clearcasting", "halazzisFury") .. Compared("$incarnationTicks"), "0")

	-- Apex Predator's Craving, Max Bite, and Overcap.
	world.lacks = {}
	SetCost(bite, 25)
	SetPower("COMBO_POINTS", 5)
	SetPower("ENERGY", 100)
	local rows = specSettings.colors.shared.indicatorColors
	rows.maxBite.color, rows.borderOvercap.color = "FF010101", "FF020202"
	rows.maxBite.targets = { energyBar = { bar = true, border = true }, comboPoints = { border = true } }
	rows.borderOvercap.targets = { energyBar = { bar = true, background = true }, comboPoints = { border = true } }
	specSettings.overcap.mode, specSettings.overcap.fixed = "fixed", 90
	specSettings.colors.bar.base.color = "FF030303"
	-- As if the options were open.
	local GetEditEpoch = TRB.Functions.Settings.GetEditEpoch
	TRB.Functions.Settings.GetEditEpoch = function(self) return GetEditEpoch(self) + 1 end
	Tick()
	---The color a curve has at each of these fractions of the power, by the digit that names it above.
	local function Steps(curve, ...)
		if curve == nil then
			return "none"
		end
		local digits = {}
		for i, fraction in ipairs({ ... }) do
			digits[i] = math.floor(curve:Evaluate(fraction):GetRGBA() * 255 + 0.5)
		end
		return table.concat(digits, " ")
	end
	local biteAt = spells.ferociousBiteMaximum:GetPrimaryResourceCost() / 100
	check("At five Combo Points a full bite is Max Bite", Met("maxBite") == "maxBite" and biteAt == 0.5, biteAt)
	same("which the bars colored by Energy hear of", TRB.Data.resolvedIndicators.gradientSteps.maxBite, biteAt)
	local painted = curves[place]
	same("The fill steps through Max Bite and Overcap", Steps(painted.bar, 0.3, biteAt + 0.01, 0.95), "3 1 2")
	same("Each element takes those that color it", Steps(painted.border, biteAt + 0.01, 0.95) .. ", " .. Steps(painted.background, 0.95), "1 1, 2")
	same("The Combo Points' border has both too", Steps(curves[points:GetNode(1)].border, biteAt + 0.01, 0.95), "1 2")
	SetPower("COMBO_POINTS", 4)
	Tick()
	same("At four there is no Max Bite", Met("maxBite") .. Steps(curves[place].bar, biteAt + 0.01, 0.95), "3 2")
	local ownColors = specSettings.colors.comboPoints
	specSettings.comboPoints.sameColor = true
	Tick()
	SetPower("COMBO_POINTS", 5)
	Tick()
	same("One color for all Combo Points is the last one's", curves[points:GetNode(1)].fill, ownColors.final)
	specSettings.comboPoints.sameColor = false
	SetPower("COMBO_POINTS", 4)
	Tick()
	check("and else each has its own", curves[points:GetNode(1)].fill ~= ownColors.penultimate and curves[points:GetNode(4)].fill == ownColors.penultimate)
	SetPower("COMBO_POINTS", 5)
	specSettings.audio.apexPredatorsCraving.enabled, specSettings.audio.apexPredatorsCraving.sound = true, "sound"
	Tick()
	world.sounds = 0
	SetCost(bite, 0)
	same("A free bite is Apex Predator's Craving, not Max Bite", Met("apexPredator", "maxBite") .. world.sounds, "apexPredator1")
	check("and its lines know", lineState ~= nil and lineState.apexPredatorsCraving == true)
	SetCost(bite, 25)
	same("until it is used", Met("apexPredator", "maxBite"), "maxBite")
	Shift(BEAR)
	check("In Bear Form, Energy's Overcap colors rest", barGroups.standIn == "rage" and Met("borderOvercap") == "")
	settings.displayBar.secondary.hideConditions.isDruidBearForm = false
	TRB.Functions.BarVisibility:MarkDirty()
	Tick()
	same("and Combo Points wear their own colors", Steps(curves[points:GetNode(1)].border, 0.95), "none")
	settings.displayBar.secondary.hideConditions.isDruidBearForm = true

	-- Back and forth.
	Shift(CAT)
	SetClearcasting(true)
	Switch(RESTORATION, nil)
	same("Another specialization starts without Clearcasting", Met("clearcasting"), "")
	world.costs = {}
	same("Restoration's $resource is Mana outside Cat and Bear Form", Resources(), "$energy $rage $mana $mana")

	-- Restoration.
	Shift(nil)
	specSettings.endOf.incarnation.mode, specSettings.endOf.incarnation.timeMax = "time", 3
	world.lit[spells.regrowth.id] = true
	Tick()
	same("Tree of Life lights Regrowth too", Met("clearcasting"), "")
	world.lit[spells.regrowth.id] = nil
	SetCost(spells.regrowth.id, 0)
	same("and Nature's Swiftness makes it free", Met("clearcasting"), "")
	SetClearcasting(true)
	same("but only Clearcasting does both", Met("clearcasting") .. Valid("$clearcastingActive"), "clearcasting$clearcastingActive")
	same("Efflorescence is missing", Met("noEfflorescence"), "noEfflorescence")
	check("which only colors a bar in combat", specSettings.colors.shared.indicatorColors.noEfflorescence.modifiers.onlyInCombat == true)
	Cast(spells.efflorescence.castId)
	same("until it is cast", Met("noEfflorescence"), "")
	check("and its text counts down", IsTimed("$efflorescenceTime") and not IsTimed("$incarnationTime"))
	Tick(spells.efflorescence.duration)
	same("and once its time is over", Met("noEfflorescence"), "noEfflorescence")
	Cast(spells.lifebloom.castId)
	same("With Lifetreading, Lifebloom brings it", Met("noEfflorescence"), "")
	Tick(spells.efflorescence.duration)
	world.lacks = { [spells.lifetreading.id] = true }
	Cast(spells.lifebloom.castId)
	same("and without, it doesn't", Met("noEfflorescence"), "noEfflorescence")
	world.lacks = { [spells.efflorescence.id] = true }
	Tick()
	same("Without the talent, nothing is missing", Met("noEfflorescence"), "")
	world.lacks = {}
	Cast(spells.incarnationTreeOfLife.castId)
	same("Incarnation shows in the healing forms", Met("incarnation", "incarnationEnd"), "incarnation")
	check("and its text counts down", IsTimed("$incarnationTime"))
	for _, formId in ipairs({ TREE, TREANT }) do
		Shift(formId)
		same("also in form " .. formId, Met("incarnation", "noEfflorescence", "clearcasting"), "incarnation noEfflorescence clearcasting")
	end
	Shift(CAT)
	same("and in no other", Met("incarnation", "noEfflorescence", "clearcasting"), "")
	Shift(nil)
	Tick(Remaining("incarnationTreeOfLife") - 2)
	same("Its last seconds are the ending", Met("incarnation", "incarnationEnd"), "incarnation incarnationEnd")
	Tick(3)
	same("and it ends", Met("incarnation", "incarnationEnd"), "")

	-- What Reforestation grants comes with the form, and without a cast.
	local granted, lengthened = spells.reforestation.duration, spells.potentEnchantments.attributes.durationMod
	world.lacks = { [spells.potentEnchantments.id] = true }
	Shift(TREE)
	same("Reforestation's Incarnation shows", Met("incarnation"), "incarnation")
	same("for its own time", math.floor(Remaining("incarnationTreeOfLife") + 0.1), granted)
	Tick(4)
	Shift(nil)
	Tick(1)
	Shift(TREE)
	check("and taking the form again doesn't start it over", Remaining("incarnationTreeOfLife") < granted - 5, Remaining("incarnationTreeOfLife"))
	Tick(granted)
	same("so it ends", Met("incarnation"), "")
	stubs.fireEventWith("UPDATE_SHAPESHIFT_FORM")
	Tick()
	same("also while the form stays", Met("incarnation"), "")
	Shift(nil)
	world.lacks = {}
	Shift(TREE)
	same("Potent Enchantments lengthens it", math.floor(Remaining("incarnationTreeOfLife") + 0.1), granted + lengthened)
	Tick(granted + lengthened)
	Shift(nil)
	-- The form can come before its cast is reported.
	Shift(TREE)
	Cast(spells.incarnationTreeOfLife.castId)
	same("A cast has its whole time", math.floor(Remaining("incarnationTreeOfLife") + 0.1), spells.incarnationTreeOfLife.duration)
	Tick(spells.incarnationTreeOfLife.duration)
	Shift(nil)
	-- While Incarnation runs, only the Swiftmend that leaves no stack tells of a grant.
	world.lacks = { [spells.potentEnchantments.id] = true }
	local function Swiftmend(stacksFirst, leavesNone)
		if stacksFirst and not leavesNone then
			stubs.fireEventWith("SPELL_UPDATE_COOLDOWN", spells.reforestation.buffId)
		end
		Cast(spells.swiftmend.castId)
		if not stacksFirst and not leavesNone then
			stubs.fireEventWith("SPELL_UPDATE_COOLDOWN", spells.reforestation.buffId)
		end
		Tick(0.05)
	end
	---Whether it follows what came just before it, instead of a global cooldown later, is the third argument.
	local function Lengthens(...)
		Tick(select(3, ...) and 0 or 1)
		local before = Remaining("incarnationTreeOfLife")
		Swiftmend(...)
		return math.floor(Remaining("incarnationTreeOfLife") - before + 0.5)
	end
	Shift(TREE)
	Tick(granted)
	Shift(nil)
	for i = 1, spells.reforestation.maxStacks do
		Swiftmend(i % 2 == 0)
		Tick(1)
	end
	Cast(spells.incarnationTreeOfLife.castId)
	Shift(TREE)
	Tick(3)
	same("Reforestation lengthens a running Incarnation", Lengthens(false, true), granted)
	same("and only once", Lengthens(false, true), 0)
	for i = 1, spells.reforestation.maxStacks do
		same("A Swiftmend that leaves a stack adds nothing, " .. i, Lengthens(i % 2 == 0), 0)
	end
	Tick(spells.incarnationTreeOfLife.duration + granted)
	Shift(nil)
	-- With the form a moment after the cast, or before it.
	Swiftmend(false, true)
	Shift(TREE)
	same("A grant counts once when its form comes late", math.floor(Remaining("incarnationTreeOfLife") + 0.5), granted)
	Tick(granted)
	Shift(nil)
	for _ = 1, spells.reforestation.maxStacks do
		Swiftmend(false)
		Tick(1)
	end
	Shift(TREE)
	Swiftmend(false, true)
	same("or before its cast", math.floor(Remaining("incarnationTreeOfLife") + 0.5), granted)
	Tick(granted)
	Shift(nil)
	-- The stacks aren't known after a loading screen or a death.
	Die()
	stubs.fireEvents("PLAYER_ALIVE", ctx.addonName)
	Cast(spells.incarnationTreeOfLife.castId)
	Shift(nil)
	Tick(spells.incarnationTreeOfLife.duration)
	for _ = 1, spells.reforestation.maxStacks do
		Swiftmend(false)
		Tick(1)
	end
	world.formId = TREE
	stubs.fireEventWith("UPDATE_SHAPESHIFT_FORM")
	Cast(spells.incarnationTreeOfLife.castId)
	same("Incarnation's own form leaves the stacks alone", Lengthens(false, true), granted)
	Tick(spells.incarnationTreeOfLife.duration + granted)
	Shift(nil)
	Die()
	stubs.fireEvents("PLAYER_ALIVE", ctx.addonName)
	Cast(spells.incarnationTreeOfLife.castId)
	stubs.fireEventWith("SPELL_UPDATE_COOLDOWN", spells.reforestation.buffId)
	world.now = world.now + 0.02
	same("Without known stacks, a stack just before its cast adds nothing", Lengthens(false, true, true), 0)
	Tick(1)
	same("Without known stacks, one that leaves a stack adds nothing", Lengthens(false), 0)
	same("and one that leaves none does", Lengthens(false, true), granted)
	Tick(spells.incarnationTreeOfLife.duration + granted)
	world.lacks = { [spells.reforestation.id] = true }
	Shift(TREE)
	same("Without Reforestation, the form grants nothing", Met("incarnation"), "")
	Swiftmend(false, true)
	same("nor does a Swiftmend", Met("incarnation"), "")
	Shift(nil)
	world.lacks = {}
	world.formId = TREE
	Switch(GUARDIAN, TREE)
	Switch(RESTORATION, TREE)
	stubs.fireEventWith("UPDATE_SHAPESHIFT_FORM")
	Tick()
	same("Nor does one that was already there", Met("incarnation"), "")
	Shift(nil)

	-- Guardian.
	Switch(GUARDIAN, BEAR)
	same("Guardian's $resource is Mana in Moonkin Form", Resources(), "$energy $rage $mana $mana")
	Shift(BEAR)
	specSettings.endOf.berserk.mode, specSettings.endOf.berserk.timeMax = "time", 3
	Cast(spells.berserk.castId)
	same("Berserk shows", Met("berserk", "berserkEnd") .. Remaining("berserk"), "berserk" .. spells.berserk.duration)
	same("and its text goes by both names", Valid("$berserkTime", "$incarnationTime"), "$berserkTime $incarnationTime")
	Tick(spells.berserk.duration - 2)
	same("Its last seconds are the ending", Met("berserk", "berserkEnd", "borderOvercap"), "berserk berserkEnd borderOvercap")
	Shift(CAT)
	same("which rests while another bar has Rage's place", Met("berserk", "berserkEnd", "borderOvercap"), "berserk")
	Shift(BEAR)
	Cast(spells.incarnationGuardianOfUrsoc.castId)
	Tick(5)
	same("Incarnation counts as Berserk", Met("berserk", "berserkEnd") .. math.floor(Compared("$berserkTime")), "berserk" .. math.floor(Remaining("incarnationGuardianOfUrsoc")))
	Tick(30)
	same("and ends", Met("berserk") .. Valid("$berserkTime"), "")

	local ironfur, seven, longer = spells.ironfur.id, spells.ironfur.baseDuration, spells.ursocsEndurance.attributes.durationMod
	local node = barGroups.ironfur:GetNode(1)
	local span, cleared, lines = nil, 0, 0
	local SetTimerDuration, ClearTimerDuration = node.SetTimerDuration, node.ClearTimerDuration
	node.SetTimerDuration = function(self, duration, ...)
		span = duration
		return SetTimerDuration(self, duration, ...)
	end
	node.ClearTimerDuration = function(self, ...)
		cleared = cleared + 1
		return ClearTimerDuration(self, ...)
	end
	local gaps = {}
	local AnchorThresholdToFillEdge = Threshold.AnchorThresholdToFillEdge
	function Threshold:AnchorThresholdToFillEdge(onNode, line, gap, maximum, ...)
		if onNode == node then
			gaps[line] = gap / maximum
			lines = lines + 1
		end
		return AnchorThresholdToFillEdge(self, onNode, line, gap, maximum, ...)
	end
	local function ShownLines()
		local shown = 0
		for _, line in ipairs(node:GetThresholds()) do
			shown = shown + (line:IsShown() and 1 or 0)
		end
		return shown
	end
	world.lacks = { [spells.ursocsEndurance.id] = true, [spells.guardianOfElune.id] = true }
	-- Without a rounding error or a border, either of which can have every line drawn again.
	world.now, node.border = math.ceil(world.now), 0
	Cast(ironfur)
	same("Ironfur has its duration", Remaining("ironfur"), seven)
	check("The client drains its bar", span ~= nil and span.startTime == world.now and span.endTime == world.now + seven)
	same("with a line for it", ShownLines(), 1)
	Tick(2)
	lines, span = 0, nil
	Tick(0.25)
	check("An update without news draws nothing", lines == 0 and span == nil, lines)
	node:SetMinMax(0, 1)
	node:SetValue(0, false)
	Tick(0.25)
	check("After a layout it is drawn again", lines == 1 and span ~= nil, lines)
	Cast(ironfur)
	local first = node:GetThresholds()[1]
	check("Another one gets its line at the first one's end", ShownLines() == 2 and Text("$ironfurStacks") == 2 and gaps[first] == 2.5 / seven, gaps[first])
	Tick(0.5)
	Cast(ironfur)
	check("Each new one moves the others' lines", ShownLines() == 3 and gaps[first] == 3 / seven, gaps[first])
	Tick(seven - 3)
	same("which goes with it", ShownLines() .. " " .. Text("$ironfurStacks"), "2 2")
	cleared = 0
	Tick(3)
	check("and the bar is empty after the last", ShownLines() == 0 and cleared == 1 and Valid("$ironfurStacks", "$ironfurTime", "$ironfurNextStackTime") == "", cleared)
	world.lacks = { [spells.guardianOfElune.id] = true }
	Cast(ironfur)
	same("Ursoc's Endurance lengthens it", Remaining("ironfur"), seven + longer)
	Cast(spells.mangle.id)
	Cast(ironfur)
	same("Mangle does nothing without Guardian of Elune", Remaining("ironfur"), seven + longer)
	world.lacks = {}
	Cast(spells.mangle.id)
	Cast(ironfur)
	same("With it, the next Ironfur is longer", Remaining("ironfur"), seven + longer + spells.guardianOfElune.attributes.durationMod)
	check("which keeps the text current", Class:HasActiveTimers())
	Tick(11)
	Cast(ironfur)
	same("and only that one", Remaining("ironfur"), seven + longer)
	Cast(spells.mangle.id)
	Cast(spells.frenziedRegeneration.id)
	Cast(ironfur)
	same("Frenzied Regeneration uses it up too", Remaining("ironfur"), seven + longer)
	check("and has charges, which its line goes by", spells.frenziedRegeneration.hasCharges)
	Tick(20)
	Cast(ironfur)
	Die()
	Tick()
	same("Death ends Ironfur", ShownLines() .. " " .. Text("$ironfurStacks"), "0 0")
	-- An application that runs in another specialization is still there afterward, and one that ran out isn't.
	Cast(ironfur)
	Switch(FERAL, CAT)
	same("Clearcasting is gone after two changes of specialization", Met("clearcasting"), "")
	world.now = world.now + 60
	Switch(GUARDIAN, BEAR)
	same("Ironfur ran out while another specialization was played", ShownLines() .. " " .. Text("$ironfurStacks"), "0 0")

	-- Turned off, a specialization listens to nothing.
	Switch(FERAL, CAT)
	TRB.Data.settings.core.enabled.druid.feral = false
	Class:EventRegistration()
	Cast(spells.incarnationAvatarOfAshamane.castId)
	same("A specialization that is off follows no cast", Remaining("incarnationAvatarOfAshamane"), 0)
	TRB.Data.settings.core.enabled.druid.feral = true
	Class:EventRegistration()
	Cast(spells.incarnationAvatarOfAshamane.castId)
	check("and does again once it is on", Remaining("incarnationAvatarOfAshamane") > 0)

	-- The options list Max Bite and each bar's Overcap, whose colors step along a power, apart from the others.
	local gradients = {}
	local Indicators, Tabs = TRB.Functions.OptionsUi.Indicators, TRB.Functions.OptionsUi.Tabs
	local GenerateIndicatorColorsPanel = Indicators.GenerateIndicatorColorsPanel
	function Indicators:GenerateIndicatorColorsPanel(parent, controls, spec, classId, specId, yCoord, config)
		for _, def in ipairs(config.gradientDefs or {}) do
			gradients[#gradients + 1] = def.key
		end
		return GenerateIndicatorColorsPanel(self, parent, controls, spec, classId, specId, yCoord, config)
	end
	TRB.Details.addonData.optionsPanelFinished = true
	TRB.Options:ConstructOptionsPanel()
	Tabs:EnsureTabConstructed(Tabs.sectionedPanels.DRUID_feral, "indicatorColors")
	same("Feral's options list the stepped colors apart", table.concat(gradients, " "), "maxBite borderOvercap rageOvercap")
end

return hooks
