local _, TRB = ...
if TRB.Data.character.classId ~= 11 then --Only do this if we're on a Druid!
	return
end

local AudioCues = TRB.Functions.AudioCues
local Bar = TRB.Functions.Bar
local BarText = TRB.Functions.BarText
local lookupChanged = BarText.LookupChanged
local BarVisibility = TRB.Functions.BarVisibility
local Character = TRB.Functions.Character
local Color = TRB.Functions.Color
local Item = TRB.Functions.Item
local Threshold = TRB.Functions.Threshold
-- Inside the 20Hz tick this reuses a curve's result until the next power event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent
local nodeKeys = Bar.nodeKeys

-- Druid runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\DruidClasses.lua;
-- the shapeshift form, the casts that generate Astral Power or start a buff, the procs, and Ironfur are tracked here.
local runtime = TRB.Templates.Runtime:Install("druid")
local balance, feral, guardian, restoration = runtime.specs.balance, runtime.specs.feral, runtime.specs.guardian, runtime.specs.restoration


-- Shapeshift forms

---@alias trbDruidForm
---| '"humanoid"'		# nil
---| '"cat"'			# 1
---| '"treeOfLife"'		# 2
---| '"travel"'			# 3
---| '"aquatic"'		# 4
---| '"bear"'			# 5
---| '"swiftFlight"'	# 27
---| '"flight"'			# 29
---| '"moonkin"'		# 31-35
---| '"treant"'			# 36
TRB.Functions.Forms:SetNames({
	[1] = "cat",
	[2] = "treeOfLife",
	[3] = "travel",
	[4] = "aquatic",
	[5] = "bear",
	[27] = "swiftFlight",
	[29] = "flight",
	[31] = "moonkin",
	[32] = "moonkin",
	[33] = "moonkin",
	[34] = "moonkin",
	[35] = "moonkin",
	[36] = "treant",
}, "humanoid")

-- The form decides which bar is in the resource bar's place, which bars hide, and what $resource stands for.
TRB.Functions.Forms:OnChange(function()
	BarVisibility:MarkDirty()
	TRB.Data.lookupDirty = true
	if Bar:SwitchPlace() then
		-- The end of a mount is only noticed a moment later on its own, and a power can move without an event while no form uses it.
		TRB.Functions.Class:CheckCharacter()
		Character:UpdateResourceValues()
		Character:InvalidateAdditionalPowerValues()
		TRB.Functions.Class:TriggerResourceBarUpdates()
	end
end)

runtime.restsFormHiddenBars = true

function runtime.OnSpecLoaded()
	TRB.Functions.Forms:Refresh()
end

---The Overcap colors of the Energy and Rage bars, and of their text, rest outside the form that spends the resource.
---@param barKey string
---@return boolean
function runtime.IsOvercapPaused(barKey)
	local character = TRB.Data.character
	if barKey == "energy" then
		return character.currentShapeshiftForm ~= "cat" or character.isStealthed == true
	end
	return barKey == "rage" and character.currentShapeshiftForm ~= "bear"
end

-- The bar text anchors of the Combo Points, normalized, and the node behind each.
local comboPointAnchors = { ComboPoint1 = 1, ComboPoint2 = 2, ComboPoint3 = 3, ComboPoint4 = 4, ComboPoint5 = 5 }

for _, spec in pairs(runtime.specs) do
	-- Mana's text shows at any amount.
	spec.validVariables["$mana"], spec.validVariables["$manaPercent"] = true, true

	---Text on the Combo Points hides in the forms the bar with Energy always hides in. Balance's text on the Mana bar goes to
	---Moonkin Form's while that one is in use, and else to the caster forms'.
	---@param anchor string
	---@return Frame?, boolean?, boolean?
	function spec.GetClassTextFrame(anchor)
		local barGroups, displayBar = TRB.Frames.barGroups --[[@as TRB.Classes.BarGroups]], spec.cache.settings.displayBar
		local comboPoint = comboPointAnchors[anchor]
		if comboPoint ~= nil then
			local energy = barGroups.energy ~= nil and displayBar.energy or displayBar.primary
			-- In Cat Form the points can stand without that bar, unless it never shows at all.
			if BarVisibility:IsHiddenByForm(energy) and (energy.neverShow or TRB.Data.character.currentShapeshiftForm ~= "cat") then
				local node = barGroups.secondary:GetNode(comboPoint)
				return node ~= nil and node:GetFrame() or nil, true, false
			end
		elseif anchor == "ManaBar" and barGroups.mana ~= nil and not displayBar.mana.neverShow and not BarVisibility:IsHiddenByForm(displayBar.mana) then
			local node = barGroups.mana:GetNode(1) --[[@as TRB.Classes.BarNode]]
			return node:GetFrame(), true, barGroups.mana.isVisible and node.isVisible
		end
	end
end


-- Bar text

local energyVariables = { value = "$energy", max = "$energyMax" }
local rageVariables = { value = "$rage", max = "$rageMax" }
local manaVariables = { value = "$mana", max = "$manaMax" }

-- What $resource stands for in each form. In any other it is Mana.
local formVariables = { cat = energyVariables, bear = rageVariables }
local balanceFormVariables = { cat = energyVariables, bear = rageVariables, moonkin = { value = "$astralPower", max = "$astralPowerMax" } }

---Points $resource at the power the current form uses, whichever bar shows it. The maximums it goes by are plain numbers.
---@param variablesByForm table<string, { value: string, max: string }>
---@param lookup table
---@param lookupLogic table
local function RefreshFormResource(variablesByForm, lookup, lookupLogic)
	lookup["$energyMax"], lookup["$rageMax"] = lookupLogic["$energyMax"], lookupLogic["$rageMax"]
	local variables = variablesByForm[TRB.Data.character.currentShapeshiftForm] or manaVariables
	lookup["$resource"], lookupLogic["$resource"] = lookup[variables.value], lookupLogic[variables.value]
	lookup["$resourceMax"], lookupLogic["$resourceMax"] = lookupLogic[variables.max], lookupLogic[variables.max]
end

---Feral's and Guardian's conditions compare $manaPercent on a scale to 100.
---@param lookupLogic table
---@param activeVars table?
local function RefreshManaPercentLogic(lookupLogic, activeVars)
	if not activeVars or activeVars["$manaPercent"] then
		lookupLogic["$manaPercent"] = UnitPowerPercent("player", Enum.PowerType.Mana, false, CurveConstants.ScaleTo100)
	end
end

---Refreshes variables that conditions check and that show nothing themselves.
---@param lookup table
---@param lookupLogic table
---@param value boolean?
---@param ... string
local function RefreshFlags(lookup, lookupLogic, value, ...)
	for i = 1, select("#", ...) do
		local variable = select(i, ...)
		lookupLogic[variable], lookup[variable] = value, ""
	end
end

---@param variable string
---@param remaining number
---@param lookup table
---@param lookupLogic table
---@param prevState table
local function RefreshTime(variable, remaining, lookup, lookupLogic, prevState)
	lookupLogic[variable] = remaining
	if lookupChanged(prevState, variable, remaining) then
		lookup[variable] = BarText:TimerPrecision(remaining)
	end
end

---Refreshes the stacks, the time left, and the time until the next loss of a buff whose stacks end one by one.
---@param variables string[] # in that order
---@param buff TRB.Classes.SnapshotBuff
---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
local function RefreshStackLookupData(variables, buff, lookup, lookupLogic, prevState, activeVars)
	if not BarText:IsAnyInUse(activeVars, variables) then
		return
	end
	-- Bar text can refresh by itself, before a bar update dropped the stacks that ran out.
	local stacks = buff:UpdateIndependentStacks(GetTime())
	lookupLogic[variables[1]], lookup[variables[1]] = stacks, stacks
	RefreshTime(variables[2], buff.remaining, lookup, lookupLogic, prevState)
	RefreshTime(variables[3], buff.nextStackRemaining, lookup, lookupLogic, prevState)
end

---Refreshes the time left of Berserk or the Incarnation that takes its place, which goes by both names.
---@param remaining number
---@param lookup table
---@param lookupLogic table
---@param prevState table
local function RefreshBerserkTime(remaining, lookup, lookupLogic, prevState)
	RefreshTime("$berserkTime", remaining, lookup, lookupLogic, prevState)
	lookup["$incarnationTime"], lookupLogic["$incarnationTime"] = lookup["$berserkTime"], remaining
end

---Builds a check that passes while any of these buffs is up.
---@param ... string # spell fields
---@return fun(): boolean
local function BuildBuffCheck(...)
	local keys = { ... }
	return function()
		local spells, snapshots = TRB.Data.spellsData.spells, TRB.Data.snapshotData.snapshots
		for i = 1, #keys do
			if snapshots[spells[keys[i]].id].buff.isActive then
				return true
			end
		end
		return false
	end
end

---@param spec TRB.Templates.SpecRuntime
---@param variables string[]
---@param check fun(): boolean
local function SetBareChecks(spec, variables, check)
	for _, variable in ipairs(variables) do
		spec.validVariables[variable] = check
	end
end


-- Buffs that a cast starts

---@param spell TRB.Classes.SpellBase
---@param extraDuration number?
local function StartBuff(spell, extraDuration)
	TRB.Data.snapshotData.snapshots[spell.id].buff:InitializeCustom(spell.duration + (extraDuration or 0), GetTime())
end


-- Clearcasting, which Feral and Restoration have

local isClearcasting = false

---The overlay event hides which proc it is for in combat, so what Clearcasting does to one ability tells of it.
---@param isActive boolean?
local function SetClearcasting(isActive)
	isActive = isActive == true
	if isClearcasting ~= isActive then
		isClearcasting = isActive
		TRB.Data.lookupDirty = true
	end
end

for _, spec in ipairs({ feral, restoration }) do
	spec.validVariables["$clearcastingActive"] = function() return isClearcasting end
end


-- Balance

-- Celestial Alignment and Incarnation are both Eclipses at once, so they come first.
local eclipseKeys = { "celestialAlignment", "incarnationChosenOfElune", "eclipseSolar", "eclipseLunar" }

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.Druid.BalanceSpells
function balance.InitializeCache(cache, spells)
	cache.snapshotData.snapshots[spells.starfall.id].buff:InitializeIndependentStacks()
end

---@return TRB.Classes.SpellBase? eclipse # nil while there is none
---@return number remaining
---@return boolean isAligned # whether it is Celestial Alignment or Incarnation
local function GetEclipse()
	local spells, snapshots = TRB.Data.spellsData.spells, TRB.Data.snapshotData.snapshots
	for i = 1, #eclipseKeys do
		local spell = spells[eclipseKeys[i]]
		local buff = snapshots[spell.id].buff
		if buff.isActive then
			return spell, buff.remaining, i <= 2
		end
	end
	return nil, 0, false
end

---@param spell TRB.Classes.SpellThreshold
---@return boolean
local function IsUsableOrFree(spell)
	return spell:IsUsable() or spell:IsFree()
end

-- Each cast that generates Astral Power, with the Eclipse that Soul of the Forest makes it generate more in.
local generators = { wrath = "eclipseSolar", starfire = "eclipseLunar", stellarFlare = false, newMoon = false, halfMoon = false, fullMoon = false }

-- Each talent that makes a moon call down Minor Moons, with the attribute that says what one of them generates.
local minorMoons = { boundlessMoonlight = "resourceMod", theEternalMoon = "moonResourceMod" }

---@param event trbSpellCastType
---@param spellId integer?
function balance.OnSpellCast(event, spellId)
	if event ~= "UNIT_SPELLCAST_START" and event ~= "UNIT_SPELLCAST_DELAYED" then
		return
	end
	local spells, talents = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]], runtime.talents --[[@as TRB.Classes.Talents]]
	for key, eclipseKey in pairs(generators) do
		local spell = spells[key] --[[@as TRB.Classes.SpellBase]]
		if spell.id == spellId then
			local amount, snapshotData = spell.resource, TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
			if eclipseKey and talents:IsTalentActive(spells.wildSurges) then
				amount = amount + spells.wildSurges.attributes.resourceMod
			end
			if spell == spells.starfire and talents:IsTalentActive(spells.moonGuardian) then
				amount = amount + spells.moonGuardian.attributes.resourceMod
			end
			if eclipseKey and talents:IsTalentActive(spells.soulOfTheForest) and snapshotData.snapshots[spells[eclipseKey].id].buff.isActive then
				amount = amount * (1 + spells.soulOfTheForest.attributes.modifier[key])
			end
			-- The Minor Moons that a moon calls down generate some of their own.
			for talentKey, resourceKey in pairs(minorMoons) do
				local moons = spell.attributes[talentKey]
				if moons ~= nil and talents:IsTalentActive(spells[talentKey]) then
					amount = amount + moons * spells[talentKey].attributes[resourceKey]
				end
			end
			snapshotData.casting:SnapshotKnownSpell(spell, amount)
			return
		end
	end
end

-- When a Starfall was last counted from a cast of its own, and from a Dreamsurge.
local starfallTimes = {}

---Adds a Starfall application. Dream Torrent's free one may also arrive as a cast of its own beside the Dreamsurge that
---caused it; both spells are on the global cooldown, so two casts inside the pair window are one Starfall.
---@param spells TRB.Classes.Mainline.Druid.BalanceSpells
---@param source "starfall"|"dreamsurge"
local function AddStarfall(spells, source)
	local other, currentTime = source == "starfall" and "dreamsurge" or "starfall", GetTime()
	local pairedTime = starfallTimes[other]
	if pairedTime ~= nil and currentTime - pairedTime < spells.dreamTorrent.attributes.starfallPairWindow then
		starfallTimes[other] = nil
		return
	end
	starfallTimes[source] = currentTime
	local duration = spells.starfall.baseDuration
	if runtime.talents:IsTalentActive(spells.meteorStorm) then
		duration = duration * spells.meteorStorm.attributes.durationMod
	end
	TRB.Data.snapshotData.snapshots[spells.starfall.id].buff:AddIndependentStack(duration, currentTime)
end

---@param spellId integer?
function balance.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]]
	if spellId == spells.eclipseSolar.castId then
		StartBuff(spells.eclipseSolar)
	elseif spellId == spells.eclipseLunar.castId then
		StartBuff(spells.eclipseLunar)
	elseif spellId == spells.celestialAlignment.castId or spellId == spells.celestialAlignment.talentId then
		StartBuff(spells.celestialAlignment)
	elseif spellId == spells.incarnationChosenOfElune.castId or spellId == spells.incarnationChosenOfElune.id then
		StartBuff(spells.incarnationChosenOfElune)
	elseif spellId == spells.starfall.id then
		AddStarfall(spells, "starfall")
	elseif spellId == spells.dreamsurge.id and runtime.talents:IsTalentActive(spells.dreamTorrent) then
		-- Dream Torrent makes Dreamsurge cast a Starfall as well.
		AddStarfall(spells, "dreamsurge")
	end
end

---@param currentTime number
function balance.UpdateClassSnapshot(currentTime)
	local spells, snapshots = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]], TRB.Data.snapshotData.snapshots
	for i = 1, #eclipseKeys do
		snapshots[spells[eclipseKeys[i]].id].buff:GetRemainingTime(currentTime)
	end
	snapshots[spells.starfall.id].buff:UpdateIndependentStacks(currentTime)
end

---@param pass TRB.Templates.BarPass
function balance.UpdateClassConditions(pass)
	local spells, conditions, endOf = pass.spells --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]], pass.conditions, pass.specSettings.endOf.eclipse
	local eclipse, remaining, isAligned = GetEclipse()
	local isSolar, isLunar = pass.snapshots[spells.eclipseSolar.id].buff.isActive, pass.snapshots[spells.eclipseLunar.id].buff.isActive
	local isCelestial = isAligned or (isSolar and isLunar)
	conditions.eclipseEnd = eclipse ~= nil and (isAligned or not endOf.celestialAlignmentOnly) and remaining <= Character:GetEndOfWindow(endOf)
	conditions.celestial, conditions.solar, conditions.lunar = isCelestial, isSolar and not isCelestial, isLunar and not isCelestial

	-- IsFree only updates on a cost read, which the threshold lines skip while they are off.
	local starsurge, starfall = spells.starsurge, spells.starfall
	starsurge:GetPrimaryResourceCost()
	starfall:GetPrimaryResourceCost()
	conditions.touchTheCosmos = (starsurge:IsUsable() and starsurge:IsFree()) or (starfall:IsUsable() and starfall:IsFree())
	-- Astral Power's Overcap colors rest while another bar has its place.
	conditions.borderOvercap = pass.barGroups.standIn == nil
end

---@param pass TRB.Templates.BarPass
---@return boolean
function balance.IsFlashing(pass)
	return (pass.spells --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]]).starsurge:IsUsable()
end

---@return boolean
function balance.IsOverThreshold()
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]]
	return IsUsableOrFree(spells.starsurge) or IsUsableOrFree(spells.starfall)
end

---@param pass TRB.Templates.BarPass
function balance.UpdateClassAudio(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]]
	AudioCues:Fire(pass.specSettings, pass.snapshotData, "ssReady", spells.starsurge:IsUsable())
	AudioCues:Fire(pass.specSettings, pass.snapshotData, "sfReady", spells.starfall:IsUsable())
end

local eclipseVariables = {
	"$eclipse", "$eclipseTime", "$celestialAlignment", "$solar", "$solarEclipse", "$eclipseSolar", "$lunar", "$lunarEclipse", "$eclipseLunar", "#eclipse",
}
local starfallVariables = { "$starfallStacks", "$starfallTime", "$starfallNextStackTime" }
local usableVariables = { "$starsurgeUsable", "$starfallUsable" }
SetBareChecks(balance, { "$eclipse", "$eclipseTime" }, BuildBuffCheck(unpack(eclipseKeys)))
SetBareChecks(balance, { "$celestialAlignment" }, BuildBuffCheck("celestialAlignment", "incarnationChosenOfElune"))
SetBareChecks(balance, { "$solar", "$solarEclipse", "$eclipseSolar" }, BuildBuffCheck("eclipseSolar"))
SetBareChecks(balance, { "$lunar", "$lunarEclipse", "$eclipseLunar" }, BuildBuffCheck("eclipseLunar"))
SetBareChecks(balance, starfallVariables, BuildBuffCheck("starfall"))
SetBareChecks(balance, { "$starsurgeUsable" }, function() return IsUsableOrFree(TRB.Data.spellsData.spells.starsurge) end)
SetBareChecks(balance, { "$starfallUsable" }, function() return IsUsableOrFree(TRB.Data.spellsData.spells.starfall) end)

balance.HasClassTimers = BuildBuffCheck("starfall", unpack(eclipseKeys))

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function balance.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.BalanceSpells]]
	if BarText:IsAnyInUse(activeVars, usableVariables) then
		RefreshFlags(lookup, lookupLogic, IsUsableOrFree(spells.starsurge), "$starsurgeUsable")
		RefreshFlags(lookup, lookupLogic, IsUsableOrFree(spells.starfall), "$starfallUsable")
	end
	if BarText:IsAnyInUse(activeVars, eclipseVariables) then
		local eclipse, remaining, isAligned = GetEclipse()
		RefreshFlags(lookup, lookupLogic, eclipse ~= nil, "$eclipse")
		RefreshFlags(lookup, lookupLogic, isAligned, "$celestialAlignment")
		RefreshFlags(lookup, lookupLogic, eclipse == spells.eclipseSolar, "$solar", "$solarEclipse", "$eclipseSolar")
		RefreshFlags(lookup, lookupLogic, eclipse == spells.eclipseLunar, "$lunar", "$lunarEclipse", "$eclipseLunar")
		RefreshTime("$eclipseTime", remaining, lookup, lookupLogic, prevState)
		lookup["#eclipse"] = (eclipse or spells.celestialAlignment).icon
	end
	RefreshStackLookupData(starfallVariables, TRB.Data.snapshotData.snapshots[spells.starfall.id].buff, lookup, lookupLogic, prevState, activeVars)
	RefreshFormResource(balanceFormVariables, lookup, lookupLogic)
end


-- Feral

-- How many Combo Points Berserk or Incarnation still generates, and the time until the next.
local incoming = { count = 0, untilNext = 0 }

-- The Combo Points spent while Berserk or Incarnation is up, which set how long the two-piece bonus's Halazzi's Fury lasts.
local berserkWindow = { isActive = false, spent = 0, comboPoints = 0 }

-- A Ferocious Bite that costs nothing is Apex Predator's Craving, once the client has named a cost at all.
local hasBiteCost, isBiteFree = false, false

-- Where Max Bite steps the colors, as a fraction of the maximum Energy; 0 while it isn't met.
local maxBitePercent = 0

---@param pieces integer
---@return boolean
local function HasFeralSetBonus(pieces)
	return Item:HasSetBonus(TRB.Classes.Mainline.Druid.FeralSpells.midnightSeason2SetKey, pieces)
end

-- Whether Void Slash, from the Midnight Season 3 two-piece bonus, is in Swipe's place.
local isVoidSlashUp = false

---Any player aura change may be Void Slash coming or going, and that it replaces Swipe is the plain sign of it.
function TRB.Functions.Class:OnPlayerUnitAura()
	if TRB.Data.character.specId ~= feral.spec.entry.specId or runtime.talents == nil then
		return
	end
	local spells, isUp = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]], false
	if Item:HasSetBonus(TRB.Classes.Mainline.Druid.FeralSpells.midnightSeason3SetKey, 2) then
		local overrideId = C_Spell.GetOverrideSpell(spells.swipe.id)
		if issecretvalue(overrideId) then
			return
		end
		isUp = overrideId == spells.voidSlash.id
	end
	isVoidSlashUp = isUp
end

feral.events = { "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }

---@param _ string
---@param spellId integer
---@param overrideSpellId integer?
function feral.OnEvent(_, spellId, overrideSpellId)
	-- Ravage takes the place of Ferocious Bite while it is up.
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]
	if spellId == spells.ferociousBiteMinimum.id then
		local ravage = TRB.Data.snapshotData.snapshots[spells.ravageMinimum.id].buff
		if overrideSpellId == spells.ravageMinimum.id then
			ravage:InitializeCustomSimple()
		else
			ravage:Reset()
		end
		TRB.Data.lookupDirty = true
	end
end

---@param spellId integer?
function feral.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]
	local incarnation, berserk = spells.incarnationAvatarOfAshamane, nil
	if spellId == spells.berserk.castId then
		berserk = spells.berserk
	elseif spellId == incarnation.castId or spellId == incarnation.attributes.castId2 then
		berserk = incarnation
	end
	if berserk ~= nil then
		StartBuff(berserk, HasFeralSetBonus(4) and spells.midnightSeason2SetBonus.attributes.fourPieceDuration or 0)
		berserkWindow.spent = 0
	end
end

---Works out the Combo Points still to come from the buff that generates them.
---@param spells TRB.Classes.Mainline.Druid.FeralSpells
---@param snapshots table<integer, TRB.Classes.Snapshot>
---@param currentTime number
local function UpdateIncomingComboPoints(spells, snapshots, currentTime)
	local spell = spells.incarnationAvatarOfAshamane
	if not snapshots[spell.id].buff.isActive then
		spell = spells.berserk
	end
	local remaining, count, untilNext = snapshots[spell.id].buff:GetRemainingTime(currentTime), 0, 0
	if remaining > 0 then
		local tickRate = spell:GetTickRate()
		remaining = remaining - spell.attributes.offset
		count = math.ceil(remaining / tickRate)
		untilNext = remaining - tickRate * math.max(0, count - 1)
		if untilNext < 0 then
			-- Past the offset, the last one is due.
			count, untilNext = count + 1, 0
		end
	end
	incoming.count, incoming.untilNext = count, untilNext
end

---Counts the Combo Points spent during Berserk or Incarnation, and starts Halazzi's Fury with a second for each at its end.
---@param spells TRB.Classes.Mainline.Druid.FeralSpells
---@param snapshots table<integer, TRB.Classes.Snapshot>
---@param comboPoints integer
local function UpdateBerserkWindow(spells, snapshots, comboPoints)
	local isActive = snapshots[spells.berserk.id].buff.isActive or snapshots[spells.incarnationAvatarOfAshamane.id].buff.isActive
	if isActive then
		berserkWindow.spent = berserkWindow.spent + math.max(0, berserkWindow.comboPoints - comboPoints)
	elseif berserkWindow.isActive then
		if berserkWindow.spent > 0 then
			snapshots[spells.halazzisFury.id].buff:InitializeCustom(berserkWindow.spent, GetTime())
		end
		berserkWindow.spent = 0
	end
	berserkWindow.isActive, berserkWindow.comboPoints = isActive, comboPoints
end

---@param currentTime number
function feral.UpdateClassSnapshot(currentTime)
	local spells, snapshotData = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]], TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	local snapshots = snapshotData.snapshots
	UpdateIncomingComboPoints(spells, snapshots, currentTime)
	if HasFeralSetBonus(2) then
		UpdateBerserkWindow(spells, snapshots, snapshotData.attributes.resource2 or 0)
	end
	snapshots[spells.halazzisFury.id].buff:GetRemainingTime(currentTime)

	-- Clearcasting lights no button, so the only sign of it in combat is Shred costing nothing.
	SetClearcasting(runtime.talents:IsTalentActive(spells.omenOfClarity) and spells.shred:GetPrimaryResourceCost(true) == 0 and spells.shred:IsFree())

	local biteCost = spells.ferociousBiteMinimum:GetPrimaryResourceCost(true) or 0
	hasBiteCost = hasBiteCost or biteCost > 0
	isBiteFree = hasBiteCost and biteCost == 0
end

---@param pass TRB.Templates.BarPass
function feral.UpdateClassConditions(pass)
	local spells, conditions = pass.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]], pass.conditions
	conditions.apexPredator, conditions.clearcasting = isBiteFree, isClearcasting
	conditions.maxBite = pass.snapshotData.attributes.resource2 == 5 and not isBiteFree
	maxBitePercent = 0
	if conditions.maxBite then
		maxBitePercent = spells.ferociousBiteMaximum:GetPrimaryResourceCost() / TRB.Data.character.maxResource
		Color:SetGradientStep("maxBite", maxBitePercent)
	end
	-- Energy's Overcap colors rest while another bar has its place.
	if pass.barGroups.standIn ~= nil then
		conditions.borderOvercap = false
	end
	Color:MarkIndicatorUnavailable(pass.gateState, "halazzisFury", not HasFeralSetBonus(2))
end

---@param state TRB.Classes.ThresholdState
function feral.RefreshThresholdState(state)
	---@cast state TRB.Classes.Mainline.Druid.ThresholdState
	state.apexPredatorsCraving, state.isClearcasting, state.isVoidSlashUp = isBiteFree, isClearcasting, isVoidSlashUp
end

---@param pass TRB.Templates.BarPass
function feral.UpdateClassAudio(pass)
	AudioCues:Fire(pass.specSettings, pass.snapshotData, "apexPredatorsCraving", isBiteFree)
end

-- The curve cache keys by bar and element, built once so that an update builds no strings.
local curveKeys = { energyBar = { combined = {}, maxBite = {} }, comboPoints = { combined = {}, maxBite = {} } }
for _, element in ipairs({ "bar", "border", "background" }) do
	curveKeys.energyBar.combined[element] = "feralCombinedEnergy_" .. element
	curveKeys.energyBar.maxBite[element] = "feralMaxBite_" .. element
	curveKeys.comboPoints.combined[element] = "feralCombinedCp_" .. element
	curveKeys.comboPoints.maxBite[element] = "feralMaxBiteCp_" .. element
end

-- What Max Bite and Overcap color on the bar at hand; refilled each time.
local maxBiteTargets, overcapTargets = {}, {}

---A step curve with three colors: the element's own, then Max Bite's, then Overcap's.
---@param cacheKey string
---@param baseColor string
---@param maxBiteColor string
---@param overcapColor string
---@param overcapPercent number
---@return LuaColorCurveObject
local function BuildCombinedCurve(cacheKey, baseColor, maxBiteColor, overcapColor, overcapPercent)
	local cache = TRB.Data.cache.stepColorCurves
	local curve = Color:GetFastCurve(cache, cacheKey, baseColor, maxBiteColor, overcapColor, maxBitePercent, overcapPercent)
	if curve ~= nil then
		return curve
	end
	curve = C_CurveUtil.CreateColorCurve()
	curve:SetType(Enum.LuaCurveType.Step)
	curve:AddPoint(0, CreateColor(Color:GetRGBAFromString(baseColor, true)))
	curve:AddPoint(maxBitePercent, CreateColor(Color:GetRGBAFromString(maxBiteColor, true)))
	curve:AddPoint(overcapPercent, CreateColor(Color:GetRGBAFromString(overcapColor, true)))
	curve:AddPoint(2.0, CreateColor(Color:GetRGBAFromString(overcapColor, true)))
	Color:SetCurveThresholdMeta(curve, baseColor, { { x = maxBitePercent, color = maxBiteColor }, { x = overcapPercent, color = overcapColor }, { x = 2.0, color = overcapColor } })
	Color:SetFastCurve(cache, curve, cacheKey, baseColor, maxBiteColor, overcapColor, maxBitePercent, overcapPercent)
	return curve
end

---The curve one element of a bar steps along: Max Bite's at the bite's cost, Overcap's at its threshold, or both.
---@param element string
---@param barKey string
---@param color string|table # the element's color without either
---@param overcap table
---@return LuaColorCurveObject?
local function GetElementCurve(element, barKey, color, overcap)
	local maxBite, overcapped, keys = maxBiteTargets[element], overcapTargets[element], curveKeys[barKey]
	if type(color) == "table" then
		color = color.color
	end
	if maxBite and overcapped then
		local maxResource = TRB.Data.character.maxResourceUnmodified
		return BuildCombinedCurve(keys.combined[element], color, maxBite.color, overcapped.color, Color:GetOvercapThreshold(overcap, maxResource) / maxResource)
	elseif maxBite then
		return Color:GetStepColorCurve(keys.maxBite[element], color, maxBite.color, maxBitePercent)
	elseif overcapped then
		return Color:BuildResourceThresholdCurve(nil, color, overcapped.color, overcap)
	end
end

---The curves of a bar's elements, nil for one that neither Max Bite nor Overcap colors. The indicator pass keeps one of the
---two per element, where Energy can step through both.
---@param pass TRB.Templates.BarPass
---@param barKey string
---@param fill string|table
---@param border string
---@param background string
---@return LuaColorCurveObject? fillCurve
---@return LuaColorCurveObject? borderCurve
---@return LuaColorCurveObject? backgroundCurve
local function GetEnergyCurves(pass, barKey, fill, border, background)
	local gradients = Color:GetResolvedGradients(barKey)
	if gradients == nil or next(gradients) == nil then
		return nil, nil, nil
	end
	local sharedColors, overcap = pass.specSettings.colors.shared, pass.specSettings.overcap
	Color:ResolveGradientTargets(sharedColors, pass.conditions, barKey, maxBiteTargets, "maxBite")
	Color:ResolveGradientTargets(sharedColors, pass.conditions, barKey, overcapTargets, "borderOvercap")
	return GetElementCurve("bar", barKey, fill, overcap),
		GetElementCurve("border", barKey, border, overcap),
		GetElementCurve("background", barKey, background, overcap)
end

---@param pass TRB.Templates.BarPass
---@param node TRB.Classes.BarNode
---@param colors table
function feral.ColorResourceBar(pass, node, colors)
	local fillCurve, borderCurve, backgroundCurve = GetEnergyCurves(pass, "energyBar", colors.bar, colors.border, colors.background)
	Bar:PaintCurvedNode(node, "energyBar", colors.bar, colors.border, colors.background, fillCurve, borderCurve, backgroundCurve, TRB.Data.resource)
end

---Draws the Combo Points. While Energy has its place, the next one that Berserk generates fills up, and Max Bite and Overcap
---color them.
---@param pass TRB.Templates.BarPass
---@param count integer
function feral.PaintSecondary(pass, count)
	local group, max = pass.barGroups.secondary, TRB.Data.character.maxResource2 or feral.spec.secondary.maxNodes
	local specSettings, settings = pass.specSettings, pass.settings
	local ownColors, hasPlace = specSettings.colors.comboPoints, pass.barGroups.standIn == nil
	local isFilling = hasPlace and ownColors.generation == true and incoming.count > 0 and count < max
	local isCurved = hasPlace and not settings.displayBar.primary.neverShow
	local tickRate = (pass.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]]).berserk:GetTickRate()
	local progress = (tickRate - incoming.untilNext) * 1000
	if Bar:IsGroupHeld(group, max, count, isFilling, isCurved, maxBitePercent) then
		if isFilling then
			Bar:SetHeldNodeValue(settings, nodeKeys.comboPoint[count + 1], group:GetNode(count + 1), progress, tickRate * 1000)
		end
		return
	end

	local colors, isClaimed, isSameColor = pass.colors.comboPoints, pass.claimed.comboPoints.bar, specSettings.comboPoints.sameColor
	local fillCurve, borderCurve, backgroundCurve
	if isCurved then
		fillCurve, borderCurve, backgroundCurve = GetEnergyCurves(pass, "comboPoints", ownColors.base, ownColors.border.color, ownColors.background.color)
	end
	for x = 1, max do
		local node, key = group:GetNode(x), nodeKeys.comboPoint[x]
		if node then
			local fill = nil
			if x <= count then
				Bar:SetBarNodeValue(settings, key, node, 1, 1)
				-- One color for all goes by the count, else each node by its own place.
				fill = Bar:GetPlaceFill(ownColors, isSameColor and count or x, max)
			elseif isFilling and x == count + 1 then
				Bar:SetBarNodeValue(settings, key, node, progress, tickRate * 1000)
				fill = ownColors.regenerating.enabled and ownColors.regenerating or Bar:GetPlaceFill(ownColors, x, max)
			else
				Bar:SetBarNodeValue(settings, key, node, 0, 1)
			end
			Bar:PaintCurvedNode(node, "comboPoints", not isClaimed and fill or colors.bar, colors.border, colors.background, fillCurve, borderCurve, backgroundCurve, TRB.Data.resource)
		end
	end
	Bar:HoldGroup(group, max, count, isFilling, isCurved, maxBitePercent)
end

---The time left of Berserk, or of the Incarnation that takes its place.
---@return number
local function GetBerserkTime()
	local spells, snapshots = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]], TRB.Data.snapshotData.snapshots
	local berserk, incarnation = snapshots[spells.berserk.id].buff, spells.incarnationAvatarOfAshamane
	if not berserk.isActive and runtime.talents:IsTalentActive(incarnation) then
		berserk = snapshots[incarnation.id].buff
	end
	return berserk:GetRemainingTime(GetTime())
end

local berserkVariables = { "$berserkTime", "$incarnationTime" }
SetBareChecks(feral, berserkVariables, function() return GetBerserkTime() > 0 end)
SetBareChecks(feral, { "$incarnationTicks", "$incarnationTickTime", "$incarnationNextCp" }, BuildBuffCheck("incarnationAvatarOfAshamane"))
SetBareChecks(feral, { "$ravageActive" }, BuildBuffCheck("ravageMinimum"))

feral.HasClassTimers = BuildBuffCheck("berserk", "incarnationAvatarOfAshamane")

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function feral.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells, snapshotData = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.FeralSpells]], TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	RefreshFlags(lookup, lookupLogic, snapshotData.snapshots[spells.ravageMinimum.id].buff.isActive, "$ravageActive")
	RefreshFlags(lookup, lookupLogic, isClearcasting, "$clearcastingActive")
	if BarText:IsAnyInUse(activeVars, berserkVariables) then
		RefreshBerserkTime(GetBerserkTime(), lookup, lookupLogic, prevState)
	end
	local comboPoints = snapshotData.attributes.resource2 or 0
	local nextComboPoint = incoming.count > 0 and comboPoints < TRB.Data.character.maxResource2 and comboPoints + 1 or 0
	BarText:RefreshNumber("$incarnationTicks", incoming.count, lookup, lookupLogic, prevState, activeVars)
	BarText:RefreshNumber("$incarnationNextCp", nextComboPoint, lookup, lookupLogic, prevState, activeVars)
	if not activeVars or activeVars["$incarnationTickTime"] then
		RefreshTime("$incarnationTickTime", incoming.untilNext, lookup, lookupLogic, prevState)
	end
	RefreshManaPercentLogic(lookupLogic, activeVars)
	RefreshFormResource(formVariables, lookup, lookupLogic)
end


-- Guardian

-- How many seconds a full Ironfur bar stands for; 0 while no application is live.
local ironfurBarMax = 0

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.Druid.GuardianSpells
function guardian.InitializeCache(cache, spells)
	cache.snapshotData.snapshots[spells.ironfur.id].buff:InitializeIndependentStacks()
end

---Berserk's buff, or that of the Incarnation that takes its place.
---@return TRB.Classes.SnapshotBuff
local function GetGuardianBerserk()
	local spells, snapshots = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]], TRB.Data.snapshotData.snapshots
	local berserk = snapshots[spells.berserk.id].buff
	return berserk.isActive and berserk or snapshots[spells.incarnationGuardianOfUrsoc.id].buff
end

---@param spellId integer?
function guardian.OnSpellCastSucceeded(spellId)
	local spells, snapshots = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]], TRB.Data.snapshotData.snapshots
	local talents, guardianOfElune = runtime.talents --[[@as TRB.Classes.Talents]], snapshots[spells.guardianOfElune.id].buff
	if spellId == spells.berserk.castId then
		StartBuff(spells.berserk)
	elseif spellId == spells.incarnationGuardianOfUrsoc.castId then
		StartBuff(spells.incarnationGuardianOfUrsoc)
	elseif spellId == spells.mangle.id then
		if talents:IsTalentActive(spells.guardianOfElune) then
			StartBuff(spells.guardianOfElune)
		end
	elseif spellId == spells.frenziedRegeneration.id then
		guardianOfElune:Reset()
	elseif spellId == spells.ironfur.id then
		local ironfur, currentTime, duration = snapshots[spells.ironfur.id].buff, GetTime(), spells.ironfur.baseDuration
		if talents:IsTalentActive(spells.ursocsEndurance) then
			duration = duration + spells.ursocsEndurance.attributes.durationMod
		end
		if guardianOfElune:GetRemainingTime(currentTime) > 0 then
			duration = duration + spells.guardianOfElune.attributes.durationMod
			guardianOfElune:Reset()
		end
		ironfur:AddIndependentStack(duration, currentTime)
		-- The scale only changes with a cast, and never drops below a longer application that is still running.
		ironfurBarMax = ironfur:GetMaxIndependentStackDuration()
	end
end

---@param currentTime number
function guardian.UpdateClassSnapshot(currentTime)
	local spells, snapshots = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]], TRB.Data.snapshotData.snapshots
	snapshots[spells.berserk.id].buff:GetRemainingTime(currentTime)
	snapshots[spells.incarnationGuardianOfUrsoc.id].buff:GetRemainingTime(currentTime)
	snapshots[spells.guardianOfElune.id].buff:GetRemainingTime(currentTime)
	if snapshots[spells.ironfur.id].buff:UpdateIndependentStacks(currentTime) == 0 then
		ironfurBarMax = 0
	end
end

---@param pass TRB.Templates.BarPass
function guardian.UpdateClassConditions(pass)
	-- Its ending and Rage's Overcap colors rest while another bar has Rage's place.
	local conditions, buff, hasPlace = pass.conditions, GetGuardianBerserk(), pass.barGroups.standIn == nil
	conditions.berserk = buff.isActive
	conditions.berserkEnd = hasPlace and buff.isActive and buff.remaining <= Character:GetEndOfWindow(pass.specSettings.endOf.berserk)
	conditions.borderOvercap = hasPlace
end

local recreateResourceThresholds = TRB.Functions.Class.RecreateThresholds

---Makes the lines of the resource bar, and of the Ironfur bar, that aren't there yet.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
function TRB.Functions.Class:RecreateThresholds(settings, barGroups)
	recreateResourceThresholds(self, settings, barGroups)
	local node = barGroups.ironfur ~= nil and barGroups.ironfur:GetNode(1)
	if node and #node:GetThresholds() == 0 then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]]
		local width, color = settings.thresholds.properties.width, settings.colors.bars.ironfur.stackLine.color
		for _ = 1, spells.ironfur.maxStacks do
			local line = CreateFrame("Frame", nil, node:GetFrame())
			Threshold:ResetThresholdLineCustomBar(line, width, width, color, width)
			node:RegisterThreshold(line)
		end
	end
end

-- What the Ironfur bar was last drawn from, so that an update only touches what changed. `gaps` has the distance of each
-- visible line behind the edge of the fill.
local ironfurDrawn = { gaps = {}, lineCount = 0 }

---Has the client drain the fill until the last application ends. A value set on every update would lurch from one to the next.
---@param node TRB.Classes.BarNode
---@param lastEnd number
local function StartIronfurTimer(node, lastEnd)
	if ironfurBarMax == 0 then
		node:ClearTimerDuration()
		node:SetMinMax(0, 1)
		node:SetValue(0, false)
		return
	end
	local duration = C_DurationUtil.CreateDuration()
	duration:SetTimeSpan(lastEnd - ironfurBarMax, lastEnd)
	node:SetMinMax(0, 1)
	node:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.RemainingTime)
end

---Draws Ironfur: the time until its last application ends, and a line for each that slides down the bar as that one runs out.
---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function guardian.barPainters.ironfur(pass, group)
	local spells, node, drawn = pass.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]], group:GetNode(1) --[[@as TRB.Classes.BarNode]], ironfurDrawn
	local colors, buff, lines = pass.colors.ironfurBar, pass.snapshots[spells.ironfur.id].buff, node:GetThresholds()
	local stacks = buff.independentStacks
	local lastEnd = stacks[#stacks] or 0
	Bar:PaintNode(node, "ironfurBar", colors.bar, colors.border, colors.background)

	-- A value that something else has written since, such as a layout, or lines that are new and so all show.
	local isStale = drawn.valueEpoch ~= node.valueEpoch
	if drawn.firstLine ~= lines[1] then
		drawn.firstLine, drawn.lineCount, isStale = lines[1], #lines, true
	end
	if isStale or drawn.lastEnd ~= lastEnd or drawn.barMax ~= ironfurBarMax then
		StartIronfurTimer(node, lastEnd)
		isStale = isStale or drawn.barMax ~= ironfurBarMax
		drawn.valueEpoch, drawn.lastEnd, drawn.barMax = node.valueEpoch, lastEnd, ironfurBarMax
	elseif ironfurBarMax == 0 then
		return
	end

	local properties, epoch = pass.specSettings.thresholds.properties, TRB.Data.editEpoch or TRB.Functions.Settings:GetEditEpoch()
	-- In whole pixels, so that a smaller step near a full bar doesn't move every line. A fill the client drains doesn't report
	-- its value, so how full it is comes from the buff.
	local overshoot = math.floor(Threshold:GetFillEdgeOvershoot(node, ironfurBarMax > 0 and buff.remaining / ironfurBarMax or 0) + 0.5)
	local extent = node:GetFrame():GetWidth()
	if isStale or drawn.epoch ~= epoch or drawn.extent ~= extent or drawn.overshoot ~= overshoot then
		drawn.epoch, drawn.extent, drawn.overshoot = epoch, extent, overshoot
		wipe(drawn.gaps)
	end
	for i = 1, #stacks do
		local line, gap = lines[i], lastEnd - stacks[i]
		if drawn.gaps[i] ~= gap and Threshold:AnchorThresholdToFillEdge(node, line, gap, ironfurBarMax, overshoot, properties.width, properties.overlapBorder) then
			drawn.gaps[i] = gap
			Color:SetThresholdColor(line, pass.specSettings.colors.bars.ironfur.stackLine.color, true)
			line:Show()
		end
	end
	for i = #stacks + 1, drawn.lineCount do
		drawn.gaps[i] = nil
		lines[i]:Hide()
	end
	drawn.lineCount = #stacks
end

local ironfurVariables = { "$ironfurStacks", "$ironfurTime", "$ironfurNextStackTime" }
SetBareChecks(guardian, berserkVariables, BuildBuffCheck("berserk", "incarnationGuardianOfUrsoc"))
SetBareChecks(guardian, ironfurVariables, BuildBuffCheck("ironfur"))

guardian.HasClassTimers = BuildBuffCheck("berserk", "incarnationGuardianOfUrsoc", "ironfur")

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function guardian.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.GuardianSpells]]
	if BarText:IsAnyInUse(activeVars, berserkVariables) then
		RefreshBerserkTime(GetGuardianBerserk():GetRemainingTime(GetTime()), lookup, lookupLogic, prevState)
	end
	RefreshStackLookupData(ironfurVariables, TRB.Data.snapshotData.snapshots[spells.ironfur.id].buff, lookup, lookupLogic, prevState, activeVars)
	RefreshManaPercentLogic(lookupLogic, activeVars)
	RefreshFormResource(formVariables, lookup, lookupLogic)
end


-- Restoration

local wasTreeOfLife = false
-- Events this close belong to one cast; the global cooldown keeps two casts further apart.
local ONE_CAST = 0.5
-- The stacks since the last grant, nil while they aren't known, and when the latest stack, grant, and undecided Swiftmend came.
local reforestation = { stacks = nil, stackTime = 0, grantTime = 0, pendingTime = nil }

function restoration.OnSpecLoaded()
	TRB.Functions.Forms:Refresh()
	wasTreeOfLife = TRB.Data.character.currentShapeshiftForm == "treeOfLife"
	reforestation.stacks, reforestation.pendingTime = nil, nil
end

---Starts the Incarnation that Reforestation grants, or lengthens the one that runs.
local function GrantIncarnation()
	local spells, talents = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.RestorationSpells]], runtime.talents --[[@as TRB.Classes.Talents]]
	local extraDuration = talents:IsTalentActive(spells.potentEnchantments) and spells.potentEnchantments.attributes.durationMod or 0
	TRB.Data.snapshotData.snapshots[spells.incarnationTreeOfLife.id].buff:AddTimeOrInitializeCustom(spells.reforestation.duration + extraDuration, GetTime())
	reforestation.stacks, reforestation.grantTime, reforestation.pendingTime = 0, GetTime(), nil
	TRB.Data.lookupDirty = true
end

---Taking the form while no Incarnation runs, without a cast of its own, tells of a grant.
local function CheckTreeOfLife()
	TRB.Functions.Forms:Refresh()
	local isTreeOfLife = TRB.Data.character.currentShapeshiftForm == "treeOfLife"
	if isTreeOfLife and not wasTreeOfLife then
		local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.RestorationSpells]]
		local buff = TRB.Data.snapshotData.snapshots[spells.incarnationTreeOfLife.id].buff
		buff:GetRemainingTime()
		if not buff.isActive and runtime.talents:IsTalentActive(spells.reforestation) then
			GrantIncarnation()
		end
	end
	wasTreeOfLife = isTreeOfLife
end

restoration.events = { "UPDATE_SHAPESHIFT_FORM", "SPELL_UPDATE_COOLDOWN" }

---@param event string
---@param spellId integer?
function restoration.OnEvent(event, spellId)
	if event == "UPDATE_SHAPESHIFT_FORM" then
		CheckTreeOfLife()
	elseif spellId == (TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.RestorationSpells]]).reforestation.buffId then
		reforestation.stacks = reforestation.stacks ~= nil and reforestation.stacks + 1 or nil
		reforestation.stackTime, reforestation.pendingTime = GetTime(), nil
	end
end

---@param spellId integer?
function restoration.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.RestorationSpells]]
	if spellId == spells.incarnationTreeOfLife.castId then
		StartBuff(spells.incarnationTreeOfLife)
		-- Its form came first and looked like a grant, so the stacks are still there.
		if GetTime() - reforestation.grantTime < ONE_CAST then
			reforestation.stacks = nil
		end
	elseif spellId == spells.swiftmend.castId then
		-- One that leaves no stack is the one that grants. Its stack can come before or after the cast, so a later update decides.
		if GetTime() - reforestation.stackTime >= ONE_CAST and runtime.talents:IsTalentActive(spells.reforestation)
			and (reforestation.stacks == nil or reforestation.stacks >= spells.reforestation.maxStacks) then
			reforestation.pendingTime = GetTime()
		end
	elseif spellId == spells.efflorescence.castId or (spellId == spells.lifebloom.castId and runtime.talents:IsTalentActive(spells.lifetreading)) then
		StartBuff(spells.efflorescence)
	end
end

---@param currentTime number
function restoration.UpdateClassSnapshot(currentTime)
	local spells, snapshots = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Druid.RestorationSpells]], TRB.Data.snapshotData.snapshots
	if reforestation.pendingTime ~= nil and currentTime - reforestation.pendingTime > 0.04 then
		GrantIncarnation()
	end
	snapshots[spells.efflorescence.id].buff:GetRemainingTime(currentTime)
	snapshots[spells.incarnationTreeOfLife.id].buff:GetRemainingTime(currentTime)
	-- Tree of Life lights Regrowth too and Nature's Swiftness makes it free; only Clearcasting does both.
	SetClearcasting(runtime.talents:IsTalentActive(spells.omenOfClarity) and spells.regrowth:GetPrimaryResourceCost(true) == 0
		and spells.regrowth:IsFree() and C_SpellActivationOverlay.IsSpellOverlayed(spells.regrowth.id) == true)
end

-- The forms Restoration heals in, where its Color Indicators can be met.
local healingForms = { humanoid = true, treeOfLife = true, treant = true }

---@param pass TRB.Templates.BarPass
function restoration.UpdateClassConditions(pass)
	local spells, snapshots, conditions = pass.spells --[[@as TRB.Classes.Mainline.Druid.RestorationSpells]], pass.snapshots, pass.conditions
	local talents, isHealing = runtime.talents --[[@as TRB.Classes.Talents]], healingForms[TRB.Data.character.currentShapeshiftForm] == true
	local incarnation = snapshots[spells.incarnationTreeOfLife.id].buff
	conditions.incarnation = isHealing and incarnation.isActive
	conditions.incarnationEnd = conditions.incarnation and incarnation.remaining <= Character:GetEndOfWindow(pass.specSettings.endOf.incarnation)
	conditions.noEfflorescence = isHealing and talents:IsTalentActive(spells.efflorescence) and not snapshots[spells.efflorescence.id].buff.isActive
	conditions.clearcasting = isHealing and isClearcasting
end

---@param lookup table
---@param lookupLogic table
function restoration.RefreshClassLookupData(lookup, lookupLogic)
	RefreshFlags(lookup, lookupLogic, isClearcasting, "$clearcastingActive")
	RefreshFormResource(formVariables, lookup, lookupLogic)
end


-- Death, which ends every proc without an event

function TRB.Functions.Class:ResetProcsOnDeath()
	isClearcasting = false
	reforestation.stacks, reforestation.pendingTime = nil, nil
	berserkWindow.isActive, berserkWindow.spent = false, 0
end
