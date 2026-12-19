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

-- MAKE OR BUY (owner, 2026-12-18: "there should be a notification", "let the player choose"): a Still to
-- Make part that costs less bought than what making it still buys (Calc.PlanCost: here every material
-- 5,000, so a Cured Heavy Hide bought is 5,000 a hide, made 10,000 in a Heavy Hide and a Salt) says so
-- with Buy Instead / Make. Buy Instead (Can.PartBuy, per character): the route buys it (the solver's
-- bought set, Still to Buy, out of Still to Make, its maker not taught for it). Make: made, no note.
local function LeatherPage(answer)
	local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
	local w = RW.World{ line = 165, skill = 150, max = 225, gatherData = true, professions = { { 165, 150, 225 } } }
	w.PriceAll(5000)
	w.settings.routeGather = true
	w.ns.Can.SetBuyInstead(HEAVY_HIDE, true)
	if answer ~= nil then w.ns.Can.SetPartBuy(CURED_HEAVY, answer) end
	w.Route.Forget("test")
	local ns = w.ns
	ns.Set = function(k, v) w.settings[k] = v return true end
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function() return "Leatherworking" end }
	PG.Load(ns, "RoutePage.lua")
	local plan = w.Route.Solve(165)
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 165)
	return w, d, plan, w.Route.Kept(165)
end
-- (The solver's side, made-up recipes: a part answered Buy Instead comes priced "bought" (RoutePlan's
-- GatherPrice), here at 1 loot though making it takes only 0.2 (10 x 0.01 and a craft): bought all the same.)
T.case("Make or Buy: the solver buys a part priced \"bought\" even when making it weighs less", function()
	local function Cheap(answer)
		return function(item)
			if item == 201 then return 1, answer and "bought" or "collect" end
			if item == 101 then return 0.01, "collect" end
			return nil
		end
	end
	local steps = Solve(Parts(), 5, Cheap(false), true)
	T.ok(steps.bought and not steps.bought[201], "unanswered: made")
	steps = Solve(Parts(), 5, Cheap(true), true)
	T.ok(steps.bought and steps.bought[201], "Buy Instead: bought")
	local g = Parts()
	T.eq(Solver.CraftCost(g, g.recipes[1], Cheap(true)), 1, "its craft cost: the part at its weight, never its maker's materials")
end)

-- (The point-by-point pass alike: recipe 1 on the part (1 loot bought) against recipe 3 on a 0.5 material.
-- Made, the part would weigh 0.2 and win the points for recipe 1; bought, recipe 3 wins them.)
T.case("Make or Buy: the point-by-point pass prices a \"bought\" part as bought, never made", function()
	local g = Parts()
	g.recipes[3] = R{ yellow = 60, grey = 90, reagents = { { 102, 1 } } }
	local function P(item)
		if item == 201 then return 1, "bought" end
		if item == 101 then return 0.01, "collect" end
		if item == 102 then return 0.5, "collect" end
		return nil
	end
	local whole = Solver.WHOLE
	Solver.WHOLE = false
	local ok, steps = pcall(Solve, g, 5, P, true)
	Solver.WHOLE = whole
	T.ok(ok, tostring(steps))
	T.eq(ok and steps[1] and steps[1].spell, 3, "recipe 3 wins the points")
end)

local function Taught(k, spell)
	for _, v in ipairs(k.plan.visits or {}) do
		for _, s in ipairs(v.spells or {}) do if s == spell then return true end end
	end
	return false
end

T.case("Make or Buy: Cured Heavy Hide costs less bought, the note and Buy Instead / Make under its row", function()
	local w, d, plan = LeatherPage(nil)
	local row = ToMakeRow(plan, CURED_HEAVY)
	T.ok(row, "Cured Heavy Hide is still made (unanswered)")
	T.eq(row and row.buy, row and row.count * 5000, "bought: 5,000 a hide, all of them")
	T.ok(row and row.make and row.make > row.buy, "made it still buys more: " .. tostring(row and row.make))
	T.ok(row and row.dearer, "dearer")
	local text = w.ns.L["Buying Costs Less: %s vs %s"]:format(w.ns.Calc.Money(row.buy), w.ns.Calc.Money(row.make))
	local at, note, buy, make
	local hideName = w.ns.Doc.ItemName(CURED_HEAVY)
	for i, e in ipairs(d.items) do
		if e.kind == "heading" and e.text == "Still to Make" then at = i end
		if at and not note and e.kind == "line" and e.text == text then note = i end
		if note and e.kind == "button" and e.text == "Buy Instead" and not buy then buy = i end
		if note and e.kind == "button" and e.text == "Make" and not make then make = i end
	end
	T.ok(note, "the note: " .. text)
	T.eq(note and d.items[note].ink, "WARN", "said as a warning")
	local rowAt
	for i = at or 1, #d.items do
		if d.items[i].kind == "row" and d.items[i].left == hideName then rowAt = i break end
	end
	T.ok(rowAt and note and rowAt < note, "under the hide's row")
	T.ok(buy and make and buy < make, "Buy Instead, then Make")
	-- (A press saves the answer on the character, and the route is solved again.)
	local before = w.changed
	d.items[make].onClick()
	T.eq(w.ns.Can.PartBuy(CURED_HEAVY), false, "Make saved")
	T.ok(w.changed > before, "ns.Changed after the answer")
	d.items[buy].onClick()
	T.eq(w.ns.Can.PartBuy(CURED_HEAVY), true, "Buy Instead saved")
	T.eq(w.char.partBuy and w.char.partBuy[CURED_HEAVY], true, "on the character (chars[guid].partBuy)")
end)

T.case("Make or Buy: Buy Instead, Cured Heavy Hide bought, in Still to Buy, its maker not taught", function()
	local _, d, plan, k = LeatherPage(true)
	T.ok(not ToMakeRow(plan, CURED_HEAVY), "out of Still to Make")
	T.ok((k.ctx.guide.bought or {})[CURED_HEAVY], "in the solver's bought set")
	T.ok(BuysOf(k, CURED_HEAVY) > 0, "a step buys Cured Heavy Hide: " .. BuysOf(k, CURED_HEAVY))
	T.eq(Short(k, CURED_HEAVY), 0, "no step makes it")
	T.ok(not Taught(k, 3818), "no trainer visit teaches Cured Heavy Hide (3818)")
	T.eq(plan.total.toBuy, ToBuySum(k), "Still to Buy is the steps' sum (the hides in it)")
	T.ok(not d:Line1("Buying Costs Less"), "no note")
	T.ok(not d:Button("Make"), "no Make button")
end)

T.case("Make or Buy: Make, still made, the note gone", function()
	local _, d, plan, k = LeatherPage(false)
	local row = ToMakeRow(plan, CURED_HEAVY)
	T.ok(row, "still in Still to Make")
	T.ok(not (k.ctx.guide.bought or {})[CURED_HEAVY], "not bought")
	T.ok(not d:Line1("Buying Costs Less"), "no note")
	T.ok(not d:Button("Make"), "no Make button")
end)

T.case("Make or Buy: Reset Buy Instead Answers counts and forgets the part answers too", function()
	local w, d = LeatherPage(true)
	local Can = w.ns.Can
	T.eq(Can.PartBuyCount(), 1, "one part answer")
	local reset = d:Find("Reset Buy Instead Answers")
	T.ok(reset, "the reset row")
	T.eq(reset and reset.right, tostring(Can.BuyInsteadCount() + 1), "its count holds both kinds")
	reset.onClick()
	T.eq(Can.PartBuy(CURED_HEAVY), nil, "the part answer forgotten")
	T.eq(Can.PartBuyCount(), 0, "none left")
	T.eq(Can.BuyInstead(HEAVY_HIDE), nil, "the material answer forgotten too")
	T.eq(Can.ResetPartBuy(), false, "nothing more to reset")
end)

-- (Buy mode never reads the answers: the same totals with a Buy Instead part answer saved.)
T.case("Make or Buy: Buy mode unchanged by a part answer", function()
	local function Totals(answer)
		local w = RW.World{ line = 165, skill = 150, max = 225, gatherData = true, professions = { { 165, 150, 225 } } }
		w.PriceAll(5000)
		if answer ~= nil then w.ns.Can.SetPartBuy(CURED_HEAVY, answer) end
		w.Route.Forget("test")
		local plan = w.Route.Solve(165)
		local spells = {}
		for _, st in ipairs(plan.steps) do spells[#spells + 1] = tostring(st.spell) .. ":" .. st.from .. "-" .. st.to end
		return plan.total.cost, plan.total.toBuy, plan.total.training, table.concat(spells, ",")
	end
	local c0, b0, t0, s0 = Totals(nil)
	local c1, b1, t1, s1 = Totals(true)
	T.eq(c1, c0, "total cost")
	T.eq(b1, b0, "Still to Buy")
	T.eq(t1, t0, "training")
	T.eq(s1, s0, "the same steps")
end)

-- WHERE TO FARM (owner, 2026-12-18: "recommended places to farm the materials in Gather It Yourself mode
-- if the user doesn't have enough"): Tailoring 120 alone gathers its cloth (loot), the bags empty: a
-- section after Still to Make, before the totals, a row a material with G.Farm's best zone; the step's
-- material row says Farm in too.
local function TailorPage(gather)
	local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
	local w = RW.World{ line = 197, skill = 120, max = 150, gatherData = true, professions = { { 197, 120, 150 } } }
	w.PriceAll(5000)
	w.settings.routeGather = gather
	w.Route.Forget("test")
	local ns = w.ns
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function() return "Tailoring" end }
	PG.Load(ns, "RoutePage.lua")
	local plan = w.Route.Solve(197)
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 197)
	return w, d, plan
end

T.case("Where to Farm: Tailoring 120 alone, each short gathered material with G.Farm's best zone", function()
	local w, d, plan = TailorPage(true)
	local G = w.ns.Gathering
	local list = w.ns.RoutePage.FarmList(plan)
	T.ok(list[1], "something to gather")
	local want = {}
	for _, st in ipairs(plan.steps) do
		for item, n in pairs(st.all and st.all.gather or {}) do want[item] = (want[item] or 0) + n end
	end
	local head, totals, rows = nil, nil, 0
	for i, e in ipairs(d.items) do
		if e.kind == "heading" and e.text == "Where to Farm" then head = i end
		if e.kind == "heading" and e.text == "Still to Make" then T.ok(not head, "after Still to Make") end
		if e.kind == "row" and e.left:find("^Still to Buy") then totals = i end
	end
	T.ok(head, "the Where to Farm heading")
	T.ok(head and totals and head < totals, "before the totals")
	local silk = false
	for _, e in ipairs(list) do
		T.eq(e.count, want[e.item], e.item .. ": the steps' sum to gather")
		local best = (G.Farm(e.item) or {})[1]
		local name = w.ns.Doc.ItemName(e.item)
		local row
		for i = (head or 1) + 1, #d.items do
			local x = d.items[i]
			if x.kind == "heading" then break end
			if x.kind == "row" and x.left == name then row = x break end
		end
		if best then
			T.ok(row, name .. ": a row")
			T.eq(row and row.right, tostring(e.count), name .. ": how many still to gather")
			T.ok(row and row.sub and row.sub:find("Farm in " .. G.ZoneName(best.zone), 1, true), name .. ": its best zone: " .. tostring(row and row.sub))
			if e.item == SILK then silk = true end
			rows = rows + 1
		else
			T.ok(not row, name .. ": no zone known, no row")
		end
	end
	T.ok(silk, "Silk Cloth (a Still to Make part's material) has its row")
	T.ok(rows > 0, "rows: " .. rows)
end)

T.case("Where to Farm: none in Buy mode, none with the bags full", function()
	local _, d = TailorPage(false)
	T.ok(not d:Has("Where to Farm"), "Buy mode: no section")
	T.ok(not d:Has("Farm in "), "Buy mode: no Farm in")
	-- (Everything held: nothing short, so nothing to farm.)
	local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
	local w = RW.World{ line = 197, skill = 120, max = 150, gatherData = true, professions = { { 197, 120, 150 } } }
	w.PriceAll(5000)
	for item in pairs(w.price) do w.held[item] = 100000 end
	w.settings.routeGather = true
	w.Route.Forget("test")
	local ns = w.ns
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function() return "Tailoring" end }
	PG.Load(ns, "RoutePage.lua")
	w.Route.Solve(197)
	local d2 = PG.NewDoc()
	ns.RoutePage.Draw(d2, { redraw = function() end }, 197)
	T.ok(not d2:Has("Where to Farm"), "bags full: no section")
end)

T.case("Where to Farm: a step's material row says Farm in its best zone", function()
	-- (Leatherworking 150 with Skinning 150: the current step's Medium Leather is skinned.)
	local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
	local w = RW.World{ line = 165, skill = 150, max = 225, gatherData = true, professions = { { 165, 150, 225 }, { 393, 150, 225 } } }
	w.PriceAll(5000)
	w.settings.routeGather = true
	w.Route.Forget("test")
	local ns = w.ns
	PG.Doc(ns)
	ns.Calc.PriceInfo = function() return nil end
	ns.Tips = { LineName = function() return "Leatherworking" end }
	PG.Load(ns, "RoutePage.lua")
	w.Route.Solve(165)
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 165)
	local G = ns.Gathering
	local hit, said = 0, nil
	for _, e in ipairs(d.items) do
		if e.kind == "row" and e.sub and e.sub:find("To gather", 1, true) and e.sub:find("per craft", 1, true) then
			for item in pairs(w.price) do
				if ns.Doc.ItemName(item) == e.left and G.Farm(item) then
					local best = G.ZoneName(G.Farm(item)[1].zone)
					T.ok(e.sub:find("To gather · Farm in " .. best, 1, true), e.left .. ": " .. e.sub)
					hit, said = hit + 1, e.sub
				end
			end
		end
	end
	T.ok(hit > 0, "a gathered material row with its zone: " .. tostring(said))
end)

return T.done()
