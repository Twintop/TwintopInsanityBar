local _, TRB = ...
if TRB.Data.character.classId ~= 10 then --Only do this if we're on a Monk!
	return
end

local L = TRB.Localization
local AudioCues = TRB.Functions.AudioCues
local Bar = TRB.Functions.Bar
local BarText = TRB.Functions.BarText
local lookupChanged = BarText.LookupChanged
local Color = TRB.Functions.Color
local Threshold = TRB.Functions.Threshold
local nodeKeys = Bar.nodeKeys

-- Monk runtime. The runtime template builds the bars, bar text, and spec switching declared in Classes\MonkClasses.lua;
-- Stagger, the brews, the casts that cost Energy or start a buff, Combo Strikes, and Dance of Chi-Ji are tracked here.
local runtime = TRB.Templates.Runtime:Install("monk")
local brewmaster, mistweaver, windwalker = runtime.specs.brewmaster, runtime.specs.mistweaver, runtime.specs.windwalker


-- Casts that cost Energy

---@param event trbSpellCastType
---@param spellId integer?
local function SnapshotEnergyCast(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.BrewmasterSpells|TRB.Classes.Mainline.Monk.WindwalkerSpells]]
	local casting = TRB.Data.snapshotData.casting --[[@as TRB.Classes.SnapshotCasting]]
	if event == "UNIT_SPELLCAST_START" and spellId == spells.vivify.id then
		casting:SnapshotKnownSpell(spells.vivify, casting:ReadCastCost(spells.vivify))
	elseif event == "UNIT_SPELLCAST_CHANNEL_START" and (spellId == spells.cracklingJadeLightning.id or spellId == spells.soothingMist.id) then
		local spell = spellId == spells.soothingMist.id and spells.soothingMist or spells.cracklingJadeLightning
		casting:SnapshotKnownSpell(spell, -spell:GetPrimaryResourceCost())
	end
end
brewmaster.OnSpellCast = SnapshotEnergyCast
windwalker.OnSpellCast = SnapshotEnergyCast


-- Brews

---@class TRB.Classes.Mainline.Monk.Brew
---@field public key string # its spell field
---@field public target string # what Color Indicators call its nodes
---@field public anchors string[] # its bar text anchor per charge, normalized
---@field public timeVariable string
---@field public chargesVariable string? # nil for a brew that never has more than one
---@field public cooldown TRB.Classes.SnapshotCooldown
---@field public maxCharges integer # with the current talents; 0 when it isn't talented
---@field public firstNode integer? # nil while it isn't on the bar
---@field public spent integer # charges missing, for a brew with several
---@field public drawnCharges integer?
---@field public drawnDuration any? # the duration object its nodes were last drawn with

---@type table<string, TRB.Classes.Mainline.Monk.Brew>
local brews = {}

-- The node behind each brew's bar text anchor; false while the bar has none for it.
---@type table<string, integer|false>
local brewAnchorNodes = {}

local brewNodeCount = 0

-- Goes up whenever the brews get other nodes.
local brewMapVersion = 0

-- The duration object each node's fill follows. Weak, since nodes are built again with their groups.
local brewNodeDurations = setmetatable({}, { __mode = "k" })

---@param key string
---@param name string # what its color target and bar text anchors are named after
---@param hasCharges boolean?
local function AddBrew(key, name, hasCharges)
	local brew = {
		key = key,
		target = "brews" .. name .. "Bar",
		anchors = hasCharges and { name .. "1", name .. "2" } or { name },
		timeVariable = "$" .. key .. "Time",
		chargesVariable = hasCharges and "$" .. key .. "Charges" or nil,
		maxCharges = 0,
		spent = 0,
	}
	brews[key] = brew
	for _, anchor in ipairs(brew.anchors) do
		brewAnchorNodes[anchor] = false
	end
end
AddBrew("purifyingBrew", "PurifyingBrew", true)
AddBrew("celestialBrew", "CelestialBrew", true)
AddBrew("celestialInfusion", "CelestialInfusion", true)
AddBrew("fortifyingBrew", "FortifyingBrew")
AddBrew("blackOxBrew", "BlackOxBrew")

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Mainline.Monk.BrewmasterSpells
function brewmaster.InitializeCache(cache, spells)
	local snapshotData = cache.snapshotData
	snapshotData.attributes.stagger, snapshotData.attributes.staggerPercent = 0, 0
	for key, brew in pairs(brews) do
		brew.cooldown = snapshotData.snapshots[spells[key].id].cooldown
	end
end

---How many charges a brew has with the current talents; 0 when it isn't talented.
---@param key string
---@return integer
local function GetMaxCharges(key)
	local spells = brewmaster.cache.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.BrewmasterSpells]]
	local spell, talents = spells[key], brewmaster.cache.talents
	-- Fortifying Brew comes with the class talent or with Fortifying Brew: Determination.
	if not talents:IsTalentActive(spell) and not (spell == spells.fortifyingBrew and talents:IsTalentActive(spells.fortifyingBrewDetermination)) then
		return 0
	end
	local maxCharges = spell.attributes.maxCharges or 1
	if (spell == spells.celestialBrew or spell == spells.celestialInfusion) and talents:IsTalentActive(spells.endlessDraught) then
		maxCharges = maxCharges + spells.endlessDraught.attributes.maxChargesMod
	end
	return maxCharges
end

local brewsBarType = TRB.Classes.BarTypeRegistry:GetInstance():Get("brews")
brewsBarType.getNodeCountForKey = GetMaxCharges

---Gives each brew that is turned on and talented its nodes, in the user's order.
---@param settings table
---@return boolean isChanged
local function MapBrews(settings)
	local colorSettings = settings.colors.bars.brews
	local nodeCount, isChanged = 0, false
	for _, key in ipairs(brewsBarType:GetOrderedNodeKeys(colorSettings)) do
		local brew, maxCharges, firstNode = brews[key], GetMaxCharges(key), nil
		-- Both Celestial talents at once would outgrow the bar; the game only ever grants one.
		if maxCharges > 0 and colorSettings.nodeColors[key].enabled and nodeCount + maxCharges <= brewsBarType.maxNodes then
			firstNode = nodeCount + 1
			nodeCount = nodeCount + maxCharges
		end
		if brew.maxCharges ~= maxCharges or brew.firstNode ~= firstNode then
			brew.maxCharges, brew.firstNode = maxCharges, firstNode
			brew.spent = math.min(brew.spent, maxCharges)
			for i, anchor in ipairs(brew.anchors) do
				brewAnchorNodes[anchor] = firstNode ~= nil and i <= maxCharges and firstNode + i - 1 or false
			end
			isChanged = true
		end
	end
	if isChanged then
		brewNodeCount, brewMapVersion = nodeCount, brewMapVersion + 1
	end
	return isChanged
end

function brewmaster.CheckClassCharacter()
	if not MapBrews(brewmaster.cache.settings) then
		return
	end
	-- A talent change lays nothing out by itself.
	if brewNodeCount > 0 and brewNodeCount ~= TRB.Frames.barGroups.brews:GetNodeCount() then
		runtime.LayOutBars()
	end
	BarText:CreateBarTextFrames()
	TRB.Functions.BarVisibility:MarkDirty()
	TRB.Data.lookupDirty = true
end

---@param barKey string
---@return integer?
function brewmaster.GetBarNodeCount(barKey)
	return barKey == "brews" and brewNodeCount or nil
end

---@param anchor string
---@return Frame?, boolean?, boolean?
function brewmaster.GetClassTextFrame(anchor)
	local nodeIndex = brewAnchorNodes[anchor]
	if nodeIndex == nil then
		return
	end
	local group = TRB.Frames.barGroups.brews
	local node = nodeIndex and group:GetNode(nodeIndex)
	if not node then
		return nil, false, false
	end
	return node:GetFrame(), true, group.isVisible and node.isVisible
end

---How many of a brew's charges are ready. The game's count is secret in combat, so this follows the plain recharging
---and no-charges flags, and counts casts to tell one charge left from none.
---@param brew TRB.Classes.Mainline.Monk.Brew
---@return integer
local function GetCharges(brew)
	local maxCharges = brew.maxCharges
	if maxCharges == 0 then
		return 0
	end
	local cooldown = brew.cooldown
	if maxCharges == 1 then
		return (cooldown.onCooldown or cooldown.isActive) and 0 or 1
	end
	if not cooldown.isActive then
		brew.spent = 0
	elseif brew.spent == 0 then
		-- A recharge no counted cast started, such as one already running at login.
		brew.spent = cooldown.onCooldown and maxCharges or maxCharges - 1
	elseif brew.spent == maxCharges and not cooldown.onCooldown then
		-- A charge came back while another still recharges.
		brew.spent = maxCharges - 1
	end
	return maxCharges - brew.spent
end

---The cooldown or recharge that brings back a brew's next charge.
---@param brew TRB.Classes.Mainline.Monk.Brew
---@param charges integer
---@return any? durationObject # nil with every charge ready
local function GetRechargeDuration(brew, charges)
	if charges == brew.maxCharges then
		return nil
	end
	if brew.maxCharges > 1 then
		return brew.cooldown.rechargeDurationObject
	end
	return brew.cooldown:GetDurationObject()
end

---@param pass TRB.Templates.BarPass
function brewmaster.SeedClassColors(pass)
	local ownColors = pass.specSettings.colors.bars.brews
	for key, brew in pairs(brews) do
		local colors = wipe(pass.colors[brew.target])
		colors.bar, colors.border, colors.background = ownColors.nodeColors[key], ownColors.border.color, ownColors.background.color
	end
end

---Draws the brews: a full node per ready charge, and the next one filling up as it comes back.
---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function brewmaster.barPainters.brews(pass, group)
	local isHeld = Bar:IsGroupHeld(group, brewNodeCount, brewMapVersion)
	for _, brew in pairs(brews) do
		if brew.firstNode ~= nil then
			local charges = GetCharges(brew)
			local duration = GetRechargeDuration(brew, charges)
			if brew.drawnCharges ~= charges or brew.drawnDuration ~= duration then
				brew.drawnCharges, brew.drawnDuration = charges, duration
				isHeld = false
			end
		end
	end
	if isHeld then
		return
	end
	group:DropHold()

	for _, brew in pairs(brews) do
		if brew.firstNode ~= nil then
			local charges, duration, target = brew.drawnCharges, brew.drawnDuration, brew.target
			local colors = pass.colors[target]
			local fillCurve, borderCurve, backgroundCurve = Color:GetGradientCurves(Color:GetResolvedGradients(target), colors, pass.specSettings.overcap)
			-- The End Cap rides the charge that is coming back, or sits on the last node once every charge is ready.
			local endCapCharge = math.min(charges + 1, brew.maxCharges)
			for charge = 1, brew.maxCharges do
				local index = brew.firstNode + charge - 1
				local node = group:GetNode(index) --[[@as TRB.Classes.BarNode]]
				if charge == charges + 1 and duration ~= nil then
					-- Set once per duration object; the fill then moves on its own.
					if brewNodeDurations[node] ~= duration then
						brewNodeDurations[node] = duration
						Bar:SetBarNodeTimerDuration(pass.settings, nodeKeys.brew[index], node, duration)
					end
				else
					if brewNodeDurations[node] ~= nil then
						brewNodeDurations[node] = nil
						node:ClearTimerDuration()
					end
					Bar:SetBarNodeValue(pass.settings, nodeKeys.brew[index], node, charge <= charges and 1 or 0, 1)
				end
				Bar:PaintCurvedNode(node, target, colors.bar, colors.border, colors.background, fillCurve, borderCurve, backgroundCurve, TRB.Data.resource)
				if node.endCapConfig ~= nil then
					node.overlaySlots.endCap:SetEndCapShown(charge == endCapCharge)
				end
			end
		end
	end
	Bar:HoldGroup(group, brewNodeCount, brewMapVersion)
end

-- The brew times bar text can draw, and what they were worked out from.
local drawableTimes, drawableVars, drawableMap, drawableShown = {}, nil, nil, nil

---Whether enabled bar text with a brew's time has somewhere to draw: off the Brews bar, or on a node of it while it shows.
---@param brew TRB.Classes.Mainline.Monk.Brew
---@return boolean
local function CanDrawTime(brew)
	local isShown = not brewmaster.cache.settings.displayBar.brews.neverShow
	if drawableVars ~= TRB.Data.activeVariables or drawableMap ~= brewMapVersion or drawableShown ~= isShown then
		drawableVars, drawableMap, drawableShown = TRB.Data.activeVariables, brewMapVersion, isShown
		wipe(drawableTimes)
		for _, entry in ipairs(brewmaster.cache.settings.displayText.barText) do
			local node = brewAnchorNodes[BarText:NormalizeAnchorKey(entry.position.relativeToFrame or "")]
			if entry.enabled and entry.text and (node == nil or (node and isShown)) then
				for _, other in pairs(brews) do
					if string.find(entry.text, other.timeVariable, 1, true) then
						drawableTimes[other.timeVariable] = true
					end
				end
			end
		end
	end
	return drawableTimes[brew.timeVariable] == true
end

---Whether a brew that bar text shows the time of is missing a charge.
---@return boolean
function brewmaster.HasClassTimers()
	local activeVars = TRB.Data.activeVariables
	for _, brew in pairs(brews) do
		if brew.maxCharges > 0 and (not activeVars or (activeVars[brew.timeVariable] and CanDrawTime(brew))) and GetCharges(brew) < brew.maxCharges then
			return true
		end
	end
	return false
end

for _, brew in pairs(brews) do
	brewmaster.validVariables[brew.timeVariable] = function() return GetCharges(brew) < brew.maxCharges end
	if brew.chargesVariable ~= nil then
		brewmaster.validVariables[brew.chargesVariable] = function() return GetCharges(brew) > 0 end
	end
end

---@param lookup table
---@param lookupLogic table
---@param activeVars table?
local function RefreshBrewLookupData(lookup, lookupLogic, activeVars)
	for _, brew in pairs(brews) do
		local timeVariable, chargesVariable = brew.timeVariable, brew.chargesVariable
		if not activeVars or activeVars[timeVariable] or (chargesVariable ~= nil and activeVars[chargesVariable]) then
			local charges = GetCharges(brew)
			local duration = GetRechargeDuration(brew, charges)
			-- The time is secret in combat, so conditions only learn whether it is running.
			lookupLogic[timeVariable] = charges < brew.maxCharges and 1 or 0
			lookup[timeVariable] = duration ~= nil and BarText:DurationTimerPrecision(duration) or BarText:ZeroTimerText()
			if chargesVariable ~= nil then
				lookupLogic[chargesVariable], lookup[chargesVariable] = charges, charges
			end
		end
	end
end


-- Stagger

-- Its lines on the Stagger bar, lowest first, by their key in the threshold and color settings.
local STAGGER_LEVELS = { "medium", "heavy", "extreme" }
local STAGGER_LINE_KEYS = { "staggerThreshold1", "staggerThreshold2", "staggerThreshold3" }

-- The Stagger bar's color, the text color made from it, and what they were worked out from.
---@type colorRGBA, string?, number?
local staggerColor, staggerTextColor, staggerPercent
---@type LuaColorCurveObject, table?, integer?
local staggerCurve, staggerCurveSettings, staggerCurveEpoch

---Builds the curve the Stagger bar takes its color from.
---@param colors table
---@return LuaColorCurveObject
local function BuildStaggerCurve(colors)
	local curve = C_CurveUtil.CreateColorCurve()
	if colors.type ~= "linear" and colors.type ~= "step" then
		curve:SetType(Enum.LuaCurveType.Step)
		curve:AddPoint(0, CreateColor(Color:GetRGBAFromString(colors.low.color, true)))
		return curve
	end
	-- Each level has to start below the next one.
	local gap = 0.000001
	local medium = math.min(colors.medium.threshold, colors.heavy.threshold - gap)
	local low = math.min(colors.low.threshold, medium - gap)
	local heavy = math.min(colors.heavy.threshold, colors.extreme.threshold - gap)
	curve:SetType(colors.type == "linear" and Enum.LuaCurveType.Linear or Enum.LuaCurveType.Step)
	curve:AddPoint(low, CreateColor(Color:GetRGBAFromString(colors.low.color, true)))
	curve:AddPoint(medium, CreateColor(Color:GetRGBAFromString(colors.medium.color, true)))
	curve:AddPoint(heavy, CreateColor(Color:GetRGBAFromString(colors.heavy.color, true)))
	curve:AddPoint(colors.extreme.threshold, CreateColor(Color:GetRGBAFromString(colors.extreme.color, true)))
	return curve
end

---Works out the Stagger bar's color again after Stagger or its settings changed.
local function UpdateStaggerColor()
	local colors, epoch = brewmaster.cache.settings.colors.bars.stagger, TRB.Data.editEpoch or TRB.Functions.Settings:GetEditEpoch()
	local percent = TRB.Data.snapshotData.attributes.staggerPercent
	if staggerCurveSettings ~= colors or staggerCurveEpoch ~= epoch then
		staggerCurve, staggerCurveSettings, staggerCurveEpoch = BuildStaggerCurve(colors), colors, epoch
	elseif staggerPercent == percent then
		return
	end
	staggerPercent, staggerColor, staggerTextColor = percent, staggerCurve:Evaluate(percent), nil
end

---Reads Stagger, which has no event of its own.
function brewmaster.UpdateClassSnapshot()
	local attributes = TRB.Data.snapshotData.attributes
	local stagger = UnitStagger("player")
	if issecretvalue(stagger) then
		attributes.stagger = 0
	else
		if stagger ~= attributes.stagger then
			TRB.Data.lookupDirty = true
		end
		attributes.stagger, attributes.staggerPercent = stagger, stagger / attributes.healthMax
	end
	UpdateStaggerColor()
end

local recreateResourceThresholds = TRB.Functions.Class.RecreateThresholds

---Makes the lines of the resource bar, and of the Stagger bar, that aren't there yet.
---@param settings TRB.Classes.Settings.SpecializationSettingsBase
---@param barGroups table<string, TRB.Classes.BarGroup>
function TRB.Functions.Class:RecreateThresholds(settings, barGroups)
	recreateResourceThresholds(self, settings, barGroups)
	local node = barGroups.stagger ~= nil and barGroups.stagger:GetNode(1)
	if node and #node:GetThresholds() == 0 then
		local width, color = settings.thresholds.properties.width, settings.colors.bars.stagger.border.color
		for _ = 1, #STAGGER_LEVELS do
			local line = CreateFrame("Frame", nil, node:GetFrame())
			Threshold:ResetThresholdLineCustomBar(line, width, width, color, width)
			node:RegisterThreshold(line)
		end
	end
end

---Draws Stagger against the player's maximum health, with a line where each level starts.
---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function brewmaster.barPainters.stagger(pass, group)
	local specSettings, node = pass.specSettings, group:GetNode(1) --[[@as TRB.Classes.BarNode]]
	local barSettings, properties = specSettings.bars.stagger, specSettings.thresholds.properties
	local healthMax = pass.snapshotData.attributes.healthMax
	local max = healthMax * barSettings.maxScale
	node:SetMinMax(0, max)
	node:SetValue(pass.snapshotData.attributes.stagger)

	local colors = pass.colors.staggerBar
	local _, borderCurve, backgroundCurve = Color:GetGradientCurves(Color:GetResolvedGradients("staggerBar"), colors, specSettings.overcap)
	node:SetColorCurve(staggerColor)
	Bar:PaintCurvedNode(node, "staggerBar", false, colors.border, colors.background, nil, borderCurve, backgroundCurve, TRB.Data.resource)

	local lines = node:GetThresholds()
	for i = 1, #STAGGER_LEVELS do
		local level, line = STAGGER_LEVELS[i], lines[i]
		local levelColors = specSettings.colors.bars.stagger[level]
		local isShown = specSettings.thresholds.stagger[level].enabled and levelColors.threshold < barSettings.maxScale
		Color:SetThresholdColor(line, levelColors.color, true)
		Threshold:RepositionThresholdCustomBar(STAGGER_LINE_KEYS[i], line, isShown, node:GetFrame(), levelColors.threshold * healthMax, max,
			barSettings.width, barSettings.border, nil, barSettings.fillDirection, properties.width, properties.overlapBorder)
	end
end

brewmaster.validVariables["$stagger"] = function() return TRB.Data.snapshotData.attributes.stagger > 0 end
brewmaster.validVariables["$staggerPercent"] = function() return TRB.Data.snapshotData.attributes.staggerPercent > 0 end

---The color of Stagger's text: a Color Indicator's, or else the one its setting asks for.
---@return string|colorRGBA|nil
local function GetStaggerTextColor()
	local indicated = Color:GetResolvedTextColor("stagger", "")
	if indicated ~= "" then
		return indicated
	end
	local textColors = brewmaster.cache.settings.colors.text.stagger
	if textColors.mode == "custom" then
		return textColors.color
	elseif textColors.mode == "none" then
		return nil
	end
	-- An edit in the options can draw bar text before the first bar update.
	UpdateStaggerColor()
	staggerTextColor = staggerTextColor or Color:ConvertColorDecimalToHex(staggerColor:GetRGBA())
	return staggerTextColor
end

---@param lookup table
---@param lookupLogic table
---@param prevState table
---@param activeVars table?
function brewmaster.RefreshClassLookupData(lookup, lookupLogic, prevState, activeVars)
	if not activeVars or activeVars["$stagger"] or activeVars["$staggerPercent"] then
		local attributes, color = TRB.Data.snapshotData.attributes, GetStaggerTextColor()
		local stagger, percent = attributes.stagger, attributes.staggerPercent
		lookupLogic["$stagger"], lookupLogic["$staggerPercent"] = stagger, percent
		if lookupChanged(prevState, "$stagger", stagger, color) then
			local text = TRB.Functions.String:ConvertToAbbreviatedNumber(stagger)
			lookup["$stagger"] = color ~= nil and Color:WrapText(color, text) or text
		end
		if lookupChanged(prevState, "$staggerPercent", percent, color) then
			local text = string.format("%.1f", percent * 100)
			lookup["$staggerPercent"] = color ~= nil and Color:WrapText(color, text) or text
		end
	end
	RefreshBrewLookupData(lookup, lookupLogic, activeVars)
end


-- Brewmaster

---Bar text is anchored to the brews' nodes before the first bar update.
---@param settings table
function brewmaster.OnBarsBuilding(settings)
	MapBrews(settings)
end

---@param spellId integer?
function brewmaster.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.BrewmasterSpells]]
	if spellId == spells.invokeNiuzao.id then
		TRB.Data.snapshotData.snapshots[spells.invokeNiuzao.id].buff:InitializeCustom(spells.invokeNiuzao.duration, GetTime())
		return
	end
	for key, brew in pairs(brews) do
		if spellId == spells[key].id then
			brew.spent = math.min(brew.spent + 1, brew.maxCharges)
			return
		end
	end
end

---Asks an existing install, the first time it plays a Monk, whether to show the Brews bar, then says where to change it.
function runtime.OnReady()
	local checks = TRB.Data.settings.manualUpdateChecks
	local prompt = checks ~= nil and checks.brewsBarPrompt or nil
	if type(prompt) ~= "table" or prompt.answered ~= false then
		return
	end

	---@param isHidden boolean
	local function Answer(isHidden)
		-- Recorded before SetBrewsBarHidden, whose defaults follow it.
		prompt.hidden, prompt.answered = isHidden, true
		TRB.Functions.Settings:SetBrewsBarHidden(TRB.Data.settings, isHidden)
		TRB.Functions.OptionsUi.Visibility:ApplyVisibilityChangeAllSpecs()
		StaticPopup_Show("TwintopResourceBar_BrewsBarFollowUp")
	end

	StaticPopupDialogs["TwintopResourceBar_BrewsBarPrompt"] = {
		text = L["BrewsBarPromptText"],
		button1 = L["Yes"],
		button2 = L["No"],
		OnAccept = function()
			Answer(false)
		end,
		-- Blizzard also calls OnCancel, with no reason, when it can't show the popup at all.
		OnCancel = function(_, _, reason)
			if reason == "clicked" then
				Answer(true)
			end
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = false,
		preferredIndex = 3
	}
	StaticPopupDialogs["TwintopResourceBar_BrewsBarFollowUp"] = {
		text = L["BrewsBarPromptFollowUpText"],
		button1 = L["OK"],
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3
	}
	StaticPopup_Show("TwintopResourceBar_BrewsBarPrompt")
end


-- Mistweaver

---@param event trbSpellCastType
---@param spellId integer?
function mistweaver.OnSpellCast(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.MistweaverSpells]]
	if event == "UNIT_SPELLCAST_CHANNEL_START" and spellId == spells.soothingMist.id then
		TRB.Data.snapshotData.casting:SnapshotKnownSpell(spells.soothingMist, -spells.soothingMist:GetPrimaryResourceCost(true))
	end
end

---Starts or ends the buffs that make Vivify and Sheilun's Gift better.
---@param spellId integer?
function mistweaver.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.MistweaverSpells]]
	local snapshots, talents = TRB.Data.snapshotData.snapshots, runtime.talents --[[@as TRB.Classes.Talents]]
	local vivaciousVivification, sereneSurge = spells.vivaciousVivification, spells.sereneSurge
	if (spellId == spells.risingSunKick.id or spellId == spells.rushingWindKick.id) and talents:IsTalentActive(vivaciousVivification) then
		snapshots[vivaciousVivification.id].buff:InitializeCustom(vivaciousVivification.duration, GetTime())
	elseif spellId == spells.envelopingMist.id and talents:IsTalentActive(sereneSurge) then
		snapshots[sereneSurge.id].buff:InitializeCustom(sereneSurge.duration, GetTime())
	elseif spellId == spells.vivify.id or spellId == spells.sheilunsGift.id then
		snapshots[vivaciousVivification.id].buff:Reset()
		snapshots[sereneSurge.id].buff:Reset()
	end
end

---@param currentTime number
function mistweaver.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.MistweaverSpells]]
	local snapshots = TRB.Data.snapshotData.snapshots
	snapshots[spells.vivaciousVivification.id].buff:GetRemainingTime(currentTime)
	snapshots[spells.sereneSurge.id].buff:GetRemainingTime(currentTime)
end

---@param pass TRB.Templates.BarPass
function mistweaver.UpdateClassConditions(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Monk.MistweaverSpells]]
	pass.conditions.vivaciousVivification = pass.snapshots[spells.vivaciousVivification.id].buff.isActive or pass.snapshots[spells.sereneSurge.id].buff.isActive
end


-- Windwalker

---Applies a Combo Strike to Hit Combo: repeating the last one drops it, and anything else adds a stack.
---@param spells TRB.Classes.Mainline.Monk.WindwalkerSpells
---@param spellId integer
local function TriggerComboStrike(spells, spellId)
	local snapshotData, currentTime = TRB.Data.snapshotData, GetTime()
	if runtime.talents:IsTalentActive(spells.hitCombo) then
		local hitCombo = snapshotData.snapshots[spells.hitCombo.id].buff
		if spellId == snapshotData.attributes.lastComboStrike then
			hitCombo:Reset()
		else
			hitCombo:GetRemainingTime(currentTime)
			local stacks = math.min((hitCombo.isActive and hitCombo.applications or 0) + 1, spells.hitCombo.maxStacks)
			-- InitializeCustom, not AddStack, so the snapshot stays isCustom and aura refreshes leave it alone.
			hitCombo:InitializeCustom(spells.hitCombo.duration, currentTime, true, stacks)
		end
	end
	snapshotData.attributes.lastComboStrike = spellId
end

---Starts a cooldown the client keeps secret, and Heart of the Jade Serpent, which the same cast grants.
---@param spells TRB.Classes.Mainline.Monk.WindwalkerSpells
---@param spell TRB.Classes.SpellBase
local function StartCooldown(spells, spell)
	local snapshotData, talents, currentTime = TRB.Data.snapshotData, runtime.talents, GetTime()
	local cooldown = spell.cooldown
	if talents:IsTalentActive(spells.communionWithWind) then
		cooldown = cooldown + spells.communionWithWind.attributes.cooldownMod
	end
	-- Haste shortens it as much as it does the GCD.
	cooldown = cooldown * ((snapshotData.attributes.gcdDuration or 1.5) / 1.5)
	snapshotData.snapshots[spell.id].cooldown:InitializeCustom(cooldown, currentTime)
	if talents:IsTalentActive(spells.heartOfTheJadeSerpent) then
		-- A new application adds its length to one already running.
		snapshotData.snapshots[spells.heartOfTheJadeSerpent.id].buff:AddTimeOrInitializeCustom(spells.heartOfTheJadeSerpent.duration, currentTime)
	end
end

---@param spellId integer?
function windwalker.OnSpellCastSucceeded(spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.WindwalkerSpells]]
	if spells.hitCombo.attributes.comboStrikeIds[spellId] then
		TriggerComboStrike(spells, spellId)
		-- Zenith's automatic stomp is a second Combo Strike that fires no cast event of its own.
		if spellId == spells.zenith.id and runtime.talents:IsTalentActive(spells.zenithStomp) then
			TriggerComboStrike(spells, spells.zenithStomp.id)
		end
	end
	if spellId == spells.strikeOfTheWindlord.id then
		StartCooldown(spells, spells.strikeOfTheWindlord)
	elseif spellId == spells.whirlingDragonPunch.id then
		StartCooldown(spells, spells.whirlingDragonPunch)
	-- Yu'lon's Avatar: Zenith brings a shorter Heart of the Jade Serpent of its own.
	elseif spellId == spells.zenith.id and runtime.talents:IsTalentActive(spells.heartOfTheJadeSerpent) and runtime.talents:IsTalentActive(spells.yulonsAvatar) then
		TRB.Data.snapshotData.snapshots[spells.heartOfTheJadeSerpent.id].buff:AddTimeOrInitializeCustom(spells.yulonsAvatar.attributes.heartOfTheJadeSerpentDuration, GetTime())
	end
end

windwalker.events = { "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "ENCOUNTER_START", "CHALLENGE_MODE_START" }

---@param event string
---@param spellId integer
function windwalker.OnEvent(event, spellId)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.WindwalkerSpells]]
	local snapshotData = TRB.Data.snapshotData --[[@as TRB.Classes.SnapshotData]]
	if event == "ENCOUNTER_START" or event == "CHALLENGE_MODE_START" then
		-- Hit Combo is removed when a raid encounter or a Mythic+ key starts; dungeon bosses keep it.
		if event == "CHALLENGE_MODE_START" or TRB.Data.character.instanceType == "raid" then
			snapshotData.snapshots[spells.hitCombo.id].buff:Reset()
		end
	elseif spellId ~= spells.danceOfChiJi.id then
		return
	elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
		if not snapshotData.attributes.danceOfChiJiActive then
			AudioCues:FireOnEvent(TRB.Data.settings.monk.windwalker, snapshotData, "danceOfChiJi")
		end
		-- An attribute rather than a buff: the proc has no aura, so the next aura refresh would end one.
		snapshotData.attributes.danceOfChiJiActive = true
	else
		snapshotData.attributes.danceOfChiJiActive = false
		AudioCues:ResetLatch(snapshotData, "danceOfChiJi")
	end
end

function TRB.Functions.Class:ResetProcsOnDeath()
	local attributes = TRB.Data.snapshotData.attributes
	attributes.danceOfChiJiActive, attributes.lastComboStrike = false, nil
end

---@param currentTime number
function windwalker.UpdateClassSnapshot(currentTime)
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Mainline.Monk.WindwalkerSpells]]
	local snapshots = TRB.Data.snapshotData.snapshots
	snapshots[spells.whirlingDragonPunch.id].cooldown:GetRemainingTime(currentTime)
	snapshots[spells.strikeOfTheWindlord.id].cooldown:GetRemainingTime(currentTime)
	snapshots[spells.heartOfTheJadeSerpent.id].buff:GetRemainingTime(currentTime)
	snapshots[spells.hitCombo.id].buff:GetRemainingTime(currentTime)
end

---@param pass TRB.Templates.BarPass
---@param spell TRB.Classes.SpellBase
---@return boolean
local function IsReady(pass, spell)
	return runtime.talents:IsTalentActive(spell) and pass.snapshots[spell.id].cooldown:IsUsable()
end

---@param pass TRB.Templates.BarPass
function windwalker.UpdateClassConditions(pass)
	local spells, conditions = pass.spells --[[@as TRB.Classes.Mainline.Monk.WindwalkerSpells]], pass.conditions
	local hitCombo = pass.snapshots[spells.hitCombo.id].buff
	conditions.heartOfTheJadeSerpentReady = IsReady(pass, spells.strikeOfTheWindlord) or IsReady(pass, spells.whirlingDragonPunch)
	conditions.danceOfChiJi = pass.snapshotData.attributes.danceOfChiJiActive == true
	conditions.hitCombo = hitCombo.isActive and hitCombo.applications >= pass.specSettings.stacks.hitCombo.min
end

---@param pass TRB.Templates.BarPass
function windwalker.UpdateClassAudio(pass)
	local spells = pass.spells --[[@as TRB.Classes.Mainline.Monk.WindwalkerSpells]]
	AudioCues:UpdateCounter(pass.specSettings, pass.snapshotData, "hitComboStacks", pass.snapshots[spells.hitCombo.id].buff.applications or 0)
end
