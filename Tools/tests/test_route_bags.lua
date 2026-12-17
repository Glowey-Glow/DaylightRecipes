-- The route and what the character owns (R3, routes research 2026-12-16; owner decision the same day).
-- Default (THE RULE, RouteSolver.lua solve's header): owned materials only lower Still to Buy, never
-- the pick; the route page's Craft From Bags block (RoutePlan.lua BagCrafts, plan.bags) names the
-- learned recipes still giving points that the owned materials make now, in Buy and Gather It
-- Yourself modes alike. Plan From Bags (routeOwned, off by default, "May Change Routes Erratically -
-- BETA"): owned materials steer the pick (RouteSolver's opts.owned). Either way the kept plan's have,
-- Still to Buy and Craft From Bags follow a bag read (Store.version) without a solve (B15).
-- Ported from the research team's repros (E:/daylight/routes-research-2026-12-16/tests:
-- test_bags_skillups.lua BUG-R3a/R3b, test_rc_r3_bags.lua, test_route_gating_repro.lua's R3 case).
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

local COOKING = 185
local STEW, RAPTOR = 15910, 15855                -- Heavy Kodo Stew (orange 200-240), Roast Raptor (orange 175-215)
local KODO, SOOTHING, WATER = 12204, 3713, 159    -- the stew's: 2 Heavy Kodo Meat, 1 Soothing Spices, 1 Refreshing Spring Water
local RAPTOR_FLESH, HOT = 12184, 2692             -- the roast's: 1 Raptor Flesh, 1 Hot Spices
local WOLF, BOAR, WOLF_MEAT, BOAR_MEAT = 2538, 2540, 2672, 769   -- Charred Wolf Meat, Roasted Boar Meat (1/45/65/85)

-- Cooking 200, both known: the stew 815 a craft bought, the roast 110.
local function Kodo(o)
	local w = RW.World{ line = COOKING, skill = 200, max = 300, known = { STEW, RAPTOR } }
	w.PriceAll(5000)
	w.price[KODO], w.price[SOOTHING], w.price[WATER] = 400, 10, 5
	w.price[RAPTOR_FLESH], w.price[HOT] = 100, 10
	if o and o.owned then w.settings.routeOwned = true end
	if o and o.gather then w.settings.routeGather = true end
	return w
end

-- Plan From Bags off: the steps are the rule's, whatever is owned. v5.6.1's steps (652884a) for two
-- fixtures below, read by running the same solves on it (2026-12-16).
local MAIN_STEPS_40_KODO = "15855:200-243 15910:243-272 18244:272-300"
local MAIN_STEPS_60_WOLF = "2540:1-75 2540:75-85 2541:85-100 7755:100-150 7755:150-159 3398:159-175 20916:175-225 18238:225-250 18244:250-300"

local function Bump(w)
	w.ns.Store.version = w.ns.Store.version + 1
end

local function Signature(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do out[#out + 1] = tostring(st.spell) .. ":" .. st.from .. "-" .. st.to end
	return table.concat(out, " ")
end

local function InBags(plan, spell)
	for _, e in ipairs(plan.bags or {}) do
		if e.spell == spell then return e end
	end
	return nil
end

-- ---------------------------------------------------------------------------------------------
-- Default: THE RULE kept, Craft From Bags beside it
-- ---------------------------------------------------------------------------------------------

T.case("Craft From Bags, Buy mode (default): the stew's materials owned, the block lists it", function()
	local w = Kodo()
	w.held[KODO], w.held[SOOTHING], w.held[WATER] = 40, 20, 20
	w.Route.Forget("test")
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.mode, "buy", "Buy mode")
	T.eq(plan.steps[1].spell, RAPTOR, "the pick is the rule's: the roast, cheapest bought")
	local e = InBags(plan, STEW)
	T.ok(e ~= nil, "Craft From Bags lists Heavy Kodo Stew")
	T.eq(e and e.can, 20, "20 crafts from 40 meat (2 a craft)")
	T.eq(e and e.chance, 1, "a sure point (orange)")
	T.eq(InBags(plan, RAPTOR), nil, "the current step's recipe is not said twice")
	T.ok(#plan.bags <= w.Route.BAGS_MAX, "a short list")
end)

T.case("Craft From Bags, Gather It Yourself: the same block", function()
	local w = Kodo{ gather = true }
	w.held[KODO], w.held[SOOTHING], w.held[WATER] = 40, 20, 20
	w.Route.Forget("test")
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.mode, "gather", "Gather It Yourself")
	local e = InBags(plan, STEW)
	T.ok(e ~= nil and e.can == 20, "Craft From Bags lists Heavy Kodo Stew, 20 crafts")
end)

T.case("Craft From Bags: nothing owned, no block; a recipe short of one material is left out", function()
	local w = Kodo()
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.bags, nil, "nothing owned: no block")
	w.held[KODO] = 40   -- (no spices, no water: it can't be made now)
	Bump(w)
	w.Route.Forget("test")
	plan = w.Route.Solve(COOKING)
	T.eq(InBags(plan, STEW), nil, "meat alone: not craftable now")
end)

T.case("Craft From Bags: wolf meat owned at Cooking 1, the rule's pick stays boar (fixture of test_rc_r3_bags)", function()
	local w = RW.World{ line = COOKING, skill = 1, max = 75, known = { WOLF, BOAR } }
	w.price[WOLF_MEAT], w.price[BOAR_MEAT] = 10, 9
	w.held[WOLF_MEAT] = 60
	w.Route.Forget("test")
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.steps[1].spell, BOAR, "Plan From Bags off: the cheaper boar meat, as the rule says")
	T.eq(Signature(plan), MAIN_STEPS_60_WOLF, "the same steps as v5.6.1")
	local e = InBags(plan, WOLF)
	T.ok(e ~= nil and e.can == 60, "Craft From Bags: Charred Wolf Meat, 60 crafts")
end)

T.case("Plan From Bags off: owned materials never move a step (identical with and without them)", function()
	local bare = Signature(Kodo().Route.Solve(COOKING))
	local w = Kodo()
	w.held[KODO], w.held[SOOTHING], w.held[WATER] = 40, 20, 20
	w.Route.Forget("test")
	local held = Signature(w.Route.Solve(COOKING))
	T.eq(held, bare, "the same steps with the stew's materials owned")
	T.eq(held, MAIN_STEPS_40_KODO, "the same steps as v5.6.1")
end)

-- ---------------------------------------------------------------------------------------------
-- B15: the kept plan follows the bags (Store.version), no solve
-- ---------------------------------------------------------------------------------------------

T.case("BUG-R3b: raw materials bought after the solve: the kept plan's have and Still to Buy follow", function()
	local w = Kodo()
	local plan = w.Route.Solve(COOKING)
	local st = plan.steps[1]
	T.eq(st.spell, RAPTOR, "Roast Raptor first")
	T.eq(st.all.have[RAPTOR_FLESH] or 0, 0, "nothing owned at the solve")
	local toBuy = st.all.toBuy
	-- 50 Raptor Flesh arrive; Store reads the bags and bumps its version (Store.lua Soon/ReadBags).
	w.held[RAPTOR_FLESH] = 50
	Bump(w)
	local again = w.Route.Get(COOKING)
	T.ok(again == plan, "the same kept plan: no solve")
	T.eq(again.stale, nil, "not stale")
	local need = again.steps[1].all.need[RAPTOR_FLESH]
	T.eq(again.steps[1].all.have[RAPTOR_FLESH], math.min(50, need), "have shows the 50 now owned")
	T.eq(toBuy - again.steps[1].all.toBuy, math.min(50, need) * 100, "Still to Buy drops by what they're worth")
	-- And back: sold or used, the bags read again.
	w.held[RAPTOR_FLESH] = 0
	Bump(w)
	again = w.Route.Get(COOKING, true)
	T.eq(again.steps[1].all.have[RAPTOR_FLESH] or 0, 0, "the cache-only read follows too")
	T.eq(again.steps[1].all.toBuy, toBuy, "Still to Buy back")
end)

T.case("B15: Craft From Bags follows the bags without a solve", function()
	local w = Kodo()
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.bags, nil, "nothing owned")
	w.held[KODO], w.held[SOOTHING], w.held[WATER] = 10, 10, 10
	Bump(w)
	local again = w.Route.Get(COOKING)
	T.ok(again == plan, "the same kept plan")
	local e = InBags(again, STEW)
	T.ok(e ~= nil and e.can == 5, "the stew listed, 5 crafts (10 meat)")
	w.held[KODO] = 30
	Bump(w)
	e = InBags(w.Route.Get(COOKING), STEW)
	T.eq(e and e.can, 10, "more meat: 10 crafts (the spices run out)")
	w.held[KODO] = 0
	Bump(w)
	T.eq(w.Route.Get(COOKING).bags, nil, "meat gone: no block")
end)

T.case("B15: no bag read, no new work (the kept plan is dressed once a Store version)", function()
	local w = Kodo()
	w.Route.Solve(COOKING)
	local v = w.Route.version
	w.Route.Get(COOKING)
	w.Route.Get(COOKING, true)
	T.eq(w.Route.version, v, "the same Store version: not dressed again")
	Bump(w)
	w.Route.Get(COOKING, true)
	T.eq(w.Route.version, v + 1, "a new one: dressed once")
	w.Route.Get(COOKING, true)
	T.eq(w.Route.version, v + 1, "and only once")
end)

-- ---------------------------------------------------------------------------------------------
-- Plan From Bags (routeOwned): owned materials steer the pick
-- ---------------------------------------------------------------------------------------------

T.case("BUG-R3a, Plan From Bags on: 40 Heavy Kodo Meat bought after the route was planned put the stew first", function()
	local w = Kodo{ owned = true }
	local plan0 = w.Route.Solve(COOKING)
	T.eq(plan0.steps[1].spell, RAPTOR, "nothing owned: the roast")
	w.held[KODO] = 40
	Bump(w)
	-- (The owned signature is in the key: the kept plan no longer fits.)
	local _, why = w.Route.Get(COOKING, true)
	T.eq(why, "stale", "the kept plan is stale after the bags changed")
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.steps[1].spell, STEW, "first step uses the 40 Heavy Kodo Meat owned")
	T.eq(plan.steps[1].all.have[KODO], math.min(40, plan.steps[1].all.need[KODO]), "and counts them owned")
end)

T.case("Plan From Bags on, test_rc_r3_bags: wolf meat owned, boar a copper cheaper: craft from the bags", function()
	local w = RW.World{ line = COOKING, skill = 1, max = 75, known = { WOLF, BOAR } }
	w.settings.routeOwned = true
	w.price[WOLF_MEAT], w.price[BOAR_MEAT] = 10, 9
	local base = w.Route.Solve(COOKING)
	T.eq(base.steps[1].spell, BOAR, "baseline, nothing owned: boar")
	w.held[WOLF_MEAT] = 60
	Bump(w)
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.steps[1].spell, WOLF, "first step with 60 Stringy Wolf Meat owned")
end)

-- The sunk-cost weight is 0, not a share of the price: an owned material with no price at all
-- steers at UNKNOWN_PRICE (50000) and would still be steered around at any share of it.
T.case("Plan From Bags on: wolf meat owned with NO price, boar priced: craft from the bags (why owned costs 0)", function()
	local w = RW.World{ line = COOKING, skill = 1, max = 75, known = { WOLF, BOAR } }
	w.settings.routeOwned = true
	w.price[BOAR_MEAT] = 50
	w.held[WOLF_MEAT] = 60
	w.Route.Forget("test")
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.steps[1].spell, WOLF, "first step with 60 unpriced Stringy Wolf Meat owned")
end)

T.case("Plan From Bags on: owned materials run out, the route goes back to the cheapest", function()
	local w = RW.World{ line = COOKING, skill = 1, max = 75, known = { WOLF, BOAR } }
	w.settings.routeOwned = true
	w.price[WOLF_MEAT], w.price[BOAR_MEAT] = 10, 9
	w.held[WOLF_MEAT] = 10
	w.Route.Forget("test")
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.steps[1].spell, WOLF, "the 10 owned first")
	T.ok(plan.steps[1].crafts <= 12, "about 10 crafts of it, not the whole way (" .. tostring(plan.steps[1].crafts) .. ")")
	local later = false
	for i = 2, #plan.steps do if plan.steps[i].spell == BOAR then later = true end end
	T.ok(later, "then the boar meat, cheapest bought")
end)

T.case("Plan From Bags on: a green recipe is never picked for free materials", function()
	-- Cooking 70: Charred Wolf Meat green (65-85), Coyote Steak (2541: 50/90/110/130) orange.
	local w = RW.World{ line = COOKING, skill = 70, max = 150, known = { WOLF, 2541 } }
	w.settings.routeOwned = true
	w.price[WOLF_MEAT], w.price[2673] = 30, 50
	w.held[WOLF_MEAT] = 200
	w.Route.Forget("test")
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.steps[1].spell, 2541, "Coyote Steak: the wolf meat's recipe is green here")
	T.ok(InBags(plan, WOLF) ~= nil, "Craft From Bags still names the green one (its chance shown)")
end)

T.case("Plan From Bags off and on keep their own shown routes", function()
	local w = Kodo()
	w.held[KODO] = 40
	w.Route.Forget("test")
	T.eq(w.Route.Solve(COOKING).steps[1].spell, RAPTOR, "off: the rule's")
	w.settings.routeOwned = true
	w.Route.Forget("settings")
	T.eq(w.Route.Solve(COOKING).steps[1].spell, STEW, "on: the stew")
	w.settings.routeOwned = false
	w.Route.Forget("settings")
	T.eq(w.Route.Solve(COOKING).steps[1].spell, RAPTOR, "off again: the rule's route back")
end)

T.case("Plan From Bags on, gating repro R3: 200 Stringy Wolf Meat, every automatic Cooking recipe known", function()
	local w = RW.World{ side = "H", line = COOKING, skill = 1, max = 75, level = 10 }
	w.settings.routeOwned = true
	for spell in pairs(w.ns.AutomaticRecipes) do if w.ns.Recipes[spell][1] == COOKING then w.Know(spell) end end
	w.held[WOLF_MEAT] = 200
	-- (No Auction House prices: only the vendor prices the real Calc.Vendor gives.)
	local Calc = w.Calc
	Calc.RoutePrice = function(item) local v = Calc.Vendor(item) if v then return v, "vendor", "exact" end return nil, nil, "none" end
	Calc.PlanCost = function(item, n) local v = Calc.Vendor(item) if v then return v * (n or 1), true, "exact", "vendor" end return nil, false, "none" end
	w.Route.Forget("test")
	local plan = w.Route.Solve(COOKING)
	T.eq(plan.steps[1] and plan.steps[1].spell, WOLF, "first step with the meat owned")
end)

return T.done()
