-- 06l: what the ranking charges for a tool a step needs (RouteSolver.lua, Whole: toolCost), against what the page has the
-- player do (RouteData.ToolNeeds, RoutePlan Dress): made by a maker the player can use at that step (learned, or its learn
-- skill and gate reached), its trainer fee once in the route. Made-up recipes, orange throughout, Buy mode.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local STEP, LOW, HIGH, OTHER = 9000801, 9000802, 9000803, 9000804
local RAW, CHEAP, ROD = 9000901, 9000902, 9000903
local KEY = 9000999
local function Rec(makes, learn, fee, ...)
	return { learn = learn, yellow = 300, green = 300, grey = 300, ups = 1, yield = 1, src = "trainer", step = true, npcs = {}, fee = fee,
		reagents = { ... }, makes = makes }
end
-- o: vendor (the tool's vendor price), held, learned, change(recipes, guide).
local function Ask(p, o)
	o = o or {}
	local w = RW.World{ line = 202, skill = 1, max = 300 }
	local g = { recipes = { [STEP] = Rec(nil, 1, 0, { RAW, 1 }), [LOW] = Rec(ROD, 1, 1000, { RAW, 10 }),
		[HIGH] = Rec(ROD, 150, 0, { CHEAP, 1 }), [OTHER] = Rec(nil, 1, 0, { RAW, 1 }) },
		items = {}, prep = {}, craftOnly = {}, ranks = {}, npcs = {}, side = "A",
		tools = { [KEY] = { items = { ROD }, makers = { LOW, HIGH }, buy = o.vendor and ROD or nil, price = o.vendor } } }
	g.recipes[STEP].tools = { KEY }
	if o.change then o.change(g.recipes, g) end
	local steps = w.Solver.Plan(g, 1, o.learned or {}, function(item) return p[item] end, function() return true end, {}, o.held or {},
		{ fillGaps = true, fees = true, partsPaid = true })
	return function(...)
		local list = {}
		for i, s in ipairs({ ... }) do list[i] = { spell = s[1], from = s[2], to = s[3] } end
		return steps.total(list)
	end, w
end
local function Near(got, want, what) T.ok(math.abs(got - want) < 0.01, ("%s: ranked %.2f, wanted %.2f"):format(what, got, want)) end
local P = { [RAW] = 50, [CHEAP] = 1 }

T.case("a tool needed at 1: made by the maker usable then, not by one learned at 150", function()
	-- STEP 1..11: 10 RAW, 500. The rod: LOW's fee 1000 and 10 RAW, 500. (HIGH: 1, but not before 150.)
	Near((Ask(P)({ STEP, 1, 11 })), 500 + 1000 + 500, "made by LOW")
	Near((Ask(P, { learned = { [LOW] = true } })({ STEP, 1, 11 })), 500 + 500, "LOW known: its materials only")
end)
T.case("a tool first needed at 150: the first maker usable then (makers in learn order, as the page takes them)", function()
	local ask = Ask(P, { change = function(r) r[STEP].learn = 150 end })
	Near((ask({ OTHER, 1, 150 }, { STEP, 150, 160 })), 149 * 50 + 10 * 50 + 1000 + 500, "made by LOW, as RouteData.ToolNeeds says")
end)
T.case("held: nothing; no maker usable yet: the vendor's price; a maker usable: made, as the page has it", function()
	Near((Ask(P, { held = { [ROD] = 1 } })({ STEP, 1, 11 })), 500, "held: nothing")
	Near((Ask(P, { vendor = 300, change = function(r) r[LOW].learn = 50 end })({ STEP, 1, 11 })), 500 + 300, "none usable: bought")
	Near((Ask(P, { vendor = 300 })({ STEP, 1, 11 })), 500 + 1000 + 500, "LOW usable: made (the page makes it)")
end)
T.case("the tool's maker also a step of the route: its fee once", function()
	-- LOW as a step after STEP: the rod's making counted its fee already.
	Near((Ask(P)({ STEP, 1, 11 }, { LOW, 11, 13 })), 500 + 1000 + 500 + 2 * 500, "LOW's fee once, after")
	-- LOW as a step before STEP: its fee at its step; the rod its materials only.
	Near((Ask(P)({ LOW, 1, 3 }, { STEP, 3, 13 })), 1000 + 2 * 500 + 500, "the rod made by the step itself: nothing more")
end)
return T.done()
