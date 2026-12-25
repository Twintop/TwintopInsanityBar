local _, TRB = ...
-- Inside the 20Hz tick these reuse player/pet curve results until the next power or health event (CurveMemo.lua).
local UnitPowerPercent = TRB.Functions.CurveMemo.UnitPowerPercent
TRB.Functions = TRB.Functions or {}
TRB.Functions.Color = {}

-- GetRGBAFromString memos, {r, g, b, a} by hex string, one per normalize flag so a lookup builds no key.
-- A hex string always maps to the same RGBA; ResetColorCaches() clears them to bound memory.
local rgbaCacheNormalized = {}
local rgbaCacheRaw = {}

-- The player's class never changes, so its color is resolved once and reused.
local playerClassColorHex = nil

---Converts a hexdecimal AARRGGBB string to separate numerical RGBA values, either out of 0-255 or 0.0 - 1.0
---@param s string # Hexdecimal string
---@param normalize boolean? # Should this be normalized to 0.0 - 1.0?
---@return number, number, number, number
function TRB.Functions.Color:GetRGBAFromString(s, normalize)
	if s ~= nil and #s == 8 then
		local rgbaCache = normalize and rgbaCacheNormalized or rgbaCacheRaw
		local cached = rgbaCache[s]
		if cached then
			return cached[1], cached[2], cached[3], cached[4]
		end
		-- Compute and cache
		local _a = TRB.Functions.Number:RoundTo(min(255, tonumber(string.sub(s, 1, 2), 16)), 0, floor, true)
		local _r = TRB.Functions.Number:RoundTo(min(255, tonumber(string.sub(s, 3, 4), 16)), 0, floor, true)
		local _g = TRB.Functions.Number:RoundTo(min(255, tonumber(string.sub(s, 5, 6), 16)), 0, floor, true)
		local _b = TRB.Functions.Number:RoundTo(min(255, tonumber(string.sub(s, 7, 8), 16)), 0, floor, true)
		if normalize then
			_r, _g, _b, _a = _r/255, _g/255, _b/255, _a/255
		end
		rgbaCache[s] = { _r, _g, _b, _a }
		return _r, _g, _b, _a
	end

	-- A malformed saved color draws near-transparent instead of erroring.
	if normalize then
		return 0, 1/255, 0, 1/255
	end
	return 0, 1, 0, 1
end

---Clears the RGBA parse memoization cache. Call from ResetColorCaches() to bound memory.
function TRB.Functions.Color:ClearRGBACache()
	wipe(rgbaCacheNormalized)
	wipe(rgbaCacheRaw)
end

---Converts normalized decimal RGBA values (0.0-1.0) to an AARRGGBB hexadecimal string
---@param r number? # Red channel value (0.0-1.0), nil treated as 0
---@param g number? # Green channel value (0.0-1.0), nil treated as 0
---@param b number? # Blue channel value (0.0-1.0), nil treated as 0
---@param a number? # Alpha channel value (0.0-1.0), nil treated as 0
---@return string # AARRGGBB hexadecimal color string
function TRB.Functions.Color:ConvertColorDecimalToHex(r, g, b, a)
	local _r, _g, _b, _a

	if r == 0 or r == nil then
		_r = "00"
	else
		_r = string.format("%x", math.floor(r * 255 + 0.5)) -- round-to-nearest; ceil overshoots on color picker's HSV round-trip error
		if string.len(_r) == 1 then
			_r = "0" .. _r
		end
	end

	if g == 0 or g == nil then
		_g = "00"
	else
		_g = string.format("%x", math.floor(g * 255 + 0.5))
		if string.len(_g) == 1 then
			_g = "0" .. _g
		end
	end

	if b == 0 or b == nil then
		_b = "00"
	else
		_b = string.format("%x", math.floor(b * 255 + 0.5))
		if string.len(_b) == 1 then
			_b = "0" .. _b
		end
	end

	if a == 0 or a == nil then
		_a = "00"
	else
		_a = string.format("%x", math.floor(a * 255 + 0.5))
		if string.len(_a) == 1 then
			_a = "0" .. _a
		end
	end

	return _a .. _r .. _g .. _b
end

---Returns the player's class color as an AARRGGBB hexadecimal string, or nil when the class token is unavailable.
---@return string? # AARRGGBB hexadecimal color string, or nil if the class color can't be resolved
function TRB.Functions.Color:GetPlayerClassColor()
	if playerClassColorHex ~= nil then
		return playerClassColorHex
	end

	local _, classFilename = UnitClass("player")
	if classFilename == nil then
		return nil
	end

	playerClassColorHex = select(4, GetClassColor(classFilename))
	return playerClassColorHex
end

-- Per health colors table, the curve last returned and the inputs it came from, so a repeat call builds no key.
local healthCurveRecords = setmetatable({}, { __mode = "k" })

---Records the curve GetHealthColorCurve returns for a colors table, along with the inputs that chose it.
---@return any # The curve, passed through
local function RecordHealthCurve(healthColors, curve, curves, highColor, highThreshold, lowColor, lowThreshold, medColor, medThreshold, curveType, classColor)
	local record = healthCurveRecords[healthColors]
	if record == nil then
		record = {}
		healthCurveRecords[healthColors] = record
	end
	record.curve, record.curves = curve, curves
	record.highColor, record.highThreshold = highColor, highThreshold
	record.lowColor, record.lowThreshold = lowColor, lowThreshold
	record.medColor, record.medThreshold = medColor, medThreshold
	record.curveType, record.classColor = curveType, classColor
	return curve
end

---Builds, or reuses, the Low, Medium, and High health color curve that UnitHealthPercent evaluates.
---Shared by the player and pet health bars, each cached under its own settings.
---@param healthColors table # The health bar's colors: type plus low, medium, and high color and threshold
---@return any # A ColorCurve
function TRB.Functions.Color:GetHealthColorCurve(healthColors)
	local highColor = (healthColors.high and healthColors.high.color) or ""
	local highThreshold = (healthColors.high and healthColors.high.threshold) or 0.7
	local lowColor = (healthColors.low and healthColors.low.color) or ""
	local lowThreshold = (healthColors.low and healthColors.low.threshold) or 0.0
	local medColor = (healthColors.medium and healthColors.medium.color) or ""
	local medThreshold = (healthColors.medium and healthColors.medium.threshold) or 0.3
	local curveTypeStr = healthColors.type or ""
	-- "classColor" paints a single flat color pulled from the player's class rather than the threshold colors
	local classColor = ""
	if curveTypeStr == "classColor" then
		classColor = self:GetPlayerClassColor() or ""
	end

	-- ResetColorCaches drops healthCurves, which also retires every record built against it.
	local record = healthCurveRecords[healthColors]
	if record ~= nil and record.curves ~= nil and record.curves == TRB.Data.cache.healthCurves
		and record.highColor == highColor and record.highThreshold == highThreshold
		and record.lowColor == lowColor and record.lowThreshold == lowThreshold
		and record.medColor == medColor and record.medThreshold == medThreshold
		and record.curveType == curveTypeStr and record.classColor == classColor then
		return record.curve
	end

	local cacheKey = highColor .. highThreshold .. lowColor .. lowThreshold .. medColor .. medThreshold .. curveTypeStr .. classColor

	local curves = TRB.Data.cache.healthCurves
	if curves == nil then
		curves = {}
		TRB.Data.cache.healthCurves = curves
	end
	if curves[cacheKey] ~= nil then
		return RecordHealthCurve(healthColors, curves[cacheKey], curves, highColor, highThreshold, lowColor, lowThreshold, medColor, medThreshold, curveTypeStr, classColor)
	end

	---@type integer?
	local curveType = Enum.LuaCurveType.Step

	local highR, highG, highB, highA = 0, 1, 0, 1
	if classColor ~= "" then
		-- Class color stands in for the high health color and takes the flat single-point path below
		highR, highG, highB, highA = self:GetRGBAFromString(classColor, true)
	elseif healthColors.high and healthColors.high.color then
		highR, highG, highB, highA = self:GetRGBAFromString(healthColors.high.color, true)
	end

	if healthColors.type == "linear" then
		curveType = Enum.LuaCurveType.Linear
	elseif healthColors.type == "step" then
		curveType = Enum.LuaCurveType.Step
	else
		curveType = nil
	end

	local curve = C_CurveUtil.CreateColorCurve()

	if curveType == nil then
		curve:SetType(Enum.LuaCurveType.Step)
		curve:AddPoint(0, CreateColor(highR, highG, highB, highA))
	else
		local lowR, lowG, lowB, lowA = 1, 0, 0, 1
		local mediumR, mediumG, mediumB, mediumA = 1, 1, 0, 1

		if healthColors.low and healthColors.low.color then
			lowR, lowG, lowB, lowA = self:GetRGBAFromString(healthColors.low.color, true)
		end
		if healthColors.medium and healthColors.medium.color then
			mediumR, mediumG, mediumB, mediumA = self:GetRGBAFromString(healthColors.medium.color, true)
		end

		local adjMedThreshold = medThreshold
		if adjMedThreshold >= highThreshold then
			adjMedThreshold = highThreshold - 0.000001
		end

		local adjLowThreshold = lowThreshold
		if adjLowThreshold >= adjMedThreshold then
			adjLowThreshold = adjMedThreshold - 0.000001
		end

		curve:SetType(curveType)
		curve:AddPoint(adjLowThreshold, CreateColor(lowR, lowG, lowB, lowA))
		curve:AddPoint(adjMedThreshold, CreateColor(mediumR, mediumG, mediumB, mediumA))
		curve:AddPoint(highThreshold, CreateColor(highR, highG, highB, highA))
	end

	curves[cacheKey] = curve
	return RecordHealthCurve(healthColors, curve, curves, highColor, highThreshold, lowColor, lowThreshold, medColor, medThreshold, curveTypeStr, classColor)
end

---Sets a frame's backdrop color, using a cache to skip redundant SetBackdropColor calls when the color hasn't changed
---@param frame table # The frame whose backdrop color to set
---@param key string? # Cache key for deduplication; if nil, always applies the color
---@param r number # Red channel value (0.0-1.0)
---@param g number # Green channel value (0.0-1.0)
---@param b number # Blue channel value (0.0-1.0)
---@param a number # Alpha channel value (0.0-1.0)
function TRB.Functions.Color:SetBackdropColor(frame, key, r, g, b, a)
	local changed = false
	
	if key == nil then
		changed = true
	else
		if TRB.Data.cache.colors.backdrop[key] == nil then
			TRB.Data.cache.colors.backdrop[key] = {
				r = r,
				g = g,
				b = b,
				a = a
			}
			changed = true
		elseif TRB.Data.cache.colors.backdrop[key].r ~= r or TRB.Data.cache.colors.backdrop[key].g ~= g or TRB.Data.cache.colors.backdrop[key].b ~= b or TRB.Data.cache.colors.backdrop[key].a ~= a then
			TRB.Data.cache.colors.backdrop[key].r = r
			TRB.Data.cache.colors.backdrop[key].g = g
			TRB.Data.cache.colors.backdrop[key].b = b
			TRB.Data.cache.colors.backdrop[key].a = a
			changed = true
		end
		TRB.Data.cache.colors.backdrop[key].source = nil
	end

	if changed then
		frame:SetBackdropColor(r, g, b, a)
	end
end

---Sets a frame's backdrop border color, using a cache to skip redundant SetBackdropBorderColor calls when the color hasn't changed
---@param frame table # The frame whose backdrop border color to set
---@param key string? # Cache key for deduplication; if nil, always applies the color
---@param r number # Red channel value (0.0-1.0)
---@param g number # Green channel value (0.0-1.0)
---@param b number # Blue channel value (0.0-1.0)
---@param a number # Alpha channel value (0.0-1.0)
function TRB.Functions.Color:SetBackdropBorderColor(frame, key, r, g, b, a)
	local changed = false
	
	if key == nil then
		changed = true
	else
		if TRB.Data.cache.colors.border[key] == nil then
			TRB.Data.cache.colors.border[key] = {
				r = r,
				g = g,
				b = b,
				a = a
			}
			changed = true
		elseif TRB.Data.cache.colors.border[key].r ~= r or TRB.Data.cache.colors.border[key].g ~= g or TRB.Data.cache.colors.border[key].b ~= b or TRB.Data.cache.colors.border[key].a ~= a then
			TRB.Data.cache.colors.border[key].r = r
			TRB.Data.cache.colors.border[key].g = g
			TRB.Data.cache.colors.border[key].b = b
			TRB.Data.cache.colors.border[key].a = a
			changed = true
		end
		TRB.Data.cache.colors.border[key].source = nil
	end

	if changed then
		frame:SetBackdropBorderColor(r, g, b, a)
	end
end

---Sets a frame's backdrop border color from an AARRGGBB hex string, parsing and applying it through the cached color setter
---@param frame table # The frame whose backdrop border color to set
---@param key string? # Cache key for deduplication; if nil, always applies the color
---@param rgbaString string # AARRGGBB hexadecimal color string
function TRB.Functions.Color:SetBackdropBorderColorFromRGBAString(frame, key, rgbaString)
	local cached = key ~= nil and TRB.Data.cache.colors.border[key] or nil
	if cached ~= nil and rgbaString ~= nil and cached.source == rgbaString then
		return
	end
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(rgbaString, true)
	TRB.Functions.Color:SetBackdropBorderColor(frame, key, r, g, b, a)
	if key ~= nil then
		TRB.Data.cache.colors.border[key].source = rgbaString
	end
end

-- Shield color sources -> the castbar colors-table key they pull from. Only the uninterruptible colors are
-- offered, since the shield only shows on uninterruptible casts and should read as part of that state.
local shieldColorSourceKeys = {
	uninterruptibleBar = "uninterruptible",
	uninterruptibleBorder = "uninterruptibleBorder",
}

---Resolves the uninterruptible shield's tint to an ARGB hex string from its color source, or nil when the
---source is "default" (leave the atlas untinted/gray). Every source is a plain hex string in the castbar
---colors table (or the shield's own customColor), so this is secret-safe on the target/focus bars too. The
---custom source keeps its own alpha; the uninterruptible-color sources return RGB only (their alpha is
---meaningless to the shield -- the opacity slider is the alpha). Shared by the player and target/focus paths.
---@param shield table # The uninterruptibleShield settings block
---@param colors table? # The castbar colors table (uninterruptible / uninterruptibleBorder)
---@return string? # ARGB hex tint, or nil for the untinted default
function TRB.Functions.Color:ResolveShieldColor(shield, colors)
	local source = shield and shield.colorSource or "default"
	if source == "custom" then
		return shield.customColor or "FFFFFFFF"
	end
	if source == "default" or colors == nil then
		return nil
	end
	local key = shieldColorSourceKeys[source]
	local entry = key and colors[key]
	return entry and entry.color or nil
end

---Sets a status bar frame's color, using a cache to skip redundant SetStatusBarColor calls when the color hasn't changed
---@param frame table # The status bar frame whose color to set
---@param key string? # Cache key for deduplication; if nil, always applies the color
---@param r number # Red channel value (0.0-1.0)
---@param g number # Green channel value (0.0-1.0)
---@param b number # Blue channel value (0.0-1.0)
---@param a number # Alpha channel value (0.0-1.0)
function TRB.Functions.Color:SetStatusBarColor(frame, key, r, g, b, a)
	local changed = false

	if key == nil then
		changed = true
	elseif not issecretvalue(r) then
		if TRB.Data.cache.colors.bar[key] == nil then
			TRB.Data.cache.colors.bar[key] = {
				r = r,
				g = g,
				b = b,
				a = a
			}
			changed = true
		elseif TRB.Data.cache.colors.bar[key].r ~= r or TRB.Data.cache.colors.bar[key].g ~= g or TRB.Data.cache.colors.bar[key].b ~= b or TRB.Data.cache.colors.bar[key].a ~= a then
			TRB.Data.cache.colors.bar[key].r = r
			TRB.Data.cache.colors.bar[key].g = g
			TRB.Data.cache.colors.bar[key].b = b
			TRB.Data.cache.colors.bar[key].a = a
			changed = true
		end
		TRB.Data.cache.colors.bar[key].source = nil
	else
		changed = true
		if TRB.Data.cache.colors.bar[key] ~= nil then
			TRB.Data.cache.colors.bar[key].source = nil
		end
	end
	
	if changed then
		frame:SetStatusBarColor(r, g, b, a)
	end
end

---Sets a status bar frame's color from an AARRGGBB hex string, parsing and applying it through the cached color setter
---@param frame table # The status bar frame whose color to set
---@param key string? # Cache key for deduplication; if nil, always applies the color
---@param rgbaString string # AARRGGBB hexadecimal color string
function TRB.Functions.Color:SetStatusBarColorFromRGBAString(frame, key, rgbaString)
	local cached = key ~= nil and TRB.Data.cache.colors.bar[key] or nil
	if cached ~= nil and rgbaString ~= nil and cached.source == rgbaString then
		return
	end
	local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(rgbaString, true)
	TRB.Functions.Color:SetStatusBarColor(frame, key, r, g, b, a)
	if key ~= nil then
		TRB.Data.cache.colors.bar[key].source = rgbaString
	end
end

---Sets a threshold frame's texture and optional icon border color from an AARRGGBB hex string, filtered by class/spec
---@param frame table # The threshold frame containing a .texture and optional .icon
---@param rgbaString string # AARRGGBB hexadecimal color string
---@param normalize boolean? # Whether to normalize values to 0.0-1.0
---@param classId number? # Optional class ID filter; if both classId and specId are nil, always applies
---@param specId number? # Optional spec ID filter; must match current character's spec if provided
function TRB.Functions.Color:SetThresholdColor(frame, rgbaString, normalize, classId, specId)
	if (classId == nil and specId == nil) or (classId == TRB.Data.character.classId and specId == TRB.Data.character.specId) then
		-- Create texture if it doesn't exist yet (can happen with dynamically created thresholds)
		if frame.texture == nil then
			frame.texture = frame:CreateTexture(nil, "OVERLAY")
			frame.texture:SetAllPoints(frame)
			frame.trbColorIcon = nil
		end
		-- Static colors are often re-applied every tick; skip the writes while nothing they cover changed.
		-- paintIcon is never nil, so a cleared trbColorIcon forces a write even for a nil color.
		local paintIcon = frame.icon ~= nil and frame.hasIcon == true
		if frame.trbColor == rgbaString and frame.trbColorNormalized == normalize and frame.trbColorIcon == paintIcon then
			return
		end
		frame.trbColor, frame.trbColorNormalized, frame.trbColorIcon = rgbaString, normalize, paintIcon
		frame.texture:SetColorTexture(TRB.Functions.Color:GetRGBAFromString(rgbaString, normalize))
		if paintIcon then
			local r, g, b, a = TRB.Functions.Color:GetRGBAFromString(rgbaString, normalize)
			frame.icon:SetBackdropBorderColor(r, g, b, a)
			-- Remember the applied border color so SetThresholdIcon can restore it after any
			-- SetBackdrop re-application (which resets the border) without needing to recompute it.
			-- Reuse the table to avoid per-tick GC churn on curve-colored thresholds.
			local bc = frame.icon.borderColorCache or {}
			bc[1], bc[2], bc[3], bc[4] = r, g, b, a
			frame.icon.borderColorCache = bc
		end
	end
end

-- Step ColorCurve cache (used for resource threshold color transitions)
TRB.Data.cache = TRB.Data.cache or {}
TRB.Data.cache.stepColorCurves = TRB.Data.cache.stepColorCurves or {}

-- A raw-input lookup in front of a string-keyed curve cache, stored inside that cache so every clear
-- or replacement of it drops this too. A miss falls back to the string key, so equal keys share a curve.
local FAST_CURVE_ROOT = {}
local FAST_CURVE_NIL = {}

---Returns the child under a raw key, creating it; a nil key uses its sentinel.
---@param node table
---@param key any
---@return table
local function FastCurveChild(node, key)
	if key == nil then
		key = FAST_CURVE_NIL
	end
	local child = node[key]
	if child == nil then
		child = {}
		node[key] = child
	end
	return child
end

---Returns the curve a cache holds for these raw inputs, or nil on a miss. Each call site leads with its own
---tag and always passes the same keys; unused trailing keys read as the nil sentinel, so paths never collide.
---@param cache table # The string-keyed curve cache this lookup fronts
---@return any?
function TRB.Functions.Color:GetFastCurve(cache, k1, k2, k3, k4, k5, k6)
	-- Reading a NaN key is a plain miss, so lookups need no NaN check.
	local node = cache[FAST_CURVE_ROOT]
	if node == nil then
		return nil
	end
	node = node[k1 == nil and FAST_CURVE_NIL or k1]
	if node == nil then
		return nil
	end
	node = node[k2 == nil and FAST_CURVE_NIL or k2]
	if node == nil then
		return nil
	end
	node = node[k3 == nil and FAST_CURVE_NIL or k3]
	if node == nil then
		return nil
	end
	node = node[k4 == nil and FAST_CURVE_NIL or k4]
	if node == nil then
		return nil
	end
	node = node[k5 == nil and FAST_CURVE_NIL or k5]
	if node == nil then
		return nil
	end
	return node[k6 == nil and FAST_CURVE_NIL or k6]
end

---Records a curve under these raw inputs in front of its string-keyed cache entry.
---@param cache table # The string-keyed curve cache this lookup fronts
---@param curve any
function TRB.Functions.Color:SetFastCurve(cache, curve, k1, k2, k3, k4, k5, k6)
	-- A NaN key can't index a table; that input set just keeps using the string key.
	if k1 ~= k1 or k2 ~= k2 or k3 ~= k3 or k4 ~= k4 or k5 ~= k5 or k6 ~= k6 then
		return
	end
	local node = cache[FAST_CURVE_ROOT]
	if node == nil then
		node = {}
		cache[FAST_CURVE_ROOT] = node
	end
	node = FastCurveChild(FastCurveChild(FastCurveChild(FastCurveChild(FastCurveChild(node, k1), k2), k3), k4), k5)
	node[k6 == nil and FAST_CURVE_NIL or k6] = curve
end

-- Threshold metadata for built ColorCurves, keyed weakly by the curve object. Lets an end cap
-- following "only non-default border colors" rebuild the same step curve based at its own color
-- (the curve's base IS the default border color, and evaluated results are secret).
local curveThresholdMeta = setmetatable({}, { __mode = "k" })

---Records the base color and above-zero step points of a built ColorCurve so a companion curve can be derived.
---@param curve any # The ColorCurve object
---@param baseColor string # The color the curve uses at/below 0 (the live border color it was built from)
---@param points { x: number, color: string }[] # Step points above 0, in ascending x order
function TRB.Functions.Color:SetCurveThresholdMeta(curve, baseColor, points)
	if curve == nil or points == nil then
		return
	end
	local key = ""
	for _, point in ipairs(points) do
		key = key .. "_" .. tostring(point.x) .. ":" .. tostring(point.color)
	end
	curveThresholdMeta[curve] = { baseColor = baseColor, key = key, points = points }
end

---Evaluates the end cap companion for a curve-driven border, preserving the plain-value
---"only non-default border colors" semantics against a secret resource: below the threshold the
---border shows the curve's base color, so the cap shows its own color when that base IS the bar's
---configured (default) border color, and follows the base when an indicator overrode it; at/above
---the threshold the cap follows the indicator color. Returns nil when the node's cap doesn't follow
---non-default border colors, or the border curve carries no threshold metadata.
---@param node TRB.Classes.BarNode?
---@param borderCurve any # The ColorCurve the border result was evaluated from
---@param powerType Enum.PowerType? # Power type to evaluate against (default: TRB.Data.resource)
---@return any? # Evaluated secret color result for the end cap, or nil
function TRB.Functions.Color:EvaluateEndCapCurve(node, borderCurve, powerType)
	local config = node ~= nil and node.endCapConfig or nil
	if config == nil or config.useBorderColor ~= true or config.useBorderColorExceptDefault ~= true then
		return nil
	end
	local meta = borderCurve ~= nil and curveThresholdMeta[borderCurve] or nil
	if meta == nil then
		return nil
	end
	local resource = powerType or TRB.Data.resource
	if resource == nil then
		return nil
	end

	-- The curve base only counts as "default" when it matches the bar's configured border color;
	-- anything else is an indicator override the cap must follow (same comparison the static
	-- SetBorderColor path makes).
	local capBaseColor = config.color
	if meta.baseColor ~= nil and meta.baseColor ~= config.defaultBorderColor then
		capBaseColor = meta.baseColor
	end

	local cache = TRB.Data.cache.stepColorCurves
	local curve = self:GetFastCurve(cache, "endCap", meta, capBaseColor)
	if curve ~= nil then
		return UnitPowerPercent("player", resource, true, curve)
	end
	local fullKey = "endCap_" .. tostring(capBaseColor) .. meta.key
	curve = cache[fullKey]
	if curve == nil then
		curve = C_CurveUtil.CreateColorCurve()
		curve:SetType(Enum.LuaCurveType.Step)
		local baseR, baseG, baseB, baseA = self:GetRGBAFromString(capBaseColor, true)
		curve:AddPoint(0, CreateColor(baseR, baseG, baseB, baseA))
		for _, point in ipairs(meta.points) do
			local r, g, b, a = self:GetRGBAFromString(point.color, true)
			curve:AddPoint(point.x, CreateColor(r, g, b, a))
		end
		cache[fullKey] = curve
	end
	self:SetFastCurve(cache, curve, "endCap", meta, capBaseColor)

	return UnitPowerPercent("player", resource, true, curve)
end

---Creates and caches a Step ColorCurve that transitions from belowColor to aboveColor at the given threshold
---@param cacheKey string # Unique key for caching (e.g., specName + color combination)
---@param belowColor string # ARGB hex color string for below threshold
---@param aboveColor string # ARGB hex color string for at/above threshold
---@param thresholdPercent number # The percentage (0-1) at which the color should change to aboveColor
---@return any # The cached ColorCurve
function TRB.Functions.Color:GetStepColorCurve(cacheKey, belowColor, aboveColor, thresholdPercent)
	-- Handle edge case: if threshold is not a finite positive number, return nil to skip curve evaluation
	if thresholdPercent == nil or thresholdPercent ~= thresholdPercent or thresholdPercent == math.huge or thresholdPercent == -math.huge then
		return nil
	end

	local cache = TRB.Data.cache.stepColorCurves
	local fastCurve = self:GetFastCurve(cache, "step", cacheKey, belowColor, aboveColor, thresholdPercent)
	if fastCurve ~= nil then
		return fastCurve
	end
	local fullKey = cacheKey .. "_" .. belowColor .. "_" .. aboveColor .. "_" .. tostring(thresholdPercent)
	
	if cache[fullKey] == nil then
		local curve = C_CurveUtil.CreateColorCurve()
		curve:SetType(Enum.LuaCurveType.Step)
		
		local belowR, belowG, belowB, belowA = TRB.Functions.Color:GetRGBAFromString(belowColor, true)
		local aboveR, aboveG, aboveB, aboveA = TRB.Functions.Color:GetRGBAFromString(aboveColor, true)
		
		local belowColorObj = CreateColor(belowR, belowG, belowB, belowA)
		local aboveColorObj = CreateColor(aboveR, aboveG, aboveB, aboveA)
		
		-- Step curve: color changes AT the threshold point
		-- Add point at 0 for below color, at threshold for above color
		-- Add point beyond 1.0 to handle values that exceed max resource
		curve:AddPoint(0, belowColorObj)
		curve:AddPoint(thresholdPercent, aboveColorObj)
		curve:AddPoint(2.0, aboveColorObj) -- Extend beyond 100% to handle overflow

		self:SetCurveThresholdMeta(curve, belowColor, { { x = thresholdPercent, color = aboveColor }, { x = 2.0, color = aboveColor } })
		cache[fullKey] = curve
	end
	
	self:SetFastCurve(cache, cache[fullKey], "step", cacheKey, belowColor, aboveColor, thresholdPercent)
	return cache[fullKey]
end

---The resource amount an overcap setting marks: the maximum plus its relative offset, or its fixed value.
---@param overcap table? # { mode, relative, fixed }; nil marks the maximum itself
---@param maxResource number
---@return number
function TRB.Functions.Color:GetOvercapThreshold(overcap, maxResource)
	if overcap == nil then
		return maxResource
	elseif overcap.mode == "relative" then
		return maxResource + (overcap.relative or 0)
	end
	return overcap.fixed or maxResource
end

-- Resource curves by below color, above color, then threshold, kept inside the curve cache so a clear drops them too.
local RESOURCE_CURVE_ROOT = {}

---Records a resource curve under its raw inputs, for BuildResourceThresholdCurve's per-tick lookup.
---@param cache table
---@param belowColor string
---@param aboveColor string
---@param thresholdPercent number
---@param curve table
local function StoreResourceCurve(cache, belowColor, aboveColor, thresholdPercent, curve)
	local byBelow = cache[RESOURCE_CURVE_ROOT]
	if byBelow == nil then
		byBelow = {}
		cache[RESOURCE_CURVE_ROOT] = byBelow
	end
	local byAbove = byBelow[belowColor]
	if byAbove == nil then
		byAbove = {}
		byBelow[belowColor] = byAbove
	end
	local byThreshold = byAbove[aboveColor]
	if byThreshold == nil then
		byThreshold = {}
		byAbove[aboveColor] = byThreshold
	end
	byThreshold[thresholdPercent] = curve
end

---Builds a resource threshold ColorCurve for use with UnitPowerPercent (e.g., overcap border/text color)
---@param specSettings table? The spec-specific settings table (e.g., specSettings.overcap)
---@param belowColor string The color hex string for below threshold (e.g., "FF00FF00")
---@param aboveColor string The color hex string for at/above threshold
---@param overcap table? A non-primary bar's own overcap settings, in place of specSettings.overcap
---@param maxResource number? That bar's unmodified maximum, in place of the primary resource's
---@return table? colorCurve A ColorCurve object ready for UnitPowerPercent
function TRB.Functions.Color:BuildResourceThresholdCurve(specSettings, belowColor, aboveColor, overcap, maxResource)
	if type(belowColor) == "table" then
		belowColor = belowColor.color
	end
	if type(aboveColor) == "table" then
		aboveColor = aboveColor.color
	end
	if type(belowColor) ~= "string" or type(aboveColor) ~= "string" then
		return nil
	end

	maxResource = maxResource or TRB.Data.character.maxResourceUnmodified or 100
	overcap = overcap or (specSettings and specSettings.overcap)
	local thresholdPercent = self:GetOvercapThreshold(overcap, maxResource) / maxResource

	-- Handle edge case: if threshold is not a finite positive number, return nil to skip curve evaluation
	if thresholdPercent ~= thresholdPercent or thresholdPercent == math.huge or thresholdPercent == -math.huge or maxResource <= 0 then
		return nil
	end

	-- Check cache first
	local cache = TRB.Data.cache.stepColorCurves
	local byBelow = cache[RESOURCE_CURVE_ROOT]
	local byAbove = byBelow and byBelow[belowColor]
	local byThreshold = byAbove and byAbove[aboveColor]
	local fastCurve = byThreshold and byThreshold[thresholdPercent]
	if fastCurve ~= nil then
		return fastCurve
	end
	local cacheKey = belowColor .. "_" .. aboveColor .. "_" .. tostring(thresholdPercent)

	if cache[cacheKey] then
		StoreResourceCurve(cache, belowColor, aboveColor, thresholdPercent, cache[cacheKey])
		return cache[cacheKey]
	end

	local belowR, belowG, belowB, belowA = TRB.Functions.Color:GetRGBAFromString(belowColor, true)
	local aboveR, aboveG, aboveB, aboveA = TRB.Functions.Color:GetRGBAFromString(aboveColor, true)

	local belowColorObj = CreateColor(belowR, belowG, belowB, belowA)
	local aboveColorObj = CreateColor(aboveR, aboveG, aboveB, aboveA)

	local colorCurve = C_CurveUtil.CreateColorCurve()
	colorCurve:SetType(Enum.LuaCurveType.Step)
	colorCurve:AddPoint(0, belowColorObj)
	colorCurve:AddPoint(thresholdPercent, aboveColorObj)

	self:SetCurveThresholdMeta(colorCurve, belowColor, { { x = thresholdPercent, color = aboveColor } })
	cache[cacheKey] = colorCurve
	StoreResourceCurve(cache, belowColor, aboveColor, thresholdPercent, colorCurve)
	return colorCurve
end

-- Threshold ColorCurve cache
TRB.Data.cache.thresholdCurves = TRB.Data.cache.thresholdCurves or {}

---Builds a threshold ColorCurve that transitions from underColor to overColor
---at the specified cost percentage. Used for multicast (2x/3x) and split-cost (min/max) thresholds.
---@param costMultiplier number # The cost multiplier (e.g., 2 for 2x cost, or primaryResourceTypeMod)
---@param baseCost number # The base (1x) cost of the spell
---@param underColor string # ARGB hex color for when player cannot afford
---@param overColor string # ARGB hex color for when player can afford
---@param maxResource number? # The evaluated resource's real maximum; defaults to the spec resource's
---@return LuaColorCurveObject? colorCurve # A ColorCurve object ready for use with UnitPowerPercent
function TRB.Functions.Color:BuildThresholdCurve(costMultiplier, baseCost, underColor, overColor, maxResource)
	local cache = TRB.Data.cache.thresholdCurves

	-- Use maxResourceUnmodified to match UnitPowerPercent's internal calculation
	maxResource = maxResource or TRB.Data.character.maxResourceUnmodified or 100
	
	-- Calculate the threshold percentage where the multicast becomes affordable
	local thresholdCost = baseCost * costMultiplier
	local thresholdPercent = thresholdCost / maxResource
	
	-- Handle edge case: if threshold is 0, negative, infinite, or NaN, or max is 0 or negative, return nil to skip curve evaluation
	if thresholdPercent <= 0 or maxResource <= 0 or thresholdPercent ~= thresholdPercent or thresholdPercent == math.huge then
		return nil
	end
	
	local fastCurve = self:GetFastCurve(cache, "threshold", costMultiplier, baseCost, maxResource, underColor, overColor)
	if fastCurve ~= nil then
		return fastCurve
	end
	local cacheKey = tostring(costMultiplier) .. "_" .. tostring(baseCost) .. "_" .. tostring(maxResource) .. "_" .. underColor .. "_" .. overColor
	
	if cache[cacheKey] then
		self:SetFastCurve(cache, cache[cacheKey], "threshold", costMultiplier, baseCost, maxResource, underColor, overColor)
		return cache[cacheKey]
	end
	
	local underR, underG, underB, underA = TRB.Functions.Color:GetRGBAFromString(underColor, true)
	local overR, overG, overB, overA = TRB.Functions.Color:GetRGBAFromString(overColor, true)
	
	local underColorObj = CreateColor(underR, underG, underB, underA)
	local overColorObj = CreateColor(overR, overG, overB, overA)
	
	local colorCurve = C_CurveUtil.CreateColorCurve()
	colorCurve:SetType(Enum.LuaCurveType.Step)
	colorCurve:AddPoint(0, underColorObj)
	colorCurve:AddPoint(thresholdPercent, overColorObj)
	
	cache[cacheKey] = colorCurve
	self:SetFastCurve(cache, colorCurve, "threshold", costMultiplier, baseCost, maxResource, underColor, overColor)
	return colorCurve
end

---Builds a step ColorCurve over a cooldown's remaining seconds, for a remaining time that is secret.
---@param seconds number # Remaining time at or under which the within color shows
---@param withinColor string # ARGB hex color at or under `seconds`
---@param beyondColor string # ARGB hex color past `seconds`
---@return LuaColorCurveObject colorCurve # A ColorCurve for DurationObject:EvaluateRemainingDuration
function TRB.Functions.Color:BuildRemainingTimeCurve(seconds, withinColor, beyondColor)
	local cache = TRB.Data.cache.thresholdCurves
	local fastCurve = self:GetFastCurve(cache, "remaining", seconds, withinColor, beyondColor)
	if fastCurve ~= nil then
		return fastCurve
	end
	local colorCurve = C_CurveUtil.CreateColorCurve()
	colorCurve:SetType(Enum.LuaCurveType.Step)
	colorCurve:AddPoint(0, CreateColor(self:GetRGBAFromString(withinColor, true)))
	-- Just past the limit, so a remaining time exactly at it still counts as within.
	colorCurve:AddPoint(seconds + 0.001, CreateColor(self:GetRGBAFromString(beyondColor, true)))
	self:SetFastCurve(cache, colorCurve, "remaining", seconds, withinColor, beyondColor)
	return colorCurve
end

---Builds a threshold ColorCurve for an explicit value on a known max range.
---@param value number # The threshold value
---@param maxResource number # The maximum resource value represented by the bar
---@param underColor string # ARGB hex color below the threshold
---@param overColor string # ARGB hex color at or above the threshold
---@return LuaColorCurveObject? colorCurve # A ColorCurve object ready for UnitPowerPercent
function TRB.Functions.Color:BuildThresholdValueCurve(value, maxResource, underColor, overColor)
	TRB.Data.cache.customThresholdCurves = TRB.Data.cache.customThresholdCurves or {}
	local cache = TRB.Data.cache.customThresholdCurves

	value = tonumber(value) or 0
	maxResource = tonumber(maxResource) or 0
	if value < 0 or maxResource <= 0 then
		return nil
	end

	local thresholdPercent = value / maxResource
	if thresholdPercent < 0 then
		thresholdPercent = 0
	elseif thresholdPercent > 1 then
		thresholdPercent = 1
	end

	local fastCurve = self:GetFastCurve(cache, "value", value, maxResource, underColor, overColor)
	if fastCurve ~= nil then
		return fastCurve
	end
	local cacheKey = tostring(value) .. "_" .. tostring(maxResource) .. "_" .. underColor .. "_" .. overColor
	if cache[cacheKey] then
		self:SetFastCurve(cache, cache[cacheKey], "value", value, maxResource, underColor, overColor)
		return cache[cacheKey]
	end

	local underR, underG, underB, underA = TRB.Functions.Color:GetRGBAFromString(underColor, true)
	local overR, overG, overB, overA = TRB.Functions.Color:GetRGBAFromString(overColor, true)

	local underColorObj = CreateColor(underR, underG, underB, underA)
	local overColorObj = CreateColor(overR, overG, overB, overA)

	local colorCurve = C_CurveUtil.CreateColorCurve()
	colorCurve:SetType(Enum.LuaCurveType.Step)
	if thresholdPercent <= 0 then
		-- A threshold of 0 means "any resource at or above 0 is over". Since the resource
		-- is always >= 0, the over color applies everywhere. Adding both points at the same
		-- position (0) produces a degenerate Step curve that resolves to "under", so add only
		-- the over point here.
		colorCurve:AddPoint(0, overColorObj)
	else
		colorCurve:AddPoint(0, underColorObj)
		colorCurve:AddPoint(thresholdPercent, overColorObj)
	end

	cache[cacheKey] = colorCurve
	self:SetFastCurve(cache, colorCurve, "value", value, maxResource, underColor, overColor)
	return colorCurve
end

---Evaluates a threshold curve using UnitPowerPercent and returns the color object
---Uses UnitPowerPercent to safely handle secret resource values
---@param colorCurve table # The ColorCurve to evaluate
---@param resourceType number # The Enum.PowerType for the resource (e.g., Enum.PowerType.Insanity)
---@return table|nil # The color object result from UnitPowerPercent, or nil if evaluation fails
function TRB.Functions.Color:EvaluateThresholdCurve(colorCurve, resourceType)
	-- Use UnitPowerPercent with the curve to safely evaluate against secret resource values
	-- Returns a color object that can be passed directly to SetColorTexture/GetRGBA
	return UnitPowerPercent("player", resourceType, true, colorCurve)
end

---Sets threshold color from a curve-evaluated color object
---This handles secret resource values
---@param frame table # The threshold frame
---@param colorResult table # The color object from UnitPowerPercent curve evaluation
---@param classId number|nil # Optional class ID filter
---@param specId number|nil # Optional spec ID filter  
function TRB.Functions.Color:SetThresholdColorFromCurve(frame, colorResult, classId, specId)
	if (classId == nil and specId == nil) or (classId == TRB.Data.character.classId and specId == TRB.Data.character.specId) then
		if colorResult == nil or type(colorResult.GetRGBA) ~= "function" then
			return
		end
		-- Create texture if it doesn't exist yet (can happen with dynamically created thresholds)
		if frame.texture == nil then
			frame.texture = frame:CreateTexture(nil, "OVERLAY")
			frame.texture:SetAllPoints(frame)
		end
		-- Pass the color directly to SetColorTexture via GetRGBA - WoW API handles secret values
		frame.texture:SetColorTexture(colorResult:GetRGBA())
		frame.trbColorIcon = nil
		if frame.icon ~= nil and frame.hasIcon == true then
			local r, g, b, a = colorResult:GetRGBA()
			frame.icon:SetBackdropBorderColor(r, g, b, a)
			-- Remember the applied border color so SetThresholdIcon can restore it after any
			-- SetBackdrop re-application (which resets the border) without needing to recompute it.
			-- Reuse the table to avoid per-tick GC churn on curve-colored thresholds.
			local bc = frame.icon.borderColorCache or {}
			bc[1], bc[2], bc[3], bc[4] = r, g, b, a
			frame.icon.borderColorCache = bc
			-- When the curve resolves to transparent (hidden mode), also hide the icon;
			-- when visible, ensure the icon alpha is restored.
			if a ~= nil then
				frame.icon:SetAlpha(a)
			end
		end
	end
end

---Builds a ColorCurve for icon vertex colors to mimic desaturation behavior
---Below threshold: gray (desaturated look), at/above threshold: white (full color)
---@param costMultiplier number # The multiplier for the spell cost (2 for 2x, 3 for 3x)
---@param baseCost number # The base cost of the spell (1x cost)
---@param maxResource number? # The evaluated resource's real maximum; defaults to the spec resource's
---@return LuaColorCurveObject? colorCurve # A ColorCurve for vertex colors
function TRB.Functions.Color:BuildIconVertexColorCurve(costMultiplier, baseCost, maxResource)
	local cache = TRB.Data.cache.iconVertexColorCurves
	if cache == nil then
		TRB.Data.cache.iconVertexColorCurves = {}
		cache = TRB.Data.cache.iconVertexColorCurves
	end

	maxResource = maxResource or TRB.Data.character.maxResourceUnmodified or 100
	local thresholdCost = baseCost * costMultiplier
	local thresholdPercent = thresholdCost / maxResource
	
	-- Handle edge case: if threshold is 0, negative, infinite, or NaN, or max is 0 or negative, return nil to skip curve evaluation
	if thresholdPercent <= 0 or maxResource <= 0 or thresholdPercent ~= thresholdPercent or thresholdPercent == math.huge then
		return nil
	end
	
	local fastCurve = self:GetFastCurve(cache, "vertex", costMultiplier, baseCost, maxResource)
	if fastCurve ~= nil then
		return fastCurve
	end
	local cacheKey = tostring(costMultiplier) .. "_" .. tostring(baseCost) .. "_" .. tostring(maxResource) .. "_vertex"
	
	if cache[cacheKey] then
		self:SetFastCurve(cache, cache[cacheKey], "vertex", costMultiplier, baseCost, maxResource)
		return cache[cacheKey]
	end
	
	-- Gray color for "desaturated" look (below threshold)
	local grayColor = CreateColor(0.5, 0.5, 0.5, 1)
	-- White color for full saturation (at/above threshold)
	local whiteColor = CreateColor(1, 1, 1, 1)
	
	local colorCurve = C_CurveUtil.CreateColorCurve()
	colorCurve:SetType(Enum.LuaCurveType.Step)
	colorCurve:AddPoint(0, grayColor)
	colorCurve:AddPoint(thresholdPercent, whiteColor)
	
	cache[cacheKey] = colorCurve
	self:SetFastCurve(cache, colorCurve, "vertex", costMultiplier, baseCost, maxResource)
	return colorCurve
end

---Sets icon vertex color from a curve-evaluated color object
---Used to mimic desaturation when threshold icons can't use SetDesaturated with secret values
---@param frame table # The threshold frame with an icon
---@param colorResult table # The color object from UnitPowerPercent curve evaluation
function TRB.Functions.Color:SetIconVertexColorFromCurve(frame, colorResult)
	if frame == nil or frame.icon == nil or frame.icon.texture == nil then
		return
	end
	if colorResult == nil or type(colorResult.GetRGBA) ~= "function" then
		return
	end
	local r, g, b, a = colorResult:GetRGBA()
	frame.icon.texture:SetVertexColor(r, g, b, a)
	-- Threshold.lua skips a white reset only while its record says the last write was white.
	frame.icon.texture.trbVertexWhite = false
end

---Applies a fill color to a BarNode, handling gradient entries automatically.
---If colorEntry is a string, applies as a flat color (backwards compat).
---If colorEntry is a table with gradientDirection ~= "disabled" and color2, applies as gradient.
---Otherwise applies colorEntry.color as a flat color.
---@param node TRB.Classes.BarNode # The BarNode to color
---@param colorEntry string|TRB.Classes.Settings.ColorGradientEntry # Color string or gradient entry table
function TRB.Functions.Color:ApplyFillColor(node, colorEntry)
	local entryType = type(colorEntry)
	if entryType == "string" then
		node:SetColor(colorEntry)
	elseif entryType == "table" then
		if colorEntry.gradientDirection and colorEntry.gradientDirection ~= "disabled" and colorEntry.color2 then
			node:SetColorGradient(colorEntry.color, colorEntry.color2, colorEntry.gradientDirection)
		else
			node:SetColor(colorEntry.color)
		end
	end
end

---Applies a fill color to a bare StatusBar, handling gradient entries the same way
---`ApplyFillColor` does for a BarNode. For fills that are not owned by a node.
---@param frame StatusBar # The StatusBar to color
---@param key string # Cache key, unique to this frame
---@param colorEntry string|TRB.Classes.Settings.ColorGradientEntry # Color string or gradient entry table
function TRB.Functions.Color:ApplyFillColorToStatusBar(frame, key, colorEntry)
	if frame == nil or colorEntry == nil then
		return
	end

	local colorString = colorEntry
	local color2String, direction
	if type(colorEntry) == "table" then
		colorString = colorEntry.color
		if colorEntry.gradientDirection and colorEntry.gradientDirection ~= "disabled" and colorEntry.color2 then
			color2String = colorEntry.color2
			direction = colorEntry.gradientDirection
		end
	end

	local texture = frame:GetStatusBarTexture()
	if color2String == nil then
		-- Neutralize any gradient left from a previous entry before the flat color goes on.
		if texture ~= nil and TRB.Data.cache.colors.gradient[key] ~= nil then
			local white = CreateColor(1, 1, 1, 1)
			texture:SetGradient("HORIZONTAL", white, white)
			TRB.Data.cache.colors.gradient[key] = nil
		end
		self:SetStatusBarColorFromRGBAString(frame, key, colorString)
		return
	end

	local cached = TRB.Data.cache.colors.gradient[key]
	if cached and cached.color1 == colorString and cached.color2 == color2String and cached.direction == direction then
		return
	end

	local r1, g1, b1, a1 = self:GetRGBAFromString(colorString, true)
	local r2, g2, b2, a2 = self:GetRGBAFromString(color2String, true)
	TRB.Data.cache.colors.bar[key] = nil
	frame:SetStatusBarColor(1, 1, 1, 1)

	if texture then
		local apiDirection = direction == "vertical" and "VERTICAL" or "HORIZONTAL"
		local minColor = CreateColor(r1, g1, b1, a1)
		local maxColor = CreateColor(r2, g2, b2, a2)
		-- VERTICAL: min=bottom, max=top. Swap so color1 lands at the top.
		if apiDirection == "VERTICAL" then
			minColor, maxColor = maxColor, minColor
		end
		texture:SetGradient(apiDirection, minColor, maxColor)
	end

	TRB.Data.cache.colors.gradient[key] = { color1 = colorString, color2 = color2String, direction = direction }
end

---Applies a fill color to an OverlaySlot's main overlay, handling gradient entries.
---@param slot TRB.Classes.OverlaySlot # The OverlaySlot to color
---@param colorEntry string|TRB.Classes.Settings.ColorEntry|TRB.Classes.Settings.ColorGradientEntry # Color string, or an entry whose gradient fields are optional
---@param overlayType string? # "appended", "inset", or nil for main overlay
function TRB.Functions.Color:ApplyOverlayFillColor(slot, colorEntry, overlayType)
	local colorString, color2String, direction
	if type(colorEntry) == "string" then
		colorString = colorEntry
	elseif type(colorEntry) == "table" then
		colorString = colorEntry.color
		if colorEntry.gradientDirection and colorEntry.gradientDirection ~= "disabled" and colorEntry.color2 then
			color2String = colorEntry.color2
			direction = colorEntry.gradientDirection
		end
	end

	if overlayType == "appended" then
		if color2String then
			slot:SetAppendedOverlayColorGradient(colorString, color2String, direction)
		else
			slot:SetAppendedOverlayColor(colorString)
		end
	elseif overlayType == "inset" then
		if color2String then
			slot:SetInsetOverlayColorGradient(colorString, color2String, direction)
		else
			slot:SetInsetOverlayColor(colorString)
		end
	else
		if color2String then
			slot:SetOverlayColorGradient(colorString, color2String, direction)
		else
			slot:SetOverlayColor(colorString)
		end
	end
end

---Applies a color entry to one range gate, storing it so RefreshAppearance can repaint on its own.
---@param slot TRB.Classes.OverlaySlot
---@param index integer # The range gate's index on the slot
---@param colorEntry string|TRB.Classes.Settings.ColorGradientEntry
function TRB.Functions.Color:ApplyRangeOverlayFillColor(slot, index, colorEntry)
	slot.rangeColors[index] = colorEntry

	local colorString, color2String, direction
	if type(colorEntry) == "string" then
		colorString = colorEntry
	elseif type(colorEntry) == "table" then
		colorString = colorEntry.color
		if colorEntry.gradientDirection and colorEntry.gradientDirection ~= "disabled" and colorEntry.color2 then
			color2String = colorEntry.color2
			direction = colorEntry.gradientDirection
		end
	end

	if color2String then
		slot:SetRangeOverlayColorGradient(index, colorString, color2String, direction)
	else
		slot:SetRangeOverlayColor(index, colorString)
	end
end

-- ============================================================================
-- Indicator color resolution
-- ============================================================================

--[[
	Indicators recolor bar elements while a condition holds (a buff is up, a proc is available, ...).
	Each spec evaluates its own conditions and owns its own bars, but the health bar and cast bar are
	shared by every spec and are rendered outside the spec update -- the cast bar runs its own OnUpdate
	loop and never sees the spec's conditionMap at all. So this resolves the shared bars alongside the
	spec's and parks the result in TRB.Data.resolvedIndicators for those render paths to read.
]]

-- Resolved colors for the two shared bars. Stamped with the composite key so a spec that never resolves
-- (Mage has no indicators; Warrior only gradient ones) can't read a previous spec's colors, and versioned
-- so the cast bar can tell when an indicator flipped mid-cast and its once-per-cast color/overlay setup
-- needs re-running.
TRB.Data.resolvedIndicators = {
	---@type string?
	compositeKey = nil,
	version = 0,
	-- Moves on every pass that resolves and on anything else that changes what a node should wear; Bar:PaintNode compares it.
	passVersion = 0,
	---@type table<string, string>
	healthBar = {},
	---@type table<string, string|table>
	castbar = {},
	-- Target/Focus cast bars: shared bars like the player castbar, resolved the same way. Only border,
	-- background, and endCap are targetable (the fill is secret-driven per cast state), so no fill entries.
	---@type table<string, string>
	targetCastbar = {},
	---@type table<string, string>
	focusCastbar = {},
	---@type table<string, string>
	petCastbar = {},
	-- Pet bars: shared like the cast bars, and resolved the same way. Pet Health takes border/background/
	-- endCap only (its fill is a health curve); Pet Resource adds the fill.
	---@type table<string, string|table>
	petHealthBar = {},
	---@type table<string, string|table>
	petPowerBar = {},
	-- The Totems bar: border, background, and endCap only; its fill is per totem.
	---@type table<string, string|table>
	totemsBar = {},
	-- The displayed spec's custom bars, by bar key: resolved like the shared bars, since no spec's color map names them.
	---@type table<string, table<string, string|table>>
	userBars = {},
	-- barKey -> element -> active gradient indicator; only the render path knows the curve's base color.
	---@type table<string, table<string, table>>
	gradients = {},
	-- Each resolved gradient indicator's built-in key, so its published step can be found.
	---@type table<table, string>
	gradientKeys = setmetatable({}, { __mode = "k" }),
	-- builtInKey -> where a gradient steps as a fraction of the resource, published by a spec whose gradient isn't
	-- measured at the overcap threshold; stamped with the compositeKey that published it.
	---@type table<string, number>
	gradientSteps = {},
	---@type string?
	gradientStepsKey = nil,
	-- The active spec's RAW settings. A gradient curve steps at the resource's overcap threshold, which lives
	-- on the settings root -- and the composed spec-cache settings the render paths carry don't include it.
	-- Parking it here is what lets the shared bars step at the same threshold the spec's own bars do.
	---@type table?
	specSettings = nil,
	-- barKey -> { glows, color }, resolved for every bar at once: glows land on nodes, not on a color map.
	---@type table<string, table>
	barGlows = {},
	-- barKey -> { count, [i] = { key, glows, indicator } }: every met gradient row picking a glow there, in list order.
	---@type table<string, table>
	gradientGlows = {},
	-- colors.text key -> the color the top met flat row targeting that text color gives it.
	---@type table<string, string>
	text = {}
}

-- A row's targets key for text colors, beside its bar keys; its elements are keys of the spec's colors.text.
TRB.Functions.Color.textTargetKey = "text"
local TEXT_TARGET_KEY = TRB.Functions.Color.textTargetKey

-- Fill elements take the whole indicator entry (so ApplyFillColor can honor color2/gradientDirection);
-- every other element only needs the flat color string.
local fillElements = {
	bar = true,
	channel = true
}

-- Target keys that aren't a colorable element: the Border Glow selection, and the pre-multiselect single
-- glow id an early build wrote. Both are truthy, so the color pass has to skip them by name.
local nonColorElements = {
	glow = true,
	glows = true
}

-- Cast bar elements, in a fixed order so the change check below can compare without allocating.
local castbarElements = { "bar", "channel", "border", "background", "tick", "endCap" }
local previousCastbar = {}
local previousPetCastbar = {}

---Writes each custom indicator's condition, and each built-in copy's built-in condition, into a condition
---map. IsIndicatorPassCurrent does this itself; a spec walking nodeOrder against a map of its own calls it first.
---@param sharedColors table? # spec.colors.shared
---@param conditionMap table<string, boolean?> # Already holding the spec's built-in conditions
function TRB.Functions.Color:ApplyCustomIndicatorConditions(sharedColors, conditionMap)
	local indicatorColors = sharedColors and sharedColors.indicatorColors
	local nodeOrder = sharedColors and sharedColors.nodeOrder
	if indicatorColors == nil or nodeOrder == nil then
		return
	end

	local cdm = TRB.Functions.CooldownManager
	local threshold = TRB.Functions.Threshold
	local thresholdSource = threshold.CONDITION_SOURCE
	local aura = TRB.Functions.Aura
	local auraSource = aura.CONDITION_SOURCE
	for i = 1, #nodeOrder do
		local key = nodeOrder[i]
		local indicator = indicatorColors[key]
		local copyOf = indicator and indicator.copyOf
		local conditions = indicator and indicator.custom and indicator.custom.conditions
		if copyOf ~= nil then
			conditionMap[key] = conditionMap[copyOf]
		elseif conditions ~= nil then
			-- nil while a condition can't be read and none is unmet, so Not Active can keep an unknown row off.
			---@type boolean?
			local met = #conditions > 0
			for c = 1, #conditions do
				local condition = conditions[c]
				local conditionMet
				if condition.source == thresholdSource then
					conditionMet = threshold:ReadCondition(condition)
				elseif condition.source == auraSource then
					conditionMet = aura:ReadCondition(condition)
				else
					conditionMet = cdm:ReadCondition(condition)
				end
				if conditionMet == false then
					met = false
					break
				elseif conditionMet == nil then
					met = nil
				end
			end
			conditionMap[key] = met
		end
	end
end

---A Color Indicator row's modifiers, saved as `indicatorColors[key].modifiers`.
---@class TRB.IndicatorModifiers
---@field notActive boolean? # The row is on while its condition is not met
---@field onlyInCombat boolean? # The row is on only while the player is in combat

---Whether a flat row is on right now: its condition, flipped by Not Active and gated by Only In Combat. An unreadable
---custom source or an unavailable built-in (and its copies) stays off; a built-in left unset counts as not met.
---@param conditionMap table<string, boolean?>
---@param key string
---@param indicator table # An indicatorColors entry; `modifiers` is a TRB.IndicatorModifiers
---@param unavailable table<string, boolean>? # Built-in keys whose spell isn't learned
---@return boolean?
local function IsIndicatorMet(conditionMap, key, indicator, unavailable)
	if unavailable ~= nil and unavailable[indicator.copyOf or key] then
		return false
	end
	local met = conditionMap[key]
	local modifiers = indicator.modifiers
	if modifiers ~= nil then
		if modifiers.onlyInCombat and not TRB.Data.character.inCombat then
			return false
		end
		if modifiers.notActive then
			return not met and (met ~= nil or indicator.custom == nil)
		end
	end
	return met
end

-- Bumped on every spellbook change, so indicator gates read the spellbook again only then.
local spellbookGeneration = 0
local spellbookFrame = CreateFrame("Frame")
spellbookFrame:RegisterEvent("SPELLS_CHANGED")
spellbookFrame:SetScript("OnEvent", function()
	spellbookGeneration = spellbookGeneration + 1
end)

---What a spec's indicator gates were last resolved against, and the result.
---@class TRB.IndicatorGateState
---@field unavailable table<string, boolean> # Built-in keys whose spell isn't learned, and the spec's own marks
---@field gated table<string, boolean> # The gates' result alone, which a mark never clears
---@field gates table? # The gates the set was built from
---@field spells table?
---@field talentTable table? # The talents object's table at build time; GetTalents replaces it on every refresh
---@field generation integer?

---A new, empty gate state for a spec to keep.
---@return TRB.IndicatorGateState
function TRB.Functions.Color:NewIndicatorGateState()
	return { unavailable = {}, gated = {} }
end

---Whether a gate's spell is learned: its talent for a talent, the spellbook for anything else.
---@param spell TRB.Classes.SpellBase?
---@param talents TRB.Classes.Talents
---@return boolean
local function IsGateSpellLearned(spell, talents)
	if spell == nil then
		return false
	elseif spell.isTalent or spell.talentId ~= nil or spell.isPvp then
		return talents:IsTalentActive(spell)
	end
	return spell:IsKnown()
end

---The built-in indicators whose spell isn't learned, for an indicator pass. Rebuilt only when the talents, the
---spellbook, the spell set, or the gates change.
---@param state TRB.IndicatorGateState
---@param gates table<string, string|string[]|false> # Built-in key -> the `spells` key it can't be met without, a list of which any one will do, or false for never
---@param spells table
---@param talents TRB.Classes.Talents?
---@return table<string, boolean>
function TRB.Functions.Color:GetUnavailableIndicators(state, gates, spells, talents)
	local unavailable = state.unavailable
	local gated = state.gated
	if talents == nil or spells == nil then
		wipe(unavailable)
		wipe(gated)
		state.gates = nil
		return unavailable
	end
	if state.gates == gates and state.spells == spells and state.talentTable == talents.talents and state.generation == spellbookGeneration then
		return unavailable
	end
	wipe(unavailable)
	wipe(gated)
	for key, gate in pairs(gates) do
		local learned
		if gate == false then
			learned = false
		elseif type(gate) == "table" then
			learned = false
			for i = 1, #gate do
				learned = learned or IsGateSpellLearned(spells[gate[i]], talents)
			end
		else
			learned = IsGateSpellLearned(spells[gate], talents)
		end
		if not learned then
			unavailable[key] = true
			gated[key] = true
		end
	end
	state.gates, state.spells, state.talentTable, state.generation = gates, spells, talents.talents, spellbookGeneration
	return unavailable
end

---Marks a built-in unavailable, or available again, for a dependency the gates can't see, such as a set bonus or the
---Cooldown Manager tracking its buff. Call it after GetUnavailableIndicators each tick; it never clears a gate's mark.
---@param state TRB.IndicatorGateState
---@param key string
---@param isUnavailable boolean
function TRB.Functions.Color:MarkIndicatorUnavailable(state, key, isUnavailable)
	state.unavailable[key] = (isUnavailable or state.gated[key]) or nil
end

---Whether a gradient row's curve applies right now: its built-in's condition, gated by Only In Combat. A gradient
---offers no Not Active, which would only invert its gate.
---@param conditionMap table<string, boolean?>
---@param builtInKey string
---@param indicator table # An indicatorColors entry; `modifiers` is a TRB.IndicatorModifiers
---@return boolean?
local function IsGradientMet(conditionMap, builtInKey, indicator)
	local modifiers = indicator.modifiers
	if modifiers ~= nil and modifiers.onlyInCombat and not TRB.Data.character.inCombat then
		return false
	end
	return conditionMap[builtInKey]
end

---Whether a flat row is on right now, for a spec walking nodeOrder against its own condition map.
---@param conditionMap table<string, boolean?> # After ApplyCustomIndicatorConditions
---@param key string
---@param indicator table
---@param unavailable table<string, boolean>? # Built-in keys whose spell isn't learned
---@return boolean?
function TRB.Functions.Color:IsIndicatorMet(conditionMap, key, indicator, unavailable)
	return IsIndicatorMet(conditionMap, key, indicator, unavailable)
end

-- Shared bars whose resolved colors live in TRB.Data.resolvedIndicators under their own bar key.
local sharedIndicatorBars = {
	healthBar = true, castbar = true, targetCastbar = true, focusCastbar = true,
	petCastbar = true, petHealthBar = true, petPowerBar = true, totemsBar = true,
}

-- The Timer Bars are shared too, each resolved under its own bar key.
local timerBarKeys = TRB.Classes.BarTypeRegistry.otherBarKeys
for _, timerBarKey in ipairs(timerBarKeys) do
	TRB.Data.resolvedIndicators[timerBarKey] = {}
	sharedIndicatorBars[timerBarKey] = true
end

-- Only ResolveIndicatorPass writes these resolved tables, so a pass that wrote none leaves nothing to wipe.
local sharedBarsWritten = true
local userBarsWritten = true
local gradientsWritten = true
local glowsWritten = true
local gradientGlowsWritten = true
local textWritten = true
-- The text colors the last pass resolved, to tell when bar text needs repainting.
local previousText = {}
local previousTextWritten = false
-- Whether the last pass had a met gradient row on a text color, which bar text repaints for on every pass.
local textGradientActive = false
-- colors.text key -> the key it took over from, or itself -> { paint, flat, gradient }: what GetResolvedTextColor last
-- returned under a gradient row, for the overcap curve that has to rebuild it with a third color.
local textPaints = {}
-- The gradient row on each text color in the last pass, to tell when the set changes.
local previousTextGradients = {}

-- What the last resolved pass read; while it holds, the colors that pass left still stand.
local passRecord = {
	valid = false,
	-- The settings edit epoch it was made in; rows are edited in place.
	---@type integer?
	epoch = nil,
	-- The lengths of gradientOrder and nodeOrder.
	gradientCount = 0, flatCount = 0,
	-- The rows of each list that can be on at all, read once per list or settings change, and whether each was on.
	gradientRowKeys = {}, gradientBuiltIns = {}, gradientRows = {}, gradientOn = {}, gradientRowCount = 0,
	flatKeys = {}, flatBuiltIns = {}, flatRows = {}, flatOn = {}, flatRowCount = 0,
	-- Whether a flat row is a copy or has conditions of its own, which are written into the condition map first.
	derived = false,
	-- barKey, element, value triples written into the caller's color map, in order, for ApplyIndicatorColors to write again.
	writes = {}, writeCount = 0,
	-- barKey, element pairs flagged in the caller's overrides.
	flags = {}, flagCount = 0,
	-- barKey, whether the caller's color map held it (nil when no row asked), whether its overrides did.
	callerKeys = {}, callerKeyCount = 0,
}
local passCallerKeysSeen = {}

---Reads which rows of a spec's two lists can be on at all, for every pass until a list or a setting changes.
---@param record table # passRecord, holding this pass's list lengths
---@param indicatorColors table?
---@param nodeOrder string[]?
---@param gradientOrder string[]?
local function BuildPassRows(record, indicatorColors, nodeOrder, gradientOrder)
	-- A count above zero means the tables it came from exist.
	---@cast indicatorColors table
	---@cast nodeOrder table
	---@cast gradientOrder table
	local count = 0
	for i = 1, record.gradientCount do
		local key = gradientOrder[i]
		local indicator = indicatorColors[key]
		if indicator and indicator.enabled and indicator.isGradient and indicator.targets then
			count = count + 1
			record.gradientRowKeys[count], record.gradientBuiltIns[count], record.gradientRows[count] = key, indicator.copyOf or key, indicator
		end
	end
	record.gradientRowCount = count
	count = 0
	local derived = false
	for i = 1, record.flatCount do
		local key = nodeOrder[i]
		local indicator = indicatorColors[key]
		if indicator then
			derived = derived or indicator.copyOf ~= nil or (indicator.custom and indicator.custom.conditions) ~= nil
			if indicator.enabled and indicator.targets then
				count = count + 1
				record.flatKeys[count], record.flatBuiltIns[count], record.flatRows[count] = key, indicator.copyOf or key, indicator
			end
		end
	end
	record.flatRowCount = count
	record.derived = derived
end

---Whether the last indicator pass still stands: no row turned on or off, and nothing it read changed. When it doesn't, seed
---the color map and overrides again and call ResolveIndicatorPass. Both tables keep what that pass left in them until the
---next one, so a seed may only read settings, and nothing else may write to them.
---@param sharedColors table? # spec.colors.shared -- indicatorColors + nodeOrder
---@param conditionMap table<string, boolean> # Indicator key -> whether its condition is met right now; custom indicator keys are written into it
---@param barColorMap table<string, table>? # The map ResolveIndicatorPass is called with
---@param overrides table<string, table<string, boolean>>? # The overrides ResolveIndicatorPass is called with
---@param unavailable table<string, boolean>? # Optional: built-in keys whose spell isn't learned; they and their copies stay off, Not Active included
---@return boolean
function TRB.Functions.Color:IsIndicatorPassCurrent(sharedColors, conditionMap, barColorMap, overrides, unavailable)
	local character = TRB.Data.character
	local classSettings = TRB.Data.settings[character.className]
	local specSettings = classSettings and classSettings[character.specName] or nil

	local indicatorColors = sharedColors and sharedColors.indicatorColors
	local nodeOrder = sharedColors and sharedColors.nodeOrder
	local gradientOrder = sharedColors and sharedColors.gradientOrder

	-- Which rows are on decides everything a pass resolves, so one where none flipped has nothing to resolve.
	local record = passRecord
	local editEpoch = TRB.Data.editEpoch or TRB.Functions.Settings:GetEditEpoch()
	local unchanged = record.valid and record.epoch == editEpoch and record.indicatorColors == indicatorColors and record.nodeOrder == nodeOrder
		and record.gradientOrder == gradientOrder and record.barColorMap == barColorMap and record.overrides == overrides
		and record.compositeKey == character.compositeKey and record.specSettings == specSettings
	local gradientCount = (indicatorColors and gradientOrder) and #gradientOrder or 0
	local flatCount = (indicatorColors and nodeOrder) and #nodeOrder or 0
	if record.gradientCount ~= gradientCount or record.flatCount ~= flatCount then
		record.gradientCount, record.flatCount = gradientCount, flatCount
		unchanged = false
	end
	if not unchanged then
		-- Invalid until the resolve ends, so an error before then has the next pass read and seed everything again.
		record.valid = false
		BuildPassRows(record, indicatorColors, nodeOrder, gradientOrder)
	end
	if record.derived then
		self:ApplyCustomIndicatorConditions(sharedColors, conditionMap)
	end
	local gradientBuiltIns, gradientRows, gradientOn = record.gradientBuiltIns, record.gradientRows, record.gradientOn
	for i = 1, record.gradientRowCount do
		local on = IsGradientMet(conditionMap, gradientBuiltIns[i], gradientRows[i]) and true or false
		if gradientOn[i] ~= on then
			gradientOn[i] = on
			unchanged = false
		end
	end
	local flatKeys, flatBuiltIns, flatRows, flatOn = record.flatKeys, record.flatBuiltIns, record.flatRows, record.flatOn
	for i = 1, record.flatRowCount do
		local on = false
		if unavailable == nil or not unavailable[flatBuiltIns[i]] then
			-- A row with no modifiers is its condition alone.
			if flatRows[i].modifiers == nil then
				on = conditionMap[flatKeys[i]] and true or false
			else
				on = IsIndicatorMet(conditionMap, flatKeys[i], flatRows[i], unavailable) and true or false
			end
		end
		if flatOn[i] ~= on then
			flatOn[i] = on
			unchanged = false
		end
	end
	if not unchanged then
		record.valid = false
		record.epoch = editEpoch
	elseif textGradientActive then
		-- A gradient's text color follows the resource, so bar text repaints on every pass while one is met.
		TRB.Functions.BarText:MarkLookupDirty()
	end
	return unchanged
end

---Resolves the rows IsIndicatorPassCurrent just read. Writes a spec's own bars into barColorMap in place and parks the shared
---ones (health, cast, timer, pet, and custom) in TRB.Data.resolvedIndicators; earlier nodeOrder entries win.
---@param sharedColors table? # spec.colors.shared -- indicatorColors + nodeOrder
---@param barColorMap table<string, table>? # barKey -> { bar =, border =, background = }, just seeded with the spec's unindicated colors; nil when the spec colors its own bars
---@param overrides table<string, table<string, boolean>>? # Optional: for each barKey the caller seeds here, records which elements an indicator claimed (specs that render an element differently once an indicator owns it)
function TRB.Functions.Color:ResolveIndicatorPass(sharedColors, barColorMap, overrides)
	local resolved = TRB.Data.resolvedIndicators
	local character = TRB.Data.character
	local classSettings = TRB.Data.settings[character.className]
	local specSettings = classSettings and classSettings[character.specName] or nil

	local record = passRecord
	local gradientBuiltIns, gradientRows, gradientOn = record.gradientBuiltIns, record.gradientRows, record.gradientOn
	local flatRows, flatOn = record.flatRows, record.flatOn
	record.valid = false
	resolved.passVersion = resolved.passVersion + 1
	record.indicatorColors = sharedColors and sharedColors.indicatorColors
	record.nodeOrder = sharedColors and sharedColors.nodeOrder
	record.gradientOrder = sharedColors and sharedColors.gradientOrder
	record.barColorMap, record.overrides = barColorMap, overrides
	record.compositeKey, record.specSettings = character.compositeKey, specSettings
	local writes, writeCount = record.writes, 0
	local flags, flagCount = record.flags, 0
	local callerKeys, callerKeyCount = record.callerKeys, 0
	wipe(passCallerKeysSeen)

	local castbar = resolved.castbar
	local petCastbar = resolved.petCastbar
	if sharedBarsWritten then
		wipe(resolved.healthBar)
		wipe(castbar)
		wipe(resolved.targetCastbar)
		wipe(resolved.focusCastbar)
		wipe(petCastbar)
		wipe(resolved.petHealthBar)
		wipe(resolved.petPowerBar)
		wipe(resolved.totemsBar)
		for i = 1, #timerBarKeys do
			wipe(resolved[timerBarKeys[i]])
		end
		sharedBarsWritten = false
	end
	local userBars = resolved.userBars
	if userBarsWritten then
		for _, userBarColors in pairs(userBars) do
			wipe(userBarColors)
		end
		userBarsWritten = false
	end
	local text = resolved.text
	if textWritten then
		wipe(text)
		textWritten = false
	end

	resolved.compositeKey = character.compositeKey
	resolved.specSettings = specSettings

	-- Same per-element selection ResolveGradientTargets makes for a spec's own bars, for every bar at once.
	local gradients = resolved.gradients
	local gradientKeys = resolved.gradientKeys
	if gradientsWritten then
		for _, barGradients in pairs(gradients) do
			wipe(barGradients)
		end
		gradientsWritten = false
	end
	local gradientGlows = resolved.gradientGlows
	if gradientGlowsWritten then
		for _, glowList in pairs(gradientGlows) do
			glowList.count = 0
		end
		gradientGlowsWritten = false
	end
	for i = 1, record.gradientRowCount do
		if gradientOn[i] then
			local indicator = gradientRows[i]
			gradientKeys[indicator] = gradientBuiltIns[i]
			gradientsWritten = true
			for barKey, elements in pairs(indicator.targets) do
				-- Unlike flat rows, every met gradient row's glows run: each fades in at its own step.
				if elements.glows ~= nil and next(elements.glows) ~= nil then
					local glowList = gradientGlows[barKey]
					if glowList == nil then
						glowList = { count = 0 }
						gradientGlows[barKey] = glowList
					end
					local count = glowList.count + 1
					local glowEntry = glowList[count]
					if glowEntry == nil then
						glowEntry = {}
						glowList[count] = glowEntry
					end
					glowEntry.key = record.gradientRowKeys[i]
					glowEntry.glows = elements.glows
					glowEntry.indicator = indicator
					glowList.count = count
					gradientGlowsWritten = true
				end

				local barGradients = gradients[barKey]
				if barGradients == nil then
					barGradients = {}
					gradients[barKey] = barGradients
				end
				for elemKey, isTargeted in pairs(elements) do
					if isTargeted and barGradients[elemKey] == nil and not nonColorElements[elemKey] then
						barGradients[elemKey] = indicator
					end
				end
			end
		end
	end

	-- A gradient's text color follows the resource, so it can't be memoized: the lookups run every pass while one is met.
	local textGradients = gradients[TEXT_TARGET_KEY]
	local textGradientNow = textGradients ~= nil and next(textGradients) ~= nil
	if textGradientNow or textGradientActive then
		-- A row starting, ending, or changing repaints everything once: not every lookup compares each color it paints with.
		local textGradientsChanged = false
		if textGradients ~= nil then
			for key, indicator in pairs(textGradients) do
				if previousTextGradients[key] ~= indicator then
					previousTextGradients[key] = indicator
					textGradientsChanged = true
				end
			end
		end
		for key in pairs(previousTextGradients) do
			if textGradients == nil or textGradients[key] == nil then
				previousTextGradients[key] = nil
				textGradientsChanged = true
			end
		end
		if textGradientsChanged then
			wipe(textPaints)
			TRB.Functions.BarText:InvalidateLookupMemoization()
		elseif textGradientNow then
			TRB.Functions.BarText:MarkLookupDirty()
		end
	end
	textGradientActive = textGradientNow

	local barGlows = resolved.barGlows
	if glowsWritten then
		wipe(barGlows)
		glowsWritten = false
	end

	for i = record.flatRowCount, 1, -1 do
		if flatOn[i] then
			local indicator = flatRows[i]
			for barKey, elements in pairs(indicator.targets) do
				-- Glows resolve for every bar, not just the ones in this caller's color map: the nodes
				-- they land on are found from the bar's own render path, well after this runs.
				if elements.glows ~= nil and next(elements.glows) ~= nil then
					local glowEntry = barGlows[barKey]
					if glowEntry == nil then
						glowEntry = {}
						barGlows[barKey] = glowEntry
					end
					glowEntry.glows = elements.glows
					glowEntry.color = indicator.color
					glowsWritten = true
				end

				local targetColors
				local isText = barKey == TEXT_TARGET_KEY
				---@type boolean?
				local inMap = nil
				if isText then
					targetColors = text
					textWritten = true
				elseif sharedIndicatorBars[barKey] then
					targetColors = resolved[barKey]
					sharedBarsWritten = true
				elseif userBars[barKey] ~= nil then
					targetColors = userBars[barKey]
					userBarsWritten = true
				else
					targetColors = barColorMap and barColorMap[barKey]
					inMap = targetColors ~= nil
				end
				local targetFlags = overrides and overrides[barKey]
				-- Only a bar of the caller's own can come and go between passes.
				if passCallerKeysSeen[barKey] == nil and (inMap ~= nil or targetFlags ~= nil) then
					callerKeys[callerKeyCount + 1] = barKey
					callerKeys[callerKeyCount + 2] = inMap
					callerKeys[callerKeyCount + 3] = targetFlags ~= nil
					passCallerKeysSeen[barKey] = true
					callerKeyCount = callerKeyCount + 3
				end
				if targetColors then
					for elemKey, isTargeted in pairs(elements) do
						if isTargeted and not nonColorElements[elemKey] then
							local value = (not isText and fillElements[elemKey]) and indicator or indicator.color
							targetColors[elemKey] = value
							if inMap then
								writes[writeCount + 1] = barKey
								writes[writeCount + 2] = elemKey
								writes[writeCount + 3] = value
								writeCount = writeCount + 3
							end
							if targetFlags then
								targetFlags[elemKey] = true
								flags[flagCount + 1] = barKey
								flags[flagCount + 2] = elemKey
								flagCount = flagCount + 2
							end
						end
					end
				end
			end
		end
	end

	if textWritten or previousTextWritten then
		local textChanged = false
		for key, color in pairs(text) do
			if previousText[key] ~= color then
				previousText[key] = color
				textChanged = true
			end
		end
		for key in pairs(previousText) do
			if text[key] == nil then
				previousText[key] = nil
				textChanged = true
			end
		end
		previousTextWritten = textWritten
		if textChanged then
			-- Not every lookup compares each text color it paints with, so the memo goes too.
			TRB.Functions.BarText:InvalidateLookupMemoization()
		end
	end

	-- Stash each spec bar's resolved flat end cap color globally, keyed by barKey, so a node can resolve
	-- its own end cap indicator from (node, barKey) alone without the spec threading its color map through.
	-- Only the active spec's bars are keyed here, and its barKeys are unique, so there's no cross-spec
	-- collision. Set per key each call (nil when no flat indicator targets the cap) so stale colors clear.
	if barColorMap ~= nil then
		local barEndCaps = resolved.barEndCaps
		if barEndCaps == nil then
			barEndCaps = {}
			resolved.barEndCaps = barEndCaps
		end
		for barKey, colors in pairs(barColorMap) do
			barEndCaps[barKey] = colors.endCap
		end
	end

	-- The version only moves when a cast bar's resolved colors actually change. Comparing by identity is
	-- enough: a flat element resolves to a color string, a fill element to the indicator's own settings
	-- table, and both are stable while the same indicator stays active.
	local changed = false
	for i = 1, #castbarElements do
		local elemKey = castbarElements[i]
		if previousCastbar[elemKey] ~= castbar[elemKey] then
			previousCastbar[elemKey] = castbar[elemKey]
			changed = true
		end
		if previousPetCastbar[elemKey] ~= petCastbar[elemKey] then
			previousPetCastbar[elemKey] = petCastbar[elemKey]
			changed = true
		end
	end
	if changed then
		resolved.version = resolved.version + 1
	end
	record.writeCount, record.flagCount, record.callerKeyCount = writeCount, flagCount, callerKeyCount
	record.valid = true
end

---One whole pass, for a spec that seeds its color map on every tick because it changes the map afterward. While no row turns
---on or off, it only writes the spec's own bar colors and flags again.
---@param sharedColors table? # spec.colors.shared -- indicatorColors + nodeOrder
---@param conditionMap table<string, boolean> # See IsIndicatorPassCurrent
---@param barColorMap table<string, table>? # See ResolveIndicatorPass
---@param overrides table<string, table<string, boolean>>? # See ResolveIndicatorPass
---@param unavailable table<string, boolean>? # See IsIndicatorPassCurrent
function TRB.Functions.Color:ApplyIndicatorColors(sharedColors, conditionMap, barColorMap, overrides, unavailable)
	local unchanged = self:IsIndicatorPassCurrent(sharedColors, conditionMap, barColorMap, overrides, unavailable)
	local record = passRecord
	if unchanged then
		-- The caller seeds its color map and overrides the same way on every pass.
		local callerKeys = record.callerKeys
		for k = 1, record.callerKeyCount, 3 do
			local barKey = callerKeys[k]
			local inMap = callerKeys[k + 1]
			if (inMap ~= nil and (barColorMap ~= nil and barColorMap[barKey] ~= nil) ~= inMap)
				or ((overrides ~= nil and overrides[barKey] ~= nil) ~= callerKeys[k + 2]) then
				unchanged = false
				break
			end
		end
	end
	if not unchanged then
		self:ResolveIndicatorPass(sharedColors, barColorMap, overrides)
		return
	end
	-- A recorded write or flag means the caller passed that table.
	---@cast barColorMap table
	---@cast overrides table
	local writes = record.writes
	for w = 1, record.writeCount, 3 do
		barColorMap[writes[w]][writes[w + 1]] = writes[w + 2]
	end
	local flags = record.flags
	for f = 1, record.flagCount, 2 do
		overrides[flags[f]][flags[f + 1]] = true
	end
end

---Where a resolved gradient steps, as a fraction of the resource: the step its spec published, else the overcap threshold.
---@param gradient table
---@return number?
local function ResolvedGradientStep(gradient)
	local resolved = TRB.Data.resolvedIndicators
	if resolved.gradientStepsKey == TRB.Data.character.compositeKey then
		local builtInKey = resolved.gradientKeys[gradient]
		local step = builtInKey ~= nil and resolved.gradientSteps[builtInKey] or nil
		if step ~= nil then
			return step
		end
	end
	local specSettings = resolved.specSettings
	local maxResource = TRB.Data.character.maxResourceUnmodified or 100
	if maxResource <= 0 then
		return nil
	end
	return TRB.Functions.Color:GetOvercapThreshold(specSettings and specSettings.overcap, maxResource) / maxResource
end

---A step curve through three colors: `color` below `step`, `midColor` from there, and `topColor` from `topStep`.
---@param color string
---@param midColor string
---@param step number
---@param topColor string
---@param topStep number
---@return table curve
function TRB.Functions.Color:GetTwoStepColorCurve(color, midColor, step, topColor, topStep)
	local cache = TRB.Data.cache.stepColorCurves
	local curve = self:GetFastCurve(cache, "twoStep", color, midColor, step, topColor, topStep)
	if curve ~= nil then
		return curve
	end
	curve = C_CurveUtil.CreateColorCurve()
	curve:SetType(Enum.LuaCurveType.Step)
	local topColorObj = CreateColor(self:GetRGBAFromString(topColor, true))
	curve:AddPoint(0, CreateColor(self:GetRGBAFromString(color, true)))
	curve:AddPoint(step, CreateColor(self:GetRGBAFromString(midColor, true)))
	curve:AddPoint(topStep, topColorObj)
	-- Past 100%, for a resource over its maximum.
	curve:AddPoint(2.0, topColorObj)
	self:SetCurveThresholdMeta(curve, color, { { x = step, color = midColor }, { x = topStep, color = topColor }, { x = 2.0, color = topColor } })
	self:SetFastCurve(cache, curve, "twoStep", color, midColor, step, topColor, topStep)
	return curve
end

---What a text color paints with: the top met flat row's color, else the color passed in, and under a met gradient row a
---color that steps from that one to the row's at its threshold. Format text with it through WrapText.
---@param key string # A key of the spec's colors.text
---@param color string # The text color's own setting
---@param underKey string? # The text color this one takes over from; with no row on this one, that one's rows carry over
---@return string|colorRGBA # A color string, or a curve's color under a gradient row
function TRB.Functions.Color:GetResolvedTextColor(key, color, underKey)
	if not textWritten and not textGradientActive then
		return color
	end
	local resolved = TRB.Data.resolvedIndicators
	if resolved.compositeKey ~= TRB.Data.character.compositeKey then
		return color
	end
	local textGradients = textGradientActive and resolved.gradients[TEXT_TARGET_KEY] or nil
	local flat = resolved.text[key]
	local gradient = textGradients ~= nil and textGradients[key] or nil
	if flat == nil and gradient == nil and underKey ~= nil then
		flat = resolved.text[underKey]
		gradient = textGradients ~= nil and textGradients[underKey] or nil
	end
	flat = flat or color
	if gradient ~= nil and flat ~= "" and TRB.Data.resource ~= nil then
		local curve = self:BuildResolvedGradientCurve(gradient, flat)
		if curve ~= nil then
			local paint = UnitPowerPercent("player", TRB.Data.resource, true, curve)
			local byUnder = textPaints[key]
			if byUnder == nil then
				byUnder = {}
				textPaints[key] = byUnder
			end
			local entry = byUnder[underKey or key]
			if entry == nil then
				entry = {}
				byUnder[underKey or key] = entry
			end
			entry.paint, entry.flat, entry.gradient = paint, flat, gradient
			return paint
		end
	end
	return flat
end

---Wraps text in what GetResolvedTextColor returned.
---@param paint string|colorRGBA
---@param text string|number
---@return string
function TRB.Functions.Color:WrapText(paint, text)
	if type(paint) == "string" then
		return string.format("|c%s%s|r", paint, text)
	end
	return paint:WrapTextInColorCode(text)
end

---The curve text steps along while overcap text applies: its paint, a gradient row's step included, and the Overcap text
---color or the row on it, in threshold order. At one threshold, a row wins over the Overcap text color.
---@param specSettings table # The spec's raw settings, which carry its overcap threshold
---@param paint string|colorRGBA # What the text paints with, from GetResolvedTextColor
---@param overcapKey string # The colors.text key of the Overcap color
---@param overcapColor string # That color's own setting
---@return table? curve
function TRB.Functions.Color:BuildOvercapTextCurve(specSettings, paint, overcapKey, overcapColor)
	---@type string?
	local base = nil
	local rowGradient = nil
	if type(paint) == "string" then
		base = paint
	else
		for _, byUnder in pairs(textPaints) do
			for _, entry in pairs(byUnder) do
				if entry.paint == paint then
					base, rowGradient = entry.flat, entry.gradient
					break
				end
			end
			if rowGradient ~= nil then
				break
			end
		end
	end
	local resolved = TRB.Data.resolvedIndicators
	local overcapGradient = nil
	-- Whether a row, flat or gradient, targets Overcap text.
	local overcapIsRow = false
	if resolved.compositeKey == TRB.Data.character.compositeKey then
		if textGradientActive then
			overcapGradient = resolved.gradients[TEXT_TARGET_KEY][overcapKey]
		end
		overcapIsRow = overcapGradient ~= nil or resolved.text[overcapKey] ~= nil
		overcapColor = resolved.text[overcapKey] or overcapColor
	end
	local step = rowGradient ~= nil and ResolvedGradientStep(rowGradient) or nil
	if rowGradient ~= nil and step ~= nil then
		---@cast base string
		local rowColor = rowGradient.color
		local topColor, topStep = overcapColor, nil
		if overcapGradient ~= nil then
			topColor, topStep = overcapGradient.color, ResolvedGradientStep(overcapGradient)
		else
			local maxResource = TRB.Data.character.maxResourceUnmodified or 100
			topStep = maxResource > 0 and self:GetOvercapThreshold(specSettings and specSettings.overcap, maxResource) / maxResource or nil
		end
		if topStep ~= nil and step < topStep then
			return self:GetTwoStepColorCurve(base, rowColor, step, topColor, topStep)
		elseif topStep ~= nil and step > topStep then
			return self:GetTwoStepColorCurve(base, topColor, topStep, rowColor, step)
		elseif topStep ~= nil and not overcapIsRow then
			-- At one threshold, a met row wins over the Overcap text color.
			return self:GetStepColorCurve("resolvedGradient", base, rowColor, step)
		end
		-- Two rows at one threshold: the one on Overcap text wins, below.
	end
	if overcapGradient ~= nil then
		return self:BuildResolvedGradientCurve(overcapGradient, base)
	end
	return self:BuildResourceThresholdCurve(specSettings, base, overcapColor)
end

---Drops every resolved text color and repaints the text. Rows resolve only while a bar shows, and text bound to the
---screen paints either way.
function TRB.Functions.Color:ClearResolvedText()
	if not textWritten and not previousTextWritten and not textGradientActive then
		return
	end
	local resolved = TRB.Data.resolvedIndicators
	wipe(resolved.text)
	wipe(previousText)
	if resolved.gradients[TEXT_TARGET_KEY] ~= nil then
		wipe(resolved.gradients[TEXT_TARGET_KEY])
	end
	wipe(previousTextGradients)
	wipe(textPaints)
	textWritten = false
	previousTextWritten = false
	textGradientActive = false
	passRecord.valid = false
	TRB.Functions.BarText:InvalidateLookupMemoization()
end

---Publishes the flat End Cap color for a bar a spec colors with its own nodeOrder walk, which
---ResolveIndicatorPass never sees. nil clears it.
---@param barKey string
---@param color string?
function TRB.Functions.Color:SetResolvedEndCap(barKey, color)
	local resolved = TRB.Data.resolvedIndicators
	resolved.barEndCaps = resolved.barEndCaps or {}
	if resolved.barEndCaps[barKey] ~= color then
		resolved.barEndCaps[barKey] = color
		-- Nodes paint again, and the next pass writes the caps of its own bars again.
		self:MarkPaintStale()
	end
end

---Makes the next pass resolve again and every node paint again, after a wipe of the color caches.
function TRB.Functions.Color:MarkPaintStale()
	local resolved = TRB.Data.resolvedIndicators
	resolved.passVersion = resolved.passVersion + 1
	passRecord.valid = false
end

---Returns the resolved indicator colors for a shared bar (such as "healthBar" or "gcd"), or nil when the active spec
---hasn't resolved any. A custom bar something targets gets a table even while no indicator colors it.
---@param barKey string
---@return table<string, string|table>?
function TRB.Functions.Color:GetResolvedIndicators(barKey)
	local resolved = TRB.Data.resolvedIndicators
	if resolved.compositeKey ~= TRB.Data.character.compositeKey then
		return nil
	end
	return resolved[barKey] or resolved.userBars[barKey]
end

---Makes the next pass resolve again, for a row edited in place outside the options window.
function TRB.Functions.Color:InvalidateIndicatorPass()
	passRecord.valid = false
end

---Names the custom bars Color Indicators can target right now: the displayed spec's.
---@param barKeys string[]
function TRB.Functions.Color:SetUserBarTargets(barKeys)
	local userBars = TRB.Data.resolvedIndicators.userBars
	wipe(userBars)
	passRecord.valid = false
	for i = 1, #barKeys do
		userBars[barKeys[i]] = {}
	end
end

---The Border Glows a Color Indicator claims on a bar right now, as { glows, color }, or nil when none does.
---@param barKey string
---@return table?
function TRB.Functions.Color:GetResolvedGlow(barKey)
	local resolved = TRB.Data.resolvedIndicators
	if resolved.compositeKey ~= TRB.Data.character.compositeKey then
		return nil
	end
	return resolved.barGlows[barKey]
end

---Version stamp of the resolved player and pet cast bar colors; changes only when those colors do. Each cast
---bar's render path applies its fill and overlays once per cast, and re-applies when this moves.
---@return integer
function TRB.Functions.Color:GetResolvedIndicatorVersion()
	return TRB.Data.resolvedIndicators.version
end

---The active gradient (secret-value) indicator on each element of a bar, as element -> indicator, or nil when
---the active spec hasn't resolved any.
---@param barKey string
---@return table<string, table>?
function TRB.Functions.Color:GetResolvedGradients(barKey)
	local resolved = TRB.Data.resolvedIndicators
	if resolved.compositeKey ~= TRB.Data.character.compositeKey then
		return nil
	end
	return resolved.gradients[barKey]
end

---The Border Glows each met gradient row picks on a bar, as { count, [i] = { key, glows, indicator } } in list
---order, or nil when the active spec hasn't resolved any.
---@param barKey string
---@return table?
function TRB.Functions.Color:GetResolvedGradientGlows(barKey)
	local resolved = TRB.Data.resolvedIndicators
	if resolved.compositeKey ~= TRB.Data.character.compositeKey then
		return nil
	end
	return resolved.gradientGlows[barKey]
end

---Publishes where a gradient built-in steps on the shared bars and End Caps, as a fraction of the resource, for one
---not measured at the overcap threshold. nil clears it.
---@param builtInKey string
---@param step number?
function TRB.Functions.Color:SetGradientStep(builtInKey, step)
	local resolved = TRB.Data.resolvedIndicators
	local compositeKey = TRB.Data.character.compositeKey
	if resolved.gradientStepsKey ~= compositeKey then
		wipe(resolved.gradientSteps)
		resolved.gradientStepsKey = compositeKey
	end
	resolved.gradientSteps[builtInKey] = step
end

---A resolved gradient's step curve from baseColor up to its color: at the step its spec published, else at the
---overcap threshold of the raw spec settings, which the composed settings render paths carry don't include.
---@param gradient table # An indicator from GetResolvedGradients or GetResolvedGradientGlows
---@param baseColor string|table?
---@param aboveColor string? # In place of the gradient's own color
---@return table?
function TRB.Functions.Color:BuildResolvedGradientCurve(gradient, baseColor, aboveColor)
	local resolved = TRB.Data.resolvedIndicators
	aboveColor = aboveColor or gradient.color
	local step = nil
	if resolved.gradientStepsKey == TRB.Data.character.compositeKey then
		local builtInKey = resolved.gradientKeys[gradient]
		step = builtInKey ~= nil and resolved.gradientSteps[builtInKey] or nil
	end
	if step == nil then
		return self:BuildResourceThresholdCurve(resolved.specSettings, baseColor, aboveColor)
	end
	if type(baseColor) == "table" then
		baseColor = baseColor.color
	end
	if type(baseColor) ~= "string" then
		return nil
	end
	return self:GetStepColorCurve("resolvedGradient", baseColor, aboveColor, step)
end

---Fills `out` with each element of a bar's top-priority gradient indicator that is on and met, for a spec
---resolving its own bars against its own condition map.
---@param sharedColors table? # spec.colors.shared
---@param conditionMap table<string, boolean>
---@param barKey string
---@param out table # Wiped, then filled as element -> indicator
---@param indicatorKey string? # Only this built-in and its copies
---@return table<string, table> out
function TRB.Functions.Color:ResolveGradientTargets(sharedColors, conditionMap, barKey, out, indicatorKey)
	wipe(out)
	local indicatorColors = sharedColors and sharedColors.indicatorColors
	local gradientOrder = sharedColors and sharedColors.gradientOrder
	if indicatorColors == nil or gradientOrder == nil then
		return out
	end
	for i = 1, #gradientOrder do
		local key = gradientOrder[i]
		local indicator = indicatorColors[key]
		local targets = indicator and indicator.targets and indicator.targets[barKey]
		if targets and indicator.enabled and indicator.isGradient then
			local builtInKey = indicator.copyOf or key
			if IsGradientMet(conditionMap, builtInKey, indicator) and (indicatorKey == nil or builtInKey == indicatorKey) then
				for elemKey, isTargeted in pairs(targets) do
					if isTargeted and out[elemKey] == nil and not nonColorElements[elemKey] then
						out[elemKey] = indicator
					end
				end
			end
		end
	end
	return out
end

---Applies a shared bar's border or background color, letting the active gradient indicator take it over.
---A gradient can't be resolved to a color up front the way a flat indicator can: it is a step curve from the
---color the element would otherwise use up to the indicator's color at the resource's overcap threshold,
---evaluated against a secret resource value. So the base color is settled first (configured color, possibly
---overridden by a flat indicator) and the curve is built from it here -- the same thing every spec already
---does for its own bars.
---Falls back to the flat base color whenever no gradient targets this element, or the curve can't be built.
---@param node TRB.Classes.BarNode
---@param barKey string # A shared bar's key
---@param element string # "border" or "background"
---@param baseColor string? # The color the element uses absent any gradient
function TRB.Functions.Color:ApplyResolvedBorderOrBackground(node, barKey, element, baseColor)
	local curve
	local gradients = self:GetResolvedGradients(barKey)
	local gradient = gradients and gradients[element]
	if gradient ~= nil and baseColor ~= nil and TRB.Data.resource ~= nil then
		curve = self:BuildResolvedGradientCurve(gradient, baseColor)
	end

	if curve ~= nil then
		local colorResult = UnitPowerPercent("player", TRB.Data.resource, true, curve)
		if element == "border" then
			node:SetBorderColorCurve(colorResult, self:EvaluateEndCapCurve(node, curve))
		else
			node:SetBackgroundColorCurve(colorResult)
		end
	elseif baseColor ~= nil then
		if element == "border" then
			node:SetBorderColor(baseColor)
		else
			node:SetBackgroundColorFromString(baseColor)
		end
	end
end

---Applies a shared bar's end cap indicator color (flat or gradient), taking priority over the cap's
---useBorderColor follow. Mirrors ApplyResolvedBorderOrBackground: a flat indicator resolves to a color
---string up front (in resolvedIndicators[barKey].endCap), while a gradient builds a step curve from the
---cap's own color up to the indicator color here. Reverts to the cap's own color when nothing targets it.
---@param node TRB.Classes.BarNode
---@param barKey string # A shared bar's key
function TRB.Functions.Color:ApplyResolvedEndCap(node, barKey)
	local config = node ~= nil and node.endCapConfig or nil
	if config == nil then
		return
	end

	local gradients = self:GetResolvedGradients(barKey)
	local gradient = gradients and gradients.endCap
	if gradient ~= nil and TRB.Data.resource ~= nil then
		local curve = self:BuildResolvedGradientCurve(gradient, config.color)
		if curve ~= nil then
			node:ApplyEndCapIndicator(nil, UnitPowerPercent("player", TRB.Data.resource, true, curve))
			return
		end
	end

	local indicators = self:GetResolvedIndicators(barKey)
	node:ApplyEndCapIndicator(indicators and indicators.endCap or nil, nil)
end

---Paints a spec bar node's fill, border, and background as given, with its glows and End Cap but no gradient: for a
---flavor whose resources are plain numbers, where an overcap indicator is an ordinary flat one.
---@param node TRB.Classes.BarNode
---@param barKey string # The indicator target key for this bar
---@param colors table # { bar = color entry, border = color string, background = color string }
function TRB.Functions.Color:ApplyNodeColors(node, barKey, colors)
	TRB.Functions.Bar:PaintNode(node, barKey, colors.bar, colors.border, colors.background)
end

---The curve each gradient indicator in effect on a bar steps its element along, from the color given up to the indicator's
---own at the resource's overcap threshold, or nil for an element no gradient targets.
---@param gradients table<string, table>? # The gradient indicator in effect on each element of the bar, or nil
---@param colors table # { bar = color entry, border = color string, background = color string }
---@param overcap table? # The resource's overcap settings
---@param maxResource number? # The resource's unmodified maximum, when it isn't the primary resource
---@return LuaColorCurveObject? fillCurve
---@return LuaColorCurveObject? borderCurve
---@return LuaColorCurveObject? backgroundCurve
function TRB.Functions.Color:GetGradientCurves(gradients, colors, overcap, maxResource)
	if gradients == nil then
		return nil, nil, nil
	end
	local fill, border, background = gradients.bar, gradients.border, gradients.background
	return fill and self:BuildResourceThresholdCurve(nil, colors.bar, fill.color, overcap, maxResource) or nil,
		border and self:BuildResourceThresholdCurve(nil, colors.border, border.color, overcap, maxResource) or nil,
		background and self:BuildResourceThresholdCurve(nil, colors.background, background.color, overcap, maxResource) or nil
end

---Paints a spec bar node's fill, border, and background with its glows and End Cap, letting a gradient indicator step any
---element it targets from that color up to its own at the overcap threshold of the resource the curve tracks.
---@param node TRB.Classes.BarNode
---@param barKey string # The indicator target key for this bar
---@param colors table # { bar = color entry, border = color string, background = color string }
---@param gradients table<string, table>? # The gradient indicator in effect on each element of this bar, or nil
---@param powerType Enum.PowerType # The resource the overcap threshold is measured against
---@param overcap table? # That resource's overcap settings
---@param maxResource number? # That resource's unmodified maximum, when it isn't the primary resource
function TRB.Functions.Color:ApplyNodeGradientColors(node, barKey, colors, gradients, powerType, overcap, maxResource)
	local Bar = TRB.Functions.Bar
	local fill, border, background = colors.bar, colors.border, colors.background
	local fillRow, borderRow, backgroundRow = nil, nil, nil
	if gradients ~= nil then
		fillRow, borderRow, backgroundRow = gradients.bar, gradients.border, gradients.background
	end
	if fillRow == nil and borderRow == nil and backgroundRow == nil then
		Bar:PaintNode(node, barKey, fill, border, background)
		return
	end

	-- The same rows, colors, and maximum make the same curves; an edit resolves the indicators again.
	local painted = node.painted
	local passVersion = TRB.Data.resolvedIndicators.passVersion
	local curveMax = maxResource or TRB.Data.character.maxResourceUnmodified
	local fillCurve, borderCurve, backgroundCurve
	if painted.rowsPass == passVersion and painted.fillRow == fillRow and painted.borderRow == borderRow and painted.backgroundRow == backgroundRow
		and painted.baseFill == fill and painted.baseBorder == border and painted.baseBackground == background and painted.curveMax == curveMax then
		if painted.valid and painted.curved and painted.power == TRB.Functions.CurveMemo.powerVersion and painted.powerType == powerType then
			return
		end
		fillCurve, borderCurve, backgroundCurve = painted.fillCurve, painted.borderCurve, painted.backgroundCurve
	else
		fillCurve, borderCurve, backgroundCurve = self:GetGradientCurves(gradients, colors, overcap, maxResource)
	end
	Bar:PaintCurvedNode(node, barKey, fill, border, background, fillCurve, borderCurve, backgroundCurve, powerType)
	if fillCurve ~= nil or borderCurve ~= nil or backgroundCurve ~= nil then
		painted.rowsPass, painted.curveMax = passVersion, curveMax
		painted.fillRow, painted.borderRow, painted.backgroundRow = fillRow, borderRow, backgroundRow
		painted.baseFill, painted.baseBorder, painted.baseBackground = fill, border, background
	end
end