-- 06l: real Leatherworking routes in Buy mode: the units of each leather (Light, Medium, Heavy, Thick) the ranking
-- charges equal the units the page has bought, within a craft's rounding per step that uses it (DDS-14's rule).
-- Helpers Copy, Seeded, World, Ranked: from the shipped test_route_afterfight.lua (i-held).
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local LW = 165
local LEATHERS = { 2318, 2319, 4234, 4304 }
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
-- What the solver charges `list`: its own total, with `item` dearer by `add`, or `spell`'s fee. (Every point held, so
-- nothing is searched again: only the sum is asked.)
local function Ranked(w, list, item, add, spell)
	local guide, skill, learned, price, allow, prefer, held, opts = unpack(w.args, 1, 8)
	local o, fixed = {}, {}
	for k, v in pairs(opts) do o[k] = v end
	for _, st in ipairs(list) do if st.spell then for s = math.max(st.from, skill), st.to - 1 do fixed[s] = st.spell end end end
	o.fixed, o.cuts, o.offers, o.plain = fixed, nil, nil, nil
	local r = spell and guide.recipes[spell]
	local fee = r and r.fee
	if r then r.fee = (fee or 0) + add end
	local steps = w.realPlan(guide, skill, learned, item and function(id, info)
		local p, how = price(id, info)
		if id == item and p then p = p + add end
		return p, how
	end or price, allow, prefer, held, o)
	local out = steps.total(list)
	if r then r.fee = fee end
	return out
end

local gaps, worst, n = 0, 0, 0
for _, o in ipairs({ { skill = 1, max = 150 }, { skill = 60, max = 225 }, { skill = 140, max = 225 } }) do
	for seed = 1, 6 do
		T.case(("Leatherworking from %d to %d, seed %d: leather ranked as paid"):format(o.skill, o.max, seed), function()
			local w, plan = World{ line = LW, skill = o.skill, max = o.max, prices = function(w) Seeded(w, seed) end }
			T.ok(plan and plan.steps[1], "(a route)")
			local g = w.Route.Kept(LW).ctx.guide
			local list, tol, need = {}, {}, {}
			for _, st in ipairs(plan.steps) do
				local r = st.spell and g.recipes[st.spell]
				if r then
					list[#list + 1] = { spell = st.spell, from = st.from, to = st.to }
					for _, p in ipairs(r.reagents) do tol[p[1]] = (tol[p[1]] or 0.6) + p[2] end
					for item, k in pairs(st.all.need or {}) do need[item] = (need[item] or 0) + k end
				end
			end
			local base = Ranked(w, list)
			for _, item in ipairs(LEATHERS) do
				if tol[item] then
					n = n + 1
					local units = (Ranked(w, list, item, 0.001) - base) / 0.001
					local d = units - (need[item] or 0)
					worst = math.max(worst, math.abs(d))
					SAY("LEATHER", o.skill, seed, item, ("ranked %.1f page %d tol %.1f"):format(units, need[item] or 0, tol[item]))
					if math.abs(d) > tol[item] + 0.01 then gaps = gaps + 1 end
					T.ok(math.abs(d) <= tol[item] + 0.01, ("%d: ranked x%.1f, page x%d"):format(item, units, need[item] or 0))
				end
			end
		end)
	end
end
T.case("summary", function()
	SAY("LEATHER rows", n, "apart", gaps, "worst", worst)
	T.ok(n > 0, "(leather used)")
end)
return T.done()
