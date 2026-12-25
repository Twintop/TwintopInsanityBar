-- Checks that a spell threshold line redraws on the pass anything its draw reads changes, and on no other pass
-- (settings in harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local KEY = "lineSkipTest"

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
	local settings = TRB.Functions.Character:GetActiveSpecCache().settings
	local thresholds = settings.thresholds
	local levels = TRB.Data.constants.frameLevels
	thresholds.behavior = thresholds.behavior or {}
	thresholds.behavior.hideNoTarget = { enabled = false, outOfCombat = false }
	thresholds.behavior.hideOnCooldown = { enabled = false, mode = "time", timeMax = 1, gcdsMax = 1 }
	thresholds.icons.overlapMode = TRB.Data.constants.thresholdIconOverlapModes.OFF
	TRB.Data.character.inCombat = true
	settings.bar = settings.bar or {}
	settings.bar.border = settings.bar.border or 1

	local optionsFrame = CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame

	-- What the line's rules and its spell answer from.
	local world = { show = true, color = "FF00FF00", level = levels.thresholdOver, cost = 30, inRange = true, noTarget = false }
	local bar = TRB.Classes.ThresholdBar:New()
	local spell = {
		id = 990010,
		settingKey = KEY,
		barTarget = bar.barTarget,
		hasCooldown = false,
		attributes = {},
		texture = 136000,
		GetPrimaryResourceCost = function() return world.cost end,
		RefreshStaleUsable = function() end,
		IsUsable = function() return true end,
		GetIsSpellInRange = function() return world.inRange end,
		HasNoValidTarget = function() return world.noTarget end,
		GetRankedId = function() return 990010 end,
	}
	thresholds.thresholdDictionary[KEY] = { enabled = true, behavior = { noTarget = "hideAlways" } }

	local nodeFrame = CreateFrame("Frame")
	local nodeThresholds = {}
	local node = {
		width = 200,
		height = 20,
		GetFrame = function() return nodeFrame end,
		GetThresholds = function() return nodeThresholds end,
		RegisterThreshold = function(_, frame) nodeThresholds[#nodeThresholds + 1] = frame end,
	}
	bar:Set(node, 100)
	local state = TRB.Classes.ThresholdState:New()
	state:Refresh(settings)
	local data = { thresholdSpells = { spell }, spells = {}, talents = TRB.Data.talents, requireKnown = false }
	local snowflakes = {
		before = function(line)
			line.show, line.color, line.frameLevel = world.show, world.color, world.level
			return true
		end,
	}

	local draws = 0
	local innerAdjust = Threshold.AdjustThresholdDisplay
	Threshold.AdjustThresholdDisplay = function(...)
		draws = draws + 1
		return innerAdjust(...)
	end
	---Runs one pass and answers how many times the line drew.
	---@return integer
	local function Pass()
		draws = 0
		local ok, err = pcall(Threshold.UpdateSpellThresholds, Threshold, bar, state, data, snowflakes)
		if not ok then
			check("The pass runs without an error", false, err)
			return -1
		end
		return draws
	end
	---Checks that a change redraws the line on the next pass and that the pass after it doesn't.
	---@param label string
	---@param change fun()
	local function Redraws(label, change)
		change()
		local first, second = Pass(), Pass()
		check(label .. " redraws the line once", first == 1 and second == 0, tostring(first) .. " then " .. tostring(second))
	end

	check("The first pass draws the line", Pass() == 1)
	check("A pass with nothing changed doesn't", Pass() == 0 and Pass() == 0)
	local frame = nodeThresholds[1]
	check("and the line stays shown", frame ~= nil and frame:IsShown() == true)

	world.show = false
	check("A hidden rule result hides the line on the next pass", Pass() == 1 and frame:IsShown() == false)
	-- A hidden line's draw is short, so it isn't skipped.
	check("and it stays hidden", Pass() >= 0 and frame:IsShown() == false)
	Redraws("A shown rule result", function() world.show = true end)
	check("and shows it", frame:IsShown() == true)
	Redraws("A new color", function() world.color = "FFFF0000" end)
	Redraws("A new state", function() world.level = levels.thresholdUnder end)
	Redraws("A new cost", function() world.cost = 45 end)
	Redraws("A new bar maximum", function() bar:Set(node, 120) end)
	Redraws("A wider bar", function() node.width = 260 end)
	Redraws("A taller bar", function() node.height = 26 end)
	Redraws("A new bar border", function() settings.bar.border = settings.bar.border + 2 end)
	Redraws("A new fill direction", function() settings.bar.fillDirection = "rightLeft" end)
	Redraws("A new icon", function() spell.texture = 136001 end)
	Redraws("Going out of range", function() world.inRange = false end)
	Redraws("Losing a valid target", function() world.noTarget = true end)
	check("which hides a line set to hide without one", frame:IsShown() == false)
	Redraws("Gaining a valid target", function() world.noTarget = false end)
	Redraws("Leaving combat", function() TRB.Data.character.inCombat = false end)
	Redraws("A new shared line width", function() thresholds.properties.width = (thresholds.properties.width or 2) + 2 end)
	Redraws("A new shared icon size", function() thresholds.icons.width = (thresholds.icons.width or 24) + 6 end)
	-- Every other shared setting the draw reads, one at a time.
	local icons = thresholds.icons
	local colors = settings.colors.threshold
	colors.outOfRange = colors.outOfRange or { show = true, enabled = true, color = "FF440000" }
	colors.unusable = colors.unusable or { show = true, enabled = true, color = "FF808080" }
	local sharedChanges = {
		{ "The shared overlap border setting", function() thresholds.properties.overlapBorder = not thresholds.properties.overlapBorder end },
		{ "The shared icon desaturation", function() icons.desaturated = not icons.desaturated end },
		{ "The shared out of range show setting", function() colors.outOfRange.show = not colors.outOfRange.show end },
		{ "The shared out of range enabled setting", function() colors.outOfRange.enabled = not colors.outOfRange.enabled end },
		{ "The shared out of range color", function() colors.outOfRange.color = "FF123456" end },
		{ "The shared unusable show setting", function() colors.unusable.show = not colors.unusable.show end },
		{ "The shared unusable enabled setting", function() colors.unusable.enabled = not colors.unusable.enabled end },
		{ "Extending lines to their icons", function() icons.extendLineToIcon = not icons.extendLineToIcon end },
		{ "A new shared icon height", function() icons.height = (icons.height or 24) + 6 end },
		{ "A new shared icon x offset", function() icons.xPos = (icons.xPos or 0) + 3 end },
		{ "A new shared icon y offset", function() icons.yPos = (icons.yPos or 12) + 3 end },
		{ "A new shared icon side", function() icons.relativeTo = icons.relativeTo == "TOP" and "BOTTOM" or "TOP" end },
		{ "A new shared icon border", function() icons.border = (tonumber(icons.border) or 2) + 1 end },
		{ "The shared cooldown swipe setting", function() icons.showCooldown = not icons.showCooldown end },
		{ "The shared cooldown text setting", function() icons.showCooldownText = not icons.showCooldownText end },
		{ "The shared recharge display", function() icons.rechargeMode = icons.rechargeMode == "edge" and "hidden" or "edge" end },
		{ "Staggering overlapping icons", function() icons.overlapMode = TRB.Data.constants.thresholdIconOverlapModes.STAGGER end },
		{ "Letting icons overlap again", function() icons.overlapMode = TRB.Data.constants.thresholdIconOverlapModes.OFF end },
	}
	TRB.Data.character.inCombat = true
	Pass()
	for _, change in ipairs(sharedChanges) do
		Redraws(change[1], change[2])
	end
	Redraws("Turning shared icons off", function() thresholds.icons.enabled = false end)
	Redraws("A reset display cache", function() TRB.Data.cache.values.threshold = {} end)
	Redraws("A replaced settings entry", function()
		thresholds.thresholdDictionary[KEY] = { enabled = true, behavior = { noTarget = "hideAlways" } }
	end)
	world.inRange = true
	Pass()
	check("Back in range, the line is shown", frame:IsShown() == true)
	Redraws("A line hidden from outside", function() Threshold:Hide(KEY, frame) end)
	check("and shows it again", frame:IsShown() == true)

	optionsFrame:Show()
	check("With the options window open, every pass draws", Pass() == 1 and Pass() == 1)
	optionsFrame:Hide()
	check("Closing it draws once more, then stops", Pass() == 1 and Pass() == 0)

	-- A line following a cooldown.
	local cooldown = TRB.Classes.SnapshotCooldown:New({ spell = spell })
	spell.hasCooldown = true
	state.snapshotData.snapshots[spell.id] = { cooldown = cooldown }
	check("A line that starts following a cooldown redraws once", Pass() == 1 and Pass() == 0)
	Redraws("A recharge starting with a charge left", function()
		cooldown.charges = 1
		cooldown.onCooldown = true
		cooldown.version = cooldown.version + 1
	end)
	Redraws("That recharge ending with no other change", function() cooldown.onCooldown = false end)
	cooldown.charges = 0
	cooldown.onCooldown = true
	cooldown.version = cooldown.version + 1
	check("While its cooldown runs with no charges, every pass draws", Pass() == 1 and Pass() == 1 and Pass() == 1)
	cooldown.onCooldown = false
	cooldown.version = cooldown.version + 1
	check("Once it ends, one more pass draws, then none", Pass() == 1 and Pass() == 0)
	Redraws("A recharge flag set with no other change", function() cooldown.isActive = true end)
	Redraws("That flag clearing", function() cooldown.isActive = false end)
	-- A cooldown that starts and ends without its version moving looks, afterward, like it never ran.
	cooldown.onCooldown = true
	check("A cooldown that starts with no version change still draws on every pass", Pass() == 1 and Pass() == 1)
	local unusableColor = TRB.Data.cache.values.threshold[KEY].color
	world.color = "FF0000FF"
	Pass()
	world.color = "FFFF0000"
	cooldown.onCooldown = false
	check("and when it ends the same way, the line still redraws once", Pass() == 1 and Pass() == 0)
	check("back in the color its rule gives", TRB.Data.cache.values.threshold[KEY].color == "FFFF0000" and unusableColor ~= nil,
		TRB.Data.cache.values.threshold[KEY].color)

	state.snapshotData.snapshots[spell.id] = nil
	spell.hasCooldown = false
	-- A line colored by a curve over the resource is painted on every pass, whether or not its draw runs.
	local Color = TRB.Functions.Color
	local painted = nil
	local innerColor, innerCurve = Color.SetThresholdColor, Color.SetThresholdColorFromCurve
	Color.SetThresholdColor = function(self, threshold, color, ...)
		painted = color
		return innerColor(self, threshold, color, ...)
	end
	Color.SetThresholdColorFromCurve = function(self, threshold, result, ...)
		local r, g, b, a = result:GetRGBA()
		painted = string.format("%02X%02X%02X%02X", a * 255 + 0.5, r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5)
		return innerCurve(self, threshold, result, ...)
	end
	snowflakes.before = function(line)
		line:ApplyCostCurve(2, 30)
		return true
	end
	colors.over.color, colors.under.color = "FF00FF00", "FF00FF00"
	local ownOutOfRange = { mode = "override", color = "FF77AA44" }
	---@type { label: string, colors: table?, inRange: string, outOfRange: string? }[]
	local curveCases = {
		{ label = "with no colors of its own", inRange = "FF00FF00", outOfRange = "FF440000" },
		{ label = "with a Static color", colors = { colorMode = "static", staticColor = { color = "FF00AAFF" }, outOfRange = ownOutOfRange },
			inRange = "FF00AAFF", outOfRange = "FF00AAFF" },
		{ label = "with its own out of range color", colors = { colorMode = "dynamic", outOfRange = ownOutOfRange }, inRange = "FF00FF00", outOfRange = "FF77AA44" },
		{ label = "that hides out of range", colors = { colorMode = "dynamic", outOfRange = { mode = "hidden" } }, inRange = "FF00FF00" },
	}
	for _, case in ipairs(curveCases) do
		thresholds.thresholdDictionary[KEY] = { enabled = true, colors = case.colors }
		for _, shared in ipairs({ "shows", "hides" }) do
			colors.outOfRange = { show = shared == "shows", enabled = true, color = "FF440000" }
			-- nil for a line that hides out of range, by its own setting or the shared one.
			local expected = (case.colors ~= nil or shared == "shows") and case.outOfRange or nil
			local isShown = expected ~= nil
			world.inRange = true
			Pass()
			check("In range, a curve line " .. case.label .. " has its curve's color", painted == case.inRange and frame:IsShown() == true, painted)
			world.inRange = false
			local results = {}
			for pass = 1, 3 do
				Pass()
				if frame:IsShown() ~= isShown or (isShown and painted ~= expected) then
					results[#results + 1] = "pass " .. pass .. ": " .. tostring(painted) .. (frame:IsShown() and "" or ", hidden")
				end
			end
			check("Out of range where the shared setting " .. shared .. " lines, a curve line " .. case.label
				.. (isShown and " keeps its color" or " stays hidden") .. " on every pass", #results == 0, table.concat(results, "; "))
		end
	end
	Color.SetThresholdColor, Color.SetThresholdColorFromCurve = innerColor, innerCurve

	Threshold.AdjustThresholdDisplay = innerAdjust
	return errors
end

return hooks
