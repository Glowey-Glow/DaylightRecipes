# Glowey's Recipes

## 4.1.1
- New for plugins: API.Showing(key) says whether a tab is on show right now, ours or a plugin's in the Recipes window (open, not rolled up, not an alt's or a gathering page), or one of the docked pane's tabs (not folded away). Glowey's Recipes: Profit uses it to redraw its page when your gold changes only while the Profit tab is open.
- Glowey's Recipes: Profit's words: the line under an empty Profit list now says "1 recipe has a price" in the singular (it said "1 recipes are priced"), with a new line for when nothing a profession makes can be sold, and the Profit tooltip's labels are in Title Case. All in the six languages.

## 4.1.0
- Fixed: the Leveling Guide no longer counts what it makes for a later step twice. With the Vendor, Disenchant or Auction House goal, a craft whose item a later step uses (a bolt for a shirt, a bar for a tool) was counted as sold and also as saved from buying, while the later step paid for the same item again, so the total showed far more profit (or a far lower cost) than the route makes. Now each item the route makes is counted once: the ones a later step uses are worth what that step is charged for them, and only the rest is sold, vendored or disenchanted. The Cheapest goal had the same mix-up between buying and making the item and is set right too. A route can pick different recipes because of this.
- Fixed: with Daylight UI 2.5.4 set to work out profit from Auctionator's prices (its Professions option for where prices come from), the docked pane knew Daylight UI's window shows cost and profit, so the Recipe tab no longer shows them twice, and the "Leave Cost and Profit to Daylight UI" option shows again. It follows that option at once when it changes.
- Changed: picking Glowey's Recipes' window now holds Daylight UI's own profession window off for as long as ours is the one, without changing Daylight UI's saved setting, and the windows swap at once: no more reload. Picking the Docked Pane gives it back at once, and if you switch Daylight UI's window back on yourself, that stays your choice. If an earlier version had switched Daylight UI's window off, each Daylight UI profile is checked once, the first time a character using it logs in: where it is off, it is switched back on and held the new way from then on; where it is on, it is left alone. A profile is never checked again, so if you switch Daylight UI's window off yourself later, it stays off.
- Changed: prices from Daylight UI's Auction House are read through its published prices (the same numbers as before), and price changes are heard through its public event. Price checks ask through Daylight UI's own search when the older way into it isn't there.
- Changed: the shop strips under Daylight UI's and the game's windows no longer hook those windows' own functions. They look again when the window shows, hides, changes size or is clicked, when a mouse button is let go (the end of a drag), and when a scale changes.
- Changed: the swap button joins the header of Daylight UI's profession window only on a Daylight UI that lays its header out the way it expects (1.8.4 and later), and otherwise sits beside the X without touching the header.
- New: Overlaps With Other Addons. At login Glowey's addons look for your other addons that do the same job as one of theirs (for Recipes: the jobs Professionally Lost can take over, the Leveling Guide, Buy Lists, Trainer Panel, Guide Line in Item Tooltips and Gathering Loot and Farm In, and DaylightMogul's profession window), that claim the same slash command (/recipes, /dr) or hold the Enchant Next key with a binding of their own, or that move or hide the Recipes window or its docked pane. One window lists them for every Glowey's addon you have, with "Use Glowey's Recipes" and "Use Professionally Lost", the picked one in your accent (the same switches as Professionally Lost's window and the Profession Window choice; nothing of Professionally Lost's is changed), "Glowey's Recipes Settings", "Professionally Lost Settings" and Ignore. Professionally Lost's own window still asks as before. A note says so once at login, only when something new turns up since you last logged in; nothing is changed until you pick, and every pick can be changed back there. Open the window with /glowey overlaps (with Daylight UI also /dui overlaps), the Overlaps Window button on the Recipes options page, or the button on each plugin's row under Glowey's in Daylight UI's options.
- Fixed: Professionally Lost 1.9's own herb, ore vein and fishing pool tooltip lines join the Gathering Loot and Farm In hand-off. With that switch on and Professionally Lost's item tooltips on, its lines show and Glowey's Recipes leaves its own out, so a node no longer lists its items twice; with it off, Glowey's Recipes keeps its lines, as on creatures and items. Pick it in the Professionally Lost window, on the Recipes page or in Overlaps With Other Addons.

## 4.0.1
- Tooltip lines no longer run past the tooltip's edge. On Daylight UI's card, a value too long to sit beside its label (a node's or a creature's gathering loot, Farm In, Known By, Can Learn, Used In, Your Guide) goes on a line of its own under the label, wrapped to the card, in the same color: before, it ran out past the card's left edge and covered its label. The room follows Daylight UI's Card Width setting. On the game's own tooltip (Daylight UI's tooltips off, or in a fight) the gathering loot is wrapped under its profession instead of stretching the tooltip across the screen.

## 4.0.0
- No "Interface action failed because of an AddOn" when the Recipes window, its shop panels, its menus or the tour open or change during a fight: what they tell the game's controller cursor waits until the fight is over, then the cursor goes to the window if it's still open.
- No "Interface action failed because of an AddOn" when the game's profession window or an Auction House window first comes during a fight: they're watched once the fight is over.
- A profession opened during a fight shows only in the Recipes window. Before, the game's own window showed beside it until the fight ended (on Forever that window holds the professions book's secure spell buttons, so it can't be moved once a fight is on: it's now put out of sight as the fight starts). The professions book opened from the micro menu in a fight opens the Recipes window. This now also holds for the first fight after you switch to the Recipes window, and after logging in or reloading during a fight.
- The Professions key closes the Recipes window again when you've switched to another profession. With Daylight UI's own profession window also on, the key was Daylight UI's, and it jumped back to the top profession instead.
- Fixed: under the game's secret-value rules, a crafting cast whose spell is hidden from addons no longer errors (it's not counted toward a run or the queue), a vendor whose name is hidden still has its prices remembered (the name just shows as Vendor), and an item tooltip with a hidden item ID no longer errors.
- /recipes opens on the page you last had open again, kept for each character: it could fall back to Cooking or Fishing (the last page was kept for the whole account, so an alt without that profession got the first one listed). A gathering page you left open comes back too.
- Cooldowns: the list shows only recipes with a cooldown of their own again (Mooncloth, transmutes and the like). Right after a craft, every recipe you knew could be added to it; that list is cleared once, keeping any cooldown still running.
- Mastercraft is no longer supported (it was deemed predatory); if it's installed you'll be told once per login to remove it.
- Tooltips in the Recipes window and its docked pane (recipe rows, Missing rows, reagents, menus and buttons) open beside the window, never over it: to its right, else its left, below or above, wherever they fit on your screen at any UI scale, lined up with the row you point at. With Glowey's Gear, room is kept beside them for its comparison, which goes on the side away from the window and, with Daylight UI, now has Daylight UI's tooltip look.
- New: the gathering profession pages (Herbalism and Skinning, from their chips) have a Leveling section: the next train stop (Mining's nearest trainer, Fishing's book and quest) and the zones to gather in now for your skill, picked by the spawns there that still give points (orange, yellow, green), your faction's leveling path and the gathering guides' zone bands, never the other faction's home zones first. Press a zone for a waypoint on its busiest spot.
- New: In This Zone on those pages: what your gathering professions find where you are, a row each in the game's gathering color for your skill, with its skill and spawns (a press: a waypoint on its busiest spot), and For Your Guides: what your crafting queue and Leveling Guides still need that the zone gives. It follows you from zone to zone.
- New: Plan Another Zone: pick any zone to see the same list for it.
- New: a Leveling Guide for each gathering profession (Herbalism, Mining, Skinning, Fishing), at the foot of its page: its skill bands first to last (the gathering guides' bands for your faction; Fishing's by rank), each with the zones where that skill gives the most points for your level now and a waypoint on a press, the band you're in marked, and the train stops where they fall (Fishing's Expert book and Artisan quest included).
- New: Pin to Minimap. Right-click a zone (or a controller's Y) on the gathering pages, in their Leveling Guides, on a material in In This Zone, or among a material's best zones on the Materials tab: the game's own map pin goes on its busiest spot, tracked, so the minimap shows it (and the world map and the game's navigation marker), even with Waypoints with TomTom on. A Clear Pin button under those lists takes it away again. A left click still sets a waypoint as before.
- New option, off until you turn it on: Gather It Yourself (Plugins > Recipes > Prices). The Leveling Guide then prefers recipes whose materials you can gather yourself now (your Herbalism, Mining, Skinning or Fishing at its skill, or bars smelted from ore you can mine): they count at a quarter of their price when it picks recipes, while the costs it shows stay the full price. The route is worked out again when you turn it on or off and when a gathering skill rises.
- New on Enchanting's Leveling Guide: a Disenchant step first while disenchanting still gives Enchanting points (a sure point under 20, then fewer, none from 60) and your bags hold green, blue or purple gear: how many items to disenchant, about how many points that gives, and a Disenchant button for the best one to lose (one item a press; never in a fight; a controller's A works on it in the window). The steps after it go on from the skill the Disenchant step leaves you at. Switch: Disenchant Step (Plugins > Recipes > Enchanting).
- New: a Disenchant page for characters who know Disenchant (the professions menu's Disenchant row under Enchanting, a side tab in the Blizzard Layout, or Disenchant Page on Enchanting's Leveling Guide): every piece of gear in your bags you can disenchant, the best to disenchant first, each with what it's worth disenchanted, at a vendor and on the Auction House (after its cut; your price addon's prices or Glowey's Recipes' own scan), the best of the three marked. Click one to pick it; the Disenchant button disenchants it (one item a press, never in a fight; a controller's A works on it). What the picked item gives is listed under it. Gear in one of your equipment sets is never listed.
- New: Enchant Next, a key binding (the game's Key Bindings > AddOns > Glowey's Recipes; Plugins > Recipes > Enchanting > Enchant Next Key opens it there). With Enchanting open, each press puts the Leveling Guide's current enchant (or the enchant picked in the window) on the item in the enchant slot, as many as the step asks one cast a press, and goes on with a run waiting on Next. With Auto-replace on, the game's "replace the enchant?" is answered for you as before.
- The enchant slot's picker now lists the gear you wear that the enchant fits (bracers, boots, chest, cloak, gloves, necklace, shield, weapon), marked Equipped, after what you carry. On worn gear the game still asks before the first enchant replaces the one it had; once one of your enchants is on it, Auto-replace answers.
- New on the Leveling Guide: when the step's recipe is one to buy and its recipe item is already in your bags (bought, looted or mailed), the step says so and has a Learn Pattern button that learns it from there (out of a fight; a controller's A works on it in the window), instead of sending you to the vendor.
- New on the Materials tab: a material the Leveling Guides of your other professions need too says so under its row, with how many each ("Shared With: Tailoring (24), Leatherworking (6)"), from each guide as it was last worked out.
- New on the Missing tab: Sold in This Zone, a switch over the list (also Plugins > Recipes > Missing Recipes): only the recipes a vendor in the zone you're in sells, the zone named. A city's or a building's own map counts as the zone it's in, and the list follows you when you go into another zone.
- New: a Gathering page beside Camping (its chip: Gather): every gathering profession of yours in one place, each with where to level it now or its next rank, a press opening its own page (Mining's and Fishing's gathering pages too), and In This Zone and Plan Another Zone for all of them together.
- New, with Professionally Lost installed too: a short Professionally Lost Tour (Plugins > Recipes > Help) says what Glowey's Recipes now does itself (gathering loot and Farm in Zone), what stays with Professionally Lost, and where the switches are. A toast names it once, after the which-addon-does-what window; it never starts by itself. While Professionally Lost's own creature and item tooltips are on, its skinning loot and Farm in lines show there and Glowey's Recipes leaves out its own, so nothing shows twice (a new row in the which-addon-does-what window and under Plugins > Recipes > Professionally Lost: Gathering Loot and Farm In; herbs, ore veins and fishing pools keep Glowey's Recipes' lines).
- New: gathering loot on tooltips. A creature you can skin, a herb, an ore vein or a fishing pool says what your own gathering professions get from it, each item with its chance, in the color of your skill (red until you can, then orange, yellow, green and gray). Only your own professions; switch it off with Gathering Loot in Tooltips (Plugins > Recipes > Help Around the Game).
- New: Farm In on a raw material's tooltip: the best zone to farm it for your level and skills, by how thick it is on the ground there (with the skill it needs when you can't gather it yet). Switch: Farm in Zone.
- New: on the Materials tab, a material you still need gets a Farm in line naming its best zone. Press it: the detail column opens on the best zones for it (or they open under the line with the details shut), each with the skill it asks for and the zone's levels; press a zone for a map pin on its thickest spot (a TomTom waypoint with Waypoints with TomTom on). Works with a controller.
- Prices come only from the Auction House addon you use (or DaylightMogul), or from Glowey's Recipes' own browsing and scan: Professionally Lost's scanned prices are no longer read. Its Scanned Prices switch is gone from the options and the Professionally Lost window; the other five switches stay as you set them.
- Scroll bars can be dragged: grab the thumb of the Missing tab, the recipe list, the detail column, the pane, the shopping panels or the alts menu and drag it, or click its track to jump there. The mouse wheel still scrolls as before. In Blizzard Style the game's own scroll bar was already draggable and stays as it was.
- The Glowey's plugins settings window (without Daylight UI): its scroll bar can be dragged too.
- The recipe, source, NPC, camping and disenchant data is now its own addon, **Glowey's Recipes: Data**, and the gathering data another, **Glowey's Recipes: Gathering Data**, in the same download: the zip has three folders, DaylightRecipes, DaylightRecipes_Data and DaylightRecipes_GatherData. Keep all three ticked in the AddOns list. Nothing changes in game.
- Faster login and less memory: Glowey's Recipes loads its data itself, and the gathering data (about a quarter of it) only the first time something needs it: a gathering page, a creature or node tooltip while you have a gathering profession, Farm In on a raw material, or Gather It Yourself (never in a fight: then as it ends). Login reads 0.43 MB less (1.34 MB instead of 1.77 MB, 1.4 MB less memory), and once the gathering data is in, it takes 1.8 MB less memory than before.
- License change: from this version Glowey's Recipes is All Rights Reserved (free to download and play; your own addons may still use its API). Versions up to and including 3.4.0 were released under the GPL 3.0 and stay so. The data addon stays free software under the GPL 3.0, with its sources' notices.
- New in Help: Credits and Licenses, naming the data addon and where its data comes from: ForeverRecipes by Ismail, Polestar, QuestieDB, Professionally Lost's GPL data files (made from CMaNGOS classic-db, with GatherLite's herb and ore spots in Forever's new zones) and ForeverDB.net (https://foreverdb.net).
- Without the data addon (not installed or turned off), Glowey's Recipes still opens and crafts your recipes; one chat line at login, and the Missing, Leveling Guide and Materials tabs, say "Glowey's Recipes: Data is missing or turned off".
- Money shows in Daylight UI's own coins (its colorblind setting followed), or without Daylight UI the game's money text, the same in every Glowey's plugin.
- Learn levels and trainer costs corrected for WoW Forever: 114 recipes now show the skill Forever's trainers teach them at (most 25 to 45 points earlier than before, the same at every trainer), and 80 trainer costs are corrected. Costs are now the full price, before any reputation discount (some showed a price that was already 10% off). At the trainer, the game's own price, with your discount, is used as before.
- Recipe item tooltips name your characters in full, first and last name ("Aria Brightwater", not "Aria"), in Known By and Can Learn, so characters who share a first name are told apart; a character's full name is saved the next time it logs in. When no one on your account knows the recipe, Known By now says Unlearned on Account.
- AddOns list: Glowey's Recipes and its two data addons sit under one "Glowey's Addons" heading with the rest of Glowey's addons.

## 3.4.0
- Tracking spells (Find Herbs, Find Minerals) can be dragged to your action bars: from the Tracking icons behind the three dots, and from the Tracking page in Blizzard Layout. A click still turns them on or off.

## 3.3.0
- A plugin can read Daylight UI's Auction House daily lows through the API (for its price history).
- Plugins can now add a tab of their own to the profession window, after ours, through a public API (DaylightRecipes.API: prices, recipes, what you know, the crafting queue). Without a plugin nothing changes.
- The crafting queue no longer lists as "to buy" what its own crafts make: bolts queued before the shirt that uses them cover the shirt's bolts.

## 3.2.6
- Translations: every text is now in all six languages (German, Spanish, French, Korean, Russian and Chinese), the Glowey's plugins window and the route's "Working out your route..." included.

## 3.2.5
- With another of Glowey's plugins on, Recipes' pages sit under one "Glowey's" entry on Daylight UI's options rail.

## 3.2.4
- No more hitch on opening a profession on the Recipes tab, or when prices change: the list's guide mark waits for the route worked out over frames instead of working it out in one frame (and then again).
- A full Auction House scan's prices redraw the guide once things are quiet, not after every page.
- The welcome no longer keeps asking every 5 seconds for the whole session while Daylight UI is busy: it gives up after ten minutes and asks at the next login.

## 3.2.3
- The profession menu no longer catches the click outside it: the click closes the menu and reaches what you clicked (a data text, an addon drawer, the world) the first time.
- Settings dropdowns no longer catch the click outside them: a click on a data text, an addon drawer or anything else closes the menu and reaches what you clicked the first time.
- In Blizzard Layout, the profession window's invisible button no longer stays under the mouse after the window closes.
- An error of ours while the game's frame manager shows a window is caught, so the game's own work goes on.
- After Escape closes a tour card, the card no longer keeps your keys to itself (it could stop movement keys in a later fight).
- BugSack reports now end with this addon's name and version on its own errors, so a report says which version it came from.

## 3.2.2
- Opening a profession no longer freezes the game for a moment. The Leveling Guide's route used to be worked out all at once in one frame; it's now worked out a few milliseconds at a time over the next frames, and the guide reads "Working out your route..." until it's ready.
- No more checking every frame while a window is open: the profession window kept watch on the game's own window every frame, and the vendor and Auction House strips re-measured their window every frame (and looked for Auctionator's tabs and Gear's window twice a second). They now follow the window's own moves, shows and hides.
- Hovering a recipe item is lighter: its Known By and Can Learn lines are kept instead of being worked out across all your characters on every tooltip refresh.
- The Price Addon choice no longer counts an Auction House addon that's switched off for this character.

## 3.2.1
- With Glowey's Gear installed (1.2.1 or later), hovering a crafted item in the Recipes window (the recipe list, the recipe's icon in its details, the Blizzard Layout's item, the materials and lists) shows Gear's comparison beside its tooltip: the piece it would replace, Equipped or In Your Bags, with the stat changes. Holding Shift still shows the game's own comparison, on the other side.

## 3.2.0
- Prices from your Auction House addon. Glowey's Recipes can now price materials, sales and disenchants from Auctionator, TradeSkillMaster, AuctionMaster, Auction House DataBase (AHDB), Auctioneer, ForeverForge Auction or Oribos Exchange. When one of them is installed, a window asks once whose prices to use (it asks again only when you install another one). Change it any time under Prices > Price Addon, where the addons with more than one kind of price also let you pick which one: TSM's Market Value, Lowest Buyout, Recent Value or Region Market Average; AuctionMaster's market price or lowest buyout; AHDB's last-scan median, lowest buyout or 30-day typical price; ForeverForge Auction's going rate, lowest buyout or usual price; Oribos Exchange's price on your Auction House or across the region.
- An item the picked addon has no price for is priced as before, from your own browsing and scans (and Daylight UI's or Professionally Lost's prices when those are on). TSM's prices come from the TSM desktop app: without it they are empty, so everything keeps your own prices.
- While the picked addon scans the Auction House itself (all of them but TSM and Oribos Exchange), the Leveling Guide no longer offers Glowey's Recipes' own scan: it says to scan with that addon instead, so the two never compete for the Auction House. With AHDB installed, our scans and price checks tell it they are using the Auction House, so its own requests wait instead of being dropped.

## 3.1.1
- The Auction House strip no longer covers the tabs under the game's Auction House window (Buy, Sell, Auctions, and Auctionator's Shopping, Selling, Cancelling and Auctionator beside them). Where those tabs reach under its corner, the strip stands beside the window's right edge instead, or under the tabs where the screen has no room there. Tabs that appear after it opens are noticed within half a second. With Glowey's Gear's Upgrades for Sale window docked against that same edge, the strip hangs flush under Gear's window instead (under the tabs where there's no room below it), and moves back when Gear's window is put away.
- Stale prices are marked. An Auction House price seen more than a day ago reads "Stale, seen 3 days ago" under a material, beside an item's Auction House value and in the shopping list's tooltip, in the warning color; the shopping list says "Stale" beside its price and the strip counts them ("4 Stale Prices"). A recipe with one reads Scan Auction House to Update Price under its total. A day, because auctions run 12, 24 or 48 hours and most are posted for 24: by then most of what a price was read from has sold or run out. Prices are still used up to two weeks, as before. The Leveling Guide's scan line turns to the warning color after a day instead of half a day, and Daylight UI's prices line does the same.
- Faster: the Leveling Guide's route, Craft Next and the cooldown and profession lists are worked out once and reused until something they depend on changes, instead of on every redraw.
- Smoother while crafting, looting and gaining reputation: bag and recipe-list updates that arrive in a burst redraw the window once, and reputation gains only refigure vendor prices when a discount actually changes. Clicks still redraw at once.

## 3.1.0
- Blizzard Style: windows and panels no longer lose their text under their own background after they are raised (the shop panel's text and button labels showed only on hover). The art now draws at the window's own level, as Blizzard's frames do.
- Blizzard Style: every profession and page tab now shows both rounded ends at Blizzard's own tab size (narrow ones no longer lose an edge or run together into a dark band), tab words sit inside the tab, the tab rows rest on Blizzard's inset edge, Glowey's skill line is left out, and Details and Swap are Blizzard's square buttons.
- With Daylight UI installed, the Recipes window follows its language, look, colors, tooltips and scale, slides aside with its other windows, opens and closes with its sounds and fade, and keeps its spot in your Daylight UI profile; without it, the plugin uses its own Language choice and Blizzard-style windows.
- New option, Blizzard Layout (off by default): the Recipes window laid out like the game's own profession window, with the profession's portrait, its rank bar, the recipe list with a Filter menu (Can Make, Skill-ups) and the game's skill-up arrows, the recipe's reagents with have/need beside our costs, chances and value, and Create All, the count and Create at the bottom. Your professions are tabs down the window's left side and the Leveling Guide, Materials, Queue and Missing pages are tabs under it. It takes the current look (Blizzard Style, Daylight UI's, Glowey's or Polestar's) and switches without a reload.
- Blizzard Layout: the profession tabs' icons are larger and without their own edge, filling the tab.
- Blizzard Layout: Alts, Cooldowns and Tracking are each a tab of their own down the left side (in place of the three dots), and each opens its own page in the window, as Camping does: your alts' professions by character (click one for its recipes), your craft cooldowns with how long each has left (click one to open the recipe), and your professions' minimap tracking (click one to turn it on or off). The window is tall enough for every tab, with every profession and Camping, so none goes behind "+N".
- Blizzard Layout: the window is wide enough for Create All with a three-digit count beside the count box and Create, so Create All no longer jumps up to a row of its own.
- Blizzard Layout: the Link to Chat button works on a plain click. With a chat box open it puts the link in it; otherwise it opens a Post In menu (Guild, Party, Raid, your channels), as the game's button does, plus Whisper..., which asks for a name and opens the chat whispering them the link.
- Blizzard Layout: the Filter menu is wide enough for its words.
- Camping: each profession's camping items fold away under its name (click it to hide them, again to show them), Other Professions' too.
- "Chance of a Point" is now "Chance of Skill Up". Its percent and bar take the chance's own color, red when a point is unlikely through gold to green when it's sure.
- Also Known By lists only your other characters, not the one you're on.
- The box round the best recipe in the list and round the Leveling Guide's current step takes the recipe's skill-up color (orange, yellow or green), as its arrow does.
- Leveling Guide: "Or Instead" is now "Alternates".
- A material with no price now says "Scan Auction House to Update Price" under the total.
- Without Daylight UI: dropdown menus fit their words. Each menu is as wide as its longest choice, its rows are as tall as the font, and in Blizzard Style it keeps the game's own margins (8 at the sides and top, 15 at the foot), so the last choice no longer runs past the bottom edge. Menus are solid, so the setting underneath no longer shows through.
- Without Daylight UI: a dropdown on a settings page is wide enough for its longest choice.
- Without Daylight UI: sliders on the settings pages can be dragged and clicked again. They were made without taking the mouse, so none of them moved.
- The Profession Window choice "The Game's Window" is now "Default Skill Window".
- Without Daylight UI: a slider can be dragged all the way. The page was drawn again on every step, which let go of the slider under the mouse; it now waits until the slider is let go.
- Blizzard Style: bars are the profession window's own (its skill bar's border and fill, 14 high), such as the Chance of Skill Up bar.
- Fishing (and any profession the game gives a recipe window but Recipes has no recipes for) opens its recipe window from its tab or chip, with its camping recipes, instead of its skill page. Its icon shows in the window's corner and its tab is lit while it's open.
- Blizzard Layout: the window is drawn right the first time it opens; before, the rank bar and the list sat too low over each other until a tab was clicked.
- Leveling Guide: the recipe on the right is the one its current step makes, not the last one picked in the list.
- A profession with no recipes in the data (Fishing, with its camping recipes) shows only its Recipes tab: no empty Leveling Guide, Materials, Queue or Missing.
- The tour covers the Blizzard Layout (its professions tabs, the recipe on the right, Link to Chat), Camping's folds and the Blizzard Layout option, and What's New lists this release.
- Blizzard Style: scroll bars are the game's own (its minimal scroll bar, with arrows at both ends): drag the thumb, click the track or the arrows, as in the game's windows.
- Fixed: the Recipes window didn't remember the recipe you had open. Switching profession in the professions menu, a /reload or a relog opened the first recipe in the list every time. Each profession now opens on the recipe you last picked in it, kept for each character, and the list scrolls to show it. A recipe you no longer know gives way to the first one.
- Works without Daylight UI. Daylight UI is no longer required: with it installed nothing changes, and without it the plugin runs on its own. Its settings are then in a Glowey's Plugins window (/glowey, or the game's Options > AddOns), shared by every Glowey plugin you have, with a General page for the accent color, window opacity and moving frames. Frames move with /glowey unlock (drag; right-click puts one back), and /glowey <command> stands in for /dui <command>.
- Your settings are kept either way: they are now also saved in the plugin's own saved variable, so taking Daylight UI out keeps them, and settings made without it are taken into Daylight UI when it comes back.
- Without Daylight UI: a Look choice on the General page of /glowey for every Glowey window: Glowey's own, Blizzard Style (Blizzard's own window frames from this client: the metal frame with its title bar and red close button, dialog borders, tooltip boxes, red buttons, edit boxes, check boxes, sliders, tabs and gold text), or Polestar's when Polestar is loaded. With Polestar, Polestar itself paints the windows in the look you picked in its settings, and they change when you change it there. And a minimap button: click it for the settings, right-click to move frames, drag it round the map. It also appears in the game's addon menu, and Minimap Icon on the General page hides it.
- Blizzard Style fits its borders to each window: a small box (Essentials' combat timer, the tabs) gets the tooltip's thin border instead of the dialog's, which overlapped itself there, and the border sits round the outside of a window so it never covers what's inside.
- Without Daylight UI: the Recipes Window or the game's window, as you pick. The Docked Pane needs Daylight UI's or DaylightMogul's profession window, so it is left out without them, and so are Daylight UI's own opacity switches. Prices come from DaylightMogul when it's loaded, else from what you browse or scan.
- Controller navigation of the plugin's windows comes from Daylight UI's controller support, so it needs Daylight UI.

## 3.0.7

- Recipe list: an upgrade arrow (the game's green arrow, as on a bag slot) on every recipe whose item would be a gear upgrade for this character, by Glowey's Gear's advice. It needs Glowey's Gear 1.0.6 or later installed; without it nothing changes. Shown for your own profession's list, with Mark the Best Recipe on, and it follows your gear as you put things on.

## 3.0.6

- Leveling Guide: the nearest trainer named for a recipe is now one who teaches it at your skill. Trainers of the same recipe don't all ask the same skill (86 of the 470 trainer-taught recipes, in Blacksmithing, Tailoring and Leatherworking: Coarse Weightstone is taught at 40 by some trainers and at 65 by others). The guide planned the recipe from the lowest of those, then named whichever trainer stood nearest, who could be one that turns you away. It now names the nearest trainer who would teach you, even when another stands closer.
- Where no trainer of yours teaches it at your skill yet, the row names the nearest of those who ask the least and says so: "This trainer teaches it from skill 40."
- The steps further down the list pin a trainer by the skill you will have at that step.

## 3.0.5

- Item tooltips: Known By, Can Learn, Used In and your guide's needs show without DaylightUI's tooltips too. Until now they were handed to DaylightUI's Tooltip module, which only draws plugins' lines while it draws the tooltips itself: with that module switched off, or another addon styling the tooltips in its place, they were gone. They are now written into the game's own tooltip in those cases. With DaylightUI's tooltips on, nothing changes.

## 3.0.4

- Camping: Other Professions starts folded away, so the page opens on your own professions' camping items. Click the Other Professions row to show the rest, and again to fold them. A character with no profession of its own on the page sees them open, as before.

## 3.0.3

- Leveling Guide: a step whose recipe you haven't learned now says so first, in its own row ("Learn ... First", with the price), before it asks you to make anything; the crafting row under it reads "Then Make ...". Before, the card opened with "Make 12 x ..." and the learning was a small line further down.
- Leveling Guide: that step names the nearest trainer who teaches the recipe (or the nearest vendor who sells it), with the zone and coordinates. A click sets a waypoint. In the list of later steps, a click on a recipe you still have to learn sets the same waypoint.
- Leveling Guide: the step for your next rank (Journeyman, Expert, Artisan) says how it is learned and where, for every profession, looked up for this game version as it was for Fishing:
  - Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking, Mining and Tailoring: the nearest trainer who teaches that rank, with the price. Not every trainer does: in Orgrimmar, Magar trains Journeyman Tailoring, and Expert is Josef Gregorian's in Undercity.
  - Cooking and First Aid: Journeyman from any trainer; Expert from a book (the Expert Cookbook, Expert First Aid - Under Wraps), with your faction's vendor; Artisan from a quest (Clamlette Surprise in Gadgetzan, with the eggs, clam meat and cheese it asks for and how many you hold; Triage at your faction's doctor).
- Leveling Guide: a rank can be learned before your cap (Journeyman from skill 50, Expert from 125, Artisan from 200). Once you are there, and of the level it asks, the guide says "You can already learn Expert" with where to go, instead of waiting until the cap stops you.
- Cooking, First Aid and Mining ranks ask for no character level; the guide no longer says they do.
- Where the trainer lists come from: ForeverDB's own lists where it has them, and the Forever trainer guides for the rest (every Artisan trainer, most Alliance ones). A few new trainers whose records could not be found (Dalaran, Shen'dralas) are left out.
- "Nearest" is your zone first (by distance), then your continent, then elsewhere.
- Buy List: the Guide List now holds the recipes the Leveling Guide has you buy, from a vendor or the Auction House, one of each beside the materials. At that vendor a press buys it; at the Auction House a press searches for it. A recipe already in your bags is not listed.

## 3.0.2

- Your professions are across the window's title bar: a small chip for each, by its abbreviation (Cook, FA, LW, Fish, Skin), and one for Camping. One press opens another profession; there is no menu to open first. The open one is lit in your accent color and shows its skill ("Cook 153 / 225"); point at any chip for its full name and skill. Rolled up, the window has the same chips.
- A right-click on a chip (Y on a controller) has Link to Chat and Unlearn, and nowhere else offers them. Unlearn asks first, in a box that names the profession and the skill you would lose. The three dots at the end of the row open Your Alts and the Cooldowns and Tracking tiles; with none of those there are no three dots. A green dot on them says a cooldown is ready.
- With more professions than fit, the last ones go behind a "+2" chip that opens them as a list. No chip is ever cut off, and the open profession always stays in the row.
- A profession the game adds that has no abbreviation yet shows as its icon.
- On an alt's recipes and on someone's linked recipes the title bar still spells the name out ("Mira's Alchemy"), and a press on it lists your professions.
- The abbreviations are in every language the plugin speaks, each with its own.
- Controller: every chip is a stop; A opens it, Y has Link to Chat and Unlearn. LB and RB step the tabs, as before.
- Fixed: the professions menu is a solid box. The window's tabs and page no longer show through it, whatever Window Opacity is set to.
- The list a shopping strip drops (at a vendor, a trainer and the Auction House) is solid too, so the game's window, the chat or the world behind it no longer shows through its rows. So is the Professionally Lost question. The window itself, the docked pane and a strip's bar still follow Window Opacity.

## 3.0.1

- Fixed: Cooking and First Aid open from the professions menu. A press on one of your professions there now opens it the way the game's own profession tabs do, by its spell, so every profession with recipes opens from the menu. A Shift-click still links it to chat, and a right-click or its More button still opens Link to Chat and Unlearn. With a controller, A on a profession does the same. In combat the menu asks the game the way it did before.
- The menu closes by itself when a profession opens.
- Camping, Cooldowns and Tracking are in the same menu (press the profession's name in the header): Camping under your professions, the Cooldowns and Tracking tiles at its foot. A Cooldowns tile shows for each recipe you know that has a cooldown (transmutes, Mooncloth, Cured Rugged Hide and any other the game reports one for), ready or not; with none, there is no Cooldowns row.

## 3.0.0

### Window
- The Recipes window is one compact column now, 420 x 560 by default at the left of the screen (it was 1000 x 640 across the middle). Drag its bottom edge to make it 400 to 720 tall, or set Window Height in the options. Drag it by its header; right-click the header to put it back. In a language with longer words the column is a little wider (520 at most), so no tab is cut and the craft bar stays on one row.
- Three states, and it opens the way you left it (on the tab and in the place you left it too). Compact: the list, with the picked recipe's chance, cost and sale value in one line above the craft bar. With details: the Details button, a press on that line, or Y on a controller slides the recipe's full page out beside the list; open or closed is remembered for each tab. Rolled up: Roll Up folds the window to its header and one bar while you craft.
- Rolled up, the bar says what it acts on. While something is being made: what, how far, and Stop. With something queued for the open profession: "Queue: Silk Headband x 3 · and 1 more" and one button, Craft Next, which makes it exactly as the Queue tab's Craft Next does; short of materials for it, the bar says so and a press on the line opens the Queue tab. Otherwise: the picked recipe's name above Queue, the count, Max and Create.
- Your professions, Camping, your alts, Cooldowns and Tracking are in a menu on the profession's name. Link to Chat and Unlearn are on each profession's More button there (a right-click, or Y on a controller). With more alts than fit, the menu scrolls.
- Create All is now Max beside the count: Max fills in all you can make, Create makes them. While something is being made, the craft bar with Stop shows on every tab.
- Someone's linked profession always says whose recipes they are, after the profession's name.
- Docked Pane (for those who keep Daylight UI's or DaylightMogul's own profession window): its fold tab sits at the pane's top corner, and on DaylightMogul's window the pane sits flush against the window's edge.
- If you had the old window, it starts once at the new compact size.

### Shopping strips
- The Buy List and Recommended panels are gone. In their place a thin strip docks flush to the window you are at (Daylight UI's, DaylightMogul's or the game's), and only where there is something for you: at a vendor that sells nothing you need, nothing of Glowey's Recipes shows.
- Vendor: under the vendor window, as wide as it: how many of the items you need this vendor sells, what they cost, List, and Buy All Needed. Buy All Needed asks once, with the total (the option Ask Before Buying All switches the question off), and buys what your gold, the vendor's stock and your bag space allow; short of gold it reads Buy What I Can Afford. Anything left out is named in chat with the reason.
- Trainer: under the trainer window: how many of your Leveling Guide's recipes you can learn here now, their cost, and Learn All Recommended.
- Auction House: a compact strip at the window's bottom right corner: how many items are still to buy, what they cost there, List, and Check Prices (with Auctionator on the game's own window, Auctionator List too). Buying on the Auction House stays your own action.
- List opens the list at the strip's right end: under it, beside the window's right edge when there is no room under, or over the window's lower right corner when there is none there either. It is as tall as all its items where there is room (sixteen at most, then it scrolls) and always ends on a whole line. A press on a line buys or learns that one at once, exactly the number you need, with no question; at the Auction House a press searches for the item, and the line reads "Left Click to Search" under the mouse.
- The strips carry everything the Buy List gained in 2.6 to 2.8, in less room: Queue List and Guide List as two small buttons at the top of the list, profession tags under them, the lines that say what is cheaper elsewhere (with Show), Remove with a Shift-click and the line that puts removed items back, Check Prices with "about" and "only 40 for sale", and purchases that come off the lists at once, the Auction House's too.
- Goods sold in lots are bought by the whole lot, and a line shows the number it will buy. A purchase of 150 gold or more is asked about, as the game's own vendor window does.
- Buying can't run away from you: every purchase is worked out anew just before it is made, so fast or repeated presses buy once; a run buys only at the vendor it was started at and stops for good when that vendor closes; and what you just bought counts as held until your bags show it.
- Controller: LT / RT reach a strip from the window it hangs on; X is its main button, Y opens the list, A presses a line, the Menu button on the right switches between Queue List and Guide List, the Menu button on the left removes the line the cursor is on, B goes back.

### Leveling Guide
- Goal and Cheapest Route are two pickers on one line.
- Everything 2.8.0 brought is here unchanged: a step only uses a recipe while it is orange or yellow, the 424 recipes that were missing, and costs that follow checked Auction House prices.

### Professionally Lost
- New: with Professionally Lost installed, a window asks once which of the two addons does each job: Leveling Guide, Buy Lists, Trainer Panel, Guide Line in Item Tooltips, Scanned Prices, Light Up Its Step. On means Professionally Lost does it. Nothing changes until you press Apply, and Ask Me Later asks again at the next login. It never opens over the welcome, What's New or another question, and with a controller in use the first three start off, because Professionally Lost has no controller support yet.
- Handing a job over only quiets Glowey's Recipes' own part: nothing in Professionally Lost is changed or switched. It applies per profession, so smelting and Poisons, which Professionally Lost has no guide for, keep Glowey's Recipes' Leveling Guide.
- With its guide in use for a profession, the Leveling Guide and Materials tabs give way to an Open Professionally Lost button, and the recipe its guide is on is marked in the recipe list (Light Up Its Step).
- With Scanned Prices on (and DaylightMogul not installed), Glowey's Recipes also uses the auction prices Professionally Lost scanned, whichever of the two was seen later, so one scan serves both.
- Where its Buy for Guide or Scan Prices button hangs under the corner of the game's own vendor or Auction House window, the strip stands flush against the window's right edge instead.

### Options
- New: Window Height, Open Details by Default, Ask Before Buying All, and Show Your Alts' Professions (switch it off to leave your other characters out of the professions menu).
- New: a Professionally Lost group with the same six switches as its window, Open Professionally Lost, Professionally Lost Settings and Put Everything Back, which gives everything back to Glowey's Recipes at once, with no reload. It shows only while Professionally Lost is installed.

### Tours and What's New
- Tours no longer start by themselves and nothing dims the screen unasked. The first time a window or strip with a tour shows, one line says where the tours are: Plugins > Recipes > Help, with Retake Tour, Shop Strip Tour and Enchanting Runs Tour.
- Both tours are written for the new window and strips: the three window states and the rolled-up bar, the professions menu, each tab, the strip's count and buttons, the two lists and the tags, what each place leaves out, Remove, and Check Prices.
- What's New tells you why the window is smaller and what replaced the panels.

### Fixes
- Stop is always where you see it. If the window is moved, resized, rolled up or closed during a fight, Stop stays put with its own look until the fight ends, instead of leaving an unseen button behind.
- A long item name in the enchant row is no longer cut off (it wraps). A long recipe name in the list steps down a size and then takes the count's room before it is ever cut.
- A Buy List line's tooltip no longer repeats what your bank holds when Daylight UI 2.1.1 or later already lists it.

## 2.8.0
- Checked against Daylight UI 2.1.2. Searching a material from the Buy List finds it in every category, whatever category is picked on Daylight UI's Buy page.
- Fixed: the Leveling Guide no longer sends you to make things that give no skill points, or hardly any. With Vendor, Disenchant or Auction House picked, a recipe whose craft sells for more than its materials looked better the lower its chance of a point was, so a step could run a recipe down to a 10% chance and ask for a hundred crafts or more (First Aid 83 to 122: "Make 100 x Lesser Healing Potion"). With Cheapest, a cheap recipe could be kept down to a chance of a few percent. All four now work the same way: a step only uses a recipe while the game shows it orange or yellow (a point at least every other craft), so no step asks for more than about two crafts a point.
- A profit still counts with Vendor, Disenchant and Auction House, but never as a reason to craft something that rarely gives a point: of two recipes that both give points, the one that costs less (or earns more) for each point wins.
- Where no recipe you know or can learn is orange or yellow (stretches of Mining, or anywhere the recipes that would do better are ones you can't learn or price yet), the guide takes the green recipe with the best chance there is and says so on the step: "This recipe is green at this skill (a point only now and then): nothing you know or can learn does better here", with how many crafts a point to expect. Such a step is marked "green: a point only now and then" in the list of steps too.
- Where even the best recipe gives a point less than one craft in five, the guide plans no step at all and says so ("From 62 to 65 the recipes in the data give a point less than one craft in five"), rather than ask for dozens of crafts, and their materials, for a single point.
- For recipes you know, the game's own color at your skill now decides. A recipe the game shows gray is never the step you're on, and one it shows green is only used when nothing better exists, even where the guide's data says otherwise; the route is worked out again by itself when a skill-up brings that about.
- Fixed: "Or Instead" under the current step listed the recipes that were good when the step began, which could be green or gray by the time you were partway through it. It now lists the ones that are orange or yellow at your skill.
- Craft Next, "Also Good Right Now" and the mark on the best recipe no longer pick a cheap green recipe while one of yours is orange or yellow. When none is, Craft Next says so.
- Fixed: First Aid Kit, Camp Tent, Sharpening Wheel, Lodestone, Mana Well, Enchanted Lute, Reagent Bot, Faction Banner, Anvil, Tanning Rack, Spinning Wheel, Rock Garden, Toxin Study, Fermenter, Repair Bot and Arcane Salvager were planned as giving five skill points each (20 to 25, 140 to 145). The game gives none for them, so the guide no longer does. Cookie's Feast gives points up to 145, not 150, and Coarse Grinding Stone up to 90, not 75, as in the game.
- Fixed: with Vendor, Disenchant or Auction House picked, a recipe whose sale price looked far too good to be true was left out of the route altogether, which could leave a hole ("no recipe in the data gives points") where recipes did exist. It is now counted for its materials alone.
- Fixed: after a skill-up inside a stretch where no recipe gives points, the guide's line saying so disappeared.
- Fixed: a recipe's first yellow point showed a 75% chance on the Recipe page; it is still a sure point there.
- New: 424 recipes the data was missing: every recipe whose gray skill lies past 300 had been left out, though they are learned at 300 or below and many are made well before it. The Leveling Guide, the Missing tab, Craft Next and the tooltips now know them: Blacksmithing 91, Enchanting 88, Leatherworking 85, Tailoring 46, Engineering 42, Alchemy 38, Cooking 26, First Aid 7 and Mining 1. Among them Runecloth Bandage and Heavy Runecloth Bandage, Major Healing Potion, Lobster Stew and the other late fish recipes, Cloak of Warding, Delicate Arcanite Converter and the level 300 plans, patterns and formulas.
- With them the guide reaches 300 on orange and yellow recipes in First Aid (Runecloth Bandage from 260, Heavy Runecloth Bandage from 290), Cooking, Engineering, Blacksmithing, Leatherworking, Alchemy, Tailoring and Enchanting: the green last steps and the "no recipe gives points" stretches before 300 are gone there. Mining is unchanged: smelting alone does not carry it, as in the game.
- Runecloth Bandage and Heavy Runecloth Bandage are taught by a trainer nobody has reported yet: the guide plans them and says "First learn it from a First Aid trainer: the data doesn't say which one teaches it yet."
- Eight of the new recipes have no known way to learn them (Enchant Chest - Stats, Mooncloth Boots, the two transporters and others): they are used for a character who already knows them and are not listed as missing.
- A recipe's yellow and gray skill now come from the game's own table wherever the data disagreed with it (the 21 recipes set right above).
- Recipe sources from Polestar are read from its current version (0.4.1.1), which also brings sources for 302 of the new recipes' plans, patterns and formulas; the other 110 say "Source not known yet". A source that both Polestar and the correction list name is shown once.
- Fixed for good: prices, vendors and alts are kept by the server's rules ("US-PvP", "US-PvE"...) instead of by realm name, which the game stopped giving on 2026-11-20. Every numbered realm of a set of rules is one server with one Auction House for both factions, so a price read on one of them counts on all of them, and a character made from now on lands on the right server's book instead of sharing one with every other new character. Alts are the account's other characters under the same rules and faction, whichever numbered realm they are on.
- Your saved prices and vendors are carried over on the first login: each old book goes to the rules it belongs to (a newer price wins, a cheaper vendor stays). A book that can't be placed for sure stays where it is and is still read by the characters that wrote it. Nothing old is deleted, and going back to an older version of the plugin keeps working.
- With Daylight UI 2.1.2 or later: its own profession window now shows a recipe's materials cost, what it sells for and the profit. Beside it, the Docked Pane's Recipe tab no longer says the same again with slightly different numbers: it leaves the materials total and the Auction House's "sells for" and profit to Daylight UI, and keeps what Daylight UI doesn't show (each material's price and where it's from, the cost per skill point, the vendor's and disenchanting's value). You're asked once (Use Daylight UI's, or Keep Both), and "Leave Cost and Profit to Daylight UI" in the options changes it later. Glowey's Recipes' own window, and the pane beside DaylightMogul's window, are as they were.

## 2.7.0
- New: the Buy List costs an Auction House purchase by what is really for sale. When an item's prices are known step by step ("4 at 11s 75c, 51 at 12s..."), the row's cost walks those steps, cheapest first, for the number you need, instead of the number times the lowest price. With fewer for sale than you need the row says so ("only 40 for sale") and costs what is there. The row's tooltip lists the steps your purchase would take, the average for one, and when the prices were read.
- New: Check Prices, a button on the Auction House Buy List. It asks the Auction House for the price steps of every item on the list shown, one after another ("Checking prices: 3 of 12"); press it again (Stop) to end it, and it ends by itself when the window closes or you change the list. Any search you make yourself, a click on a row included, reads that item's steps too. Steps are trusted for 15 minutes; a cost worked out without them reads "about".
- New: where a vendor also sells an item, the Auction House Buy List asks only for the ones that are cheaper than the vendor, and the vendor's Buy List for the rest, so the two together ask for exactly what you need.
- The Leveling Guide's Materials ("To buy" and each material's cost), each step's cost and the route's total use the same step-by-step prices when they are known. Which recipes the route picks is still decided on one price an item.
- Controller support: Check Prices / Stop is a stop for the D-pad.

## 2.6.0
- Fixed: in the Leveling Guide, an "Or Instead" recipe with a material that has no price showed a cost of 100,000 gold or more a point ("200000 gold a point"). That figure was only the guide's own weight for ranking unpriced recipes last, never a price. Such a recipe now says "no price".
- New: with Daylight UI 2.0 or later and its Auction House on, Glowey's Recipes reads the prices Daylight UI has already collected (its searches and its Full scan), so materials no longer stand at "No price" when Daylight UI knows them. The newer of its price and yours is used; nothing of Daylight UI's is changed. The guide says "Auction House prices from Daylight UI" and when they were read, and its own Scan Auction House Prices button is left out while Daylight UI's window is the one in use (scan from that window instead). Without Daylight UI's Auction House, or with DaylightMogul, prices work as before.
- New: the Buy List at vendors and the Auction House is now two lists, picked with two tabs under its title: Queue List (what your crafting queue needs) and Guide List (what your Leveling Guides need). Each tab shows how many items it still has to buy. Your pick is remembered for the whole account and is the same at vendors and the Auction House; it starts on Guide List. If the list you picked has nothing to buy and the other one has, the other one shows for that visit.
- New: each Buy List shows only what is cheapest where you are. At the Auction House, items a vendor sells for less (or that only a vendor sells) are left out; at a vendor, items that are cheaper on the Auction House are left out. Items a vendor is cheapest for that this vendor doesn't sell still show grayed out, with where to get them. Nothing is hidden silently: a line under the list says how many were left out and why ("3 more are cheaper at a vendor: show them"); click it to show them for that visit, and again to hide them.
- "N to buy", the footer's total and Buy All Here count only what the list shows; at a vendor, "N to buy" is what this vendor can sell you right now.
- A list with nothing left to buy says so instead of showing an empty box.
- Controller support: the two tabs and the line under the list are stops for the D-pad like the rows, and LB / RB switch between the tabs.
- New: profession tags on the Buy List. When the list has items for two or more professions, a row of tags shows under the tabs: All, then one for each profession. Click a tag to see only that profession's items (an item several professions use shows that profession's share); click it again, or All, to see everything. "N to buy", the total, Buy All Here and the Auctionator List follow the tag. Your tag is remembered for the whole account, at vendors and the Auction House alike.
- New: remove an item from the Buy List. Hold Shift over a row and its right side reads "Remove"; Shift-click takes the item off that list (Queue List and Guide List each keep their own) for this character. Your queue and Leveling Guide aren't changed. A line at the end of the list says how many you removed and puts them back with a click. A removed item comes back by itself once the list no longer needs it, or needs more of it than when you removed it.
- Fixed: what you buy on the Auction House now comes off the Buy List right away. Auction purchases arrive by mail, and the list used to keep asking for them until you opened a mailbox. The row's tooltip says how many are bought and waiting in the mail.
- Fixed: buying from a vendor through the Buy List could put the items back on the list for a moment when they arrived in the bags in two steps, or when something else was read in between. A purchase the vendor refused (bags full) now returns to the list after five seconds by itself.
- Fixed: after buying something by hand in the vendor's window, the Buy List follows at once, and a press on a row or Buy All Here in that same moment no longer buys what you just bought again: it buys only what is still short.
- At the Auction House, a Buy List row under the mouse reads "Left Click to Search" on its right, so it's clear what a click does ("Remove" while Shift is held).
- Controller support: Y on a Buy List row removes it (shown as "Remove" in the button hints); the profession tags and the put-back line are stops for the D-pad.

## 2.5.4
- Checked against Daylight UI 2.1.1.
- Fixed with Daylight UI 2.1.1: its bags now add what your own bank (and the account bank) holds to an item's tooltip, so a Buy List row's tooltip said it twice ("You have 12 in bags, 5 in the bank" under Daylight UI's own lines). The row now leaves it to Daylight UI and says only what's in the mail, as it already did when an alt holds the item. With Daylight UI's "Item counts on tooltips" switched off, the row says it all itself again.

## 2.5.3
- Checked against Daylight UI 2.0.
- Fixed: the Auction House Buy List didn't show with Daylight UI 2.0's new Auction House window. It now docks to that window: under it when there's room, else beside it. On a screen with no room on any side it stays folded to its tab on the window's corner, so it never covers the window by itself; click the tab to open the list over the window, and again to put it away. It follows the window when you drag or scale it, and moves to the game's own window when you swap to that one. With Daylight UI's Auction House turned off, on Daylight UI 1.9, or with DaylightMogul, it docks where it always did.
- Fixed: a click on a Buy List row did nothing at Daylight UI's Auction House window. It now opens the Buy tab and searches for that item. At the game's own window a click still puts the name in the search box.
- Fixed: with Mastercraft, a gathering node's "Turns gray in 30 more skill" line kept Mastercraft's own wording in Daylight UI 2.0's Rich tooltip style. It now reads the same in both tooltip styles.

## 2.5.2
- Checked against Daylight UI 1.9.6.
- Fixed: with the Recipes window in use, opening a game window in a fight could raise an "action blocked" error. Recipes told the game how wide its window is so the next game window opened beside it, and the game then ran that part of its window code as an addon's. Recipes no longer does (Daylight UI 1.9.6 made the same fix for its own windows), so a game window that opens beside the Recipes window sits where the game's own profession window would have put it.

## 2.5.1
- Daylight Recipes is now Glowey's Recipes (DaylightUI Plugin), so it's clear it's a plugin and not part of Daylight UI. Inside Daylight UI the section is Glowey's Recipes. Your settings are kept. New Auctionator shopping lists are named "Glowey's Recipes"; an old "Daylight Recipes" list stays until you delete it.

## 2.5.0
- Enchanting in the Docked Pane: pick an enchant in Daylight UI's or DaylightMogul's profession window and the pane gets the same tools as the Recipes window, docked along its bottom: the item slot (drag an item on it or pick one from your bags; right-click empties it), the item every enchant goes on, Auto-replace, a count and an Enchant button, and enchant runs with Next and Done. A run's buttons stay up on any tab until it's done. Works with a controller too.
- The Professions key (K) opens the Recipes window while Daylight UI's own profession window is off.

## 2.4.1
- Fixed: the Daylight Recipes window didn't open in 2.4.0. The file that builds it had grown past a limit of the game's Lua and failed to load (an error naming Window.lua and "more than 60 upvalues").

## 2.4.0
- New: Cooldowns, above Tracking at the foot of the professions list. Your recipes that can only be made once in a while (transmutes, Mooncloth, Cured Rugged Hide, and any other the game reports a cooldown on) each get a tile: ready with an accent ring, or gray with the time left. Click one to open that recipe. Ready times are kept per character across logouts.
- Controller support: the whole Daylight Recipes window works with a controller (D-pad over everything, LB / RB through the tabs, the right stick scrolls, Y for the right-click actions, B closes), and so do the shopping panels, the tours, the welcome and What's New.
- Tracking also finds Find Minerals and Find Herbs by name, in case a spell's number differs.
- Labels and buttons in Title Case, and "Daylight UI" written with a space.

## 2.3.0
- New: Tracking at the foot of the professions list in the Daylight Recipes window. The profession tracking spells you know (Find Minerals, Find Herbs) each have an icon; click one to turn it on or off, as the minimap's tracking menu does. The one on is in full color with an accent ring and Daylight UI's glow (in the style you picked for its main buttons); the rest are grayed. It follows changes made from the minimap, and hides when you know none.

## 2.2.1
- The window tour that starts by itself opens the Daylight Recipes window again. It asked the game to open a profession, which the game blocks unless you click, so no window showed.

## 2.2.0
- Everyone, including players who had Daylight Recipes before, sees the welcome and the tours once with this version.
- Keep My Window on the welcome leaves a window you already picked (the game's or the docked pane) as it is.
- New: a welcome on first launch that lists what Daylight Recipes takes over (your profession window, the panels at vendors, the auction house and trainers, recipe tooltips). Start Tour uses Recipes' window and starts the tour; Keep My Window keeps the one you had.
- New: tours, each shown once the first time you get there: the window (professions, tabs, recipe list, crafting, the swap button), the Leveling Guide, Missing and Queue tabs, the buy lists and trainer panel, and enchanting runs. Back, Next and Skip tour; Escape skips; a fight ends it.
- New: after an update, a short note with what changed.
- New Help card in the options: Retake Tour, What's new, and Revert to Daylight UI's Window (or DaylightMogul's, or the game's: whichever you had).
- Mastercraft's gathering node tooltips now read "Turns gray in 30 more skill", the color in its own color, instead of "Turns grey at +30 skill" (and "Gatherable in 5 more skill").
- New: tells you when a newer version is out. Your copy and those of players in your guild and group trade version numbers in the background, and one chat line says when there is a newer one to get through CurseForge or WowUp (once a session). Turn it off with "Tell me when a newer version is out" on the plugin's first options page; then nothing is sent either.
- Fix: you can link your profession to chat again. With the chat box open, Shift-click the profession's icon at the top of the window, or the profession in the list on the left (one that isn't open opens first, then goes into chat). Both tooltips say so.
- Fix: Shift-clicking a recipe, item or reagent into chat no longer relies on the game's old chat function, which is only there while its backward-compatibility addon is loaded.
- Recipes marked at vendors: a small square in your accent on any recipe a vendor sells that you or an alt on this realm and faction can learn and doesn't know yet. Bright when this character can learn it now, faint when it's for later (more skill needed) or for an alt. On Daylight UI's vendor page and the game's own vendor window (DaylightMogul's vendor window has no way in, so none there; the tooltip still says who it's for). Switch: "Mark recipes at vendors".
- Recipe item tooltips: "Known by" in class colors, and a new "Can learn" line with your characters who have the profession but not the recipe, and the skill it needs when theirs is short. Shown when any of your characters on this realm and faction has the profession, not only this one.
- Mastercraft: its own list of your characters on recipe items is switched off while ours shows, so it isn't said twice (asked once; "Hide Mastercraft's recipe lines" in the options gives it back).
- Translations: the new text in German, French, Spanish, Russian, Korean and Simplified Chinese.

## 2.1.0
- Leveling Guide: a light runs round the step you're on, and round its recipe in the recipe list wherever you scroll, so it's easy to find. It uses the glow style you picked for Daylight UI's main buttons (none when that's set to None or Daylight UI's motion is off). Turn it off with "Light up the guide's step" (Help around the game). Needs Daylight UI 1.8.4 or later.
- Swap button: on a window where Daylight UI 1.8.4 puts its own swap icon or "Daylight UI window" link, its tooltip says which window it opens and what Daylight UI's control beside it does.
- Translations: the new text in German, French, Spanish, Russian, Korean and Simplified Chinese.

## 2.0.7
- Daylight UI 1.8.4: the swap button no longer sits on top of Daylight UI's new swap icon in its profession window's header, or its "Daylight UI window" link on the game's profession window. It goes just left of them.

## 2.0.6
- Translations tidied: lines for text the plugin no longer shows are taken out of all six languages.

## 2.0.5
- Translations: this week's new text (camping, gathering pages, unlearn, the swap button and the first-load question, reputation lines) in German, French, Spanish, Russian, Korean and Simplified Chinese.
- Every recipe's sources are checked against QuestieDB (the Questie team's database, used under the GPLv3 terms they offer), and the Missing tab is corrected where ours were wrong or short.
- The Missing tab knows where far more recipes come from: of the 276 still listed as "Source not known yet", 201 now show their drops, vendors or quests. Forever's own patterns, plans and formulas are among them (the Sterling Silver and Shining Mithril plans, the Scorpid and Earthen patterns, the class armor sets), as are the classic ones whose only known source was QuestieDB (the Imperial Plate plans, a quest reward each).
- More places for the recipes that already had some: 2,089 more drops across 266 recipes, the lockboxes and junkboxes 142 recipes are found in, 75 more vendors (the Magram Clan Quartermaster's Forever formulas and plans, more vendors for the Sagefish recipes and reagent bags; never the bots engineers summon) and 8 more quest rewards.
- 230 NPCs a recipe names now have a spot on the map and a waypoint (Riverpaw Mongrel in Westfall, for one), and 333 that the data didn't know at all are added with theirs.
- Fix: drops from the other faction's NPCs (the Horde Runners an Alliance player fights, Stromgarde's men for the Horde) are listed for the faction that can fight them, not for their own.
- Fix: eight trainers and vendors listed for both factions are your faction's only (Angus Hammerhand and William Pickman for the Horde, Iaadaria Bitterwind and Granny Finespindle for the Alliance, among them), so the skill a recipe can be learned at no longer counts the other faction's trainer.
- Fix: wrong places taken away or moved: Teremus the Devourer is in the Blasted Lands only (not Stormwind), Stitches in Duskwood only, the Alliance Outrunners in the southern Barrens, and ten more NPCs.
- Fix: Formula: Enchant Chest - Minor Mana no longer lists Vance Undergloom in Brill, who teaches Enchanting but doesn't sell it.

## 2.0.4
- Its own icon: in the game's AddOns list and other menus (instead of the blank "?"), and on its page in Daylight UI's options.

## 2.0.3
- A swap button (two arrows) beside the X: on Daylight Recipes' window it switches to the game's own profession window, and on the game's window it switches back. The open profession moves across at once, and the window you pick stays picked. Not in a fight.
- New "Use Daylight Recipes' profession window?" question, asked once. Yes makes Daylight Recipes' window the one and switches Daylight UI's own profession window off (one reload, offered), so the swap button goes to the game's window. Picking Docked pane in the options brings Daylight UI's window back as it was. The Profession window choice now also has The game's window.
- Reputation recipes read "Nightclaw Druids: Friendly (Current Rep: Neutral)", each standing in the game's reputation colors (red for Hated and Hostile, orange for Unfriendly, yellow for Neutral, green from Friendly up).
- Herbalism, Skinning and Fishing are no longer grayed out on the left of the window: a click shows their own page, with your skill, your rank and when to train the next one (they have no recipes, so no recipe list or Leveling Guide).
- Mining is found under its own name too, so its smelting recipes and Leveling Guide open from the left; if the game won't open a profession from there, its page says which spell to cast instead.
- Text wraps instead of being cut off: long recipe, item and place names, prices and notes in the window, the pane and the buy and trainer lists take a second line, and a page drawn at one width is drawn again when its panel gets wider or narrower.
- Buttons fit their words in every language (Create All, Queue, Buy all here, Learn all...): when the crafting bar runs out of room, the count and Queue move to a row of their own above Create.
- The enchant item row, the pane's skill beside its tabs, and the buy list's total beside its button no longer run into each other.
- At a large Window size on a small screen, the window shrinks to fit instead of running off the screen.
- With Daylight UI 1.8.3: Create, Buy all here, Learn all and the Yes of the confirm box have Daylight UI's main-button look; a buy list's item tooltip no longer repeats your bags and bank when Daylight UI already lists every character's (the mail count stays).
- New: camping items. Herbalism, Skinning and Fishing's pages list theirs (Fishing's Fish Bowl, Fishing Rack and Fishing Hut, for one): what each does, what it takes and what you hold of it, the skill it needs, whether you know it, and how to learn it (a trainer or the quest "Camping 101", or a blueprint with where it drops and a waypoint). A new "Camping" entry on the left lists every profession's camping items, yours first.
- Fishing's page says where its next rank comes from: Expert is a book sold in Booty Bay, Artisan a quest from Nat Pagle in Dustwallow Marsh (with a waypoint to each), not a trainer.
- The Missing tab knows where far more recipes come from: of the 469 listed as "Source not known yet", 193 now show their vendors, drops, quests or reputation, from Polestar's data (GPL-3.0), Forever's own ones among them (the Gustwoven and Windraveled patterns: the Nightclaw Druids' vendor).
- Recipes that ask for a reputation say which and how much, with your standing beside it (green once you have it): "Nightclaw Druids: Friendly (you: Neutral)". For a recipe no data knows, the recipe item's own tooltip is read for it.
- Right-click one of your two primary professions on the left to unlearn it (as in the game's professions book), after an "Are you sure?" that names it and warns that its skill and recipes are lost. Its saved skill, recipes, Leveling Guide and queued recipes are forgotten with it.
- Fix: a skill-up while you gather (Herbalism 70 to 75) shows on the window's list of professions and the gathering page at once, with no profession window open.
- Fix: the window fits the screen again when the UI scale or the game's window size changes.
- Lighter: a page drawn again after its panel changed width redraws only that window (not the pane, the window and the buy lists together), and never the folded pane.
- The buy list's item tooltip keeps "You have..." unless Daylight UI (1.8.3 or later, its bags and its bank and alts viewer on) lists your characters' bags and bank there itself; the mail stays said.

## 2.0.2
- On German, French, Spanish, Russian, Korean and Chinese clients, words the game already translates (like Apprentice, Journeyman, Search, Yes and No) use the game's own translation instead of our draft.
- Item tooltips no longer show your alts' guide lines: only this character's own guides, for the professions it has learned.

## 2.0.1
- Item tooltips only speak of the professions this character has learned: "Used in", "Known by" and your own guides' lines (your alts' guide lines stay).
- Daylight Recipes speaks German, French, Spanish, Russian, Korean and Simplified Chinese (machine drafts, corrections welcome).
- Fixes for non-English game clients: the Leveling Guide makes Enchanting's rods and Engineering's tools again when the next recipes need them (the game names them in your language, and the guide only knew the English names); the trainer's "Recommended" list finds the recipes a trainer teaches by their name in your language too.
- Recipe, item, profession, zone and quest names are shown in your game's language wherever the game has them (the Missing tab, an alt's recipes, trainer reminders, item tooltips, the buy lists), with the English name only while the game hasn't loaded one yet.
- Searches find accented and Cyrillic letters whatever their case ("ä" finds "Ä", "б" finds "Б"), and lists sorted by name follow your language's alphabet.
- Window opacity: follows Daylight UI's by default, or set your own on the options page.

## 2.0.0
- New: Daylight Recipes' own profession window, in place of the game's and Daylight UI's. Your professions sit on the left (click one to open it) with your alts' below; the open profession's skill bar and five tabs across the top: Recipes, Leveling Guide, Materials, Queue and Missing.
- Recipes tab: the recipe list with a search, "Can make" and "Skill-ups" filters, categories that fold, and how many you can make of each; the picked recipe beside it with what it makes and needs, the materials you hold (bags, bank, mail, alts), its skill-up chance, costs and value, and Create, Create All or the item an enchant goes on. Stop ends a run of crafts.
- An alt's profession shows what that character knows, as of the last time they opened it.
- New: a buy list under the vendor window: every material your Leveling Guides and crafting queue still need that this character doesn't have (an alt holding some is mentioned, [Mira has 12], but not counted), a double-click to buy exactly that many (or "Buy all here"), each after an "Are you sure?" with its total cost; what this vendor doesn't sell is grayed out, [Not Available]. It folds away like the trainer's list.
- New: the same list at the Auction House, with its price and the vendor's side by side and which is cheaper; a click puts the item in the game's search box.
- New: "Recommended" beside a profession trainer: only the recipes your leveling route learns, with the skill range it uses each for, or "All Leveling Recipes Known". A click learns one, "Learn all" the lot. It folds away to a small tab like the old pane, and is not shown once the profession is at 300.
- New: the Leveling Guide (the old Plan tab): your goal (150, 225, 300 at a click) and progress, the step you're on as a card (what to make and how many, its progress, the materials with what you hold and what to buy, and Make, Queue and Show recipe buttons), then every next step numbered, with each rank to train on the way.
- New: a crafting queue. Queue a recipe from the Recipes tab or a step of the Leveling Guide; the Queue tab lists them with what they need, and "Craft next" makes the first one of the open profession. Every cast of a queued recipe takes one off it.
- What to buy is what the current character doesn't have: alts' holdings are mentioned ([Mira has 12]) but no longer subtracted.
- Enchanting for skill: an item row above the buttons holds the item your enchants go on (drag it in, or click to pick one). It is kept, so one cheap item takes enchant after enchant: the count, Enchant All, the queue and the Leveling Guide's Make set up a run of that many on it, one enchant a click (the game takes the answer to its "replace the enchant?" question only inside a click): after each, Next casts the next one. With Auto-replace on, that question is answered yes for you on each click.
- Leveling Guide, smarter route: Enchanting's rods and Engineering's tools are made when the next recipes need them (a step of their own, their materials on the buy list); recipes you'd buy from a vendor or the Auction House count, priced in; materials you can make yourself (bolts, bars) are priced at the cheaper of buying and making them, and a recipe making something the route needs counts what it saves; cooldown and holiday recipes are left out; a step keeps its recipe unless another is clearly cheaper; each step shows the two next-best recipes; a stretch no recipe covers is named and the route goes on past it.
- Leveling Guide, cheapest route by: Cheapest (materials), Vendor, Disenchant or Auction House: the last three take what you make off the cost (selling skips recipes under a 10% chance and ignores absurd prices).
- Auction House prices: how many are up is kept, and a vendor wins over an Auction House price only a little lower with fewer than 10 up. A scan over 12 hours old says so. With Auctionator loaded, the Auction House buy list becomes an Auctionator shopping list at a click.
- /recipes (or /dr) opens the window on your last profession, away from a crafting station too.
- It takes the place of DaylightMogul's profession window too (Mogul's prices are still used). Prefer Daylight UI's or Mogul's window? Options, Recipes, Profession window: "Docked pane" brings it back with the pane beside it.
- "Craft next" (the Leveling Guide's "Also good right now") lists your recipes that still give points, cheapest expected cost per point first (with the chance and how many you can make now); a click picks it in the profession window.
- New: a route to your target skill (your cap or the next rank's, or 300; click to change). For every point it takes the recipe with the cheapest expected cost per point, among the ones you know and the ones a trainer will teach by then, counting the misses on yellow and green recipes, and stops at each rank cap to tell you which rank to train. Each step shows the skill range, the recipe, about how many crafts and what they cost.
- New: the materials the route takes, less what the route makes on the way, with what's in your bags, bank (Forever's bank tabs and the account's shared ones too) and mail, what your alts on the realm hold, and what's left to buy and for how much, with who on your account can make it or which vendor sells it.
- New: Daylight Recipes no longer needs another addon. It keeps its own Auction House prices from what you browse and from a scan you start in the Leveling Guide (DaylightMogul's prices are used instead when it's loaded, and then nothing is read twice), learns vendor prices from the merchants you visit, and remembers every character's professions, recipes, bags, bank and mail.
- New: item tooltips (Daylight UI 1.7): which professions use a material and in how many recipes, what your plans (and your alts') need of it, and who on your account knows a recipe item.
- New: trainer reminders in chat when a skill-up opens new recipes at a trainer or a profession reaches its cap, and a small mark on the best recipe to skill up with in Daylight UI's recipe list. Each can be turned off on the options page.
- Fix: switching profession in DaylightMogul's window no longer keeps showing the last profession's recipe.
- Fix: the Missing tab shows the skill a trainer really asks for a recipe (it showed the orange threshold, which is off for a few hundred recipes), and no longer says "Skill 0" when the data doesn't know.
- Fix: recipes the data has no source for (many of Forever's own) are listed as "Source not known yet" instead of being left out, so the Missing tab no longer says you know every recipe when you don't.
- The skill-up chance follows the game's own color for recipes you know: orange is a sure point and gray none, with the thresholds only giving the odds on yellow and green. Recipes that give more than one point say so, and the cost per skill point counts it.
- Trainers, vendors and drops in a recipe's sources are listed nearest first (your zone, then your continent), so the six shown are the ones you can reach, and a waypoint goes to the nearest spawn.
- Lighter: the Missing tab no longer reads every recipe again on each bag change or rebuilds its list on each skill point (only learning a recipe, or opening the window, does), a recipe's sources are worked out once, and the list shows 60 recipes at a time with "Show more".
- Fix: after Daylight UI's profession window closes, a weapon skill-up no longer makes the pane forget your known recipes.

## 1.1.2
- All text in American English (gray, color and the like), in the game and in the docs.

## 1.1.1
- Lighter while a profession is open: a bag change or a craft no longer rebuilds the missing list (only learning a recipe does) or redraws the pane unless the skill changed; item data arriving redraws only a page waiting on that item; the missing list's search runs a moment after the last key instead of on every key.

## 1.1.0
- The pane folds away, like Daylight UI's damage meter: a small tab on its outer edge slides it out of sight, leaving only the tab against the profession window, and a click on the tab brings it back. It stays folded or open between sessions, on Daylight UI's profession window and DaylightMogul's.

## 1.0.0
- First release: a pane beside Daylight UI's profession window, or DaylightMogul's.
- Recipe page: skill-up chance (Overtime counted), every material priced from the Auction House (DaylightMogul) or the cheapest vendor (reputation and Bartering counted), total and cost per skill point, value on the Auction House, at a vendor and disenchanted with the profit each way, and the disenchant materials.
- Missing page: every recipe you don't know for the open profession, with its trainers, vendors, drops and quests, their places, and a waypoint on click.
- Recipe, source and disenchant data from ForeverRecipes (GPL-3.0).
