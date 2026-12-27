# Glowey's Recipes

**A profession window that levels you up:** your recipes with their skill-up chance, cost and value, a crafting queue, every recipe you don't know yet, and what to buy or learn at the vendor, the Auction House and the trainer, all in the Daylight UI look.

By Glowey. A standalone addon that **integrates with Daylight UI** when it's installed: its pages sit in Daylight UI's options window, in its look, and ride in its profiles (not part of Daylight UI itself: report its bugs here, not to Daylight UI). Without Daylight UI, its settings are in the Glowey's Addons window (**/glowey**, or Options > AddOns). It keeps its own Auction House prices, uses **DaylightMogul**'s when Mogul is loaded, and can use Auctionator's, TSM's, AuctionMaster's, AHDB's, Auctioneer's, ForeverForge Auction's or Oribos Exchange's instead. With it installed you can turn ForeverRecipes off.

---

## New in 5.9.0
- **Card Look:** now the look Recipes starts with. A look picked with Finish in **Pick a Look** stays, and the window from before is there as **Compact Layout**.
- **Alts on the Route Tab:** which alt can assist and through which step, based on skill and known recipes. A material to gather shows the zone, its levels and whether the alt's level is high enough.
- **Send Gathering List** and **Send Pre-Craft List:** ask an alt for what it can gather or make for the route. Both characters see the progress, and the queue doesn't buy it twice.
- **Mark as Sent:** the alt mails the items by hand, then marks them. Mail from the alt counts as arrived when taken.
- **Plan With Alts** (off by default, under Gather It Yourself): the route also counts what alts can gather or make.
- **Stage Materials:** a button at the character's own bank that withdraws what the routes and the queue need and deposits crafting materials they don't. It checks for space first, moves whole stacks, and stops when the bank closes or a fight starts.
- **Auction House:** with no room beside it, an open Card Look window rolls up to its bar until the Auction House closes.
- **Blizzard Layout:** turning it on now turns Card Look and New Layout off.
- **Daylight UI 3.2:** its Undo button no longer switches Daylight UI's own profession window off for good after a change to Docked Pane.

## The window
Open any profession and Glowey's Recipes' window takes the place of the game's (and Daylight UI's or Mogul's), at the left of the screen. It opens the way you left it. Drag the bottom edge to make it taller.
- **Card Look** (the look it starts with): pages as cards, with a recipe's or route step's details beside the list, in the **Card Style** Standard or Bold. A **Materials** tab lists what the queue or the whole route needs and where to get it, and the chance of a skill point is a graph you drag along. With no room beside the Auction House, the open window rolls up to its bar until the Auction House closes.
- **Compact Layout** (a choice in Pick a Look): one narrow column, out of the way of your character. The picked recipe's chance, cost and sale value are one line above the craft bar. The **Details** button (or a press on that line) slides its full page out beside the list.
- **New Layout** (an option): the compact window, where a picked route step shows its crafts, chance of a skill point, materials, costs and where to get its pattern; each recipe in the list also shows the skill it needs, where it comes from and how many your bags make.
- **Blizzard Layout** (an option): the window laid out like the game's own profession window, a **Professions** tab on top and your professions as tabs down its left side, the recipe always on the right. Turning it on turns Card Look and New Layout off.
- **Pick a Look** (in the options and What's New): a sample of each look for the window and the popped-out list, picked with a click. A click on a **Materials View** or **Chance View** picks Bold too. One Finish saves the picks for all characters.
- **Roll Up** folds the window to its header and one bar while you craft. The bar says what it acts on: what is being made (with Stop), else the next craft in your queue (with **Craft Next**), else the picked recipe.
- **Professions across the title bar:** each profession's icon (its name in the tooltip), the open one lit with its skill; press another to open it. Herbalism, Skinning and Fishing open their section of the **Gathering** page (skill, rank, where to train next, leveling guide, camping items and zones), and a **Camping** chip lists every profession's camping items. A right-click on a chip has **Link to Chat** and **Unlearn** (Unlearn asks first). The professions icon at the end opens the **Professions** page: a card per profession with its skill and its spells (tracking on or off), **Unlearn**, a **Character** picker with each alt's professions (and what each alt knows), and **Cooldowns** and **Disenchant**.
- **Swap button** beside the X: switch to the game's profession window and back any time.
- **Recipes:** search, "Can Make" and "Skill-Ups" filters, folding categories and how many you can make. The picked recipe shows its skill-up chance, what its materials cost and what you hold of them (bags, bank, mail, alts), what it's worth, and Create, Max and Queue (Max fills in all you can make).
- **Route:** the cheapest way to the next skill cap, one step per recipe, with trainers and ranks on the way. **Mark the Route Step** marks the recipe to craft now in the list. Costs with an Auction House price in them say **Estimate**, even right after **Check Prices** reads the listings; **Exact** stands only where there is none. Prices over 3 days old are never added. **Gather It Yourself** (off by default) shows counts to gather instead of their gold, the parts your profession makes for the route (**Still to Make**) and the best zone for each material (**Where to Farm**). Every tool a step needs, Enchanting's rods included, comes before that step, bought or made. A pattern paid in items offers its cheapest or its nearest seller. **Use Disenchants** (off by default) shortens Enchanting's shopping list: it counts the materials expected from disenchanting planned crafts and gear in the bags.
- **Alts:** the Route tab shows which alt can assist and through which step, by its skill and known recipes. **Send Gathering List** and **Send Pre-Craft List** give an alt what it can gather or make for the route; a gathering zone says if the alt's level is high enough. A fish is offered only when the alt's Fishing is surely enough. The alt finds a Gathering List on its **Gathering** page and a Pre-Craft List on its **Professions** page (with the **Docked Pane**, both on its Route tab), mails the items by hand and presses **Mark as Sent**. Both characters see the progress, and what an alt is still getting isn't bought twice. Mail from the alt counts when taken; **Mark as Received** adds what came another way. **Plan With Alts** (off by default, under Gather It Yourself) also counts what alts can gather or make in the route, fish left out.
- **Queue:** queue recipes from anywhere, then "Craft Next". A **Profession** menu shows one profession's entries or all of them. Each material still to buy shows its price, with a total under the list. **Pop Out List** puts the materials in a small window (**Farm**, **Vendor** and **AH**) that stays up in a fight, as a Full List, a Slim Tracker or an Icon Grid. The page also has the Auction House prices line and Glowey's Recipes' own scan.
- **To Learn:** a switch beside the search box lists every recipe you don't know yet, where to get it (checked against QuestieDB), nearest first, with waypoints, including reputation recipes ("Nightclaw Druids: Friendly (Current Rep: Neutral)", in the game's reputation colors).
- **Blacklist:** **Ignore Camping Crafts** leaves camping items and camp station recipes out of suggestions; **Farming Blacklist** keeps chosen zones and materials out of farming suggestions, per character.
- `/recipes` opens it on your last profession, even away from a crafting station; `/recipes list` opens the popped-out list. The window closes when a fight starts and doesn't open until it ends.

## Where you shop and train
A thin strip docks flush to the window you are at, and only where there is something for you: at a vendor that sells nothing you need, nothing shows.
- **Vendor:** how many of the materials your crafting queue needs this vendor sells and what they cost. **List** opens the list: press a line to buy that item at once, exactly the number you need. **Buy All Needed** asks first, with the total, and buys what your gold, the vendor's stock and your bags allow.
- **Auction House:** a compact strip at the window's bottom right corner with what is still to buy there. **Check Prices** reads how many are for sale at each price, so a line shows what the number you need would cost at the listings just read, as an estimate. Press a line to search for it. One click makes an Auctionator shopping list when Auctionator is installed.
- **Trainer:** your profession's next rank once you're at your cap, its cost, and **Learn All Recommended**.
- **Each place lists what is cheapest there:** the vendor's strip leaves out what the Auction House sells for less, and the other way round, with a line saying how many and why. Profession tags narrow the list to one profession, and Shift-click removes a line.
- The lists count what this character has in bags, bank and mail, and what you just bought at the Auction House; an alt's stock is a note.

## Enchanting
Drag a cheap item into the slot and level on it: enchant after enchant, with the game's "replace the enchant?" answered for you (**Auto-Replace**, a switch).

## Around the game
- **Stage Materials:** a button under the character's own bank. One press withdraws the materials the routes and the queue need, and deposits crafting materials that no route, queued recipe or open list for an alt uses. It checks the space in the bags and the bank first, and what doesn't fit stays put. Only whole stacks move, and it stops when the bank closes or a fight starts. The Account Bank isn't touched.
- **Item tooltips:** what uses a material, and for a recipe who on your account knows it and who could learn it, in class colors, with the skill still needed.
- **Gathering Loot in Tooltips:** on creatures, herbs, ore veins and fishing pools, what your gathering professions get.
- **Recipes marked at vendors:** a small square on any recipe a vendor sells that you or an alt on this server can learn, bright when you can learn it now.
- **Trainer reminders** in chat when a skill-up opens new recipes or you reach your rank's cap, and an update alert when a newer version is out.
- **Controller support:** the whole window, the strips and the tours work with a controller.
- **Docked Pane:** prefer Daylight UI's or Mogul's own profession window? The same recipe and To Learn pages sit in a pane beside it, with the enchanting slot too. Beside Daylight UI's window (2.1.2 or later), which shows cost and profit itself, the pane leaves those to it.

## Professionally Lost
Professionally Lost by PinnoWasHere is part of Glowey's Recipes now, with its author's permission. Its settings, specialization picks and disenchant ignore list come over once; each character is asked to **Turn Off and Reload** Professionally Lost. `/proflost` opens the Route tab.

## Profit
**Glowey's Recipes: Profit** comes in the same download, as its own addon. Its **Profit** tab lists the open profession's recipes that sell on the Auction House for more than their materials, above the **Profit Floors** (20% and 25s per craft, from prices seen on 3 of the last 14 days). **Best Profit** shows the top three from prices at most a day old. It plans crafts for a share of the gold carried and queues the plan in one click. Costs with an Auction House price in them say **Estimate**; **Check Prices** reads the listings and works the plan out again. Turn it off in the AddOns list to hide the tab.

---

## Languages
Glowey's Recipes speaks German, French, Spanish, Russian, Korean and Simplified Chinese (machine drafts, corrections welcome; words the game already translates use the game's own wording), and shows recipe, item, profession, zone and quest names in your game's language.

---

## Settings
With Daylight UI: its options > **Plugins > Glowey's Recipes > Recipes** (**Plugins > Glowey's > Recipes** on a Daylight UI before 3.0.1 with another of Glowey's addons). Without it: the Glowey's Addons window (**/glowey**). Help there has the tours, What's New (with **Pick a Look** and **Start Tour**), Credits and Licenses, and **Revert to** the profession window you had. With Daylight UI, window opacity follows Daylight UI's, or set its own there.

---

*Glowey's Recipes: All rights reserved (versions up to 3.4.0 were GPL-3.0-or-later and stay so). Its data ships in the same download as a separate addon, Glowey's Recipes: Data (GPL-3.0): recipe and source data from ForeverRecipes by Ismail (GPL-3.0); data from ForeverDB.net (https://foreverdb.net); Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0; more recipe sources, reputation and camping data from Polestar (GPL-3.0); source corrections and additions from QuestieDB (offered under GPLv3 terms; QuestieDB asks that content it doesn't cover be treated as all rights reserved: see the data addon's LICENSE.md); gathering, spawn, fishing and cloth data from Professionally Lost's GPL-3.0 data files by PinnoWasHere, made from CMaNGOS classic-db (GPL-3.0) and ForeverDB.net, with herb and ore positions in Forever's new zones from GatherLite by Wuild (MIT; positions from Wowhead), and skinning and open-water fishing loot recorded by ItemTree's players (as Professionally Lost's data has it); some NPC names and places from TrinityCore's Forever world database (GPL-2.0-or-later); routes, specializations and gathering build on Professionally Lost by PinnoWasHere: its code and art, used and changed with its author's permission (2026-12-04). Keep the three folders DaylightRecipes, DaylightRecipes_Data and DaylightRecipes_GatherData (four with Profit, DaylightRecipesProfit). Glowey's Recipes: Profit: All rights reserved (its 1.0.0 beta zips were GPL-3.0-or-later and stay so). Source and data generators: https://github.com/Glowey-Glow/DaylightRecipes*
