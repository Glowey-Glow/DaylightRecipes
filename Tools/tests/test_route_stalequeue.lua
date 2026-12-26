-- 06f (batch 20261220-144123-588860; DDS-04 Round 2 question 1, DDS-01 ruling option (a)): a queue press on a plan
-- made for another route setting or Fishing rank, while its solve can run now, is refused (Route.QueueHeld), and the
-- page's Queue buttons are off with the wait tooltip. Reproduced on r-1 and core by p_stalequeue (logs
-- 22-r-1-stalequeue, 22-core-stalequeue): the stale press left the old route's steps beside the new route's
-- (gain: 18238@225-300 x120 next to 18241@225-300 x120; gather: 7751, 7755, 20916, 18241 stay). Controls: in a
-- fight the stale plan is queued as before (test_route_stale 214-225); a plan stale for a skill-up along it is
-- queued as before (Route.Step counts from the skill now). Nothing already queued is touched.
-- Fails on r-1 (the stale presses queue; the buttons are on); passes on t2-f2.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local COOKING, FISHING = 185, 356

local function Cook(fishing)
	local w = RW.World{ line = COOKING, skill = 1, max = 300, professions = { { COOKING, 1, 300 }, { FISHING, fishing, 300 } },
		gatherData = true, level = 60 }
	w.settings.routeGather = false
	w.PriceAll(100)
	w.Route.SetFishingRoute(true)
	w.ns.ChangedSoon = function() end
	w.Route.Forget("t")
	return w
end
local function SetFish(w, rank)
	for _, p in pairs(w.profs) do if p.line == FISHING then p.rank = rank end end
end
local CHANGES = {
	gain = function(w) SetFish(w, 300) w.Fire("SKILL_LINES_CHANGED") end,
	gather = function(w) w.settings.routeGather = true w.Route.Forget("routeGather") end,
}
local START = { gain = 1, gather = 300 }

local function Entries(w)
	local list, by = {}, {}
	for _, e in ipairs(w.Queue.List()) do
		local r = type(e.route) == "table" and e.route or nil
		local key = r and ("%d@%s-%s%s%s"):format(e.spell, tostring(r.from), tostring(r.to), r.more and " more" or "",
			r.part and (" part of " .. r.part) or "") or ("%d mine"):format(e.spell)
		list[#list + 1] = key .. " x " .. e.count
		by[key] = (by[key] or 0) + e.count
	end
	table.sort(list)
	return list, by
end
local function Fight(fn)
	-- luacheck: globals InCombatLockdown (stood in for, then put back)
	local real = InCombatLockdown
	InCombatLockdown = function() return true end
	local good, err = pcall(fn)
	InCombatLockdown = real
	if not good then error(err, 0) end
end
local function Page(w)
	local ns = w.ns
	if not ns.RoutePage then
		PG.Doc(ns)
		ns.Tips = { LineName = function(l) return "Line" .. l end }
		ns.Set = function() end
		ns.Calc.PriceInfo = function() return nil end
		PG.Load(ns, "RoutePage.lua")
		ns.Calc.Money = function(c) return "<" .. tostring(math.floor((c or 0) + 0.5)) .. ">" end
	end
	local d = PG.NewDoc()
	-- (mocks_page's Buttons keeps no tooltip: each button's own spec kept here, by its words.)
	local buttons = d.Buttons
	d.specs = {}
	d.Buttons = function(self, list, ...)
		for _, spec in ipairs(list) do self.specs[PG.Plain(spec.text)] = spec end
		return buttons(self, list, ...)
	end
	ns.RoutePage.Draw(d, { redraw = function() end }, COOKING)
	return d
end

-- A: solved, the change, the presses while stale, the solve lands, the presses again. B: the same without the stale
-- presses. Returns A's world, plan, what the stale presses returned, A's queue before and after them, and B's queue.
local function Run(kind, stalePress)
	local w = Cook(START[kind])
	w.Route.Solve(COOKING)
	w.Queue.Add(2540, 4)                -- the player's own entry, never touched
	CHANGES[kind](w)
	local plan = w.Route.Get(COOKING, true)
	local said = { stale = plan and plan.stale == true }
	said.before = table.concat((Entries(w)), "; ")
	if stalePress then
		said.queued = w.Route.Queue(COOKING, 300)
		said.step = w.Route.QueueStep(COOKING)
	end
	said.after = table.concat((Entries(w)), "; ")
	w.Route.Get(COOKING)
	w.Updates()
	local now = w.Route.Get(COOKING)
	said.solved = now ~= nil and not now.stale
	w.Route.Queue(COOKING, 300)
	w.Route.QueueStep(COOKING)
	return w, now, said
end
local function Case(kind)
	local a, planA, saidA = Run(kind, true)
	T.ok(saidA.stale, kind .. ": the plan is stale at the press")
	SAY(kind, "stale presses returned", saidA.queued, saidA.step)
	T.eq(saidA.queued, 0, kind .. ": Queue to Skill 300 on the stale plan: refused")
	T.eq(saidA.step, 0, kind .. ": Queue This Step on the stale plan: refused")
	T.eq(saidA.after, saidA.before, kind .. ": nothing queued and nothing taken out by the stale presses")
	local listA, byA = Entries(a)
	local steps = {}
	for _, st in ipairs(planA and planA.steps or {}) do
		if st.spell and (st.crafts or 0) > 0 then steps[#steps + 1] = st end
	end
	local orphans = {}
	for _, e in ipairs(a.Queue.List()) do
		local r = type(e.route) == "table" and e.route or nil
		if r and not r.part and not r.more then
			local found = false
			for _, s in ipairs(steps) do
				if s.spell == e.spell and r.from and r.to and r.from < s.to and s.from < r.to then found = true end
			end
			if not found then orphans[#orphans + 1] = ("%d@%s-%s x %d"):format(e.spell, tostring(r.from), tostring(r.to), e.count) end
		end
	end
	local b, _, saidB = Run(kind, false)
	T.ok(saidA.solved and saidB.solved, kind .. ": both solves landed")
	local _, byB = Entries(b)
	local extra, doubled = {}, {}
	for key, n in pairs(byA) do
		if not byB[key] then extra[#extra + 1] = key .. " x " .. n
		elseif n > byB[key] then doubled[#doubled + 1] = key .. " " .. byB[key] .. " -> " .. n end
	end
	table.sort(extra)
	table.sort(doubled)
	SAY(kind, "final queue:", table.concat(listA, "; "))
	T.eq(table.concat(extra, "; "), "", kind .. ": no entry left by the stale presses")
	T.eq(table.concat(doubled, "; "), "", kind .. ": no count doubled")
	T.eq(table.concat(orphans, "; "), "", kind .. ": no route entry of a step the current plan doesn't hold")
	T.eq(byA["2540 mine"], 4, kind .. ": the player's entry as it was")
end

T.case("Fishing 1 -> 300, page kept open: the stale plan isn't queued; the new one is once it lands", function() Case("gain") end)
T.case("Gather It Yourself turned on: the stale plan isn't queued; the new one is once it lands", function() Case("gather") end)

T.case("the page: out of a fight, Queue This Step off with the wait tooltip while the new route is worked out", function()
	local w = Cook(START.gather)
	w.Route.Solve(COOKING)
	CHANGES.gather(w)
	local d = Page(w)
	T.ok(d:Has("Updating the route..."), "(the page says a route is on its way)")
	local b = d:Button("Queue This Step")
	T.ok(b ~= nil, "Queue This Step drawn")
	T.eq(b and b.off, true, "Queue This Step off")
	local tipped = false
	local spec = d.specs["Queue This Step"]
	if spec and spec.tip then
		spec.tip({ SetText = function() end, AddLine = function(_, text) if text == "Updating the route..." then tipped = true end end })
	end
	T.ok(tipped, "its tooltip says the wait")
	w.Updates()
	local d2 = Page(w)
	local b2 = d2:Button("Queue This Step")
	T.ok(b2 and not b2.off, "on again once the route lands")
end)

T.case("control: in a fight the stale plan is queued as before (test_route_stale 214-225)", function()
	local w = Cook(START.gather)
	w.Route.Solve(COOKING)
	CHANGES.gather(w)
	Fight(function()
		local plan, why = w.Route.Get(COOKING)
		T.ok(plan and plan.stale, "(stale)")
		T.eq(why, "combat", "(the solve waits for the fight)")
		T.ok(w.Route.QueueStep(COOKING) > 0, "Queue This Step queues the route shown")
		local d = Page(w)
		local b = d:Button("Queue This Step")
		T.ok(b and not b.off, "the button on")
	end)
end)

T.case("control: a plan stale for a skill-up along it is queued as before", function()
	local w = Cook(300)
	local plan = w.Route.Solve(COOKING)
	local st
	for _, s in ipairs(plan.steps) do if s.spell and (s.crafts or 0) > 1 and s.to - s.from >= 4 then st = st or s end end
	T.ok(st ~= nil, "a step a few points long")
	if not st then return end
	w.SetSkill(st.from + 2, 300)
	T.ok(w.Route.Get(COOKING, true).stale, "(stale)")
	T.ok(w.Route.QueueStep(COOKING) > 0, "Queue This Step queues what is left of the step")
end)

return T.done()
