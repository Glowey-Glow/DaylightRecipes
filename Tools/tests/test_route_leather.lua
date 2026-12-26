-- 06l: leather the route makes (a material some step makes that is no part: not prep, not craftOnly) is not charged
-- again by the ranking when a later step uses it, as the page takes it (RoutePlan Dress, `reached`). Buy mode
-- (opts.partsPaid) only; with it off the sums stay as they were.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local MAKERL, USER, OTHER, PMAKER = 9000401, 9000402, 9000403, 9000404
local RAW, LEA, PART = 9000501, 9000502, 9000503
local function Rec(makes, ...)
	return { learn = 1, yellow = 300, green = 300, grey = 300, ups = 1, yield = 1, src = "trainer", step = true, npcs = {}, fee = 0,
		reagents = { ... }, makes = makes }
end
local function Ask(p, o)
	o = o or {}
	local w = RW.World{ line = 202, skill = 1, max = 75 }
	local g = { recipes = { [MAKERL] = Rec(LEA, { RAW, 3 }), [USER] = Rec(nil, { LEA, 2 }), [OTHER] = Rec(nil, { RAW, 1 }),
		[PMAKER] = Rec(PART, { LEA, 1 }) },
		items = {}, prep = { [PART] = PMAKER }, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
	if o.change then o.change(g.recipes, g) end
	local steps = w.Solver.Plan(g, 1, {}, function(item) return p[item] end, function() return true end, {}, o.held or {},
		{ fillGaps = true, fees = true, partsPaid = not o.off or nil })
	return function(...)
		local list = {}
		for i, s in ipairs({ ... }) do list[i] = { spell = s[1], from = s[2], to = s[3] } end
		return steps.total(list)
	end
end
local function Near(got, want, what) T.ok(math.abs(got - want) < 0.01, ("%s: ranked %.2f, wanted %.2f"):format(what, got, want)) end
local P = { [RAW] = 1, [LEA] = 50, [PART] = 100000 }

T.case("made-up: leather made by an earlier step is not charged again", function()
	local ask = Ask(P)
	Near((ask({ MAKERL, 1, 11 }, { USER, 11, 21 })), 10 * 3 + 10 * 50, "10 made, 20 used: 10 paid")
	Near((ask({ USER, 1, 11 }, { MAKERL, 11, 21 })), 20 * 50 + 10 * 3, "control: used before it is made: all 20 paid")
	Near((ask({ MAKERL, 1, 11 }, { USER, 11, 14 }, { OTHER, 14, 15 }, { USER, 15, 19 })), 30 + 1 + 0 + 4 * 50,
		"what is left goes to later steps, in order")
end)
T.case("made-up: a maker of two at a time, and two makers' runs", function()
	local ask = Ask(P, { change = function(r) r[MAKERL].yield = 2 end })
	Near((ask({ MAKERL, 1, 6 }, { USER, 6, 16 })), 5 * 3 + 10 * 50, "5 crafts make 10")
	ask = Ask(P)
	Near((ask({ MAKERL, 1, 4 }, { USER, 4, 6 }, { MAKERL, 6, 8 }, { USER, 8, 12 })), 9 + 1 * 50 + 6 + 6 * 50, "3 made, 4 used; 2 made, 8 used")
end)
T.case("made-up: a part made of leather: its maker's runs take the route's leather too", function()
	-- PMAKER (prep, makes PART from 1 LEA) is a step: its own use of LEA is the step's plain material.
	Near((Ask(P)({ MAKERL, 1, 11 }, { PMAKER, 11, 21 })), 30 + 0, "10 made, 10 used by the part's maker")
end)
T.case("control: partsPaid off, the old sums (Gather It Yourself ranks by its own weights)", function()
	Near((Ask(P, { off = true })({ MAKERL, 1, 11 }, { USER, 11, 21 })), 30 + 20 * 50, "off: all 20 charged, as before")
end)
return T.done()
