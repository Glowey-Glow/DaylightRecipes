-- 06l: a part maker learned with the profession (src "auto") gets no Learn row in Still to Make (RoutePlan Dress,
-- plan.toMake[].learn), nor an auto step (st.learn), as RouteData.ToolNeeds, Calc Knows and Where already treat it. Gather It Yourself routes.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
-- Log-uniform prices, 20 to 2000 copper, the same for a seed.
local function Seeded(w, seed)
	w.PriceAll(1000)
	local ids, x = {}, seed * 7919 + 17
	for item in pairs(w.price) do ids[#ids + 1] = item end
	table.sort(ids)
	for _, item in ipairs(ids) do
		x = (x * 16807) % 2147483647
		w.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647))
	end
end
-- o: line, skill, max, gather, known, auto (automatic recipes known), prices(w), held, professions, change(w); save: a
-- character's table. w.args: what the last solve of the line gave RouteSolver.Plan.
local function World(o, save)
	local w = RW.World{ line = o.line, skill = o.skill, max = o.max or 75, side = o.side or "A", level = 60, known = o.known,
		gatherData = o.gather, professions = o.professions }
	w.settings.routeGather = o.gather == true
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	if o.auto then for spell in pairs(w.ns.AutomaticRecipes) do if w.ns.Recipes[spell][1] == o.line then w.Know(spell) end end end
	for item, n in pairs(o.held or {}) do w.held[item] = n end
	if o.prices then o.prices(w) end
	if o.change then o.change(w) end
	w.realPlan = w.Solver.Plan
	w.Solver.Plan = function(...)
		w.args = { ... }
		return w.realPlan(...)
	end
	w.Route.Forget("test")
	return w, w.Route.Solve(o.line)
end

local seen = { auto = 0, other = 0, autoSteps = 0 }
for _, line in ipairs({ 197, 202, 165, 164, 171, 185, 129, 333 }) do
	for _, from in ipairs({ 1, 60 }) do
		T.case(("line %d from %d, Gather It Yourself: no Learn for a maker learned with the profession"):format(line, from), function()
			local w, plan = World{ line = line, skill = from, max = 150, gather = true, prices = function(w) Seeded(w, 1) end }
			if not (plan and plan.steps) then T.ok(true, "(no route)") return end
			local g = w.Route.Kept(line).ctx.guide
			for _, row in ipairs(plan.toMake or {}) do
				local m = g.recipes[row.spell]
				if m.src == "auto" then
					seen.auto = seen.auto + 1
					SAY("AUTO", line, from, row.spell, row.item, row.learn and row.learn.how or "-")
					T.eq(row.learn, nil, row.spell .. " (auto): no Learn row")
				elseif row.learn then
					seen.other = seen.other + 1
					T.ok(row.learn.how ~= nil, "(control: a maker still to learn keeps its row: " .. row.spell .. ")")
				end
			end
			for _, st in ipairs(plan.steps) do
				local r = st.spell and g.recipes[st.spell]
				if r and r.src == "auto" then
					if st.learn then seen.autoSteps = seen.autoSteps + 1 SAY("AUTOSTEP", line, from, st.spell) end
					T.eq(st.learn, nil, st.spell .. " (auto step): no Learn row on its card")
				end
			end
			T.ok(true, "(read)")
		end)
	end
end
T.case("summary", function()
	SAY("AUTO makers", seen.auto, "makers to learn", seen.other, "auto steps with a learn", seen.autoSteps)
	T.ok(seen.auto > 0, "(auto makers met)")
end)
return T.done()
