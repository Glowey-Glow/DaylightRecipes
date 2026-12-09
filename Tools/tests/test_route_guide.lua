-- The route's guide rules (RouteGuide.lua): the chance at a point the player hasn't reached, a step
-- cut in two keeping one count, the rank cap at the 75 and 150 edges, the level a rank asks, and a
-- specialization's recipe left out until the specialization is held.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local w = RW.World{ line = 129, skill = 1, max = 75 }
local Guide, Calc = w.Guide, w.Calc

T.case("chance at future points: the same rule Calc.ChanceAt uses", function()
	local guide = w.RD.Refresh(w.RD.Build(129))
	local checked = 0
	for spell, r in pairs(guide.recipes) do
		for _, s in ipairs({ r.yellow - 1, r.yellow, math.floor((r.yellow + r.grey) / 2), r.grey - 1, r.grey, r.grey + 5 }) do
			local mine = Guide.Chance(r, s)
			local calc = Calc.ChanceAt(spell, s)
			if calc then
				T.ok(math.abs(mine - calc) < 1e-9, ("spell %d at %d: %.3f vs Calc %.3f"):format(spell, s, mine, calc))
				checked = checked + 1
			end
		end
		T.eq(Guide.Chance(r, r.yellow - 1), 1, "sure below yellow")
		T.eq(Guide.Chance(r, r.grey), 0, "none at gray")
	end
	T.ok(checked > 20, "checked " .. checked .. " points (the player is at 1)")
end)

T.case("a step cut in two: the parts add up to the whole", function()
	local guide = w.RD.Refresh(w.RD.Build(129))
	local n = 0
	for spell, r in pairs(guide.recipes) do
		if r.grey - r.yellow >= 6 then
			local from, to = r.yellow - 3, r.grey - 1
			local st = { spell = spell, from = from, to = to, crafts = Guide.Crafts(r, from, to) }
			for at = from + 1, to - 1 do
				local head, tail = Guide.Cut(guide, st, at)
				T.eq(head.crafts + tail.crafts, st.crafts, ("spell %d cut at %d"):format(spell, at))
				T.ok(head.crafts >= 0 and tail.crafts >= 0, "no negative part")
			end
			n = n + 1
		end
	end
	T.ok(n > 0, "recipes cut: " .. n)
	-- And on the plan: the steps cut at 75 and 150 keep the route's total crafts.
	w.SetSkill(1, 75)
	local plan = w.Route.Solve(129)
	local at75, at150 = false, false
	for _, st in ipairs(plan.steps) do
		if st.to == 75 then at75 = true end
		if st.to == 150 then at150 = true end
		T.ok(not (st.from < 75 and st.to > 75), "no step crosses 75: " .. st.from .. "-" .. st.to)
		T.ok(not (st.from < 150 and st.to > 150), "no step crosses 150: " .. st.from .. "-" .. st.to)
	end
	T.ok(at75 and at150, "steps end at the caps")
end)

T.case("rank cap: the step past 75 shows Journeyman to learn; at 150 it is Expert", function()
	w.SetSkill(70, 75)
	local plan = w.Route.Solve(129)
	local past
	for _, st in ipairs(plan.steps) do
		if st.from == 75 then past = st end
		if st.to <= 75 then T.ok(not (st.gate and st.gate.rank), "no rank gate below the cap") end
	end
	T.ok(past and past.gate and past.gate.rank, "the step from 75 has a rank gate")
	T.eq(past and past.gate.rank.name, w.ns.L["Journeyman"], "Journeyman")
	T.eq(plan.ranks[1] and plan.ranks[1].rank.cap, 75, "the first rank row lifts the 75 cap")
	w.SetSkill(150, 150)
	plan = w.Route.Solve(129)
	T.eq(plan.steps[1].gate and plan.steps[1].gate.rank and plan.steps[1].gate.rank.name, w.ns.L["Expert"], "at 150 of 150: Expert")
	w.SetSkill(150, 225)
	plan = w.Route.Solve(129)
	T.ok(not (plan.steps[1].gate and plan.steps[1].gate.rank), "with Expert learned: no gate at 150")
end)

T.case("level gate: a rank the level can't learn yet says the level", function()
	local rank = { skill = 125, cap = 150, level = 20, kind = "trainer" }
	local short = Guide.LevelShort(rank, 140, 15)
	T.eq(short and short.need, 20, "needs level 20")
	T.eq(short and short.have, 15, "has 15")
	T.eq(Guide.LevelShort(rank, 140, 20), nil, "level 20: no gate")
	T.eq(Guide.LevelShort(rank, 100, 15), nil, "before the rank's skill: no gate yet")
	-- First Aid's Artisan is Triage, a level 35 quest from skill 225.
	w.level = 30
	w.SetSkill(225, 225)
	local plan = w.Route.Solve(129)
	local row = plan.ranks[1]
	T.eq(row and row.rank.name, w.ns.L["Artisan"], "the rank row: Artisan")
	T.ok(row and row.levelShort and row.levelShort.need == 35 and row.levelShort.have == 30, "the plan's rank row carries the level")
	w.level = 40
	w.SetSkill(225, 225)
	plan = w.Route.Solve(129)
	T.ok(plan.ranks[1] and not plan.ranks[1].levelShort, "level 40: no level gate")
	-- Below 225 the quest isn't open yet: no level gate shown, though the level is short.
	w.level = 30
	w.SetSkill(210, 225)
	plan = w.Route.Solve(129)
	T.ok(plan.ranks[1] and not plan.ranks[1].levelShort, "skill 210: Triage asks 225, no level gate yet")
	w.level = 60
end)

T.case("spec filter: a specialization's recipe is out until it is held", function()
	local guide = w.RD.Build(129)
	local spell
	for id, r in pairs(guide.recipes) do
		if r.src == "trainer" and (not spell or id < spell) then spell = id end
	end
	local r = guide.recipes[spell]
	T.ok(w.RD.Allowed(guide, spell, { learned = {} }), "a trainer recipe, allowed")
	r.spec = 9788
	local ok, why = w.RD.Allowed(guide, spell, { learned = {}, specHeld = w.RS.Holds })
	T.ok(not ok, "not allowed without the specialization")
	T.eq(why, "spec", "why: spec")
	w.spells[9788] = true
	ok = w.RD.Allowed(guide, spell, { learned = {}, specHeld = w.RS.Holds })
	T.ok(ok, "allowed once held")
	w.spells[9788] = nil
	r.spec = nil
end)

return T.done()
