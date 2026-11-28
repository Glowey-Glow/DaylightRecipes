-- Glowey's Recipes: Data. Hands the tables the files above wrote into this addon's namespace to
-- Glowey's Recipes, which loads after it (its .toc: ## OptionalDeps: DaylightRecipes_Data) and
-- reads them from this one global. The format is described in README.md; `format` goes up only
-- when a table changes shape in a way an older reader would misread.
-- GPL-3.0-only, like the rest of this folder (LICENSE.md).
local _, ns = ...

_G.DaylightRecipesData = { format = 1, tables = ns }
