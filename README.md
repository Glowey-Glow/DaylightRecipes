# Glowey's Recipes

A plugin for Daylight UI on WoW: Forever. It gives you a compact profession window of its own: your recipes with what each costs to make, what it's worth and how likely it is to give a skill point, a step-by-step Leveling Guide, a crafting queue, and every recipe you don't know yet with where to get it. At vendors, trainers and the Auction House a thin strip shows what to buy or learn.

## Requirements

- Nothing. Daylight UI is optional: without it Host.lua (GloweyLib) stands in for it, and the settings are in /glowey.
- Optional: DaylightMogul, for its Auction House prices. Without it, Glowey's Recipes keeps its own from what you browse or scan, and uses vendor prices where it has none.
- Optional: Professionally Lost. With it installed, a window asks once which of the two addons does each job (see below).

With this plugin installed you can turn ForeverRecipes off.

## Installing

Install it from CurseForge (or WowUp), or unzip it into `World of Warcraft\_forever_\Interface\AddOns`. The download has three folders, `DaylightRecipes`, `DaylightRecipes_Data` (Glowey's Recipes: Data, the recipe and source data) and `DaylightRecipes_GatherData` (Glowey's Recipes: Gathering Data); keep all three. Glowey's Recipes loads the two data addons itself (the gathering one only when a gathering page or tooltip first needs it). Make sure all three are ticked in the AddOns list on the character screen, then log in or `/reload`.

## How to use it

Open a profession, or type `/recipes`. Glowey's Recipes' window opens in place of the game's: one column at the left of the screen, the way you left it.

- **Pick a recipe** to see its skill-up chance, the cost of its materials and what it sells for in one line above the craft bar. Press that line or the Details button for its full page beside the list: what you hold of each material, what it's worth on the Auction House, at a vendor or disenchanted, and what it disenchants into.
- **Craft:** set how many (Max fills in all you can make), then Create, or add it to the queue. Roll Up folds the window to its header and one bar while you craft; the bar says what it will make: the next craft in your queue, with Craft Next, or the picked recipe.
- **Your professions:** a chip for each across the title bar, by its abbreviation, and one for Camping; press one to open it. A right-click on a chip has Link to Chat and Unlearn, and the three dots at the end have your alts, your craft cooldowns and tracking.
- **Leveling Guide, Materials, Queue:** the cheapest way to your next goal step by step (every step on a recipe that still gives skill points), everything it needs, and what you plan to craft.
- **Missing recipes:** open this tab for every recipe of the profession you don't know yet, sorted by the skill it needs. Search by name at the top. Click a recipe for where to get it (trainers, vendors, drops, quests), and click a place for a waypoint (TomTom when it's installed).
- **Vendors, trainers and the Auction House:** a thin strip under their window, only where there is something for you. List shows the items; a press on one buys or learns it. Buy All Needed asks first, with the total. At the Auction House the strip sits at the window's bottom right corner, a press on a line searches for the item, and Check Prices reads what the number you need really costs.
- **The lists:** Queue List and Guide List keep the crafting queue's needs and the Leveling Guide's apart; profession tags narrow a list to one profession; each place lists only what is cheapest there and says what it left out; Shift-click removes a line, and the list's last line puts removed items back.
- **Tours:** nothing starts by itself. Plugins → Recipes → Help has Retake Tour, Shop Strip Tour and Enchanting Runs Tour.
- **With Professionally Lost installed:** a window asks once which addon does each job (Leveling Guide, Buy Lists, Trainer Panel, the guide line in item tooltips, gathering loot and Farm In on tooltips, lighting its step). Its scanned prices are never read. Nothing changes until you press Apply, nothing of Professionally Lost's is changed, and Put Everything Back in the settings undoes it.
- **Prefer Daylight UI's or DaylightMogul's own profession window?** Pick Docked Pane in the settings: the same recipe and Missing pages in a pane on its right, with a tab at the pane's top corner to fold it away.

## Settings

Open the Daylight UI options and go to **Plugins → Recipes**.

## Updates

What's new in each version is in [CHANGELOG.md](CHANGELOG.md).

## Development

The shared code (Host.lua, Hub.lua, Update.lua, ErrorTag.lua, TipFallback.lua) is GloweyLib, in its own repository (`E:\daylight\GloweyLib`). The packager puts it in the zip at `Libs/GloweyLib` (`.pkgmeta` externals, a pinned tag); for local work `Libs\GloweyLib` is a junction to that folder (`New-Item -ItemType Junction -Path Libs\GloweyLib -Target E:\daylight\GloweyLib`). Edit it there, never here, and follow its MINOR rule (its README). `Guide.lua` stays Recipes' own.

## License

Copyright (c) 2026 Glowey. All rights reserved; see [LICENSE](LICENSE.md). Addons of your own may use its public API (`DaylightRecipes.API`). Versions up to and including 3.4.0 were released under the GNU General Public License, version 3 or later, and stay so.

The data is a separate addon in the same download, **Glowey's Recipes: Data** (the `DaylightRecipes_Data` folder), under the GNU General Public License, version 3 only; see [its LICENSE](DaylightRecipes_Data/LICENSE.md) and [its README](DaylightRecipes_Data/README.md) for the format. The recipe, source and disenchant data come from [ForeverRecipes](https://www.curseforge.com/wow/addons/foreverrecipes) by Ismail (GPL-3.0), built from [ForeverDB.app](https://foreverdb.app/) and CMaNGOS Classic DB, and are included unchanged; data from [ForeverDB.net](https://foreverdb.net). Where those have no source for a recipe (many of Forever's own, the reputation ones), and for every profession's camping items, the facts come from [Polestar](https://github.com/fitzforge/polestar) by the Polestar authors (GPL-3.0), generated into `DaylightRecipes_Data/Data/Polestar.lua`. Both are checked against [QuestieDB](https://github.com/Questie/QuestieDB) by the Questie team, used under the GPLv3 terms the Questie team offers (with their caveat that not every historic contributor may agree; see the data's LICENSE), which gives `DaylightRecipes_Data/Data/Corrections.lua`. The gathering data (Glowey's Recipes: Gathering Data, `DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua`: nodes, skinnable creatures, spawn points, fishing and cloth) comes from the GPL-3.0 data files of Professionally Lost by PinnoWasHere, themselves made from [CMaNGOS classic-db](https://github.com/cmangos/classic-db) (GPL-3.0) and ForeverDB.net, with herb and ore positions in Forever's new zones from [GatherLite](https://github.com/wuild/gatherlite) by Wuild (MIT; positions from Wowhead). The gathering pages' leveling paths and zone bands (`GatherLanes.lua`) are facts from Professionally Lost, used with its author's permission. Disenchant yields are the Classic ones, not yet confirmed for WoW: Forever. Without the data addon, Glowey's Recipes still crafts, and its Missing tab, Leveling Guide and Materials say the data is missing or turned off.
