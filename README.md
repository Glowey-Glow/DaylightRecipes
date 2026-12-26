# Glowey's Recipes

A standalone addon for WoW: Forever that integrates with Daylight UI when it's installed. It gives you a compact profession window of its own: your recipes with what each costs to make, what it's worth and how likely it is to give a skill point, a crafting queue, and every recipe you don't know yet with where to get it. At vendors, trainers and the Auction House a thin strip shows what to buy or learn.

## Requirements

- Nothing. Daylight UI is optional: without it Host.lua (GloweyLib) stands in for it, and the settings are in /glowey.
- Optional: DaylightMogul, for its Auction House prices. Without it, Glowey's Recipes keeps its own from what you browse or scan, and uses vendor prices where it has none.

With it installed you can turn ForeverRecipes off.

## Installing

Install it from CurseForge (or WowUp), or unzip it into `World of Warcraft\_forever_\Interface\AddOns`. The download has four folders: `DaylightRecipes`, `DaylightRecipes_Data` (Glowey's Recipes: Data, the recipe and source data), `DaylightRecipes_GatherData` (Glowey's Recipes: Gathering Data) and `DaylightRecipesProfit` (Glowey's Recipes: Profit, the Profit tab). Keep the first three; Profit can be turned off in the AddOns list. Glowey's Recipes loads the two data addons itself (the gathering one only when a gathering page or tooltip first needs it). Make sure the folders you use are ticked in the AddOns list on the character screen, then log in or `/reload`.

## How to use it

Open a profession, or type `/recipes`. Glowey's Recipes' window opens in place of the game's: one column at the left of the screen, the way you left it. It closes when a fight starts and doesn't open until it ends.

- **Pick a recipe** to see its skill-up chance, the cost of its materials and what it sells for in one line above the craft bar. Press that line or the Details button for its full page beside the list: what you hold of each material, what it's worth on the Auction House, at a vendor or disenchanted, and what it disenchants into.
- **Craft:** set how many (Max fills in all you can make), then Create, or add it to the queue. Roll Up folds the window to its header and one bar while you craft; the bar says what it will make: the next craft in your queue, with Craft Next, or the picked recipe.
- **Your professions:** an icon for each across the title bar, its name in the tooltip, and one for Camping; press one to open it. A right-click on one has Link to Chat and Unlearn. The professions icon at the end opens the Professions page: your alts, craft cooldowns and tracking.
- **Queue:** what you plan to craft, the materials it needs with what each still to buy costs, and the Auction House prices line with Glowey's Recipes' own scan. Pop Out List (or `/recipes list`) puts the materials in a small window that stays up in a fight. The recipe list marks the route's recipe to craft now.
- **To Learn:** the switch beside the search box lists every recipe of the profession you don't know yet, sorted by the skill it needs. Search by name at the top. Click a recipe for where to get it (trainers, vendors, drops, quests), and click a place for a waypoint (TomTom when it's installed).
- **Vendors, trainers and the Auction House:** a thin strip under their window, only where there is something for you. List shows the items; a press on one buys or learns it. Buy All Needed asks first, with the total. At the Auction House the strip sits at the window's bottom right corner, a press on a line searches for the item, and Check Prices reads the listings and estimates what the number you need costs now.
- **The list:** what the crafting queue needs; profession tags narrow it to one profession; each place lists only what is cheapest there and says what it left out; Shift-click removes a line, and the list's last line puts removed items back.
- **Tours:** nothing starts by itself. Help, in the settings below, has Retake Tour, Shop Strip Tour, Enchanting Runs Tour and Route Tour.
- **Route:** the Route tab plans the cheapest way to the next skill cap: one step per recipe, about how many crafts, the materials, and trainers and ranks on the way. Costs with an Auction House price in them say Estimate, even right after Check Prices reads the listings; Exact stands only where there is none. Prices over 3 days old are listed, never added. Gather It Yourself (off by default) plans with gathered materials and shows the counts to gather, the parts to make for the route (Still to Make) and the best zones (Where to Farm). `/proflost` opens the Route tab.
- **Other looks,** each off until turned on in the settings: Blizzard Layout and New Layout (Preview) under Profession Window, and Card Look (Preview), a group of its own with Card Style (Standard or Bold), Materials View and Chance View. Pick a Look, in the settings and What's New, shows a sample of each look for the window and the popped-out list, picked with a click; one Finish saves the picks for all characters.
- **Professionally Lost is part of Glowey's Recipes now** (Professionally Lost by PinnoWasHere; its code and art used and changed with its author's permission, 2026-12-04). Its settings, specialization picks and disenchant ignore list come over once; a window asks each character to Turn Off and Reload Professionally Lost. Its scanned prices are never read.
- **Prefer Daylight UI's or DaylightMogul's own profession window?** Pick Docked Pane in the settings: the same recipe and To Learn pages in a pane on its right, with a tab at the pane's top corner to fold it away.

## Settings

With Daylight UI: its options > **Plugins > Glowey's Recipes > Recipes** (**Plugins > Glowey's > Recipes** on a Daylight UI before 3.0.1 with another of Glowey's addons). Without it: the Glowey's Addons window (**/glowey**).

## Updates

What's new in each version is in [CHANGELOG.md](CHANGELOG.md).

## Development

The shared code (Host.lua, Hub.lua, Update.lua, ErrorTag.lua, TipFallback.lua) comes from the GloweyLib repository. The packager puts it in the zip at `Libs/GloweyLib` (`.pkgmeta` externals, a pinned tag). Edit it in that repository, never here, and follow its MINOR rule (its README). `Guide.lua` stays Recipes' own.

## License

Copyright (c) 2026 Glowey. All rights reserved; see [LICENSE](LICENSE.md). Addons of your own may use its public API (`DaylightRecipes.API`). Versions up to and including 3.4.0 were released under the GNU General Public License, version 3 or later, and stay so.

The data is a separate addon in the same download, **Glowey's Recipes: Data** (the `DaylightRecipes_Data` folder), under the GNU General Public License, version 3 only; see [its LICENSE](DaylightRecipes_Data/LICENSE.md) and [its README](DaylightRecipes_Data/README.md) for the format. The recipe, source and disenchant data come from [ForeverRecipes](https://www.curseforge.com/wow/addons/foreverrecipes) by Ismail (GPL-3.0), built from [ForeverDB.app](https://foreverdb.app/) and CMaNGOS Classic DB, and are included unchanged; data from [ForeverDB.net](https://foreverdb.net). Where those have no source for a recipe (many of Forever's own, the reputation ones), and for every profession's camping items, the facts come from [Polestar](https://github.com/fitzforge/polestar) by the Polestar authors (GPL-3.0), generated into `DaylightRecipes_Data/Data/Polestar.lua`. Both are checked against [QuestieDB](https://github.com/Questie/QuestieDB) by the Questie team, used under the GPLv3 terms the Questie team offers (with their caveat that not every historic contributor may agree; see the data's LICENSE), which gives `DaylightRecipes_Data/Data/Corrections.lua`. Trainer skills and fees, more recipe sources, the stock vendors sell materials in, and Forever's new creatures, nodes, cloth and bonus materials: Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). Changed: only what the other data lacks or has otherwise, in its form. The open world's bankers (`DaylightRecipes_Data/Data/Banks.lua`) and some NPC names and places come from TrinityCore's Forever world database (GPL-2.0-or-later); the bankers' places players recorded: Data from Efficient Games, as above. The vendors of tools come from ForeverDB.net, limited vendor stock from CMaNGOS classic-db (GPL-3.0) where ForeverRecipes lists the same vendor, and the trainers that teach only one specialization's recipes from ForeverRecipes. The data's LICENSE names the source of every file. The gathering data (Glowey's Recipes: Gathering Data, `DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua`: nodes, skinnable creatures, spawn points, fishing and cloth) comes from the GPL-3.0 data files of Professionally Lost by PinnoWasHere, themselves made from [CMaNGOS classic-db](https://github.com/cmangos/classic-db) (GPL-3.0) and ForeverDB.net, with herb and ore positions in Forever's new zones from [GatherLite](https://github.com/wuild/gatherlite) by Wuild (MIT; positions from Wowhead), and skinning and open-water fishing loot recorded by ItemTree's players (ItemTree states no license; included by the owner's decision of 2026-12-10). Routes, specializations and the gathering pages' zone bands (`GatherLanes.lua`) build on Professionally Lost by PinnoWasHere: its code and art, used and changed with its author's permission (2026-12-04; see LICENSE.md). Its guide files are not included. Disenchant yields are the Classic ones, not yet confirmed for WoW: Forever. Without the data addon, Glowey's Recipes still crafts, and its To Learn list says the data is missing or turned off.
