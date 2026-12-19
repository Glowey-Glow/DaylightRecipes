# Glowey's Recipes

A plugin for Daylight UI on WoW: Forever. It gives you a compact profession window of its own: your recipes with what each costs to make, what it's worth and how likely it is to give a skill point, a crafting queue, and every recipe you don't know yet with where to get it. At vendors, trainers and the Auction House a thin strip shows what to buy or learn.

## Requirements

- Nothing. Daylight UI is optional: without it Host.lua (GloweyLib) stands in for it, and the settings are in /glowey.
- Optional: DaylightMogul, for its Auction House prices. Without it, Glowey's Recipes keeps its own from what you browse or scan, and uses vendor prices where it has none.

With this plugin installed you can turn ForeverRecipes off.

## Installing

Install it from CurseForge (or WowUp), or unzip it into `World of Warcraft\_forever_\Interface\AddOns`. The download has three folders, `DaylightRecipes`, `DaylightRecipes_Data` (Glowey's Recipes: Data, the recipe and source data) and `DaylightRecipes_GatherData` (Glowey's Recipes: Gathering Data); keep all three. Glowey's Recipes loads the two data addons itself (the gathering one only when a gathering page or tooltip first needs it). Make sure all three are ticked in the AddOns list on the character screen, then log in or `/reload`.

## How to use it

Open a profession, or type `/recipes`. Glowey's Recipes' window opens in place of the game's: one column at the left of the screen, the way you left it.

- **Pick a recipe** to see its skill-up chance, the cost of its materials and what it sells for in one line above the craft bar. Press that line or the Details button for its full page beside the list: what you hold of each material, what it's worth on the Auction House, at a vendor or disenchanted, and what it disenchants into.
- **Craft:** set how many (Max fills in all you can make), then Create, or add it to the queue. Roll Up folds the window to its header and one bar while you craft; the bar says what it will make: the next craft in your queue, with Craft Next, or the picked recipe.
- **Your professions:** a chip for each across the title bar, by its abbreviation, and one for Camping; press one to open it. A right-click on a chip has Link to Chat and Unlearn, and the three dots at the end have your alts, your craft cooldowns and tracking.
- **Queue:** what you plan to craft, the materials it needs, and the Auction House prices line with Glowey's Recipes' own scan. The recipe list marks the recipe that gives a skill point cheapest right now.
- **Missing recipes:** open this tab for every recipe of the profession you don't know yet, sorted by the skill it needs. Search by name at the top. Click a recipe for where to get it (trainers, vendors, drops, quests), and click a place for a waypoint (TomTom when it's installed).
- **Vendors, trainers and the Auction House:** a thin strip under their window, only where there is something for you. List shows the items; a press on one buys or learns it. Buy All Needed asks first, with the total. At the Auction House the strip sits at the window's bottom right corner, a press on a line searches for the item, and Check Prices reads what the number you need really costs.
- **The list:** what the crafting queue needs; profession tags narrow it to one profession; each place lists only what is cheapest there and says what it left out; Shift-click removes a line, and the list's last line puts removed items back.
- **Tours:** nothing starts by itself. Plugins → Recipes → Help has Retake Tour, Shop Strip Tour and Enchanting Runs Tour.
- **Route:** the Route tab plans the cheapest way to the next skill cap: one step per recipe, about how many crafts, the materials, and trainers and ranks on the way. Costs from prices up to 3 days old say Estimate; older prices are listed, never added; Check Prices at the Auction House makes them Exact. Gather It Yourself (off by default) plans with gathered materials and shows the counts to gather. `/proflost` opens the Route tab.
- **Professionally Lost is part of Glowey's Recipes now** (Professionally Lost by PinnoWasHere; its code and art used and changed with its author's permission, 2026-12-04). Its settings, specialization picks and disenchant ignore list come over once; a window asks each character to Turn Off and Reload Professionally Lost. Its scanned prices are never read.
- **Prefer Daylight UI's or DaylightMogul's own profession window?** Pick Docked Pane in the settings: the same recipe and Missing pages in a pane on its right, with a tab at the pane's top corner to fold it away.

## Settings

Open the Daylight UI options and go to **Plugins → Recipes**.

## Updates

What's new in each version is in [CHANGELOG.md](CHANGELOG.md).

## Development

The shared code (Host.lua, Hub.lua, Update.lua, ErrorTag.lua, TipFallback.lua) is GloweyLib, in its own repository (`E:\daylight\GloweyLib`). The packager puts it in the zip at `Libs/GloweyLib` (`.pkgmeta` externals, a pinned tag); for local work `Libs\GloweyLib` is a junction to that folder (`New-Item -ItemType Junction -Path Libs\GloweyLib -Target E:\daylight\GloweyLib`). Edit it there, never here, and follow its MINOR rule (its README). `Guide.lua` stays Recipes' own.

## License

Copyright (c) 2026 Glowey. All rights reserved; see [LICENSE](LICENSE.md). Addons of your own may use its public API (`DaylightRecipes.API`). Versions up to and including 3.4.0 were released under the GNU General Public License, version 3 or later, and stay so.

The data is a separate addon in the same download, **Glowey's Recipes: Data** (the `DaylightRecipes_Data` folder), under the GNU General Public License, version 3 only; see [its LICENSE](DaylightRecipes_Data/LICENSE.md) and [its README](DaylightRecipes_Data/README.md) for the format. The recipe, source and disenchant data come from [ForeverRecipes](https://www.curseforge.com/wow/addons/foreverrecipes) by Ismail (GPL-3.0), built from [ForeverDB.app](https://foreverdb.app/) and CMaNGOS Classic DB, and are included unchanged; data from [ForeverDB.net](https://foreverdb.net). Where those have no source for a recipe (many of Forever's own, the reputation ones), and for every profession's camping items, the facts come from [Polestar](https://github.com/fitzforge/polestar) by the Polestar authors (GPL-3.0), generated into `DaylightRecipes_Data/Data/Polestar.lua`. Both are checked against [QuestieDB](https://github.com/Questie/QuestieDB) by the Questie team, used under the GPLv3 terms the Questie team offers (with their caveat that not every historic contributor may agree; see the data's LICENSE), which gives `DaylightRecipes_Data/Data/Corrections.lua`. The gathering data (Glowey's Recipes: Gathering Data, `DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua`: nodes, skinnable creatures, spawn points, fishing and cloth) comes from the GPL-3.0 data files of Professionally Lost by PinnoWasHere, themselves made from [CMaNGOS classic-db](https://github.com/cmangos/classic-db) (GPL-3.0) and ForeverDB.net, with herb and ore positions in Forever's new zones from [GatherLite](https://github.com/wuild/gatherlite) by Wuild (MIT; positions from Wowhead), and skinning and open-water fishing loot recorded by ItemTree's players (ItemTree states no license; included by the owner's decision of 2026-12-10). Routes, specializations and the gathering pages' zone bands (`GatherLanes.lua`) build on Professionally Lost by PinnoWasHere: its code and art, used and changed with its author's permission (2026-12-04; see LICENSE.md). Its guide files are not included. Disenchant yields are the Classic ones, not yet confirmed for WoW: Forever. Without the data addon, Glowey's Recipes still crafts, and its To Learn list says the data is missing or turned off.
