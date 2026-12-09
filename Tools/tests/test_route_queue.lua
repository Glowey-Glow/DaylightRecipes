-- The route's entries in the crafting queue (Queue.lua): Queue This Step adds a tagged entry; once
-- the skill passes the step's end it is gone, the current step's count follows the route, and an
-- entry the player added is never touched.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

T.case("entry trimmed on skill-up; the player's own stays", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	w.Route.Solve(129)
	local st = w.Route.Step(129)
	T.ok(st and st.spell, "a step to queue")
	T.eq(w.Route.QueueStep(129), st.crafts, "Queue This Step: its crafts")
	w.Queue.Add(st.spell, 3)
	local q = w.char.queue
	T.eq(#q, 2, "two entries: the route's and the player's")
	local mine, route
	for _, e in ipairs(q) do if e.route then route = e else mine = e end end
	T.eq(route.count, st.crafts, "the route's count")
	T.eq(route.route.to, st.to, "tagged with the step's end")
	T.eq(mine.count, 3, "the player's count")
	-- Halfway through the step: the route's count follows the re-solve.
	w.SetSkill(st.from + math.floor((st.to - st.from) / 2), 75)
	w.Fire("SKILL_LINES_CHANGED")
	w.Route.Solve(129)
	local now = w.Route.Step(129)
	T.ok(#w.Queue.List() >= 1, "read: trimmed first")
	for _, e in ipairs(w.char.queue) do
		if e.route then T.eq(e.count, math.min(route.count, now.crafts), "the route's entry: what is left") end
	end
	-- Past the step's end: gone; the player's entry as it was.
	w.SetSkill(st.to, 75)
	w.Fire("SKILL_LINES_CHANGED")
	w.Queue.List()
	T.eq(#w.char.queue, 1, "the route's entry is gone")
	T.ok(w.char.queue[1] and not w.char.queue[1].route and w.char.queue[1].count == 3, "the player's entry untouched")
end)

T.case("Queue.Trim leaves a queue with no route entries alone", function()
	local w = RW.World{ line = 129, skill = 50, max = 75 }
	w.Queue.Add(3275, 5)
	w.SetSkill(74, 75)
	T.eq(w.Queue.Trim(), false, "nothing trimmed")
	T.eq(w.char.queue[1].count, 5, "count kept")
end)

-- Review: route-tagged adds set the count, never stack: Queue to Skill N twice (or after Queue This
-- Step) needs the same materials as once.
T.case("review: Queue to Skill N pressed twice needs what pressing it once does", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local plan = w.Route.Solve(129)
	local to = plan.steps[#plan.steps].to
	for _, st in ipairs(plan.steps) do if st.spell then to = st.to end end
	w.Route.Queue(129, to)
	local once = {}
	for item, n in pairs(w.Queue.Needs()) do once[item] = type(n) == "table" and n.need or n end
	T.ok(next(once), "the queue needs something")
	w.Route.Queue(129, to)
	w.Route.QueueStep(129)
	local twice = {}
	for item, n in pairs(w.Queue.Needs()) do twice[item] = type(n) == "table" and n.need or n end
	for item, n in pairs(once) do T.eq(twice[item], n, "item " .. item .. ": the same need") end
	-- The player's own adds still add up.
	w.Queue.Add(3275, 2)
	w.Queue.Add(3275, 3)
	local mine
	for _, e in ipairs(w.char.queue) do if e.spell == 3275 and not e.route then mine = e end end
	T.eq(mine and mine.count, 5, "the player's own: 2 + 3")
end)

-- Double suggestions: a step worked out again since it was queued (a new price or a cheaper route
-- moved its end) is the same step. Queue This Step again replaces its entry: the queue never holds
-- the old step's crafts and the new step's crafts of one recipe side by side.
T.case("a step re-planned with a new end: Queue This Step again replaces its entry", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	w.Route.Solve(129)
	local st = w.Route.Step(129)
	w.Route.QueueStep(129)
	T.eq(#w.char.queue, 1, "one entry")
	T.eq(w.char.queue[1].route.from, st.from, "tagged with the step's start too")
	-- (The kept route's current step, as a re-solve would hand it out: 4 points longer.)
	local plan = w.Route.Get(129, true)
	local cur
	for _, s in ipairs(plan.steps) do if s.spell == st.spell then cur = s break end end
	cur.to, cur.crafts = cur.to + 4, cur.crafts + 4
	w.Route.QueueStep(129)
	local n, e = 0, nil
	for _, x in ipairs(w.char.queue) do
		if x.spell == st.spell then n, e = n + 1, x end
	end
	T.eq(n, 1, "still one entry for the recipe")
	T.eq(e.count, cur.crafts, "with the new step's crafts")
	T.eq(e.route.to, cur.to, "and its new end")
	-- Two steps of one recipe that don't overlap (a run split at a rank's cap, or a recipe used
	-- again later) stay two entries.
	w.Queue.Add(st.spell, 5, { route = { line = 129, from = cur.to + 10, to = cur.to + 15 } })
	n = 0
	for _, x in ipairs(w.char.queue) do if x.spell == st.spell then n = n + 1 end end
	T.eq(n, 2, "a later step of the same recipe: its own entry")
end)

return T.done()
