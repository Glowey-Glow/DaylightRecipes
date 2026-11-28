# Notes for AI coding assistants

Glowey's Recipes: Profit is All Rights Reserved (`LICENSE.md`); only its 1.0.0 beta zips were
GPL-3.0-or-later. Its author is Glowey, and its code may be shared with Glowey's other addons and
GloweyLib.

- It is a plugin for Glowey's Recipes and reads it only through `DaylightRecipes.API` (that addon's
  `API.lua`, which lists every call). Never reach into Glowey's Recipes' own tables: when something
  is missing, add a call to its API (and raise nothing that breaks: `major` stays 1).
- Its saved data is its own (`DaylightRecipesProfitDB`), never Glowey's Recipes'.
- The idea comes from OneForAll's Profit page (Smoergi, GPL-3.0); none of its code or text is used,
  and none may be: OneForAll is GPL, this addon is All Rights Reserved. Never copy in data from
  Glowey's Recipes: Data (GPL-3.0) either: read what's needed through `DaylightRecipes.API`.
- No live polling: work runs when the tab asks or prices change, a slice a frame, then stops.
- Tests: `python -I Tools/tests/run.py` (needs `pip install lupa`).
