# Notes for AI coding assistants

Glowey's Recipes: Profit is free software under the GNU General Public License, version 3 or later
(`LICENSE.md`). Its author is Glowey.

- It is a plugin for Glowey's Recipes and reads it only through `DaylightRecipes.API` (that addon's
  `API.lua`, which lists every call). Never reach into Glowey's Recipes' own tables: when something
  is missing, add a call to its API (and raise nothing that breaks: `major` stays 1).
- Its saved data is its own (`DaylightRecipesProfitDB`), never Glowey's Recipes'.
- The idea comes from OneForAll's Profit page (Smoergi, GPL-3.0); none of its code is used.
- No live polling: work runs when the tab asks or prices change, a slice a frame, then stops.
- Tests: `python -I Tools/tests/run.py` (needs `pip install lupa`).
