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
---@field public before (fun(line: TRB.Classes.ThresholdLine): boolean)? # Runs first on every spell; true skips the gates, the snowflake, and the generic rules
---@field public after fun(line: TRB.Classes.ThresholdLine)? # Runs on every spell after the max check, before drawing


---One spell's threshold line, kept between passes. Snowflakes read its fields and change resourceAmount, show, color, and
---frameLevel, which every pass starts over; anything else they set would stay.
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
---@field public handler fun(line: TRB.Classes.ThresholdLine)? # The snowflake that replaces the generic rules
---@field public isUntaken boolean?
---@field public isGated boolean? # Whether stealth, a stance, a talent, or an unlearned rank can hide the line
---@field public checksRange boolean
---@field public rangeId integer? # The id its range is cached by, when it has no ranks
---@field public resourceAmount number
---@field public usable boolean? # This pass's usability once a rule has asked; rules read it through IsUsable()
---@field public cooldownUnusable boolean? # The same for IsCooldownUnusable()
---@field public show boolean
---@field public color string? # nil when a color curve owns the line's color
---@field public frameLevel integer
---@field public bar TRB.Classes.ThresholdBar
---@field public state TRB.Classes.ThresholdState
---@field public data TRB.Classes.ThresholdData
---@field public pass TRB.Classes.ThresholdDisplayPass
---@field public isDrawn boolean? # Whether its last draw left it on screen; the drawn* fields hold what that draw read
---@field public drawnScale integer? # nil when no draw stands, such as while a cooldown runs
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

---Colors the line from a curve over its cooldown's remaining time, which a secret value can't be compared against
---directly: the color key at or under `seconds`, the line's current color past it.
---@param seconds number
---@param colorKey string # Key under `colors.threshold`
function TRB.Classes.ThresholdLine:ColorByRemainingCooldown(seconds, colorKey)
	local durationObject = self.snapshot ~= nil and self.snapshot.cooldown:GetDurationObject() or nil
	local colors = self.dictEntry ~= nil and self.dictEntry.colors or nil
	-- A Static line's own color always wins, so the curve would be wasted.
	if durationObject == nil or self.color == nil or (colors ~= nil and colors.colorMode == "static") then
		return
	end
	local beyondColor = self.color
	-- Hidden while unusable, the line still shows inside the window, as the plain comparison does.
	if colors ~= nil and TRB.Functions.Threshold:GetColorMode(colors.unusable) == "hidden" then
		beyondColor = "00000000"
	end
	local settings = self.state.settings
	local curve = TRB.Functions.Color:BuildRemainingTimeCurve(seconds, settings.colors.threshold[colorKey].color, beyondColor)
	if TRB.Functions.Threshold:ApplyThresholdCurveColor(self.spell, self.frame, curve, nil, settings, nil, self.frameLevel, self.pairOffset, false, durationObject, self.cache) then
		self.color = nil
	end
end

---Whether the spell spends combo points. Only the combo point spell classes have the field.
---@return boolean
function TRB.Classes.ThresholdLine:IsComboPointFinisher()
	return self.spell--[[@as TRB.Classes.SpellComboPointThreshold]].comboPoints == true
end

---A combo point finisher with no combo points can't be cast at all.
function TRB.Classes.ThresholdLine:UnusableWithoutComboPoints()
	if self:IsComboPointFinisher() and (self.state.snapshotData.attributes.resource2 or 0) == 0 then
		self:Unusable()
	end
end

---Colors the line from a curve over the live resource, which a secret value can't be compared against directly.
---Set `frameLevel` first when the curve's level isn't "over".
---@param multiplier number # Cost multiple the curve steps at, e.g. 2 for a second cast
---@param baseCost number
function TRB.Classes.ThresholdLine:ApplyCostCurve(multiplier, baseCost)
	local Threshold = TRB.Functions.Threshold
	local Color = TRB.Functions.Color
	local settings = self.state.settings
	local underColor, overColor = Threshold:ResolveThresholdCurveColors(self.spell, settings)
	local curveMaxResource = self.bar.curveMaxResource
	local thresholdCurve = Color:BuildThresholdCurve(multiplier, baseCost, underColor, overColor, curveMaxResource)
	local iconCurve = Color:BuildIconVertexColorCurve(multiplier, baseCost, curveMaxResource)
	local resourceType = self.bar.resourceType or TRB.Data.resource
	if Threshold:ApplyThresholdCurveColor(self.spell, self.frame, thresholdCurve, resourceType, settings, iconCurve, self.frameLevel, self.pairOffset, self:IsUsable(), nil, self.cache) then
		self.color = nil
	else
		self.color = underColor
	end
end
