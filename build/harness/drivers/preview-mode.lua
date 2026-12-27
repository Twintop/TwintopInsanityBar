-- Checks Preview Mode: every bar that isn't Never Show goes up, each Bar Text Area writes its name, a drag saves
-- the stack's offsets against its own anchor, Edit Mode stacks are locked, and combat or Edit Mode ends it.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
-- Every frame made, so the self-driven bars' updaters can be ticked as the client ticks a shown frame.
local allFrames = {}

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	local createAnyFrame = desktop.CreateFrame
	desktop.CreateFrame = function(...)
		local frame = createAnyFrame(...)
		allFrames[#allFrames + 1] = frame
		return frame
	end
	-- Brewmaster's and Evoker's ticks read these.
	desktop.UnitStagger = function() return 0 end
	desktop.UnitPartialPower = function() return 0 end
end

-- The News popup needs UI the stubs lack, and its error would stop the deferred setup before optionsPanelFinished.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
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
	local function Drain(label)
		for i = 1, 20 do
			local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. label .. "_" .. i, ctx.addonName)
			if timerFailures == 0 then
				return
			end
		end
	end

	TRB.Functions.Bar.UpdateHealthBar = function() end
	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	Drain("SETUP")

	local Preview = TRB.Functions.Preview
	local Bar = TRB.Functions.Bar
	local EditMode = TRB.Functions.EditMode
	local L = TRB.Localization
	local barGroups = TRB.Frames.barGroups
	local cache = TRB.Data.specCache[TRB.Data.character.compositeKey]
	if not TRB.Data.specSupported or barGroups == nil or barGroups.primary == nil or cache == nil then
		check("a spec without bars has nothing to preview", not Preview:IsActive())
		print(string.format("DRIVER preview-mode: %d failures", errors))
		return
	end
	local settings = cache.settings

	-- The handles are local to the module, so collect them as they are made.
	local handles = {}
	local createFrame = desktop.CreateFrame
	desktop.CreateFrame = function(frameType, ...)
		local frame = createFrame(frameType, ...)
		if frameType == "Button" then
			handles[#handles + 1] = frame
		end
		return frame
	end
	local function BarHandles()
		local byKey = {}
		for _, frame in ipairs(handles) do
			if rawget(frame, "kind") == "bar" then
				byKey[rawget(frame, "barKey")] = frame
			end
		end
		return byKey
	end

	local heard = nil
	Preview:AddListener(function(active) heard = active end)

	check("Preview Mode starts off", not Preview:IsActive() and not EditMode:IsShowingAllBars())
	Preview:SetActive(true)
	Drain("ENTER")
	Bar:HideResourceBar()
	check("turning it on is heard", Preview:IsActive() and heard == true and EditMode:IsShowingAllBars())

	local barKeyToRoot = barGroups.barKeyToRoot
	local allShown, allHandled = true, true
	local byKey = BarHandles()
	local keyCount = 0
	for barKey in pairs(barKeyToRoot) do
		keyCount = keyCount + 1
		local group = barGroups[barKey]
		local neverShow = Bar:IsBarNeverShow(settings, barKey)
		local hasNodes = barKey ~= "secondary" or (TRB.Data.character.maxResource2 or 0) > 0
		if hasNodes and group.isVisible ~= not neverShow then
			allShown = false
			print("  " .. barKey .. " visible=" .. tostring(group.isVisible) .. " neverShow=" .. tostring(neverShow))
		end
		local handle = byKey[barKey]
		if handle == nil or not handle:IsShown() or handle:GetParent() ~= group.containerFrame then
			allHandled = false
			print("  no handle on " .. barKey)
		end
	end
	check("the layout names each bar's stack", keyCount > 0)
	check("every bar shows unless it is Never Show", allShown)
	check("every bar has a handle on its container", allHandled)

	-- Bar text: each enabled area on a showing anchor reads as its name.
	TRB.Data.barTextVisibilityRefreshNeeded = true
	local textOk, textError = pcall(TRB.Functions.BarText.UpdateResourceBarText, TRB.Functions.BarText, settings, true)
	check("bar text renders in Preview Mode" .. (textOk and "" or (": " .. tostring(textError))), textOk)
	local named, misnamed = 0, 0
	for i, entry in ipairs(settings.displayText.barText) do
		local frame = TRB.Frames.textFrames[i]
		if entry.enabled and frame ~= nil and frame:IsShown() and frame.font ~= nil then
			local name = (entry.name ~= nil and entry.name ~= "") and entry.name or L["BarText"]
			local text = frame.font:GetText() or ""
			if text ~= "" then
				if text:sub(1, 2) == "|c" and text:sub(-#name) == name then
					named = named + 1
				else
					misnamed = misnamed + 1
					print("  area " .. i .. " reads " .. text)
				end
			end
		end
	end
	check("every written Bar Text Area reads as its name (" .. named .. ")", misnamed == 0)

	-- Drag a movable stack 30 right and 25 down.
	local dragHandle = nil
	for _, handle in pairs(byKey) do
		if rawget(handle, "lockReason") == nil then
			dragHandle = handle
			break
		end
	end
	check("a screen-anchored stack can be dragged", dragHandle ~= nil)
	if dragHandle ~= nil then
		local rootBarKey = rawget(dragHandle, "rootBarKey")
		local wrapper = EditMode:GetWrapperFrame(rootBarKey)
		local centerX, centerY = 400, 300
		rawset(wrapper, "GetCenter", function() return centerX, centerY end)
		-- The client re-anchors a dropped frame to the nearest screen region; the save must not read it.
		rawset(wrapper, "GetPoint", function() return "TOPRIGHT", nil, "TOPRIGHT", -777, -888 end)
		local anchor = Bar:GetBarAnchor(barGroups.layoutSettings, rootBarKey)
		local startX, startY = anchor.xOffset or 0, anchor.yOffset or 0
		local sliderX, sliderY = nil, nil
		Preview:RegisterPositionSliders(anchor, { SetValue = function(_, value) sliderX = value end }, { SetValue = function(_, value) sliderY = value end })

		dragHandle:GetScript("OnDragStart")(dragHandle)
		centerX, centerY = centerX + 30, centerY - 25
		dragHandle:GetScript("OnDragStop")(dragHandle)
		Drain("DROP")

		local saved = Bar:GetBarAnchor(barGroups.layoutSettings, rootBarKey)
		check("a drop moves the saved offsets by the distance dragged", saved == anchor and saved.xOffset == startX + 30 and saved.yOffset == startY - 25)
		check("the stack stays anchored to the screen", saved.barKey == "screen")
		check("open position sliders follow the drop", sliderX == startX + 30 and sliderY == startY - 25)
		local owner = Bar:GetBarSettings(barGroups.layoutSettings, rootBarKey)
		check("the legacy position follows the drop", owner.xPos == saved.xOffset and owner.yPos == saved.yOffset)

		-- A stack Edit Mode positions is locked.
		local isLayoutEnabled = EditMode.IsLayoutEnabled
		EditMode.IsLayoutEnabled = function() return true end
		Preview:Refresh()
		local allLocked = true
		for _, handle in pairs(BarHandles()) do
			if handle:IsShown() and rawget(handle, "lockReason") ~= L["PreviewModeEditModeTooltip"] then
				allLocked = false
			end
		end
		check("every bar of an Edit Mode stack is locked", allLocked)
		dragHandle:GetScript("OnDragStart")(dragHandle)
		centerX = centerX + 50
		dragHandle:GetScript("OnDragStop")(dragHandle)
		check("a locked stack does not move", saved.xOffset == startX + 30 and saved.yOffset == startY - 25)
		EditMode.IsLayoutEnabled = isLayoutEnabled
		Preview:Refresh()
		check("the lock lifts with Edit Mode's setting", rawget(dragHandle, "lockReason") == nil)
	end

	-- A click opens the tab that positions the bar, on Global Options when that owns its anchor.
	local Tabs = TRB.Functions.OptionsUi.Tabs
	local openBarTab = Tabs.OpenBarTab
	local opened = {}
	Tabs.OpenBarTab = function(_, classId, specId, barKey)
		opened[barKey] = { classId = classId, specId = specId }
	end
	local clicksOk = true
	for barKey, handle in pairs(BarHandles()) do
		if handle:IsShown() then
			handle:GetScript("OnMouseDown")(handle)
			handle:GetScript("OnClick")(handle)
			local coreSettings = Bar:GetBarSettings(TRB.Data.settings.core, barKey)
			local anchor = Bar:GetBarAnchor(barGroups.layoutSettings, barKey)
			local global = anchor ~= nil and coreSettings ~= nil and rawget(coreSettings, "anchor") == anchor
			local call = opened[barKey]
			if call == nil or (call.classId == nil) ~= global or (not global and call.specId ~= TRB.Data.character.specId) then
				clicksOk = false
				print("  click on " .. barKey .. " opened " .. tostring(call and call.classId))
			end
		end
	end
	check("a click opens the bar's position tab in the scope that owns it", clicksOk)
	Tabs.OpenBarTab = openBarTab
	local navOk, navError = pcall(Tabs.OpenBarTab, Tabs, TRB.Data.character.classId, TRB.Data.character.specId, "primary")
	Drain("NAV")
	check("the spec's bar tab opens" .. (navOk and "" or (": " .. tostring(navError))), navOk)

	-- Combat ends it.
	stubs.fireEvents("PLAYER_REGEN_DISABLED", ctx.addonName)
	Drain("COMBAT")
	local anyHandleShown = false
	for _, handle in pairs(BarHandles()) do
		anyHandleShown = anyHandleShown or handle:IsShown()
	end
	check("entering combat ends Preview Mode", not Preview:IsActive() and heard == false and not EditMode:IsShowingAllBars())
	check("the handles go away with it", not anyHandleShown)

	-- Edit Mode shows every bar itself.
	local isInEditMode = EditMode.IsInEditMode
	EditMode.IsInEditMode = function() return true end
	Preview:SetActive(true)
	check("Preview Mode stays off while Edit Mode is open", not Preview:IsActive())
	EditMode.IsInEditMode = isInEditMode

	-- Opening Edit Mode from Preview Mode hands every bar over still showing.
	local function always() return true end
	-- The stub's alpha is a constant, and the self-driven bars default to Never Show: track one, show the other.
	for barKey in pairs(barGroups.barKeyToRoot) do
		local container = barGroups[barKey].containerFrame
		local setAlpha = container.SetAlpha
		rawset(container, "trackedAlpha", 1)
		rawset(container, "SetAlpha", function(self, alpha)
			rawset(self, "trackedAlpha", alpha)
			return setAlpha(self, alpha)
		end)
		rawset(container, "GetAlpha", function(self) return rawget(self, "trackedAlpha") end)
		local visibility = settings.displayBar[Bar:GetVisibilityKey(barKey)]
		if visibility ~= nil then
			visibility.neverShow = false
			-- One resting bar keeps the Other Bars updater awake, as a user's Always Show bar does.
			visibility.alwaysShow = barKey == "gcd"
		end
	end
	Preview:SetActive(true)
	Drain("REENTER")
	rawset(EditMode, "IsInEditMode", always)
	EditMode:OnEditModeEnter()
	Drain("EDITMODE")
	check("opening Edit Mode ends Preview Mode", not Preview:IsActive())
	for _ = 1, 10 do
		for _, frame in ipairs(allFrames) do
			local scripts = rawget(frame, "__scripts")
			local onUpdate = scripts ~= nil and scripts.OnUpdate or nil
			if onUpdate ~= nil and frame:IsShown() then
				onUpdate(frame, 0.06)
			end
		end
	end
	local handedOver = true
	for barKey in pairs(barGroups.barKeyToRoot) do
		local neverShow = Bar:IsBarNeverShow(settings, barKey)
		local hasNodes = barKey ~= "secondary" or (TRB.Data.character.maxResource2 or 0) > 0
		local group = barGroups[barKey]
		local alpha = group.containerFrame:GetAlpha()
		if hasNodes and (group.isVisible ~= not neverShow or (not neverShow and alpha <= 0)) then
			handedOver = false
			print("  " .. barKey .. " visible=" .. tostring(group.isVisible) .. " alpha=" .. tostring(alpha) .. " after the handover")
		end
	end
	check("every bar still shows after Preview Mode hands over to Edit Mode", handedOver)

	-- Edit Mode keeps the icons and the Bar Text Area names, without the drag handles' lock shading.
	local layoutEnabled = EditMode.IsLayoutEnabled
	rawset(EditMode, "IsLayoutEnabled", always)
	EditMode:OnEditModeEnter()
	Drain("EDITMODE_ICONS")
	local iconsShown, shaded = true, false
	for barKey, handle in pairs(BarHandles()) do
		if barKeyToRoot[barKey] ~= nil then
			iconsShown = iconsShown and handle:IsShown() and rawget(handle, "anchorIcon") ~= nil
			shaded = shaded or rawget(handle, "lockTexture"):IsShown()
		end
	end
	check("every bar keeps its icon handle in Edit Mode", iconsShown)
	check("Edit Mode bars are not shaded as locked", not shaded)
	TRB.Data.barTextVisibilityRefreshNeeded = true
	TRB.Functions.BarText:UpdateResourceBarText(settings, true)
	local editNamed, editMisnamed = 0, 0
	for i, entry in ipairs(settings.displayText.barText) do
		local frame = TRB.Frames.textFrames[i]
		if entry.enabled and frame ~= nil and frame:IsShown() and frame.font ~= nil then
			local name = (entry.name ~= nil and entry.name ~= "") and entry.name or L["BarText"]
			local text = frame.font:GetText() or ""
			if text ~= "" then
				if text:sub(-#name) == name then
					editNamed = editNamed + 1
				else
					editMisnamed = editMisnamed + 1
				end
			end
		end
	end
	check("every written Bar Text Area reads as its name in Edit Mode (" .. editNamed .. ")", editNamed > 0 and editMisnamed == 0)
	-- Edit Mode raises every bar stack to DIALOG; text left in the settings' strata would draw behind its bar.
	local function TextStrataIs(strata)
		for i, entry in ipairs(settings.displayText.barText) do
			local frame = TRB.Frames.textFrames[i]
			if entry.enabled and frame ~= nil and frame:IsShown() and frame:GetFrameStrata() ~= strata then
				return false
			end
		end
		return true
	end
	check("bar text rises with the bars in Edit Mode", TextStrataIs("DIALOG"))
	rawset(EditMode, "IsInEditMode", isInEditMode)
	rawset(EditMode, "IsLayoutEnabled", layoutEnabled)
	-- New textures can take the fill's color away, and only the next tick would bring it back.
	local healthNode = TRB.Frames.barGroups.health:GetNode(1) --[[@as TRB.Classes.BarNode]]
	local isTextured, isColored = false, false
	rawset(healthNode, "SetTextures", function(...)
		isTextured, isColored = true, false
		return TRB.Classes.BarNode.SetTextures(...)
	end)
	rawset(healthNode, "SetColorCurve", function(...)
		isColored = true
		return TRB.Classes.BarNode.SetColorCurve(...)
	end)
	EditMode:OnEditModeExit()
	rawset(healthNode, "SetTextures", nil)
	rawset(healthNode, "SetColorCurve", nil)
	check("the health bar keeps its color as Edit Mode closes", isTextured and isColored)
	Drain("EDITMODE_EXIT")
	anyHandleShown = false
	for _, handle in pairs(BarHandles()) do
		anyHandleShown = anyHandleShown or handle:IsShown()
	end
	check("the icons go away when Edit Mode closes", not anyHandleShown)
	check("bar text returns to its own strata after Edit Mode", TextStrataIs(TRB.Data.settings.core.strata.level))

	desktop.CreateFrame = createFrame

	-- A dropped stack is kept on the screen, so every specialization has to know how big the screen is.
	local limits = TRB.Data.sanityCheckValues
	for _, entry in ipairs(TRB.Functions.Character:GetSpecRegistryEntriesOrdered()) do
		if entry.classId == ctx.classId then
			limits.barMaxWidth, limits.barMaxHeight = 0, 0
			desktop.GetSpecialization = function() return entry.specId end
			desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
			stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
			Drain("SPEC")
			check(entry.compositeKey .. ": a stack can be dropped anywhere on the screen", TRB.Data.character.compositeKey == entry.compositeKey
				and limits.barMaxWidth == math.floor(desktop.GetScreenWidth()) and limits.barMaxHeight == math.floor(desktop.GetScreenHeight()))
		end
	end

	-- What the client reports until a character is old enough to choose.
	desktop.GetSpecialization = function() return 5 end
	desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
	stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
	Drain("NO_SPEC")
	check("Edit Mode and Preview Mode open and close on a character without a specialization", (pcall(function()
		EditMode:OnEditModeEnter()
		EditMode:OnEditModeExit()
		Preview:SetActive(true)
		Preview:SetActive(false)
	end)))
	print(string.format("DRIVER preview-mode: %d failures", errors))
end

return hooks
