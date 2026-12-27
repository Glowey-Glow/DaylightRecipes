# Glowey's Recipes: Profit

## 5.9.1 (in the Glowey's Recipes 5.9.1 download)

- Fixed: Plan: Queue the Plan works again after its recipes were taken out of the queue. With only some of the plan's own recipes missing, it adds just those, and crafts already made aren't asked for again. Before, it said Plan Queued and added nothing.
- Fixed: Plan: Check Prices now goes through every item the plan buys. Before, it stopped after the first.

## 5.8.0 (in the Glowey's Recipes 5.8.0 download)

- Prices: every amount that uses an Auction House price now says Estimate, as those prices change so often: Profit per Craft (Estimate), Sale Estimate After the 5% Cut, Profit If All Sell (Estimate), and Materials per Craft (Estimate) and Total Crafting Estimate when a material is bought there. The amounts themselves are worked out as before.
- Plan: after Check Prices it says Estimate and how long ago the prices were checked. Exact Costs is now only for a plan with no material priced at the Auction House.
- Text: labels and status words are in Title Case, such as Learn It First and Over Usual Price.
- Fixed: Plan: an amount in the line under a row, such as 12g 34s 56c, is no longer split across two lines. It moves to the next line whole.

## 5.1.0 (in the Glowey's Recipes 5.1.0 download; its lines are in that CHANGELOG.md too)
- Numbers: every price, cost and profit is Glowey's Recipes' own (one price pipeline): the sale is the lower of the price now and the usual price, less the 5% cut; each material the cheaper of buying and making it, an Auction House material at the higher of now and usual until Check Prices reads its listings. Profit no longer keeps a price history of its own (Glowey's Recipes took it in once).
- Profit floors: a recipe shows only when it makes at least 20% and 25s per craft, from a price seen on 3 of the last 7 days and at most 3 days old. The rest are one line ("12 recipes under the floors.") with a Change Floors link. A plan must make 2g, else "No plan clears the floors." and which floor the best plan missed, with no amount.
- Floors on the page: Least Return, Least per Craft, Least per Plan and Price Days pickers under Spend (the same settings as Options > Glowey's Recipes > Profit Floors).
- No usual price: at most 1 craft (from 5.3.0; before it, none).
- Estimate or Exact Costs: the plan says Estimate (with how old its prices are) until Check Prices at the Auction House reads the listings; then the plan is worked out again, and a pick that no longer clears the floors drops.
- Plan: best profit per craft first; a suspect price (over 6x its materials) last in the list; a material with a cooldown is made once, the rest bought; "Profit If All Sell".
- Tooltip: Price Days (5 of 7), Deposit If Unsold when the game says it, and Sure or Estimate.
- Known and Learnable: a recipe to learn says how many crafts pay the learning back.
- Needs Glowey's Recipes 5.1.0.
- Auction House cut: the sale follows Glowey's Recipes' Auction House Cut setting (5% at a faction house, 15% at a neutral one), and the tooltip's "Sale After the 5% Cut" says which.

## Pilot (not released)
- Every amount says its scale: a recipe's row has its profit alone on the right with "Profit per craft" starting the line under it; the plan's rows have "Profit in all · Cost in all 49g 20s"; the plan's totals are two label rows, Cost in All and Profit in All (the Leveling Guide's), instead of a sentence; the tooltip reads Materials per Craft, Auction House, After the 5% Cut, Profit per Craft.
- One line under each row: "Profit per craft", then the one warning that matters most, in the warning ink (learn it first / buy the recipe first, check this price, price is stale, selling slowly); none: the line is quiet. The rest moves to the tooltip: "First, learn it from a trainer (1g 50s) at 275.", "Also: ...", "Market: ...", "Returns 38% on the gold.", "It's on a cooldown.", or "Price history: 1 day of 3".
- The pickers say what they do: Show Recipes (Known / Known and Learnable) and Spend (10% to 100% of My Gold); the plan's line is "Up to 60g of your 240g."; the last note is one line: "Sales are guessed from your scans: the more days, the better."
- Controller: Menu-left on a known recipe's row queues one ("Queue 1" in the hint bar), through Glowey's Recipes' window (needs Glowey's Recipes from this pilot).
- Its words are Glowey's Recipes' (in its Locales), so this needs Glowey's Recipes from the same pilot.
- Sales aren't guessed any more: "about N sell a day", "selling well" and "selling slowly" are gone (a count of listings that fell from one scan to the next was as much auctions running out as sales). The price history keeps a day and a price; the usual price and the trend stay. The note under the list says it: "Sales aren't known: the plan makes up to a tenth of what's listed."
- The plan is more careful. Nothing listed to go by: the recipe stays in the list but isn't planned (it counted five crafts). No usual price yet: one craft at most, and the plan's row says "no usual price yet".
- Cooldowns are Glowey's Recipes' own: the tooltip says "On cooldown: 5h 12m left." only while the recipe cools down (it said "On cooldown." of every Transmute, ready or not), and a recipe cooling down stays out of the plan until it's ready.
- Queue the Plan queues a plan once: pressed again it adds nothing and says "Plan already queued: see the Queue tab."; the button reads Plan Queued until the plan changes.
- Why a recipe is missing: a line under the list counts the recipes hidden because a material has no price ("3 more need a material price."), and a listed recipe's tooltip says why it isn't in the plan ("Not in the plan: under 10% return." / "sales not known" / "over the budget").
- A price from an addon that keeps no age (TradeSkillMaster, Auctioneer) isn't filed in the price history as today's, and Daylight UI's daily lows aren't mixed into it.
- Words and clicks: the plan's rows no longer offer a Shift-click they don't have ("Click: Recipe"); a recipe to learn opens where it's taught (the Missing tab; needs Glowey's Recipes from this pilot); "Profit covers only this character's" (no "your"); the price note uses the window's quiet ink; the login line when Glowey's Recipes is too old is in all six languages.
- The Leveling Guide is gone from Glowey's Recipes, and with it the hand-off of this plugin's price history (API.AddHistory).

## 1.0.0 (in testing)
- Changed: what binds when it's made (bind on pickup) can't be sold, so Profit leaves it out entirely: it's no longer a row, a pick of the plan, or counted among the recipes with a price. The line under an empty list counts only what can be sold, says "1 recipe has a price" in the singular, and says so when nothing a profession makes can be sold on the Auction House (it said none of the recipes "sells for more than its materials" when the only ones that did were bound). An item the game hadn't sent yet when the list was worked out is looked at again when it comes: bound, the list, the plan and that line are worked out again without it (they kept it until the next price change).
- Changed: when your gold changes, the page is drawn again only while the Profit tab is on show (with Glowey's Recipes 4.1.1 or later: its API.Showing); when you open the tab later it's drawn then, with the gold you have at that moment. With an older Glowey's Recipes it redraws as before.
- Changed: the recipe tooltip's labels are in Title Case: "Sells for, After the 5% Cut (Makes 2)", "Usual Price (the Week's Median)", "Listed at Your Last Scan".
- Fixed: the plan no longer counts an item both as sold and as used. When one pick makes an item to sell and another pick would buy that item, the crafting queue uses the ones you make instead of buying them, so they aren't sold either: the plan's cost and profit now say so, and a pick whose items would only replace cheaper ones you could buy leaves the plan.
- License change: Glowey's Recipes: Profit is now All Rights Reserved (free to download and play), like Glowey's Recipes from 4.0.0. The beta zips handed out so far were GPL 3.0 and stay so.
- Beta 5: the budget is a share of the gold you carry (10%, 25%, 50%, 75% or all of it; half to start), so a plan never asks for gold you don't have. The plan says what it may spend. It's worked out again when your gold changes.
- Beta 4: Learnable Too lists only the recipes you could learn now, your profession skill at or past what each asks (not ones whose requirement isn't known).
- Beta 4: until three days of your own scans say how many sell a day, the plan makes at most 10 of an item, or a tenth of what's listed if that's fewer (it was a quarter of what's listed, which planned hundreds of crafts).
- Beta 4: the plan leaves out recipes returning under 10% on their materials: a price's daily wobble or one undercut takes that. They still show in the list.
- A Profit tab in Glowey's Recipes' profession window: every recipe of the open profession that sells on the Auction House for more than its materials cost, best profit first.
- Its sale price is the lower of the price now and the item's usual price (the median of the last week's prices), less the 5% cut, so one undercut or one dear listing doesn't make a recipe look better than it is.
- Materials are costed the cheaper way: bought, or made with a recipe you know (bolts from cloth, bars from ore). Bought in bulk, they're costed from the Auction House's real listings when those are fresh, across the whole plan.
- What the market says, from a price history this plugin keeps (one sighting a day, two weeks): whether an item is up or down on its usual price, whether it's selling well or slowly, and about how many sell a day. The plan makes no more of an item than the market takes.
- With Daylight UI's Auction House in use, its last 14 days of daily lows fill the days the history lacks, so the usual price and the trend are there from the first day (selling and daily sales still come from your own scans, which know how many are listed).
- A plan for the budget you pick (25g to 1000g, or no limit), best return on the gold first; Queue the Plan puts it in the crafting queue, materials you make on the way first, and the vendor and Auction House strips list what to buy.
- "Learnable Too" also searches the recipes you could learn, with where and for how much.
- Needs Glowey's Recipes 3.3.0 or later. The idea of a whole-profession profit search with a shopping list is OneForAll's (by Smoergi, GPL-3.0), worked out here our own way.
