local _, TRB = ...

-- Frozen at 12.1.7, whose forms showed their resource in the resource bar's place, the way the form's own specialization was set up.

-- The specializations whose resource other forms show, the most used forms first, and the bar for it on the others.
local formSpecs = { "restoration", "feral", "guardian" }
local formBars = { feral = "energy", guardian = "rage", restoration = "formMana" }

-- What Color Indicators call that bar, and each specialization's own resource bar.
local formTargets = { feral = "energyBar", guardian = "rageBar", restoration = "formManaBar" }
local ownTargets = { balance = "astralPowerBar", feral = "energyBar", guardian = "rageBar", restoration = "manaBar" }

local formLines = {
	feral = { "ferociousBiteMinimum", "ferociousBiteMaximum", "shred", "rake", "rip", "maim" },
	guardian = { "ironfur", "frenziedRegeneration" },
	restoration = {},
}

local travelConditions = { "isDruidStagForm", "isDruidFlightForm", "isDruidSwiftFlightForm", "isDruidAquaticForm" }
local formConditions = {
	"isDruidHumanoidForm", "isDruidTravelFormAny", "isDruidStagForm", "isDruidFlightForm", "isDruidSwiftFlightForm", "isDruidAquaticForm",
	"isDruidCatForm", "isDruidBearForm", "isDruidMoonkinForm", "isDruidTreeOfLifeForm", "isDruidTreantForm",
}

---A specialization's settings as they were before the port wrote anything.
---@class TRB.Flavor.DruidPort.Source
---@field specName string
---@field raw table # A copy of the saved settings
---@field flags table<string, boolean> # The Use Global flags
---@field bar table # The resource bar's size after Use Global, as are the shared line settings below
---@field lineProperties table
---@field lineIcons table
---@field lineBehavior table
---@field lineColors table
---@field hasFeralLines boolean? # Whether its shared line settings are Feral's now
---@field copies table<string, string> # The keys of the bars it got from the other specializations' players, with those of the originals

---What a bar's visibility went by.
---@class TRB.Flavor.DruidPort.Visibility
---@field raw table # The saved entry
---@field isGlobal boolean # Whether Global Options' entry was used instead
---@field shown table # The entry that was used, with its preset
---@field shared table<string, boolean> # Its hide conditions, if they come from Global Options or a preset

---@param core table # Global Options
---@param piece table
---@param specName string
---@return TRB.Flavor.DruidPort.Source
local function ReadSource(core, piece, specName)
	local raw = TRB.Functions.Table:DeepCopy(piece) --[[@as table]]
	local flags = TRB.Functions.Table:ShallowCopy(core.global.druid[specName])
	local lines = flags.thresholdIcons and core.thresholds or raw.thresholds
	return {
		specName = specName,
		raw = raw,
		flags = flags,
		bar = flags.bar and core.bar or raw.bar,
		lineProperties = lines.properties,
		lineIcons = lines.icons,
		lineBehavior = (flags.thresholdBehavior and core.thresholds or raw.thresholds).behavior,
		lineColors = flags.thresholdColors and core.colors.threshold or raw.colors.threshold,
		copies = {},
	}
end

---The bars a player added on a specialization, by key. Those of a copy, and its guid, end in the name of the specialization it was made for.
---@param source TRB.Flavor.DruidPort.Source
---@return table<string, TRB.Classes.Settings.CustomBar>
local function GetAddedBars(source)
	local customBars, raw, specName, added = TRB.Functions.CustomBars, source.raw, source.specName, {}
	for _, bar in ipairs(customBars:GetOrdered(raw)) do
		local key = customBars:GetBarKey(bar.guid)
		if key:sub(-#specName) ~= specName and raw.bars[key] ~= nil and raw.displayBar[key] ~= nil then
			added[key] = bar
		end
	end
	return added
end

---@param core table
---@param source TRB.Flavor.DruidPort.Source
---@param key string # The bar's displayBar key
---@return TRB.Flavor.DruidPort.Visibility
local function ReadVisibility(core, source, key)
	local barVisibility = TRB.Functions.BarVisibility
	local displayBar = source.raw.displayBar
	local isGlobal = barVisibility:IsEntryGlobal(key, core.displayBar, displayBar, source.flags.displayBar, "druid", source.specName)
	local entry = isGlobal and barVisibility:GetGlobalEntry(key, core.displayBar) or displayBar[key]
	local isShared = isGlobal or barVisibility:GetPreset(entry.presetId) ~= nil
	return {
		raw = displayBar[key],
		isGlobal = isGlobal,
		shown = barVisibility:ComposeEntry(entry, displayBar[key]),
		shared = isShared and barVisibility:ComposeEntry(entry).hideConditions or {},
	}
end

---The conditions of the forms in which a specialization showed the resource of `source`.
---@param specName string
---@param source string
---@return string[]
local function GetConditions(specName, source)
	if source == "feral" then
		return { "isDruidCatForm" }
	elseif source == "guardian" then
		return { "isDruidBearForm" }
	elseif source == "balance" then
		return { "isDruidMoonkinForm" }
	end
	return { "isDruidHumanoidForm", "isDruidTravelFormAny", "isDruidTreeOfLifeForm", "isDruidTreantForm", specName ~= "balance" and "isDruidMoonkinForm" or nil }
end

---Whether nothing could show a bar: off, or on without any condition.
---@param entry table
---@return boolean
local function IsNeverShown(entry)
	if entry.neverShow or entry.alwaysShow or (entry.resourceConditionType or "none") ~= "none" or (entry.inactiveAlpha or 0) > 0 then
		return entry.neverShow == true
	end
	for _, isOn in pairs(entry.conditions or {}) do
		if isOn then
			return false
		end
	end
	return true
end

---Makes one entry of what a bar's visibility went by in each form: the first that shows it at all, hidden where another hides it.
---@param core table
---@param own TRB.Flavor.DruidPort.Source # The bar's specialization
---@param key string # The bar's displayBar key
---@param order string[] # The specializations of `sources`
---@param sources table<string, TRB.Flavor.DruidPort.Visibility|false> # false where the bar didn't show in a specialization's forms
---@return table? # nil when it showed in none
local function MergeByForm(core, own, key, order, sources)
	local base = nil
	for _, specName in ipairs(order) do
		local source = sources[specName]
		if source and (base == nil or (IsNeverShown(base.shown) and not IsNeverShown(source.shown))) then
			base = source
		end
	end
	if base == nil then
		return nil
	end

	local isHidden, isRuledOut = {}, {}
	for _, specName in ipairs(order) do
		local source = sources[specName]
		if not source or (IsNeverShown(source.shown) and not IsNeverShown(base.shown)) then
			for _, condition in ipairs(GetConditions(own.specName, specName)) do
				isHidden[condition], isRuledOut[condition] = true, true
			end
		else
			for _, condition in ipairs(GetConditions(own.specName, specName)) do
				isHidden[condition] = source.shown.hideConditions[condition] == true
			end
			for _, condition in ipairs(specName == "restoration" and travelConditions or {}) do
				isHidden[condition] = source.shown.hideConditions[condition] == true
			end
		end
	end

	-- The bar's own conditions only add to the shared ones, so it can't follow entries that hide it in a form it showed in.
	local canFollow = true
	for _, condition in ipairs(formConditions) do
		canFollow = canFollow and not (base.shared[condition] and isHidden[condition] == false)
	end

	local entry = TRB.Functions.Table:DeepCopy(canFollow and base.raw or base.shown) --[[@as table]]
	entry.hideConditions = entry.hideConditions or {}
	for _, condition in ipairs(formConditions) do
		local isShared = canFollow and base.shared[condition] == true and not isRuledOut[condition]
		entry.hideConditions[condition] = isHidden[condition] == true and not isShared
	end
	if not canFollow then
		entry.presetId, entry.useGlobal = nil, false
	elseif TRB.Functions.BarVisibility:IsEntryGlobal(key, core.displayBar, { [key] = entry }, own.flags.displayBar, "druid", own.specName) ~= base.isGlobal then
		entry.useGlobal = base.isGlobal
	end
	return entry
end

-- Bars that 12.1.7 didn't have or didn't show in Cat Form.
local barsNotInCatForm = { energy = true, rage = true, formMana = true, mana = true }

---Whether the specialization's own Never Show hid its Combo Points in Cat Form: on the screen, with no bar on them that could show.
---@param core table
---@param own TRB.Flavor.DruidPort.Source
---@param feral TRB.Flavor.DruidPort.Source
---@return boolean
local function AreComboPointsRuledOut(core, own, feral)
	local layout = {
		bar = feral.bar,
		comboPoints = feral.flags.comboPoints and core.comboPoints or feral.raw.comboPoints,
		healthBar = feral.flags.healthBar and core.healthBar or feral.raw.healthBar,
		bars = feral.raw.bars,
	}
	---@param key string?
	---@return string?
	local function GetHost(key)
		local anchor = key ~= nil and TRB.Functions.Bar:GetBarAnchor(layout, key) or nil
		return anchor ~= nil and anchor.barKey ~= "screen" and anchor.barKey or nil
	end

	if GetHost("secondary") ~= nil or not ReadVisibility(core, own, "secondary").shown.neverShow then
		return false
	end
	for key, entry in pairs(own.raw.displayBar) do
		if type(entry) == "table" and not barsNotInCatForm[key] and not ReadVisibility(core, own, key).shown.neverShow then
			local host = GetHost(key)
			for _ = 1, 20 do
				if host == "secondary" then
					return false
				end
				host = GetHost(host)
			end
		end
	end
	return true
end

---@param core table
---@param piece table
---@param own TRB.Flavor.DruidPort.Source
---@param sources table<string, TRB.Flavor.DruidPort.Source>
---@param others string[] # The other specializations whose resource its forms can show
---@param isSwitching boolean # The old "form switching" box
---@param showsComboPoints boolean # The old "show Combo Points in every form" box
local function PortVisibility(core, piece, own, sources, others, isSwitching, showsComboPoints)
	local displayBar, specName = piece.displayBar, own.specName
	if not isSwitching then
		---Turns a bar off and hides it in every form but those of one specialization.
		---@param entry table
		---@param owner string?
		local function TurnOff(entry, owner)
			entry.useGlobal, entry.neverShow = false, true
			for _, source in ipairs({ specName, unpack(others) }) do
				for _, condition in ipairs(source ~= owner and GetConditions(specName, source) or {}) do
					entry.hideConditions[condition] = true
				end
			end
		end
		for _, name in ipairs(others) do
			TurnOff(displayBar[formBars[name]])
		end
		if specName ~= "feral" and not showsComboPoints then
			-- Back on, they show in Cat Form, as they did with form switching on.
			TurnOff(displayBar.secondary, "feral")
		end
		return
	end

	---@param key string # The bar's displayBar key
	---@param first string # The specialization to start from
	---@param read fun(name: string): TRB.Flavor.DruidPort.Visibility|false
	local function Merge(key, first, read)
		local order, bySpec = { first }, {}
		for _, name in ipairs({ specName, unpack(others) }) do
			bySpec[name] = read(name)
			if name ~= first then
				order[#order + 1] = name
			end
		end
		displayBar[key] = MergeByForm(core, own, key, order, bySpec) or displayBar[key]
	end

	---@param key string # The bar's displayBar key
	---@param owner string # The only specialization whose forms showed it
	---@param ownerKey string # Its entry there
	local function MergeFrom(key, owner, ownerKey)
		Merge(key, owner, function(name)
			return name == owner and ReadVisibility(core, sources[owner], ownerKey)
		end)
	end

	MergeFrom("primary", specName, "primary")
	for _, name in ipairs(others) do
		MergeFrom(formBars[name], name, "primary")
	end
	if specName == "balance" then
		MergeFrom("mana", specName, "mana")
	end
	for key in pairs(own.raw.displayBar) do
		if TRB.Classes.BarTypeRegistry:IsUserBar(key) then
			MergeFrom(key, specName, key)
		end
	end
	for _, name in ipairs(others) do
		for key in pairs(GetAddedBars(sources[name])) do
			MergeFrom(key .. specName, name, key)
		end
	end
	Merge("health", specName, function(name)
		return ReadVisibility(core, sources[name], "health")
	end)

	local isRuledOut = specName ~= "feral" and AreComboPointsRuledOut(core, own, sources.feral)
	Merge("secondary", "feral", function(name)
		if name == "feral" then
			return not isRuledOut and ReadVisibility(core, sources.feral, "secondary")
		end
		return showsComboPoints and ReadVisibility(core, own, "secondary")
	end)
end

---@param a table
---@param b table
---@param keys string[]
---@return boolean
local function DiffersIn(a, b, keys)
	for _, key in ipairs(keys) do
		if a[key] ~= b[key] then
			return true
		end
	end
	return false
end

---Turns on a line's own icon or line settings with the shared ones they replace; ones already on only get what they left unset.
---@param values table
---@param shared table
---@param keys string[]
local function TurnOn(values, shared, keys)
	for _, key in ipairs(keys) do
		if not values.enabled or values[key] == nil then
			values[key] = shared[key]
		end
	end
	values.enabled = true
end

-- The Use Global flags of the shared line settings.
local lineFlags = { "thresholdIcons", "thresholdBehavior", "thresholdColors" }
local lineKeys = { "width", "overlapBorder" }
local iconKeys = { "width", "height", "xPos", "yPos", "relativeTo", "border", "desaturated", "showCooldown", "showCooldownText", "rechargeMode" }
local windowKeys = { "mode", "gcdsMax", "timeMax" }

---What a line of its own has to say to act like a shared Threshold Line Behavior for abilities without a valid target.
---@param behavior table
---@return string
local function GetNoTargetChoice(behavior)
	local shared = behavior.hideNoTarget
	return not shared.enabled and "show" or shared.outOfCombat and "hideAlways" or "hideCombat"
end

---The same for an ability out of range.
---@param shared table? # The shared out of range color
---@return string
local function GetOutOfRangeChoice(shared)
	if shared == nil or (shared.show and not shared.enabled) then
		return "off"
	end
	return shared.show and "override" or "hidden"
end

---Gives a copied line what it took from the shared line settings of its specialization, where the new owner's differ.
---@param entry table # The line's settings, already a copy
---@param theirs TRB.Flavor.DruidPort.Source # The specialization it comes from
---@param own TRB.Flavor.DruidPort.Source # The new owner
local function KeepSharedLook(entry, theirs, own)
	local colors = entry.colors or {}
	for _, key in ipairs({ "over", "under", "unusable", "outOfRange" }) do
		local line, shared, ownShared = colors[key], theirs.lineColors[key], own.lineColors[key]
		local followsShared = line == nil or line.mode == "shared" or (line.mode == nil and not line.enabled and line.show ~= false)
		if shared ~= nil then
			local mode, ownMode = "override", "override"
			if key == "unusable" then
				mode = shared.show and not shared.enabled and "hidden" or mode
				ownMode = ownShared ~= nil and ownShared.show and not ownShared.enabled and "hidden" or ownMode
			elseif key == "outOfRange" then
				mode, ownMode = GetOutOfRangeChoice(shared), GetOutOfRangeChoice(ownShared)
			end
			if followsShared and (mode ~= ownMode or (mode == "override" and (ownShared == nil or shared.color ~= ownShared.color))) then
				colors[key] = { mode = mode, color = shared.color }
				entry.colors = colors
			elseif not followsShared and mode ~= ownMode and (mode == "off" or (key == "unusable" and mode == "hidden")) then
				-- Turned off, the shared setting went before the line's own.
				line.mode = mode
			end
		end
	end

	local line = entry.line or {}
	if line.enabled or DiffersIn(theirs.lineProperties, own.lineProperties, lineKeys) then
		TurnOn(line, theirs.lineProperties, lineKeys)
		entry.line = line
	end

	local icon, isShown = entry.icon or {}, theirs.lineIcons.enabled == true
	if icon.enabled then
		TurnOn(icon, theirs.lineIcons, iconKeys)
	elseif icon.show ~= false and (isShown ~= (own.lineIcons.enabled == true) or (isShown and DiffersIn(theirs.lineIcons, own.lineIcons, iconKeys))) then
		TurnOn(icon, theirs.lineIcons, iconKeys)
		icon.show, entry.icon = isShown, icon
	end

	local behavior, shared, ownShared = entry.behavior or {}, theirs.lineBehavior, own.lineBehavior
	local isTracked = shared.trackCooldowns ~= false
	if (behavior.cooldownTracking or "shared") == "shared" and isTracked ~= (ownShared.trackCooldowns ~= false) then
		behavior.cooldownTracking, entry.behavior = isTracked and "on" or "off", behavior
	end
	local window, ownWindow = shared.hideOnCooldown, ownShared.hideOnCooldown
	local isGone = window.enabled == true
	if behavior.onCooldown == "hide" then
		behavior.onCooldownWindow = behavior.onCooldownWindow or TRB.Functions.Table:DeepCopy(window)
	elseif behavior.onCooldown ~= "show" and (isGone ~= (ownWindow.enabled == true) or (isGone and DiffersIn(window, ownWindow, windowKeys))) then
		behavior.onCooldown, entry.behavior = isGone and "hide" or "show", behavior
		behavior.onCooldownWindow = { mode = window.mode, gcdsMax = window.gcdsMax, timeMax = window.timeMax }
	end
	local noTarget = GetNoTargetChoice(shared)
	if (behavior.noTarget or "shared") == "shared" and noTarget ~= GetNoTargetChoice(ownShared) then
		behavior.noTarget, entry.behavior = noTarget, behavior
	end
end

---Whether one of the lines that a specialization's player added is on. Those go by its shared line settings.
---@param thresholds table
---@return boolean
local function HasCustomLines(thresholds)
	for guid, line in pairs(thresholds.customThresholds) do
		local entry = thresholds.thresholdDictionary[TRB.Functions.Settings:GetCustomThresholdDictionaryKey(line.guid or guid)]
		if entry ~= nil and entry.enabled then
			return true
		end
	end
	return false
end

---Gives Restoration the shared line settings its Cat Form went by, which are Feral's. It had no tab for its own.
---@param piece table
---@param own TRB.Flavor.DruidPort.Source
---@param feral TRB.Flavor.DruidPort.Source
local function PortLineSettings(piece, own, feral)
	local lines = TRB.Functions.Table:DeepCopy(feral.raw.thresholds) --[[@as table]]
	piece.thresholds.properties, piece.thresholds.icons, piece.thresholds.behavior = lines.properties, lines.icons, lines.behavior
	piece.colors.threshold = TRB.Functions.Table:DeepCopy(feral.raw.colors.threshold)
	own.lineProperties, own.lineIcons, own.lineBehavior, own.lineColors = feral.lineProperties, feral.lineIcons, feral.lineBehavior, feral.lineColors
	own.hasFeralLines = true
end

---@param piece table
---@param own TRB.Flavor.DruidPort.Source
---@param theirs TRB.Flavor.DruidPort.Source # The specialization whose resource the bar shows
---@param isSwitching boolean
local function PortFormBar(piece, own, theirs, isSwitching)
	local key, size, ownSize = formBars[theirs.specName], theirs.bar, own.bar
	local colors, text = theirs.raw.colors, piece.colors.text

	piece.bars[key] = piece.bars[key] or {}
	local bar = piece.bars[key]
	bar.inPlace = isSwitching
	bar.width, bar.height, bar.border, bar.fillDirection = size.width, size.height, size.border, size.fillDirection
	bar.anchor = {
		barKey = "primary",
		anchorPoint = "TOP",
		attachPoint = "BOTTOM",
		xOffset = 0,
		yOffset = 0,
		matchWidth = size.width == ownSize.width,
		matchHeight = size.height == ownSize.height and size.border == ownSize.border and size.fillDirection == ownSize.fillDirection,
	}
	TRB.Functions.Bar:DualWriteAnchorToLegacy(bar)
	-- The background is the one color that stayed the played specialization's.
	piece.colors.bars[key] = TRB.Functions.Table:DeepCopy({ bar = colors.bar.base, border = colors.bar.border, background = own.raw.colors.bar.background, endCap = colors.bar.endCap })

	if theirs.specName == "restoration" then
		if own.specName ~= "balance" then
			text.manaBar = TRB.Functions.Table:DeepCopy(colors.text.current)
		end
	else
		bar.maxResource, bar.overcap = TRB.Functions.Table:DeepCopy(theirs.raw.maxResource), TRB.Functions.Table:DeepCopy(theirs.raw.overcap)
		local overcap, overThreshold = key .. "Overcap", key .. "OverThreshold"
		text[key], text[overcap], text[overThreshold] = TRB.Functions.Table:DeepCopy(colors.text.current), TRB.Functions.Table:DeepCopy(colors.text.overcap), TRB.Functions.Table:DeepCopy(colors.text.overThreshold)
		text[overcap].enabled = isSwitching and colors.text.overcap.enabled
		text[overThreshold].enabled = false
	end

	-- A line's sound plays whether or not its bar shows, so they stay out while no form shows them.
	for _, line in ipairs(isSwitching and formLines[theirs.specName] or {}) do
		local entry = TRB.Functions.Table:DeepCopy(theirs.raw.thresholds.thresholdDictionary[line])
		-- Feral has a line for Energy under this key.
		if entry ~= nil and not (own.specName == "feral" and line == "frenziedRegeneration") then
			KeepSharedLook(entry, theirs, own)
			piece.thresholds.thresholdDictionary[line] = entry
		end
	end
end

---Copies the bars a player added on another specialization, which showed in that one's forms, with the texts on them.
---@param core table
---@param piece table
---@param own TRB.Flavor.DruidPort.Source # The new owner
---@param theirs TRB.Flavor.DruidPort.Source
local function PortAddedBars(core, piece, own, theirs)
	local customBars, settings, raw, specName = TRB.Functions.CustomBars, TRB.Functions.Settings, theirs.raw, own.specName
	local added, copies = GetAddedBars(theirs), {}
	local textures = settings:ResolveTextures(core.textures, raw.textures, theirs.flags.textures)
	for key, bar in pairs(added) do
		local newKey, copy = key .. specName, TRB.Functions.Table:DeepCopy(bar) --[[@as TRB.Classes.Settings.CustomBar]]
		copy.guid = bar.guid .. "-" .. specName
		piece.customBars = piece.customBars or {}
		piece.customBars.bars = piece.customBars.bars or {}
		piece.customBars.bars[copy.guid] = copy
		copies[#copies + 1], own.copies[newKey] = copy, key

		piece.bars[newKey] = TRB.Functions.Table:DeepCopy(raw.bars[key])
		local anchor = piece.bars[newKey].anchor
		if anchor ~= nil and added[anchor.barKey] ~= nil then
			anchor.barKey = anchor.barKey .. specName
		end
		piece.colors.bars[newKey] = TRB.Functions.Table:DeepCopy(raw.colors.bars[key])
		for i, textureKey in ipairs(settings:GetTextureKeysForBar(key).all) do
			local newTextureKey = settings:GetTextureKeysForBar(newKey).all[i]
			piece.textures[newTextureKey], piece.textures[newTextureKey .. "Name"] = textures[textureKey], textures[textureKey .. "Name"]
		end
	end

	for _, entry in ipairs(raw.displayText.barText) do
		local anchorName = entry.position ~= nil and entry.position.relativeToFrame or nil
		local key = TRB.Functions.BarText:GetAnchorBarKey(anchorName)
		if key ~= nil and added[key] ~= nil then
			local text = TRB.Functions.Table:DeepCopy(entry) --[[@as table]]
			text.guid, text.position.relativeToFrame = TRB.Functions.String:Guid(), anchorName .. specName
			table.insert(piece.displayText.barText, text)
		end
	end

	local owner, entry = TRB.Functions.Character:GetSpecRegistryEntry("druid_" .. theirs.specName), TRB.Functions.Character:GetSpecRegistryEntry("druid_" .. specName)
	for _, copy in ipairs(copies) do
		customBars:Rename(piece, entry.classId, entry.specId, copy, string.format("%s (%s)", copy.name, owner.localizedName))
	end
end

---Copies a specialization's Overcap rows for the bar that shows its resource on another one. Only the bar's own colors took them.
---@param shared table # The new owner's Color Indicators
---@param own TRB.Flavor.DruidPort.Source
---@param theirs TRB.Flavor.DruidPort.Source
local function PortOvercapRows(shared, own, theirs)
	local rowKey, target = formBars[theirs.specName] .. "Overcap", formTargets[theirs.specName]
	local rows, order, theirShared = shared.indicatorColors, shared.gradientOrder, theirs.raw.colors.shared
	-- An import can bring the old settings back on top of ported ones.
	for i = #order, 1, -1 do
		local key = order[i]
		if key == rowKey or (rows[key] ~= nil and rows[key].copyOf == rowKey) then
			table.remove(order, i)
			rows[key] = key == rowKey and rows[key] or nil
		end
	end

	for _, theirKey in ipairs(theirShared.gradientOrder) do
		local theirRow = theirShared.indicatorColors[theirKey]
		if theirKey == "borderOvercap" or (theirRow ~= nil and theirRow.copyOf == "borderOvercap") then
			local row, key = TRB.Functions.Table:DeepCopy(theirRow) --[[@as table]], rowKey
			local elements = row.targets[ownTargets[theirs.specName]] or {}
			row.targets = { [target] = { bar = elements.bar == true, border = elements.border == true, background = own.specName ~= "restoration" and elements.background == true } }
			if theirKey ~= "borderOvercap" then
				local number = 1
				while rows["copy_" .. number] ~= nil do
					number = number + 1
				end
				key, row.copyOf = "copy_" .. number, rowKey
			end
			rows[key] = row
			order[#order + 1] = key
		end
	end
	shared.removed = shared.removed or {}
	shared.removed[rowKey] = theirShared.removed ~= nil and theirShared.removed.borderOvercap or nil
end

---Points the Color Indicators at the bars of the other forms, where they colored the resource bar.
---@param shared table
---@param specName string
---@param others string[]
local function PortRows(shared, specName, others)
	for key, row in pairs(shared.indicatorColors) do
		local targets, builtIn = row.targets, row.copyOf or key
		if targets ~= nil and builtIn ~= "energyOvercap" and builtIn ~= "rageOvercap" then
			local isGradient = builtIn == "maxBite" or builtIn == "borderOvercap"
			-- Overcap was never met for another resource.
			local isMet = builtIn ~= "borderOvercap" or (row.modifiers ~= nil and row.modifiers.notActive == true)
			for _, name in ipairs(others) do
				local target = isMet and TRB.Functions.Table:DeepCopy(targets[ownTargets[specName]]) or nil
				if target ~= nil and (isGradient or specName == "feral" or specName == "restoration") then
					target.bar, target.border, target.background = false, false, false
				end
				targets[formTargets[name]] = target
			end

			-- These boxes did nothing, and would now.
			local mana, comboPoints, ironfur = targets.manaBar, targets.comboPoints, targets.ironfurBar
			if specName == "feral" or specName == "guardian" then
				targets.manaBar = nil
			elseif specName == "balance" and mana ~= nil then
				mana.bar, mana.border, mana.background = false, false, false
				mana.endCap = isGradient and mana.endCap
			end
			if isGradient and comboPoints ~= nil and specName ~= "feral" then
				comboPoints.bar, comboPoints.border, comboPoints.background = false, false, false
			end
			if isGradient and ironfur ~= nil then
				ironfur.bar, ironfur.border, ironfur.background = false, false, false
			end
		end
	end
end

---@param cue table
---@return boolean
local function IsComboPointCue(cue)
	return cue.kind == "counter" and cue.source == "comboPoints"
end

---Gives a specialization Feral's Combo Points, which it showed as its own.
---@param piece table
---@param own TRB.Flavor.DruidPort.Source
---@param feral TRB.Flavor.DruidPort.Source
local function PortComboPoints(piece, own, feral)
	local raw = feral.raw
	piece.comboPoints, piece.colors.comboPoints = TRB.Functions.Table:DeepCopy(raw.comboPoints), TRB.Functions.Table:DeepCopy(raw.colors.comboPoints)
	-- On a bar that Feral's player added they hang on its copy, or without one on what that bar hung on.
	local anchor = piece.comboPoints.anchor
	for _ = 1, 20 do
		local key = anchor.barKey
		if TRB.Classes.BarTypeRegistry:IsUserBar(key) and own.copies[key] == nil then
			local copyKey, host = key .. own.specName, TRB.Functions.Bar:GetBarAnchor(raw, key)
			anchor.barKey = own.copies[copyKey] ~= nil and copyKey or host ~= nil and host.barKey or "screen"
		end
	end

	for _, key in ipairs(TRB.Functions.Settings:GetTextureKeysForBar("secondary").all) do
		piece.textures[key], piece.textures[key .. "Name"] = raw.textures[key], raw.textures[key .. "Name"]
	end
	piece.textures.useGlobal = piece.textures.useGlobal or {}
	piece.textures.useGlobal.secondary = TRB.Functions.Settings:TextureFollowsGlobal(raw.textures, "secondary", feral.flags.textures)

	for id, cue in pairs(piece.audio) do
		if IsComboPointCue(cue) then
			piece.audio[id] = nil
		end
	end
	for id, cue in pairs(raw.audio) do
		if IsComboPointCue(cue) then
			piece.audio[id] = TRB.Functions.Table:DeepCopy(cue)
		end
	end
	piece.audioSeeded.comboPoints = true
end

---Gives a specialization some of Feral's Use Global boxes in every Global Options profile, by that profile's own:
---every character can use another one, and a specialization is ported only once.
---@param settings table
---@param specName string
---@param keys string[]
local function ShareFlags(settings, specName, keys)
	local live = settings.core.global.druid
	for _, key in ipairs(keys) do
		live[specName][key] = live.feral[key]
	end
	for _, profile in pairs(settings.profiles.list) do
		local flags = profile.core ~= nil and profile.core.global ~= nil and profile.core.global.druid or nil
		if flags ~= nil and flags.feral ~= nil and flags[specName] ~= nil then
			for _, key in ipairs(keys) do
				flags[specName][key] = flags.feral[key]
			end
		end
	end
end

---Gives copied bars the places that their originals have in Edit Mode, in every Global Options profile.
---@param settings table
---@param copies table<string, string>
local function ShareEditMode(settings, copies)
	local cores = { settings.core }
	for _, profile in pairs(settings.profiles.list) do
		cores[#cores + 1] = profile.core
	end
	for _, core in ipairs(cores) do
		for _, layout in pairs(core.editMode ~= nil and core.editMode.layouts or {}) do
			for newKey, key in pairs(layout.bars ~= nil and copies or {}) do
				layout.bars[newKey] = TRB.Functions.Table:DeepCopy(layout.bars[key])
			end
		end
	end
end

---Moves what hung on Combo Points to the bar they hang on, where it hung on a specialization that had none.
---@param piece table
local function SkipComboPoints(piece)
	local host = piece.comboPoints.anchor.barKey
	---@param bar table
	---@param key string?
	local function Move(bar, key)
		if bar.anchor ~= nil and bar.anchor.barKey == "secondary" then
			bar.anchor.barKey = host ~= key and host or "screen"
		end
	end
	Move(piece.bar, "primary")
	Move(piece.healthBar)
	for _, bar in pairs(piece.bars) do
		Move(bar)
	end
end

---Whether one of the texts a specialization shows has Mana in it.
---@param core table
---@param own TRB.Flavor.DruidPort.Source
---@return boolean
local function HasManaText(core, own)
	for _, entries in ipairs({ own.raw.displayText.barText, own.flags.globalBarText and core.displayText.barText or nil }) do
		for _, entry in ipairs(entries) do
			if entry.enabled and entry.text ~= nil and entry.text:find("$mana", 1, true) ~= nil then
				return true
			end
		end
	end
	return false
end

---@param core table
---@param piece table
---@param own TRB.Flavor.DruidPort.Source
---@param sources table<string, TRB.Flavor.DruidPort.Source>
local function PortSpec(core, piece, own, sources)
	local specName = own.specName
	local displayBar, shared = piece.displayBar, piece.colors.shared
	local isSwitching, showsComboPoints = displayBar.enableFormSwitching ~= false, displayBar.showComboPoints == true
	if specName == "restoration" and isSwitching and not HasCustomLines(own.raw.thresholds) then
		PortLineSettings(piece, own, sources.feral)
	end
	local others = {}
	for _, name in ipairs(formSpecs) do
		if name ~= specName then
			others[#others + 1] = name
			PortFormBar(piece, own, sources[name], isSwitching)
			if isSwitching then
				PortAddedBars(core, piece, own, sources[name])
			end
			if isSwitching and name ~= "restoration" then
				PortOvercapRows(shared, own, sources[name])
			end
		end
	end
	PortRows(shared, specName, others)
	-- $resource had Restoration's color for Mana as long as no text showed Mana by its own name.
	if specName == "balance" and isSwitching and not HasManaText(core, own) then
		piece.colors.text.manaBar = TRB.Functions.Table:DeepCopy(sources.restoration.raw.colors.text.current)
	end
	if specName ~= "feral" then
		PortComboPoints(piece, own, sources.feral)
		if not isSwitching and not showsComboPoints then
			SkipComboPoints(piece)
		end
	end
	PortVisibility(core, piece, own, sources, others, isSwitching, showsComboPoints)
	displayBar.enableFormSwitching, displayBar.showComboPoints = nil, nil
end

---Brings the Druid specializations that still have 12.1.7's form settings over to the bars of the forms, which takes those away.
---Only for a Druid: which profiles are shown together, and so which settings a form showed, depends on the character.
---@param settings table # The live settings
function TRB.Flavor.PortDruidForms(settings)
	-- Copies until all of it is done, so that an error leaves the settings as they were for the next login.
	---@type table<string, table>
	local core, waiting = settings.core, {}
	for specName in pairs(ownTargets) do
		if settings.druid[specName].displayBar.enableFormSwitching ~= nil then
			waiting[specName] = settings.druid[specName]
		end
	end
	if next(waiting) == nil then
		return
	end

	-- The profiles were merged over the order lists by index, and the order decides between rows.
	TRB.Functions.Settings:ReconcileAllSharedIndicators(settings)
	local barVisibility = TRB.Functions.BarVisibility
	for specName, piece in pairs(waiting) do
		piece = TRB.Functions.Table:DeepCopy(piece) --[[@as table]]
		waiting[specName] = piece
		-- An import can bring the old settings back on top of ported ones, whose copies of the other specializations' bars are made again.
		local entry = TRB.Functions.Character:GetSpecRegistryEntry("druid_" .. specName)
		for guid in pairs(TRB.Functions.CustomBars:GetBars(piece) or {}) do
			if guid:sub(-#specName) == specName then
				TRB.Functions.CustomBars:Delete(piece, entry.classId, entry.specId, guid)
			end
		end
		for key, entry in pairs(piece.displayBar) do
			if type(entry) == "table" and type(entry.hideConditions) == "table" then
				-- 12.1.7 didn't read a bar's own conditions while it followed Global Options or a preset, and had none for the last two.
				local isShared = barVisibility:IsEntryGlobal(key, core.displayBar, piece.displayBar, core.global.druid[specName].displayBar, "druid", specName)
					or barVisibility:GetPreset(entry.presetId) ~= nil
				for _, condition in ipairs(formConditions) do
					if entry.hideConditions[condition] and (isShared or condition == "isDruidTreeOfLifeForm" or condition == "isDruidTreantForm") then
						entry.hideConditions[condition] = false
					end
				end
			end
		end
	end

	-- All of them are read before the first is written, since each one takes over settings of the others.
	local sources = {}
	for specName in pairs(ownTargets) do
		sources[specName] = ReadSource(core, waiting[specName] or settings.druid[specName], specName)
	end
	for specName, piece in pairs(waiting) do
		PortSpec(core, piece, sources[specName], sources)
	end

	for specName, piece in pairs(waiting) do
		local live = wipe(settings.druid[specName])
		for key, value in pairs(piece) do
			live[key] = value
		end
		-- The login listed the Buff Alerts of the audio table that this one replaces.
		TRB.Functions.AudioCues:InvalidateCache(live)
		-- Some reloads skip writing the live settings to the profiles, and the next login would port again from what a reset or an import left.
		TRB.Functions.Profiles:WriteThrough("spec", "druid", specName)
		if specName ~= "feral" then
			ShareFlags(settings, specName, { "comboPoints" })
		end
		if sources[specName].hasFeralLines then
			ShareFlags(settings, specName, lineFlags)
		end
		ShareEditMode(settings, sources[specName].copies)
	end
end
