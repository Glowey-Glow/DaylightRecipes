-- 06l: the maker's fee in the solver's make-or-buy choice (RouteSolver.lua, Whole: W.Cost), checked by hand on made-up
-- recipes orange throughout (a craft a point); and a step cut at a rank's cap counted once (RouteGuide.CountOnce), by hand.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local MAKER, LATE, OTHER = 9000601, 9000602, 9000603
local SUB, PART = 9000701, 9000702
local function Rec(makes, ...)
	return { learn = 1, yellow = 300, green = 300, grey = 300, ups = 1, yield = 1, src = "trainer", step = true, npcs = {}, fee = 0,
		reagents = { ... }, makes = makes }
end
-- o: off (no partsPaid), fee (MAKER's), learned (spell -> true).
local function Ask(p, o)
	o = o or {}
	local w = RW.World{ line = 202, skill = 1, max = 75 }
	local g = { recipes = { [MAKER] = Rec(PART, { SUB, 1 }), [LATE] = Rec(nil, { PART, 1 }), [OTHER] = Rec(nil, { SUB, 1 }) },
		items = {}, prep = { [PART] = MAKER }, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
	g.recipes[MAKER].fee = o.fee or 0
	local steps = w.Solver.Plan(g, 1, o.learned or {}, function(item) return p[item] end, function() return true end, {}, {},
		{ fillGaps = true, fees = true, partsPaid = not o.off or nil })
	return function(...)
		local list = {}
		for i, s in ipairs({ ... }) do list[i] = { spell = s[1], from = s[2], to = s[3] } end
		return steps.total(list)
	end, w
end
local function Near(got, want, what) T.ok(math.abs(got - want) < 0.01, ("%s: %.2f, wanted %.2f"):format(what, got, want)) end

-- By hand: 10 PART short, MAKER not a step. The route's total (steps.total: the chance line, no craft price): making one
-- is its SUB, 30, so 300 for 10, plus the fee once; buying is 35 a unit, 350.
T.case("partsPaid off: the maker's fee decides make or buy, once", function()
	local p = { [SUB] = 30, [PART] = 35 }
	local cost, bought = Ask(p, { off = true })({ LATE, 1, 11 })
	Near(cost, 300, "no fee: made (300 < 350), SUB paid")
	T.ok(not bought[PART], "not bought")
	cost, bought = Ask(p, { off = true, fee = 60 })({ LATE, 1, 11 })
	Near(cost, 350, "fee 60: 360 to make, bought")
	T.eq(bought[PART], true, "said bought")
	cost, bought = Ask(p, { off = true, fee = 49 })({ LATE, 1, 11 })
	Near(cost, 300 + 49, "fee 49: 349 to make, made, its fee paid")
	T.ok(not bought[PART], "not bought")
	cost = Ask(p, { off = true, fee = 60, learned = { [MAKER] = true } })({ LATE, 1, 11 })
	Near(cost, 300, "fee 60, the maker known: no fee, made")
	-- Two shortages: the fee in the first choice (5 x 30 + 20 = 170 < 175), not again in the second.
	cost = Ask(p, { off = true, fee = 20 })({ LATE, 1, 6 }, { OTHER, 6, 7 }, { LATE, 7, 12 })
	Near(cost, 10 * 30 + 30 + 20, "fee once in all")
	-- The first shortage alone does not carry it (30 + 10 = 40 > 35): bought; the second does (310 < 350).
	cost, bought = Ask(p, { off = true, fee = 10 })({ LATE, 1, 2 }, { OTHER, 2, 3 }, { LATE, 3, 13 })
	Near(cost, 35 + 30 + 10 * 30 + 10, "1 bought; 10 made, the fee then")
	T.eq(bought[PART], true, "(the first one bought)")
end)
T.case("partsPaid off: the maker a step of the route: its fee counted there, not in the choice", function()
	local cost = Ask({ [SUB] = 30, [PART] = 35 }, { off = true, fee = 5000 })({ MAKER, 1, 2 }, { LATE, 2, 12 })
	Near(cost, 5000 + 30 + 9 * 30, "fee once (the step's), the 9 short made")
end)
T.case("partsPaid on: a part with no price is made, its maker's fee once; with a price and no earlier maker, bought", function()
	local cost, bought, guess = Ask({ [SUB] = 30 }, { fee = 70 })({ LATE, 1, 6 }, { OTHER, 6, 7 }, { LATE, 7, 12 })
	Near(cost, 10 * 30 + 30 + 70, "made, the fee once")
	T.ok(not bought[PART] and not guess, "not bought, no stand-in")
	cost, bought = Ask({ [SUB] = 30, [PART] = 31 }, { fee = 0 })({ LATE, 1, 11 })
	Near(cost, 310, "priced, no maker before: its price, whatever making costs")
	T.eq(bought[PART], true, "bought")
end)

-- CAP-BOUNDARY ROUNDING. A recipe yellow 10, grey 20: the chance at s is (20 - s) / 10. Points 10..14: 10/10 + 10/9 + 10/8
-- + 10/7 + 10/6 = 6.456 crafts; 15, 16: 10/5 + 10/4 = 4.5. Each rounded alone: 7 + 5 = 12. Once: 10.956, 11 in all.
T.case("a step cut at a cap: its parts counted once (11, not 12), by hand", function()
	local w = RW.World{ line = 202, skill = 1, max = 75 }
	local r = { yellow = 10, green = 15, grey = 20, ups = 1, reagents = {} }
	local g = { recipes = { [1] = r } }
	T.ok(math.abs(w.Guide.Chance(r, 12) - 0.8) < 1e-9, "(the chance line: 0.8 at 12)")
	local steps = w.Guide.CountOnce(g, { { spell = 1, from = 10, to = 15 }, { spell = 1, from = 15, to = 17 } })
	T.eq(steps[1].crafts + steps[2].crafts, 11, "11 in all")
	T.eq(steps[2].crafts, 5, "the part past the cap: its own 4.5, 5")
	T.eq(steps[1].crafts, 6, "the part before it: the rest")
	T.eq(w.Guide.Crafts(r, 10, 15) + w.Guide.Crafts(r, 15, 17), 12, "control: each part rounded alone would be 12")
	-- Two steps not joined (a gap between them): CountOnce leaves them as they are.
	local apart = w.Guide.CountOnce(g, { { spell = 1, from = 10, to = 15, crafts = 7 }, { spell = 1, from = 16, to = 17, crafts = 3 } })
	T.eq(apart[1].crafts + apart[2].crafts, 7 + 3, "control: not joined, untouched")
end)
return T.done()
