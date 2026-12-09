# Notes for AI coding assistants

Glowey's Recipes: Profit is All Rights Reserved (`LICENSE.md`); only its 1.0.0 beta zips were
GPL-3.0-or-later. Its author is Glowey, and its code may be shared with Glowey's other addons and
GloweyLib. Since 5.1.0 it ships inside Glowey's Recipes' download and its source lives in the
DaylightRecipes repo (`DaylightRecipesProfit/`, a git subtree); that repo's `.pkgmeta` packages it.

- It is a plugin for Glowey's Recipes and reads it only through `DaylightRecipes.API` (that addon's
  `API.lua`, which lists every call). Never reach into Glowey's Recipes' own tables: when something
  is missing, add a call to its API (and raise nothing that breaks: `major` stays 1).
- Every price, cost, profit and floor is Glowey's Recipes' (API minor 1: `Worth`, `WorthIt`,
  `MakeOrBuy`, `PlanCost`, `PriceInfo`, `Floors`): never work one out here a second way. Profit keeps
  only the market guesses (`Market.Takes`) and the plan.
- Its saved data is its own (`DaylightRecipesProfitDB`), never Glowey's Recipes'.
- The idea comes from OneForAll's Profit page (Smoergi, GPL-3.0); none of its code or text is used,
  and none may be: OneForAll is GPL, this addon is All Rights Reserved. Never copy in data from
  Glowey's Recipes: Data (GPL-3.0) either: read what's needed through `DaylightRecipes.API`.
- No live polling: work runs when the tab asks or prices change, a slice a frame, then stops.
- Tests: `python -I Tools/tests/run.py` (needs `pip install lupa`).
