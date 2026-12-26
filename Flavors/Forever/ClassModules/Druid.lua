local _, TRB = ...
if TRB.Data.character.classId ~= 11 then -- Only do this if we are on a Druid!
	return
end

-- Druid runtime (World of Warcraft: Forever). The template installs the bars; the shapeshift form, which decides which of
-- them show, and the charges Eclipse stores are layered on top.
local runtime = TRB.Templates.Runtime:Install("druid")
local general = runtime.specs.general

local BarText = TRB.Functions.BarText
local Bar = TRB.Functions.Bar
local nodeKeys = Bar.nodeKeys

-- Bar text may name the resource bar by its power, too.
general.anchorNodes.ManaBar = { bar = "primary", node = 1 }

-- Form ids confirmed on the beta: Bear 5, humanoid nil. Cat, Travel, Aquatic, and Moonkin follow retail's numbering.
TRB.Functions.Forms:SetNames({
	[1] = "cat",
	[3] = "travel",
	[4] = "aquatic",
	[5] = "bear",
	[8] = "bear",
	[31] = "moonkin",
	[32] = "moonkin",
	[33] = "moonkin",
	[34] = "moonkin",
	[35] = "moonkin",
}, "humanoid")

-- A new form re-evaluates the form hide conditions and re-parents the bar text.
TRB.Functions.Forms:OnChange(function()
	TRB.Functions.BarVisibility:MarkDirty()
	if TRB.Data.barConstructedForSpec == nil or TRB.Data.snapshotData == nil or TRB.Data.snapshotData.snapshots == nil then
		return
	end
	TRB.Functions.Class:TriggerResourceBarUpdates()
	TRB.Functions.Castbar:SyncEnabledState()
end)

-- The buff that counts Eclipse's stored charges.
local eclipse ---@type TRB.Classes.SnapshotBuff
-- Whether the Eclipse talent's absence hides the bar in the current layout; nil until the bars are first built.
local isEclipseHidden = nil

---@param cache TRB.Classes.SpecCache
---@param spells TRB.Classes.Forever.Druid.GeneralSpells
function runtime.InitializeCache(cache, spells)
	eclipse = cache.snapshotData.snapshots[spells.eclipse.id].buff
end

---@param spells TRB.Classes.Forever.Druid.GeneralSpells
function runtime.OnSpecLoaded(spells)
	TRB.Functions.Forms:Refresh()
	-- The maximum never changes, so its text is set once.
	local maxStacks = spells.eclipse.maxStacks
	TRB.Data.lookup["$eclipseStacksMax"], TRB.Data.lookupLogic["$eclipseStacksMax"] = tostring(maxStacks), maxStacks
end

general.validVariables["$eclipseStacksMax"] = true

---@return integer
local function GetStoredCharges()
	return eclipse.isActive and eclipse.applications or 0
end

---Corrects the counted charges and time from the Eclipse aura, which reads only out of combat; nil before the spell set loads.
---@param endWhenMissing boolean
---@return string?
local function SyncEclipseFromAura(endWhenMissing)
	local spells = TRB.Data.spellsData and TRB.Data.spellsData.spells --[[@as TRB.Classes.Forever.Druid.GeneralSpells?]]
	if spells == nil or isEclipseHidden == nil then
		return nil
	elseif isEclipseHidden then
		return "gated"
	end
	local result = eclipse:SyncCustomFromPlayerAura({ spells.eclipse.attributes.auraId }, endWhenMissing)
	if result == "copied" or result == "ended" then
		BarText:MarkLookupDirty()
	end
	return result
end

local eclipseSync = TRB.Classes.AuraSync:New(SyncEclipseFromAura)

---Draws the stored charges, each in its own color unless an indicator claims the fill.
---@param pass TRB.Templates.BarPass
---@param group TRB.Classes.BarGroup
function general.barPainters.eclipse(pass, group)
	if isEclipseHidden then
		return
	end
	local stored, max = GetStoredCharges(), group.maxNodes
	if Bar:IsGroupHeld(group, max, stored) then
		return
	end
	local ownColors, colors, isFillClaimed = pass.specSettings.colors.bars.eclipse, pass.colors.eclipseBar, pass.claimed.eclipseBar.bar
	for x = 1, max do
		local node, fill = group:GetNode(x), colors.bar
		if node then
			if not isFillClaimed then
				fill = ownColors.nodeColors[nodeKeys.charge[(ownColors.sameColor and stored >= x) and stored or x]]
			end
			Bar:SetBarNodeValue(pass.settings, nodeKeys.eclipse[x], node, stored >= x and 1 or 0, 1)
			Bar:PaintNode(node, "eclipseBar", fill, colors.border, colors.background)
		end
	end
	Bar:HoldGroup(group, max, stored)
end

function runtime.OnBarsBuilt()
	isEclipseHidden = Bar:IsBarTalentGatedHidden("eclipse")
end

---Follows the Eclipse talent, which the template lays the bars out for, and drops charges it no longer backs.
function runtime.CheckClassCharacter()
	local isHidden = Bar:IsBarTalentGatedHidden("eclipse")
	if isHidden ~= isEclipseHidden then
		isEclipseHidden = isHidden
		if isHidden and eclipse.isActive then
			eclipse:Reset(nil, true)
			BarText:MarkLookupDirty()
		end
		-- A login's sync ran while the bar was hidden, so a talent the cache resolved late needs its own read.
		if not isHidden then
			eclipseSync:SyncNow()
		end
	end
	eclipseSync:OnCheckCharacter()
end

---@param currentTime number
function runtime.UpdateClassSnapshot(currentTime)
	if eclipse.isActive then
		eclipse:GetRemainingTime(currentTime)
		if not eclipse.isActive then
			BarText:MarkLookupDirty()
		end
	end
end

---@param pass TRB.Templates.BarPass
function runtime.UpdateClassAudio(pass)
	if isEclipseHidden == false then
		TRB.Functions.AudioCues:UpdateCounter(pass.specSettings, pass.snapshotData, "eclipse", GetStoredCharges())
	end
end

---A finished Wrath of any rank stores Eclipse charges and restarts their timer; a finished Starfire spends one.
---@param spellId integer?
function runtime.OnSpellCastSucceeded(spellId)
	if isEclipseHidden ~= false or spellId == nil or issecretvalue(spellId) then
		return
	end
	local castSpells = TRB.Data.spellsData.spellsById[spellId]
	if castSpells == nil then
		return
	end
	local spells = TRB.Data.spellsData.spells --[[@as TRB.Classes.Forever.Druid.GeneralSpells]]
	local currentTime = GetTime()
	if tContains(castSpells, spells.wrath) then
		-- Charges that ran out since the last tick start over instead of growing.
		eclipse:GetRemainingTime(currentTime)
		local spell = spells.eclipse
		eclipse:AddStackOrInitializeCustom(spell.duration, currentTime, true, math.min(spell.attributes.chargesPerWrath, spell.maxStacks - GetStoredCharges()))
		-- AddStack's own read returns the time cached for this timestamp, from before the restart.
		eclipse:GetRemainingTime(currentTime, nil, true)
		BarText:MarkLookupDirty()
	elseif tContains(castSpells, spells.starfire) then
		eclipse:GetRemainingTime(currentTime)
		if eclipse.isActive then
			eclipse:RemoveStack()
			BarText:MarkLookupDirty()
		end
	end
end
