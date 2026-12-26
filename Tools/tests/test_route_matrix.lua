-- Route matrix, case R2: Leatherworking 60 to 75, Fine Leather Tunic (spell 3761) on Cured Light Hide
-- (spell 3816, makes item 4231), no hides at the start, making a hide cheaper than buying one.
-- FROM THE DATA: ids, reagents, thresholds (Data/Recipes.lua) and learn levels (Data/Fixes.lua).
-- SYNTHETIC: the prices, both recipes known, the two-recipe guide, and NEXT, a made-up cheap recipe
-- learned at 75 that ends the tunic step there (the solver plans to the last gray, not to a target).
-- CANNOT SHOW: what the real guide picks at real prices, trainer fees, the page's hide top-up
-- (RoutePlan's local MakeMore), RoutePlan's own kept-route branch (local Solve), or the game's real chances.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local w = RW.World{ line = 165, skill = 60, max = 75 }
local Solver = w.Solver

local TUNIC, HIDE, NEXT = 3761, 3816, 900001
local CURED = 4231
local FROM, TO, HIDES_EACH = 60, 75, 3
local HIDE_YELLOW, HIDE_GREY = 50, 70

local function TestGuide()
	return { items = {}, prep = { [CURED] = HIDE }, craftOnly = {}, ranks = {}, npcs = {}, side = "A", recipes = {
		[TUNIC] = { learn = 60, yellow = 90, green = 105, grey = 120, ups = 1, src = "trainer", step = true,
			reagents = { { CURED, HIDES_EACH }, { 2318, 6 }, { 2320, 4 } }, makes = 4243, yield = 1 },
		[HIDE] = { learn = 30, yellow = HIDE_YELLOW, green = 60, grey = HIDE_GREY, ups = 1, src = "trainer", step = true,
			reagents = { { 783, 1 }, { 4289, 1 } }, makes = CURED, yield = 1 },
		[NEXT] = { learn = TO, yellow = 110, green = 115, grey = 120, ups = 1, src = "trainer", step = true,
			reagents = { { 900002, 1 } } },
	} }
end
-- Copper. A hide: 20 made, 5000 bought.
local PRICE = { [CURED] = 5000, [783] = 15, [4289] = 5, [2318] = 60, [2320] = 10, [900002] = 1 }

local function Plan(opts)
	return Solver.Plan(TestGuide(), FROM, { [TUNIC] = true, [HIDE] = true }, function(item) return PRICE[item] end,
		function() return true end, {}, {}, opts or {})
end
-- A spell's crafts, first and last skill below TO; and all the steps as text.
local function Row(steps, spell)
	local crafts, from, to = 0, nil, nil
	for _, st in ipairs(steps) do
		if st.spell == spell and st.from < TO then crafts, from, to = crafts + st.crafts, from or st.from, st.to end
	end
	return crafts, from, to
end
local function Text(steps)
	local out = {}
	for _, st in ipairs(steps) do out[#out + 1] = ("%s:%d-%d x%s"):format(tostring(st.spell), st.from, st.to, tostring(st.crafts)) end
	return table.concat(out, " ")
end

-- The expectation, from the constants above only (no RouteGuide or RouteSolver call).
local function HidesTo(n)
	local x = FROM
	while n > 1e-9 and x < HIDE_GREY do
		local s = math.floor(x)
		local p = (HIDE_GREY - s) / (HIDE_GREY - HIDE_YELLOW)
		local used = math.min(n, (s + 1 - x) / p)
		n = n - used
		x = used * p >= s + 1 - x - 1e-9 and s + 1 or x + used * p
	end
	return x
end
-- `n` tunics, their hides made first: every tunic here is orange (below 90), a point each.
local function TunicsTo(n) return HidesTo(n * HIDES_EACH) + n end
local WANT = 1
for n = 2, TO - FROM do
	if math.abs(TunicsTo(n) - TO) <= math.abs(TunicsTo(WANT) - TO) then WANT = n end
end

local function Near(got, want, what)
	T.ok(math.abs(got - want) < 0.001, ("%s: %.3f, expected %.3f"):format(what, got, want))
end

T.case("R2: tunics 60-75, the hides' own points counted", function()
	T.eq(w.Guide.boost, 1, "no Overtime in this world")
	T.eq(WANT, 8, "the test's own arithmetic: 8 tunics")
	Near(TunicsTo(8), 75.313, "8 tunics, 24 hides")
	Near(TunicsTo(15), 84.321, "15 tunics, 45 hides")

	local fresh = Plan()
	local text = Text(fresh)
	local tunics, tunicFrom, tunicTo = Row(fresh, TUNIC)
	local hides, hideFrom, hideTo = Row(fresh, HIDE)
	T.ok(tunics > 0, "the tunic is picked: " .. text)
	T.eq(tunics, WANT, "fresh tunic count: " .. text)
	T.eq(tunicTo, TO, "the tunics end at 75: " .. text)
	T.eq(tunics * HIDES_EACH, 24, "hides the tunics use")

	-- The solver gives the hides a row of their own, sized to whole points: 22 crafts (21.9 expected) for
	-- 60-67. The 2 hides still short of 24 are RoutePlan's MakeMore to add, not the solver's.
	T.eq(hides, 22, "hides in the solver's own row: " .. text)
	T.eq(hideFrom, FROM, "the hides come first: " .. text)
	T.eq(hideTo, tunicFrom, "the tunics start where the hides end: " .. text)
	T.eq(hideTo and hideTo - FROM, math.floor(HidesTo(24)) - FROM, "whole points the hides give: " .. text)
	-- What the solver's projection says the 24 hides give, against the constants.
	Near(Solver.Play(TestGuide().recipes[HIDE], FROM, 24) - FROM, HidesTo(24) - FROM, "maker gain of 24 hides")

	-- A KEPT PLAN COUNTED AGAIN, through Solver.Plan's `fixed` and `cuts`: what RoutePlan passes for the
	-- steps it keeps locked (FixedOf). First the fresh plan itself: the same counts.
	local fixed, cuts = {}, {}
	for _, st in ipairs(fresh) do
		if st.spell and st.from < TO then
			for s = st.from, st.to - 1 do fixed[s] = st.spell end
			cuts[st.from], cuts[st.to] = true, true
		end
	end
	local again = Plan{ fixed = fixed, cuts = cuts }
	T.eq(Text(again), text, "the fresh plan kept and counted again")

	-- Then a kept tunic step over all of 60-75 with no hide row (as one saved at other prices would be).
	-- Its recipe and range stay the player's; its hides still have to be made, and still give points.
	fixed = {}
	for s = FROM, TO - 1 do fixed[s] = TUNIC end
	local kept = Plan{ fixed = fixed, cuts = { [FROM] = true, [TO] = true } }
	local keptCount, keptFrom, keptTo = Row(kept, TUNIC)
	T.eq(keptFrom, FROM, "the kept step's start stays: " .. Text(kept))
	T.eq(keptTo, TO, "the kept step's end stays: " .. Text(kept))
	T.eq(keptCount, tunics, ("kept count against fresh (kept projects to %.3f): %s"):format(TunicsTo(keptCount), Text(kept)))
end)

return T.done()
