# Glowey's Recipes

**A profession window that levels you up:** your recipes, a step-by-step Leveling Guide, a crafting queue, and what to buy or learn at the vendor, the Auction House and the trainer, all in the Daylight UI look.

By Glowey. A standalone addon that **integrates with Daylight UI** when it's installed: its pages sit in Daylight UI's options window, in its look, and ride in its profiles (not part of Daylight UI itself: report its bugs here, not to Daylight UI). Without Daylight UI, its settings are in the Glowey's Plugins window (**/glowey**, or Options > AddOns). It keeps its own Auction House prices, uses **DaylightMogul**'s when Mogul is loaded, and can use Auctionator's, TSM's, AuctionMaster's, AHDB's, Auctioneer's, ForeverForge Auction's or Oribos Exchange's instead. With it installed you can turn ForeverRecipes off.

---

## New in 4.0.0
- **Gathering pages:** Herbalism, Mining, Skinning and Fishing each get a page with where to level now (zones picked by the spawns that still give you points, for your level and faction), **In This Zone** (what your gathering professions find where you are, and what your guides still need from it), **Plan Another Zone**, and a gathering **Leveling Guide** band by band. A **Gather** chip puts all of them on one page.
- **Pin to Minimap:** right-click a zone or material for the game's own map pin on its busiest spot; **Clear Pin** takes it away.
- **Gathering loot in tooltips:** creatures you can skin, herbs, ore veins and fishing pools say what your professions get from them, in the color of your skill. Raw materials get a **Farm In** line with their best zone, also on the Materials tab.
- **Gather It Yourself** (an option): the Leveling Guide prefers recipes whose materials you can gather yourself.
- **Disenchanting:** a Disenchant step on Enchanting's Leveling Guide while it still gives points, and a **Disenchant page** listing every piece of gear in your bags with what it's worth disenchanted, at a vendor and on the Auction House. One item a press, never in a fight, never gear in an equipment set.
- **Enchant Next**, a key binding that puts the guide's current enchant on the item in the slot; the slot's picker now lists the gear you wear too.
- **Learn Pattern:** a recipe item already in your bags is learned from there, right on the guide's step.
- **Shared With** on the Materials tab, and **Sold in This Zone** on the Missing tab.
- **Corrected for WoW Forever:** 114 recipes now show the skill Forever's trainers really teach them at (most 25 to 45 points earlier), and 80 trainer costs are fixed, shown at full price before any reputation discount.
- **Recipe tooltips** name your characters in full, first and last name, in Known By and Can Learn, and say **Unlearned on Account** when no one on your account knows the recipe.
- **Tooltips beside the window:** the Recipes window's and pane's tooltips open next to it, never over it, at any UI scale (with room kept for Glowey's Gear's comparison).
- **Professionally Lost:** a short tour of what Glowey's Recipes now does itself; Professionally Lost's scanned prices are no longer read. Prices come from your Auction House addon or Glowey's Recipes' own browsing and scan.
- Scroll bars can be dragged, and money shows in Daylight UI's own coins.
- **Faster login, less memory:** the data is now its own addon, **Glowey's Recipes: Data**, with the gathering data as **Glowey's Recipes: Gathering Data**, in the same download: keep all three folders ticked. Glowey's Recipes loads them itself, the gathering data only when you first need it (login reads 0.43 MB less).
- In the AddOns list, Recipes and its data addons sit under one **Glowey's Addons** heading.
- **Mastercraft is no longer supported** (it was deemed predatory); if it's installed you're told once per login to remove it.
- **License:** from 4.0.0 Glowey's Recipes is All Rights Reserved (free to download and play; your addons may still use its API). Versions up to 3.4.0 were GPL-3.0 and stay so; the data addons stay GPL-3.0. Help > Credits and Licenses names where the data comes from.

---

## The window
Open any profession and Glowey's Recipes' window takes the place of the game's (and Daylight UI's or Mogul's): one compact column at the left of the screen, out of the way of your character. It opens the way you left it.
- **Compact, with details on demand:** the picked recipe's chance, cost and sale value are one line above the craft bar. The **Details** button (or a press on that line) slides its full page out beside the list. Drag the bottom edge to make the window taller.
- **Roll Up** folds the window to its header and one bar while you craft. The bar says what it acts on: what is being made (with Stop), else the next craft in your queue (with **Craft Next**), else the picked recipe.
- **Your professions across the title bar:** a chip for each, by its abbreviation, the open one lit with its skill; press another to open it. Herbalism, Skinning and Fishing open their own page (skill, rank, where to train next), and a **Camping** chip lists every profession's camping items. A right-click on a chip has **Link to Chat** and **Unlearn** (Unlearn asks first); the three dots at the end have your alts' professions (see what each alt knows), your craft cooldowns and your tracking spells.
- **Blizzard Layout** (an option): the window laid out like the game's own profession window instead, your professions as tabs down its left side with Alts, Cooldowns and Tracking as pages, the recipe always on the right.
- **Swap button** beside the X: switch to the game's profession window and back any time.
- **Recipes:** search, "Can Make" and "Skill-ups" filters, folding categories and how many you can make. The picked recipe shows its skill-up chance, what its materials cost and what you hold of them (bags, bank, mail, alts), what it's worth, and Create, Max and Queue (Max fills in all you can make).
- **Leveling Guide:** pick your goal (150, 225, 300) and what the route aims for (cheapest materials, or after vendoring, disenchanting or selling what you make). Every step uses a recipe that is orange or yellow at that skill, whatever the goal; for recipes you know, the game's own color decides. The step you're on comes as a card: what to make and how many, its materials, and Make / Queue / Show Recipe, with other recipes that give points under Alternates. Then every next step, numbered, with when to train each rank, and the rods and tools you'll need made along the way. The step you're on glows, and so does its recipe in the list.
- **Materials:** everything the route needs, what you hold, and what's left to buy.
- **Queue:** queue recipes from anywhere, then "Craft Next".
- **Missing:** every recipe you don't know yet, where to get it (checked against QuestieDB), nearest first, with waypoints, including reputation recipes ("Nightclaw Druids: Friendly (Current Rep: Neutral)", in the game's reputation colors).
- `/recipes` opens it on your last profession, even away from a crafting station.

## Where you shop and train
A thin strip docks flush to the window you are at, and only where there is something for you: at a vendor that sells nothing you need, nothing shows.
- **Vendor:** how many of the items you need this vendor sells and what they cost. **List** opens the list: press a line to buy that item at once, exactly the number you need. **Buy All Needed** asks first, with the total, and buys what your gold, the vendor's stock and your bags allow.
- **Auction House:** a compact strip at the window's bottom right corner with what is still to buy there. **Check Prices** reads how many are for sale at each price, so a line shows what the number you need really costs. Press a line to search for it. One click makes an Auctionator shopping list when Auctionator is installed.
- **Trainer:** only the recipes your Leveling Guide recommends that you can learn here now, their cost, and **Learn All Recommended**.
- **Each place lists what is cheapest there:** the vendor's strip leaves out what the Auction House sells for less, and the other way round, with a line saying how many and why. **Queue List** and **Guide List** keep the crafting queue's needs and the Leveling Guide's apart, profession tags narrow a list to one profession, and Shift-click removes a line.
- The lists count what this character has in bags, bank and mail, and what you just bought at the Auction House; an alt's stock is a note.

## Enchanting
Drag a cheap item into the slot and level on it: enchant after enchant, with the game's "replace the enchant?" answered for you (Auto-replace, a switch).

## Around the game
- **Item tooltips:** what uses a material, what your guides need of it, and for a recipe who on your account knows it and who could learn it, in class colors, with the skill still needed.
- **Recipes marked at vendors:** a small square on any recipe a vendor sells that you or an alt on this server can learn, bright when you can learn it now.
- **Trainer reminders** in chat when a skill-up opens new recipes or you reach your rank's cap, and an update alert when a newer version is out.
- **Controller support:** the whole window, the strips and the tours work with a controller.
- **Docked Pane:** prefer Daylight UI's or Mogul's own profession window? The same recipe, guide and Missing pages sit in a pane beside it, with the enchanting slot too. Beside Daylight UI 2.1.2's window, which shows cost and profit itself, the pane leaves those to it.

## Professionally Lost
With Professionally Lost installed, a window asks once which of the two addons does each job: Leveling Guide, Buy Lists, Trainer Panel, the guide line in item tooltips, gathering loot and Farm In on tooltips, and lighting its step in your recipe list. Glowey's Recipes never reads Professionally Lost's scanned prices. Nothing changes until you press Apply, nothing of Professionally Lost's is ever changed, and **Put Everything Back** in the settings undoes it at once. Glowey's Recipes works fully without it.

---

## In your language
Glowey's Recipes speaks German, French, Spanish, Russian, Korean and Simplified Chinese (machine drafts, corrections welcome; words the game already translates use the game's own wording), and shows recipe, item, profession, zone and quest names in your game's language.

---

## Settings
Daylight UI options > **Plugins > Recipes**. Help there has the tours, What's New, Credits and Licenses, and **Revert to** the profession window you had. Window opacity follows Daylight UI's, or set your own there.

---

*Glowey's Recipes: All rights reserved (versions up to 3.4.0 were GPL-3.0 and stay so). Its data ships in the same download as a separate addon, Glowey's Recipes: Data (GPL-3.0): recipe and source data from ForeverRecipes by Ismail (GPL-3.0); data from ForeverDB.net (https://foreverdb.net); more recipe sources, reputation and camping data from Polestar (GPL-3.0); source corrections and additions from QuestieDB (under the Questie team's GPLv3 terms); gathering, spawn, fishing and cloth data from Professionally Lost's GPL-3.0 data files by PinnoWasHere, made from CMaNGOS classic-db (GPL-3.0) and ForeverDB.net, with herb and ore positions in Forever's new zones from GatherLite by Wuild (MIT; positions from Wowhead); the gathering pages' leveling paths and zone bands are facts from Professionally Lost, used with its author's permission. Keep all three folders, DaylightRecipes, DaylightRecipes_Data and DaylightRecipes_GatherData.*
