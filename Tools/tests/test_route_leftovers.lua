-- Buy mode: the extra parts a step makes (Make n More) take the parts inside them from what earlier steps leave over, before
-- any is bought, and the route is costed that way (RouteSolver's W.Cost, opts.partsPaid).
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local ENGINEERING = 202
-- SUB (raw 1, 3000 to buy) goes in PART, PART in LATE. (Made-up recipes, orange throughout: a craft a point.)
local INNER, MAKER, LATE, MID = 9000201, 9000202, 9000203, 9000204
local SUB, PART, RAW = 9000301, 9000302, 9000303
local function Rec(makes, ...) return { learn = 1, yellow = 300, green = 300, grey = 300, ups = 1, yield = 1, src = "trainer", step = true, npcs = {}, fee = 0, reagents = { ... }, makes = makes } end
-- What `list` costs, each { spell, from, to }; its bought parts. `part`: what PART costs to buy.
local function Cost(part, ...)
	local w = RW.World{ line = ENGINEERING, skill = 1, max = 75 }
	local g = { recipes = { [INNER] = Rec(SUB, { RAW, 1 }), [MAKER] = Rec(PART, { SUB, 1 }), [LATE] = Rec(nil, { PART, 1 }), [MID] = Rec(nil, { SUB, 1 }) },
		items = {}, prep = { [SUB] = INNER, [PART] = MAKER }, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
	local p = { [RAW] = 1, [SUB] = 3000, [PART] = part }
	local steps = w.Solver.Plan(g, 1, {}, function(item) return p[item] end, function() return true end, {}, {},
		{ fillGaps = true, fees = true, partsPaid = true })
	local list = {}
	for i, s in ipairs({ ... }) do list[i] = { spell = s[1], from = s[2], to = s[3] } end
	return steps.total(list)
end
local function Near(got, want, what) T.ok(math.abs(got - want) < 0.01, ("%s: ranked %.2f, wanted %d"):format(what, got, want)) end

-- 10 SUB made, 4 used by MAKER's step: 6 left. LATE is 16 PART short.
T.case("the extra parts take what is left over first, the rest is bought", function()
	local cost, bought = Cost(5000, { INNER, 1, 11 }, { MAKER, 11, 15 }, { LATE, 15, 35 })
	Near(cost, 10 + (16 - 6) * 3000, "16 more, 10 SUB to buy")
	T.ok(not bought[PART], "PART made")
end)
T.case("made where only the leftovers make it the cheaper", function()
	local cost, bought = Cost(2500, { INNER, 1, 11 }, { MAKER, 11, 15 }, { LATE, 15, 35 })
	Near(cost, 10 + 10 * 3000, "30000 to make, 40000 to buy")
	T.ok(not bought[PART], "PART made")
end)
T.case("control: the leftovers are used once", function()
	Near((Cost(2500, { INNER, 1, 11 }, { MAKER, 11, 15 }, { MID, 15, 21 }, { LATE, 21, 41 })), 10 + 16 * 2500, "MID took the 6: PART bought")
	Near((Cost(5000, { INNER, 1, 11 }, { MAKER, 11, 15 }, { LATE, 15, 25 }, { MID, 25, 26 }, { LATE, 26, 27 })), 10 + 3000 + 3000,
		"6 for LATE's 6, MID's and the last one bought")
end)
T.case("control: what is made after the maker's step is not there for it", function()
	local cost, bought = Cost(2500, { MAKER, 1, 5 }, { INNER, 5, 25 }, { LATE, 25, 45 })
	Near(cost, 4 * 3000 + 20 + 16 * 2500, "PART bought")
	T.eq(bought[PART], true, "said bought")
end)

-- Engineering 1-300, Plan From Bags, prices by a fixed series. Step 3973 leaves 198 of item 4404; 1266914 makes 260801 (5335 to buy)
-- from one of it (3284) and one 249428 (2497).
local function Rand(seed) local x = seed * 7919 + 17 return function() x = (x * 16807) % 2147483647 return x / 2147483647 end end
T.case("Engineering 1-300: Make 9 More from the leftovers, none bought, page and queue alike", function()
	local w = RW.World{ line = ENGINEERING, skill = 1, max = 300, level = 60, gatherData = true, side = "A", professions = { { ENGINEERING, 1, 300 }, { 186, 75, 300 } } }
	w.settings.routeGather, w.settings.routeOwned = false, true
	w.PriceAll(1000)
	local main, ids = {}, {}
	for i in pairs(w.price) do main[#main + 1] = i end
	table.sort(main)
	for _, data in pairs(w.ns.Recipes) do for i = 1, #data[3], 2 do w.price[data[3][i]] = 1 end end
	for i in pairs(w.price) do ids[#ids + 1] = i end
	table.sort(ids)
	for i in pairs(w.price) do w.price[i] = nil end
	local r, h = Rand(1), Rand(10)
	for _, i in ipairs(ids) do w.price[i] = math.max(1, math.floor(100 * 10 ^ (3 * r()))) end
	for _, i in ipairs(main) do if h() < 0.25 then w.held[i] = 1 + math.floor(60 * h()) end end
	w.Route.Forget("test")
	local plan = w.Route.Solve(ENGINEERING)
	local more, need = nil, 0
	for _, st in ipairs(plan.steps) do
		if st.spell == 1266914 then more = st.makeMore and st.makeMore.crafts end
		need = need + (st.all and st.all.need[260801] or 0)
	end
	T.eq(more, 9, "Make 9 More")
	T.eq(need, 0, "260801 to buy")
	-- (2779815 before batch 20261220-222224-812760: the route paid Polestar's 8000 copper for Pattern: Darkmoon Card
	-- 22729, which Gelvas Grimegate sells for 40 Darkmoon Prize Ticket (DDS-07's row; director decision 2: the text
	-- wins). The same steps; that pattern named in its currency, never in gold.)
	local dmc
	for _, st in ipairs(plan.steps) do if st.learn and st.learn.item == 22729 then dmc = st.learn end end
	T.ok(dmc and dmc.fee == nil and dmc.words == "40 Darkmoon Prize Ticket", "22729: 40 Darkmoon Prize Ticket, no gold fee")
	T.eq(plan.total.cost + plan.total.training + plan.total.patterns, 2779815 - 8000, "in all")
	w.Queue.Clear()
	w.Route.Queue(ENGINEERING, 300)
	T.eq(w.Queue.Needs()[260801] or 0, 0, "nor by the queue")
end)
T.case("a step in parts whose last ends past gray keeps its counts", function()
	local w = RW.World{ line = ENGINEERING, skill = 1, max = 75 }
	local r = Rec(nil, { RAW, 1 })
	r.yellow, r.green, r.grey = 10, 15, 20
	local steps = { { spell = LATE, from = 5, to = 12, crafts = 8 }, { spell = LATE, from = 12, to = 25, crafts = math.huge } }
	w.Solver.MadeFirst({ recipes = { [LATE] = r }, prep = {} }, steps, {}, {})
	T.eq(steps[1].crafts, 8, "the first part")
	T.eq(steps[2].crafts, math.huge, "the part past gray")
end)
return T.done()
