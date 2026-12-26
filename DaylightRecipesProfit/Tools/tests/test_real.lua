-- Profit on Glowey's Recipes' REAL Calc.lua, Prices.lua, Store.lua and API.lua (its test world,
-- Tools/tests/mocks_prices.lua in the DaylightRecipes repo this folder sits in), not a stand-in: the
-- numbers on the page are the one pipeline's. Run by run.py in Glowey's Recipes' own harness (its
-- mocks.lua: the game's stand-in), so ADDON_ROOT is that repo; this plugin's files are read from
-- its DaylightRecipesProfit/ (beside it before 5.1.0).
--   R5 D4   50 scales at 990 now / 1019 usual: an Estimate at Price Basis (the median); Check
--           Prices: exact
--   C#6     after Check Prices the plan is worked out again: a pick that no longer clears drops
--   D1/D2   a 2c profit is no row; no usual price (2 days) is a thin row, 1 craft at most (D4)
-- luacheck: read globals T GAME ADDON_ROOT
-- luacheck: globals DaylightRecipesProfitDB DaylightRecipes
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local PROFIT = ADDON_ROOT .. "/DaylightRecipesProfit"

local SCALE, BELT = 6522, 6468
local CLOTH, BOLT = 2589, 2996
local NEWBIE, NEWBIE_MAT = 7001, 7002
local RECIPES = {
	[2002] = { 165, { 1, 10, 20, 30 }, { SCALE, 10 }, { BELT, 1 } },        -- a belt from 10 scales
	[2001] = { 165, { 1, 10, 20, 30 }, { CLOTH, 2 }, { BOLT, 1 } },         -- 2c on 1s 44c
	[2003] = { 165, { 1, 10, 20, 30 }, { NEWBIE_MAT, 1 }, { NEWBIE, 1 } },  -- a product with 2 days
}
local KNOWN = { [2001] = true, [2002] = true, [2003] = true }

-- The world, with this plugin loaded over its real API.
local function World()
	DaylightRecipesProfitDB = {}
	local w = PW.World({ recipes = RECIPES, known = KNOWN, state = { line = 165, name = "Leatherworking", skill = 150, max = 225 } })
	local ns = w.ns
	ns.Plural = ns.Plural or function(n, one, many) return n == 1 and one or many end
	ns.Doc.ItemName = function(id) return "Item " .. id, nil end
	ns.Doc.RecipeName = function(spell) return "Recipe " .. spell end
	ns.Doc.Color = function() return 1, 1, 1 end
	ns.Where.Required = function() return nil end
	GAME.money = 1000 * 10000
	-- The belt: 10 scales a craft. Scales 990 now, usual 1019 (three days at 1019, today 990).
	w.Days(SCALE, { 1019, 1019, 1019 }, 323)
	w.Own(SCALE, 990, 60, 323)
	-- The belt sells at 14000 (13300 after the cut), seen three days, 100 listed (ten crafts).
	w.Days(BELT, { 14000, 14000, 14000 }, 100)
	w.Own(BELT, 14000, 60, 100)
	-- The bolt: 2 cloth at 72 (144); sold at 154 -> 146.3 -> 146: 2c.
	w.Days(CLOTH, { 72, 72, 72 }, 500)
	w.Own(CLOTH, 72, 60, 500)
	w.Days(BOLT, { 154, 154, 154 }, 200)
	w.Own(BOLT, 154, 60, 200)
	-- A product seen on two days only (no usual price), with a big margin.
	w.Days(NEWBIE_MAT, { 100, 100, 100 }, 50)
	w.Own(NEWBIE_MAT, 100, 60, 50)
	w.Days(NEWBIE, { 90000, 90000 }, 50)
	w.Own(NEWBIE, 90000, 60, 50)
	local pns = {}
	for _, file in ipairs({ "Core.lua", "Market.lua", "Profit.lua", "Page.lua" }) do
		assert(loadfile(PROFIT .. "/" .. file))("DaylightRecipesProfit", pns)
	end
	T.ok(pns.ok, "Profit runs on this API (minor " .. tostring(w.API.minor) .. ")")
	return w, pns
end

local function Row(found, spell)
	for _, r in ipairs(found.rows) do if r.spell == spell then return r end end
end
local function Pick(plan, spell)
	for _, p in ipairs(plan.picks) do if p.row.spell == spell then return p end end
end

T.case("the belt: the real Worth's numbers, an Estimate, and the plan's 10 crafts", function()
	local w, pns = World()
	local P = pns.Profit
	local found = P._Search(165, "known")
	local belt = Row(found, 2002)
	T.ok(belt, "the belt clears the floors")
	T.eq(belt.cost, 10190, "10 scales at Price Basis, the 14-day median (1019), not the price now (990)")
	T.eq(belt.sale, 13300, "14000 less the 5% cut")
	T.eq(belt.profit, 3110, "31s 10c a craft")
	T.eq(belt.confidence, "likely", "an Estimate")
	local plan = P.Plan(found, nil)
	local pick = Pick(plan, 2002)
	T.ok(pick, "planned")
	T.eq(pick.n, 10, "a tenth of the 100 listed")
	T.eq(pick.cost, 101900, "100 scales at 1019: R.PlanCost, the one cost")
	T.eq(pick.exact, false, "not exact before Check Prices")
	T.eq(plan.profit, 31100, "31g 10s... 3g 11s if all sell: over Least per Plan (2g)")
	T.eq(w.API.PlanCost(SCALE, 100), 101900, "the same number Recipes' own API gives")
end)

T.case("D1/D2/D4: the 2c bolt is no row; the 2-day product is a thin row, 1 craft at most", function()
	local _, pns = World()
	local found = pns.Profit._Search(165, "known")
	T.eq(Row(found, 2001), nil, "2c on 1s 44c: no row")
	local thin = Row(found, 2003)
	T.ok(thin and thin.thin, "two days of prices (Price Days 3): a thin row")
	T.eq(thin and thin.takes, 1, "1 craft at most")
	T.eq(found.stats.under, 1, "the bolt counted under the floors")
	-- (Its 90000 is over 6x its materials: a suspect price, never planned. test_profit.lua plans a
	-- thin row that isn't for 1 craft.)
	T.ok(thin and thin.suspect, "and a suspect price")
	T.eq(Pick(pns.Profit.Plan(found, nil), 2003), nil, "so not planned")
end)

T.case("C#6 / D4: Check Prices reads the steps; the plan is worked out again and drops under the floors", function()
	local w, pns = World()
	local P = pns.Profit
	local plan = P.Plan(P._Search(165, "known"), nil)
	T.ok(Pick(plan, 2002), "the belt planned at the estimate")
	-- The scales' listings, read at the Auction House: 10 at 990, 40 at 1100, 60 at 1300.
	w.Prices.SetSteps(SCALE, { { q = 10, p = 990 }, { q = 40, p = 1100 }, { q = 60, p = 1300 } })
	T.eq(w.API.PlanCost(SCALE, 50), 53900, "R5 D4: 50 scales on the steps: 53900, exact")
	local found = P._Search(165, "known")
	plan = P.Plan(found, nil)
	-- 10 crafts on the steps cost 118900 (1410 a craft profit): halved to 5 (53900: 2520 a craft),
	-- whose 12600 is under Least per Plan.
	T.eq(#plan.picks, 0, "no plan clears the floors on the real listings")
	T.eq(plan.short, 12600, "the best plan, 5 belts on exact costs, makes 1g 26s")
	T.eq(plan.why[Row(found, 2002)], "plan", "why: under Least per Plan")
	-- With Least per Plan at 1g, it's a plan of 5, Exact.
	T.ok(w.API.SetFloor("plan", 10000), "Least per Plan 1g, as the picker sets it")
	found = P._Search(165, "known")
	plan = P.Plan(found, nil)
	local pick = Pick(plan, 2002)
	T.ok(pick and pick.n == 5, "five belts")
	T.eq(pick.cost, 53900, "on the steps")
	T.ok(pick.exact and plan.exact, "Exact Costs")
end)

T.case("Auction House Cut on Neutral: the belt sells for 15% less, and the tooltip says 15%", function()
	local w, pns = World()
	local P = pns.Profit
	-- (17s 10c on 1g 1s 90c, a 17% return: Least Return 10% and Least per Craft 5s keep it a row.)
	w.settings.ahCut, w.settings.profitMargin, w.settings.profitCraft = "neutral", 0.1, 500
	w.ns.Calc.Forget()
	T.eq(w.API.AHCut(), 0.15, "Recipes' API: 15%")
	local found = P._Search(165, "known")
	local belt = Row(found, 2002)
	T.ok(belt, "the belt still clears the floors")
	T.eq(belt.sale, 11900, "14000 less the 15% cut")
	T.eq(belt.profit, 1710, "17s 10c a craft (was 31s 10c at 5%)")
	local labels = {}
	local tip = { SetItemByID = function() end, AddLine = function() end,
		AddDoubleLine = function(_, left) labels[#labels + 1] = left end }
	pns.Page._RowTip(belt)(tip)
	T.eq(labels[2], "Sale Estimate After the 15% Cut", "the tooltip's sale row says 15%")
	w.settings.ahCut = "faction"
	w.ns.Calc.Forget()
	belt = Row(P._Search(165, "known"), 2002)
	T.eq(belt.sale, 13300, "back on Faction: 5%")
	labels = {}
	pns.Page._RowTip(belt)(tip)
	T.eq(labels[2], "Sale Estimate After the 5% Cut", "and the tooltip says 5%")
end)

T.case("Best Profit on the real prices: fresh in, a material seen two days ago out, its steps read: in again", function()
	local w, pns = World()
	local P = pns.Profit
	w.settings.profitCraft = 500
	w.ns.Calc.Forget()
	local rows, stale = P.Best(P._Search(165, "known"))
	T.eq(#rows, 1, "the belt alone (the dear one is suspect)")
	T.eq(rows[1].spell, 2002, "the belt")
	T.eq(stale, 0, "nothing stale")
	w.Own(SCALE, 990, 2 * 86400, 323)
	w.ns.Calc.Forget()
	rows, stale = P.Best(P._Search(165, "known"))
	T.eq(#rows, 0, "its scales seen two days ago: out")
	T.eq(stale, 1, "and counted")
	w.Prices.SetSteps(SCALE, { { q = 100, p = 990 } })
	rows, stale = P.Best(P._Search(165, "known"))
	T.eq(#rows, 1, "the scales' listings read: in again")
	T.eq(stale, 0, "nothing stale")
end)

T.case("Best Profit: prices over three days old leave no row at all, and the rescan is still asked", function()
	local w, pns = World()
	local P = pns.Profit
	w.settings.profitCraft = 500
	w.Own(SCALE, 990, 5 * 86400, 323)
	local rows, stale = P.Best(P._Search(165, "known"))
	T.eq(#rows, 0, "a material seen five days ago: no row")
	T.eq(stale, 1, "counted")
	w.Own(BELT, 14000, 5 * 86400, 100)
	rows, stale = P.Best(P._Search(165, "known"))
	T.eq(#rows, 0, "the sale too")
	T.eq(stale, 1, "counted once")
end)

return T.done()
