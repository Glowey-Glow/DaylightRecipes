-- 06l (DDS-15 F9): RouteSolver's toolCost cache. It lives in one Whole (one solve: learned, held, prices and fees fixed),
-- so a new solve after a price or a learned change starts fresh (cases 1, 2: controls). Inside one solve the routes it
-- ranks need a tool at different skills, and a tool's own tool (a sub-tool) has its usable maker by that skill: the cost
-- of the tool at 150 must not be the one worked out at 1 (case 3). Made-up recipes, orange throughout, Buy mode.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local STEP, LOW, SUB, OTHER = 9000811, 9000812, 9000813, 9000814
local RAW, CHEAP, ROD, BLANK = 9000911, 9000912, 9000913, 9000914
local KEY, KEY2 = 9000998, 9000997
local function Rec(makes, learn, fee, ...)
	return { learn = learn, yellow = 300, green = 300, grey = 300, ups = 1, yield = 1, src = "trainer", step = true, npcs = {}, fee = fee,
		reagents = { ... }, makes = makes }
end
-- The rod (KEY): made by LOW (learn 1, fee 1000, 10 RAW), which needs the blank (KEY2). The blank: made by SUB from 150
-- (fee 0, 1 CHEAP), or bought at 300.
local function Ask(p, o)
	o = o or {}
	local w = RW.World{ line = 202, skill = 1, max = 300 }
	local g = { recipes = { [STEP] = Rec(nil, 1, 0, { RAW, 1 }), [LOW] = Rec(ROD, 1, 1000, { RAW, 10 }),
		[SUB] = Rec(BLANK, 150, 0, { CHEAP, 1 }), [OTHER] = Rec(nil, 1, 0, { RAW, 1 }) },
		items = {}, prep = {}, craftOnly = {}, ranks = {}, npcs = {}, side = "A",
		tools = { [KEY] = { items = { ROD }, makers = { LOW } },
			[KEY2] = { items = { BLANK }, makers = { SUB }, buy = BLANK, price = 300 } } }
	g.recipes[STEP].tools = { KEY }
	g.recipes[LOW].tools = { KEY2 }
	local steps = w.Solver.Plan(g, 1, o.learned or {}, function(item) return p[item] end, function() return true end, {}, o.held or {},
		{ fillGaps = true, fees = true, partsPaid = true })
	return function(...)
		local list = {}
		for i, s in ipairs({ ... }) do list[i] = { spell = s[1], from = s[2], to = s[3] } end
		return steps.total(list)
	end
end
local function Near(got, want, what) T.ok(math.abs(got - want) < 0.01, ("%s: ranked %.2f, wanted %.2f"):format(what, got, want)) end
local P = { [RAW] = 50, [CHEAP] = 1 }
local AT1 = { STEP, 1, 11 }                         -- STEP 1..11: 10 RAW, 500
local AT150 = { { OTHER, 1, 150 }, { STEP, 150, 160 } } -- OTHER 149 RAW; STEP 10 RAW
local BASE150 = 149 * 50 + 10 * 50

T.case("control: a new solve after a price change counts the new price", function()
	-- At 1: the rod is LOW's fee 1000 + 10 RAW + the blank bought (300).
	Near((Ask(P)(AT1)), 500 + 1000 + 500 + 300, "RAW 50")
	Near((Ask({ [RAW] = 60, [CHEAP] = 1 })(AT1)), 600 + 1000 + 600 + 300, "RAW 60, a new solve")
end)
T.case("control: a new solve after LOW is learned drops its fee", function()
	Near((Ask(P, { learned = { [LOW] = true } })(AT1)), 500 + 500 + 300, "LOW known")
	Near((Ask(P, { held = { [BLANK] = 1 } })(AT1)), 500 + 1000 + 500, "the blank held")
end)
T.case("one solve: the rod at 150 has its blank made (SUB usable), whatever was asked at 1 before", function()
	local fresh = Ask(P)(AT150[1], AT150[2])
	Near(fresh, BASE150 + 1000 + 500 + 1, "fresh, at 150: the blank made from 1 CHEAP")
	local ask = Ask(P)
	Near((ask(AT1)), 500 + 1000 + 500 + 300, "first, at 1: the blank bought")
	Near((ask(AT150[1], AT150[2])), fresh, "then at 150, the same solve")
	local ask2 = Ask(P)
	Near((ask2(AT150[1], AT150[2])), fresh, "first at 150")
	Near((ask2(AT1)), 500 + 1000 + 500 + 300, "then at 1, the same solve")
end)
return T.done()
