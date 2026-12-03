-- Checks that a threshold line, which keeps the answers it reads from its own settings, follows every way those
-- settings change, and reads the settings its lines share on every pass (settings in harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local KEY = "linePlanTest"
local SHARED = "FF00FF00"

local hooks = {}

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1 })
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

	local Threshold = TRB.Functions.Threshold
	local specCache = TRB.Functions.Character:GetActiveSpecCache()
	local settings = specCache.settings
	local thresholds = settings.thresholds
	local levels = TRB.Data.constants.frameLevels
	thresholds.customThresholds = thresholds.customThresholds or {}
	thresholds.behavior = thresholds.behavior or {}
	thresholds.behavior.hideNoTarget = { enabled = false, outOfCombat = false }
	TRB.Data.character.inCombat = false

	local optionsFrame = CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame

	local world = { noTarget = false }
	local spell = {
		settingKey = KEY,
		hasCooldown = false,
		attributes = {},
		GetIsSpellInRange = function() return true end,
		HasNoValidTarget = function() return world.noTarget end,
	}
	local frame = CreateFrame("Frame", nil, UIParent)
	Threshold:ResetThresholdLine(frame, settings, true)

	local function NewEntry(overColor)
		return {
			enabled = true,
			colors = { colorMode = "dynamic", over = { mode = "override", color = overColor } },
			behavior = {},
		}
	end
	thresholds.thresholdDictionary[KEY] = NewEntry("FF111111")

	---Draws the line as a pass does: the shared settings first, then the line.
	---@param level integer? # The line's state; Over when nil
	---@return boolean drawn
	---@return table cache
	local function Draw(level)
		Threshold:BeginDisplayPass(settings)
		local drawn = Threshold:AdjustThresholdDisplay(spell, KEY, frame, true, level or levels.thresholdOver, 0, SHARED, nil, settings, thresholds.thresholdDictionary[KEY])
		return drawn, TRB.Data.cache.values.threshold[KEY] or {}
	end
	-- The options redraw after a line's own settings change, which resets what the lines kept.
	local function LineEdited()
		TRB.Data.cache.values.threshold = {}
	end

	local drawn, cache = Draw()
	check("A line draws in its own Over color", drawn == true and cache.color == "FF111111", cache.color)

	thresholds.thresholdDictionary[KEY].colors.over.color = "FF222222"
	drawn, cache = Draw()
	check("A line reads its own settings once, not on every pass", cache.color == "FF111111", cache.color)

	TRB.Data.cache.values.threshold = {}
	drawn, cache = Draw()
	check("A redraw's cache reset picks up an edit", cache.color == "FF222222", cache.color)

	optionsFrame:Show()
	Draw()
	thresholds.thresholdDictionary[KEY].colors.over.color = "FF333333"
	drawn, cache = Draw()
	check("An edit with the options window open shows on the next pass", cache.color == "FF333333", cache.color)
	thresholds.thresholdDictionary[KEY].colors.over.mode = "hidden"
	optionsFrame:Hide()
	drawn = Draw()
	check("An edit just before the options window closes shows on the next pass", drawn == false)

	thresholds.thresholdDictionary[KEY].colors.over.mode = "override"
	Draw()
	optionsFrame:Show()
	local onShow = optionsFrame:GetScript("OnShow")
	if onShow ~= nil then
		onShow(optionsFrame)
	end
	thresholds.thresholdDictionary[KEY].colors.over.color = "FF444444"
	optionsFrame:Hide()
	drawn, cache = Draw()
	check("An edit made while no pass ran, with the options window opened and closed, shows on the next pass", cache.color == "FF444444", cache.color)

	thresholds.thresholdDictionary[KEY] = NewEntry("FF555555")
	drawn, cache = Draw()
	check("A replaced settings entry shows on the next pass", cache.color == "FF555555", cache.color)

	TRB.Frames.optionsFrame = CreateFrame("Frame")
	TRB.Frames.optionsFrame:Hide()
	thresholds.thresholdDictionary[KEY].colors.over.color = "FF666666"
	drawn, cache = Draw()
	check("A rebuilt options window drops what the lines kept", cache.color == "FF666666", cache.color)
	optionsFrame = TRB.Frames.optionsFrame

	-- The color picker outlives the options window it was opened from.
	local picker = desktop.ColorPickerFrame
	optionsFrame:Show()
	picker:Show()
	optionsFrame:Hide()
	Draw()
	Draw()
	thresholds.thresholdDictionary[KEY].colors.over.color = "FF777777"
	drawn, cache = Draw()
	check("A color picked after the options window closed shows on the next pass", cache.color == "FF777777", cache.color)
	thresholds.thresholdDictionary[KEY].colors.over.color = "FF888888"
	picker:Hide()
	drawn, cache = Draw()
	check("A color restored as the picker closes shows on the next pass", cache.color == "FF888888", cache.color)

	local entry = thresholds.thresholdDictionary[KEY]
	thresholds.properties.width = 2
	Draw()
	thresholds.properties.width = 6
	drawn, cache = Draw()
	check("The shared line width is read on every pass", cache.lineThickness == 6, cache.lineThickness)

	world.noTarget = true
	drawn = Draw()
	check("With no rule set, a line with no valid target draws", drawn == true)
	thresholds.behavior.hideNoTarget.enabled = true
	drawn = Draw()
	check("The shared no-target rule is read on every pass, and out of combat leaves the line", drawn == true)
	TRB.Data.character.inCombat = true
	drawn = Draw()
	check("Entering combat hides it under the shared rule", drawn == false)
	TRB.Data.character.inCombat = false
	thresholds.behavior.hideNoTarget.outOfCombat = true
	drawn = Draw()
	check("Out of combat hides it once the shared rule covers that", drawn == false)

	optionsFrame:Show()
	entry.behavior.noTarget = "show"
	drawn = Draw()
	check("A line set to Show ignores the shared rule", drawn == true)
	entry.behavior.noTarget = "hideCombat"
	drawn = Draw()
	check("A line set to hide in combat draws out of combat", drawn == true)
	TRB.Data.character.inCombat = true
	drawn = Draw()
	check("and hides in combat", drawn == false)
	thresholds.behavior.hideNoTarget.enabled = false
	TRB.Data.character.inCombat = false
	entry.behavior.noTarget = "hideAlways"
	drawn = Draw()
	check("A line set to always hide does so out of combat with the shared rule off", drawn == false)
	world.noTarget = false
	drawn = Draw()
	check("and draws again with a valid target", drawn == true)

	entry.colors = { colorMode = "static", staticColor = { color = "FF777777" } }
	drawn, cache = Draw()
	check("A static color replaces the state color", cache.color == "FF777777", cache.color)
	entry.colors = nil
	entry.line = { enabled = true, width = 9, overlapBorder = false }
	drawn, cache = Draw()
	check("With no colors of its own, a line draws in the shared color", cache.color == SHARED, cache.color)
	check("A line's own width and overlap setting replace the shared ones", cache.lineThickness == 9 and cache.overlapBorder == false,
		tostring(cache.lineThickness) .. " " .. tostring(cache.overlapBorder))
	entry.line.enabled = false
	drawn, cache = Draw()
	check("and the shared ones return when its own are turned off", cache.lineThickness == 6 and cache.overlapBorder == thresholds.properties.overlapBorder,
		tostring(cache.lineThickness) .. " " .. tostring(cache.overlapBorder))

	-- From here the options window is closed, so each line draws from what it kept.
	optionsFrame:Hide()
	Draw()
	entry.colors = { colorMode = "dynamic", under = { mode = "override", color = "FF888888" }, over = { mode = "hidden" } }
	entry.behavior.noTarget = "hideCombat"
	entry.line = { enabled = true, width = 4 }
	LineEdited()
	world.noTarget = true
	local firstDrawn, firstCache = Draw(levels.thresholdUnder)
	local firstColor, firstWidth = firstCache.color, firstCache.lineThickness
	local secondDrawn, secondCache = Draw(levels.thresholdUnder)
	check("A line draws its Under color and width from what it kept, pass after pass",
		firstDrawn == true and secondDrawn == true and firstColor == "FF888888" and secondCache.color == "FF888888" and firstWidth == 4 and secondCache.lineThickness == 4,
		tostring(firstColor) .. " " .. tostring(secondCache.color))
	check("Its hidden Over state hides it from what it kept", Draw() == false and Draw() == false)
	TRB.Data.character.inCombat = true
	check("Its kept no-target choice follows combat on every pass", Draw(levels.thresholdUnder) == false)
	TRB.Data.character.inCombat = false
	check("and draws again out of combat", Draw(levels.thresholdUnder) == true)

	entry.colors.under.color = "FF999999"
	entry.line.width = 8
	entry.behavior.noTarget = "hideAlways"
	drawn, cache = Draw(levels.thresholdUnder)
	check("With the window closed and no redraw, a line keeps its Under color, width, and no-target choice",
		drawn == true and cache.color == "FF888888" and cache.lineThickness == 4, tostring(drawn) .. " " .. tostring(cache.color) .. " " .. tostring(cache.lineThickness))
	LineEdited()
	check("and a redraw picks up the no-target choice", Draw(levels.thresholdUnder) == false)
	entry.behavior.noTarget = "hideCombat"
	LineEdited()
	drawn, cache = Draw(levels.thresholdUnder)
	check("and the Under color and width", cache.color == "FF999999" and cache.lineThickness == 8, tostring(cache.color) .. " " .. tostring(cache.lineThickness))
	world.noTarget = false

	thresholds.icons.desaturated = true
	drawn, cache = Draw(levels.thresholdUnder)
	check("The shared icon desaturation is read on every pass", cache.desaturated == true, cache.desaturated)
	thresholds.icons.desaturated = false
	drawn, cache = Draw(levels.thresholdUnder)
	check("and turning it off shows on the next pass", cache.desaturated == false, cache.desaturated)
	entry.icon = { enabled = true, desaturated = true }
	LineEdited()
	drawn, cache = Draw(levels.thresholdUnder)
	check("A line's own icon desaturation replaces the shared one", cache.desaturated == true, cache.desaturated)
	entry.icon.desaturated = false
	thresholds.icons.desaturated = true
	drawn, cache = Draw(levels.thresholdUnder)
	check("With the window closed and no redraw, a line keeps its own icon desaturation", cache.desaturated == true, cache.desaturated)
	frame = CreateFrame("Frame", nil, UIParent)
	Threshold:ResetThresholdLine(frame, settings, true)
	drawn, cache = Draw(levels.thresholdUnder)
	check("A line rebuilt on another frame picks up the edit", cache.desaturated == false, cache.desaturated)

	return errors
end

return hooks
