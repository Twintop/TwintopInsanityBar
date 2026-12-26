-- Checks that a custom threshold line on a bar that shows a count the client keeps secret in combat has one color, in combat and out of it (harness/README.md).
local desktop = _G --[[@as table<string, any>]]
local parity = desktop.require("drivers.parity")
local watch = desktop.require("drivers.watch")

local hooks = {}
-- Three of whatever the client counts, past the lines at two.
local COUNT, LINE = 3, 2
local world = { now = 5000, isSecret = false }

-- Secrets still compare as the numbers they are, so only code that asks about one treats it as one.
local SECRET = COUNT + 0.000123
---@return number
local function Count()
	return world.isSecret and SECRET or COUNT
end

function hooks.afterInstall(ctx)
	parity.Install(ctx, { spec = 1, holdDeferredSetup = true })
	watch.Install()
	desktop.issecretvalue = function(value) return value == SECRET end
	desktop.GetTime = function() return world.now end
	desktop.UnitStagger = function() return 0 end
	desktop.UnitPartialPower = function() return 0 end
	desktop.C_Spell.GetSpellCastCount = Count
	desktop.C_Spell.GetSpellCharges = function()
		return { currentCharges = Count(), maxCharges = 5, cooldownStartTime = 0, cooldownDuration = 0, chargeModRate = 1, isActive = false }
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

	-- The bars a draw gave a secret count.
	local counted = {}
	local BarNode = TRB.Classes.BarNode
	local setValue = BarNode.SetValue
	BarNode.SetValue = function(self, value, ...)
		if desktop.issecretvalue(value) and self.group ~= nil then
			counted[self.group] = true
		end
		return setValue(self, value, ...)
	end

	---Has the client tell of every count again, and draws.
	---@param isSecret boolean
	local function Update(isSecret)
		world.isSecret = isSecret
		world.now = world.now + 5
		TRB.Data.character.inCombat = true
		for spellId in pairs(TRB.Data.spellsData.spellsById) do
			stubs.fireEventWith("SPELL_UPDATE_USES", spellId)
		end
		stubs.fireEventWith("SPELL_UPDATE_CHARGES")
		for _ = 1, 2 do
			local ok, err = xpcall(function() TRB.Functions.Class:TriggerResourceBarUpdates() end, desktop.debug.traceback)
			if not ok then
				check("the update runs without an error", false, err)
			end
		end
	end

	-- The bars that show such a count, by specialization.
	local expected = {
		deathknight_blood = "boneShield",
		demonhunter_vengeance = "secondary",
		mage_arcane = "arcaneSalvo",
		mage_fire = "secondary",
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
					displayBar.neverShow = false
				end
			end
			local keys = {}
			for _, target in ipairs(Threshold:GetCustomThresholdBarTargets(settings)) do
				local name = "secretCount" .. target.key:gsub("%W", "")
				local key = Settings:GetCustomThresholdDictionaryKey(name)
				settings.thresholds.customThresholds[name] = Settings:NormalizeCustomThresholdLine(
					{ guid = name, name = name, barTarget = target.key, value = LINE, iconSourceType = "icon", iconSourceId = 136000 }, name)
				settings.thresholds.thresholdDictionary[key] = Settings:DefaultThresholdDictionaryEntry(true)
				keys[target.key] = target.key .. "_" .. key
			end
			---@return table<string, string?> # The color each target's line was last told to be
			local function Colors()
				local colors = {}
				for target, frameKey in pairs(keys) do
					local frame = TRB.Frames.customThresholds[frameKey]
					local state = frame ~= nil and watch.state[frame.texture] or nil
					colors[target] = state ~= nil and state.SetColorTexture or nil
				end
				return colors
			end
			Settings:GetEditEpoch()
			-- Some bars only show, and draw their lines, once the first of these has.
			Update(false)
			Update(false)
			local plain = Colors()
			wipe(counted)
			Update(true)
			local secret = Colors()

			local names, undrawn, changed = {}, {}, {}
			for name, group in pairs(TRB.Frames.barGroups) do
				if counted[group] then
					names[#names + 1] = name
					if secret[name] == nil then
						undrawn[#undrawn + 1] = name
					end
				end
			end
			for target in pairs(keys) do
				if plain[target] ~= secret[target] then
					changed[#changed + 1] = target .. ": " .. tostring(plain[target]) .. " to " .. tostring(secret[target])
				end
			end
			table.sort(names)
			table.sort(changed)
			check(label .. ": the bars that show a secret count are the ones listed", table.concat(names, " ") == (expected[label] or ""), table.concat(names, " "))
			check(label .. ": each of them draws its custom line", #undrawn == 0, table.concat(undrawn, " "))
			check(label .. ": a custom line keeps its color as a count turns secret", #changed == 0, table.concat(changed, "; "))
		end
	end

	print(string.format("DRIVER secret-counts: %d failures", errors))
	return errors
end

return hooks
