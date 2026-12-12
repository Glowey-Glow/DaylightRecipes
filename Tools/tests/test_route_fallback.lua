-- 5.2.0, Professionally Lost's fallbacks (Engine/Fallback.lua, UI/Plan.lua AddFallbacks), built into
-- the route (RoutePlan.lua): a step on a pattern not learned yet, not limited stock, carries one
-- known or trainer recipe over its points (in case the pattern can't be had); with no step to do,
-- the plan lists the learned recipes that still give points.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

T.case("a pattern step not learned: a known or trainer recipe over its points", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	w.PriceAll(1000)
	local plan = w.Route.Solve(197)
	T.ok(plan and plan.steps[1], "a Tailoring route")
	local guide = w.RD.Build(197)
	local seen, checked = 0, 0
	for i, st in ipairs(plan.steps) do
		if st.fallback then
			seen = seen + 1
			local f = st.fallback
			local nxt = plan.steps[i + 1]
			T.ok(f.spell ~= st.spell, "not the step's own recipe")
			T.ok(not (nxt and nxt.spell == f.spell), "not the next step's recipe")
			local fr = guide.recipes[f.spell]
			T.ok(f.learned or (fr and (fr.src == "trainer" or fr.src == "auto")), "known or taught by a trainer")
			T.ok(fr and w.Guide.Chance(fr, st.from) > 0, "gives a point where the step starts")
			T.ok((f.crafts or 0) > 0, "gives points: " .. tostring(f.crafts) .. " crafts")
			T.ok(f.upto and f.upto <= st.to and f.upto > st.from, "counted up to where it goes gray inside the step")
			T.ok(st.learn and st.learn.how ~= "trainer", "only on a step learned from a pattern")
			T.ok(st.to - st.from >= w.Route.MIN_FALLBACK, "only on a step of 5 points or more")
			checked = checked + 1
		end
		if st.learn and st.learn.how == "trainer" then T.eq(st.fallback, nil, "a trainer step: none") end
		if st.limited then T.eq(st.fallback, nil, "limited stock: its \"or\" rows instead") end
	end
	T.ok(seen > 0, "some pattern step carries a fallback (" .. seen .. ")")
	T.ok(checked == seen, "(checked)")
	-- Learned, the pattern needs none.
	local first
	for _, st in ipairs(plan.steps) do if st.fallback then first = st break end end
	if first then
		w.Know(first.spell)
		local again = w.Route.Solve(197)
		for _, st in ipairs(again.steps) do
			if st.spell == first.spell then T.eq(st.fallback, nil, "the pattern learned: no fallback") end
		end
	end
end)

T.case("no step to do: the learned recipes still giving points, sure ones first", function()
	local w = RW.World{ line = 197, skill = 50, max = 300 }
	local recipes = {
		[1] = { yellow = 60, grey = 90, reagents = { { 2589, 1 } } },     -- orange at 50
		[2] = { yellow = 30, grey = 80, reagents = { { 2589, 2 } } },     -- yellow at 50
		[3] = { yellow = 20, grey = 40, reagents = {} },                  -- gray at 50
		[4] = { yellow = 25, grey = 75, reagents = { { 999999, 1 } } },   -- yellow, nothing held
		[5] = { yellow = 70, grey = 100, reagents = {} },                 -- orange, not learned
	}
	w.held[2589] = 4
	local list = w.Route.Fallbacks({ guide = { recipes = recipes }, learned = { [1] = true, [2] = true, [3] = true, [4] = true },
		skill = 50 })
	local ids = {}
	for _, e in ipairs(list) do ids[#ids + 1] = e.spell end
	T.eq(table.concat(ids, ","), "1,2,4", "orange first, then those the bags can make, gray and unknown left out")
	T.eq(list[1].chance >= 1, true, "the first is sure")
	T.eq(list[2].can, 2, "what the bags make (4 held, 2 a craft)")
	T.eq(list[3].can, 0, "none held")
	-- A plan with no step left carries the list (empty at the top: nothing gives points).
	local top = RW.World{ line = 197, skill = 300, max = 300 }
	local plan = top.Route.Solve(197)
	T.ok(plan and type(plan.fallbacks) == "table", "no steps: the plan carries the list")
	T.eq(plan and #plan.fallbacks, 0, "nothing gives points at 300")
end)

return T.done()
