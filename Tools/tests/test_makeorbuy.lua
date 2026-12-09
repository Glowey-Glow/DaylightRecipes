-- The one cost (Calc.MakeOrBuy / Calc.PlanCost, PLAN-FINAL §4.4, R5 D4/D7/D8): an Auction House
-- material is an Estimate at the dearer of the price now and the usual one until its price steps
-- are read (then the steps' exact cost); making beats buying only with a recipe of the same
-- profession this character knows, as deep as asked; a cooldown recipe makes one craft at most;
-- the grade of the whole chain is its worst. On the real Calc.lua and Prices.lua (mocks_prices.lua).
-- luacheck: read globals T GAME ADDON_ROOT
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local DAY = PW.DAY
local SCALE, BOLT, CLOTH, SHIRT_ITEM = 6522, 2996, 2589, 2575
local ORE, BAR, PART = 2770, 2840, 4359
local RECIPES = {
	[2000] = { 197, { 1, 10, 20, 30 }, { BOLT, 3 }, { SHIRT_ITEM, 1 } },          -- a shirt from 3 bolts
	[2001] = { 197, { 1, 10, 20, 30 }, { CLOTH, 2 }, { BOLT, 1 } },               -- a bolt from 2 cloth
	[2002] = { 197, { 1, 10, 20, 30 }, { SCALE, 10 }, { 6468, 1 } },              -- a belt from 10 scales
	[3000] = { 202, { 1, 10, 20, 30 }, { BAR, 1 }, { PART, 1 } },                 -- a part from a bar
	[3001] = { 202, { 1, 10, 20, 30 }, { ORE, 1 }, { BAR, 1 } },                  -- a bar from ore
	[4000] = { 186, { 1, 10, 20, 30 }, { ORE, 1 }, { BAR, 1 } },                  -- (Mining's bar)
}
local KNOWN = { [2000] = true, [2001] = true, [2002] = true, [3000] = true, [3001] = true, [4000] = true }

T.case("R5 D4: 50 scales, 990 now and 1019 usual, no steps: 50950, an Estimate", function()
	local w = PW.World({ recipes = RECIPES, known = KNOWN })
	w.Days(SCALE, { 1019, 1019, 1019 }, 323)
	w.Own(SCALE, 990, 60, 323)
	local copper, exact, grade, how = w.Calc.PlanCost(SCALE, 50)
	T.eq(copper, 50950, "50 at the dearer of now and usual")
	T.eq(exact, false, "not exact")
	T.eq(grade, "fresh", "a fresh price")
	T.eq(how, "auction", "bought at the Auction House")
	-- (The old cost, the cheapest listing times 50, would be 49500.)
	T.ok(copper ~= 49500, "never the cheapest listing times 50")
	-- Then Check Prices reads its steps: 10 at 990, 40 at 1100.
	w.Prices.SetSteps(SCALE, { { q = 10, p = 990 }, { q = 40, p = 1100 } })
	copper, exact, grade = w.Calc.PlanCost(SCALE, 50)
	T.eq(copper, 53900, "the steps' cost")
	T.eq(exact, true, "exact")
	T.eq(grade, "exact", "graded exact")
	local c, ex = w.Calc.MakeOrBuy(SCALE, 50, 2, 197)
	T.eq(c, 53900, "MakeOrBuy (no maker) gives the same")
	T.eq(ex, true, "exact too")
end)

T.case("make or buy: the cheaper, the same depth for price and plan, this profession only", function()
	local w = PW.World({ recipes = RECIPES, known = KNOWN, vendors = { [CLOTH] = 50 } })
	w.Own(BOLT, 1000, 60)
	local c, exact, grade, unpriced, how = w.Calc.MakeOrBuy(BOLT, 3, 2, 197)
	T.eq(c, 300, "3 bolts made from cloth at a vendor's 50")
	T.eq(how, 2001, "made with the bolt recipe")
	T.eq(exact, true, "vendor cloth: exact")
	T.eq(grade, "exact", "graded exact")
	T.eq(#unpriced, 0, "nothing unpriced")
	local c0, _, _, _, how0 = w.Calc.MakeOrBuy(BOLT, 3, 0, 197)
	T.eq(c0, 3000, "depth 0: bought")
	T.eq(how0, "auction", "at the Auction House")
	c = w.Calc.MakeOrBuy(BOLT, 3, 2, 202)
	T.eq(c, 3000, "another profession's recipe is never used")
	-- Three levels: part from a bar from ore. Making the part beats buying only two levels down.
	w.Own(PART, 1000, 60)
	w.Own(BAR, 600, 60)
	w.Own(ORE, 10, 60)
	T.eq((w.Calc.MakeOrBuy(PART, 1, 1, 202)), 600, "one level: the part from a bought bar")
	T.eq((w.Calc.MakeOrBuy(PART, 1, 2, 202)), 10, "two levels: the bar made from ore too")
	-- A recipe not known isn't used.
	local w2 = PW.World({ recipes = RECIPES, known = { [3000] = true }, vendors = {} })
	w2.Own(PART, 1000, 60)
	w2.Own(BAR, 600, 60)
	w2.Own(ORE, 10, 60)
	T.eq((w2.Calc.MakeOrBuy(PART, 1, 2, 202)), 600, "the bar recipe unknown: the bar bought")
end)

T.case("R5 D7: a cooldown recipe makes one craft at most, the rest bought", function()
	local w = PW.World({ recipes = RECIPES, known = KNOWN, vendors = { [CLOTH] = 50 },
		meta = { [2001] = { cooldown = true } }, cooldowns = { ReadyAt = function() return 0 end } })
	w.Own(BOLT, 1000, 60)
	local c, _, _, _, how = w.Calc.MakeOrBuy(BOLT, 3, 2, 197)
	T.eq(c, 100 + 2000, "one made (100), two bought (2000)")
	T.eq(how, 2001, "still made with it")
	local w2 = PW.World({ recipes = RECIPES, known = KNOWN, vendors = { [CLOTH] = 50 },
		meta = { [2001] = { cooldown = true } }, cooldowns = { ReadyAt = function() return GAME.clock + 3600 end } })
	w2.Own(BOLT, 1000, 60)
	T.eq((w2.Calc.MakeOrBuy(BOLT, 3, 2, 197)), 3000, "cooling down: all bought")
end)

T.case("the chain's worst grade; an old or missing price is listed, never costed", function()
	local w = PW.World({ recipes = RECIPES, known = KNOWN })
	w.Own(BOLT, 1000, 60)
	w.Own(CLOTH, 40, 5 * DAY)
	local c, _, grade = w.Calc.MakeOrBuy(BOLT, 1, 2, 197)
	T.eq(c, 1000, "the cloth's price is 5 days old: the bolt bought")
	T.eq(grade, "fresh", "its grade")
	local w2 = PW.World({ recipes = RECIPES, known = KNOWN })
	w2.Own(CLOTH, 40, 5 * DAY)
	local c2, exact2, grade2, unpriced2 = w2.Calc.MakeOrBuy(BOLT, 1, 2, 197)
	T.eq(c2, nil, "no bolt price, cloth too old: no cost")
	T.eq(exact2, false, "not exact")
	T.eq(#unpriced2, 1, "one item unpriced")
	T.eq(unpriced2[1], BOLT, "the bolt")
	T.ok(grade2 == "none" or grade2 == "old", "graded none or old")
	-- A made material whose bought input is stale: the made cost is graded stale.
	local w3 = PW.World({ recipes = RECIPES, known = KNOWN })
	w3.Own(CLOTH, 40, 2 * DAY)
	local c3, _, grade3 = w3.Calc.MakeOrBuy(BOLT, 1, 2, 197)
	T.eq(c3, 80, "made from 2-day-old cloth")
	T.eq(grade3, "stale", "graded by its cloth")
end)

T.case("the recipe page's cost is the same cost", function()
	local w = PW.World({ recipes = RECIPES, known = KNOWN, vendors = { [CLOTH] = 50 } })
	w.Own(BOLT, 1000, 60)
	local worth = w.Calc.Worth(2000)
	T.eq(worth.cost, 300, "a shirt's 3 bolts, made")
	T.eq(worth.costExact, true, "exact (vendor cloth)")
	T.eq(w.API.MakeOrBuy(BOLT, 3, 2, 197), 300, "the API gives the same")
end)

return T.done()
