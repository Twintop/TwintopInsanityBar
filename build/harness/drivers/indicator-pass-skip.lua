-- Checks when a Color Indicator pass resolves again, and what a pass that does not still hands its caller (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local hooks = {}
local ROW_A, ROW_B, ROW_C, ROW_Z, ROW_G, BASE = "FF111111", "FF222222", "FF333333", "FF444444", "FF555555", "FF999999"
local PROBE = "probe"

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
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
		print((ok and "PASS " or "FAIL ") .. label .. ((not ok and detail ~= nil) and (" (" .. tostring(detail) .. ")") or ""))
		if not ok then
			errors = errors + 1
		end
	end

	TRB.Functions.Bar.UpdateHealthBar = function() end
	TRB.Functions.Class.TriggerResourceBarUpdates = function() end
	stubs.fireEvents(parity.releaseEvent, ctx.addonName)
	for i = 1, 20 do
		local _, timerFailures = stubs.fireEvents("TRB_DRAIN_SETUP_" .. i, ctx.addonName)
		if timerFailures == 0 then
			break
		end
	end

	local Color = TRB.Functions.Color
	local resolved = TRB.Data.resolvedIndicators
	local character = TRB.Data.character
	local optionsFrame = CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame
	desktop.ColorPickerFrame:Hide()
	Color:SetUserBarTargets({ "userBar" })

	-- Rows of the driver's own, so no class's conditions are needed. Z is always on, which keeps every resolved table written.
	local rows = {
		a = { enabled = true, color = ROW_A, targets = { own = { bar = true, border = true, endCap = true }, healthBar = { border = true }, text = { current = true } } },
		b = { enabled = true, color = ROW_B, targets = { own = { border = true, background = true } } },
		c = { enabled = true, color = ROW_C, targets = { own = { background = true } } },
		z = { enabled = true, color = ROW_Z, targets = { healthBar = { endCap = true }, userBar = { border = true }, other = { border = true } } },
		g = { enabled = true, isGradient = true, color = ROW_G, targets = { own = { background = true } } },
	}
	-- Two rows whose conditions the pass itself works out: a copy of c, and a custom one.
	rows.copy = { enabled = true, copyOf = "c", color = ROW_C, targets = { own = { background = true } } }
	rows.custom = { enabled = true, custom = { conditions = { { source = "driver" } } }, color = ROW_C, targets = { own = { background = true } } }
	local customMet = false
	TRB.Functions.CooldownManager.ReadCondition = function()
		return customMet
	end
	local shared = { indicatorColors = rows, nodeOrder = { "a", "b", "z" }, gradientOrder = { "g" } }
	local conditions = { a = true, b = true, c = true, z = true, g = false }
	local conditionMap = {}
	local ownColors, otherColors = {}, {}
	local barColorMap = {}
	local ownFlags = {}
	local overrides = {}
	local unavailable = {}
	local seedOwn, seedOwnFlags = true, true
	-- Whether the driver's specialization seeds its tables only when a pass doesn't stand, and what to do in place of seeding.
	local asks, seedError = false, false
	local seeds = 0

	local function Seed()
		seeds = seeds + 1
		if seedError then
			error("a seed that fails")
		end
		wipe(ownColors)
		ownColors.bar, ownColors.border, ownColors.background = BASE, BASE, BASE
		wipe(otherColors)
		otherColors.border = BASE
		wipe(barColorMap)
		barColorMap.other = otherColors
		if seedOwn then
			barColorMap.own = ownColors
		end
		wipe(ownFlags)
		wipe(overrides)
		if seedOwnFlags then
			overrides.own = ownFlags
		end
	end
	---One pass, seeded on every call or only when it has to be.
	---@return boolean full # Whether the pass resolved again
	local function Apply()
		wipe(conditionMap)
		for key, met in pairs(conditions) do
			conditionMap[key] = met
		end
		-- No row targets this, and a pass that resolves again wipes it.
		resolved.healthBar.background = PROBE
		if not asks then
			Seed()
			Color:ApplyIndicatorColors(shared, conditionMap, barColorMap, overrides, unavailable)
		elseif not Color:IsIndicatorPassCurrent(shared, conditionMap, barColorMap, overrides, unavailable) then
			Seed()
			Color:ResolveIndicatorPass(shared, barColorMap, overrides)
		end
		return resolved.healthBar.background ~= PROBE
	end
	---Runs a change, then checks the next pass resolves again and the one after does not.
	---@param label string
	---@param change fun()
	local function Resolves(label, change)
		Apply()
		change()
		local first = Apply()
		local second = Apply()
		check(label .. " resolves again, once", first == true and second == false, tostring(first) .. " " .. tostring(second))
	end

	-- Everything below runs for both kinds of specialization.
	for run = 1, 2 do
		asks = run == 2
		print(asks and "Seeded only for a pass that doesn't stand" or "Seeded on every pass")
		Color:InvalidateIndicatorPass()

		check("the first pass resolves", Apply() == true)
		seeds = 0
		check("a pass with nothing changed does not", Apply() == false and seeds == (asks and 0 or 1), seeds)
		check("and still hands the caller its own bar colors", ownColors.bar == rows.a and ownColors.border == ROW_A and ownColors.background == ROW_B and otherColors.border == ROW_Z,
			tostring(ownColors.border) .. " " .. tostring(ownColors.background) .. " " .. tostring(otherColors.border))
		check("and the elements it claimed", ownFlags.bar == true and ownFlags.border == true and ownFlags.background == true and ownFlags.endCap == true)
		check("and its end cap", resolved.barEndCaps.own == ROW_A and resolved.barEndCaps.other == nil, resolved.barEndCaps.own)
		Color:SetResolvedEndCap("own", nil)
		check("which the next pass resolves again after something else cleared it", Apply() == true and resolved.barEndCaps.own == ROW_A, resolved.barEndCaps.own)
		check("with the shared, custom, and text colors standing", resolved.healthBar.border == ROW_A and resolved.healthBar.endCap == ROW_Z
			and resolved.userBars.userBar.border == ROW_Z and resolved.text.current == ROW_A)

		Resolves("a row turning off", function() conditions.a = false end)
		check("and the next row down takes over", ownColors.border == ROW_B and ownColors.bar == BASE and resolved.healthBar.border == nil and resolved.text.current == nil,
			ownColors.border)
		check("and the elements only it claimed are claimed no longer", ownFlags.bar == nil and ownFlags.endCap == nil and ownFlags.border == true)
		Resolves("a row turning on", function() conditions.a = true end)
		Resolves("a gradient row turning on", function() conditions.g = true end)
		check("and its gradient is resolved", resolved.gradients.own ~= nil and resolved.gradients.own.background == rows.g)
		Resolves("a gradient row turning off", function() conditions.g = false end)
		check("and its gradient is gone", resolved.gradients.own == nil or resolved.gradients.own.background == nil)
		Resolves("an unlearned row", function() unavailable.a = true end)
		Resolves("a row learned again", function() unavailable.a = nil end)
		Resolves("leaving combat under an Only In Combat row", function()
			rows.b.modifiers = { onlyInCombat = true }
			character.inCombat = true
			Apply()
			character.inCombat = false
		end)
		rows.b.modifiers = nil

		conditions.c = false
		for _, key in ipairs({ "copy", "custom" }) do
			local label = key == "copy" and "a copy's built-in condition" or "a custom row's condition"
			shared.nodeOrder = { key, "a", "b", "z" }
			Apply()
			Resolves(label .. " turning on", function() conditions.c, customMet = key == "copy", key == "custom" end)
			check("and its color is read on that pass", ownColors.background == ROW_C, ownColors.background)
			Resolves(label .. " turning off", function() conditions.c, customMet = false, false end)
			check("and the row below shows again", ownColors.background == ROW_B, ownColors.background)
		end
		conditions.c = true
		shared.nodeOrder = { "a", "b", "z" }
		Apply()

		-- A row leaving the list in place, with the rows before it as they were.
		shared.nodeOrder = { "z", "a", "c" }
		Apply()
		Resolves("a met row removed from the end of the list", function() shared.nodeOrder[3] = nil end)
		check("and its color is gone", ownColors.background == BASE, ownColors.background)
		shared.gradientOrder = { "g", "g" }
		conditions.g = true
		Apply()
		Resolves("a met gradient row removed from the end of its list", function() shared.gradientOrder[2] = nil end)
		conditions.g = false
		shared.nodeOrder = { "a", "b", "z" }
		Apply()

		Resolves("a replaced row table", function()
			local copy = {}
			for key, row in pairs(rows) do
				copy[key] = row
			end
			copy.b = { enabled = true, color = ROW_C, targets = rows.b.targets }
			shared.indicatorColors = copy
		end)
		check("and its rows are read", ownColors.background == ROW_C, ownColors.background)
		shared.indicatorColors = rows
		Resolves("a replaced priority list", function() shared.nodeOrder = { "b", "a", "z" } end)
		check("and its order is read", ownColors.border == ROW_B, ownColors.border)
		shared.nodeOrder = { "a", "b", "z" }
		Resolves("a replaced gradient list", function() shared.gradientOrder = { "g" } end)
		Resolves("another color map", function() barColorMap = {} end)
		Resolves("another table of claimed elements", function() overrides = {} end)
		local compositeKey = character.compositeKey
		Resolves("another specialization", function() character.compositeKey = "driver_other" end)
		character.compositeKey = compositeKey
		local classSettings = TRB.Data.settings[character.className]
		local specSettings = classSettings ~= nil and classSettings[character.specName] or nil
		check("the specialization has settings to replace", classSettings ~= nil and specSettings ~= nil)
		if classSettings ~= nil and specSettings ~= nil then
			Resolves("replaced specialization settings", function()
				local copy = {}
				for key, value in pairs(specSettings) do
					copy[key] = value
				end
				classSettings[character.specName] = copy
			end)
			classSettings[character.specName] = specSettings
		end
		Apply()

		-- The caller's own tables, seeded differently.
		if not asks then
			Apply()
			seedOwn = false
			local ok, full = pcall(Apply)
			check("a color map missing a bar it had resolves again", ok and full == true, full)
			seedOwn = true
			check("and with the bar back", Apply() == true and ownColors.border == ROW_A)
			Apply()
			seedOwnFlags = false
			ok, full = pcall(Apply)
			check("claimed elements missing a bar they had resolve again", ok and full == true, full)
			seedOwnFlags = true
			check("and with that bar back", Apply() == true and ownFlags.border == true)
		end
		if asks then
			-- Seeding that fails after a pass was found out of date leaves nothing to rest on.
			Apply()
			conditions.a, seedError = false, true
			check("a seed that errors", pcall(Apply) == false)
			seedError = false
			check("is followed by a pass that resolves again", Apply() == true and ownColors.border == ROW_B and ownColors.bar == BASE, ownColors.border)
			conditions.a, seedError = true, true
			check("a seed that errors for a row turned back on", pcall(Apply) == false)
			seedError = false
			check("is followed by one too", Apply() == true and ownColors.border == ROW_A and ownColors.bar == rows.a, ownColors.border)
		end

		-- A caller with no color map of its own, between two passes of one that has.
		Apply()
		local okBare = pcall(function() Color:ApplyIndicatorColors(shared, conditionMap, nil, nil, unavailable) end)
		check("a caller with no color map resolves again", okBare and resolved.healthBar.background ~= PROBE and resolved.healthBar.border == ROW_A)
		resolved.healthBar.background = PROBE
		okBare = pcall(function() Color:ApplyIndicatorColors(shared, conditionMap, nil, nil, unavailable) end)
		check("and rests on its next pass", okBare and resolved.healthBar.background == PROBE and resolved.healthBar.border == ROW_A)
		check("and the caller with one resolves again after it", Apply() == true and ownColors.border == ROW_A, ownColors.border)

		-- A pass that fails partway leaves nothing to rest on.
		Apply()
		shared.nodeOrder = { "c", "a", "b", "z" }
		rows.c.targets = 5
		check("a pass that errors partway", pcall(Apply) == false)
		rows.c.targets = { own = { background = true } }
		Apply()
		check("is followed by one that resolves again", ownColors.background == ROW_C, ownColors.background)
		shared.nodeOrder = { "a", "b", "z" }
		Apply()
		Resolves("a row edited in place by code that says so", function()
			rows.a.color = ROW_C
			Color:InvalidateIndicatorPass()
		end)
		check("and its color is read", ownColors.border == ROW_C, ownColors.border)
		rows.a.color = ROW_A
		Color:InvalidateIndicatorPass()

		-- Settings edited in place.
		Apply()
		optionsFrame:Show()
		rows.a.color = ROW_C
		check("an edit with the options window open resolves again", Apply() == true and ownColors.border == ROW_C, ownColors.border)
		check("as does every pass while it is open", Apply() == true)
		rows.a.color = ROW_A
		optionsFrame:Hide()
		check("and an edit as it closes", Apply() == true and ownColors.border == ROW_A, ownColors.border)
		check("then passes rest again", Apply() == false)
		desktop.ColorPickerFrame:Show()
		Apply()
		rows.a.color = ROW_C
		check("a color picked after the options window closed resolves again", Apply() == true and ownColors.border == ROW_C, ownColors.border)
		rows.a.color = ROW_A
		desktop.ColorPickerFrame:Hide()
		Apply()
		Apply()

		-- What others do to the resolved tables.
		Resolves("cleared text colors", function() Color:ClearResolvedText() end)
		check("and they are resolved again", resolved.text.current == ROW_A, resolved.text.current)
		Resolves("renamed custom bar targets", function() Color:SetUserBarTargets({ "userBar" }) end)
		check("and they are resolved again", resolved.userBars.userBar.border == ROW_Z, resolved.userBars.userBar.border)

		-- A met gradient row on a text color repaints bar text on every pass.
		rows.g.targets.text = { current = true }
		conditions.g = true
		optionsFrame:Show()
		Apply()
		optionsFrame:Hide()
		Apply()
		TRB.Data.lookupDirty = false
		local rested = Apply() == false
		check("a resting pass under a met gradient row on text still asks for a repaint", rested and TRB.Data.lookupDirty == true, tostring(rested))
		rows.g.targets.text = nil
		conditions.g = false
	end

	print(string.format("DRIVER indicator-pass-skip: %d failures", errors))
	return errors
end

return hooks
