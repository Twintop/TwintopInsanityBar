local _, TRB = ...

-- Druid bar types (The Burning Crusade Classic): the Rage and Energy bars the shapeshift forms show. Loads after
-- Core (TRB.Functions.Settings must exist) and before the class runtime and options modules.

TRB.Templates.Settings:RegisterPowerBarType("rage", TRB.Templates.Archetypes.rage)
TRB.Templates.Settings:RegisterPowerBarType("energy", TRB.Templates.Archetypes.energy)
