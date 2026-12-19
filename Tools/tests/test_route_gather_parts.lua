-- Gather It Yourself and the parts the route's own profession makes (2026-12-18). The setting prices a
-- material by loots ("collect"): a part the route makes steers at a flat weight (RoutePlan's
-- GATHER_CRAFTED, 1), no price anyone pays. The whole-route check (RouteSolver's Whole) read that weight
-- as the part's purchase price, so a part whose materials weigh more than 1 loot (2 Copper Bars and a
-- Weak Flux for a Copper Tube: 2.1) was planned as bought, never made first, and its Make n More left
-- out. Under the setting such a part is made whenever it can be, as Solver.CraftCost and the
-- point-by-point pass count it; bought only while it can't be made yet. Buy mode is unchanged.
-- A maker gone gray still makes its part under the setting (RouteSourcing's Maker): gray gives no
-- point, so it is never a step, but the part is made, not bought (the mid-skill cases below).
-- Every case fails on 5.7.0 but the two that guard what stays (buy mode, the craft cost) and
-- Leatherworking 150 (5.7.0 didn't buy the hide there either); the three gray maker cases also
-- fail with only the made-part rule (the review's first round).
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local w0 = RW.World{ line = 129, skill = 1, max = 300 }
local Solver = w0.Solver

-- Made-up recipes (test_route_whole's way): 1 uses part 201; 2 makes 201 from 10 of 101.
local function R(t)
	t.reagents = t.reagents or { { t.item or 1, 1 } }
	t.ups, t.src, t.step, t.learn = t.ups or 1, t.src or "trainer", true, t.learn or 1
	t.green = t.green or math.floor((t.yellow + t.grey) / 2)
	return t
end
local function Parts(makerLearn)
	local g = { recipes = {
		[1] = R{ yellow = 60, grey = 90, reagents = { { 201, 1 } } },
		[2] = R{ learn = makerLearn or 1, yellow = 1, green = 2, grey = 3, reagents = { { 101, 10 } }, makes = 201, yield = 1, maker = true },
	}, items = {}, prep = { [201] = 2 }, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
	return g
end
-- Gather It Yourself's prices: loots, "collect" (RoutePlan's GatherPrice); the part at its flat 1.
local function Gather(item)
	if item == 201 then return 1, "collect" end
	if item == 101 then return 0.5, "collect" end
	return nil
end
local function Solve(g, skill, priceFn, gather, fixed)
	local opts = { fillGaps = true, fees = not gather, rareFromStock = gather, fixed = fixed, cuts = fixed and {} }
	if gather then opts.craftPrice, opts.unit = 0.1, 0.01 end
	return (Solver.Plan(g, skill, {}, priceFn, function() return true end, {}, {}, opts))
end

T.case("Gather It Yourself: a part the route makes is made, never bought at its steer weight", function()
	-- (Making 201: 10 x 0.5 = 5 loots, over the flat 1 the part steers at.)
	local steps = Solve(Parts(), 5, Gather, true)
	T.ok(steps.bought and not steps.bought[201], "201 made from its materials, not bought")
end)

T.case("Gather It Yourself: a part bought while it can't be made yet", function()
	-- (2 is learned at 80. Unlocked, recipe 1 waits for it and the part is made; a locked step of 1 from
	-- 5 to 30, the shown route kept, needs the part before anyone can make it: bought.)
	local steps = Solve(Parts(80), 5, Gather, true)
	T.ok(steps.bought and not steps.bought[201], "nothing locked: 201 made from 80")
	local fixed = {}
	for s = 5, 29 do fixed[s] = 1 end
	steps = Solve(Parts(80), 5, Gather, true, fixed)
	T.ok(steps.bought and steps.bought[201], "locked 5-30: 201 bought, its maker isn't open below 80")
end)

T.case("Buy mode unchanged: a made part is bought when that costs less in copper", function()
	local function Buy(p101) return function(item) return ({ [101] = p101, [201] = 50 })[item] end end
	local steps = Solve(Parts(), 5, Buy(100), false)
	T.ok(steps.bought and steps.bought[201], "1,000 to make, 50 to buy: bought")
	steps = Solve(Parts(), 5, Buy(1), false)
	T.ok(steps.bought and not steps.bought[201], "10 to make, 50 to buy: made")
end)

-- The real data, the reported character: Engineering 53, Mining 100, 52 Copper Bars and 20 Handful of
-- Copper Bolts in the bags, Gather It Yourself on.
local COPPER_TUBE, COPPER_BOLTS, COPPER_BAR = 4361, 4359, 2840
local TUBE, BOOMSTICK = 3924, 3925
local function Reported()
	local w = RW.World{ line = 202, skill = 53, max = 75, gatherData = true,
		professions = { { 202, 53, 75 }, { 186, 100, 150 } }, known = { 3922, TUBE, BOOMSTICK } }
	w.held[COPPER_BAR], w.held[COPPER_BOLTS] = 52, 20
	w.PriceAll(5000)
	w.settings.routeGather = true
	w.Route.Forget("test")
	return w
end

T.case("the reported route: Copper Tubes made from the bars before Rough Boomstick, none bought", function()
	local w = Reported()
	local plan = w.Route.Solve(202)
	local first = plan and plan.steps and plan.steps[1]
	T.eq(first and first.spell, TUBE, "the first step makes Copper Tubes")
	local guide = w.Route.Kept(202).ctx.guide
	T.ok(not (guide.bought or {})[COPPER_TUBE], "Copper Tube is not on the bought list")
end)

T.case("Rough Boomstick's craft cost still counts the tube made from its materials", function()
	-- (Solver.CraftCost expands a "collect" part into its maker's materials: never an unknown price.)
	local w = Reported()
	w.Route.Solve(202)
	local ctx = w.Route.Kept(202).ctx
	local cost, missing = Solver.CraftCost(ctx.guide, ctx.guide.recipes[BOOMSTICK], ctx.price)
	T.eq(missing, false, "every material priced")
	T.ok(math.abs(cost - 3.2) < 1e-9, "3.2 loots (the tube's 2.1 made, bolts, stock): " .. tostring(cost))
end)

-- Every line with a made part, from 1 to 300 beside its gathering at 300: no made part bought.
local SETS = {
	{ 197, { { 197, 1, 300 }, { 393, 300, 300 } }, { 2996, 2997, 4305, 4339, 14048 } },  -- bolts of cloth
	{ 202, { { 202, 1, 300 }, { 186, 300, 300 } }, { 4361, 10505, 10561, 15994, 4397, 5507 } },
	{ 164, { { 164, 1, 300 }, { 186, 300, 300 } }, { 3486, 7966, 12644 } },  -- grinding stones
	{ 165, { { 165, 1, 300 }, { 393, 300, 300 } }, { 4233, 4236, 15407, 4246, 8173 } },  -- cured hides, belt, kit
}
T.case("Gather It Yourself, every line with made parts: they are made, not bought", function()
	for _, s in ipairs(SETS) do
		local w = RW.World{ line = s[1], skill = 1, max = 300, gatherData = true, professions = s[2] }
		w.PriceAll(5000)
		w.settings.routeGather = true
		w.Route.Forget("test")
		w.Route.Solve(s[1])
		local bought = w.Route.Kept(s[1]).ctx.guide.bought or {}
		for _, item in ipairs(s[3]) do
			T.ok(not bought[item], ("line %d: %d made, not bought"):format(s[1], item))
		end
	end
end)

-- A maker gone gray (RouteData.Allowed's "grey") is let in under Gather It Yourself, every other rule kept.
T.case("Gather It Yourself: a gray maker still makes its part; buy mode and the other rules stand", function()
	local g = Parts()
	g.recipes[3] = R{ yellow = 1, green = 2, grey = 3, reagents = { { 101, 1 } }, makes = 202, maker = true, spec = 999999 }
	local function MakerOf(gather)
		local _, _, _, maker = w0.RS.Filter(g, { learned = {}, held = {}, skill = 50, gather = gather, skills = {} })
		return maker
	end
	T.ok(MakerOf(true)(2), "gather: gray maker 2 makes the part")
	T.ok(not MakerOf(false)(2), "buy mode: gray maker 2 refused, as in 5.7.0")
	T.ok(not MakerOf(true)(3), "gather: a gray maker of a specialization not held is still refused")
end)

-- The real data, mid-skill, the profession alone (no Skinning): the bolts' and hide's makers are gray here.
local function Alone(line, skill, max)
	local w = RW.World{ line = line, skill = skill, max = max, gatherData = true, professions = { { line, skill, max } } }
	w.PriceAll(5000)
	w.settings.routeGather = true
	w.Route.Forget("test")
	w.Route.Solve(line)
	return w, w.Route.Kept(line)
end

T.case("Tailoring 120 alone: Bolts of Woolen and Silk Cloth made, not bought; Bolt of Silk Cloth taught", function()
	local _, k = Alone(197, 120, 150)
	local guide = k.ctx.guide
	local bought = guide.bought or {}
	T.ok(guide.recipes[3839].grey <= 120, "Bolt of Silk Cloth is gray at 120")
	T.ok(not bought[2997], "Bolt of Woolen Cloth not bought")
	T.ok(not bought[4305], "Bolt of Silk Cloth not bought")
	local uses, taught = false, false
	for _, st in ipairs(k.plan.steps) do
		T.ok(st.spell ~= 3839, "no step of the gray Bolt of Silk Cloth")
		for _, pair in ipairs(st.spell and guide.recipes[st.spell].reagents or {}) do
			if pair[1] == 4305 then uses = true end
		end
	end
	for _, v in ipairs(k.plan.visits or {}) do
		for _, spell in ipairs(v.spells) do
			if spell == 3839 then taught = true end
		end
	end
	T.ok(uses, "a step uses Bolt of Silk Cloth")
	T.ok(taught, "a trainer visit teaches Bolt of Silk Cloth to make them")
end)

T.case("Leatherworking 150 alone: Cured Heavy Hide not bought", function()
	local _, k = Alone(165, 150, 225)
	T.ok(k.ctx.guide.recipes[3818].grey <= 150, "Cured Heavy Hide is gray at 150")
	T.ok(not (k.ctx.guide.bought or {})[4236], "Cured Heavy Hide not bought")
end)

return T.done()
