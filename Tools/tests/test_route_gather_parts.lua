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

-- STILL TO MAKE (owner, 2026-12-18): the part those routes make but no step makes (its maker gray) was
-- priced as bought in Still to Buy (RoutePlan's Dress: made[item] nil), while the trainer taught its maker.
-- Under Gather It Yourself it is made: plan.toMake, the maker's materials in the step's accounting, and a
-- "Still to Make" section on the page. Buy mode: nothing of it.
local SILK_BOLT, SILK, CURED_HEAVY, HEAVY_HIDE = 4305, 4306, 4236, 4235
local function Short(k, item)
	local n = 0
	for _, st in ipairs(k.plan.steps) do n = n + (st.all and st.all.make and st.all.make[item] or 0) end
	return n
end
local function ToMakeRow(plan, item)
	for _, e in ipairs(plan.toMake or {}) do if e.item == item then return e end end
	return nil
end
-- What a step still buys of `item`: its Sources' Auction House, vendor or unpriced units.
local function BuysOf(k, item)
	local n = 0
	for _, st in ipairs(k.plan.steps) do
		local s = st.all and st.all.src and st.all.src[item]
		if s then n = n + (s.ah or 0) + (s.vendor or 0) + (s.none or 0) end
	end
	return n
end
local function ToBuySum(k)
	local n = 0
	for _, st in ipairs(k.plan.steps) do n = n + (st.all and st.all.toBuy or 0) end
	return n
end

T.case("Still to Make: Tailoring 120 alone, Bolt of Silk Cloth made with its gray maker, not in Still to Buy", function()
	local _, k = Alone(197, 120, 150)
	local plan = k.plan
	local row = ToMakeRow(plan, SILK_BOLT)
	T.ok(row, "Bolt of Silk Cloth is in plan.toMake")
	T.eq(row and row.spell, 3839, "made with Bolt of Silk Cloth (3839)")
	T.ok(row and row.count > 0 and row.count == Short(k, SILK_BOLT), "its count is the steps' short sum: " .. tostring(row and row.count))
	T.eq(BuysOf(k, SILK_BOLT), 0, "no step buys Bolt of Silk Cloth")
	local gathered = 0
	for _, st in ipairs(plan.steps) do gathered = gathered + (st.all and st.all.gather and st.all.gather[SILK] or 0) end
	local maker = k.ctx.guide.recipes[3839]
	local each = 0
	for _, pair in ipairs(maker.reagents) do if pair[1] == SILK then each = pair[2] end end
	local runs = math.ceil(row.count / (maker.yield or 1))
	T.ok(each > 0 and gathered >= runs * each, ("its Silk Cloth gathered (loot): %d for %d runs of %d"):format(gathered, runs, each))
	T.eq(BuysOf(k, SILK), 0, "no Silk Cloth bought")
	T.eq(plan.total.toBuy, ToBuySum(k), "Still to Buy is the steps' sum (no bolt in it): " .. tostring(plan.total.toBuy))
end)

T.case("Still to Make: Tailoring 120 alone, the page draws the section and the bolt's row", function()
	local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
	local w = RW.World{ line = 197, skill = 120, max = 150, gatherData = true, professions = { { 197, 120, 150 } } }
	w.PriceAll(5000)
	w.settings.routeGather = true
	w.Route.Forget("test")
	local ns = w.ns
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function() return "Tailoring" end }
	PG.Load(ns, "RoutePage.lua")
	local plan = w.Route.Solve(197)
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 197)
	local boltName = ns.Doc.ItemName(SILK_BOLT)
	local at, heading, totals
	for i, e in ipairs(d.items) do
		if e.kind == "heading" and e.text == "Still to Make" then heading = i end
		if e.kind == "row" and heading and not at and e.left == boltName then at = i end
		if e.kind == "row" and e.left:find("^Still to Buy") then totals = i end
	end
	T.ok(heading, "the Still to Make heading")
	T.ok(at, "the Bolt of Silk Cloth row under it")
	T.ok(at and totals and at < totals, "the section comes before the totals")
	local e = at and d.items[at]
	local row = ToMakeRow(plan, SILK_BOLT)
	T.eq(e and e.right, tostring(row and row.count), "its count on the right")
	T.ok(e and e.sub and e.sub:find("Make with " .. ns.SpellName(3839), 1, true), "its maker under it: " .. tostring(e and e.sub))
	local mat = false
	for _, x in ipairs(d.items) do
		if x.kind == "row" and x.left == boltName and x.sub and x.sub:find("To make", 1, true) then mat = true end
	end
	T.ok(mat, "the step's material row says To make")
end)

-- (Without Skinning Heavy Hide can't be gathered, so the route steers around Cured Heavy Hide: none of
-- it to make. With "Buy Instead" answered for Heavy Hide (Can't Be Gathered) Guardian Gloves uses it.)
local function Leather(gather)
	local w = RW.World{ line = 165, skill = 150, max = 225, gatherData = true, professions = { { 165, 150, 225 } } }
	w.PriceAll(5000)
	w.settings.routeGather = gather
	w.ns.Can.SetBuyInstead(HEAVY_HIDE, true)
	w.Route.Forget("test")
	w.Route.Solve(165)
	return w, w.Route.Kept(165)
end

T.case("Still to Make: Leatherworking 150 alone, Cured Heavy Hide made; its Heavy Hide bought (no Skinning)", function()
	local _, k = Leather(true)
	local row = ToMakeRow(k.plan, CURED_HEAVY)
	T.ok(row, "Cured Heavy Hide is in plan.toMake")
	T.eq(row and row.spell, 3818, "made with Cured Heavy Hide (3818)")
	T.eq(BuysOf(k, CURED_HEAVY), 0, "no step buys Cured Heavy Hide")
	local hides, gathered = 0, false
	for _, st in ipairs(k.plan.steps) do
		local s = st.all and st.all.src and st.all.src[HEAVY_HIDE]
		if s then hides = hides + (s.ah or 0) + (s.vendor or 0) + (s.none or 0) end
		if st.all and st.all.gather and st.all.gather[HEAVY_HIDE] then gathered = true end
	end
	T.ok(hides > 0, "its Heavy Hide bought: " .. hides)
	T.ok(not gathered, "Heavy Hide not gathered without Skinning")
	T.eq(k.plan.total.toBuy, ToBuySum(k), "Still to Buy is the steps' sum: " .. tostring(k.plan.total.toBuy))
end)

T.case("Still to Make: Buy mode on the same worlds, nothing to make", function()
	for _, s in ipairs({ { 197, 120, 150 }, { 165, 150, 225 } }) do
		local w = RW.World{ line = s[1], skill = s[2], max = s[3], gatherData = true, professions = { s } }
		w.PriceAll(5000)
		w.Route.Forget("test")
		local plan = w.Route.Solve(s[1])
		T.eq(#(plan.toMake or {}), 0, s[1] .. ": plan.toMake empty in Buy mode")
		for _, st in ipairs(plan.steps) do T.ok(not (st.all and st.all.make), s[1] .. ": no step makes a part") end
	end
	local _, k = Leather(false)
	T.eq(#(k.plan.toMake or {}), 0, "Leatherworking, Heavy Hide Buy Instead: plan.toMake empty in Buy mode")
end)

return T.done()
