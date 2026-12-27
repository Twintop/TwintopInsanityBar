-- Checks what settings do at their edges: bars anchored in a circle, position limits after a change of UI scale, a threshold
-- line's own Out of Range and Unusable choices, class sets that open a Color Indicator, and a specialization turned off and on.
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
local screen = { width = 1920, height = 1080 }

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	desktop.GetScreenWidth = function() return screen.width end
	desktop.GetScreenHeight = function() return screen.height end
end

function hooks.afterLoad(ctx)
	ctx.TRB.Functions.News.Init = function() end
end

function hooks.afterEvents(ctx)
	local TRB, stubs = ctx.TRB, ctx.stubs
	local Bar, Threshold, Color = TRB.Functions.Bar, TRB.Functions.Threshold, TRB.Functions.Color
	local errors = 0
	local function check(label, ok, detail)
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		errors = errors + (ok and 0 or 1)
	end
	local function Drain(prefix)
		for i = 1, 20 do
			local _, timerFailures = stubs.fireEvents("TRB_DRAIN_" .. prefix .. "_" .. i, ctx.addonName)
			if timerFailures == 0 then
				break
			end
		end
	end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	Drain("SETUP")
	local settings = TRB.Functions.Class:GetActiveDisplaySettings()

	-- Anchors
	local barGroups = TRB.Frames.barGroups
	local function AnchorTo(barKey, target)
		local barSettings = Bar:GetBarSettings(settings, barKey)
		local before = barSettings.anchor
		barSettings.anchor = { barKey = target, anchorPoint = "BOTTOM", attachPoint = "TOP", xOffset = 0, yOffset = 0 }
		return function() barSettings.anchor = before end
	end
	for label, circle in pairs({
		["with the resource bar"] = { { "primary", "health" }, { "health", "primary" } },
		["of two others"] = { { "health", "castbar" }, { "castbar", "health" } },
		["of a bar with itself"] = { { "health", "health" } },
	}) do
		local restore = {}
		for i, link in ipairs(circle) do
			restore[i] = AnchorTo(link[1], link[2])
		end
		local ok, err = desktop.pcall(function() Bar:ApplyBarGroupsLayout(settings, barGroups) end)
		check("A circle " .. label .. " is laid out", ok, err)
		local forest = Bar:BuildAnchorForest(settings, barGroups, false, true)
		local reached = {}
		local function Walk(node)
			reached[node.barKey] = (reached[node.barKey] or 0) + 1
			for _, child in ipairs(node.children) do
				Walk(child)
			end
		end
		for _, root in pairs(forest) do
			Walk(root)
		end
		check("and every bar in it hangs on one root", reached.primary == 1 and reached.health == 1 and reached.castbar == 1)
		check("and only an unlinked bar leads it", label ~= "with the resource bar" or forest.primary ~= nil and forest.health == nil)
		for _, Restore in ipairs(restore) do
			Restore()
		end
	end
	Bar:ApplyBarGroupsLayout(settings, barGroups)

	-- Limits
	Bar:UpdateSanityCheckValues(settings)
	local before = TRB.Data.sanityCheckValues.barMaxWidth
	for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
		screen.width = screen.width * 2
		stubs.fireEventWith(event)
		check(event .. " moves the limits", TRB.Data.sanityCheckValues.barMaxWidth == before * 2, TRB.Data.sanityCheckValues.barMaxWidth)
		before = before * 2
	end

	-- A line's own choices while the shared colors are off
	local spell = { id = 1, settingKey = "edge", hasCooldown = false, isSnowflake = true, GetIsSpellInRange = function() return false end,
		HasNoValidTarget = function() return false end }
	local shared = settings.colors.threshold
	local levels = TRB.Data.constants.frameLevels
	shared.outOfRange = shared.outOfRange or { color = "FF440000" }
	shared.outOfRange.show, shared.outOfRange.enabled = true, false
	shared.unusable.show, shared.unusable.enabled = true, false
	TRB.Data.character.inCombat = true
	---Draws a line in a state, with its own choice for that state.
	---@param key string
	---@param entry table
	---@param level integer
	---@return boolean isShown
	---@return string? color
	local function Draw(key, entry, level)
		local dictEntry = { enabled = true, colors = { [key] = entry }, line = {}, icon = {} }
		settings.thresholds.thresholdDictionary.edge = dictEntry
		TRB.Data.cache.values.threshold = {}
		local line = desktop.CreateFrame("Frame", nil, barGroups.primary:GetNode(1).frame)
		Threshold:RedrawThresholdLines()
		Threshold:BeginDisplayPass(settings)
		local ok, isShown = desktop.pcall(function()
			return Threshold:AdjustThresholdDisplay(spell, "edge", line, true, level, 0, shared.over.color, nil, settings, dictEntry)
		end)
		if not ok then
			check("the line is drawn", false, isShown)
		end
		return line.trbShown == true, TRB.Data.cache.values.threshold.edge.color
	end
	local OWN = "FF00FF00"
	local isShown, color = Draw("outOfRange", { mode = "shared" }, levels.thresholdOver)
	check("With the shared Out of Range color off, a line that shares it keeps its color", isShown and color == shared.over.color, color)
	isShown, color = Draw("outOfRange", { mode = "override", color = OWN }, levels.thresholdOver)
	check("and one with its own color takes that", isShown and color == OWN, color)
	check("and one that hides out of range hides", not Draw("outOfRange", { mode = "hidden" }, levels.thresholdOver))
	check("so range is read for it", Threshold:HasOwnOutOfRangeLine(settings))
	check("With the shared Unusable color off, a line that shares it hides", not Draw("unusable", { mode = "shared" }, levels.thresholdUnusable))
	isShown, color = Draw("unusable", { mode = "override", color = OWN }, levels.thresholdUnusable)
	check("and one with its own color shows it", isShown and color == OWN, color)
	check("and none of them read range", not Threshold:HasOwnOutOfRangeLine(settings))
	settings.thresholds.thresholdDictionary.edge = nil

	if TRB.Flavor.id == "mainline" then
		check("Ignore Pain's absorb is secret, and the timer beside it isn't", Threshold:BarTargetUsesSecretValue("defensives:ignorePainAbsorb", 1, 3)
			and not Threshold:BarTargetUsesSecretValue("defensives:ignorePain", 1, 3))
	end

	-- Class sets
	local gates = { edge = { "nothing", { setBonus = "edge", pieces = 2 } } }
	local talents = { talents = {}, IsTalentActive = function() return false end }
	local state = Color:NewIndicatorGateState()
	local worn = 0
	TRB.Data.itemSetRegistry = TRB.Data.itemSetRegistry or {}
	TRB.Data.itemSetRegistry.edge = { headId = 11, handId = 12 }
	desktop.GetInventoryItemLink = function(_, slot)
		return (slot == 1 and worn >= 1 and "|Hitem:11:|h") or (slot == 10 and worn >= 2 and "|Hitem:12:|h") or nil
	end
	for pieces = 0, 2 do
		worn = pieces
		stubs.fireEventWith("PLAYER_EQUIPMENT_CHANGED", 1)
		check("An indicator that needs two pieces, with " .. pieces, (Color:GetUnavailableIndicators(state, gates, {}, talents).edge == true) == (pieces < 2))
	end
	TRB.Data.itemSetRegistry.edge = nil

	-- Off and on
	local resets = 0
	local ResetProcsOnDeath = TRB.Functions.Class.ResetProcsOnDeath
	TRB.Functions.Class.ResetProcsOnDeath = function(...)
		resets = resets + 1
		return ResetProcsOnDeath(...)
	end
	local classEntry = TRB.Data.classRegistryByIds[ctx.classId]
	local enabled, specName = TRB.Data.settings.core.enabled[classEntry.className], classEntry.specs[1].specName
	TRB.Functions.Class:EventRegistration()
	check("A specialization that stays on keeps its procs", resets == 0, resets)
	enabled[specName] = false
	TRB.Functions.Class:EventRegistration()
	enabled[specName] = true
	TRB.Functions.Class:EventRegistration()
	check("One that was off starts without any", resets == 1, resets)
	TRB.Functions.Class.ResetProcsOnDeath = ResetProcsOnDeath

	return errors
end

return hooks
