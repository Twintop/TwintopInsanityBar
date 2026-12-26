-- Checks that a spell threshold line redraws on the pass anything its draw reads changes, and on no other pass, and
-- that a node lists the lines it can draw whenever that changes (settings in harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")

local KEY = "lineSkipTest"
local ID = 990010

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
	local overlapModes = TRB.Data.constants.thresholdIconOverlapModes
	local rangeInvalid = TRB.Data.constants.rangeInvalid
	thresholds.behavior = thresholds.behavior or {}
	thresholds.behavior.hideNoTarget = { enabled = false, outOfCombat = false }
	thresholds.behavior.hideOnCooldown = { enabled = false, mode = "time", timeMax = 1, gcdsMax = 1 }
	thresholds.behavior.trackCooldowns = true
	thresholds.icons.overlapMode = overlapModes.OFF
	thresholds.icons.enabled = true
	TRB.Data.character.inCombat = true
	settings.bar = settings.bar or {}
	settings.bar.border = settings.bar.border or 1

	local optionsFrame = CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame

	-- What the line's rules and its spell answer from.
	-- With `wears`, a ThresholdLine method, the line takes a shared color instead of `color` and `level`.
	local world = { show = true, color = "FF00FF00", level = levels.thresholdOver, cost = 30, range = true, wears = nil }
	---The range the client last answered, as its events store it.
	---@param range any
	local function SetRange(range)
		world.range = range
		TRB.Data.cache.values.range[ID] = range
	end
	SetRange(true)
	local bar = TRB.Classes.ThresholdBar:New()
	local spell = {
		id = ID,
		settingKey = KEY,
		barTarget = bar.barTarget,
		hasCooldown = false,
		rangeCheck = true,
		attributes = { driver = true },
		usableUntil = 0,
		texture = 136000,
		GetCacheKey = function() return KEY end,
		GetPrimaryResourceCost = function() return world.cost end,
		RefreshStaleUsable = function() end,
		GetRangeResult = function() return world.range end,
		GetIsSpellInRange = function() return world.range == true end,
		IsUsable = function() return true end,
		HasNoValidTarget = function() return world.range == rangeInvalid end,
		GetRankedId = function() return ID end,
	}
	thresholds.thresholdDictionary[KEY] = { enabled = true, behavior = { noTarget = "hideAlways" } }

	---A node with no line frames yet.
	---@return table node
	---@return table frames # The list its line frames register in
	local function NewNode()
		local frame, holder = CreateFrame("Frame"), { frames = {} }
		return {
			width = 200,
			height = 20,
			GetFrame = function() return frame end,
			GetThresholds = function() return holder.frames end,
			RegisterThreshold = function(_, line) holder.frames[#holder.frames + 1] = line end,
			ClearThresholds = function() holder.frames = {} end,
		}, holder.frames
	end
	local node, nodeThresholds = NewNode()
	bar:Set(node, 100)
	local state = TRB.Classes.ThresholdState:New()
	state:Refresh(settings)
	local data = { thresholdSpells = { spell }, spells = {}, talents = TRB.Data.talents, requireKnown = false }
	local snowflakes = {
		before = {
			driver = function(line)
				line.show, line.color, line.frameLevel = world.show, world.color, world.level
				if world.wears ~= nil then
					line[world.wears](line)
				end
				return true
			end,
		},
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
	---@param kept (fun(cache: table): any)? # What the draw keeps of a change made with an edit, which redraws on its own
	local function Redraws(label, change, kept)
		local before = kept ~= nil and kept(TRB.Data.cache.values.threshold[KEY])
		change()
		local first, second = Pass(), Pass()
		check(label .. " redraws the line once", first == 1 and second == 0, tostring(first) .. " then " .. tostring(second))
		if kept ~= nil then
			local after = kept(TRB.Data.cache.values.threshold[KEY])
			check(label .. " changes what is drawn", before ~= after, tostring(before) .. " then " .. tostring(after))
		end
	end
	---An in-place edit as the options window makes one, which has the next pass read the settings again.
	---@param change fun()
	---@return fun()
	local function Edited(change)
		return function()
			change()
			optionsFrame:Show()
			TRB.Functions.Settings:GetEditEpoch()
			optionsFrame:Hide()
		end
	end
	---A change to what the learned lines are picked from, as a spec switch or a spellbook event makes one.
	---@param change fun()
	---@return fun()
	local function Relearned(change)
		return function()
			change()
			TRB.Data.cache.thresholdLearnedVersion = TRB.Data.cache.thresholdLearnedVersion + 1
		end
	end

	check("The first pass draws the line", Pass() == 1)
	check("A pass with nothing changed doesn't", Pass() == 0 and Pass() == 0)
	local frame = nodeThresholds[1]
	check("and the line stays shown", frame ~= nil and frame:IsShown() == true)

	world.show = false
	check("A hidden rule result hides the line on the next pass", Pass() == 0 and frame:IsShown() == false)
	check("and it stays hidden", Pass() == 0 and frame:IsShown() == false)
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
	Redraws("A bar with settings of its own", function() bar:Set(node, 120, nil, { fillDirection = "rightLeft", border = settings.bar.border, width = 260, height = 26 }) end)
	Redraws("The spec's bar settings again", function() bar:Set(node, 120) end)
	Redraws("A new icon", Relearned(function() spell.texture = 136001 end), function(cache) return cache.texture end)
	Redraws("Range data read again", function() TRB.Data.cache.values.rangeInfo = {} end)
	check("The line shows in range", frame:IsShown() == true)
	local allColors = settings.colors.threshold
	allColors.outOfRange = allColors.outOfRange or { show = true, enabled = true, color = "FF440000" }
	allColors.outOfRange.show, allColors.outOfRange.enabled = true, true
	Edited(function() end)()
	Pass()
	Redraws("Going out of range", function() SetRange(false) end)
	check("which leaves it shown", frame:IsShown() == true)
	Redraws("Losing a valid target", function() SetRange(rangeInvalid) end)
	check("which hides a line set to hide without one", frame:IsShown() == false)
	Redraws("Gaining a valid target", function() SetRange(true) end)
	check("which shows it", frame:IsShown() == true)
	Redraws("Losing it with no range stored", function()
		SetRange(rangeInvalid)
		TRB.Data.cache.values.range[ID] = nil
	end)
	check("which hides it too", frame:IsShown() == false)
	SetRange(true)
	Pass()
	-- A spell with ranks stores its range under the rank it has now, so the line asks the spell.
	Relearned(function() spell.rankIds = { ID, ID + 1 } end)()
	Pass()
	Redraws("Losing a valid target for a spell with ranks", function() world.range = rangeInvalid end)
	check("which hides it", frame:IsShown() == false)
	Relearned(function() spell.rankIds = nil end)()
	SetRange(true)
	Pass()
	Redraws("Leaving combat", function() TRB.Data.character.inCombat = false end)
	Redraws("A new shared line width", Edited(function() thresholds.properties.width = (thresholds.properties.width or 2) + 2 end),
		function(cache) return cache.lineThickness end)
	Redraws("A new shared icon size", Edited(function() thresholds.icons.width = (thresholds.icons.width or 24) + 6 end),
		function(cache) return cache.iconWidth end)
	-- Every other shared setting the draw reads, one at a time, with the line in a state that shows it.
	local icons = thresholds.icons
	local colors = settings.colors.threshold
	colors.unusable = { show = true, enabled = true, color = "FF808080" }
	local function LineColor(cache) return cache.color end
	local function IsLineShown() return frame:IsShown() end
	local function InRange() end
	local function OutOfRange() SetRange(false) end
	local function Unusable() world.level = levels.thresholdUnusable end
	local function Wears(method) return function() world.wears = method end end
	---@type { [1]: string, [2]: fun(), [3]: (fun(cache: table): any), [4]: fun() }[]
	local sharedChanges = {
		{ "The shared overlap border setting", function() thresholds.properties.overlapBorder = not thresholds.properties.overlapBorder end,
			function(cache) return cache.overlapBorder end, InRange },
		{ "The shared icon desaturation", function() icons.desaturated = not icons.desaturated end, function() return node:GetThresholds()[1].icon.texture.trbDesaturated end, InRange },
		{ "The shared Over color", function() colors.over.color = "FF112233" end, LineColor, Wears("Over") },
		{ "The shared Under color", function() colors.under.color = "FF223344" end, LineColor, Wears("Under") },
		{ "The shared Unusable color", function() colors.unusable.color = "FF334455" end, LineColor, Wears("Unusable") },
		{ "The shared out of range color", function() colors.outOfRange.color = "FF123456" end, LineColor, OutOfRange },
		{ "The shared out of range enabled setting", function() colors.outOfRange.enabled = false end, LineColor, OutOfRange },
		{ "The shared out of range show setting", function() colors.outOfRange.show = false end, IsLineShown, OutOfRange },
		{ "The shared unusable enabled setting", function() colors.unusable.enabled = false end, IsLineShown, Unusable },
		{ "The shared unusable show setting", function() colors.unusable.show = false end, IsLineShown, Unusable },
		{ "Extending lines to their icons", function() icons.extendLineToIcon = not icons.extendLineToIcon end, function(cache) return cache.extendLine end, InRange },
		{ "A new shared icon height", function() icons.height = (icons.height or 24) + 6 end, function(cache) return cache.iconHeight end, InRange },
		{ "A new shared icon x offset", function() icons.xPos = (icons.xPos or 0) + 3 end, function(cache) return cache.iconXPos end, InRange },
		{ "A new shared icon y offset", function() icons.yPos = (icons.yPos or 12) + 3 end, function(cache) return cache.iconYPos end, InRange },
		{ "A new shared icon side", function() icons.relativeTo = icons.relativeTo == "TOP" and "BOTTOM" or "TOP" end,
			function(cache) return cache.iconRelativeTo end, InRange },
		{ "A new shared icon border", function() icons.border = (tonumber(icons.border) or 2) + 1 end, function(cache) return cache.iconBorder end, InRange },
	}
	TRB.Data.character.inCombat = true
	for _, change in ipairs(sharedChanges) do
		change[4]()
		Pass()
		Redraws(change[1], Edited(change[2]), change[3])
		SetRange(true)
		world.level, world.wears = levels.thresholdUnder, nil
	end
	Edited(function() colors.outOfRange.show, colors.outOfRange.enabled = true, true end)()
	SetRange(false)
	Pass()
	Redraws("Leaving combat out of range", function() TRB.Data.character.inCombat = false end, LineColor)
	Redraws("and entering it again", function() TRB.Data.character.inCombat = true end, LineColor)
	for _, isShown in ipairs({ true, false }) do
		Edited(function()
			colors.outOfRange.show = isShown
			thresholds.thresholdDictionary[KEY].colors = { outOfRange = { mode = "off", color = "FF77AA44" } }
		end)()
		SetRange(true)
		Pass()
		local cache = TRB.Data.cache.values.threshold[KEY]
		local color, isGray = cache.color, frame.icon.texture.trbDesaturated
		SetRange(false)
		Pass()
		check("A line that ignores being out of range looks the same there where the shared setting " .. (isShown and "shows" or "hides") .. " lines",
			frame:IsShown() == true and cache.color == color and frame.icon.texture.trbDesaturated == isGray, tostring(color) .. " then " .. tostring(cache.color))
	end
	Edited(function()
		colors.outOfRange.show = true
		thresholds.thresholdDictionary[KEY].colors = nil
	end)()
	SetRange(true)
	Pass()
	Redraws("Turning shared icons off", Edited(function() icons.enabled = false end), function(cache) return cache.iconShown end)
	Redraws("Turning them back on", Edited(function() icons.enabled = true end), function(cache) return cache.iconShown end)
	Redraws("A reset display cache", function() TRB.Data.cache.values.threshold = {} end)
	Redraws("A replaced settings entry", Edited(function()
		thresholds.thresholdDictionary[KEY] = { enabled = true, behavior = { noTarget = "hideAlways" }, line = { enabled = true, width = 11 } }
	end), function(cache) return cache.lineThickness end)
	check("The line is shown", frame:IsShown() == true)
	Redraws("A line hidden from outside", function() Threshold:Hide(KEY, frame) end)
	check("and shows it again", frame:IsShown() == true)

	optionsFrame:Show()
	check("With the options window open, every pass draws", Pass() == 1 and Pass() == 1)
	optionsFrame:Hide()
	check("Closing it draws once more, then stops", Pass() == 1 and Pass() == 0)

	bar:Set(node, 0)
	world.cost = 0
	check("A bar with no maximum draws on every pass", Pass() == 1 and Pass() == 1)
	world.cost = 45
	bar:Set(node, 120)
	check("and stops a pass after it has one again", Pass() == 1 and Pass() == 0)

	-- A line following a cooldown.
	local cooldown = TRB.Classes.SnapshotCooldown:New({ spell = spell })
	Redraws("A line that starts following a cooldown", Relearned(function()
		spell.hasCooldown = true
		state.snapshotData.snapshots[ID] = { cooldown = cooldown }
	end))
	Redraws("A recharge starting with a charge left", function()
		cooldown.charges = 1
		cooldown.onCooldown = true
		cooldown.version = cooldown.version + 1
	end)
	Redraws("A recharge starting over with a charge left", function() cooldown.version = cooldown.version + 1 end)
	-- What its icon shows of that recharge. Each setting is put back before the next one.
	cooldown.onCooldown, cooldown.isActive = false, true
	icons.showCooldown, icons.showCooldownText, icons.rechargeMode = true, true, "edge"
	Edited(function() end)()
	Pass()
	for _, change in ipairs({
		{ "The shared cooldown swipe setting", "showCooldown", false },
		{ "The shared cooldown text setting", "showCooldownText", false },
		{ "The shared recharge display", "rechargeMode", "full" },
		{ "Hiding a recharge with a charge left", "rechargeMode", "hidden" },
	}) do
		local before = icons[change[2]]
		Redraws(change[1], Edited(function() icons[change[2]] = change[3] end),
			function(cache) return tostring(cache.swipeStyle) .. " " .. tostring(cache.swipeVersion) end)
		Edited(function() icons[change[2]] = before end)()
		Pass()
	end
	cooldown.onCooldown, cooldown.isActive = true, false
	Pass()
	Redraws("That recharge ending with no other change", function() cooldown.onCooldown = false end)
	Redraws("The cooldown starting with no charges left", function()
		cooldown.charges = 0
		cooldown.onCooldown = true
		cooldown.version = cooldown.version + 1
	end)
	Redraws("A charge back while it runs", function() cooldown.charges = 1 end)
	Redraws("and spent again", function() cooldown.charges = 0 end)
	Redraws("That cooldown ending", function()
		cooldown.onCooldown = false
		cooldown.version = cooldown.version + 1
	end)
	Redraws("A recharge flag set with no other change", function() cooldown.isActive = true end)
	Redraws("That flag clearing", function() cooldown.isActive = false end)
	Redraws("A cooldown starting with no version change", function() cooldown.onCooldown = true end)
	Redraws("and ending the same way", function() cooldown.onCooldown = false end)
	-- A line hidden until a window of its cooldown goes by the time left.
	local hideOnCooldown = thresholds.behavior.hideOnCooldown
	Edited(function() hideOnCooldown.enabled = true end)()
	Pass()
	check("A line that hides on cooldown is left alone while none runs", Pass() == 0 and Pass() == 0)
	cooldown.onCooldown = true
	check("and drawn on every pass while one does", Pass() == 1 and Pass() == 1 and Pass() == 1)
	cooldown.charges = 1
	check("but not with a charge left", Pass() == 1 and Pass() == 0)
	cooldown.charges, cooldown.onCooldown = 0, false
	check("Once it ends, one more pass draws, then none", Pass() == 1 and Pass() == 0)
	Redraws("Turning that hiding off", Edited(function() hideOnCooldown.enabled = false end))
	-- A curve writes the line's color itself, so the plain color it had is written again once the curve lets go.
	world.color = nil
	Pass()
	check("A line whose color a curve owns forgets its plain color", TRB.Data.cache.values.threshold[KEY].color == nil)
	world.color = "FFFF0000"
	Pass()
	world.show, world.color = false, nil
	Pass()
	check("and so does one hidden while the curve owns it", TRB.Data.cache.values.threshold[KEY].color == nil)
	world.show, world.color = true, "FFFF0000"
	Redraws("The plain color after it", function() end)
	state.snapshotData.snapshots[ID] = nil

	-- What a node lists. Each spell keeps its own frame, whichever of them can draw.
	local learned = TRB.Data.cache.thresholdSpellsByKey
	local asked, taken, known, costs = {}, {}, {}, {}
	---@param id integer
	---@param key string
	---@param entry table # Its settings
	---@param fields table?
	---@return table
	local function NewSpell(id, key, entry, fields)
		local new = setmetatable({
			id = id,
			settingKey = key,
			barTarget = "primary",
			hasCooldown = false,
			attributes = {},
			usableUntil = 0,
			texture = 136000,
			primaryResourceType = 3,
			GetCacheKey = function() return key end,
			GetPrimaryResourceCost = function()
				asked[key] = true
				if costs[key] == false then
					return nil
				end
				return costs[key] or 30
			end,
			IsUsable = function() return true end,
			IsKnown = function() return known[key] ~= false end,
			RefreshStaleUsable = function() end,
		}, { __index = TRB.Classes.SpellThreshold })
		for field, value in pairs(fields or {}) do
			new[field] = value
		end
		thresholds.thresholdDictionary[key] = entry
		return new
	end
	local spells = {
		NewSpell(990011, "listShown", { enabled = true }),
		NewSpell(990012, "listOff", { enabled = false }),
		NewSpell(990013, "listSoundOnly", { enabled = false, audio = { enabled = true, sound = "sound" } }),
		NewSpell(990014, "listOtherResource", { enabled = true }, { primaryResourceType = 1 }),
		NewSpell(990015, "listPvp", { enabled = true }, { isPvp = true }),
		NewSpell(990016, "listTalent", { enabled = true }, { isTalent = true }),
		NewSpell(990017, "listStealth", { enabled = true }, { attributes = { stealth = true } }),
		NewSpell(990018, "listStance", { enabled = true }, { attributes = { stances = { cat = true } } }),
		NewSpell(990019, "listOtherBar", { enabled = true }, { barTarget = "secondary" }),
		NewSpell(990020, "listCooldown", { enabled = true }, { hasCooldown = true }),
	}
	-- Frame order: every spell on this bar, listed or not.
	local order = { "listShown", "listOff", "listSoundOnly", "listOtherResource", "listPvp", "listTalent", "listStealth", "listStance", "listCooldown" }
	local listNode = NewNode()
	local listBar = TRB.Classes.ThresholdBar:New()
	listBar:Set(listNode, 100, 3)
	local listData = { thresholdSpells = spells, spells = {}, requireKnown = true,
		talents = { IsTalentActive = function(_, talent) return taken[talent.settingKey] == true end } }
	state.isStealthed, state.stance = false, nil
	---Runs one pass and answers which of the node's lines are shown.
	---@return string
	local function Shown()
		draws = 0
		for key in pairs(asked) do
			asked[key] = nil
		end
		local ok, err = pcall(Threshold.UpdateSpellThresholds, Threshold, listBar, state, listData, nil)
		if not ok then
			return tostring(err)
		end
		local names = {}
		for i, lineFrame in ipairs(listNode:GetThresholds()) do
			if lineFrame:IsShown() then
				names[#names + 1] = order[i]
			end
		end
		return table.concat(names, " ")
	end
	---@param label string
	---@param expected string
	---@param change fun()?
	local function Lists(label, expected, change)
		if change ~= nil then
			change()
		end
		local first, second = Shown(), Shown()
		check(label, first == expected and second == expected and draws <= 1, first .. " then " .. second .. ", " .. draws .. " draws")
	end
	learned.listPvp = nil
	Lists("Only the lines that can draw are shown", "listShown listCooldown")
	check("Every spell on the bar has a frame", #listNode:GetThresholds() == #order)
	check("A line that is off, or that this bar's resource or a PvP talent leaves out, asks nothing",
		not asked.listOff and not asked.listOtherResource and not asked.listPvp and not asked.listOtherBar)
	check("A line that only plays a sound still runs its rules", asked.listSoundOnly == true and asked.listShown == true)
	Lists("Entering stealth shows a stealth line on the next pass", "listShown listStealth listCooldown", function() state.isStealthed = true end)
	Lists("and leaving it hides the line", "listShown listCooldown", function() state.isStealthed = false end)
	Lists("A stance shows its line on the next pass", "listShown listStance listCooldown", function() state.stance = "cat" end)
	Lists("and another hides it", "listShown listCooldown", function() state.stance = "bear" end)
	Lists("Forgetting a spell hides its line on the next pass", "listCooldown", function() known.listShown = false end)
	Lists("and learning it shows the line", "listShown listCooldown", function() known.listShown = true end)
	Lists("A free spell's line hides", "listCooldown", function() costs.listShown = 0 end)
	Lists("and so does one with no cost", "listCooldown", function() costs.listShown = false end)
	Lists("and one past the bar's maximum", "listCooldown", function() costs.listShown = 101 end)
	Lists("The line shows at the maximum itself", "listShown listCooldown", function() costs.listShown = 100 end)
	costs.listShown = nil
	Lists("Taking a talent shows its line", "listShown listTalent listCooldown", Relearned(function() taken.listTalent = true end))
	Lists("and dropping it hides the line", "listShown listCooldown", Relearned(function() taken.listTalent = false end))
	Lists("Learning a PvP talent shows its line", "listShown listPvp listCooldown", Relearned(function() learned.listPvp = spells[5] end))
	Lists("and losing it hides the line", "listShown listCooldown", Relearned(function() learned.listPvp = nil end))
	Lists("Turning a line on shows it", "listShown listOff listCooldown", Edited(function() thresholds.thresholdDictionary.listOff.enabled = true end))
	Lists("and off hides it", "listShown listCooldown", Edited(function() thresholds.thresholdDictionary.listOff.enabled = false end))
	Lists("The bar's other resource swaps the lines", "listOtherResource", function() listBar:Set(listNode, 100, 1) end)
	Lists("and swaps them back", "listShown listCooldown", function() listBar:Set(listNode, 100, 3) end)
	local otherData = { thresholdSpells = spells, spells = {}, requireKnown = false, talents = listData.talents }
	known.listShown = false
	local innerData = listData
	Lists("Another data table is followed on the next pass", "listShown listCooldown", function() listData = otherData end)
	-- Listed again under data that never asks for a known rank.
	Relearned(function() end)()
	Shown()
	Lists("and so is the first one again", "listCooldown", function() listData = innerData end)
	known.listShown = true
	local innerBar, innerState = listBar, state
	listBar = TRB.Classes.ThresholdBar:New()
	listBar:Set(listNode, 100, 3)
	Shown()
	check("A line's rules get the bar of the pass that runs them", listNode.spellLines[1].bar == listBar)
	state = TRB.Classes.ThresholdState:New()
	state:Refresh(settings)
	Shown()
	check("and its state", listNode.spellLines[1].state == state)
	listBar, state = innerBar, innerState
	-- Frame order again: the cooldown line is ninth, behind lines that aren't listed.
	local cooldownFrame = listNode:GetThresholds()[9]
	Shown()
	check("A line's level counts every line ahead of it, listed or not",
		cooldownFrame:GetFrameLevel() == levels.thresholdOver - 8 * 3 - levels.thresholdOffsetLine, cooldownFrame:GetFrameLevel())
	local realSpells = TRB.Data.cache.thresholdSpells
	---Sets the cooldown line's icon priority as a redraw does: every line cache is new, then the offsets are read again.
	---@param icon table?
	local function Prioritized(icon)
		thresholds.thresholdDictionary.listCooldown.icon = icon
		TRB.Data.cache.values.threshold = {}
		Threshold:RefreshThresholdIconPriorities()
		Shown()
	end
	TRB.Data.cache.thresholdSpells = spells
	Prioritized({ priority = "high" })
	check("A high priority icon raises its line above the rest of its state",
		cooldownFrame:GetFrameLevel() == levels.thresholdOver + 3 - levels.thresholdOffsetLine, cooldownFrame:GetFrameLevel())
	TRB.Data.cache.thresholdSpells = realSpells
	Prioritized(nil)
	listData.thresholdSpells = { spells[1], spells[2] }
	Shown()
	check("A shorter spell list drops the rest", asked.listShown == true and not asked.listCooldown and not asked.listStealth)
	-- The dropped lines' frames stay as they were until the node's lines are rebuilt, as they are on a spec switch.
	listNode:ClearThresholds()
	Lists("New frames are made and drawn on", "listShown listCooldown", function() listData.thresholdSpells = spells end)
	local before = listNode:GetThresholds()[1]
	listNode:ClearThresholds()
	Lists("and made again when they are cleared", "listShown listCooldown")
	check("on frames of their own", listNode:GetThresholds()[1] ~= before and listNode:GetThresholds()[1]:IsShown())
	check("where a hidden line's cache follows its new frame too", TRB.Data.cache.values.threshold.listStealth.frame == listNode:GetThresholds()[7])

	-- An untracked cooldown never reaches the line's rules, and another snapshot table's cooldown does.
	local ownCooldown = TRB.Classes.SnapshotCooldown:New({ spell = spells[10] })
	ownCooldown.onCooldown, ownCooldown.charges = true, 0
	local innerSnapshotData = state.snapshotData
	local function CooldownColor()
		Shown()
		return TRB.Data.cache.values.threshold.listCooldown.color
	end
	check("With no cooldown, the line is Over", CooldownColor() == colors.over.color)
	state.snapshotData = { snapshots = { [990020] = { cooldown = ownCooldown } }, attributes = {} }
	check("A replaced snapshot table's cooldown colors the line Unusable", CooldownColor() == colors.unusable.color)
	Edited(function() thresholds.behavior.trackCooldowns = false end)()
	check("Turning cooldown tracking off colors it Over", CooldownColor() == colors.over.color)
	local cooldownLine = listNode.spellLines[listNode.spellLines.count]
	check("and has the line follow no cooldown", cooldownLine.key == "listCooldown" and cooldownLine.cooldown == nil, cooldownLine.key)
	Edited(function() thresholds.behavior.trackCooldowns = true end)()
	check("and turning it on colors it Unusable again", CooldownColor() == colors.unusable.color)
	state.snapshotData = innerSnapshotData

	-- Snowflakes: another set takes over on the next pass, and each line's own handler replaces the generic rules.
	local isSpecial = true
	local handled = { spells = { listShown = function(line)
		if isSpecial then
			line:Special("unusable")
		end
	end } }
	spells[1].isSnowflake = true
	Shown()
	Threshold:UpdateSpellThresholds(listBar, state, listData, handled)
	local handledLine = listNode.spellLines[1]
	check("A snowflake's handler colors its line once it is handed in",
		handledLine.frameLevel == levels.thresholdHighPriority and handledLine.color == colors.unusable.color, handledLine.frameLevel)
	isSpecial = false
	Threshold:UpdateSpellThresholds(listBar, state, listData, handled)
	check("A handler that sets nothing leaves the line Over", handledLine.frameLevel == levels.thresholdOver and handledLine.color == colors.over.color,
		handledLine.frameLevel)
	spells[1].isSnowflake = nil

	-- Icons that overlap. The line with the lower key wins the only row.
	listData.thresholdSpells = { spells[1], spells[2] }
	thresholds.thresholdDictionary.listOff.enabled = true
	listNode:ClearThresholds()
	local function IconsShown()
		Shown()
		Shown()
		local lines = listNode:GetThresholds()
		return tostring(lines[1].icon:IsShown()) .. " " .. tostring(lines[2].icon:IsShown())
	end
	Edited(function() icons.overlapMode = overlapModes.OFF end)()
	check("With overlap allowed, both icons show", IconsShown() == "true true")
	local bucketLevel = listNode:GetThresholds()[1].icon:GetFrameLevel()
	Edited(function() icons.overlapMode = overlapModes.TOP_ONLY end)()
	check("Showing only the top icon hides the other", IconsShown() == "true false" or IconsShown() == "false true", IconsShown())
	check("above every line", listNode:GetThresholds()[1].icon:GetFrameLevel() > bucketLevel)
	local winner = listNode:GetThresholds()[1].icon:IsShown() and 1 or 2
	known[order[winner]] = false
	Shown()
	Shown()
	check("Hiding the top line gives its place to the other", listNode:GetThresholds()[3 - winner].icon:IsShown() == true)
	known[order[winner]] = true
	check("and showing it again takes the place back", IconsShown() == (winner == 1 and "true false" or "false true"), IconsShown())
	Threshold:Hide(order[winner], listNode:GetThresholds()[winner])
	known[order[winner]] = false
	Shown()
	Shown()
	check("and so does hiding one already hidden from outside", listNode:GetThresholds()[3 - winner].icon:IsShown() == true)
	known[order[winner]] = true
	IconsShown()
	Edited(function() thresholds.thresholdDictionary[order[winner]].enabled = false end)()
	Shown()
	Shown()
	check("and so does turning its line off", listNode:GetThresholds()[3 - winner].icon:IsShown() == true)
	Edited(function() thresholds.thresholdDictionary[order[winner]].enabled = true end)()
	IconsShown()
	Shown()
	check("With nothing moving, no line draws", draws == 0, draws)
	-- A curve that may hide its line leaves the layout, which hands the icon's level back for the next pass to write.
	spells[winner].attributes.curved = true
	local curved = { before = { curved = function(line)
		line.color = nil
		return true
	end } }
	local raisedLevel = listNode:GetThresholds()[winner].icon:GetFrameLevel()
	Edited(function() thresholds.thresholdDictionary[order[winner]].colors = { under = { mode = "hidden" } } end)()
	for _ = 1, 2 do
		Threshold:UpdateSpellThresholds(listBar, state, listData, curved)
	end
	local curvedIcon = listNode:GetThresholds()[winner].icon
	check("A line whose curve may hide it gives its icon's place to the other", listNode:GetThresholds()[3 - winner].icon:IsShown() == true)
	check("and takes its state's level back", raisedLevel > bucketLevel and curvedIcon:GetFrameLevel() == bucketLevel - (winner - 1) * 3,
		raisedLevel .. " then " .. curvedIcon:GetFrameLevel() .. ", state " .. bucketLevel)
	Edited(function() thresholds.thresholdDictionary[order[winner]].colors = nil end)()
	IconsShown()
	known[order[winner]] = false
	Shown()
	Edited(function() icons.overlapMode = overlapModes.OFF end)()
	Shown()
	check("Allowing overlap again takes a hidden line out of the layout", listNode:GetThresholds()[winner].trbIconLayout.layout == nil)
	known[order[winner]] = true
	check("and shows both", IconsShown() == "true true", IconsShown())
	Shown()
	check("at the levels their states give them", listNode:GetThresholds()[1].icon:GetFrameLevel() == bucketLevel, listNode:GetThresholds()[1].icon:GetFrameLevel())

	for _ = 1, 2 do
		local learnedBefore = TRB.Data.cache.thresholdLearnedVersion
		TRB.Functions.Character:RefreshThresholdSpellsLearned()
		check("Learning lines again has every node list them again", TRB.Data.cache.thresholdLearnedVersion ~= learnedBefore)
	end

	-- A line colored by a curve over the resource wears its own colors out of range, whether or not its draw runs.
	spell.hasCooldown = false
	SetRange(true)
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
	-- The level the line has before its curve, once a check sets one.
	local curveLevel = nil
	snowflakes.before.driver = function(line)
		line.frameLevel = curveLevel or line.frameLevel
		line:ApplyCostCurve(2, 30)
		return true
	end
	Relearned(function() end)()
	colors.over.color, colors.under.color = "FF00FF00", "FF00FF00"
	local ownOutOfRange = { mode = "override", color = "FF77AA44" }
	---@type { label: string, colors: table?, inRange: string, outOfRange: string? }[]
	local curveCases = {
		{ label = "with no colors of its own", inRange = "FF00FF00", outOfRange = "FF440000" },
		{ label = "with a Static color", colors = { colorMode = "static", staticColor = { color = "FF00AAFF" }, outOfRange = ownOutOfRange },
			inRange = "FF00AAFF", outOfRange = "FF00AAFF" },
		{ label = "with its own out of range color", colors = { colorMode = "dynamic", outOfRange = ownOutOfRange }, inRange = "FF00FF00", outOfRange = "FF77AA44" },
		{ label = "that hides out of range", colors = { colorMode = "dynamic", outOfRange = { mode = "hidden" } }, inRange = "FF00FF00" },
		{ label = "that ignores being out of range", colors = { colorMode = "dynamic", outOfRange = { mode = "off", color = "FF77AA44" } }, inRange = "FF00FF00", outOfRange = "FF00FF00" },
	}
	for _, case in ipairs(curveCases) do
		for _, shared in ipairs({ "shows", "hides" }) do
			Edited(function()
				thresholds.thresholdDictionary[KEY] = { enabled = true, colors = case.colors }
				colors.outOfRange = { show = shared == "shows", enabled = true, color = "FF440000" }
			end)()
			-- nil for a line that hides out of range, by its own setting or the shared one.
			local expected = (case.colors ~= nil or shared == "shows") and case.outOfRange or nil
			local isShown = expected ~= nil
			local curveFrame = node:GetThresholds()[1]
			SetRange(true)
			Pass()
			check("In range, a curve line " .. case.label .. " has its curve's color", painted == case.inRange and curveFrame:IsShown() == true, painted)
			SetRange(false)
			local results = {}
			for pass = 1, 3 do
				Pass()
				if curveFrame:IsShown() ~= isShown or (isShown and painted ~= expected) then
					results[#results + 1] = "pass " .. pass .. ": " .. tostring(painted) .. (curveFrame:IsShown() and "" or ", hidden")
				end
			end
			check("Out of range where the shared setting " .. shared .. " lines, a curve line " .. case.label
				.. (isShown and " keeps its color" or " stays hidden") .. " on every pass", #results == 0, table.concat(results, "; "))
		end
	end
	-- Where the shared setting hides lines, only a line's own color shows it, and its own Hide and icon choices still apply.
	curveLevel = levels.thresholdUnder
	---Draws the curve line in range, then on three passes out of it.
	---@param entry table # The line's own settings
	---@return table frame
	local function OutOfRangeWith(entry)
		Edited(function()
			thresholds.thresholdDictionary[KEY] = entry
			colors.outOfRange = { show = false, enabled = true, color = "FF440000" }
			thresholds.icons.desaturated = true
		end)()
		SetRange(true)
		Pass()
		SetRange(false)
		for _ = 1, 3 do
			Pass()
		end
		return node:GetThresholds()[1]
	end
	local hidden = { mode = "hidden" }
	check("There, a curve line with its own out of range color stays hidden at the Under level its own setting hides",
		OutOfRangeWith({ enabled = true, colors = { colorMode = "dynamic", under = hidden, outOfRange = ownOutOfRange } }):IsShown() == false)
	check("and shows at an Under level nothing hides",
		OutOfRangeWith({ enabled = true, colors = { colorMode = "dynamic", over = hidden, outOfRange = ownOutOfRange } }):IsShown() == true)
	curveLevel = levels.thresholdOver
	check("It stays hidden at the Over level its own setting hides, too",
		OutOfRangeWith({ enabled = true, colors = { colorMode = "dynamic", over = hidden, outOfRange = ownOutOfRange } }):IsShown() == false)
	for _, case in ipairs({
		{ "Static", { colorMode = "static", staticColor = { color = "FF00AAFF" } } },
		{ "own out of range", { colorMode = "dynamic", outOfRange = ownOutOfRange } },
	}) do
		local colored = OutOfRangeWith({ enabled = true, colors = case[2], icon = { enabled = true, desaturated = false } })
		check("The icon of a line with its " .. case[1] .. " color keeps its color there when the line's own icon setting says so",
			colored:IsShown() == true and colored.icon.texture.trbDesaturated ~= true)
		colored = OutOfRangeWith({ enabled = true, colors = case[2] })
		check("and turns gray there without one", colored:IsShown() == true and colored.icon.texture.trbDesaturated == true)
	end
	local faded = OutOfRangeWith({ enabled = true, colors = { colorMode = "dynamic", under = hidden, outOfRange = ownOutOfRange } })
	SetRange(true)
	Pass()
	check("Back in range, the icon has its color again", faded.icon.texture.trbDesaturated == false)
	-- What a curve below its hidden Under color, and its icon's own curve, leave on the icon.
	faded.icon:SetAlpha(0)
	faded.icon.texture.trbVertexWhite = false
	SetRange(false)
	Pass()
	check("Out of range again, a line in its own color shows its icon", faded:IsShown() == true and faded.icon:GetAlpha() == 1, faded.icon:GetAlpha())
	check("without the tint its curve gave", faded.icon.texture.trbVertexWhite == true)
	check("and gray, as on the first trip", faded.icon.texture.trbDesaturated == true)
	-- A new resource value applies the curve again without a draw, so both have to give the icon the same gray.
	for _, case in ipairs({
		{ "The icon of a Static line stays gray out of range out of combat", nil, false, true },
		{ "and in combat with its own icon setting off, in color", { enabled = true, desaturated = false }, true, false },
		{ "The icon of a Dynamic line that ignores being out of range keeps its color, too", { enabled = true, desaturated = true }, true, false,
			{ colorMode = "dynamic", outOfRange = { mode = "off" } } },
	}) do
		TRB.Data.character.inCombat = case[3]
		local line = OutOfRangeWith({ enabled = true, colors = case[5] or { colorMode = "static", staticColor = { color = "FF00AAFF" } }, icon = case[2] })
		Edited(function() colors.outOfRange.show = true end)()
		local grays = {}
		for pass = 1, 3 do
			TRB.Functions.CurveMemo.powerVersion = TRB.Functions.CurveMemo.powerVersion + 1
			Pass()
			grays[pass] = line.icon.texture.trbDesaturated
		end
		check(case[1], line:IsShown() == true and grays[1] == case[4] and grays[2] == case[4] and grays[3] == case[4], tostring(grays[1]) .. " " .. tostring(grays[2]) .. " " .. tostring(grays[3]))
	end
	TRB.Data.character.inCombat = true
	-- In range, the icon's own curve tints it only where the line's own setting, before the shared one, asks for gray.
	for _, own in ipairs({ true, false }) do
		Edited(function()
			thresholds.thresholdDictionary[KEY] = { enabled = true, colors = { colorMode = "dynamic" }, icon = { enabled = true, desaturated = own } }
			thresholds.icons.desaturated = not own
		end)()
		SetRange(true)
		Pass()
		local tinted = node:GetThresholds()[1].icon.texture.trbVertexWhite ~= true
		check("In range, a line's own icon setting " .. (own and "tints" or "doesn't tint") .. " its icon against the shared one", tinted == own, tinted)
	end
	Color.SetThresholdColor, Color.SetThresholdColorFromCurve = innerColor, innerCurve

	-- A frame goes to another spell with what the first one's curve and cooldown left on its icon.
	local OTHER = "lineSkipOther"
	local handed = node:GetThresholds()[1]
	local texture = handed.icon.texture
	local innerTint, tint = texture.SetVertexColor, "gray"
	texture.SetVertexColor = function(self, r, g, b, a)
		tint = table.concat({ r, g, b, a }, " ")
		return innerTint(self, r, g, b, a)
	end
	handed.icon:SetAlpha(0)
	texture.trbVertexWhite = false
	handed.icon.cooldown.trbStart, handed.icon.cooldown.trbDuration = 100, 8
	thresholds.thresholdDictionary[OTHER] = { enabled = true }
	snowflakes.before.plain = function(line)
		line.color, line.frameLevel = "FF00FF00", levels.thresholdOver
		return true
	end
	Relearned(function()
		data.thresholdSpells = { setmetatable({ id = ID + 5, settingKey = OTHER, attributes = { plain = true }, GetCacheKey = function() return OTHER end }, { __index = spell }) }
	end)()
	check("Another spell's line draws on the frame of the first", Pass() == 1 and node:GetThresholds()[1] == handed and handed:IsShown() == true)
	check("and shows its icon", handed.icon:GetAlpha() == 1, handed.icon:GetAlpha())
	check("without the first one's tint", tint == "1 1 1 1", tint)
	check("or cooldown", handed.icon.cooldown.trbStart == 0 and handed.icon.cooldown.trbDuration == 0,
		tostring(handed.icon.cooldown.trbStart) .. " " .. tostring(handed.icon.cooldown.trbDuration))

	Threshold.AdjustThresholdDisplay = innerAdjust
	return errors
end

return hooks
