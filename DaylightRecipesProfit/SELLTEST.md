# Profit sell-through week (before 1.0.0)

Goal: find out whether the plan's top rows sell at the price Profit counts on, and whether its
crafts-per-row are too many. One week, both houses (US-PvP, US-PvE), one character each.

## Day 1: pick and post
1. Scan the Auction House (Profit tab's scan row, or the Queue tab's), open the profession, Profit tab,
   Spend 25%.
2. Take the **top 3 plan rows** on each house. (Since 5.1.0 a recipe without a usual price is never
   planned, and nothing under the profit floors shows: lower the floors on the page if the plan is
   empty, and note which floors were used.)
3. Queue the Plan, craft, post everything the plan made at **Profit's price**: the lower of the
   lowest listing now and the tooltip's Usual Price (the lowest listing when there's no usual price),
   48 h duration. No undercut.
4. Write one line per row in the table below (posted count, price, deposit).

## Days 2-7
- Read the mail each day: count **sold** (Auction successful) and **expired** (Auction expired) per row.
- Repost expired ones once, at the then-current Profit sale price; note the new price.
- Do not change Spend or the rows mid-week.

| House | Item | Plan crafts | Posted | Price each | Deposit | Sold | Expired | Reposted | Gold in (after cut) | Gold out (mats + deposits lost) |
|---|---|---|---|---|---|---|---|---|---|---|
| | | | | | | | | | | |

## Reading the result (after day 7)
- **Sell-through** = sold / posted, per row.
- **Add an undercut** if most rows sold only after a repost at a lower price, or the first post's
  sell-through is under 50% while the item kept trading (others' listings moved): the sale price is
  too high; try 1-3% off and retest.
- **Plan size too big** if rows sold some but not all within 7 days (say 30-80% sell-through) at a
  steady price: the "tenth of what's listed" guess overshoots; lower it (e.g. a twentieth, max 5).
- **Leave it** if 80%+ sold within two posts and gold in > gold out on each row.
- **Floors**: note whether rows near Least Return / Least per Craft sold as well as the others.
- Any row that lost gold overall (deposits lost + mats > gold in): note why (undercut war, wrong
  price, slow item) before deciding.
