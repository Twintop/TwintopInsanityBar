-- Checks the bars whose count the client tells plainly out of combat and keeps secret in it, and the custom lines on them (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")
local watch = desktop.require("drivers.watch")

local hooks = {}
-- Three of whatever the client counts, past the lines at two.
local COUNT, LINE = 3, 2
local STATIC_COLOR = "FF336699"
local world = { now = 5000, isSecret = false }
-- The range each node was last given, as the stubs' status bars don't keep one.
local ranges = {}

-- Secrets still compare as the numbers they are, so only code that asks about one treats it as one.
local SECRET = COUNT + 0.000123
-- 12.2 lets a bar show any secret count but a spell's cast count.
local CAST_SECRET = COUNT + 0.000456
---@return number
local function Count()
	return world.isSecret and SECRET or COUNT
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	watch.Install()
	desktop.issecretvalue = function(value) return value == SECRET or value == CAST_SECRET end
	if desktop.hasanysecretcaps ~= nil then
		desktop.hasanysecretcaps = function(value) return value == SECRET end
	end
	desktop.GetTime = function() return world.now end
	desktop.UnitStagger = function() return 0 end
	desktop.UnitPartialPower = function() return 0 end
	desktop.C_Spell.GetSpellCastCount = function() return world.isSecret and CAST_SECRET or COUNT end
	desktop.C_Spell.GetSpellCharges = function()
		return { currentCharges = Count(), maxCharges = 5, cooldownStartTime = 0, cooldownDuration = 0, chargeModRate = 1, isActive = false }
	end
end

function hooks.afterLoad(ctx)
	-- The News popup needs UI the stubs lack, and its error would stop the deferred setup.
	ctx.TRB.Functions.News.Init = function() end
	local BarNode = ctx.TRB.Classes.BarNode
	local setMinMax = BarNode.SetMinMax
	BarNode.SetMinMax = function(self, min, max, ...)
		ranges[self] = { min, max }
		return setMinMax(self, min, max, ...)
	end
	-- Every buff the Cooldown Manager is asked about has the count as its stacks.
	local cdm = ctx.TRB.Functions.CooldownManager
	local resolve, read = cdm.ResolveTrackedSpellId, cdm.Read
	cdm.ResolveTrackedSpellId = function(self, sourceGroup, spellId, ...)
		return resolve(self, sourceGroup, spellId, ...) or spellId
	end
	cdm.Read = function(self, spellId, signal, ...)
		if signal == cdm.Signal.APPLICATIONS then
			return true, Count()
		end
		return read(self, spellId, signal, ...)
	end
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

	local Character, Settings, Threshold = TRB.Functions.Character, TRB.Functions.Settings, TRB.Functions.Threshold
	local optionsFrame = desktop.CreateFrame("Frame")
	optionsFrame:Hide()
	TRB.Frames.optionsFrame = optionsFrame

	-- The bars a draw gave a secret count, and those it gave one that the client refuses.
	local counted, refused = {}, {}
	local BarNode = TRB.Classes.BarNode
	local setValue = BarNode.SetValue
	BarNode.SetValue = function(self, value, ...)
		if desktop.issecretvalue(value) and self.group ~= nil then
			counted[self.group] = true
			refused[self.group] = BarNode.IsRefusedValue(value) or nil
		end
		return setValue(self, value, ...)
	end

	---Has the client tell of every count again, and draws.
	---@param isSecret boolean
	local function Update(isSecret)
		world.isSecret = isSecret
		world.now = world.now + 5
		TRB.Data.character.inCombat = isSecret
		for spellId in pairs(TRB.Data.spellsData.spellsById) do
			stubs.fireEventWith("SPELL_UPDATE_USES", spellId)
		end
		stubs.fireEventWith("SPELL_UPDATE_CHARGES")
		-- Out of combat the custom lines are only looked at again when something the text reads has changed.
		TRB.Data.lookupDirty = true
		for _ = 1, 2 do
			local ok, err = xpcall(function() TRB.Functions.Class:TriggerResourceBarUpdates() end, desktop.debug.traceback)
			if not ok then
				check("the update runs without an error", false, err)
			end
		end
	end

	-- The bars that show such a count, by specialization. Ignore Pain's absorb isn't among them: its buff is down here, so it stays 0.
	local expected = {
		deathknight_blood = "boneShield coagulatingBlood",
		demonhunter_vengeance = "secondary",
		-- A client that refuses cast counts never shows the Arcane Salvo bar.
		mage_arcane = TRB.Classes.BarNode.refusesCastCounts and "" or "arcaneSalvo",
		mage_fire = "secondary",
		mage_frost = "shatter",
	}
	for _, entry in ipairs(Character:GetSpecRegistryEntriesOrdered()) do
		if entry.classId == ctx.classId then
			local label = entry.compositeKey
			if TRB.Data.character.compositeKey ~= label then
				desktop.GetSpecialization = function() return entry.specId end
				desktop.C_SpecializationInfo.GetSpecialization = desktop.GetSpecialization
				stubs.fireEvents("PLAYER_SPECIALIZATION_CHANGED", ctx.addonName)
				Drain("SPEC")
			end
			local settings = Character:GetActiveSpecCache().settings
			for _, displayBar in pairs(settings.displayBar) do
				if type(displayBar) == "table" then
					displayBar.neverShow, displayBar.alwaysShow = false, true
				end
			end
			TRB.Functions.BarVisibility:MarkDirty()

			-- A Dynamic and a Static line on every bar that takes one. Line frames outlive a specialization, so each has lines of its own.
			local frameKeys = { dynamic = {}, static = {} }
			for _, target in ipairs(Threshold:GetCustomThresholdBarTargets(settings)) do
				for mode, keys in pairs(frameKeys) do
					local name = "secretCount" .. label .. mode .. target.key:gsub("%W", "")
					local key = Settings:GetCustomThresholdDictionaryKey(name)
					settings.thresholds.customThresholds[name] = Settings:NormalizeCustomThresholdLine(
						{ guid = name, name = name, barTarget = target.key, value = LINE, iconSourceType = "icon", iconSourceId = 136000 }, name)
					local dictEntry = Settings:DefaultThresholdDictionaryEntry(true)
					if mode == "static" then
						dictEntry.colors.colorMode, dictEntry.colors.staticColor = "static", { color = STATIC_COLOR }
					end
					settings.thresholds.thresholdDictionary[key] = dictEntry
					keys[target.key] = target.key .. "_" .. key
				end
			end
			---@param keys table<string, string>
			---@return table<string, string?> # The color each target's line shows and its icon's tint; nil for a line that doesn't show
			local function Looks(keys)
				local looks = {}
				for target, frameKey in pairs(keys) do
					local frame = TRB.Frames.customThresholds[frameKey]
					if frame ~= nil and frame.trbShown then
						local line, icon = watch.state[frame.texture] or {}, watch.state[frame.icon.texture] or {}
						looks[target] = tostring(line.SetColorTexture) .. " icon " .. tostring(icon.SetVertexColor) .. " " .. tostring(icon.SetDesaturated)
					end
				end
				return looks
			end
			---@return string # How full each node of the listed bars is, in percent
			local function Fills()
				local fills = {}
				for name in (expected[label] or ""):gmatch("%S+") do
					local group = TRB.Frames.barGroups[name]
					for x = 1, group.nodeCount do
						local node = group:GetNode(x)
						local min, max = ranges[node][1], ranges[node][2]
						fills[#fills + 1] = ("%s %d: %.0f"):format(name, x, math.min(math.max((node.frame:GetValue() - min) / (max - min), 0), 1) * 100)
					end
				end
				return table.concat(fills, ", ")
			end
			Settings:GetEditEpoch()
			-- Some bars only show, and draw their lines, once the first of these has.
			Update(false)
			Update(false)
			local plain = { dynamic = Looks(frameKeys.dynamic), static = Looks(frameKeys.static) }
			local plainFills = Fills()
			wipe(counted)
			wipe(refused)
			Update(true)
			local secret = { dynamic = Looks(frameKeys.dynamic), static = Looks(frameKeys.static) }
			local secretFills = Fills()

			local names, refusedNames, undrawn, changed, wrongStatic = {}, {}, {}, {}, {}
			for name, group in pairs(TRB.Frames.barGroups) do
				if counted[group] then
					names[#names + 1] = name
				end
				if refused[group] then
					refusedNames[#refusedNames + 1] = name
				end
			end
			table.sort(names)
			-- A bar this client can't fill never shows, whatever its settings say.
			local descriptor = Character:GetActiveSpecDescriptor()
			local unavailableBars = descriptor ~= nil and descriptor.unavailableBars or {}
			local wanted = {}
			for name in (expected[label] or ""):gmatch("%S+") do
				if not unavailableBars[name] then
					wanted[#wanted + 1] = name
				end
			end
			local red, green, blue = TRB.Functions.Color:GetRGBAFromString(STATIC_COLOR, true)
			local staticLook = ("%.6f,%.6f,%.6f"):format(red, green, blue)
			for _, name in ipairs(names) do
				for mode, looks in pairs(secret) do
					if looks[name] == nil or plain[mode][name] == nil then
						undrawn[#undrawn + 1] = mode .. " on " .. name
					end
				end
				if (secret.static[name] or ""):sub(1, #staticLook) ~= staticLook then
					wrongStatic[#wrongStatic + 1] = name .. ": " .. tostring(secret.static[name])
				end
			end
			for mode, keys in pairs(frameKeys) do
				for target in pairs(keys) do
					if plain[mode][target] ~= secret[mode][target] then
						changed[#changed + 1] = mode .. " on " .. target .. ": " .. tostring(plain[mode][target]) .. " to " .. tostring(secret[mode][target])
					end
				end
			end
			table.sort(changed)
			check(label .. ": the bars that show a secret count are the ones listed", table.concat(names, " ") == table.concat(wanted, " "), table.concat(names, " "))
			check(label .. ": no bar gets a count that the client refuses", #refusedNames == 0, table.concat(refusedNames, " "))
			check(label .. ": each of them fills as far with a plain count as with a secret one", plainFills == secretFills, plainFills .. " against " .. secretFills)
			check(label .. ": each of them shows its custom lines", #undrawn == 0, table.concat(undrawn, ", "))
			check(label .. ": each of them draws a Static line in its color", #wrongStatic == 0, table.concat(wrongStatic, "; "))
			check(label .. ": a custom line and its icon keep their look as a count turns secret", #changed == 0, table.concat(changed, "; "))
		end
	end

	-- The client always names the Rune with a secret, so nothing may need to know which one it was.
	if ctx.classId == 6 then
		local spentAt = world.now
		desktop.GetRuneCooldown = function(index)
			if index <= 2 then
				return spentAt, 60, false
			end
			return 0, 0, true
		end
		stubs.fireEventWith("RUNE_POWER_UPDATE", SECRET, false)
		Update(true)
		local readyCount = TRB.Data.snapshotData.attributes.runesReadyCount
		check("two spent Runes are seen, though their events say which ones in secret", readyCount == 4, readyCount)
	end

	-- Lines saved before Soul Fragments was known to be secret take the one color they had in combat.
	if TRB.Flavor.id == "mainline" and ctx.classId == 12 then
		local function Line(barTarget, colors)
			return { line = { barTarget = barTarget, value = 3 }, entry = { enabled = true, colors = colors } }
		end
		local function Shared() return { mode = "shared", color = "FFFFFFFF" } end
		local cases = {
			plain = Line("secondary", { under = Shared(), over = Shared(), staticColor = { color = "FFFFFFFF" } }),
			under = Line("secondary", { under = { mode = "override", color = "FF111111" }, over = Shared(), staticColor = { color = "FFFFFFFF" } }),
			over = Line("secondary", { under = { mode = "override", color = "FF111111" }, over = { mode = "override", color = "FF222222" }, staticColor = { color = "FFFFFFFF" } }),
			hides = Line("secondary", { under = { mode = "override", color = "FF111111" }, over = { mode = "hidden", color = "FF222222" }, staticColor = { color = "FFFFFFFF" } }),
			static = Line("secondary", { colorMode = "static", under = Shared(), over = { mode = "override", color = "FF222222" }, staticColor = { color = "FF333333" } }),
			primary = Line("primary", { under = Shared(), over = { mode = "override", color = "FF222222" }, staticColor = { color = "FF333333" } }),
		}
		local thresholds = { customThresholds = {}, thresholdDictionary = {} }
		for name, case in pairs(cases) do
			case.line.guid = name
			thresholds.customThresholds[name] = case.line
			thresholds.thresholdDictionary[Settings:GetCustomThresholdDictionaryKey(name)] = case.entry
		end
		local ok, err = xpcall(function() TRB.Flavor.PortForwardSettings({ demonhunter = { vengeance = { thresholds = thresholds } } }) end, desktop.debug.traceback)
		check("the migrations run on saved Soul Fragments lines", ok, err)
		local wanted = { plain = "static FFFFFFFF", under = "static FF111111", over = "static FF222222", hides = "static FF111111", static = "static FF333333", primary = "nil FF333333" }
		local wrong = {}
		for name, look in pairs(wanted) do
			local colors = cases[name].entry.colors
			local got = tostring(colors.colorMode) .. " " .. colors.staticColor.color
			if got ~= look then
				wrong[#wrong + 1] = name .. ": " .. got
			end
		end
		check("saved Soul Fragments lines become Static in the color combat showed, and no other line does", #wrong == 0, table.concat(wrong, ", "))
	end

	print(string.format("DRIVER secret-counts: %d failures", errors))
	return errors
end

return hooks
