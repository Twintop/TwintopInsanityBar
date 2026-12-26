-- Checks that a bar that hides for want of a talent, or whose frame to match is gone, keeps its size (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	desktop.UnitStagger = function() return 0 end
	desktop.UnitPartialPower = function() return 0 end
end

-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
end

function hooks.afterEvents(ctx)
	local TRB = ctx.TRB
	local errors = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		if not ok then
			errors = errors + 1
		end
	end
	local function Drain(prefix)
		for i = 1, 20 do
			local _, timerFailures = ctx.stubs.fireEvents("TRB_DRAIN_" .. prefix .. "_" .. i, ctx.addonName)
			if timerFailures == 0 then
				break
			end
		end
	end
	ctx.stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	Drain("SETUP")

	local Bar, Character, registry = TRB.Functions.Bar, TRB.Functions.Character, TRB.Classes.BarTypeRegistry
	-- The secondary bars that hide here, since the harness knows no talent, and the nodes they are made with.
	local hiddenNodes = TRB.Flavor.id == "mainline" and { mage_frost = 5, priest_discipline = 2 } or {}
	-- The timer bars and the Totems bar size themselves.
	local isLeftOut = { health = true }
	for _, key in ipairs(registry.otherBarKeys) do
		isLeftOut[key] = true
	end

	---Whether a bar hangs on the health bar, so the health bar can't hang on it.
	---@param settings table
	---@param key string?
	---@return boolean
	local function IsOnHealth(settings, key)
		for _ = 1, 10 do
			local anchor = key ~= nil and Bar:GetBarAnchor(settings, key) or nil
			key = anchor ~= nil and anchor.barKey or nil
			if key == "health" then
				return true
			end
		end
		return false
	end

	---How wide the health bar is while it matches another bar's width.
	---@param settings table
	---@param key string
	---@return number?
	local function GetWidthOn(settings, key)
		local anchor = settings.healthBar.anchor
		local barKey, matchWidth = anchor.barKey, anchor.matchWidth
		anchor.barKey, anchor.matchWidth = key, true
		Bar:ApplyBarGroupsLayout(settings, TRB.Frames.barGroups)
		local width = TRB.Frames.barGroups.health.layoutWidth
		anchor.barKey, anchor.matchWidth = barKey, matchWidth
		Bar:ApplyBarGroupsLayout(settings, TRB.Frames.barGroups)
		return width
	end

	---The first bar whose width the health bar doesn't take over.
	---@param settings table
	---@return string?
	local function FindUnmatched(settings)
		for _, key in ipairs(Bar:GetAllBarKeys(TRB.Frames.barGroups)) do
			if not isLeftOut[key] and not registry:IsTotemBar(key) and not IsOnHealth(settings, key) then
				local width, expected = GetWidthOn(settings, key), Bar:ResolveBarWidth(settings, key)
				if width == nil or math.abs(width - expected) > 0.01 then
					return key .. ": " .. tostring(width) .. " of " .. tostring(expected)
				end
			end
		end
		return nil
	end

	---The widths of a secondary bar without Match Width, while Edit Mode matches it to a frame that is gone, has no size yet, or is there.
	---@param settings table
	---@return string widths
	---@return string expected
	local function GetWidthsOnFrames(settings)
		local EditMode, group = TRB.Functions.EditMode, TRB.Frames.barGroups.secondary
		local own = settings.comboPoints
		local isMatching, getWidth = EditMode.IsWidthMatchingEnabled, EditMode.GetAnchorFrameWidth
		local anchor, growth = own.anchor, own.growthDirection
		own.anchor, own.growthDirection = { barKey = "primary", anchorPoint = "TOP", attachPoint = "BOTTOM", xOffset = 0, yOffset = 0, matchWidth = false, matchHeight = false }, "leftRight"
		local frameWidth = nil
		rawset(EditMode, "IsWidthMatchingEnabled", function(_, _, key) return key == "secondary" end)
		rawset(EditMode, "GetAnchorFrameWidth", function() return frameWidth end)
		local widths = {}
		for i = 1, 3 do
			frameWidth = ({ nil, 0, 400 })[i]
			Bar:ApplyBarGroupsLayout(settings, TRB.Frames.barGroups)
			widths[i] = string.format("%g", group.layoutWidth or -1)
		end
		local nodes = group:GetNodeCount()
		local expected = own.width * nodes + Bar:GetEffectiveSpacing(own) * (nodes - 1)
		rawset(EditMode, "IsWidthMatchingEnabled", isMatching)
		rawset(EditMode, "GetAnchorFrameWidth", getWidth)
		own.anchor, own.growthDirection = anchor, growth
		Bar:ApplyBarGroupsLayout(settings, TRB.Frames.barGroups)
		return table.concat(widths, ", "), string.format("%g, %g, 400", expected, expected)
	end

	---The secondary bar of a specialization that lacks its talent, before, while, and after the talent is there.
	---@param label string
	---@param settings table
	---@param nodes integer # how many nodes the bar is made with
	local function CheckHiddenSecondary(label, settings, nodes)
		local own, talents = settings.comboPoints, TRB.Data.specCache[label].talents
		local function IsShown() return TRB.Frames.barGroups.secondary.isVisible end
		local matchWidth, growth = own.anchor.matchWidth, own.growthDirection
		own.anchor.matchWidth, own.growthDirection = false, "leftRight"
		local expected = own.width * nodes + Bar:GetEffectiveSpacing(own) * (nodes - 1)
		local function HasOwnWidth()
			local width = GetWidthOn(settings, "secondary")
			return width ~= nil and math.abs(width - expected) < 0.01, tostring(width) .. " of " .. tostring(expected)
		end
		check(label .. ": a bar without its talent is hidden", not IsShown())
		check(label .. ": and is as wide as its nodes", HasOwnWidth())
		talents.IsTalentActive = function() return true end
		TRB.Functions.Class:CheckCharacter()
		check(label .. ": the talent shows the bar", IsShown() and TRB.Frames.barGroups.secondary:GetNodeCount() == nodes)
		check(label .. ": with the same width", HasOwnWidth())
		talents.IsTalentActive = nil
		TRB.Functions.Class:CheckCharacter()
		check(label .. ": without the talent it hides again", not IsShown())
		check(label .. ": and keeps its width", HasOwnWidth())
		own.anchor.matchWidth, own.growthDirection = matchWidth, growth
		Bar:ApplyBarGroupsLayout(settings, TRB.Frames.barGroups)
	end

	for _, entry in ipairs(Character:GetSpecRegistryEntriesOrdered()) do
		if entry.classId == ctx.classId then
			local label = entry.compositeKey
			if TRB.Data.character.compositeKey ~= label then
				desktop.GetSpecialization = function() return entry.specId end
				desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
				ctx.stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
				Drain("SPEC")
			end
			check(label .. ": the specialization is live", TRB.Data.character.compositeKey == label)
			local settings = Character:GetActiveSpecCache().settings
			local unmatched = FindUnmatched(settings)
			check(label .. ": a bar can match the width of any other, hidden or not", unmatched == nil, unmatched)
			ctx.stubs.fireEvents("PLAYER_ENTERING_WORLD", ctx.addonName)
			Drain("WORLD")
			unmatched = FindUnmatched(settings)
			check(label .. ": and after a loading screen", unmatched == nil, unmatched)
			if TRB.Frames.barGroups.secondary ~= nil then
				local widths, expected = GetWidthsOnFrames(settings)
				check(label .. ": a second bar only matches a frame that is there and has a size", widths == expected, widths .. " instead of " .. expected)
			end
			if hiddenNodes[label] ~= nil then
				CheckHiddenSecondary(label, settings, hiddenNodes[label])
			end
		end
	end
	print(string.format("DRIVER hidden-bars: %d failures", errors))
	return errors
end

return hooks
