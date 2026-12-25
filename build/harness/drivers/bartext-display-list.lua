-- Checks that a bar text pass draws exactly the enabled entries on showing anchors, through every change to the
-- entry list and to an anchor's visibility (settings in harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	-- Brewmaster's and Evoker's ticks read these.
	desktop.UnitStagger = function() return 0 end
	desktop.UnitPartialPower = function() return 0 end
end

-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local stubs = ctx.stubs
	local errors = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail) and (" (" .. tostring(detail) .. ")") or ""))
		if not ok then
			errors = errors + 1
		end
	end

	TRB.Functions.Bar.UpdateHealthBar = function() end
	TRB.Functions.Bar.IsRenderTransitionActive = function() return false end
	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_SETUP_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end

	local BarText = TRB.Functions.BarText
	local barGroups = TRB.Frames.barGroups
	local cache = TRB.Data.specCache[TRB.Data.character.compositeKey]
	if not TRB.Data.specSupported or barGroups == nil or barGroups.primary == nil or barGroups.castbar == nil or cache == nil then
		check("the specialization has a main bar and a cast bar", false)
		print(string.format("DRIVER bartext-display-list: %d failures", errors))
		return errors
	end
	local settings = cache.settings
	local displayText = settings.displayText

	---A bar text entry showing whether the character is in combat, which the checks flip to see who redraws.
	---@param anchor string
	---@param label string
	local function Entry(anchor, label)
		local entry = TRB.Functions.Settings:LoadDefaultOtherBarTextSettings(anchor, label, "$inCombat", "CENTER", 12, true)
		entry.text = label .. "=$inCombat"
		return entry
	end
	local screenA, castbarB, screenC, resourceD = Entry("UIParent", "a"), Entry("CastBar", "b"), Entry("UIParent", "c"), Entry("Resource", "d")
	local list = { screenA, castbarB, screenC, resourceD }
	displayText.barText = list

	---Rebuilds the text frames as the options do after the entry list changes.
	local function Rebuild()
		TRB.Data.activeVariables = nil
		BarText:CreateBarTextFrames()
	end
	---@param refreshText boolean?
	local function Pass(refreshText)
		TRB.Data.lookupDirty = true
		BarText:UpdateResourceBarText(settings, refreshText ~= false)
	end
	---@param inCombat boolean
	---@param refreshText boolean?
	local function Combat(inCombat, refreshText)
		TRB.Data.character.inCombat = inCombat
		Pass(refreshText)
	end
	---@param index integer
	---@return string
	local function Text(index)
		local frame = TRB.Frames.textFrames[index]
		return frame ~= nil and frame.font ~= nil and frame.font:GetText() or ""
	end
	---Whether an entry's text frame reads its label with this combat state.
	---@param index integer
	---@param label string
	---@param inCombat boolean
	local function Reads(index, label, inCombat)
		return string.find(Text(index), label .. "=" .. tostring(inCombat), 1, true) ~= nil
	end
	---@param index integer
	local function Blank(index)
		TRB.Frames.textFrames[index].font:SetText("")
	end
	---@param groupKey string
	---@param shown boolean
	local function ShowGroup(groupKey, shown)
		local group = barGroups[groupKey]
		if shown then
			group:Show()
			group:GetNode(1):Show()
		else
			group:Hide()
		end
	end

	ShowGroup("primary", true)
	ShowGroup("castbar", false)
	Rebuild()
	Combat(false)
	check("entries on the screen and on a showing bar draw", Reads(1, "a", false) and Reads(3, "c", false) and Reads(4, "d", false),
		Text(1) .. " | " .. Text(3) .. " | " .. Text(4))
	check("an entry on a hidden bar is not drawn", Text(2) == "", Text(2))

	Combat(true)
	check("a changed value redraws every showing entry", Reads(1, "a", true) and Reads(3, "c", true) and Reads(4, "d", true))
	check("a changed value leaves the hidden bar's entry alone", Text(2) == "", Text(2))

	-- Hide and show.
	ShowGroup("castbar", true)
	Pass()
	check("a bar that shows draws its entry", Reads(2, "b", true), Text(2))
	Blank(2)
	Pass()
	check("an unchanged entry on a showing bar is not rewritten", Text(2) == "", Text(2))
	ShowGroup("castbar", false)
	Pass()
	ShowGroup("castbar", true)
	Pass()
	check("a bar that hid and shows again rewrites its entry, unchanged or not", Reads(2, "b", true), Text(2))
	ShowGroup("primary", false)
	Combat(false)
	check("a hidden main bar's entry holds its text", Reads(4, "d", true) and Reads(1, "a", false), Text(4))
	ShowGroup("primary", true)
	Pass()
	check("the main bar's entry catches up when the bar shows", Reads(4, "d", false), Text(4))

	-- A fading cast bar holds its text.
	local castbar = TRB.Functions.Castbar
	castbar.fadeOutStart = 1
	check("the cast bar reads as fading", castbar:IsFadingOut() == true)
	Combat(true)
	check("text on a fading bar holds its last value", Reads(2, "b", false) and Reads(1, "a", true), Text(2))
	castbar.fadeOutStart = nil
	Pass()
	check("text on the bar updates once the fade ends", Reads(2, "b", true), Text(2))
	-- The pass after a self-driven bar ends is forced through, so spend it before the next checks.
	Pass()

	-- Only screen text is drawn while no bar renders.
	Combat(false, false)
	check("screen text draws while no bar renders", Reads(1, "a", false) and Reads(3, "c", false))
	check("bar text waits while no bar renders", Reads(4, "d", true) and Reads(2, "b", true), Text(4) .. " | " .. Text(2))
	Pass()
	check("bar text catches up on the next rendered pass", Reads(4, "d", false) and Reads(2, "b", false))

	-- The Enabled checkbox: the options clear the active variables.
	screenC.enabled = false
	TRB.Data.activeVariables = nil
	Combat(true)
	check("a disabled entry stops drawing", Reads(3, "c", false) and Reads(1, "a", true), Text(3))
	screenC.enabled = true
	TRB.Data.activeVariables = nil
	Pass()
	check("an entry enabled again draws", Reads(3, "c", true), Text(3))

	-- Bound to Bar: the options reposition the one entry.
	ShowGroup("castbar", false)
	Pass()
	castbarB.position.relativeToFrame = "UIParent"
	check("an entry moved to the screen repositions", BarText:RepositionBarTextEntry(2) == true)
	Combat(false)
	check("an entry moved from a hidden bar to the screen draws", Reads(2, "b", false), Text(2))
	castbarB.position.relativeToFrame = "CastBar"
	BarText:RepositionBarTextEntry(2)
	Combat(true)
	check("an entry moved back to the hidden bar stops drawing", Reads(2, "b", false) and Reads(1, "a", true), Text(2))

	-- A new entry: the options rebuild the text frames.
	local screenE = Entry("UIParent", "e")
	list[#list + 1] = screenE
	Rebuild()
	Pass()
	check("an added entry draws", Reads(5, "e", true), Text(5))
	list[6] = Entry("UIParent", "f")
	Pass()
	check("an entry added with nothing rebuilt draws", Reads(6, "f", true) and Reads(1, "a", true), Text(6))
	list[6] = nil
	Rebuild()
	Pass()
	check("the entries before it draw again after the rebuild", Reads(1, "a", true) and Reads(3, "c", true) and Reads(4, "d", true))

	-- Entries reordered in place, which only the text frame rebuild announces.
	list[1], list[5] = list[5], list[1]
	BarText:CreateBarTextFrames()
	Pass()
	check("entries reordered in place draw in their new places", Reads(1, "e", true) and Reads(5, "a", true), Text(1) .. " | " .. Text(5))
	list[1], list[5] = list[5], list[1]
	Rebuild()
	Pass()

	-- Another list of the same length, as a recomposed display text is.
	local swapped = { Entry("UIParent", "v"), Entry("UIParent", "w"), Entry("UIParent", "x"), Entry("UIParent", "y"), Entry("UIParent", "z") }
	displayText.barText = swapped
	Combat(false)
	check("a replaced list of the same length draws its own entries",
		Reads(1, "v", false) and Reads(2, "w", false) and Reads(3, "x", false) and Reads(4, "y", false) and Reads(5, "z", false),
		Text(1) .. " | " .. Text(2))
	displayText.barText = list
	Rebuild()
	Pass()

	-- A reset frame cache, as a form change leaves it: every showing entry is written again.
	Blank(1)
	Blank(4)
	Pass()
	check("unchanged entries are not rewritten", Text(1) == "" and Text(4) == "")
	TRB.Data.cache.values.frame = {}
	Pass()
	check("a reset frame cache rewrites every showing entry", Reads(1, "a", false) and Reads(4, "d", false), Text(1) .. " | " .. Text(4))
	Blank(1)
	Blank(4)
	TRB.Data.barTextVisibilityRefreshNeeded = true
	Pass()
	check("a pass after a bar came back on screen rewrites every showing entry", Reads(1, "a", false) and Reads(4, "d", false), Text(1) .. " | " .. Text(4))

	-- A compiled condition that raises, as a truth test on a secret does, leaves its entry to the legacy resolver.
	local isValidVariable = TRB.Functions.Class.IsValidVariableForSpec
	screenA.text = "{$inCombat}[a=on][a=off]"
	screenC.text = "{$haste}[c=on][c=off]"
	Rebuild()
	Combat(true)
	Pass()
	check("conditional entries draw", string.find(Text(1), "a=on", 1, true) ~= nil and string.find(Text(3), "c=o", 1, true) ~= nil, Text(1) .. " | " .. Text(3))
	local raises = 0
	TRB.Functions.Class.IsValidVariableForSpec = function(self, var)
		if var == "$haste" then
			if string.find(desktop.debug.getinfo(2, "S").short_src, "^%[string") ~= nil then
				raises = raises + 1
				error("condition unavailable")
			end
			return false
		end
		return isValidVariable(self, var)
	end
	local passed = pcall(Combat, false)
	check("a raising condition does not stop the pass", passed == true and raises > 0 and string.find(Text(1), "a=off", 1, true) ~= nil and Reads(5, "e", false),
		tostring(passed) .. " " .. raises .. " " .. Text(1) .. " | " .. Text(5))
	check("and its entry draws what the legacy resolver gives", string.find(Text(3), "c=off", 1, true) ~= nil, Text(3))
	TRB.Functions.Class.IsValidVariableForSpec = isValidVariable
	screenA.text, screenC.text = "a=$inCombat", "c=$inCombat"
	Rebuild()
	Pass()

	-- A cleared text cache: the variables an entry can name may have changed with it.
	screenA.text = "a=$driverValue"
	Rebuild()
	Pass()
	check("an unknown variable draws as its name", string.find(Text(1), "a=$driverValue", 1, true) ~= nil, Text(1))
	table.insert(TRB.Data.barTextVariables.values, { variable = "$driverValue", description = "", printInSettings = false })
	TRB.Data.lookup["$driverValue"] = "seven"
	BarText:ClearBarTextCacheHash()
	Pass()
	check("and as its value once the variables name it", string.find(Text(1), "a=seven", 1, true) ~= nil, Text(1))
	screenA.text = "a=$inCombat"
	Rebuild()
	Pass()

	-- The width limit follows the bound bar's width on every pass, except while the bar is collapsed.
	resourceD.constrainToParent = true
	resourceD.maxWidthPercent = 50
	Rebuild()
	local frame = TRB.Frames.textFrames[4]
	local parent = frame:GetParent()
	parent:SetWidth(200)
	Pass()
	check("a width limit takes the bound bar's width", frame.font.trbConstrainWidth == 100, frame.font.trbConstrainWidth)
	parent:SetWidth(300)
	Pass(false)
	check("a width limit follows the bar's width while no bar renders", frame.font.trbConstrainWidth == 150, frame.font.trbConstrainWidth)
	ShowGroup("primary", false)
	parent:SetWidth(0.001)
	Pass(false)
	check("text on a bar that collapses keeps its width while no bar renders", frame.font.trbConstrainWidth == 150, frame.font.trbConstrainWidth)
	Pass()
	check("and while another bar does", frame.font.trbConstrainWidth == 150, frame.font.trbConstrainWidth)
	parent:SetWidth(400)
	Pass()
	check("a width limit follows a hidden bar's width", frame.font.trbConstrainWidth == 200, frame.font.trbConstrainWidth)
	ShowGroup("primary", true)
	Pass()
	check("and keeps it when the bar shows", frame.font.trbConstrainWidth == 200, frame.font.trbConstrainWidth)

	-- A bar that shows after a pass sorted it out as hidden is found again, however it comes to show.
	resourceD.constrainToParent = nil
	Rebuild()
	ShowGroup("castbar", true)
	Combat(false)
	ShowGroup("castbar", false)
	Pass()
	Combat(true)
	check("an entry on a bar hidden across passes holds its text", Reads(2, "b", false) and Reads(1, "a", true), Text(2))
	ShowGroup("castbar", true)
	Pass()
	check("and draws once its bar shows", Reads(2, "b", true), Text(2))
	ShowGroup("castbar", false)
	Pass()
	ShowGroup("castbar", true)
	ShowGroup("castbar", false)
	Combat(false)
	check("a bar shown and hidden again between passes leaves its entry alone", Reads(2, "b", true) and Reads(1, "a", false), Text(2))
	Combat(true)
	Combat(false)
	check("still hidden, it holds its text", Reads(2, "b", true) and Reads(1, "a", false), Text(2))

	-- A showing bar hides the text on a node of its own that is hidden.
	ShowGroup("castbar", true)
	Combat(true)
	barGroups.castbar:GetNode(1):Hide()
	Combat(false)
	check("an entry on a hidden node of a showing bar holds its text", Reads(2, "b", true) and Reads(1, "a", false), Text(2))
	barGroups.castbar:GetNode(1):Show()
	Pass()
	check("and draws once the node shows", Reads(2, "b", false), Text(2))
	-- A cast bar's icon shows and hides on its own while its bar stays.
	local castbarNode = barGroups.castbar:GetNode(1)
	local iconBefore = castbarNode.icon
	local icon = CreateFrame("Frame")
	castbarNode.icon = icon --[[@as TRB.Classes.BarNode.Icon]]
	castbarB.position.relativeToFrame = "CastBarIcon"
	Rebuild()
	Combat(true)
	check("an entry on a cast bar's icon draws", Reads(2, "b", true), Text(2))
	icon:Hide()
	Combat(false)
	check("and holds its text once the icon hides", Reads(2, "b", true) and Reads(1, "a", false), Text(2))
	icon:Show()
	Pass()
	check("and draws once the icon is back", Reads(2, "b", false), Text(2))
	castbarNode.icon = iconBefore
	-- A totem slot's text follows its totem from node to node, with none showing or hiding.
	local totemsBefore, getSlotNodeIndex = barGroups.totems, TRB.Functions.Totems.GetSlotNodeIndex
	local slotNodeIndex = 1 --[[@as integer?]]
	TRB.Functions.Totems.GetSlotNodeIndex = function() return slotNodeIndex end
	barGroups.totems = barGroups.primary
	castbarB.position.relativeToFrame = "TotemSlot1"
	Rebuild()
	Combat(true)
	check("an entry on a totem slot draws while a node shows its totem", Reads(2, "b", true), Text(2))
	slotNodeIndex = 99
	Combat(false)
	check("and holds its text once none does", Reads(2, "b", true) and Reads(1, "a", false), Text(2))
	slotNodeIndex = 1
	Pass()
	check("and draws once one does again", Reads(2, "b", false), Text(2))
	barGroups.totems, TRB.Functions.Totems.GetSlotNodeIndex = totemsBefore, getSlotNodeIndex
	castbarB.position.relativeToFrame = "CastBar"
	Rebuild()
	Pass()
	-- Preview Mode writes the entries' names, whatever their values do.
	local isShowingAllBars = TRB.Functions.EditMode.IsShowingAllBars
	TRB.Functions.EditMode.IsShowingAllBars = function() return true end
	Pass()
	local shownName = Text(1)
	check("an entry shows its name in Preview Mode", string.find(shownName, screenA.name, 1, true) ~= nil and not Reads(1, "a", false), shownName)
	Combat(true)
	check("and keeps it when a value changes", Text(1) == shownName, Text(1))
	TRB.Functions.EditMode.IsShowingAllBars = isShowingAllBars
	TRB.Data.barTextVisibilityRefreshNeeded = true
	Pass()
	check("and its value once Preview Mode ends", Reads(1, "a", true), Text(1))
	Combat(false)

	-- An anchor the class reports as not enabled is hidden, whatever it reports of its visibility.
	local classFunctions = TRB.Functions.Class --[[@as table]]
	local resolveClassAnchor = classFunctions.GetBarTextFrame
	---Resolves the anchors a class owns with this function, or with the class's own again without one.
	---@param resolver (fun(): Frame?, boolean, boolean)?
	local function ResolveClassAnchorsWith(resolver)
		classFunctions.GetBarTextFrame = resolver or resolveClassAnchor
	end
	local anchorEnabled = true
	ResolveClassAnchorsWith(function()
		return barGroups.primary:GetNode(1):GetFrame(), anchorEnabled, true
	end)
	resourceD.position.relativeToFrame = "ComboPoint1"
	Rebuild()
	Combat(false)
	check("an entry on an anchor of the class's own draws", Reads(4, "d", false), Text(4))
	-- A class's answer moves only with its bars, so each change here comes with one that hides or shows.
	anchorEnabled = false
	ShowGroup("castbar", false)
	Combat(true)
	check("an entry on an anchor that is not enabled holds its text", Reads(4, "d", false) and Reads(1, "a", true), Text(4))
	anchorEnabled = true
	ShowGroup("castbar", true)
	Pass()
	check("and draws once the anchor is enabled", Reads(4, "d", true), Text(4))

	-- A charge that starts or stops refilling shows or hides the anchor on it, with no bar or node changing.
	barGroups.primary:EnableChargeTracker()
	ResolveClassAnchorsWith(function()
		local rechargeFrame = barGroups.primary:GetChargeRechargeFrame()
		return rechargeFrame, true, barGroups.primary.isVisible and rechargeFrame ~= nil and rechargeFrame:IsShown()
	end)
	Rebuild()
	Combat(false)
	check("an entry on a refilling charge is not drawn while none refills", not Reads(4, "d", false) and Reads(1, "a", false), Text(4))
	barGroups.primary:SetChargeRechargeDuration({})
	Pass()
	check("and draws once one does", Reads(4, "d", false), Text(4))
	barGroups.primary:SetChargeRechargeDuration(nil)
	Combat(true)
	check("and holds its text once it is full", Reads(4, "d", false) and Reads(1, "a", true), Text(4))

	-- The bars every class has are resolved without it.
	resourceD.position.relativeToFrame = "Resource"
	ResolveClassAnchorsWith(function()
		error("asked the class")
	end)
	Rebuild()
	Combat(false)
	ResolveClassAnchorsWith(nil)
	check("an entry on the main bar draws without asking the class", Reads(4, "d", false), Text(4))
	-- A bar's container is an anchor only for a specialization that offers it. Each answer is kept, so the two use two bars.
	resourceD.position.relativeToFrame = "Container::castbar"
	Rebuild()
	Combat(false)
	check("an entry on a container the specialization does not offer is not drawn", not Reads(4, "d", false) and Reads(1, "a", false), Text(4))
	local Character = TRB.Functions.Character
	local getSpecBarGroupConfig, getResourceTypeDefinition = Character.GetSpecBarGroupConfig, Character.GetResourceTypeDefinition
	local classId, specId = TRB.Data.character.classId, TRB.Data.character.specId
	Character.GetSpecBarGroupConfig = function(self, forClassId, forSpecId)
		local config = getSpecBarGroupConfig(self, forClassId, forSpecId)
		if forClassId ~= classId or forSpecId ~= specId then
			return config
		end
		local offered = {}
		for key, value in pairs(config or {}) do
			offered[key] = value
		end
		offered.primary = { maxNodes = 2, resourceType = "driverContainer" }
		return offered
	end
	Character.GetResourceTypeDefinition = function(self, resourceType)
		if resourceType == "driverContainer" then
			return { containerLabel = "Container" }
		end
		return getResourceTypeDefinition(self, resourceType)
	end
	resourceD.position.relativeToFrame = "Container::primary"
	Rebuild()
	Combat(true)
	check("an entry on a container the specialization offers draws", Reads(4, "d", true), Text(4))
	Character.GetSpecBarGroupConfig, Character.GetResourceTypeDefinition = getSpecBarGroupConfig, getResourceTypeDefinition

	-- A pass that fails partway through sorting the anchors leaves no partial sort behind.
	local function ResolveOnMainBar()
		return barGroups.primary:GetNode(1):GetFrame(), true, barGroups.primary.isVisible
	end
	ResolveClassAnchorsWith(ResolveOnMainBar)
	resourceD.position.relativeToFrame = "ComboPoint1"
	Rebuild()
	ShowGroup("castbar", false)
	Combat(false)
	ShowGroup("castbar", true)
	Combat(true)
	ResolveClassAnchorsWith(function()
		error("anchor unavailable")
	end)
	ShowGroup("castbar", false)
	ShowGroup("castbar", true)
	local passed = pcall(Combat, false)
	ResolveClassAnchorsWith(ResolveOnMainBar)
	check("a pass can fail while it sorts the anchors", passed == false)
	Combat(false)
	check("the pass after a failed sort draws every showing entry", Reads(1, "a", false) and Reads(2, "b", false) and Reads(3, "c", false) and Reads(4, "d", false),
		Text(1) .. " | " .. Text(2) .. " | " .. Text(4))
	-- Another table of bar groups, without a bar that shows in this one.
	local replaced = {}
	for key, value in pairs(barGroups) do
		replaced[key] = value
	end
	replaced.castbar = nil
	TRB.Frames.barGroups = replaced
	Combat(true)
	check("a replaced table of bars holds the text on a bar it lacks", Reads(2, "b", false) and Reads(1, "a", true), Text(2))
	TRB.Frames.barGroups = barGroups
	Pass()
	check("and the text draws once the table with its bar is back", Reads(2, "b", true), Text(2))
	Combat(false)
	ResolveClassAnchorsWith(nil)
	resourceD.position.relativeToFrame = "Resource"
	Rebuild()
	Pass()

	-- The strata reaches text on a hidden bar too.
	local strata = TRB.Data.settings.core.strata
	local strataBefore = strata.level
	ShowGroup("castbar", false)
	Pass()
	strata.level = strataBefore == "HIGH" and "DIALOG" or "HIGH"
	Pass()
	check("a changed strata raises text on a hidden bar", TRB.Frames.textFrames[2]:GetFrameStrata() == strata.level, TRB.Frames.textFrames[2]:GetFrameStrata())
	check("and text on a showing one", TRB.Frames.textFrames[1]:GetFrameStrata() == strata.level, TRB.Frames.textFrames[1]:GetFrameStrata())
	strata.level = strataBefore
	Pass()
	ShowGroup("castbar", true)
	Pass()

	-- Text colors are read from settings again only around the options window, which edits them in place.
	---@param index integer
	---@param color string
	local function Colored(index, color)
		return string.find(Text(index), "|c" .. color, 1, true) ~= nil
	end
	---@param optionsFrame Frame
	local function Open(optionsFrame)
		optionsFrame:Show()
		local onShow = optionsFrame:GetScript("OnShow")
		if onShow ~= nil then
			onShow(optionsFrame)
		end
	end
	local optionsBefore = TRB.Frames.optionsFrame
	local optionsFrame = CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame
	screenA.useDefaultFontColor = false
	screenA.color = { color = "FF010101" }
	castbarB.useDefaultFontColor = false
	castbarB.color = { color = "FF020202" }
	Combat(true)
	check("an entry draws in its own color", Colored(1, "FF010101") and Colored(2, "FF020202"), Text(1))
	Open(optionsFrame)
	Pass()
	screenA.color.color = "FF030303"
	Pass()
	check("a color edited while the options are open is drawn on the next pass", Colored(1, "FF030303"), Text(1))
	screenA.color = { color = "FF040404" }
	optionsFrame:Hide()
	Pass()
	check("a color edited as the options close is drawn", Colored(1, "FF040404"), Text(1))
	Open(optionsFrame)
	screenA.useDefaultFontColor = true
	displayText.default = { color = { color = "FF050505" } }
	optionsFrame:Hide()
	Pass()
	check("the default color chosen with no pass while the options were open is drawn", Colored(1, "FF050505"), Text(1))
	screenA.useDefaultFontColor = false
	ShowGroup("castbar", false)
	Pass()
	Open(optionsFrame)
	castbarB.color.color = "FF060606"
	optionsFrame:Hide()
	Pass()
	Pass()
	ShowGroup("castbar", true)
	Pass()
	check("a color edited while its bar was hidden is drawn when the bar shows", Colored(2, "FF060606"), Text(2))
	-- An edit first seen by a pass that draws only the screen's text.
	Open(optionsFrame)
	castbarB.color.color = "FF0A0A0A"
	optionsFrame:Hide()
	Pass(false)
	Pass(false)
	Pass()
	check("a color edited while no bar renders is drawn when one does", Colored(2, "FF0A0A0A"), Text(2))
	-- The width limit and a class's anchor read settings too.
	castbarB.constrainToParent = true
	castbarB.maxWidthPercent = 50
	resourceD.position.relativeToFrame = "ComboPoint1"
	local optionOn = true
	ResolveClassAnchorsWith(function()
		return barGroups.primary:GetNode(1):GetFrame(), optionOn, true
	end)
	Rebuild()
	local limited = TRB.Frames.textFrames[2]
	limited:GetParent():SetWidth(200)
	Combat(true)
	check("a limited entry takes half its bar", limited.font.trbConstrainWidth == 100, limited.font.trbConstrainWidth)
	Open(optionsFrame)
	castbarB.maxWidthPercent = 25
	optionOn = false
	optionsFrame:Hide()
	Combat(false)
	check("an edited width limit is applied", limited.font.trbConstrainWidth == 50, limited.font.trbConstrainWidth)
	check("an anchor its class turns off in the options holds its text", Reads(4, "d", true) and Colored(2, "FF0A0A0A"), Text(4))
	castbarB.constrainToParent = nil
	resourceD.position.relativeToFrame = "Resource"
	ResolveClassAnchorsWith(nil)
	Rebuild()
	Pass()
	-- An options window first seen after it was used.
	local laterFrame = CreateFrame("Frame")
	laterFrame:Show()
	screenA.color.color = "FF070707"
	laterFrame:Hide()
	TRB.Frames.optionsFrame = laterFrame
	Pass()
	check("a color edited in an options window the pass had not seen is drawn", Colored(1, "FF070707"), Text(1))
	-- The color picker outlives the options window it was opened from.
	local picker = desktop.ColorPickerFrame
	Open(laterFrame)
	picker:Show()
	laterFrame:Hide()
	Pass()
	Pass()
	screenA.color.color = "FF080808"
	Pass()
	check("a color picked after the options window closed is drawn", Colored(1, "FF080808"), Text(1))
	screenA.color.color = "FF090909"
	picker:Hide()
	Pass()
	check("a color restored as the picker closes is drawn", Colored(1, "FF090909"), Text(1))
	TRB.Frames.optionsFrame = optionsBefore

	-- Custom threshold lines on a tick with nothing new for bar text. With every entry deleted before a login they keep
	-- following a bar that runs on its own, out of combat too.
	local Threshold = TRB.Functions.Threshold
	local updateLines, lineUpdates = Threshold.UpdateCustomThresholdLines, 0
	Threshold.UpdateCustomThresholdLines = function() lineUpdates = lineUpdates + 1 end
	---@param inCombat boolean
	---@return integer # How many of two idle ticks redrew the lines
	local function IdleLineUpdates(inCombat)
		Combat(inCombat)
		lineUpdates = 0
		BarText:UpdateResourceBarText(settings, true)
		BarText:UpdateResourceBarText(settings, true)
		return lineUpdates
	end
	check("in combat, custom threshold lines are redrawn on every tick", IdleLineUpdates(true) == 2, lineUpdates)
	check("out of combat, a tick with nothing new leaves them alone", IdleLineUpdates(false) == 0, lineUpdates)
	displayText.barText = {}
	TRB.Frames.textFrames = {}
	TRB.Data.activeVariables = nil
	check("with no bar text at all they are redrawn on every tick out of combat too", IdleLineUpdates(false) == 2, lineUpdates)
	Threshold.UpdateCustomThresholdLines = updateLines

	print(string.format("DRIVER bartext-display-list: %d failures", errors))
	return errors
end

return hooks
