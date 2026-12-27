-- Checks which passes draw a bar of several nodes again, and that a pass that leaves one alone leaves what a full draw
-- would (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")
local watch = desktop.require("drivers.watch")

local hooks = {}
local FILL, BORDER, BACKGROUND, CAP, OTHER = "FF111111", "FF222222", "80333333", "FF444444", "FF555555"
local KEY = "barHoldProbe"

-- Secrets still compare as the numbers they are, so only a hold that asks about one treats it as one.
local secrets = {}
---@param value number
---@return number
local function Secret(value)
	secrets[value + 0.000123] = true
	return value + 0.000123
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	watch.Install()
	desktop.UnitStagger = function() return 0 end
	desktop.issecretvalue = function(value) return secrets[value] == true end
	-- The counts here are ones that 12.2 lets a bar show.
	if desktop.hasanysecretcaps ~= nil then
		desktop.hasanysecretcaps = desktop.issecretvalue
	end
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
	local function try(label, fn)
		local ok, err = xpcall(fn, desktop.debug.traceback)
		if not ok then
			check(label .. " runs without an error", false, err)
		end
		return ok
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

	local Bar, Color, Character, CurveMemo = TRB.Functions.Bar, TRB.Functions.Color, TRB.Functions.Character, TRB.Functions.CurveMemo
	local optionsFrame = desktop.CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame
	desktop.ColorPickerFrame:Hide()
	TRB.Data.resource = TRB.Data.resource or desktop.Enum.PowerType.Mana

	-- What the client reports, which Shake changes.
	local rng = 20
	local function R(count)
		rng = (rng * 16807) % 2147483647
		return rng % count
	end
	local world = { now = 5000, power = 60, points = 2, partial = 0, stacks = 0, charged = nil, runes = {} }
	-- Whole powers that bars show next to the specialization's own resource, by power type.
	local otherPowers = { { token = "RAGE", type = desktop.Enum.PowerType.Rage }, { token = "ENERGY", type = desktop.Enum.PowerType.Energy } }
	for i = 1, 6 do
		world.runes[i] = 0
	end
	desktop.GetTime = function() return world.now end
	desktop.UnitPower = function(_, powerType)
		-- Every point resource, whose unmodified value some classes ask for in tenths.
		return (powerType == TRB.Data.resource2 and world.points) or (powerType ~= TRB.Data.resource and world[powerType]) or world.power
	end
	desktop.UnitPowerMax = function(_, powerType) return powerType == TRB.Data.resource2 and 5 or 100 end
	desktop.UnitPartialPower = function() return world.partial end
	desktop.GetUnitChargedPowerPoints = function() return world.charged end
	desktop.C_Spell.GetSpellCastCount = function() return world.stacks end
	desktop.GetRuneCooldown = function(index)
		local readyAt = world.runes[index]
		return readyAt > world.now and readyAt - 10 or 0, 10, readyAt <= world.now
	end

	-- A bar of the driver's own, drawn the way the class modules draw theirs.
	local group = TRB.Classes.BarGroup:New(desktop.UIParent, "BarHoldTest", 4)
	local settings = { bar = {} }
	local endCap = { enabled = true, color = CAP, width = 2, useBorderColor = true, useBorderColorExceptDefault = false }
	for x = 1, 4 do
		local node = group:GetNode(x)
		node:SetDimensions(40, 20, 2)
		node:SetTextures("fill", "border", "background")
		node:SetMinMax(0, 1)
		node:ApplyEndCap(endCap, BORDER)
	end
	group:SetNodeCount(3)
	---@type { max: integer, count: number, a: any, b: any, c: any, d: any, border: any }
	local want = { max = 3, count = 2 }
	---Draws the bar unless it is held.
	---@return boolean drawn
	local function Pass()
		if Bar:IsGroupHeld(group, want.max, want.count, want.a, want.b, want.c, want.d) then
			return false
		end
		for x = 1, want.max do
			local node = group:GetNode(x)
			node:ClearTimerDuration()
			Bar:SetBarNodeValue(settings, KEY .. x, node, x <= want.count and 1 or 0, 1)
			Bar:PaintCurvedNode(node, KEY, FILL, BORDER, BACKGROUND, nil, want.border, nil, TRB.Data.resource)
		end
		Bar:HoldGroup(group, want.max, want.count, want.a, want.b, want.c, want.d)
		return true
	end
	---Checks that a change has the next pass draw the bar, that the one after leaves it alone, and that drawing it again
	---changes nothing.
	---@param label string
	---@param change fun()
	local function Redraws(label, change)
		Pass()
		local settled = not Pass()
		change()
		local first, second = Pass(), Pass()
		local before = watch.Copy()
		group:DropHold()
		Pass()
		local found = watch.FindChange(before)
		check(label .. " has the bar drawn once", settled and first and not second and found == nil,
			tostring(settled) .. " " .. tostring(first) .. " " .. tostring(second) .. " " .. tostring(found))
	end
	---Checks that something which changes nothing about the bar leaves it alone.
	---@param label string
	---@param change fun()
	local function Keeps(label, change)
		Pass()
		change()
		watch.writes = 0
		local drawn = Pass()
		check(label .. " leaves the bar alone", not drawn and watch.writes == 0, watch.last)
	end
	local function Curve(color)
		return Color:BuildResourceThresholdCurve(nil, BORDER, color, nil, 100)
	end
	local red = { GetRGBA = function() return 1, 0, 0, 1 end }
	local node1, node2, node3 = group:GetNode(1), group:GetNode(2), group:GetNode(3)

	check("The first pass draws the bar", Pass())
	check("A pass with nothing changed leaves it alone", not Pass())
	Redraws("Another count", function() want.count = 3 end)
	Redraws("Fewer nodes", function() want.max = 2 end)
	want.max = 3
	for _, input in ipairs({ "a", "b", "c", "d" }) do
		for _, value in ipairs({ 1, 2, true, false }) do
			Redraws("An input of " .. tostring(value), function() want[input] = value end)
		end
		Redraws("No input", function() want[input] = nil end)
		Redraws("Another table", function() want[input] = {} end)
		Redraws("Another table alike", function() want[input] = {} end)
		want[input] = nil
	end

	-- Values written by something else.
	Redraws("Another value written to a node", function() node2:SetValue(0.5) end)
	Redraws("Another range", function() node3:SetMinMax(0, 2) end)
	Redraws("Its range back", function() node3:SetMinMax(0, 1) end)
	Redraws("A timer bound to a node", function() node1:SetTimerDuration({}) end)
	check("and the timer is gone again", not node1.hasTimerDuration)
	Redraws("A write made to the frame itself", function()
		node2.frame:SetValue(0.25)
		node2:MarkFrameWritten()
	end)
	for _, write in ipairs({
		{ "A value", node2, function() node2:SetValue(0.3) end },
		{ "A range", node3, function() node3:SetMinMax(0, 3) end },
		{ "A timer", node1, function() node1:SetTimerDuration({}) end },
		{ "A timer taken off", node1, function() node1:ClearTimerDuration() end },
		{ "A frame's own write", node2, function() node2:MarkFrameWritten() end },
	}) do
		local node = write[2]
		local before = group.hold.valueEpoch
		write[3]()
		check(write[1] .. " on one node tells what reads the whole bar", group.hold.valueEpoch ~= before and group.hold.valueEpoch == node.valueEpoch,
			tostring(before) .. " " .. tostring(group.hold.valueEpoch) .. " " .. tostring(node.valueEpoch))
	end
	node3:SetMinMax(0, 1)
	-- What reads a fill follows it until it is where a smoothed value sent it.
	node2:SetValue(0.6, true)
	local eased = node2.easedValue
	node2:SetValue(0.4, false)
	check("Only a smoothed value is on its way", eased == 0.6 and node2.easedValue == nil, tostring(eased) .. " " .. tostring(node2.easedValue))
	node1:SetValue(0.6, true)
	node1:SetTimerDuration({})
	node1:ClearTimerDuration()
	check("and none is once a timer is taken off", node1.easedValue == nil, node1.easedValue)

	-- Colors, sizes, and textures written by something else.
	Redraws("Another fill", function() node1:SetColor(OTHER) end)
	Redraws("Another border", function() node3:SetBorderColor(OTHER) end)
	Redraws("Another background", function() node2:SetBackgroundColorFromString(OTHER) end)
	Redraws("A two-color fill", function() node2:SetColorGradient(OTHER, CAP, "horizontal") end)
	Redraws("A curve over a fill", function() node2:SetColorCurve(red) end)
	Redraws("A curve over a border", function() node2:SetBorderColorCurve(red) end)
	Redraws("A curve over a background", function() node2:SetBackgroundColorCurve(red) end)
	Redraws("New textures", function() node3:SetTextures("fill2", "border2", "background2") end)
	Redraws("A new size", function() node1:SetDimensions(50, 20, 2) end)
	Redraws("A new fill direction", function() node1:SetFillDirection("rightLeft") end)
	Redraws("A new End Cap", function() node1:ApplyEndCap({ enabled = true, color = OTHER, width = 3, useBorderColor = true, useBorderColorExceptDefault = false }, BORDER) end)
	Redraws("An End Cap colored by something else", function() node3:ApplyEndCapIndicator(OTHER, nil) end)
	Redraws("An End Cap colored by a curve", function() node3:ApplyEndCapIndicator(nil, red) end)
	Redraws("An icon frame made", function() node1:EnsureIcon() end)
	Redraws("An icon laid out", function() node1:ApplyIconLayout("left", 20, 2, 1, 0) end)
	Redraws("An icon's own border color", function() node1:SetIconBorderColorString("FFFFFFFF") end)
	Redraws("An icon's own background color", function() node1:SetIconBackgroundColorString("FFFFFFFF") end)
	Keeps("A node's own colors written again", function()
		node1:SetColor(FILL)
		node1:SetBorderColor(BORDER)
	end)

	-- The bar itself.
	Redraws("Another number of nodes showing", function() group:SetNodeCount(4) end)
	Keeps("The same number of nodes", function() group:SetNodeCount(4) end)
	Redraws("More nodes made", function() group:SetMaxNodes(5) end)
	Redraws("Fewer nodes allowed", function() group:SetMaxNodes(4) end)
	Redraws("A hold dropped", function() group:DropHold() end)
	Pass()
	Bar:IsGroupHeld(group, want.max, want.count + 1)
	check("A pass that stopped before drawing the bar has the next one draw it", Pass())
	local settledHold = group.hold
	Pass()
	check("Every node, made later or not, shares its bar's hold", group:GetNode(5).hold == settledHold and node1.hold == settledHold)

	-- What the colors were resolved from.
	Redraws("Paint marked stale", function() Color:MarkPaintStale() end)
	Redraws("A specialization's own End Cap color", function() Color:SetResolvedEndCap(KEY, OTHER) end)
	Redraws("No End Cap color", function() Color:SetResolvedEndCap(KEY, nil) end)
	Redraws("The character checked again", function() TRB.Functions.Class:CheckCharacter() end)
	Redraws("The color caches cleared", function() Character:ResetColorCaches() end)

	-- Curves follow the player's resource, and flat colors don't.
	Keeps("The player's resource, with no curve", function() stubs.fireEventWith("UNIT_POWER_FREQUENT", "player", "MANA") end)
	Redraws("A curve over the borders", function()
		want.border = Curve(OTHER)
		Color:MarkPaintStale()
	end)
	for _, event in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
		Redraws("The player's " .. event .. " under a curve", function() stubs.fireEventWith(event, "player", "MANA") end)
		Keeps("The pet's " .. event, function() stubs.fireEventWith(event, "pet", "MANA") end)
	end
	Redraws("Every stored result dropped", function() CurveMemo:Clear() end)
	Redraws("No curve again", function()
		want.border = nil
		Color:MarkPaintStale()
	end)
	Keeps("The player's resource, once no curve is left", function() CurveMemo:Clear() end)

	-- Something that draws on every pass can't be held.
	local gradients = TRB.Data.resolvedIndicators.gradients
	gradients[KEY] = { endCap = { enabled = true, isGradient = true, color = OTHER } }
	Color:MarkPaintStale()
	check("An End Cap that follows the resource has every pass draw the bar", Pass() and Pass() and Pass())
	gradients[KEY] = nil
	Color:MarkPaintStale()
	check("and one more once it is gone", Pass() and not Pass())
	node2.overlaySlots.casting = { drawnAmount = nil }
	group:DropHold()
	check("So does a casting overlay that isn't ready", Pass() and Pass())
	node2.overlaySlots.casting.drawnAmount = 0
	check("and one more once it is", Pass() and not Pass())
	node2.overlaySlots.casting = nil

	-- One node written on every pass, as a recharging charge is.
	Pass()
	Bar:SetHeldNodeValue(settings, KEY .. 3, node3, 0.4, 1)
	check("A held node given a new value shows it", watch.state[node3.frame].SetValue:find("^0%.4") ~= nil, watch.state[node3.frame].SetValue)
	check("and leaves the bar held", not Pass())
	Redraws("The count after it", function() want.count = 1 end)
	Bar:SetHeldNodeValue(settings, KEY .. 9, nil, 1, 1)
	check("A node that isn't there is skipped", not Pass())

	-- A stepped bar, whose nodes all take the count.
	local stepped = TRB.Classes.BarGroup:New(desktop.UIParent, "BarHoldStepped", 3)
	for x = 1, 3 do
		local node = stepped:GetNode(x)
		node:SetDimensions(40, 20, 2)
		node:SetTextures("fill", "border", "background")
		node:SetMinMax(x - 1, x)
		node:ApplyEndCap(endCap, BORDER)
	end
	stepped:SetNodeCount(3)
	local stacks = { count = 1, a = nil }
	local function SteppedPass()
		if Bar:RefreshHeldCount(stepped, 3, stacks.count, stacks.a) then
			return false
		end
		for x = 1, 3 do
			local node = stepped:GetNode(x)
			Bar:SetBarNodeValue(settings, KEY .. "S" .. x, node, stacks.count, x)
			Bar:PaintNode(node, KEY, FILL, BORDER, BACKGROUND)
		end
		Bar:HoldCount(stepped, 3, stacks.count, stacks.a)
		return true
	end
	local function ShownCounts()
		local shown = {}
		for x = 1, 3 do
			shown[x] = watch.state[stepped:GetNode(x).frame].SetValue
		end
		return table.concat(shown, " ")
	end
	---Checks a pass, and that drawing the stepped bar again changes nothing.
	---@param label string
	---@param expected boolean # Whether the pass draws the bar
	local function Steps(label, expected)
		local drawn = SteppedPass()
		local before = watch.Copy()
		stepped:DropHold()
		SteppedPass()
		check(label, drawn == expected and watch.FindChange(before) == nil, tostring(drawn) .. " " .. tostring(watch.FindChange(before)))
	end
	Steps("A stepped bar draws first", true)
	Steps("and not again for the same count", false)
	stacks.count = 2
	Steps("A plain count that changed draws it", true)
	stacks.count = Secret(2)
	Steps("A count turning secret draws it", true)
	watch.writes = 0
	check("and then every pass only gives the nodes the count", not SteppedPass() and watch.writes >= 3, watch.writes)
	stacks.count = Secret(3)
	Steps("Another secret count draws nothing but the count", false)
	check("and every node has it", ShownCounts():find(("%.6f"):format(Secret(3)), 1, true) ~= nil, ShownCounts())
	Bar:SetBarNodeValue(settings, KEY .. "S3", stepped:GetNode(3), 3, 3)
	Steps("A node something else gave a plain value takes the secret count back, End Cap and all", false)
	stacks.a = 5
	Steps("Another input draws it under a secret count", true)
	stacks.count = 3
	Steps("A count turning plain draws it", true)
	Steps("and not again", false)
	stacks.count = Secret(1)
	SteppedPass()
	stepped:GetNode(2):SetBorderColor(OTHER)
	Steps("Another border draws it under a secret count", true)

	-- Every specialization's real update: what it shows after leaving its bars alone is what drawing them again shows.
	TRB.Classes.Talents.IsTalentActive = function(_, spell) return spell ~= nil end
	local noneUnavailable = {}
	Color.GetUnavailableIndicators = function() return noneUnavailable end
	local cdm = TRB.Functions.CooldownManager
	local readSignal = cdm.Read
	cdm.ResolveTrackedSpellId = function(_, _, spellId) return spellId end
	cdm.Read = function(self, trackedId, signal, ...)
		if signal == cdm.Signal.APPLICATIONS or signal == cdm.Signal.STACKS then
			return true, world.stacks, desktop.issecretvalue(world.stacks)
		end
		return readSignal(self, trackedId, signal, ...)
	end

	local force, met = nil, {}
	local isIndicatorPassCurrent = Color.IsIndicatorPassCurrent
	Color.IsIndicatorPassCurrent = function(self, sharedColors, map, ...)
		if force ~= nil then
			for key, row in pairs(sharedColors ~= nil and sharedColors.indicatorColors or {}) do
				if not row.isGradient then
					map[key] = met[key] == true
				end
			end
		end
		return isIndicatorPassCurrent(self, sharedColors, map, ...)
	end
	-- Which bars were asked about, how often each was left alone and drawn, and which bar names paint a node.
	local asked, barKeys = {}, {}
	-- Whether nothing changed since the last update, and a bar whose own update had written over it even so.
	local isRepeat, rewritten = false, nil
	local isGroupPaintHeld, isGroupHeld = Bar.IsGroupPaintHeld, Bar.IsGroupHeld
	Bar.IsGroupPaintHeld = function(self, target, ...)
		local isHeld = isGroupPaintHeld(self, target, ...)
		local entry = asked[target] or { held = 0, drawn = 0 }
		asked[target] = entry
		if isHeld then
			entry.held = entry.held + 1
		else
			entry.drawn = entry.drawn + 1
		end
		return isHeld
	end
	Bar.IsGroupHeld = function(self, target, ...)
		local isHeld = isGroupHeld(self, target, ...)
		if isRepeat and not isHeld and target.hold.painted then
			rewritten = target
		end
		return isHeld
	end
	for _, name in ipairs({ "PaintNode", "PaintCurvedNode" }) do
		local paint = Bar[name]
		Bar[name] = function(self, node, barKey, ...)
			if barKey ~= nil and node.group ~= nil and asked[node.group] ~= nil then
				barKeys[barKey] = true
			end
			return paint(self, node, barKey, ...)
		end
	end

	local function Update()
		try("power", function() Character:UpdateResourceValues() end)
		try("the update", function() TRB.Functions.Class:TriggerResourceBarUpdates() end)
	end
	---@return table # Stands for a duration object
	local function NewDuration()
		return setmetatable({}, { __index = function() return function() return 1 end end })
	end
	---Changes some of what the bars are drawn from.
	---@param rows string[]
	local function Shake(rows)
		world.now = world.now + 0.05 + R(30) / 10
		local hasNewPower = R(2) == 0
		if hasNewPower then world.power = R(101) end
		if R(3) == 0 then world.points = R(6) end
		world.partial = R(3) == 0 and 0 or R(1001)
		if R(3) == 0 then world.stacks = R(2) == 0 and R(13) or Secret(R(13)) end
		if R(4) == 0 then world.charged = R(2) == 0 and { 1 + R(5) } or nil end
		for i = 1, 6 do
			if R(5) == 0 then world.runes[i] = world.now + R(10) end
		end
		stubs.fireEvents("RUNE_POWER_UPDATE", ctx.addonName)
		stubs.fireEvents("UNIT_POWER_POINT_CHARGE", ctx.addonName)
		if hasNewPower or R(2) == 0 then stubs.fireEventWith("UNIT_POWER_FREQUENT", "player", "MANA") end
		for _, other in ipairs(otherPowers) do
			if R(3) == 0 then
				-- Often full, where an Overcap gradient shows.
				world[other.type] = R(2) == 0 and 100 or R(101)
				stubs.fireEventWith("UNIT_POWER_FREQUENT", "player", other.token)
			end
		end
		for _, snapshot in pairs(TRB.Data.snapshotData.snapshots) do
			local buff, cooldown = snapshot.buff, snapshot.cooldown
			if R(3) == 0 and buff ~= nil then
				buff.applications = R(5)
				buff.isActive = buff.applications > 0
			end
			-- The Brews bar binds its fills to the game's own timers.
			if cooldown ~= nil and TRB.Frames.barGroups.brews ~= nil and R(3) == 0 then
				cooldown.isActive = R(2) == 0
				cooldown.onCooldown = cooldown.isActive and R(2) == 0
				cooldown.durationObject = cooldown.isActive and NewDuration() or nil
				cooldown.rechargeDurationObject = cooldown.durationObject
			end
			if cooldown ~= nil and cooldown.useManualCharges and R(3) == 0 then
				cooldown.manualCharges = R(cooldown.manualMaxCharges + 1)
				local isRecharging = cooldown.manualCharges < cooldown.manualMaxCharges and R(4) > 0
				cooldown.manualCooldownDuration = 10
				cooldown.manualCooldownExpires = isRecharging and world.now + 1 + R(10) or nil
			end
		end
		if R(4) == 0 and #rows > 0 then
			local key = rows[1 + R(#rows)]
			met[key] = not met[key]
		end
		TRB.Data.character.inCombat = R(3) > 0
		if R(4) == 0 then TRB.Data.character.isStealthed = not TRB.Data.character.isStealthed end
		if R(12) == 0 then
			TRB.Functions.Class:CheckCharacter()
		end
	end

	-- The bars each specialization's update can leave alone, by their group names.
	local expected = ({
		mainline = {
			deathknight_blood = "boneShield secondary", deathknight_frost = "secondary", deathknight_unholy = "secondary",
			demonhunter_devourer = "secondary", demonhunter_vengeance = "secondary",
			druid_balance = "energy formMana mana rage secondary", druid_feral = "formMana rage secondary",
			druid_guardian = "energy formMana secondary", druid_restoration = "energy rage secondary",
			evoker_devastation = "secondary", evoker_preservation = "secondary", evoker_augmentation = "secondary",
			hunter_survival = "secondary",
			-- A client that refuses cast counts never shows the Arcane Salvo bar.
			mage_arcane = TRB.Classes.BarNode.refusesCastCounts and "secondary" or "arcaneSalvo secondary", mage_frost = "secondary shatter",
			monk_brewmaster = "brews", monk_windwalker = "secondary",
			paladin_holy = "secondary", paladin_protection = "secondary", paladin_retribution = "secondary",
			priest_discipline = "secondary utility", priest_holy = "holyWords lightweaver utility", priest_shadow = "mana utility",
			rogue_assassination = "secondary", rogue_outlaw = "secondary", rogue_subtlety = "secondary",
			shaman_elemental = "mana", shaman_enhancement = "secondary",
			warlock_affliction = "secondary", warlock_demonology = "secondary", warlock_destruction = "secondary",
			warrior_fury = "secondary",
		},
		forever = { druid_general = "eclipse energy rage secondary", mage_general = "secondary", rogue_general = "secondary" },
		classic = { druid_general = "energy rage secondary", rogue_general = "secondary" },
		tbc = { druid_general = "energy rage secondary", rogue_general = "secondary" },
	})[TRB.Flavor.id]
	local entries = {}
	for _, entry in ipairs(Character:GetSpecRegistryEntriesOrdered()) do
		if entry.classId == ctx.classId then
			entries[#entries + 1] = entry
		end
	end
	for _, entry in ipairs(entries) do
		local label = entry.compositeKey
		force = nil
		if TRB.Data.character.compositeKey ~= label then
			desktop.GetSpecialization = function() return entry.specId end
			desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
			stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
			Drain("SPEC")
		end
		check(label .. ": the specialization is live", TRB.Data.character.compositeKey == label)

		-- Bars that a new install or a shapeshift form hides are drawn too.
		for _, ownSettings in ipairs({ TRB.Data.settings[entry.className][entry.specName], Character:GetActiveSpecCache().settings }) do
			for _, displayBar in pairs(ownSettings.displayBar) do
				if type(displayBar) == "table" then
					displayBar.neverShow, displayBar.hideConditions = false, {}
				end
			end
		end
		TRB.Functions.BarVisibility:MarkDirty()
		-- Past the render transition the specialization's bars fade in with.
		world.now = world.now + 5
		wipe(asked)
		wipe(barKeys)
		wipe(met)
		rewritten = nil
		Update()
		Update()
		local indicatorColors = TRB.Data.settings[entry.className][entry.specName].colors.shared.indicatorColors
		local rows, keys = {}, {}
		for barKey in pairs(barKeys) do
			keys[#keys + 1] = barKey
		end
		table.sort(keys)
		for key in pairs(indicatorColors) do
			rows[#rows + 1] = key
		end
		table.sort(rows)
		-- Every row claims some of the elements of the bars being checked.
		for _, key in ipairs(rows) do
			local row = indicatorColors[key]
			row.enabled = true
			row.targets = row.targets or {}
			for _, barKey in ipairs(keys) do
				row.targets[barKey] = { bar = R(2) == 0, border = R(2) == 0, background = R(2) == 0, endCap = R(3) == 0 }
			end
		end
		force = true
		Color:MarkPaintStale()

		local late = nil
		for step = 1, 80 do
			Shake(rows)
			-- Whatever ends at this time ends on the first of these.
			Update()
			isRepeat = true
			Update()
			isRepeat = false
			local before = watch.Copy()
			for target in pairs(asked) do
				target:DropHold()
			end
			-- Seeds the colors again too, which may only have come from settings.
			Color:MarkPaintStale()
			Update()
			local found = watch.FindChange(before)
			if found ~= nil and late == nil then
				late = "step " .. step .. ": " .. found
			end
			Update()
		end
		check(label .. ": drawing its bars again changes nothing", late == nil, late)

		local names, idle, own = {}, nil, nil
		for name, target in pairs(TRB.Frames.barGroups) do
			local entryAsked = asked[target]
			if target == rewritten then
				own = name
			end
			if entryAsked ~= nil then
				names[#names + 1] = name
				if entryAsked.held == 0 or entryAsked.drawn == 0 then
					idle = name .. ": left alone " .. entryAsked.held .. ", drawn " .. entryAsked.drawn
				end
			end
		end
		table.sort(names)
		check(label .. ": each of them is both drawn and left alone", idle == nil, idle)
		check(label .. ": writing one node of a bar leaves the rest alone", rewritten == nil, own)
		-- A bar this client can't fill is never drawn.
		local descriptor = Character:GetActiveSpecDescriptor()
		local unavailableBars = descriptor ~= nil and descriptor.unavailableBars or {}
		local wanted = {}
		for name in (expected[label] or ""):gmatch("%S+") do
			if not unavailableBars[name] then
				wanted[#wanted + 1] = name
			end
		end
		check(label .. ": the bars it can leave alone are the ones listed", table.concat(names, " ") == table.concat(wanted, " "),
			table.concat(names, " "))
	end

	print(string.format("DRIVER bar-holds: %d failures", errors))
	return errors
end

return hooks
