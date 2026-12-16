-- The floor gate (Calc.WorthIt / Calc.Verdict, PLAN-FINAL §4.5, C#4/C#7/C#9) and what a page
-- draws from it: a profit under the floors is never an amount ("Under Profit Floors", no money), a
-- loss is "Loss per Craft" with a positive amount, and only a craft that clears every floor reads
-- "Profit per Craft" with its amount. The same for the Vendor and Disenchant ways. The floors are
-- Recipes settings with fixed choices. On the real Calc.lua and Prices.lua (mocks_prices.lua).
-- luacheck: globals C_AuctionHouse
-- luacheck: read globals T ADDON_ROOT
-- luacheck: globals GAME
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local DAY = PW.DAY
local MAT, PRODUCT, DUST = 2589, 2575, 10940
local RECIPES = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 1 }, { PRODUCT, 1 } } }

-- A world where one craft's material costs `cost` (a vendor's) and the product sells for `price`
-- now (usual: the same, on `days` days), seen `age` seconds ago, `listed` up.
local function World(o)
	local w = PW.World({ recipes = RECIPES, known = { [500] = true }, vendors = { [MAT] = o.cost },
		items = { [PRODUCT] = { sell = o.sell or 0 } } })
	if o.price then
		local lows = {}
		for i = 1, (o.days or 3) do lows[i] = o.price end
		w.Days(PRODUCT, lows, o.listed)
		w.Own(PRODUCT, o.price, o.age or 60, o.listed)
	end
	return w
end
local function has(list, x)
	for _, v in ipairs(list) do if v == x then return true end end
	return false
end

T.case("the floors: Recipes settings, their defaults and choices", function()
	local w = World({ cost = 100 })
	local f = w.Calc.Floors()
	T.eq(f.margin, 0.20, "Least Return 20%")
	T.eq(f.craft, 2500, "Least per Craft 25s")
	T.eq(f.plan, 20000, "Least per Plan 2g")
	T.eq(f.days, 3, "Price Days 3")
	T.eq(w.Calc.SetFloor("margin", 0.33), false, "not one of its choices: refused")
	T.eq(w.settings.profitMargin, nil, "and not saved")
	T.eq(w.Calc.SetFloor("profitMargin", 0.10), true, "a choice: saved")
	T.eq(w.Calc.Floors().margin, 0.10, "read back")
	w.settings.profitDays = 4
	T.eq(w.Calc.Floors().days, 3, "a saved value that isn't a choice reads as the default")
end)

T.case("2c profit on the Auction House: Under Profit Floors, no amount", function()
	-- sale 154 x 0.95 = 146, cost 144: 2c.
	local w = World({ cost = 144, price = 154 })
	local ok, fails, v = w.Calc.WorthIt(500)
	T.eq(ok, false, "fails")
	T.ok(has(fails, "margin") and has(fails, "craft"), "on margin and per craft")
	T.eq(v.profit, 2, "the profit is 2c")
	local verdict = w.Calc.Verdict(500)
	T.eq(verdict.word, "Under Profit Floors", "the page says Under Profit Floors")
	T.eq(verdict.amount, nil, "with no amount")
	T.eq(verdict.ink, "OFF", "in the off ink")
end)

T.case("R5's belt: 19.8% and 22s per craft fails", function()
	local w = World({ cost = 11100, price = 14000 })   -- 14000 x 0.95 = 13300: 2200 profit
	local ok, fails, v = w.Calc.WorthIt(500)
	T.eq(v.profit, 2200, "22s per craft")
	T.eq(ok, false, "fails")
	T.ok(has(fails, "craft"), "per craft")
	T.ok(has(fails, "margin"), "and margin (19.8%)")
end)

T.case("what clears every floor reads Profit per Craft, its amount, an Estimate", function()
	local w = World({ cost = 10000, price = 20000, listed = 40 })   -- 19000 - 10000
	local ok, fails, v = w.Calc.WorthIt(500)
	T.eq(ok, true, "passes (" .. table.concat(fails, ",") .. ")")
	T.eq(v.confidence, "likely", "3 days of prices: likely, not sure")
	local verdict = w.Calc.Verdict(500)
	T.eq(verdict.word, "Profit per Craft", "Profit per Craft")
	T.eq(verdict.amount, 9000, "90s")
	T.eq(verdict.ink, "GOOD", "good ink")
	T.eq(verdict.estimate, true, "an Estimate")
end)

T.case("a loss: Loss per Craft and a positive amount", function()
	local w = World({ cost = 200, price = 168 })   -- 160 - 200 = -40
	local verdict = w.Calc.Verdict(500)
	T.eq(verdict.word, "Loss per Craft", "Loss per Craft")
	T.eq(verdict.amount, 40, "40c, never -40 or 0")
	T.eq(verdict.ink, "BAD", "bad ink")
end)

T.case("days, age, listed", function()
	local w = World({ cost = 10000, price = 20000, days = 2 })
	local ok, fails = w.Calc.WorthIt(500)
	T.eq(ok, false, "two days of prices: fails")
	T.ok(has(fails, "days"), "on days")
	T.eq(w.Calc.Verdict(500).word, "Under Profit Floors", "drawn as under the floors")
	local w2 = World({ cost = 10000, price = 20000, age = 4 * DAY })
	ok, fails = w2.Calc.WorthIt(500)
	T.eq(ok, false, "a price 4 days old: fails")
	T.ok(has(fails, "age"), "on age")
	T.eq(w2.Calc.Verdict(500), nil, "and no Auction House line at all")
	local w3 = World({ cost = 10000, price = 20000, listed = 0 })
	ok, fails = w3.Calc.WorthIt(500)
	T.eq(ok, false, "none listed: fails")
	T.ok(has(fails, "listed"), "on listed")
	local w4 = World({ cost = 10000, price = 20000, days = 4 })
	w4.settings.profitDays = 5
	local _, fails4 = w4.Calc.WorthIt(500)
	T.ok(has(fails4, "days"), "Price Days 5: four days fail")
	w4.settings.profitDays = 3
	w4.Calc.Forget()
	T.eq((w4.Calc.WorthIt(500)), true, "Price Days 3: they pass")
end)

T.case("Price Days changes the gate, never a cost", function()
	local w = World({ cost = 144, price = 154 })
	local before = w.Calc.PlanCost(MAT, 10)
	w.settings.profitDays = 7
	w.Calc.Forget()
	T.eq(w.Calc.PlanCost(MAT, 10), before, "the same plan cost")
	T.eq(w.Calc.Worth(500).cost, 144, "the same craft cost")
end)

T.case("the Vendor way: 3c profit is under the floors", function()
	local w = World({ cost = 100, sell = 103 })
	local verdict = w.Calc.Verdict(500, "Vendor")
	T.eq(verdict.word, "Under Profit Floors", "Under Profit Floors")
	T.eq(verdict.amount, nil, "no amount")
	local w2 = World({ cost = 100, sell = 10000 })
	verdict = w2.Calc.Verdict(500, "Vendor")
	T.eq(verdict.word, "Profit per Craft", "a big vendor profit passes (no days needed)")
	T.eq(verdict.amount, 9900, "its amount")
end)

T.case("the Disenchant way: 3c profit is under the floors; each dust a product", function()
	local w = World({ cost = 100 })
	w.ns.DisenchantItems = { [PRODUCT] = { 1 } }
	w.ns.DisenchantProfiles = { [1] = { { DUST, 1, 1, 1 } } }
	-- (108 x 0.95 = 102.6: a dust sold as a product is, after the 5% cut: 3c over the 100 cost.)
	w.Days(DUST, { 108, 108, 108 })
	w.Own(DUST, 108, 60)
	local verdict = w.Calc.Verdict(500, "Disenchant")
	T.eq(verdict.word, "Under Profit Floors", "Under Profit Floors")
	T.eq(verdict.amount, nil, "no amount")
	local w2 = World({ cost = 100 })
	w2.ns.DisenchantItems = { [PRODUCT] = { 1 } }
	w2.ns.DisenchantProfiles = { [1] = { { DUST, 1, 1, 1 } } }
	w2.Own(DUST, 9000, 60)
	local ok, fails = w2.Calc.WorthIt(500, "Disenchant")
	T.eq(ok, false, "a dust seen on one day only: fails")
	T.ok(has(fails, "days"), "on days")
end)

T.case("C#7: a deposit, known or not, never changes the profit", function()
	local w = World({ cost = 10000, price = 20000 })
	local _, _, v1 = w.Calc.WorthIt(500)
	T.eq(w.Calc.Deposit(PRODUCT), nil, "the game says no deposit here")
	C_AuctionHouse.CalculateCommodityDeposit = function() return 300 end
	w.Calc.Forget()
	T.eq(w.Calc.Deposit(PRODUCT), 300, "now it does")
	local _, _, v2 = w.Calc.WorthIt(500)
	T.eq(v2.profit, v1.profit, "the same profit")
	C_AuctionHouse.CalculateCommodityDeposit = nil
end)

T.case("the API hands out the same", function()
	local w = World({ cost = 10000, price = 20000 })
	local ok = w.API.WorthIt(500)
	T.eq(ok, true, "API.WorthIt")
	T.eq(w.API.Verdict(500).amount, 9000, "API.Verdict")
	T.eq(w.API.Floors().craft, 2500, "API.Floors")
	T.eq(w.API.minor, 4, "API minor 4 (OnDress; 3: Ignored)")
	local worth = w.API.Worth(500)
	worth.routes[1].profit = 1
	T.eq(w.Calc.Worth(500).routes[1].profit, 9000, "API.Worth is a copy")
end)

-- Review fixes (BUILD-STATUS Review): the disenchant value is a sale like the Auction House's, an
-- incomplete one is no route, an empty fresh search is no exact price, and "Exact" lasts 15 minutes.
T.case("review: each dust sold at Price Basis (the median), less the 5% cut", function()
	local w = World({ cost = 100 })
	w.ns.DisenchantItems = { [PRODUCT] = { 1 } }
	w.ns.DisenchantProfiles = { [1] = { { DUST, 1, 1, 1 } } }
	w.Days(DUST, { 100, 100, 100 })
	w.Own(DUST, 200, 60)   -- now 200, usual 100
	local de = w.Calc.Disenchant(PRODUCT)
	T.eq(de.mats[1].sale, 95, "the median 100 x 0.95 (not the 200 now)")
	T.eq(de.value, 95, "the value")
	local route
	for _, r in ipairs(w.Calc.Worth(500).routes) do if r.label == "Disenchant" then route = r end end
	T.eq(route and route.value, 95, "the Disenchant way's value: 95, not 200")
	T.eq(w.Calc.Verdict(500, "Disenchant").word, "Loss per Craft", "95 against 100: a loss")
	T.eq(w.Calc.Verdict(500, "Disenchant").amount, 5, "of 5c")
end)

T.case("review: a disenchant with an unpriced dust is no route, no Loss line", function()
	local OTHER = 10938
	local w = World({ cost = 10000 })
	w.ns.DisenchantItems = { [PRODUCT] = { 1 } }
	w.ns.DisenchantProfiles = { [1] = { { DUST, 1, 1, 1 }, { OTHER, 1, 1, 1 } } }
	w.Days(DUST, { 100, 100, 100 })
	w.Own(DUST, 100, 60)
	local de = w.Calc.Disenchant(PRODUCT)
	T.eq(de.complete, false, "one dust has no price")
	for _, r in ipairs(w.Calc.Worth(500).routes) do
		T.ok(r.label ~= "Disenchant", "no Disenchant way from a part sum")
	end
	T.eq(w.Calc.Verdict(500, "Disenchant"), nil, "no verdict: no Loss per Craft amount")
end)

T.case("review: a fresh search with none listed and a 5-day-old price: no Auction House way", function()
	local w = World({ cost = 100 })
	w.Days(PRODUCT, { 20000, 20000, 20000 }, 5)
	w.Own(PRODUCT, 20000, 5 * DAY, 5)
	w.Prices.SetSteps(PRODUCT, {})
	w.Calc.Forget()
	local info = w.Calc.PriceInfo(PRODUCT)
	T.ok(info.grade ~= "exact", "not exact: " .. tostring(info.grade))
	T.eq(info.grade, "old", "the last price's own grade")
	T.eq(info.listed, 0, "none listed")
	for _, r in ipairs(w.Calc.Worth(500).routes) do
		T.ok(r.label ~= "Auction House", "no Auction House way from a 5-day-old price")
	end
	T.eq(w.Calc.Verdict(500), nil, "nothing drawn")
	-- A price an hour old with none listed now: a way, but it fails "listed".
	local w2 = World({ cost = 100 })
	w2.Days(PRODUCT, { 20000, 20000, 20000 }, 5)
	w2.Own(PRODUCT, 20000, 3600, 5)
	w2.Prices.SetSteps(PRODUCT, {})
	w2.Calc.Forget()
	T.eq(w2.Calc.PriceInfo(PRODUCT).grade, "fresh", "an hour old: fresh, not exact")
	local ok, fails = w2.Calc.WorthIt(500)
	T.eq(ok, false, "fails")
	T.ok(has(fails, "listed"), "on listed")
end)

T.case("review: Exact costs end 15 minutes after the steps were read", function()
	local w = World({ cost = 100, price = 20000 })
	w.ns.VendorSellers[MAT] = nil
	w.Prices.SetSteps(MAT, { { q = 50, p = 100 } })
	w.Calc.Forget()
	T.eq(w.Calc.Worth(500).costExact, true, "steps just read: exact")
	local _, _, v = w.Calc.WorthIt(500)
	T.eq(v.exact, true, "WorthIt: exact")
	local version = w.API.Version()
	GAME.clock = GAME.clock + 16 * 60
	T.ok(w.API.Version() ~= version, "16 minutes on: the version moved (Profit's caches key on it)")
	T.eq(w.Calc.Worth(500).costExact, false, "no longer exact")
	_, _, v = w.Calc.WorthIt(500)
	T.eq(v.exact, false, "WorthIt: not exact")
	T.eq(v.confidence, "likely", "not sure")
	GAME.clock = GAME.clock - 16 * 60
end)

return T.done()
