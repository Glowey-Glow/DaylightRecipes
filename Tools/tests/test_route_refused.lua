-- A kept Gather It Yourself route with a step its materials can't be gathered for yet, weighed without it (RoutePlan's
-- CostApart): never on a stand-in for a missing price in only one of the two routes, and only for a step that the
-- solver could really have filled the gap with (GapFilled). Made-up recipes, as in test_route_plan.lua's retention cases:
-- FIRST 1-21 (locked), KEPT or OTHER 21-31, FILL 31-41 on Heavy Scorpid Scale (Skinning 265). Loots are 2500 copper.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local LW, SKINNING = 165, 393
local FIRST, KEPT, OTHER, FILL = 9000101, 9000102, 9000103, 9000104
local MAKER, PART = 9000107, 9208
local M_FIRST, M_KEPT, M_OTHER, M_FILL, SCALE = 9201, 9202, 9203, 9204, 15408
local NAMES = { [FIRST] = "FIRST", [KEPT] = "KEPT", [OTHER] = "OTHER", [FILL] = "FILL" }

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
local function Rec(from, to, ...)
	return { learn = from, yellow = to, green = to, grey = to, ups = 1, src = "trainer", step = true, reagents = { ... }, npcs = {}, fee = 0 }
end
-- loots: { KEPT's, OTHER's }. after(FILL's recipe): changes it once the solver has answered; false from it: its maker
-- can't be had. o: scaled (the recipe that takes a part made from a scale instead), rank (Skinning).
local function Play(loots, save, after, o)
	o = o or {}
	local w = RW.World{ line = LW, skill = 1, max = 75, gatherData = true, professions = { { LW, 1, 75 }, { SKINNING, o.rank or 75, 300 } } }
	local g = { recipes = { [FIRST] = Rec(1, 21, { M_FIRST, 1 }), [KEPT] = Rec(21, 31, { M_KEPT, 1 }), [OTHER] = Rec(21, 31, { M_OTHER, 1 }),
		[FILL] = Rec(31, 41, { SCALE, 1 }, { M_FILL, 1 }) }, items = {}, prep = {}, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
	if o.scaled then
		g.recipes[MAKER] = Rec(1, 1, { SCALE, 1 })
		g.recipes[MAKER].makes, g.prep[PART], g.items[PART] = PART, MAKER, { craftedBy = { LW } }
		g.recipes[o.scaled].reagents = { { PART, 1 } }
	end
	w.RD.Build = function() return g end
	w.settings.routeGather = true
	for item, n in pairs({ [M_FIRST] = 1, [M_KEPT] = loots[1], [M_OTHER] = loots[2], [M_FILL] = 1, [SCALE] = 1 }) do
		w.price[item] = n * 2500
	end
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	if after then
		local real, filter, had = w.Solver.Plan, w.ns.RouteSourcing.Filter, true
		w.Solver.Plan = function(...)
			local steps, cost = real(...)
			had = after(g.recipes[FILL]) ~= false
			return steps, cost
		end
		w.ns.RouteSourcing.Filter = function(...)
			local allow, candidate, locked, maker = filter(...)
			return allow, candidate, locked, function(id) return (had or id ~= FILL) and maker(id) end
		end
	end
	w.Route.Forget("test")
	local plan = w.Route.Solve(LW)
	local out = {}
	for _, st in ipairs(plan.steps) do if st.spell then out[#out + 1] = ("%s %d-%d"):format(NAMES[st.spell], st.from, st.to) end end
	return table.concat(out, ", "), Copy(w.char)
end
local KEEP, SWAP = "FIRST 1-21, KEPT 21-31, FILL 31-41", "FIRST 1-21, OTHER 21-31, FILL 31-41"
local function Saved()
	local text, save = Play({ 8, 12 })
	T.eq(text, KEEP, "(the route saved)")
	return save
end

-- (Under Gather It Yourself a step that can be done has a stand-in only inside a part: PART's maker takes the scales.
-- One stands at 50000 loots: the other recipe's real price is put within 10% of that.)
T.case("a stand-in in the kept route only: replaced", function()
	local o = { scaled = KEPT, rank = 300 }
	local text, save = Play({ 8, 1000000 }, nil, nil, o)
	T.eq(text, KEEP, "(the route saved, the scales gathered)")
	o.rank = 75
	T.eq((Play({ 8, 49000 }, save, nil, o)), SWAP, "the new route")
end)
T.case("a stand-in in the new route only: replaced", function()
	T.eq((Play({ 52000, 12 }, Saved(), nil, { scaled = OTHER })), SWAP, "the new route")
end)
T.case("control: the same amounts as real prices: kept", function()
	T.eq((Play({ 50000, 49000 }, Saved())), KEEP, "the kept route, 50000 against 49000")
	T.eq((Play({ 52000, 50000 }, Saved())), KEEP, "the kept route, 52000 against 50000")
end)

-- The solver never gives a step with one of these wrong today: here its answer is changed after the solve.
T.case("control: the refused step as the solver gives it: kept", function()
	T.eq((Play({ 8, 7.1 }, Saved(), function() end)), KEEP, "the kept route")
end)
for what, change in pairs({
	["its recipe can't be had"] = function() return false end,
	["its recipe is learned past the step's start"] = function(r) r.learn = 36 end,
	["its recipe is grey before the step's end"] = function(r) r.yellow, r.green, r.grey = 35, 35, 35 end,
}) do
	T.case("a refused step, " .. what .. ": not one a gap is filled with, replaced", function()
		T.eq((Play({ 8, 7.1 }, Saved(), change)), SWAP, "the new route")
	end)
end
return T.done()
