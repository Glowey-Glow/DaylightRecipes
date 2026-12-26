-- A page told "after the fight" is drawn again when the fight ends, once; not when none was told.
-- luacheck: globals InCombatLockdown
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local LW = 165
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

T.case("told in a fight: one redraw after it", function()
	local w = World{ line = LW, skill = 1, prices = function(w) Seeded(w, 3) end }
	local n, real = 0, InCombatLockdown
	w.ns.ChangedSoon = function() n = n + 1 end
	w.Fire("PLAYER_REGEN_ENABLED")
	T.eq(n, 0, "no page asked: none")
	w.SetSkill(2, 75)
	InCombatLockdown = function() return true end
	local _, why = w.Route.Get(LW)
	InCombatLockdown = real
	T.eq(why, "combat", "(told)")
	n = 0
	w.Fire("PLAYER_REGEN_ENABLED")
	T.eq(n, 1, "one redraw")
	w.Fire("PLAYER_REGEN_ENABLED")
	T.eq(n, 1, "no second one")
end)
return T.done()
