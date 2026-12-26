-- A route step's crafts (Craft.lua's StepCount and Make): the game's repeat can't be stopped from an
-- addon, so a run of the crafting route's current step asks for no more crafts than the step still
-- needs (the route's own expected crafts, RouteGuide.Crafts, at the chance the recipe page's
-- "About N crafts a point" uses), and no more than the materials make. Owner decision 2026-12-08.
-- The real route (RoutePlan, RouteSolver, RouteGuide, Calc) on the real First Aid data, and the real
-- Craft.lua over a stand-in for the game's CraftRecipe that records the count asked for.
-- luacheck: globals C_TradeSkillUI GetTime
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

local function World(skill)
	local w = RW.World{ line = 129, skill = skill or 1, max = 75 }
	w.PriceAll(10)
	w.Route.Solve(129)
	local asked = {}
	w.craftable = 999
	C_TradeSkillUI.GetCraftableCount = function() return w.craftable end
	C_TradeSkillUI.CraftRecipe = function(spell, count) asked[#asked + 1] = { spell = spell, count = count } end
	GetTime = GetTime or function() return 0 end
	w.ns.Changed = function() end
	assert(loadfile(ADDON_ROOT .. "/Craft.lua"))("DaylightRecipes", w.ns)
	w.Craft, w.asked = w.ns.Craft, asked
	-- (After the solve, as test_makemore: the recipes this test crafts (w.learned, set by each case just before it
	-- presses) answer the game's GetRecipeInfo as the world answers a known one. The game's Create makes only a learned
	-- recipe, and Craft.Count asks that since DDS-04's ruling of 2026-12-20. The route and w.known stay as solved.)
	w.learned = {}
	local info = C_TradeSkillUI.GetRecipeInfo
	C_TradeSkillUI.GetRecipeInfo = function(id)
		if not w.learned[id] or w.known[id] then return info(id) end
		w.known[id] = true
		local r = info(id)
		w.known[id] = nil
		return r
	end
	return w
end

-- The expected crafts, worked out here from the chance alone (1 / chance a point, summed point by
-- point, rounded up once): what "About N crafts a point" says, over the step's range.
local function Expected(w, st)
	local r = w.Route.Get(129, true)
	local recipe
	for _, step in ipairs(r.steps) do if step.spell == st.spell then recipe = step end end
	local total = 0
	local data = w.ns.Recipes[st.spell]
	local g = w.RD and w.ns.RouteGuide
	local rec = { yellow = data[2][2], grey = data[2][4], ups = 1 }
	for s = st.from, st.to - 1 do
		local p = g.Chance(rec, s)
		total = total + 1 / p
	end
	return math.ceil(total - 1e-9), recipe
end

T.case("Create on the route's step asks for the crafts the step still needs, not the count typed", function()
	local w = World(1)
	local st = w.Route.Step(129)
	T.ok(st and st.spell and st.crafts and st.crafts > 1, "a step with crafts to make")
	w.learned[st.spell] = true
	local n, need = w.Craft.StepCount(st.spell)
	T.eq(need, st.crafts, "the step's own need: the route's crafts")
	T.eq(n, st.crafts, "materials for 999: the need itself")
	T.ok(w.Craft.Make(st.spell, 999), "Create pressed with 999 in the box")
	T.eq(#w.asked, 1, "one call to the game")
	T.eq(w.asked[1].count, st.crafts, "for the step's " .. st.crafts .. " crafts, never 999")
	w.Craft.Cancel()
end)

T.case("never more than the materials make; a smaller number typed stands", function()
	local w = World(1)
	local st = w.Route.Step(129)
	w.learned[st.spell] = true
	w.craftable = st.crafts - 1
	T.eq((w.Craft.StepCount(st.spell)), st.crafts - 1, "materials for one fewer: that many")
	w.Craft.Make(st.spell, 999)
	T.eq(w.asked[1].count, st.crafts - 1, "asked for what the materials make")
	w.Craft.Cancel()
	w.craftable = 999
	w.Craft.Make(st.spell, 1)
	T.eq(w.asked[2].count, 1, "1 typed: 1 made")
	w.Craft.Cancel()
end)

T.case("partway through a step: the crafts still needed from the skill now", function()
	local w = World(1)
	local st = w.Route.Step(129)
	local mid = st.from + math.floor((st.to - st.from) / 2)
	w.SetSkill(mid, 75)
	w.Route.Solve(129)
	local now = w.Route.Step(129)
	T.eq(now.spell, st.spell, "still the same step")
	local n = w.Craft.StepCount(st.spell)
	T.eq(n, now.crafts, "the count from the skill now")
	T.ok(n < st.crafts, ("fewer than the whole step (%d < %d)"):format(n, st.crafts))
	-- (The same chance the recipe page uses: worked out here point by point.)
	local want = Expected(w, now)
	T.eq(n, want, "1 / chance a point, summed over the points left, rounded up once")
end)

T.case("a recipe that isn't the route's step: the count typed, untouched", function()
	local w = World(1)
	local st = w.Route.Step(129)
	local other
	for id, data in pairs(w.ns.Recipes) do
		if data[1] == 129 and id ~= st.spell then other = id break end
	end
	T.eq(w.Craft.StepCount(other), nil, "no step count")
	w.learned[other] = true
	w.Craft.Make(other, 7)
	T.eq(w.asked[1].count, 7, "7 typed: 7 asked for")
	w.Craft.Cancel()
end)

return T.done()
