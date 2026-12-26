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
		if x.kind == "row" and x.left == boltName and x.sub and x.sub:find("To Make", 1, true) then mat = true end
	end
	T.ok(mat, "the step's material row says To Make")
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
	local text = w.ns.L["Buying Costs Less (Estimate): %s vs %s"]:format(w.ns.Calc.Money(row.buy), w.ns.Calc.Money(row.make))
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
		if e.kind == "row" and e.sub and e.sub:find("To Gather", 1, true) and e.sub:find("per Craft", 1, true) then
			for item in pairs(w.price) do
				if ns.Doc.ItemName(item) == e.left and G.Farm(item) then
					local best = G.ZoneName(G.Farm(item)[1].zone)
					T.ok(e.sub:find("To Gather · Farm in " .. best, 1, true), e.left .. ": " .. e.sub)
					hit, said = hit + 1, e.sub
				end
			end
		end
	end
	T.ok(hit > 0, "a gathered material row with its zone: " .. tostring(said))
end)

-- ---- A, R1, R2, R3 (2026-12-18) --------------------------------------------------------------------
local BOLTS, MODULATOR = 3922, 3926
local FLUX, STOCK, SPANNER, HAMMER = 2880, 4399, 6219, 5956

-- The reported character with a saved Gather It Yourself route ("g": RoutePlan's SettingsKey).
local function SavedRoute(steps, o)
	o = o or {}
	local skill, max = o.skill or 53, o.max or 75
	local w = RW.World{ line = 202, skill = skill, max = max, gatherData = true,
		professions = { { 202, skill, max }, { 186, 100, 150 } }, known = o.known or { BOLTS, TUBE, BOOMSTICK } }
	for item, n in pairs(o.held or { [COPPER_BAR] = 52, [COPPER_BOLTS] = 20 }) do w.held[item] = n end
	for spell, thresholds in pairs(o.thresholds or {}) do w.ns.Recipes[spell][2] = thresholds end
	w.PriceAll(5000)
	w.settings.routeGather = true
	if o.buy then w.ns.Can.SetPartBuy(o.buy, true) end
	w.char.route = { [202] = { committed = { g = { steps = steps, skill = skill } } } }
	w.Route.Forget("test")
	local plan = w.Route.Solve(202)
	return w, plan, w.Route.Kept(202)
end
-- 22 Boomsticks, a craft a point: their parts' makers are gray at 53 here, so making the parts gives no point (where it
-- does: test_route_counts), and a Boomstick is orange up to 75 and gray from it, so the step ends there. The other
-- recipes and every material are the data's.
local function Boomsticks(o)
	o = o or {}
	o.thresholds = { [TUBE] = { 50, 51, 52, 53 }, [BOLTS] = { 30, 45, 49, 53 }, [BOOMSTICK] = { 50, 75, 75, 75 } }
	local w, plan, k = SavedRoute({ { 53, 75, BOOMSTICK } }, o)
	local st = plan.steps[1]
	T.ok(st and st.spell == BOOMSTICK and st.from == 53 and st.to == 75, "(the saved step is kept, 53-75)")
	T.eq(st.crafts, 22, "(22 crafts: orange to 75, no point from its parts)")
	return w, plan, k
end
local function Queued(w, spell)
	local n = 0
	for _, e in ipairs(w.Queue.List()) do if e.spell == spell then n = n + e.count end end
	return n
end
-- Every entry of `a` comes before the first of `b`.
local function Before(w, a, b)
	local last, first
	for i, e in ipairs(w.Queue.List()) do
		if e.spell == a then last = i end
		if e.spell == b and not first then first = i end
	end
	return last ~= nil and first ~= nil and last < first
end
local function StepsText(plan, upto)
	local out = {}
	for _, st in ipairs(plan.steps) do
		if st.from < (upto or 301) then
			out[#out + 1] = ("%s:%d-%d x%s+%s"):format(tostring(st.spell), st.from, st.to, tostring(st.crafts),
				tostring(st.makeMore and st.makeMore.crafts or 0))
		end
	end
	return table.concat(out, " ")
end
local function Full(w, what)
	T.eq(Queued(w, BOOMSTICK), 22, what .. ": 22 Boomsticks")
	T.eq(Queued(w, TUBE), 22, what .. ": 22 Copper Tubes")
	T.eq(Queued(w, BOLTS), 2, what .. ": the 2 bolts short of 22")
	T.ok(Before(w, TUBE, BOOMSTICK), what .. ": tubes before Boomsticks")
	T.ok(Before(w, BOLTS, BOOMSTICK), what .. ": bolts before Boomsticks")
	local needs = w.Queue.Needs()
	T.eq(needs[COPPER_TUBE], nil, what .. ": no tube to buy")
	T.eq(needs[COPPER_BOLTS], 20, what .. ": the 20 bolts held")
	T.eq(needs[COPPER_BAR], 46, what .. ": 22 x 2 bars, 2 for the bolts")
	T.eq(needs[FLUX], 22, what .. ": 22 Weak Flux")
	T.eq(needs[STOCK], 22, what .. ": 22 Wooden Stock")
end

T.case("A: the reported route, fresh: its real steps, tubes made before anything uses them", function()
	local w = Reported()
	local plan = w.Route.Solve(202)
	local k = w.Route.Kept(202)
	T.eq(plan.steps[1].spell, TUBE, "tubes first")
	local tubes = false
	for _, st in ipairs(plan.steps) do
		for _, pair in ipairs(st.spell and k.ctx.guide.recipes[st.spell].reagents or {}) do
			if pair[1] == COPPER_TUBE then T.ok(tubes, "step " .. st.spell .. " at " .. st.from .. ": tubes already made") end
		end
		if st.spell == TUBE then tubes = true end
	end
	T.eq(BuysOf(k, COPPER_TUBE), 0, "no tube bought")
	w.Route.QueueStep(202)
	local n = Queued(w, TUBE)
	local needs = w.Queue.Needs()
	T.ok(n > 0, "tubes queued")
	T.eq(needs[COPPER_BAR], 2 * n, "2 bars a tube")
	T.eq(needs[FLUX], n, "1 flux a tube")
	T.eq(needs[COPPER_TUBE], nil, "none to buy")
	-- (RECORD: printed in the ok line. Pin the values after the first run, then take this out.)
	T.skip(("RECORD A: %s | tubes queued %d | still to buy %s"):format(StepsText(plan, 76), n, tostring(plan.total.toBuy)))
end)

T.case("R1: Queue This Step queues the Boomstick's tubes and missing bolts first; again, the same", function()
	local w = Boomsticks()
	w.Route.QueueStep(202)
	Full(w, "once")
	w.Route.QueueStep(202)
	Full(w, "twice")
	w.Route.Queue(202, 75)
	Full(w, "then Queue to Skill 75")
end)

T.case("R1: Queue to Skill 75 does the same", function()
	local w = Boomsticks()
	w.Route.Queue(202, 75)
	Full(w, "Queue to Skill")
end)

T.case("R1: Queue to Skill 60 queues the parts of 7 Boomsticks; on to 75, the rest", function()
	local w = Boomsticks()
	w.Route.Queue(202, 60)
	T.eq(Queued(w, BOOMSTICK), 7, "7 Boomsticks")
	T.eq(Queued(w, TUBE), 7, "7 tubes, not the step's 22")
	T.eq(Queued(w, BOLTS), 0, "20 bolts held cover 7")
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube to buy")
	T.eq(w.Queue.Needs()[COPPER_BAR], 14, "7 x 2 bars")
	w.Route.Queue(202, 75)
	Full(w, "extended to 75")
end)

T.case("R1: a step part done at 60 queues what its 15 crafts left need", function()
	local w = Boomsticks()
	w.SetSkill(60, 75)
	w.Route.QueueStep(202)
	T.eq(Queued(w, BOOMSTICK), 15, "15 Boomsticks left")
	T.eq(Queued(w, TUBE), 15, "15 tubes")
	T.eq(Queued(w, BOLTS), 0, "20 bolts held cover 15")
end)

T.case("R1: parts made already are not queued again", function()
	local w = Boomsticks()
	w.Route.QueueStep(202)
	Full(w, "(queued)")
	for _ = 1, 2 do w.Queue.Made(BOLTS) end
	for _ = 1, 22 do w.Queue.Made(TUBE) end
	for _ = 1, 7 do w.Queue.Made(BOOMSTICK) end
	-- (In the bags now: 22 tubes and 22 bolts made or held, 7 of each used; 46 bars used.)
	w.held[COPPER_TUBE], w.held[COPPER_BOLTS], w.held[COPPER_BAR] = 15, 15, 6
	w.ns.Store.version = w.ns.Store.version + 1
	w.SetSkill(60, 75)
	w.Fire("SKILL_LINES_CHANGED")
	w.Route.QueueStep(202)
	T.eq(Queued(w, TUBE), 0, "15 tubes held for 15 crafts: none queued")
	T.eq(Queued(w, BOLTS), 0, "nor bolts")
	T.eq(Queued(w, BOOMSTICK), 15, "15 Boomsticks")
end)

T.case("R1: tubes the player queued count, and stay the player's", function()
	local w = Boomsticks()
	w.Queue.Add(TUBE, 5)
	w.Route.QueueStep(202)
	local own
	for _, e in ipairs(w.Queue.List()) do if e.spell == TUBE and not e.route then own = e end end
	T.eq(own and own.count, 5, "the player's entry as it was")
	T.eq(Queued(w, TUBE), 22, "22 in all, not 27")
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube to buy")
end)

-- F1. The queue in order: an entry the player added ahead of the step supplies it, or uses the stock up; one
-- behind it doesn't count. The player's entries are never changed.
local function Own(w, spell)
	for i, e in ipairs(w.Queue.List()) do if e.spell == spell and not e.route then return e, i end end
end
-- The route's entry of `spell` (a part's, or the step's own): its count and place.
local function Routed(w, spell)
	for i, e in ipairs(w.Queue.List()) do if e.spell == spell and e.route then return e.count, i end end
	return 0, nil
end

T.case("F1: 5 tubes by hand, then the step: 17 more, however often it is pressed", function()
	local w = Boomsticks()
	w.Queue.Add(TUBE, 5)
	local own = Own(w, TUBE)
	local function Check(what)
		T.ok(Own(w, TUBE) == own and own.count == 5 and own.route == nil, what .. ": the player's entry untouched")
		local n, at = Routed(w, TUBE)
		T.eq(n, 17, what .. ": 17 for the step")
		local boom, step = Routed(w, BOOMSTICK)
		T.eq(boom, 22, what .. ": 22 Boomsticks")
		T.eq(Queued(w, BOLTS), 2, what .. ": the 2 bolts short")
		local _, first = Own(w, TUBE)
		T.ok(first == 1 and at and step and first < at and at < step, what .. ": the 5, the 17, the Boomsticks")
		T.eq(w.Queue.Needs()[COPPER_TUBE], nil, what .. ": no tube to buy")
	end
	w.Route.QueueStep(202)
	Check("once")
	w.Route.QueueStep(202)
	Check("twice")
	w.Route.Queue(202, 75)
	Check("then Queue to Skill 75")
end)

T.case("F1: a Boomstick by hand ahead uses the tube and a bolt held", function()
	for tubes = 0, 1 do
		local what = tubes .. " tube held"
		local w = Boomsticks({ held = { [COPPER_BAR] = 52, [COPPER_BOLTS] = 20, [COPPER_TUBE] = tubes } })
		w.Queue.Add(BOOMSTICK, 1)
		for press = 1, 2 do
			w.Route.QueueStep(202)
			T.eq(Queued(w, TUBE), 22, what .. ", press " .. press .. ": 22 tubes for the step")
			T.eq(Queued(w, BOLTS), 3, what .. ", press " .. press .. ": 19 bolts left for 22")
			local own, at = Own(w, BOOMSTICK)
			T.ok(own and own.count == 1 and at == 1, what .. ", press " .. press .. ": the player's entry as it was")
			T.eq((Routed(w, BOOMSTICK)), 22, what .. ", press " .. press .. ": 22 for the step")
			-- (Before the bags: the player's own Boomstick's tube, held or still to buy.)
			T.eq(w.Queue.Needs()[COPPER_TUBE], 1, what .. ", press " .. press .. ": its one tube")
		end
	end
end)

T.case("F1: 5 tubes by hand behind the Boomsticks don't count", function()
	local w = Boomsticks()
	w.Route.QueueStep(202)
	w.Queue.Add(TUBE, 5)
	w.Route.QueueStep(202)
	T.eq((Routed(w, TUBE)), 22, "added behind: 22 for the step")
	local own, at = Own(w, TUBE)
	local _, step = Routed(w, BOOMSTICK)
	T.ok(own and own.count == 5 and at > step, "the player's 5, still behind")
	-- (Counted while ahead; moved behind, the next press makes up for them.)
	w = Boomsticks()
	w.Queue.Add(TUBE, 5)
	w.Route.QueueStep(202)
	T.eq((Routed(w, TUBE)), 17, "ahead: 17")
	own = Own(w, TUBE)
	for _ = 1, w.Queue.Count() do w.Queue.Move(own, 1) end
	w.Route.QueueStep(202)
	T.eq((Routed(w, TUBE)), 22, "moved behind: 22")
	T.eq(own.count, 5, "the 5 as they were")
end)

-- Removing a queued step by hand (Queue.Remove: the row's menu, the strip's Shift-click).
T.case("Remove: a step takes its parts along, never the player's entries", function()
	for _, how in ipairs({ "entry", "place" }) do
		local w = Boomsticks()
		w.Queue.Add(TUBE, 5)
		w.Queue.Add(BOOMSTICK, 1)
		w.Route.QueueStep(202)
		T.ok((Routed(w, TUBE)) > 0 and (Routed(w, BOLTS)) > 0, how .. ": (parts queued)")
		local tubes, sticks = Own(w, TUBE), Own(w, BOOMSTICK)
		local _, at = Routed(w, BOOMSTICK)
		w.Queue.Remove(how == "place" and at or w.Queue.List()[at])
		T.eq((Routed(w, BOOMSTICK)), 0, how .. ": the step gone")
		T.eq((Routed(w, TUBE)), 0, how .. ": its tubes gone")
		T.eq((Routed(w, BOLTS)), 0, how .. ": its bolts gone")
		T.eq(w.Queue.Count(), 2, how .. ": the player's two entries left")
		T.ok(Own(w, TUBE) == tubes and tubes.count == 5, how .. ": the player's 5 tubes as they were")
		T.ok(Own(w, BOOMSTICK) == sticks and sticks.count == 1, how .. ": the player's Boomstick as it was")
	end
end)

T.case("Remove: a part, or the player's own entry, takes nothing else along", function()
	local w = Boomsticks()
	w.Queue.Add(BOOMSTICK, 1)
	w.Route.QueueStep(202)
	local tubes, bolts = Routed(w, TUBE), Routed(w, BOLTS)
	w.Queue.Remove(Own(w, BOOMSTICK))
	T.eq((Routed(w, TUBE)), tubes, "the player's Boomstick removed: the step's tubes stay")
	T.eq((Routed(w, BOLTS)), bolts, "and its bolts")
	local _, at = Routed(w, TUBE)
	w.Queue.Remove(at)
	T.eq((Routed(w, TUBE)), 0, "the tubes removed")
	T.eq((Routed(w, BOLTS)), bolts, "the bolts stay")
	T.eq((Routed(w, BOOMSTICK)), 22, "the step stays")
end)

T.case("Remove: another step of the same recipe, and its Make n More crafts, keep their parts", function()
	local function Three()
		local w = Boomsticks()
		local Q = w.Queue
		Q.Add(BOOMSTICK, 7, { route = { line = 202, from = 53, to = 60 } })
		Q.Add(BOOMSTICK, 3, { route = { line = 202, from = 53, to = 60, more = true, till = 75 } })
		Q.Add(BOOMSTICK, 9, { route = { line = 202, from = 60, to = 69 } })
		local e = { Q.List()[1], Q.List()[2], Q.List()[3] }
		T.eq(#Q.List(), 3, "(three entries)")
		Q.SetParts(202, { { entry = e[1], parts = { { spell = TUBE, crafts = 7 } } },
			{ entry = e[2], parts = { { spell = TUBE, crafts = 3 } } },
			{ entry = e[3], parts = { { spell = TUBE, crafts = 9 } } } })
		T.eq(Queued(w, TUBE), 19, "(each with its tubes)")
		return w, e
	end
	for i, count in ipairs({ 7, 3, 9 }) do
		local w, e = Three()
		w.Queue.Remove(e[i])
		T.eq(Queued(w, TUBE), 19 - count, "entry " .. i .. " removed: only its " .. count .. " tubes gone")
		T.eq(w.Queue.Count(), 4, "entry " .. i .. " removed: the other two and their tubes left")
		for _, p in ipairs(w.Queue.List()) do
			if p.spell == TUBE then T.ok(p.count ~= count, "entry " .. i .. " removed: not another's tubes") end
		end
	end
end)

-- PartsFor alone, made-up recipes: 1 takes 7 of part 201, 2 takes 2 of it, 3 makes 5 at a time from 101.
local function FiveAtATime(known)
	local ctx = { gather = true, guide = { recipes = {
		[1] = { reagents = { { 201, 7 } } },
		[2] = { reagents = { { 201, 2 } } },
		[3] = { makes = 201, yield = 5, reagents = { { 101, 1 } } },
	}, prep = { [201] = 3 }, bought = {} } }
	return w0.Route.PartsFor(ctx, { { spell = 1 }, { spell = 2 } }, { 1, 1 }, {}, function() return 0 end, known)
end

T.case("PartsFor: 5 a craft, 7 needed then 2: 2 crafts, then none (3 left over)", function()
	local out = FiveAtATime({ [3] = true })
	T.eq(#out[1], 1, "one part for the first step")
	T.eq(out[1][1].spell, 3, "its maker")
	T.eq(out[1][1].crafts, 2, "2 crafts make 10")
	T.eq(#out[2], 0, "the second step: the 3 left over cover 2")
end)

T.case("PartsFor: a maker not learned has no row", function()
	local out = FiveAtATime({})
	T.eq(#out[1], 0, "the first step: none")
	T.eq(#out[2], 0, "the second: none")
end)

-- (The data's own colors: 11 tubes to 64, 11 Boomsticks to 75.)
T.case("a maker the route's visit teaches is queued for a learned step, as the page has it", function()
	local w, plan, k = SavedRoute({ { 53, 75, BOOMSTICK } }, { known = { BOLTS, BOOMSTICK } })
	T.eq(plan.steps[1].spell .. " x" .. plan.steps[1].crafts, BOOMSTICK .. " x11", "page: 11 Boomsticks")
	T.ok(Taught(k, TUBE), "page: a visit teaches Copper Tube")
	T.eq(ToMakeRow(plan, COPPER_TUBE) and ToMakeRow(plan, COPPER_TUBE).count, 11, "page: 11 tubes to make")
	w.Route.QueueStep(202)
	T.eq(Queued(w, BOOMSTICK) .. " " .. Queued(w, TUBE), "11 11", "queue: the same")
	T.ok(Before(w, TUBE, BOOMSTICK), "tubes first")
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube to buy")
	T.eq(w.Queue.Needs()[COPPER_BAR], 22, "11 x 2 bars")
	-- (Gray makers give no point, and still make the parts.)
	w = Boomsticks({ known = { BOLTS, BOOMSTICK } })
	w.Route.QueueStep(202)
	Full(w, "gray makers")
end)

T.case("R1: Buy Instead for Copper Tube: bought, never queued", function()
	local w = Boomsticks({ buy = COPPER_TUBE })
	w.Route.QueueStep(202)
	T.eq(Queued(w, TUBE), 0, "not queued")
	T.eq(w.Queue.Needs()[COPPER_TUBE], 22, "22 to buy")
end)

T.case("R1: a gray maker, no saved route: Bolt of Silk Cloth queued before what uses it", function()
	local SILK_MAKER = 3839
	local function Silk()
		local w = RW.World{ line = 197, skill = 120, max = 150, gatherData = true, professions = { { 197, 120, 150 } },
			known = { SILK_MAKER } }
		w.PriceAll(5000)
		w.settings.routeGather = true
		w.Route.Forget("test")
		local plan = w.Route.Solve(197)
		for _, st in ipairs(plan.steps) do
			if st.all and st.all.make and (st.all.make[SILK_BOLT] or 0) > 0 then return w, st end
		end
		error("(no step takes Bolt of Silk Cloth)")
	end
	local w, st = Silk()
	w.SetSkill(st.from, 150)
	w.Route.QueueStep(197)
	T.eq(Queued(w, SILK_MAKER), st.all.make[SILK_BOLT], "the bolts the step is short of (one a craft)")
	T.ok(Before(w, SILK_MAKER, st.spell), "before the step")
	T.eq(w.Queue.Needs()[SILK_BOLT], nil, "no bolt to buy")
	w, st = Silk()
	w.Route.Queue(197, st.to)
	T.ok(Before(w, SILK_MAKER, st.spell), "Queue to Skill: before the step")
	T.eq(w.Queue.Needs()[SILK_BOLT], nil, "Queue to Skill: no bolt to buy")
end)

-- R2. Copper Modulator (2 bolts, 1 bar, 2 Linen Cloth) at 65: the bolts' maker is gray from 60. The spanner
-- is held: made first, it takes 6 bars of its own in the same step.
local function Modulators(to, held, reverse)
	local w = RW.World{ line = 202, skill = 65, max = 150, gatherData = true,
		professions = { { 202, 65, 150 }, { 186, 100, 150 } }, known = { BOLTS, TUBE, BOOMSTICK, MODULATOR } }
	w.held[SPANNER], w.held[HAMMER] = 1, 1
	for item, n in pairs(held or {}) do w.held[item] = n end
	w.PriceAll(5000)
	w.settings.routeGather = true
	if reverse then
		local list, back = w.RD.Build(202).recipes[MODULATOR].reagents, {}
		for i = #list, 1, -1 do back[#back + 1] = list[i] end
		w.RD.Build(202).recipes[MODULATOR].reagents = back
	end
	w.char.route = { [202] = { committed = { g = { steps = { { 65, to, MODULATOR } }, skill = 65 } } } }
	w.Route.Forget("test")
	local st = w.Route.Solve(202).steps[1]
	T.ok(st.spell == MODULATOR and st.from == 65 and st.to == to, "(the saved step is kept)")
	T.eq(st.crafts, to - 65, "(a point a craft: orange to 95)")
	return st.all
end
local function Bars(all, need, have, what)
	T.eq(all.need[COPPER_BAR], need, what .. ": bars needed")
	T.eq(all.have[COPPER_BAR], have, what .. ": bars held")
	local s = all.src[COPPER_BAR] or {}
	T.eq(s.bags or 0, have, what .. ": from the bags")
	T.eq((s.gather or 0) + (s.vendor or 0) + (s.ah or 0) + (s.none or 0), need - have, what .. ": the rest, once")
end

T.case("R2: Copper Modulator counts the bolts' bars and its own, either reagent order", function()
	for _, reverse in ipairs({ false, true }) do
		local what = reverse and "reversed" or "as the data has it"
		local all = Modulators(66, nil, reverse)
		T.eq(all.make and all.make[COPPER_BOLTS], 2, what .. ": 2 bolts made")
		Bars(all, 3, 0, what .. ", 1 craft")
		Bars(Modulators(70, nil, reverse), 15, 0, what .. ", 5 crafts")
		Bars(Modulators(66, { [COPPER_BOLTS] = 1, [COPPER_BAR] = 2 }, reverse), 2, 2, what .. ", 1 craft, 1 bolt and 2 bars held")
		Bars(Modulators(70, { [COPPER_BOLTS] = 3, [COPPER_BAR] = 4 }, reverse), 12, 4, what .. ", 5 crafts, 3 bolts and 4 bars held")
	end
end)

-- (Made-up: the maker makes 2 a craft from 3 RAW, gray; the step takes 1 PART and 1 RAW. RAW is gathered. S is orange
-- to 70 and gray from it, so its step ends there: one item is one step, and S would go on past the saved 60-70. NEXT,
-- with the same materials, is orange from there to 90: a second step for Route.Needs.)
T.case("R2: a gathered material shared with a part made two at a time; Route.Needs", function()
	local S, M, NEXT, PART, RAW = 9000021, 9000022, 9000023, 9201, 9101
	local function Shared(partFirst, held)
		local w = RW.World{ line = 129, skill = 60, max = 300 }
		local function Rec(yellow, green, grey, reagents) return { learn = 1, yellow = yellow, green = green, grey = grey, ups = 1,
			src = "trainer", step = true, reagents = reagents, npcs = {}, fee = 0 } end
		local function Mats() return partFirst and { { PART, 1 }, { RAW, 1 } } or { { RAW, 1 }, { PART, 1 } } end
		local g = { recipes = { [S] = Rec(70, 70, 70, Mats()), [NEXT] = Rec(90, 90, 90, Mats()),
			[M] = Rec(1, 2, 3, { { RAW, 3 } }) }, items = {}, prep = { [PART] = M }, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
		g.recipes[M].makes, g.recipes[M].yield = PART, 2
		w.RD.Build = function() return g end
		w.RD.Gather = function(item) return item == RAW and "cloth" or nil end
		w.price[RAW], w.price[PART] = 10, 1000
		for item, n in pairs(held or {}) do w.held[item] = n end
		w.settings.routeGather = true
		w.Know(S)
		w.Know(NEXT)
		w.Know(M)
		w.char.route = { [129] = { committed = { g = { steps = { { 60, 70, S } }, skill = 60 } } } }
		w.Route.Forget("test")
		return w, w.Route.Solve(129)
	end
	for _, partFirst in ipairs({ true, false }) do
		local what = partFirst and "part first" or "raw first"
		local w, plan = Shared(partFirst)
		local st = plan.steps[1]
		T.ok(st.spell == S and st.to == 70 and st.crafts == 10, what .. ": (10 crafts)")
		T.eq(st.all.make and st.all.make[PART], 10, what .. ": 10 parts made")
		T.eq(st.all.need[RAW], 25, what .. ": 5 runs of 3, and 10")
		T.eq(st.all.gather[RAW], 25, what .. ": all gathered")
		T.eq(st.all.cost, 250, what .. ": 25 at 10 copper, charged once")
		local want = 0
		for _, s in ipairs(plan.steps) do
			if s.spell then want = want + 3 * math.ceil(s.crafts / 2) + s.crafts end
		end
		T.eq(want, 75, what .. ": (25, and 10 runs of 3 and 20 for the second step's 20 crafts)")
		local e = w.Route.Needs(true)[RAW]
		T.eq(e and e.need, want, what .. ": Route.Needs, every step")
		st = select(2, Shared(partFirst, { [PART] = 3, [RAW] = 4 })).steps[1]
		T.eq(st.all.make and st.all.make[PART], 7, what .. ", 3 parts and 4 raw held: 7 parts made")
		T.eq(st.all.need[RAW], 22, what .. ", held: 4 runs of 3, and 10")
		T.eq(st.all.have[RAW], 4, what .. ", held: 4")
		T.eq(st.all.gather[RAW], 18, what .. ", held: 18 to gather")
		local src = st.all.src[RAW]
		T.ok(src and (src.bags or 0) == 4 and (src.gather or 0) == 18, what .. ", held: 4 from the bags, 18 gathered")
	end
end)

-- R3. Tubes a later step makes can't serve an earlier one. (4 Boomsticks: 4 tubes from 53 to 57, 4 Boomsticks to 61;
-- 3 of each to 59, as far from 60: the larger.)
local function EarlyTubes(k, what)
	local all = k.plan.steps[1].all
	T.eq(BuysOf(k, COPPER_TUBE), 0, what .. ": no tube bought")
	T.eq(all.make and all.make[COPPER_TUBE], 4, what .. ": the first step's 4 tubes made")
	T.eq(all.need[COPPER_BAR], 8, what .. ": their 8 bars")
	T.eq(all.need[FLUX], 4, what .. ": their 4 flux")
end

T.case("R3: a saved tube step after the Boomsticks: the first 4 tubes are made, not bought", function()
	local w, plan, k = SavedRoute({ { 53, 60, BOOMSTICK }, { 60, 75, TUBE } })
	local a, b = plan.steps[1], plan.steps[2]
	T.ok(a.spell == BOOMSTICK and a.to == 60 and a.crafts == 4, "(Boomsticks 53-60)")
	T.ok(b and b.spell == TUBE and b.from == 60, "(the tube step comes later)")
	EarlyTubes(k, "two saved steps")
	w.Route.Queue(202, 75)
	T.eq(Queued(w, TUBE), 4 + b.crafts + (b.makeMore and b.makeMore.crafts or 0), "queued: the 4 and the later step's own, its Make n More too")
	local first, boom
	for i, e in ipairs(w.Queue.List()) do
		if e.spell == TUBE and not first then first = i end
		if e.spell == BOOMSTICK and not boom then boom = i end
	end
	T.ok(first and boom and first < boom, "tubes ahead of the Boomsticks")
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube to buy")
end)

T.case("R3: only the Boomstick step saved, 53-60: does the solver put tubes after it?", function()
	local _, plan, k = SavedRoute({ { 53, 60, BOOMSTICK } })
	T.ok(plan.steps[1].spell == BOOMSTICK and plan.steps[1].to == 60, "(the saved step is kept)")
	local later = false
	for i, st in ipairs(plan.steps) do if i > 1 and st.spell == TUBE then later = true end end
	T.skip(("RECORD R3: later tube step %s | %s"):format(tostring(later), StepsText(plan)))
	if later then EarlyTubes(k, "solver's own tube step") end
end)

-- What Gather It Yourself buys steers by its gold (2026-12-19: Enchanting's route took the fewest
-- essences whatever they cost, 98 Greater Nether Essences at 1g 70s, where dust at 8s did as well).
local ESSENCE, GOLDEN_ROD, PEACEBLOOM = 11175, 11128, 2447
local function Enchanter(skill, essence)
	local w = RW.World{ line = 333, skill = skill, max = 300, gatherData = true,
		professions = { { 333, skill, 300 }, { 197, 75, 150 } } }
	w.price[ESSENCE] = essence
	w.PriceAll(800)
	w.settings.routeGather = true
	w.Route.Forget("test")
	return w
end
local function Essences(plan)
	local n = 0
	for _, st in ipairs(plan.steps) do n = n + (st.all and st.all.need[ESSENCE] or 0) end
	return n
end

T.case("Gather It Yourself: a dear essence the route would buy is steered around by its gold", function()
	local cheap, dear = Enchanter(225, 100), Enchanter(225, 170000)
	local some = Essences(cheap.Route.Solve(333))
	local few = Essences(dear.Route.Solve(333))
	T.ok(some > 0, "cheap: the route uses it (" .. some .. ")")
	T.ok(few < some / 4, ("dear: hardly any (%d, %d when cheap)"):format(few, some))
end)

T.case("Gather It Yourself: the kept route gives way once its essences cost far more", function()
	local w = Enchanter(225, 100)
	local before = Essences(w.Route.Solve(333))
	w.price[ESSENCE] = 170000
	w.Route.Forget("test")
	local plan = w.Route.Solve(333)
	T.ok(Essences(plan) < before / 4, ("switched (%d, was %d)"):format(Essences(plan), before))
	T.eq(plan.better, nil, "no cheaper route left to press Switch for")
end)

T.case("Gather It Yourself's weights: gold for what is bought, loots for what is gathered", function()
	local w = Enchanter(225, 17030)
	w.price[GOLDEN_ROD] = 5000
	w.Route.Solve(333)
	local ctx = w.Route.Kept(333).ctx
	local function Weight(item) return (ctx.price(item, ctx.guide.items[item])) end
	local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-9 end
	T.ok(Near(Weight(ESSENCE), 17030 / 2500), "17,030 copper: 6.812 loots, got " .. tostring(Weight(ESSENCE)))
	T.ok(Near(Weight(GOLDEN_ROD), 2), "a rod no one here makes: its gold too, got " .. tostring(Weight(GOLDEN_ROD)))
	w.grade[ESSENCE] = "old"
	T.eq(Weight(ESSENCE), 1, "a price too old: the flat weight")
	w.price[ESSENCE], w.grade[ESSENCE] = nil, nil
	T.eq(Weight(ESSENCE), 1, "no price: the flat weight, never cheaper than a priced one for it")
	-- A herb the character picks stays at its loots, whatever it sells for.
	local h = RW.World{ line = 171, skill = 1, max = 300, gatherData = true,
		professions = { { 171, 1, 300 }, { 182, 300, 300 } } }
	h.PriceAll(90000)
	h.settings.routeGather = true
	h.Route.Solve(171)
	local hc = h.Route.Kept(171).ctx
	T.eq((hc.price(PEACEBLOOM, hc.guide.items[PEACEBLOOM])), (h.RD.SteerWeight(PEACEBLOOM)), "gathered: its loots")
end)

-- (Audit 2026-12-19: the bought fish took the Fishing Route's loots a unit for its copper, so a dear one
-- weighed 0.1, as a vendor's salt.)
T.case("Gather It Yourself, Fishing Route: a fish over the skill, Buy Instead, steers by its gold", function()
	local COOKING, FISHING = 185, 356
	local w = RW.World{ line = COOKING, skill = 1, max = 300, gatherData = true,
		professions = { { COOKING, 1, 300 }, { FISHING, 1, 300 } } }
	w.PriceAll(25000)
	w.settings.routeGather = true
	w.Route.SetFishingRoute(true)
	w.Route.Solve(COOKING)
	local ctx = w.Route.Kept(COOKING).ctx
	T.eq(ctx.fishing, true, "the plan fishes")
	local fish, caught
	for item, info in pairs(ctx.guide.items) do
		if w.RD.Gather(item) == "fish" and not info.unlimited and not info.stock and not info.craftedBy then
			local a = w.ns.Can.Get(ctx.guide, item, ctx.skills, true, true)
			if a.ok then caught = caught or item elseif a.why == "rank" then fish = fish or item end
		end
	end
	T.ok(fish, "a fish over Fishing 1")
	w.char.buyInstead = { [fish] = true }
	w.Route.Forget("buyInstead")
	w.Route.Solve(COOKING)
	ctx = w.Route.Kept(COOKING).ctx
	T.eq((ctx.price(fish, ctx.guide.items[fish])), 10, "25,000 copper: 10 loots")
	if caught then T.eq((ctx.price(caught, ctx.guide.items[caught])), w.RD.SteerWeight(caught) or 1, "one it catches: its loots") end
end)

return T.done()
