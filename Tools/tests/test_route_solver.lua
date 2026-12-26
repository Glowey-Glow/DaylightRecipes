-- The route's solver (RouteSolver.lua, ported from Professionally Lost's Engine/Solver.lua) on small
-- made-up professions, and on the real data through Route.Solve: the cheapest recipe a point,
-- recipes handed over at their color tiers, no short runs, and a Gather It Yourself steer weight
-- never in an amount the page shows.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local w = RW.World{ line = 129, skill = 1, max = 300 }
local Solver, Guide = w.Solver, w.Guide

local function R(t)
	t.reagents = t.reagents or { { t.item or 1, 1 } }
	t.ups, t.src, t.step = t.ups or 1, t.src or "trainer", true
	t.green = t.green or math.floor((t.yellow + t.grey) / 2)
	return t
end
local function Guide1(recipes, items)
	return { recipes = recipes, items = items or {}, prep = {}, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
end
local function Solve(g, skill, prices, learned)
	local function price(item) return prices[item] end
	local function allow() return true end
	return Solver.Plan(g, skill, learned or {}, price, allow, {}, {}, { fillGaps = true })
end
local function Named(steps)
	local out = {}
	for _, st in ipairs(steps) do out[#out + 1] = tostring(st.spell) .. ":" .. st.from .. "-" .. st.to end
	return table.concat(out, " ")
end

T.case("each point: the cheapest recipe a point there", function()
	-- A: cheap, orange to 20, gray at 40. B: dearer, orange to 50, gray at 80.
	local g = Guide1({ [1] = R{ learn = 1, yellow = 20, grey = 40, item = 101 },
		[2] = R{ learn = 1, yellow = 50, grey = 80, item = 102 } })
	local steps = Solve(g, 1, { [101] = 10, [102] = 100 })
	T.ok(#steps >= 2, "two recipes: " .. Named(steps))
	T.eq(steps[1].spell, 1, "the cheap recipe first")
	T.eq(steps[#steps].spell, 2, "the dear one once the cheap one fades")
	T.eq(steps[#steps].to, 80, "to the last point a recipe gives")
	for i = 2, #steps do T.eq(steps[i].from, steps[i - 1].to, "no hole between steps " .. i) end
end)

T.case("tiers: a recipe is handed over before it turns gray", function()
	local g = Guide1({ [1] = R{ learn = 1, yellow = 20, grey = 40, item = 101 },
		[2] = R{ learn = 30, yellow = 60, grey = 90, item = 102 } })
	local steps = Solve(g, 1, { [101] = 10, [102] = 50 })
	for _, st in ipairs(steps) do
		local r = g.recipes[st.spell]
		if r then
			T.ok(st.to <= r.grey, st.spell .. " ends by its gray (" .. st.to .. ")")
			T.ok(st.from >= r.learn, st.spell .. " starts at or after it is learned (" .. st.from .. ")")
		end
	end
end)

T.case("no tiny runs: no step under three crafts in the middle of the route", function()
	local plan = w.Route.Solve(129)
	T.ok(plan and #plan.steps > 3, "a First Aid route on the real data")
	for i, st in ipairs(plan.steps) do
		if i < #plan.steps and not st.gap then
			T.ok(st.crafts >= Solver.MIN_RUN or st.to - st.from >= Solver.MIN_RUN,
				"step " .. i .. " (" .. tostring(st.spell) .. " " .. st.from .. "-" .. st.to .. ", " .. st.crafts .. " crafts)")
		end
		T.ok(st.crafts == math.floor(st.crafts), "whole crafts")
	end
end)

T.case("Gather It Yourself: the steer weight is never an amount shown", function()
	w.PriceAll(10)
	w.settings.routeGather = true
	w.ns.Route.Forget("test")
	local plan = w.Route.Solve(129)
	T.eq(plan.mode, "gather", "gather mode")
	for _, st in ipairs(plan.steps) do
		if st.perCraft then
			local want = 0
			for _, m in ipairs(st.perCraft.mats) do
				if not m[3] then want = want + (w.price[m[1]] or 0) * m[2] end
			end
			T.eq(st.perCraft.cost, want, "per craft: Calc's price only (" .. tostring(st.spell) .. ")")
			T.ok(st.perCraft.cost == math.floor(st.perCraft.cost), "whole copper")
		end
	end
	w.settings.routeGather = false
end)

T.case("crafts round up once a step, never point by point", function()
	local r = R{ learn = 1, yellow = 10, grey = 30, item = 1 }
	local raw = Guide.CraftsRaw(r, 10, 30)
	T.eq(Guide.Crafts(r, 10, 30), math.ceil(raw - 1e-9), "ceil of the sum")
	local perPoint = 0
	for s = 10, 29 do perPoint = perPoint + math.ceil(1 / Guide.Chance(r, s)) end
	T.ok(Guide.Crafts(r, 10, 30) < perPoint, "fewer than rounding each point")
end)

-- Returns to a recipe (A-B-A, owner decision 2026-12-08): A, a recipe that unlocks part way and is a
-- little cheaper for a few points, then A again. Its points can't move to the front (not learned
-- yet) nor the back (gray by then), so before 2026-12-08 the route kept A-C-A. Now A carries the
-- whole span when that costs at most Solver.ABA_SLACK more; a big saving still keeps C.
local function Returns(steps)
	local seq, seen, n = {}, {}, 0
	for _, st in ipairs(steps) do
		if st.spell and seq[#seq] ~= st.spell then seq[#seq + 1] = st.spell end
	end
	for _, id in ipairs(seq) do
		if seen[id] then n = n + 1 end
		seen[id] = true
	end
	return n, table.concat(seq, " ")
end
local function ACA(cCost)
	-- A: orange to 40, gray at 70 (10 a craft). C: learned at 20, yellow 24, gray at 30.
	local g = Guide1({ [1] = R{ learn = 1, yellow = 40, grey = 70, item = 101 },
		[3] = R{ learn = 20, yellow = 24, grey = 30, item = 103 } })
	return g, Solve(g, 1, { [101] = 10, [103] = cCost })
end

T.case("A-B-A: a return worth little is merged; the route crafts A straight through", function()
	local _, steps = ACA(9)
	local n, seq = Returns(steps)
	T.eq(n, 0, "no return to a recipe: " .. seq)
	T.ok(not seq:find("3", 1, true), "C (one copper cheaper a craft, for a few points) is left out: " .. seq)
	-- (What it costs: A's 10 a point where C's 9 would do, over C's few points: within the slack.)
	local merged = 0
	for _, st in ipairs(steps) do if st.spell then merged = merged + st.cost end end
	-- (The trip rule off too: C is a trainer recipe, and leaving it out saves a trip: TRAINER TRIPS.)
	local was, trips = Solver.ABA_SLACK, Solver.TRIPS
	Solver.ABA_SLACK, Solver.TRIPS = 1, false
	local _, steps2 = ACA(9)
	Solver.ABA_SLACK, Solver.TRIPS = was, trips
	local n2, seq2 = Returns(steps2)
	T.eq(n2, 1, "with no slack the split order stays (A-C-A): " .. seq2)
	local split = 0
	for _, st in ipairs(steps2) do if st.spell then split = split + st.cost end end
	T.ok(merged <= split * Solver.ABA_SLACK,
		("merged %d against split %d: no more than %d%% dearer"):format(merged, split, (Solver.ABA_SLACK - 1) * 100 + 0.5))
end)

T.case("A-B-A: a big saving keeps the switch", function()
	local _, steps = ACA(1)
	local n, seq = Returns(steps)
	T.eq(n, 1, "C at a tenth of A's cost: A-C-A kept: " .. seq .. " " .. Named(steps))
end)

T.case("A-B-A-B on the real data: Blacksmithing's thorium axes, one run each", function()
	-- Blacksmithing 1-300 with no material priced (each a steer stand-in): before 2026-12-08 the
	-- route went Ornate Thorium Handaxe, Huge Thorium Battleaxe, Handaxe, Battleaxe (264-300; the
	-- old rule refused the merge for turning a point green, though merging cost less).
	local bw = RW.World{ line = 164, skill = 1, max = 300 }
	local plan = bw.Route.Solve(164)
	T.ok(plan and #plan.steps > 10, "a Blacksmithing route on the real data")
	local n, seq = Returns(plan.steps)
	T.ok(not seq:find("16969 16971 16969", 1, true) and not seq:find("16971 16969 16971", 1, true),
		"no Handaxe-Battleaxe-Handaxe: " .. seq)
	-- (What still comes back has a maker of a made material between: Heavy Grinding Stone, sized
	-- to what later steps use, keeps its place.)
	local runs = {}
	for _, st in ipairs(plan.steps) do
		if st.spell and runs[#runs] ~= st.spell then runs[#runs + 1] = st.spell end
	end
	local first = {}
	for i, id in ipairs(runs) do
		if first[id] then
			local maker = false
			for k = first[id] + 1, i - 1 do
				local data = bw.ns.Recipes[runs[k]]
				local makes = data and data[4] and data[4][1]
				for _, d in pairs(bw.ns.Recipes) do
					if d[1] == 164 and d[3] then
						for j = 1, #d[3], 2 do if d[3][j] == makes then maker = true end end
					end
				end
			end
			T.ok(maker, "the return to " .. id .. " has a maker of a material between")
		end
		first[id] = first[id] or i
	end
	T.ok(n <= 1, "at most that one return: " .. n)
end)

-- ONE ITEM, ONE STEP (owner, 2026-12-21): RoutePlan locks steps (opts.fixed) and passes their borders (opts.cuts).
T.case("a locked part of a recipe's stretch: one step, one count", function()
	local g = Guide1({ [1] = R{ learn = 1, yellow = 20, grey = 40, item = 101 }, [2] = R{ learn = 1, yellow = 20, grey = 40, item = 102 } })
	-- `spell` locked from `from` to `to`; recipe 1 is a tenth of recipe 2's price.
	local function Locked(spell, from, to)
		local fixed = {}
		for s = from, to - 1 do fixed[s] = spell end
		local prices = { [101] = 10, [102] = 100 }
		return Solver.Plan(g, 1, {}, function(item) return prices[item] end, function() return true end, {}, {},
			{ fillGaps = true, fixed = fixed, cuts = { [from] = true, [to] = true } })
	end
	for _, at in ipairs({ { 1, 2 }, { 1, 25 }, { 10, 11 }, { 30, 40 }, { 1, 40 } }) do
		local steps = Locked(1, at[1], at[2])
		local what = "locked " .. at[1] .. "-" .. at[2]
		T.eq(Named(steps), "1:1-40", what)
		T.eq(steps[1].crafts, Guide.Crafts(g.recipes[1], 1, 40), what .. ": its range's count, rounded once")
	end
	T.eq(Named(Locked(2, 10, 15)), "1:1-10 2:10-15 1:15-40", "another recipe locked: it keeps its points")
end)

-- MadeFirst is what the new solve, the kept route and the restored one all count with under Gather It Yourself. Recipe 1
-- takes a part recipe 2 makes; both give a point a craft here, so 10-30 takes 10 of each, or 20 by its range alone.
T.case("parts made first: a locked step counts its parts' points", function()
	-- (Recipe 3, learned at 30 and dear before it, ends the step there.)
	local function Made()
		local g = Guide1({ [1] = R{ learn = 1, yellow = 60, grey = 80, item = 201 },
			[2] = R{ learn = 1, yellow = 60, grey = 80, item = 101, makes = 201, yield = 1 },
			[3] = R{ learn = 30, yellow = 80, grey = 80, item = 102 } })
		g.prep = { [201] = 2 }
		-- (Only a maker: never a step.)
		g.recipes[2].step = false
		return g
	end
	local prices = { [101] = 10, [102] = 1, [201] = 5000 }
	local function Count(fixed)
		local steps = Solver.Plan(Made(), 10, {}, function(item) return prices[item] end, function(id) return id ~= 2 end, {}, {},
			{ fixed = fixed, maker = function(id) return id == 2 end })
		local n, to = 0, nil
		for _, st in ipairs(steps) do if st.spell == 1 then n, to = n + st.crafts, st.to end end
		T.eq(to, 30, "(the step ends at 30: " .. Named(steps) .. ")")
		return n
	end
	-- (Every point of it: the maker takes the free ones as a step of its own. Locked in part: test_route_counts.)
	local all = {}
	for s = 10, 29 do all[s] = 1 end
	T.eq(Count(all), 10, "locked whole: 10 parts and 10 crafts, 10 to 30")
end)
T.case("parts made first: held ones give no point; in parts, each part of the step reaches its own end", function()
	local g = Guide1({ [1] = R{ yellow = 60, grey = 80, item = 201 }, [2] = R{ yellow = 60, grey = 80, item = 101, makes = 201, yield = 1 } })
	g.prep = { [201] = 2 }
	-- (from: where the step starts; ...: where each part of it ends.)
	local function Count(from, held, bought, ...)
		local steps, out = {}, {}
		for _, to in ipairs({ ... }) do
			steps[#steps + 1] = { spell = 1, from = from, to = to, crafts = to - from }
			from = to
		end
		Solver.MadeFirst(g, steps, { [201] = held }, bought)
		for i, st in ipairs(steps) do out[i] = st.crafts end
		return table.concat(out, " ")
	end
	T.eq(Count(10, 0, nil, 30), "10", "none held")
	-- (10 + (c - 4) + c = 30.)
	T.eq(Count(10, 4, nil, 30), "12", "4 held from the start: 8 made, 12 crafts")
	T.eq(Count(14, 4, nil, 30), "10", "4 made, 4 points on: still 10")
	T.eq(Count(20, 10, nil, 30), "10", "all 10 made: 10, none fewer")
	T.eq(Count(26, 4, nil, 30), "4", "6 crafted: 4 left")
	T.eq(Count(10, 0, { [201] = true }, 30), "20", "parts bought: the range's count")
	-- (Cut: 5 and 5 reach 20, 5 and 5 reach 30. One part's range at the front, 10 to 11: at least one craft. From 11: 10
	-- parts to 21, 10 crafts to 31; 9 end at 29, as far from 30: the larger. The rest of the whole's 10 was 9.)
	T.eq(Count(10, 0, nil, 20, 30), "5 5", "cut at 20")
	T.eq(Count(10, 0, nil, 11, 30), "1 10", "cut at 11")
	-- (29 to 30: one part ends the point, one craft goes past it: never none.)
	T.eq(Count(10, 0, nil, 29, 30), "10 1", "cut at 29")
	-- (12 held: 10 of them for 10 crafts to 20. 2 left: 6 crafts take 4 more, to 24, and end at 30.)
	T.eq(Count(10, 12, nil, 20, 30), "10 6", "cut at 20, 12 held: the last part takes the 2 left")
	T.eq(Count(10, 20, nil, 20, 30), "10 10", "cut at 20, every part held: the ranges' counts")
end)

T.case("Guide.Join: parts of one recipe are one step, but for the cap of a rank still to learn", function()
	local g = { ranks = { { cap = 75 }, { cap = 150 } } }
	local function Text(steps, cap)
		local out = {}
		for _, st in ipairs(Guide.Join(g, steps, cap)) do
			out[#out + 1] = tostring(st.spell) .. ":" .. st.from .. "-" .. st.to .. (st.locked and "!" or "")
		end
		return table.concat(out, " ")
	end
	local function Parts()
		return { { spell = 1, from = 60, to = 61, locked = true }, { spell = 1, from = 61, to = 75 }, { spell = 1, from = 75, to = 80 },
			{ spell = 2, from = 80, to = 90 }, { spell = 1, from = 90, to = 95 } }
	end
	T.eq(Text({}), "", "none")
	T.eq(Text(Parts()), "1:60-80! 2:80-90 1:90-95", "no cap given: all joined, a return stays")
	T.eq(Text(Parts(), 75), "1:60-75! 1:75-80 2:80-90 1:90-95", "the rank at 75 to learn: its border stays")
	T.eq(Text(Parts(), 150), "1:60-80! 2:80-90 1:90-95", "learned: joined")
	T.eq(Text({ { spell = 1, from = 10, to = 12 }, { spell = 1, from = 14, to = 16 } }), "1:10-12 1:14-16", "points missing between: apart")
	T.eq(Text({ { from = 10, to = 12 }, { from = 12, to = 16 } }), "nil:10-12 nil:12-16", "no recipe: left alone")
	local parts = Parts()
	Guide.Join(g, parts)
	T.ok(#parts == 5 and parts[1].to == 61, "the steps given stay as they are")
end)

return T.done()
