local _, TRB = ...
if TRB.Data.character.classId ~= 11 then -- Only do this if we are on a Druid!
	return
end

-- Druid runtime (The Burning Crusade Classic). The template installs the bars; the shapeshift form decides which of
-- them show.
local runtime = TRB.Templates.Runtime:Install("druid")

-- Bar text may name the resource bar by its power, too.
runtime.specs.general.anchorNodes.ManaBar = { bar = "primary", node = 1 }

-- Form ids from the client's SpellShapeshiftForm table: Cat 1, Travel 3, Aquatic 4, Bear 5, Dire Bear 8, Swift Flight 27,
-- Flight 29, and Moonkin 31. Tree of Life (2) counts as humanoid, since it spends Mana.
TRB.Functions.Forms:SetNames({
	[1] = "cat",
	[3] = "travel",
	[4] = "aquatic",
	[5] = "bear",
	[8] = "bear",
	[27] = "swiftFlight",
	[29] = "flight",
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

function runtime.OnSpecLoaded()
	TRB.Functions.Forms:Refresh()
end
