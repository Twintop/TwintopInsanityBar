local _, TRB = ...
TRB.Classes = TRB.Classes or {}


---The bar a set of spell threshold lines is drawn on.
---@class TRB.Classes.ThresholdBar
---@field public node TRB.Classes.BarNode
---@field public barTarget string # Only spells whose `barTarget` matches are drawn on this bar
---@field public resourceType Enum.PowerType? # When set, spells costing another resource are hidden in place (Druid forms)
---@field public maxResource number # The bar's scale; lines costing more are hidden
---@field public barSettings table? # Dimension block of the bar; nil means `settings.bar`
---@field public curveMaxResource number? # The shown resource's real maximum in cost units, for cost curves; nil means the spec resource's
TRB.Classes.ThresholdBar = {}
TRB.Classes.ThresholdBar.__index = TRB.Classes.ThresholdBar

---@param barTarget string? # Defaults to "primary"
---@return TRB.Classes.ThresholdBar
function TRB.Classes.ThresholdBar:New(barTarget)
	local self = setmetatable({}, TRB.Classes.ThresholdBar)
	self.barTarget = barTarget or "primary"
	return self
end

---Points the bar at this tick's node and scale.
---@param node TRB.Classes.BarNode
---@param maxResource number
---@param resourceType Enum.PowerType?
---@param barSettings table?
---@param curveMaxResource number? # Needed when the bar shows a resource other than the spec's own
function TRB.Classes.ThresholdBar:Set(node, maxResource, resourceType, barSettings, curveMaxResource)
	self.node = node
	self.maxResource = maxResource
	self.resourceType = resourceType
	self.barSettings = barSettings
	self.curveMaxResource = curveMaxResource
end


---The spec, form, and character state the threshold rules read. Specs add their own fields for their snowflakes.
---@class TRB.Classes.ThresholdState
---@field public settings table # The spec cache settings, or the displayed form's
---@field public snapshotData TRB.Classes.SnapshotData
---@field public isStealthed boolean # Gates spells with the `stealth` attribute
---@field public stance string? # Gates spells with a `stances` set
---@field public currentTime number
TRB.Classes.ThresholdState = {}
TRB.Classes.ThresholdState.__index = TRB.Classes.ThresholdState

---@return TRB.Classes.ThresholdState
function TRB.Classes.ThresholdState:New()
	return setmetatable({}, TRB.Classes.ThresholdState)
end

---Re-reads the live state for this tick.
---@param settings table
function TRB.Classes.ThresholdState:Refresh(settings)
	self.settings = settings
	self.snapshotData = TRB.Data.snapshotData
	-- Only stealth-gated spells read it; nil means GetThresholdSpells hasn't said whether the spec has any.
	self.isStealthed = TRB.Data.cache.thresholdStealthGated ~= false and TRB.Data.character.isStealthed == true
	self.currentTime = GetTime()
end


---The spell and talent data the threshold rules are driven by.
---@class TRB.Classes.ThresholdData
---@field public thresholdSpells (TRB.Classes.SpellThreshold|TRB.Classes.SpellComboPointThreshold)[]
---@field public spells TRB.Classes.SpecializationSpellsBase # The spec's full spell set, for snowflakes that read other spells
---@field public talents TRB.Classes.Talents
---@field public requireKnown boolean # Hides spells the character has not learned, for flavors whose spells have ranks
TRB.Classes.ThresholdData = {}
TRB.Classes.ThresholdData.__index = TRB.Classes.ThresholdData

---@return TRB.Classes.ThresholdData
function TRB.Classes.ThresholdData:New()
	local self = setmetatable({}, TRB.Classes.ThresholdData)
	self.requireKnown = TRB.Flavor.thresholdsRequireKnown == true
	return self
end

---Re-reads the active spec's threshold spells for this tick.
---@param talents TRB.Classes.Talents
function TRB.Classes.ThresholdData:Refresh(talents)
	self.thresholdSpells = TRB.Data.cache.thresholdSpells
	self.spells = TRB.Data.spellsData.spells
	self.talents = talents
end


---Spec-specific threshold behavior handed to `Threshold:UpdateSpellThresholds`.
---@class TRB.Classes.ThresholdSnowflakes
---@field public spells table<string, fun(line: TRB.Classes.ThresholdLine)>? # By settingKey: replaces the generic rules for a spell flagged `isSnowflake`
---@field public steadySpells table<string, fun(line: TRB.Classes.ThresholdLine)>? # The same, for a rule that reads only its line's cost, usability, tracked cooldown, and bar, settings, and talents. It runs again only once one of them changes
---@field public before table<string, fun(line: TRB.Classes.ThresholdLine): boolean>? # By spell attribute: runs first on a spell that has it; true skips the gates, the snowflake, and the generic rules
---@field public finisher fun(line: TRB.Classes.ThresholdLine)? # Runs on every combo point finisher after the max check, before drawing
---@field public cooldownColor TRB.Classes.ThresholdCooldownColor? # Colors a line toward the end of its cooldown


---A color a line takes once its cooldown has few enough seconds left. A spell names it in its cooldownWindowColor attribute.
---@class TRB.Classes.ThresholdCooldownColor
---@field public applies fun(line: TRB.Classes.ThresholdLine): boolean # Whether the line takes it, from settings and talents alone
---@field public getSeconds fun(state: TRB.Classes.ThresholdState): number


---The curves that color a line by cost, and what they were last applied with.
---@class TRB.Classes.ThresholdLine.CostCurve
---@field public multiplier number? # nil when the curves have to be found again
---@field public baseCost number?
---@field public maxResource number?
---@field public underColor string?
---@field public lineCurve LuaColorCurveObject?
---@field public iconCurve LuaColorCurveObject?
---@field public power integer? # The CurveMemo.powerVersion they were applied at; nil when the next pass has to apply them again
---@field public usable boolean?
---@field public range any
---@field public frameLevel integer?
---@field public curveLevel integer? # The frame's own records of what was written
---@field public colorIcon boolean?


---One spell's threshold line, kept between passes. Snowflakes read its fields and change resourceAmount, show, color, and
---frameLevel, which start over whenever the rules run; anything else they set would stay.
---@class TRB.Classes.ThresholdLine
---@field public spell TRB.Classes.SpellThreshold|TRB.Classes.SpellComboPointThreshold
---@field public key string # The spell's settingKey
---@field public frame TRB.Classes.ThresholdFrame
---@field public cache table # The line's display cache
---@field public pairOffset integer
---@field public dictEntry table?
---@field public canDraw boolean # Whether the line itself is on, not just its sound
---@field public snapshot TRB.Classes.Snapshot?
---@field public cooldown TRB.Classes.SnapshotCooldown? # The cooldown the line follows
---@field public before (fun(line: TRB.Classes.ThresholdLine): boolean)? # The spec's rules that apply to its spell
---@field public handler fun(line: TRB.Classes.ThresholdLine)? # The snowflake that replaces the generic rules
---@field public finisher fun(line: TRB.Classes.ThresholdLine)?
---@field public cooldownColor string? # Key under `colors.threshold` of the color it takes toward the end of its cooldown
---@field public isSteady boolean # Whether its rules read nothing but what the held* fields record
---@field public isUntaken boolean?
---@field public isGated boolean? # Whether stealth, a stance, a talent, or an unlearned rank can hide the line
---@field public known boolean? # Whether its spell was learned, when that alone decided whether the line shows
---@field public costKey string # The key its cost is cached by
---@field public checksRange boolean
---@field public rangeId integer? # The id its range is cached by, when it has no ranks
---@field public hideWindow TRB.Classes.Settings.ThresholdCooldownWindow? # The window of its cooldown it shows again in, when it hides on cooldown
---@field public resourceAmount number
---@field public usable boolean? # Its spell's usability once a rule has asked, since the rules last ran; rules read it through IsUsable()
---@field public cooldownUnusable boolean? # The same for IsCooldownUnusable()
---@field public costCurve TRB.Classes.ThresholdLine.CostCurve?
---@field public hasCostCurve boolean? # Whether a rule colored it by cost this pass; false when there was no curve to apply
---@field public hasTimeCurve boolean? # The same for a curve over its cooldown's time left
---@field public timeCurve LuaColorCurveObject? # That curve, while the line's color is its own and not one drawn in its place
---@field public timeCurveLevel integer? # The level it was painted at
---@field public show boolean
---@field public color string? # nil when a color curve owns the line's color
---@field public frameLevel integer
---@field public bar TRB.Classes.ThresholdBar
---@field public state TRB.Classes.ThresholdState
---@field public data TRB.Classes.ThresholdData
---@field public pass TRB.Classes.ThresholdDisplayPass
---@field public heldRules integer? # What its rules and its draw last read. While all of it stands the line is left alone; nil when it can't be
---@field public heldCost number?
---@field public heldCooldown integer?
---@field public heldRange any # nil when nothing it drew read the range
---@field public heldShown boolean?
---@field public heldDrawn boolean?
---@field public heldTiming integer? # The list's timing it was held at; nil while it doesn't follow its cooldown's time left
---@field public heldSide integer? # Which side of the two below that time was on, when it isn't secret
---@field public hideSeconds number? # The seconds left it hides until; nil while it doesn't hide
---@field public colorSeconds number? # The seconds left it takes its cooldown color at; nil while it doesn't take one
---@field public isDrawn boolean? # Whether its last draw left it on screen; the drawn* fields hold what that draw read
---@field public drawnScale integer? # nil when no draw stands, such as while it hides until a window of its cooldown
---@field public drawnShown boolean?
---@field public drawnColor string?
---@field public drawnLevel integer?
---@field public drawnAmount number?
---@field public drawnCooldown integer|boolean?
---@field public drawnRange any
TRB.Classes.ThresholdLine = {}
TRB.Classes.ThresholdLine.__index = TRB.Classes.ThresholdLine

---@return TRB.Classes.ThresholdLine
function TRB.Classes.ThresholdLine:New()
	return setmetatable({}, TRB.Classes.ThresholdLine)
end

function TRB.Classes.ThresholdLine:Hide()
	self.show = false
end

---The spell's raw range result, or nil for a spell with no range check.
---@return any
function TRB.Classes.ThresholdLine:GetRange()
	if not self.checksRange then
		return nil
	end
	local range = TRB.Data.cache.values.range[self.rangeId]
	if range == nil then
		range = self.spell:GetRangeResult()
	end
	return range
end

---Whether the spell is usable, read when a rule first asks so a line no rule asks about costs no API call.
---@return boolean
function TRB.Classes.ThresholdLine:IsUsable()
	local usable = self.usable
	if usable == nil then
		usable = self.spell:IsUsable()
		self.usable = usable
	end
	return usable
end

---Whether the line's tracked cooldown keeps its spell from being used, asked at most once a pass.
---@return boolean
function TRB.Classes.ThresholdLine:IsCooldownUnusable()
	local unusable = self.cooldownUnusable
	if unusable == nil then
		unusable = self.snapshot ~= nil and self.snapshot.cooldown:IsUnusable()
		self.cooldownUnusable = unusable
	end
	return unusable
end

---Colors the line with one of the spec's threshold colors at a frame level.
---@param colorKey string # Key under `colors.threshold`, e.g. "over", "special", "echoingReprimand"
---@param frameLevel integer
function TRB.Classes.ThresholdLine:SetColor(colorKey, frameLevel)
	self.color = self.state.settings.colors.threshold[colorKey].color
	self.frameLevel = frameLevel
end

function TRB.Classes.ThresholdLine:Over()
	local pass = self.pass
	self.color, self.frameLevel = pass.overColor, pass.frameLevels.thresholdOver
end

function TRB.Classes.ThresholdLine:Under()
	local pass = self.pass
	self.color, self.frameLevel = pass.underColor, pass.frameLevels.thresholdUnder
end

function TRB.Classes.ThresholdLine:Unusable()
	local pass = self.pass
	self.color, self.frameLevel = pass.unusableColor, pass.frameLevels.thresholdUnusable
end

---A high-priority color, drawn above the other lines.
---@param colorKey string
function TRB.Classes.ThresholdLine:Special(colorKey)
	self:SetColor(colorKey, TRB.Data.constants.frameLevels.thresholdHighPriority)
end

function TRB.Classes.ThresholdLine:ColorByUsable()
	if self:IsUsable() then
		self:Over()
	else
		self:Under()
	end
end

function TRB.Classes.ThresholdLine:ColorByCooldown()
	if self:IsCooldownUnusable() then
		self:Unusable()
	else
		self:ColorByUsable()
	end
end

---Colors the line while its cooldown has `seconds` or less left.
---@param seconds number
function TRB.Classes.ThresholdLine:ColorInCooldownWindow(seconds)
	local endsAt = self.cooldown.endsAt
	if endsAt == nil then
		if seconds > 0 then
			self:ColorByRemainingCooldown(seconds, self.cooldownColor)
		end
		return
	end
	-- Read from the tracked end: GetRemainingTime would mark the cooldown off behind the tracker's back.
	local remaining = endsAt - self.state.currentTime
	if remaining > 0 and remaining <= seconds then
		self:SetColor(self.cooldownColor, TRB.Data.constants.frameLevels.thresholdUnder)
	end
end

---Colors the line from a curve over its cooldown's remaining time, which a secret value can't be compared against
---directly: the color key at or under `seconds`, the line's current color past it.
---@param seconds number
---@param colorKey string # Key under `colors.threshold`
function TRB.Classes.ThresholdLine:ColorByRemainingCooldown(seconds, colorKey)
	local colors = self.dictEntry ~= nil and self.dictEntry.colors or nil
	-- A Static line's own color always wins, so the curve would be wasted.
	if self.color == nil or (colors ~= nil and colors.colorMode == "static") then
		return
	end
	self.hasTimeCurve = false
	local durationObject = self.cooldown:GetDurationObject()
	if durationObject == nil then
		return
	end
	local beyondColor = self.color
	-- Hidden while unusable, the line still shows inside the window, as the plain comparison does.
	if colors ~= nil and TRB.Functions.Threshold:GetColorMode(colors.unusable) == "hidden" then
		beyondColor = "00000000"
	end
	local settings = self.state.settings
	local curve = TRB.Functions.Color:BuildRemainingTimeCurve(seconds, settings.colors.threshold[colorKey].color, beyondColor)
	local isApplied, isCurveColor = TRB.Functions.Threshold:ApplyThresholdCurveColor(self.spell, self.frame, curve, nil, settings, nil, self.frameLevel, self.pairOffset, false, durationObject, self.cache)
	if isApplied then
		self.color, self.hasTimeCurve = nil, true
		self.timeCurve = isCurveColor and curve or nil
	end
end

---The rule for a combo point finisher that can't be cast at all with no combo points.
function TRB.Classes.ThresholdLine:UnusableWithoutComboPoints()
	if (self.state.snapshotData.attributes.resource2 or 0) == 0 then
		self:Unusable()
	end
end

---The live resource's real maximum in cost units, which a cost curve steps against.
---@param bar TRB.Classes.ThresholdBar
---@return number?
local function GetCurveMaxResource(bar)
	return bar.curveMaxResource or TRB.Data.character.maxResourceUnmodified
end

---Whether the cost curve would paint what it last did, as far as the resource and the frame go.
---@return boolean
function TRB.Classes.ThresholdLine:HoldsCostCurve()
	local curve, frame = self.costCurve, self.frame
	return curve ~= nil and curve.power == TRB.Functions.CurveMemo.powerVersion and curve.maxResource == GetCurveMaxResource(self.bar)
		and frame.trbCurveLevel == curve.curveLevel and frame.trbCurveIconLevel == self.cache.iconLayoutLevel and frame.trbColorIcon == curve.colorIcon
end

---Colors the line from a curve over the live resource, which a secret value can't be compared against directly.
---Set `frameLevel` first when the curve's level isn't "over".
---@param multiplier number # Cost multiple the curve steps at, e.g. 2 for a second cast
---@param baseCost number
function TRB.Classes.ThresholdLine:ApplyCostCurve(multiplier, baseCost)
	local Threshold = TRB.Functions.Threshold
	local bar, settings, frame, frameLevel = self.bar, self.state.settings, self.frame, self.frameLevel
	local usable, range = self:IsUsable(), self:GetRange()
	local curve = self.costCurve
	if curve == nil then
		curve = {}
		self.costCurve = curve
	end
	if curve.multiplier ~= multiplier or curve.baseCost ~= baseCost or curve.maxResource ~= GetCurveMaxResource(bar) then
		local Color = TRB.Functions.Color
		local underColor, overColor = Threshold:ResolveThresholdCurveColors(self.spell, settings)
		curve.multiplier, curve.baseCost, curve.maxResource = multiplier, baseCost, GetCurveMaxResource(bar)
		curve.underColor = underColor
		curve.lineCurve = Color:BuildThresholdCurve(multiplier, baseCost, underColor, overColor, bar.curveMaxResource)
		curve.iconCurve = Color:BuildIconVertexColorCurve(multiplier, baseCost, bar.curveMaxResource)
	elseif curve.usable == usable and curve.range == range and curve.frameLevel == frameLevel and self:HoldsCostCurve() then
		self.color, self.hasCostCurve = nil, true
		return
	end

	local resourceType = bar.resourceType or TRB.Data.resource
	if Threshold:ApplyThresholdCurveColor(self.spell, frame, curve.lineCurve, resourceType, settings, curve.iconCurve, frameLevel, self.pairOffset, usable, nil, self.cache) then
		self.color, self.hasCostCurve = nil, true
		curve.power = TRB.Functions.CurveMemo.powerVersion
		curve.usable, curve.range, curve.frameLevel = usable, range, frameLevel
		curve.curveLevel, curve.colorIcon = frame.trbCurveLevel, frame.trbColorIcon
	else
		self.color, self.hasCostCurve = curve.underColor, false
		curve.power = nil
	end
end
