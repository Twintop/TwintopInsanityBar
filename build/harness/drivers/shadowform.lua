-- Checks the Forever, Classic, and TBC Priest's Shadowform: its buff following the shapeshift form, the In Shadowform Color
-- Indicator, and the border, text, and Not Active copies the defaults seed, all off without the talent.
local desktop = _G --[[@as table<string, any>]]
local debug = desktop.debug
local parity = desktop.require("drivers.parity")

local hooks = {}
local SHADOWFORM, SHADOWFORM_FORM, OTHER_FORM = 15473, 28, 5
local IN_COLOR, OUT_COLOR = "FF763BAF", "FFFF0000"
local BORDER_COLOR, TEXT_COLOR = "FF431863", "FFC2A3E0"

-- The test clock, the frames the addon made, the fill colors a draw painted, the shapeshift form, the auras, and the redraws asked for.
local drv = { now = 1000, frames = {}, fills = {}, borders = {}, formId = nil, auras = {}, redraws = 0 }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	local G = desktop
	local innerCreate = G.CreateFrame
	G.CreateFrame = function(...)
		local frame = innerCreate(...)
		drv.frames[#drv.frames + 1] = frame
		return frame
	end
	G.GetTime = function() return drv.now end
	G.GetShapeshiftFormID = function() return drv.formId end
	G.C_UnitAuras.GetPlayerAuraBySpellID = function(spellId) return drv.auras[spellId] end
	G.issecrettable = function(t) return type(t) == "table" and rawget(t, "secret") == true end
end

function hooks.afterLoad(ctx)
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup before optionsPanelFinished.
	ctx.TRB.Functions.News.Init = function() end
	local Color = ctx.TRB.Functions.Color
	local applyFill = Color.ApplyFillColor
	Color.ApplyFillColor = function(self, node, colorEntry, ...)
		local color = type(colorEntry) == "table" and colorEntry.color or colorEntry
		if color ~= nil then drv.fills[color] = true end
		return applyFill(self, node, colorEntry, ...)
	end
	-- The mana bar's border color as the indicators left it, by a pass that resolved it or one that kept it.
	local function ReadBorder(barColorMap)
		local border = barColorMap ~= nil and barColorMap.resourceBar ~= nil and barColorMap.resourceBar.border or nil
		if border ~= nil then drv.borders[border] = true end
	end
	local isIndicatorPassCurrent, resolveIndicatorPass = Color.IsIndicatorPassCurrent, Color.ResolveIndicatorPass
	Color.IsIndicatorPassCurrent = function(self, sharedColors, conditionMap, barColorMap, ...)
		local isCurrent = isIndicatorPassCurrent(self, sharedColors, conditionMap, barColorMap, ...)
		if isCurrent then
			ReadBorder(barColorMap)
		end
		return isCurrent
	end
	Color.ResolveIndicatorPass = function(self, sharedColors, barColorMap, ...)
		resolveIndicatorPass(self, sharedColors, barColorMap, ...)
		ReadBorder(barColorMap)
	end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local Settings = TRB.Functions.Settings
	local Table = TRB.Functions.Table
	local errors = 0
	local function check(label, ok)
		print((ok and "PASS " or "FAIL ") .. label)
		if not ok then
			errors = errors + 1
		end
	end
	local function try(label, fn)
		local ok, err = xpcall(fn, function(e) return debug.traceback(tostring(e), 2) end)
		if not ok then
			errors = errors + 1
			print("DRIVER ERROR " .. label .. "\n    " .. tostring(err):gsub("\n", "\n    "))
		end
	end
	local function IndexOf(list, key)
		for i, k in ipairs(list or {}) do
			if k == key then return i end
		end
		return nil
	end

	TRB.Functions.Bar.UpdateHealthBar = function() end
	-- Only the indicator checks draw, through the real update; a form change's own redraw is counted.
	local triggerUpdates = TRB.Functions.Class.TriggerResourceBarUpdates
	TRB.Functions.Class.TriggerResourceBarUpdates = function() drv.redraws = drv.redraws + 1 end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_SETUP_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end
	check("the deferred setup finishes", TRB.Details.addonData.optionsPanelFinished == true)

	if TRB.Flavor.id == "mainline" or ctx.classId ~= 5 then
		local seeded = false
		for _, entry in ipairs(TRB.Functions.Character:GetSpecRegistryEntriesOrdered()) do
			local defaults = entry.classId == ctx.classId and Settings:GetDefaultSharedIndicators(entry.compositeKey) or nil
			seeded = seeded or (defaults ~= nil and defaults.indicatorColors ~= nil and defaults.indicatorColors.shadowform ~= nil)
		end
		check("only a Forever, Classic, or TBC Priest has the In Shadowform Color Indicator", not seeded)
		return errors
	end

	local runtime = TRB.Templates.Runtime.installed
	local Class = TRB.Functions.Class
	local snapshot = TRB.Data.snapshotData.snapshots[SHADOWFORM]
	local buff = snapshot ~= nil and snapshot.buff or nil
	check("Shadowform has a snapshot whose buff is always simple", buff ~= nil and buff.alwaysSimple == true)
	local talents = runtime.talents
	check("the runtime has talents", talents ~= nil)
	if buff == nil or talents == nil then
		return errors
	end

	-- The defaults: the built-in, then its border and text copies, then the copy with Not Active on.
	local shared = TRB.Data.settings.priest.general.colors.shared
	local defaults = Settings:GetDefaultSharedIndicators(TRB.Data.character.compositeKey)
	local own, copy = shared.indicatorColors.shadowform, shared.indicatorColors.shadowformNotActive
	local listed = #shared.nodeOrder
	local borderCopy, textCopy = shared.indicatorColors.shadowformBorder, shared.indicatorColors.shadowformText
	check("In Shadowform and its three copies are listed last by default", shared.nodeOrder[listed - 3] == "shadowform" and shared.nodeOrder[listed - 2] == "shadowformBorder"
		and shared.nodeOrder[listed - 1] == "shadowformText" and shared.nodeOrder[listed] == "shadowformNotActive")
	check("a copy is dark purple on the mana bar border", borderCopy ~= nil and borderCopy.enabled == true and borderCopy.color == BORDER_COLOR and borderCopy.copyOf == "shadowform"
		and borderCopy.modifiers == nil and borderCopy.targets.resourceBar ~= nil and borderCopy.targets.resourceBar.border == true and borderCopy.targets.resourceBar.bar == false)
	local textCopyBar = textCopy ~= nil and textCopy.targets.resourceBar or {}
	check("a copy is pale purple on the Current Mana text", textCopy ~= nil and textCopy.enabled == true and textCopy.color == TEXT_COLOR and textCopy.copyOf == "shadowform"
		and textCopy.modifiers == nil and textCopy.targets.text ~= nil and textCopy.targets.text.current == true and not (textCopyBar.bar or textCopyBar.border or textCopyBar.background))
	check("In Shadowform is purple on the mana bar fill", own ~= nil and own.enabled == true and own.color == IN_COLOR and own.copyOf == nil
		and own.modifiers == nil and own.targets.resourceBar ~= nil and own.targets.resourceBar.bar == true)
	check("its copy is red on the mana bar fill, with Not Active on", copy ~= nil and copy.enabled == true and copy.color == OUT_COLOR and copy.copyOf == "shadowform"
		and copy.modifiers ~= nil and copy.modifiers.notActive == true and copy.targets.resourceBar ~= nil and copy.targets.resourceBar.bar == true)
	if own == nil or copy == nil or defaults == nil then
		return errors
	end

	---Runs the form watcher's handler for an event; Forms.lua creates its frame.
	local function Fire(event, ...)
		local args = { ... }
		for _, frame in ipairs(drv.frames) do
			local scripts = rawget(frame, "__scripts")
			local events = rawget(frame, "__events")
			local fn = scripts ~= nil and scripts.OnEvent or nil
			if fn ~= nil and events ~= nil and events[event] and debug.getinfo(fn, "S").source:find("Forms%.lua$") then
				try(event, function() fn(frame, event, unpack(args)) end)
			end
		end
	end
	local function SetForm(formId)
		drv.formId = formId
		Fire("UPDATE_SHAPESHIFT_FORM")
	end
	local function Learn(learned)
		talents.talents[SHADOWFORM] = learned and TRB.Classes.Talent:New(SHADOWFORM, 1, 1) or nil
		stubs.fireEvents("SPELLS_CHANGED", ctx.addonName)
	end
	---A player aura change: every tracked buff reads its aura again, which combat hides.
	local function RefreshBuffs()
		try("RefreshAllBuffs", function() TRB.Data.snapshotData:RefreshAllBuffs() end)
	end
	-- The login's render transition runs on the stubs' wall clock and would skip the draws.
	TRB.Functions.Bar.IsRenderTransitionActive = function() return false end
	---Whether the real update painted the In Shadowform color and its copy's on a fill.
	local function Draw()
		wipe(drv.fills)
		wipe(drv.borders)
		try("power", function() TRB.Functions.Character:UpdateResourceValues() end)
		try("draw", function() triggerUpdates() end)
		return drv.fills[IN_COLOR] == true, drv.fills[OUT_COLOR] == true
	end
	---Whether the last draw gave the border and the Current Mana text their copies' colors.
	local function BorderAndText()
		local mana = TRB.Data.lookup ~= nil and TRB.Data.lookup["$mana"] or nil
		return type(mana) == "string" and mana:sub(1, 10) == "|c" .. TEXT_COLOR, drv.borders[BORDER_COLOR] == true
	end

	-- Without the talent both rows stay off, in Shadowform or out of it.
	Learn(false)
	local inPainted, outPainted = Draw()
	check("without the talent, neither row paints out of Shadowform", not buff.isActive and not inPainted and not outPainted)
	SetForm(SHADOWFORM_FORM)
	inPainted, outPainted = Draw()
	check("nor in it, though its buff is tracked", buff.isActive and not inPainted and not outPainted)
	local textPainted, borderPainted = BorderAndText()
	check("and the border and text copies stay off too", not textPainted and not borderPainted)
	SetForm(nil)

	-- With it, the copy paints out of Shadowform and the built-in in it.
	Learn(true)
	inPainted, outPainted = Draw()
	check("with the talent and out of Shadowform, the copy paints the fill red", not buff.isActive and outPainted and not inPainted)
	drv.redraws = 0
	SetForm(SHADOWFORM_FORM)
	check("entering Shadowform tracks its buff and redraws the bar", buff.isActive and drv.redraws == 1)
	inPainted, outPainted = Draw()
	check("and In Shadowform paints the fill purple", inPainted and not outPainted)
	textPainted, borderPainted = BorderAndText()
	check("its copies paint the border dark purple and the Current Mana text pale purple", textPainted and borderPainted)
	SetForm(SHADOWFORM_FORM)
	check("a form event that changes nothing doesn't redraw", buff.isActive and drv.redraws == 1)
	RefreshBuffs()
	check("an aura refresh that can't read the buff, as in combat, leaves it up", buff.isActive)
	SetForm(OTHER_FORM)
	check("another form ends it and redraws", not buff.isActive and drv.redraws == 2)
	inPainted, outPainted = Draw()
	check("and the copy paints again", outPainted and not inPainted)
	textPainted, borderPainted = BorderAndText()
	check("while the border and text go back to their own colors", not textPainted and not borderPainted)
	SetForm(SHADOWFORM_FORM)
	SetForm(nil)
	check("leaving every form ends it too", not buff.isActive)
	Learn(false)
	inPainted, outPainted = Draw()
	check("dropping the talent turns the copy off", not inPainted and not outPainted)
	Learn(true)

	-- An aura read can mark the buff before the form event arrives, and would end it on the first read combat hides.
	drv.auras[SHADOWFORM] = { spellId = SHADOWFORM, auraInstanceID = 201, applications = 0, expirationTime = 0, duration = 0 }
	drv.formId = SHADOWFORM_FORM
	RefreshBuffs()
	check("an aura read marks the buff before the form event", buff.isActive and not buff.isCustom)
	Fire("UPDATE_SHAPESHIFT_FORM")
	drv.auras = {}
	RefreshBuffs()
	check("which the form takes over, so losing sight of the aura doesn't end it", buff.isActive and buff.isCustom)
	SetForm(nil)

	-- Login and reload: the form event comes before the spell set, so CheckCharacter reads the form.
	local spellsData = TRB.Data.spellsData
	TRB.Data.spellsData = nil
	SetForm(SHADOWFORM_FORM)
	TRB.Data.spellsData = spellsData
	check("before the spell set loads, a form event tracks nothing", not buff.isActive)
	try("CheckCharacter", function() Class:CheckCharacter() end)
	check("and the next CheckCharacter reads the form", buff.isActive)
	SetForm(nil)

	-- Settings: an older save gets both rows after its own, and a copy the user made keeps its own key's settings.
	local function Merged(saved)
		local merged = Table:Merge({ colors = { shared = Table:DeepCopy(defaults) } }, { colors = { shared = Table:DeepCopy(saved) } })
		Settings:ReconcileSharedIndicators(merged, defaults)
		return merged
	end
	local older = {
		nodeOrder = { "custom_1", "innerFire", "copy_1" },
		indicatorColors = {
			innerFire = Table:DeepCopy(shared.indicatorColors.innerFire),
			custom_1 = { custom = { conditions = {} }, color = "FF010203", enabled = false, targets = {} },
			copy_1 = { copyOf = "innerFire", color = "FF040506", enabled = false, targets = {} },
		},
	}
	local merged = Merged(older)
	local mergedShared = merged.colors.shared
	local count = #mergedShared.nodeOrder
	check("a save from before the rows gets all four after its own", count == 7 and mergedShared.nodeOrder[1] == "custom_1" and mergedShared.nodeOrder[3] == "copy_1"
		and (IndexOf(mergedShared.nodeOrder, "shadowform") or 0) > 3 and (IndexOf(mergedShared.nodeOrder, "shadowformBorder") or 0) > 3
		and (IndexOf(mergedShared.nodeOrder, "shadowformText") or 0) > 3 and (IndexOf(mergedShared.nodeOrder, "shadowformNotActive") or 0) > 3)
	local seededCopy = mergedShared.indicatorColors.shadowformNotActive
	check("with the border and text copies seeded", mergedShared.indicatorColors.shadowformBorder ~= nil and mergedShared.indicatorColors.shadowformBorder.color == BORDER_COLOR
		and mergedShared.indicatorColors.shadowformText ~= nil and mergedShared.indicatorColors.shadowformText.targets.text.current == true)
	check("seeded from the defaults", mergedShared.indicatorColors.shadowform ~= nil and mergedShared.indicatorColors.shadowform.color == IN_COLOR
		and seededCopy ~= nil and seededCopy.copyOf == "shadowform" and seededCopy.color == OUT_COLOR and seededCopy.modifiers.notActive == true)
	local earlier = {
		nodeOrder = { "innerFire", "shadowform", "shadowformNotActive" },
		indicatorColors = {
			innerFire = Table:DeepCopy(shared.indicatorColors.innerFire),
			shadowform = Table:DeepCopy(shared.indicatorColors.shadowform),
			shadowformNotActive = Table:DeepCopy(shared.indicatorColors.shadowformNotActive),
		},
	}
	local earlierShared = Merged(earlier).colors.shared
	check("a save that already had the fill and Not Active rows gains the border and text rows", #earlierShared.nodeOrder == 5
		and earlierShared.nodeOrder[1] == "innerFire" and IndexOf(earlierShared.nodeOrder, "shadowform") ~= nil and IndexOf(earlierShared.nodeOrder, "shadowformNotActive") ~= nil
		and IndexOf(earlierShared.nodeOrder, "shadowformBorder") ~= nil and IndexOf(earlierShared.nodeOrder, "shadowformText") ~= nil
		and earlierShared.indicatorColors.shadowformBorder.enabled == true and earlierShared.indicatorColors.shadowformText.targets.text.current == true)
	check("and a copy it already had keeps its built-in, with no Not Active", mergedShared.indicatorColors.copy_1.copyOf == "innerFire"
		and mergedShared.indicatorColors.copy_1.modifiers == nil)

	Settings:ClearUserIndicatorsForMerge(merged, { colors = { shared = { indicatorColors = {} } } })
	check("a merging profile piece drops the numbered copy and keeps the seeded one", mergedShared.indicatorColors.copy_1 == nil
		and IndexOf(mergedShared.nodeOrder, "copy_1") == nil and mergedShared.indicatorColors.shadowformNotActive ~= nil
		and IndexOf(mergedShared.nodeOrder, "shadowformNotActive") ~= nil)

	local deleted = Table:DeepCopy(mergedShared)
	table.remove(deleted.nodeOrder, IndexOf(deleted.nodeOrder, "shadowformNotActive"))
	deleted.removed = { shadowformNotActive = true }
	deleted.indicatorColors.shadowformNotActive.enabled = false
	deleted.indicatorColors.shadowformNotActive.targets = { resourceBar = { bar = false, border = false, background = false } }
	deleted.indicatorColors.shadowformNotActive.modifiers = { notActive = false }
	local afterLogin = Merged(deleted).colors.shared
	check("a deleted copy stays out, off, and untargeted through a login", IndexOf(afterLogin.nodeOrder, "shadowformNotActive") == nil
		and afterLogin.indicatorColors.shadowformNotActive.enabled == false and afterLogin.indicatorColors.shadowformNotActive.targets.resourceBar.bar == false)
	check("and Not Active saved off stays off", afterLogin.indicatorColors.shadowformNotActive.modifiers.notActive == false)

	return errors
end

return hooks
