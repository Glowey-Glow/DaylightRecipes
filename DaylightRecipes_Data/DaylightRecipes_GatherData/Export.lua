-- Glowey's Recipes: Gathering Data. Hands the gathering tables Gather.lua wrote into this addon's
-- namespace to Glowey's Recipes, which loads this addon itself (## LoadOnDemand: 1) the first time a
-- gathering feature needs it, and reads them from this one global. The format is described in
-- DaylightRecipes_Data's README.md ("Gathering data"); `format` goes up only when a table changes
-- shape in a way an older reader would misread.
-- GPL-3.0-only, like the rest of this folder (LICENSE.md).
local _, ns = ...

_G.DaylightRecipesGatherData = { format = 1, tables = ns }
