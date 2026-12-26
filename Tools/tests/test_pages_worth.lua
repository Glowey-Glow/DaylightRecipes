-- The recipe page's value and cost (Pages.Worth, Pages.Cost) and the list's summary rule, drawn on
-- the real Calc.lua and Prices.lua (mocks_prices.lua) through Calc.Verdict (PLAN-FINAL C#4,
-- decision 8): no tiny profit is drawn anywhere Recipes draws. A profit under the floors reads
-- "Under Profit Floors" in the off ink with no amount, for the Auction House, Vendor and
-- Disenchant ways alike; a loss reads "Loss per Craft" with a positive amount; only a profit that
-- clears every floor reads "Profit per Craft" with its amount. Material rows sit under "Materials
-- per Craft". A price over three days old is named and never in an amount.
-- luacheck: read globals T ADDON_ROOT
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local DAY = PW.DAY
local MAT, PRODUCT, DUST = 2589, 2575, 10940
local RECIPES = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 1 }, { PRODUCT, 1 } } }

local function World(o)
	local w = PW.World({ recipes = RECIPES, known = { [500] = true }, vendors = o.cost and { [MAT] = o.cost } or {},
		items = { [PRODUCT] = { sell = o.sell or 0 } } })
	if o.price then
		local lows = {}
		for i = 1, (o.days or 3) do lows[i] = o.price end
		w.Days(PRODUCT, lows, o.listed)
		w.Own(PRODUCT, o.price, o.age or 60, o.listed)
	end
	local ns = w.ns
	ns.Plural = function(n, one, many) return n == 1 and one or many end
	ns.SpellName = function(id) return "Spell " .. id end
	ns.HasData = function() return true end
	PG.Doc(ns)
	ns.Doc.Ago = function() return "2 days ago" end
	PG.Load(ns, "Pages.lua")
	-- (Its price-state line, shared with the route: RoutePage.PriceState.)
	PG.Load(ns, "RoutePage.lua")
	w.Pages = ns.Pages
	function w.Money(c) return PG.Plain(ns.Text.Money(c)) end
	function w.Worth()
		local d = PG.NewDoc()
		w.Pages.Worth(d, 500)
		return d
	end
	return w
end

-- The verdict row under a way's value row ("AH Estimate, After the 5% Cut", "Vendor", ...).
local function VerdictAfter(d, left)
	for i, e in ipairs(d.items) do
		if e.kind == "row" and e.left == left then
			local v = d.items[i + 1]
			return v and v.kind == "row" and v.indent == 8 and v or nil
		end
	end
end

T.case("2c Auction House profit: Under Profit Floors, no amount", function()
	local w = World({ cost = 144, price = 154 })
	local d = w.Worth()
	local v = VerdictAfter(d, "AH Estimate, After the 5% Cut")
	T.ok(v, "a verdict row under the Auction House's value")
	T.eq(v.left, "Under Profit Floors", "Under Profit Floors")
	T.eq(v.right, nil, "with no amount")
	T.eq(v.leftInk, "OFF", "in the off ink")
	T.ok(not d:Has("2c"), "the 2c is drawn nowhere")
	for _, text in ipairs(d:Texts()) do
		T.ok(not text:lower():find("profit per craft", 1, true), "the old \"%s profit per craft\" line is gone, however it is written: " .. text)
	end
end)

T.case("D2: a verdict with too few Price Days says so plainly under it", function()
	-- A big profit on one day of prices: Under Profit Floors on Price Days alone.
	local w = World({ cost = 100, price = 20000, days = 1, listed = 20 })
	local d = w.Worth()
	local v = VerdictAfter(d, "AH Estimate, After the 5% Cut")
	T.eq(v and v.left, "Under Profit Floors", "under the floors")
	-- (Said once, on the amount's row right above the verdict (fix round 2: the amount is marked
	-- with or without a verdict, and a card says nothing twice).)
	local amount
	for _, e in ipairs(d.items) do if e.kind == "row" and e.left == "AH Estimate, After the 5% Cut" then amount = e end end
	T.eq(amount and amount.sub, "Price Days: 1 of 14", "with the days that back it, never read as a bad market")
	T.eq(amount and amount.subInk, "WARN", "in the warning ink")
	T.eq(v and v.sub, nil, "not said again under it")
	local w3 = World({ cost = 100, price = 20000, days = 3, listed = 20 })
	local v3 = VerdictAfter(w3.Worth(), "AH Estimate, After the 5% Cut")
	T.eq(v3 and v3.left, "Profit per Craft (Estimate)", "3 days: profit, an estimate")
	T.eq(v3 and v3.sub, nil, "no days note, Estimate not said twice")
end)

-- Round 6: an item only an addon with no lowest posting prices (Auctioneer's market value): no
-- number at the basis, so no Auction House way (D3); a price is known, so the page doesn't say none
-- is. It says the basis has none.
T.case("an Auctioneer-only item: 'No price at the Median (14 Days).', never 'No price is known'", function()
	local w = World({ cost = 100 })
	w.ns.Sources = {
		External = function() return { id = "auctioneer", name = "Auctioneer", scans = false } end,
		Get = function(id, low) if id == PRODUCT and not low then return 5000 end end,
		HasLow = function() return false end,
		Quantity = function() return nil end,
		ScanHandedOff = function() return false end,
	}
	w.Calc.Forget()
	local d = w.Worth()
	T.ok(not d:Has("No price is known"), "not 'No price is known' while Auctioneer prices it")
	T.ok(d:Has("No price at the Median (14 Days)."), "says the basis has no number")
	T.eq(VerdictAfter(d, "AH Estimate, After the 5% Cut"), nil, "and no Auction House way (D3)")
	-- With no price anywhere it still says none is known.
	w.ns.Sources.Get = function() return nil end
	w.Calc.Forget()
	T.ok(w.Worth():Has("No price is known for it."), "nothing priced: 'No price is known for it.'")
end)

T.case("3c Vendor profit: Under Profit Floors, no amount", function()
	local w = World({ cost = 100, sell = 103 })
	local v = VerdictAfter(w.Worth(), "Vendor")
	T.ok(v and v.left == "Under Profit Floors" and v.right == nil, "Under Profit Floors, no amount")
end)

T.case("3c Disenchant profit: Under Profit Floors, no amount", function()
	local w = World({ cost = 100 })
	w.ns.DisenchantItems = { [PRODUCT] = { 1 } }
	w.ns.DisenchantProfiles = { [1] = { { DUST, 1, 1, 1 } } }
	w.Days(DUST, { 108, 108, 108 })   -- (102.6 after the 5% cut: 3c)
	w.Own(DUST, 108, 60)
	local v = VerdictAfter(w.Worth(), "Disenchant Estimate, on Average")
	T.ok(v and v.left == "Under Profit Floors" and v.right == nil, "Under Profit Floors, no amount")
end)

T.case("a 40c loss: Loss per Craft, 40c, never negative", function()
	local w = World({ cost = 200, price = 168 })
	local v = VerdictAfter(w.Worth(), "AH Estimate, After the 5% Cut")
	T.eq(v.left, "Loss per Craft (Estimate)", "Loss per Craft, sold on the Auction House: an estimate")
	T.eq(v.right, w.Money(40), "40c")
	T.eq(v.leftInk, "BAD", "in the bad ink")
	T.ok(v.right:sub(1, 1) ~= "-", "a positive amount")
end)

T.case("a profit past every floor: Profit per Craft, its amount, Estimate", function()
	local w = World({ cost = 10000, price = 20000, listed = 40 })
	local v = VerdictAfter(w.Worth(), "AH Estimate, After the 5% Cut")
	T.eq(v.left, "Profit per Craft (Estimate)", "Profit per Craft, said to be an estimate")
	T.eq(v.right, w.Money(9000), "90s")
	T.eq(v.leftInk, "GOOD", "good ink")
	T.eq(v.sub, nil, "said once")
end)

-- (Owner, 2026-12-21: an amount that goes by an Auction House price always says Estimate; a vendor's never.)
T.case("Estimate goes by the prices: vendors alone never, an Auction House price always, checked or not", function()
	local function Cost(w)
		local d = PG.NewDoc()
		w.Pages.Cost(d, 500)
		return d
	end
	-- Bought and sold at vendors: no estimate anywhere.
	local w = World({ cost = 100, sell = 20000 })
	local d = Cost(w)
	T.eq(d:Find("Cost per Craft") and d:Find("Cost per Craft").right, w.Money(100), "a vendor's material: Cost per Craft")
	T.ok(not d:Has("Estimate"), "vendors alone: never Estimate")
	local v = VerdictAfter(w.Worth(), "Vendor")
	T.ok(v and v.left == "Profit per Craft" and v.right == w.Money(19900), "sold to a vendor: Profit per Craft")
	-- The material from the Auction House: the cost and the vendor sale's profit are estimates.
	w = World({ sell = 20000 })
	w.Days(MAT, { 300, 300, 300 }, 40)
	w.Own(MAT, 300, 60, 40)
	w.Calc.Forget()
	d = Cost(w)
	T.eq(d:Find("Cost per Craft (Estimate)") and d:Find("Cost per Craft (Estimate)").right, w.Money(300), "an Auction House material: the same amount, an estimate")
	T.eq(d:Find("Cost per Craft"), nil, "not the plain word")
	T.eq(d:Find("Item " .. MAT .. " · Auction House").sub, "Estimate: " .. w.Money(300) .. " Each", "the material's own row too")
	T.ok(d:Line1("Estimate · Prices Under a Day Old"), "and how old its price is")
	v = VerdictAfter(w.Worth(), "Vendor")
	T.eq(v and v.left, "Profit per Craft (Estimate)", "a vendor sale of it: the profit rests on the material's price")
	-- Its listings just read by Check Prices: an estimate still, with when.
	w.Prices.SetSteps(MAT, { { q = 50, p = 300 } })
	w.Calc.Forget()
	d = Cost(w)
	T.eq(d:Find("Cost per Craft (Estimate)") and d:Find("Cost per Craft (Estimate)").right, w.Money(300), "checked: an estimate")
	T.ok(d:Line1("Estimate · Prices Checked 1 Min Ago"), "with how long ago: " .. table.concat(d:Texts(), " | "))
	T.ok(not d:Has("Exact"), "never Exact")
end)

T.case("a material made from Auction House ones: an estimate, with their prices' age", function()
	local PART, RAW = 2840, 2770
	local w = PW.World({ recipes = { [500] = { 197, { 1, 10, 20, 30 }, { PART, 2 }, { PRODUCT, 1 } },
		[501] = { 197, { 1, 10, 20, 30 }, { RAW, 1 }, { PART, 1 } } }, known = { [500] = true, [501] = true },
		items = { [PRODUCT] = { sell = 0 } } })
	w.Days(RAW, { 200, 200, 200 }, 40)
	w.Own(RAW, 200, 60, 40)
	local ns = w.ns
	ns.Plural = function(n, one, many) return n == 1 and one or many end
	ns.SpellName = function(id) return "Spell " .. id end
	ns.HasData = function() return true end
	PG.Doc(ns)
	PG.Load(ns, "Pages.lua")
	PG.Load(ns, "RoutePage.lua")
	local _, _, _, _, how, ah = w.Calc.MakeOrBuy(PART, 2, 2, 197)
	T.ok(how == 501 and ah == true, "made, from an Auction House material: Calc says so")
	T.eq(w.Calc.Cost(500).ah, true, "and so does the recipe's cost")
	local d = PG.NewDoc()
	ns.Pages.Cost(d, 500)
	T.ok(d:Find("Cost per Craft (Estimate)"), "Cost per Craft (Estimate): " .. table.concat(d:Texts(), " | "))
	T.ok(d:Has("Spell 501, Estimate: "), "the made material's row: an estimate")
	T.ok(d:Line1("Estimate · Prices Under a Day Old"), "its own material's price: how old")
end)

T.case("the summary line's sale: only by a way that clears the floors", function()
	-- (WindowList's rule, read as it reads it: Calc.Verdict per way, "Sells for %s per Craft" only on GOOD.)
	local function Sells(w)
		for _, route in ipairs(w.Calc.Worth(500).routes) do
			local v = w.Calc.Verdict(500, route.label)
			if v and v.amount and v.ink == "GOOD" then return route.value end
		end
	end
	T.eq(Sells(World({ cost = 144, price = 154 })), nil, "2c: no sale said")
	T.eq(Sells(World({ cost = 10000, price = 20000, listed = 40 })), 19000, "a real profit: its sale value")
	local src = assert(io.open(ADDON_ROOT .. "/WindowList.lua", "rb")):read("*a")
	T.ok(src:find('Calc.Verdict(spell, route.label)', 1, true) and src:find('L["Sells for %s per Craft"]', 1, true),
		"WindowList draws its summary through that rule")
	T.ok(not src:find('Sells for %s (Auction House)', 1, true), "the ungated sale line is gone")
end)

T.case("the materials: per Craft in the heading; an old price named, never priced", function()
	local w = World({ cost = 100 })
	local d = PG.NewDoc()
	w.Pages.Cost(d, 500)
	T.ok(d.items[1].kind == "heading" and d.items[1].text == "Materials per Craft", "Materials per Craft")
	-- (A material whose only Auction House price is 5 days old: no amount, named.)
	local w2 = World({})
	w2.Own(MAT, 300, 5 * DAY)
	local d2 = PG.NewDoc()
	w2.Pages.Cost(d2, 500)
	-- (Its source word after the name since 2026-12-16, DESIGN 2.1's grammar: an old Auction House price.)
	local row = d2:Find("Item " .. MAT .. " · Auction House")
	T.ok(row and row.right == nil, "no amount from a price over three days old")

	T.eq(row.sub, "Price Over 3 Days Old", "said so under it")
	-- (Said once: its row says it, so no "Prices Over 3 Days Old" line names it again under the
	-- cost, and no "Estimate · Prices 5 Days Old" line restates its age.)
	T.ok(not d2:Has("Prices Over 3 Days Old"), "not named a second time under the cost")
	-- (Its age is 5 days: "Prices 5 Days Old" or "Stale (5 Days Old)", never the row's own "Over 3 Days Old".)
	T.ok(not d2:Has("5 Days Old"), "no age line about a price already said to be old")
	local n = 0
	for _, text in ipairs(d2:Texts()) do
		if text:lower():find("over 3 days old", 1, true) then n = n + 1 end
	end
	T.eq(n, 1, "the old price said once on the page")
end)

T.case("Auction House Cut: Neutral takes 15% off every sale value and says so; Faction 5%", function()
	-- 200 at 20000 cost 10000: Faction 19000 (90s profit), Neutral 17000 (70s profit).
	local w = World({ cost = 10000, price = 20000, listed = 40 })
	local Calc = w.ns.Calc
	T.eq(Calc.Cut(), 0.05, "no setting saved: the faction houses' 5%")
	local ah
	for _, r in ipairs(Calc.Worth(500).routes) do if r.label == "Auction House" then ah = r end end
	T.eq(ah and ah.value, 19000, "Faction: 20000 less 5%")
	T.ok(VerdictAfter(w.Worth(), "AH Estimate, After the 5% Cut"), "the row says 5%")
	w.settings.ahCut = "neutral"
	Calc.Forget()
	T.eq(Calc.Cut(), 0.15, "Neutral: 15%")
	T.eq(w.ns.API and w.ns.API.AHCut and w.ns.API.AHCut() or Calc.Cut(), 0.15, "and what Profit is told")
	ah = nil
	for _, r in ipairs(Calc.Worth(500).routes) do if r.label == "Auction House" then ah = r end end
	T.eq(ah and ah.value, 17000, "Neutral: 20000 less 15%")
	T.eq(ah and ah.profit, 7000, "the profit with it")
	local d = w.Worth()
	local v = VerdictAfter(d, "AH Estimate, After the 15% Cut")
	T.ok(v, "the row says 15%")
	T.ok(not d:Has("After the 5% Cut"), "and 5% nowhere")
	T.eq(v.right, w.Money(7000), "70s profit per craft")
	-- A disenchanted dust sold at 1000: 850 after a neutral house's cut.
	w.ns.DisenchantItems = { [PRODUCT] = { 1 } }
	w.ns.DisenchantProfiles = { [1] = { { DUST, 1, 1, 1 } } }
	w.Days(DUST, { 1000, 1000, 1000 })
	w.Own(DUST, 1000, 60)
	Calc.Forget()
	local de = Calc.Disenchant(PRODUCT)
	T.eq(de and de.mats[1].sale, 850, "a disenchant's dust: 1000 less 15%")
	w.settings.ahCut = nil
	Calc.Forget()
end)

-- Round 7 (PRICE-WORDING-AUCTIONEER-lowest): the same under every basis. Under Lowest Posting
-- Calc.AH reads only lowest buyouts, which Auctioneer has none of, so "known" asks for any price.
for _, basis in ipairs({ "lowest", "average", "median" }) do
	T.case("an Auctioneer-only item under " .. basis .. ": never 'No price is known'", function()
		local w = World({ cost = 100 })
		w.settings.priceBasis = basis
		w.ns.Sources = {
			External = function() return { id = "auctioneer", name = "Auctioneer", scans = true } end,
			Get = function(id, low) if id == PRODUCT and not low then return 5000 end end,
			HasLow = function() return false end,
			Quantity = function() return nil end,
			ScanHandedOff = function() return true end,
		}
		w.Calc.Forget()
		local d = w.Worth()
		T.ok(not d:Has("No price is known"), "not 'No price is known' while Auctioneer prices it")
		T.ok(d:Has(("No price at the %s."):format(w.Calc.BasisWord(basis))), "names the basis with no number")
		T.eq(VerdictAfter(d, "AH Estimate, After the 5% Cut"), nil, "no Auction House way (D3)")
		w.ns.Sources.Get = function() return nil end
		w.Calc.Forget()
		T.ok(w.Worth():Has("No price is known for it."), "nothing priced: 'No price is known for it.'")
	end)
end

return T.done()
