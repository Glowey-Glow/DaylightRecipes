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

return T.done()
