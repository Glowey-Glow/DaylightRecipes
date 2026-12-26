-- R5, option B: in Buy mode a made part (a bolt, a tube, a cured hide) is ranked as the plan shows it. The plan
-- makes more of one only on an earlier step that makes it (Make n More) and lists the rest to buy; the solver
-- ranked the rest at what making it would cost, so 237 hides were ranked at 150 each and listed at 400, and a
-- maker no step uses could be taught. With no price to buy at, as before. Gather It Yourself is as it was, and so
-- is the solver asked without opts.partsPaid.
-- FROM THE DATA: the Leatherworking, Tailoring and Engineering guides; the rest is made up; prices are the test's own.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local LEATHER, TAILORING, ENGINEERING = 165, 197, 202

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
-- Solves w's line and keeps the solver's own sums (`w.ranked(steps)`: cost, parts bought).
local function Solve(w)
	local real, total = w.Solver.Plan, nil
	w.Solver.Plan = function(...)
		local steps, cost = real(...)
		total = total or steps.total
		return steps, cost
	end
	w.Route.Forget("test")
	local plan = w.Route.Solve(w.line)
	w.Solver.Plan = real
	w.ranked = total
	return plan
end
local function StepOf(plan, spell)
	for _, st in ipairs(plan.steps) do if st.spell == spell then return st end end
end
local function Text(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do if st.spell then out[#out + 1] = st.spell .. ":" .. st.from .. "-" .. st.to end end
	return table.concat(out, " ")
end
-- Makers the plan has taught that no step crafts (nor a step's "or" row or tool).
local function TaughtForNone(plan)
	local used, out = {}, {}
	for _, st in ipairs(plan.steps) do
		if st.spell then used[st.spell] = true end
		for _, id in ipairs(st.ors or {}) do used[id] = true end
		for _, need in ipairs(st.tools or {}) do if need.spell then used[need.spell] = true end end
	end
	for _, stop in ipairs(plan.visits) do
		for _, id in ipairs(stop.spells) do if not used[id] then out[#out + 1] = id end end
	end
	return table.concat(out, " ")
end
-- What the queue's crafts take, `item` only.
local function Shopping(w, item)
	w.Route.Queue(w.line, 300)
	local n = w.Queue.Needs()[item]
	return type(n) == "table" and (n.need or n.n or n[1]) or n or 0
end

-- The tunic route: saved with hides at 1 copper, restored with them at 400 (made: 150, the player knows how, gray).
local TUNIC, HIDE, CURED = 3761, 3816, 4231
local function Tunic(price, save)
	local w = RW.World{ line = LEATHER, skill = 60, max = 75, known = { TUNIC, HIDE } }
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	for item, p in pairs({ [CURED] = price, [783] = 100, [4289] = 50, [2318] = 1, [2320] = 1 }) do w.price[item] = p end
	w.PriceAll(1000)
	return w, Solve(w)
end
T.case("237 cured hides are ranked as they are listed, to buy", function()
	local a = Tunic(1)
	local w, plan = Tunic(400, a.char)
	local st = StepOf(plan, TUNIC)
	T.eq(st and st.all.need[CURED], 237, "the hides the plan lists")
	T.eq(st and st.all.src[CURED].ah, 237, "all of them to buy")
	local rest = {}
	for _, s in ipairs(plan.steps) do if s.spell and s ~= st then rest[#rest + 1] = s end end
	local charged = (w.ranked(plan.steps)) - (w.ranked(rest))
	T.ok(math.abs(charged - st.all.cost) < st.all.cost * 0.01, ("ranked %d, listed %d"):format(charged, st.all.cost))
	T.eq(plan.bought[CURED], true, "the solve says it buys them")
	T.eq(Shopping(w, CURED), 237, "the queue needs as many")
	T.eq(plan.total.toBuy, plan.total.cost, "nothing owned: all of it still to buy")
end)

-- Bolt of Linen Cloth at 88 bought, 80 made (two Linen Cloth at 40); no step makes one.
local BELT, BOLT, LINEN, BOLT_SPELL = 8776, 2996, 2589, 2963
T.case("Linen Belt 40-55: 16 bolts bought, ranked at their price", function()
	local w = RW.World{ line = TAILORING, skill = 40, max = 75, known = { BELT, BOLT_SPELL } }
	for _, r in pairs(w.ns.Recipes) do
		for i = 1, #r[3], 2 do
			local v = w.Calc.Vendor(r[3][i])
			w.price[r[3][i]] = v and v > 0 and v or 300
		end
	end
	for item, p in pairs({ [2592] = 10, [2997] = 33, [LINEN] = 40, [BOLT] = 88, [2320] = 0 }) do w.price[item] = p end
	Solve(w)
	local cost, bought = w.ranked({ { spell = BELT, from = 40, to = 55 } })
	local none = w.ranked({})
	local crafts = w.Guide.CraftsRaw(w.Route.Kept(TAILORING).ctx.guide.recipes[BELT], 40, 55)
	T.ok(math.abs(cost - none - crafts * 88) < 1, ("ranked %.1f, %.2f belts with a bolt at 88"):format(cost - none, crafts))
	T.eq(bought[BOLT], true, "the bolts bought")
end)

T.case("Engineering, parts dear: no maker taught that no step uses", function()
	local w = RW.World{ line = ENGINEERING, skill = 1, max = 75, side = "A", level = 60 }
	local prep = w.RD.Build(ENGINEERING).prep
	for _, r in pairs(w.ns.Recipes) do
		for i = 1, #r[3], 2 do
			local item = r[3][i]
			w.price[item] = prep[item] and 9000 or 20 + (item * 7919) % 2000
		end
	end
	T.eq(TaughtForNone(Solve(w)), "", "taught for nothing")
end)

-- A made-up Leatherworking from 1. Recipes by name; the parts are made by MAKER (learned from o.learn).
local EARLY, MAKER, LATE, OTHER, INNER = 9000101, 9000102, 9000103, 9000104, 9000105
local M_EARLY, PART, RAW, M_LATE, M_OTHER, SUB, SUBRAW = 9201, 9900202, 9203, 9204, 9205, 9900206, 9207
local function Rec(from, to, ...)
	return { learn = from, yellow = to, green = to, grey = to, ups = 1, src = "trainer", step = true, reagents = { ... }, npcs = {}, fee = 0 }
end
local PRICES = { [M_EARLY] = 10, [PART] = 12, [RAW] = 10, [M_LATE] = 1, [M_OTHER] = 5000, [SUB] = 30, [SUBRAW] = 1 }
local function Made(change, o, save)
	o = o or {}
	local w = RW.World{ line = LEATHER, skill = o.skill or 1, max = 75, gatherData = o.gather }
	local g = { recipes = {}, items = {}, prep = { [PART] = MAKER }, craftOnly = {}, ranks = {}, npcs = {}, side = "A", line = LEATHER }
	change(g.recipes, g)
	if g.recipes[MAKER] then g.recipes[MAKER].makes = PART end
	w.RD.Build = function() return g end
	w.settings.routeGather = o.gather == true
	for item, p in pairs(PRICES) do w.price[item] = p end
	for item, p in pairs(o.price or {}) do w.price[item] = p or nil end
	for item, n in pairs(o.held or {}) do w.held[item] = n end
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	return w, Solve(w)
end
-- EARLY 1-6 takes the part before MAKER opens at 6 (OTHER gives those points too, dearer); MAKER 6-10 makes 4;
-- LATE 10-30 takes 20.
local function Around(r)
	r[EARLY] = Rec(1, 6, { PART, 1 })
	r[OTHER] = Rec(1, 6, { M_OTHER, 1 })
	r[MAKER] = Rec(6, 10, { RAW, 1 })
	r[LATE] = Rec(10, 30, { PART, 1 }, { M_LATE, 1 })
end
T.case("a part bought before its maker's step and made after it: each step as the plan has it", function()
	local w, plan = Made(Around)
	T.eq(Text(plan), EARLY .. ":1-6 " .. MAKER .. ":6-10 " .. LATE .. ":10-30", "the route")
	T.eq(StepOf(plan, EARLY).all.cost, 60, "5 bought at 12")
	local mm = StepOf(plan, MAKER).makeMore
	T.eq(mm and mm.crafts, 16, "Make 16 More at the maker's step")
	T.eq(StepOf(plan, LATE).all.need[PART], nil, "none bought for the last step")
	T.eq(plan.total.cost, 60 + 200 + 20, "in all")
	T.ok(math.abs((w.ranked(plan.steps)) - plan.total.cost) < 0.01, "ranked the same: " .. (w.ranked(plan.steps)))
end)
T.case("owned parts are used before any is bought or made", function()
	local w, plan = Made(Around, { held = { [PART] = 9 } })
	T.eq(StepOf(plan, EARLY).all.toBuy, 0, "the first step's from the bags")
	local mm = StepOf(plan, MAKER).makeMore
	T.eq(mm and mm.crafts, 12, "Make 12 More: 4 made and 4 owned left")
	T.eq(plan.total.toBuy, 16 * 10 + 20, "still to buy")
	T.ok(math.abs((w.ranked(plan.steps)) - plan.total.toBuy) < 0.01, "ranked the same: " .. (w.ranked(plan.steps)))
end)
T.case("control: a part an earlier step makes keeps its credit, and is bought when that costs less", function()
	local w, plan = Made(Around, { price = { [PART] = 9 } })
	T.eq(StepOf(plan, MAKER).makeMore, nil, "no Make n More at 9 against 10")
	T.eq(plan.bought[PART], true, "bought")
	T.ok(math.abs((w.ranked(plan.steps)) - plan.total.cost) < 0.01, "ranked the same")
end)

-- LATE on the part, or OTHER at its own price. MAKER gives no points past 1: no step makes the part.
local function Choice(r)
	r[MAKER] = Rec(1, 1, { RAW, 1 })
	r[LATE] = Rec(1, 21, { PART, 1 }, { M_LATE, 1 })
	r[OTHER] = Rec(1, 21, { M_OTHER, 1 })
end
-- EARLY 1-6, the step under way, so MAKER (points to 3 only) is no step; then LATE or OTHER 6-26. Saved with the part at
-- 1 copper, restored with it dear and OTHER as given: EARLY's 5 at 10, then 20 crafts. The part could be made at 10.
local function UnderWay(price, other)
	local function Two(r)
		r[EARLY] = Rec(1, 6, { M_EARLY, 1 })
		r[MAKER] = Rec(1, 3, { RAW, 1 })
		r[LATE] = Rec(6, 26, { PART, 1 }, { M_LATE, 1 })
		r[OTHER] = Rec(6, 26, { M_OTHER, 1 })
	end
	local a = Made(Two, { price = { [M_EARLY] = 5, [PART] = 1 } })
	T.eq(Text(a.Route.Kept(LEATHER).plan), EARLY .. ":1-6 " .. LATE .. ":6-26", "saved on the part")
	return Made(Two, { price = { [PART] = price, [M_OTHER] = other } }, a.char)
end
T.case("restored with the part dear: the route that costs less to buy takes its place", function()
	local w, plan = UnderWay(400, 100)
	T.eq(Text(plan), EARLY .. ":1-6 " .. OTHER .. ":6-26", "100 a craft against 401")
	T.eq(plan.total.cost, 50 + 2000, "in all")
	T.ok(math.abs((w.ranked(plan.steps)) - 2050) < 0.01, "ranked the same")
	T.eq(TaughtForNone(plan), "", "nothing taught for it")
end)
T.case("restored, under 10% dearer: kept, the saving offered is the one Switch gives", function()
	local w, plan = UnderWay(100, 95)
	T.eq(Text(plan), EARLY .. ":1-6 " .. LATE .. ":6-26", "kept")
	T.eq(plan.total.cost, 50 + 2020, "its parts at their price")
	T.ok(math.abs((w.ranked(plan.steps)) - 2070) < 0.01, "ranked the same")
	T.eq(plan.better and plan.better.saves, 120, "the saving")
	T.ok(w.Route.Switch(LEATHER), "switched")
	local after = w.Route.Solve(LEATHER)
	T.eq(Text(after), EARLY .. ":1-6 " .. OTHER .. ":6-26", "the other route")
	T.eq(after.total.cost, 2070 - 120, "costs that much less")
end)
-- The part's maker takes another part: extra crafts of the outer one buy the inner one.
T.case("a part inside a part: bought for the extra crafts, as listed", function()
	local w, plan = Made(function(r, g)
		Around(r)
		r[MAKER].reagents = { { SUB, 1 } }
		r[INNER] = Rec(1, 1, { SUBRAW, 1 })
		r[INNER].makes, g.prep[SUB] = SUB, INNER
	end, { price = { [PART] = 100 } })
	T.eq(StepOf(plan, MAKER).makeMore and StepOf(plan, MAKER).makeMore.crafts, 16, "Make 16 More")
	T.eq(StepOf(plan, MAKER).all.need[SUB], 20, "20 of the inner part to buy")
	T.ok(math.abs((w.ranked(plan.steps)) - plan.total.cost) < 0.01, ("ranked %s, listed %s"):format(w.ranked(plan.steps), plan.total.cost))
	T.eq(TaughtForNone(plan), "", "its maker not taught")
end)

-- The search at the prices paid goes on from the route found without them, so it never ends at a dearer one. Asked
-- without opts.partsPaid first: 9999 copper dearer here when the prices paid were searched from the start.
T.case("Leatherworking and Engineering, parts dear: never dearer than the route ranked the old way", function()
	for _, c in ipairs({ { LEATHER, 60 }, { ENGINEERING, 60 }, { ENGINEERING, 140 } }) do
		local function Dear(old)
			local w = RW.World{ line = c[1], skill = c[2], max = c[2] == 140 and 150 or 75, side = "A", level = 60 }
			local prep = w.RD.Build(c[1]).prep
			for _, r in pairs(w.ns.Recipes) do
				for i = 1, #r[3], 2 do
					local item = r[3][i]
					if r[1] == c[1] then w.price[item] = prep[item] and 9000 or 20 + (item * 7919) % 2000 end
				end
			end
			local real = w.Solver.Plan
			if old then w.Solver.Plan = function(g, s, l, p, a, f, h, o) o.partsPaid = nil return real(g, s, l, p, a, f, h, o) end end
			local t = Solve(w).total
			return t.cost + t.training + t.patterns
		end
		local was, now = Dear(true), Dear()
		if c[1] == LEATHER then T.eq(now, was, "Leatherworking: no part ranked wrong, the same route")
		else T.ok(now < was * 0.99, ("Engineering from %d: %d, was %d"):format(c[2], now, was)) end
	end
end)


T.case("Gather It Yourself: the part still made, whatever its price", function()
	local _, plan = Made(Choice, { gather = true, price = { [PART] = 400, [M_OTHER] = 2500000 } })
	local st = StepOf(plan, LATE)
	T.ok(st and st.all.make and st.all.make[PART] == 20, "20 still to make")
	T.eq(plan.bought[PART], nil, "none bought")
end)
-- (The solver itself, the made-up recipes: every maker can be had. o: partsPaid, and prices over the usual.)
local function Ask(partsPaid, price)
	local w = RW.World{ line = LEATHER, skill = 1, max = 75 }
	local g = { recipes = {}, items = {}, prep = { [PART] = MAKER }, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
	Choice(g.recipes)
	g.recipes[MAKER].makes = PART
	local p = { [PART] = price, [M_OTHER] = 100, [RAW] = 10, [M_LATE] = 1 }
	return (w.Solver.Plan(g, 1, {}, function(item) return p[item] end, function() return true end, {}, {},
		{ fillGaps = true, fees = true, partsPaid = partsPaid }))
end
T.case("a part with no price to buy at: ranked at what making it costs, as before", function()
	for _, paid in ipairs({ true, false }) do
		local steps = Ask(paid, nil)
		T.eq(steps[1].spell, LATE, "11 a craft made against 100")
		T.ok(math.abs((steps.total(steps)) - 20 * 11) < 0.01, "ranked " .. (steps.total(steps)))
		T.eq(steps.bought[PART], nil, "not said to be bought")
	end
end)
-- EARLY buys 5 parts at 5000; MAKER makes 4 and 16 more, each from a SUB (3000 bought, 1 made, no step makes it); LATE.
T.case("a part inside the extra ones is ranked at its price too", function()
	local w = RW.World{ line = LEATHER, skill = 1, max = 75 }
	local g = { recipes = {}, items = {}, prep = { [PART] = MAKER, [SUB] = INNER }, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
	Around(g.recipes)
	g.recipes[MAKER].makes, g.recipes[MAKER].reagents = PART, { { SUB, 1 } }
	g.recipes[INNER] = Rec(1, 1, { SUBRAW, 1 })
	g.recipes[INNER].makes = SUB
	local p = { [PART] = 5000, [SUB] = 3000, [SUBRAW] = 1, [M_LATE] = 1, [M_OTHER] = 9000 }
	local steps = w.Solver.Plan(g, 1, {}, function(item) return p[item] end, function() return true end, {}, {},
		{ fillGaps = true, fees = true, partsPaid = true })
	T.eq(Text({ steps = steps }), EARLY .. ":1-6 " .. MAKER .. ":6-10 " .. LATE .. ":10-30", "the route")
	T.ok(math.abs((steps.total(steps)) - (5 * 5000 + 20 * 3000 + 20)) < 0.01, "ranked " .. (steps.total(steps)) .. ", wanted 85020")
	T.eq(steps.bought[SUB], true, "the inner part bought")
end)
T.case("the solver asked without opts.partsPaid: the cheaper of making and buying, as before", function()
	local steps = Ask(nil, 400)
	T.eq(steps[1].spell, LATE, "made at 11")
	T.eq(steps.bought[PART], nil, "not bought")
	T.eq(Ask(true, 400)[1].spell, OTHER, "with it: 100 against 401")
end)

return T.done()
