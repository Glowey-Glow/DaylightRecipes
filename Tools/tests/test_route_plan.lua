-- The route's plan (RoutePlan.lua) as a page reads it: unpriced materials listed (never priced as
-- something else), "Exact" only with steps and every price exact, the cheaper route offered with what
-- it saves (the shown route kept under 10%), progress read from the skill, a made material costed
-- once (in the step that makes it), nothing saved under the old guide's keys, and a tooltip never
-- starting a solve.
-- luacheck: read globals T ADDON_ROOT
-- luacheck: globals InCombatLockdown
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

T.case("unpriced materials: listed, counted, never in an amount", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	-- Nothing priced but the first recipe's second material (when it has one).
	local plan = w.Route.Solve(129)
	T.ok(#plan.steps > 0, "a route without any price")
	local seen = {}
	for _, st in ipairs(plan.steps) do
		if st.perCraft then
			T.eq(st.perCraft.cost, 0, "per craft: nothing priced, nothing summed")
			T.eq(st.perCraft.exact, false, "per craft: not exact")
			T.eq(st.all.exact, false, "in all: not exact")
			for _, m in ipairs(st.perCraft.mats) do
				if not m[3] then
					local listed = false
					for _, id in ipairs(st.perCraft.unpriced) do if id == m[1] then listed = true end end
					T.ok(listed, "item " .. m[1] .. " listed as unpriced")
					seen[m[1]] = true
				end
			end
		end
	end
	local n = 0
	for _ in pairs(seen) do n = n + 1 end
	T.eq(plan.total.unpriced, n, "the total counts each item once")
	T.eq(plan.total.exact, false, "the total is not exact")
	T.eq(plan.total.cost, 0, "and adds nothing for them")
	-- Priced, but over three days old: listed as old, never a price.
	for item in pairs(seen) do w.price[item], w.grade[item] = 10, "old" end
	w.Route.Forget("test")
	plan = w.Route.Solve(129)
	T.eq(plan.total.old, n, "old: counted")
	T.eq(plan.total.unpriced, 0, "old is not unpriced")
	T.eq(plan.total.cost, 0, "old: no amount")
	T.eq(plan.total.exact, false, "old: not exact")
	local one = next(seen)
	w.grade[one] = "fresh"
	w.Route.Forget("test")
	plan = w.Route.Solve(129)
	T.eq(plan.total.old, n - 1, "one fresh again")
	T.ok(plan.total.cost > 0, "its amount counted")
end)

T.case("exact: only with steps, and only when every price is exact", function()
	local w = RW.World{ line = 129, skill = 300, max = 300 }
	local plan = w.Route.Solve(129)
	T.eq(#plan.steps, 0, "at 300: no steps")
	T.eq(plan.total.exact, false, "no steps: not exact")
	w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	plan = w.Route.Solve(129)
	T.eq(plan.total.exact, false, "estimates: not exact")
	for item in pairs(w.price) do w.grade[item] = "exact" end
	w.Route.Forget("test")
	plan = w.Route.Solve(129)
	T.eq(plan.total.exact, true, "every price checked: exact")
end)

-- A made-up profession of two recipes for the same points (A for the first, B the other).
local function TwoWay(w)
	local function R(item) return { learn = 1, yellow = 50, green = 60, grey = 70, ups = 1, src = "trainer", step = true,
		reagents = { { item, 1 } }, npcs = {}, fee = 0 } end
	local g = { recipes = { [9000001] = R(9101), [9000002] = R(9102) }, items = {}, prep = {}, craftOnly = {},
		ranks = {}, npcs = {}, side = "A" }
	w.RD.Build = function() return g end
	return g
end

T.case("the current step stays after a price drop (PL's Plan.Locks: the step under way)", function()
	local w = RW.World{ line = 129, skill = 1, max = 300 }
	TwoWay(w)
	w.price[9101], w.price[9102] = 100, 105
	local plan = w.Route.Solve(129)
	T.eq(plan.steps[1].spell, 9000001, "A is cheaper: A")
	w.price[9101] = 1000   -- B is now 90% cheaper
	w.Route.Forget("prices")
	plan = w.Route.Solve(129)
	T.eq(plan.steps[1].spell, 9000001, "the step being crafted is kept")
	T.ok(plan.steps[1].locked, "and marked locked")
end)

-- A made-up profession: C opens the route (points 1-20), then D or E (the same points, 20 on).
local function ThreeWay(w)
	local function R(item, learn, yellow, green, grey)
		return { learn = learn, yellow = yellow, green = green, grey = grey, ups = 1, src = "trainer", step = true,
			reagents = { { item, 1 } }, npcs = {}, fee = 0 }
	end
	local g = { recipes = { [9000003] = R(9103, 1, 15, 18, 20), [9000001] = R(9101, 20, 70, 80, 90),
		[9000002] = R(9102, 20, 70, 80, 90) }, items = {}, prep = {}, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
	w.RD.Build = function() return g end
	return g
end
local function After(plan, spell)
	for i, st in ipairs(plan.steps) do if i > 1 and st.spell == spell then return st end end
end

T.case("a later step stays unless one is 10% cheaper; the saving is offered", function()
	local w = RW.World{ line = 129, skill = 1, max = 300 }
	ThreeWay(w)
	w.price[9103], w.price[9101], w.price[9102] = 10, 100, 105
	local plan = w.Route.Solve(129)
	T.eq(plan.steps[1].spell, 9000003, "C first")
	T.ok(After(plan, 9000001), "then D (cheaper)")
	T.eq(plan.better, nil, "nothing better")
	w.price[9102] = 95
	w.Route.Forget("prices")
	plan = w.Route.Solve(129)
	T.ok(After(plan, 9000001) and not After(plan, 9000002), "E 5% cheaper: D kept")
	T.ok(plan.better and plan.better.saves > 0, "the saving offered")
	local want = plan.total.cost
	T.ok(w.Route.Switch(129), "Switch takes it")
	plan = w.Route.Solve(129)
	T.ok(After(plan, 9000002), "after Switch: E")
	T.ok(plan.total.cost < want, "and it costs less")
	w.price[9101] = 10
	w.Route.Forget("prices")
	plan = w.Route.Solve(129)
	T.ok(After(plan, 9000001), "D 90% cheaper: the later step changes")
	T.eq(plan.steps[1].spell, 9000003, "the current step never did")
	T.eq(plan.better, nil, "no saving left to offer")
end)

T.case("progress from the skill; nothing under the old guide's keys", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local plan = w.Route.Solve(129)
	local second = plan.steps[2]
	w.SetSkill(second.from + 2, 75)
	local why
	plan, why = w.Route.Get(129)
	T.eq(why, "solving", "a new skill: solving again")
	T.ok(plan and plan.stale, "the old plan meanwhile, marked stale")
	w.Updates()
	plan = w.Route.Get(129)
	T.ok(plan, "solved over frames")
	T.eq(plan.steps[1].from, second.from + 2, "the first step starts at the skill")
	T.eq(plan.skill, second.from + 2, "plan.skill")
	for _, key in ipairs({ "routeGoal", "plans", "targets" }) do T.eq(w.char[key], nil, "no " .. key) end
	T.ok(not (type(w.char.removed) == "table" and w.char.removed.guide), "no removed.guide")
	T.ok(type(w.char.route) == "table" and type(w.char.route[129]) == "table", "saved under route[line]")
	for k in pairs(w.char.route[129]) do
		T.ok(k == "committed" or k == "specPicks" or k == "soldOut", "only the route's keys: " .. k)
	end
end)

T.case("a made material: costed once, in the step that makes it", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	w.PriceAll(20)
	for _, bolt in ipairs({ 2996, 2997, 4305, 4339 }) do w.price[bolt] = 1000000 end
	local plan = w.Route.Solve(197)
	local sum, made = 0, 0
	for _, st in ipairs(plan.steps) do
		if st.all then
			sum = sum + st.all.cost
			for _, m in ipairs(st.perCraft.mats) do if m[3] then made = made + 1 end end
			T.ok(st.perCraft.cost < 1000000, "per craft never prices a bolt the route makes (" .. tostring(st.spell) .. ")")
		end
	end
	T.ok(made > 0, "the route makes its bolts")
	T.eq(plan.total.cost, sum, "the total is the steps' sum")
end)

T.case("a tooltip never solves", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local v = w.Route.version
	local plan, why = w.Route.Get(129, true)
	T.eq(plan, nil, "cached only: no plan")
	T.eq(why, "stale", "why")
	T.eq(w.Route.Step(129), nil, "Route.Step: nothing")
	T.eq(next(w.Route.Needs()), nil, "Route.Needs: nothing")
	T.ok(not w.Updating(), "no solve started")
	T.eq(w.Route.version, v, "nothing solved")
	local _, why2 = w.Route.Get(129)
	T.eq(why2, "solving", "the page asks: solving")
	T.ok(w.Updating(), "spread over frames")
	local frames = w.Updates()
	T.ok(frames >= 1, "it took " .. frames .. " frames, then stopped")
	T.ok(w.Route.Get(129, true), "then the tooltip has it")
	T.ok(w.Route.Step(129), "and the step")
end)

T.case("in a fight: no solve starts", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	local real = InCombatLockdown
	InCombatLockdown = function() return true end
	local plan, why = w.Route.Get(129)
	T.eq(plan, nil, "no plan")
	T.eq(why, "combat", "why: combat")
	T.ok(not w.Updating(), "nothing running")
	InCombatLockdown = real
end)

-- 2026-12-10 audit: 5.0.1 marked the best recipe in every list from the start; since 5.2.0 the mark
-- (Route.Step, cache only) stayed blank after every login until the Route tab was opened. The list
-- now warms the route once per line (Route.Warm), out of a fight, and a cache-only ask with nothing
-- kept no longer builds the context.
T.case("the list's mark: the route warms once per line, never in a fight", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	T.ok(type(w.Route.Warm) == "function", "Route.Warm exists")
	local real = InCombatLockdown
	InCombatLockdown = function() return true end
	w.Route.Warm(129)
	T.ok(not w.Updating(), "in a fight: nothing starts")
	InCombatLockdown = real
	w.Route.Warm(129)
	T.ok(w.Updating(), "out of one: the solve starts, over frames")
	w.Updates()
	T.ok(w.Route.Step(129), "then the list has its step without the Route tab")
	local v = w.Route.version
	w.Route.Forget("test")
	w.Route.Warm(129)
	T.ok(not w.Updating(), "once per line per session: a second warm starts nothing")
	T.ok(w.Route.version >= v, "(version only grows)")
end)

-- ---- B: the route mark goes missing (2026-12-18) -------------------------------------------------
-- Two professions, Plan for Enchanting off, both priced.
local function TwoLines()
	local w = RW.World{ line = 197, skill = 1, max = 300, professions = { { 197, 1, 300 }, { 202, 1, 300 } } }
	w.settings.routeEnchant = false
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == 197 or data[1] == 202 then
			for i = 1, #data[3], 2 do w.price[data[3][i]] = w.price[data[3][i]] or 10 end
		end
	end
	w.Route.Forget("test")
	return w
end
-- One frame, one slice of the solve (w.Updates plays to the end).
local function Frame(w)
	local was = w.Route.SLICE_MS
	w.Route.SLICE_MS = 0
	for _, f in ipairs(w.frames) do
		local up = f:GetScript("OnUpdate")
		if up and f:IsShown() then up(f, 0.016) end
	end
	w.Route.SLICE_MS = was
end
-- The list drawn again `n` times, each solve played to its end.
local function Redraw(w, line, n)
	for _ = 1, n or 3 do
		w.Route.Warm(line)
		w.Updates(100000)
	end
end
-- (Both put the game's function back even when a check inside fails.)
local function Fighting(fn)
	local real = InCombatLockdown
	InCombatLockdown = function() return true end
	local ok, err = pcall(fn)
	InCombatLockdown = real
	if not ok then error(err, 0) end
end
local function Reporting(fn)
	local was, reported = rawget(_G, "geterrorhandler"), {}
	rawset(_G, "geterrorhandler", function() return function(e) reported[#reported + 1] = tostring(e) end end)
	local ok, err = pcall(fn, reported)
	rawset(_G, "geterrorhandler", was)
	if not ok then error(err, 0) end
	return reported
end
-- The solver failing until `state.ok`; state.n counts the solves.
local function Breaking(w)
	local real, state = w.Solver.Plan, { n = 0, ok = false }
	w.Solver.Plan = function(...)
		state.n = state.n + 1
		if not state.ok then error("forced solve failure") end
		return real(...)
	end
	return state
end
-- The open Route tab drawn `n` times, each solve played to its end.
local function Asks(w, line, n)
	for _ = 1, n do
		w.Route.Get(line)
		w.Updates(100000)
	end
end
local MOST_TRIES = 2   -- (director's rule: 2 failed solves a line while nothing changes, the list and the tab together)

T.case("B1: a second list opened mid-solve: both lists get their step", function()
	local w = TwoLines()
	w.Route.Warm(197)
	Frame(w)
	T.ok(w.Updating(), "(197's solve is under way)")
	w.Route.Warm(202)
	w.Updates(100000)
	T.ok(w.Route.Get(197, true), "the list's ask never displaced the running solve")
	Redraw(w, 202)
	Redraw(w, 197)
	T.ok(w.Route.Step(197), "Tailoring's step, no Route tab")
	T.ok(w.Route.Step(202), "Engineering's step, no Route tab")
end)

T.case("B1: the Route tab interrupts a warm; the first list still gets its step", function()
	local w = TwoLines()
	w.Route.Warm(197)
	Frame(w)
	T.ok(w.Updating(), "(197's solve is under way)")
	w.Route.Get(202)
	w.Updates(100000)
	T.ok(w.Route.Get(202, true), "the Route tab's line is solved")
	Redraw(w, 197)
	T.ok(w.Route.Step(197), "the interrupted line has its step")
end)

T.case("B1: list work never displaces the Route tab's solve", function()
	local w = TwoLines()
	w.Route.Get(197)
	Frame(w)
	T.ok(w.Updating(), "(the tab's solve is under way)")
	for _ = 1, 20 do w.Route.Warm(202) end
	w.Updates(100000)
	T.ok(w.Route.Get(197, true), "the tab's line is solved")
	Redraw(w, 202)
	T.ok(w.Route.Step(202), "20 busy asks used up nothing: the list's line follows")
end)

T.case("B3: a solve that always errors is tried a few times, and reported", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local state = Breaking(w)
	local reported = Reporting(function() Redraw(w, 129, 20) end)
	T.ok(state.n >= 1, "tried")
	T.ok(state.n <= MOST_TRIES, "20 redraws: " .. state.n .. " solves")
	T.ok(#reported >= 1, "the error reached the game's handler")
	T.ok(reported[1] and reported[1]:find("forced solve failure", 1, true), "its own text: " .. tostring(reported[1]))
	T.ok(not w.Updating(), "nothing left running")
end)

T.case("B3: after the errors, a skill point lets the list try again", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local state = Breaking(w)
	Reporting(function() Redraw(w, 129, 20) end)
	state.ok = true
	w.SetSkill(2, 75)
	Redraw(w, 129)
	T.ok(w.Route.Step(129), "the mark is back")
end)

T.case("B3: after the errors, opening the Route tab is no retry; a setting or price change is", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local state = Breaking(w)
	Reporting(function() Redraw(w, 129, 20) end)
	state.ok = true
	local n = state.n
	local plan, why = w.Route.Get(129)
	w.Updates(100000)
	T.eq(plan, nil, "left alone")
	T.eq(why, "failed", "why")
	T.eq(state.n, n, "opening the tab is no retry")
	w.Route.Forget("test")
	w.Route.Get(129)
	w.Updates(100000)
	T.ok(w.Route.Step(129), "a setting or price change: solved")
end)

T.case("B3: the Route tab drawn 20 times over a failing solve: 2 solves, 2 reports", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local state = Breaking(w)
	local reported = Reporting(function() Asks(w, 129, 20) end)
	T.eq(state.n, 2, "solves")
	T.eq(#reported, 2, "reports")
	T.ok(not w.Updating(), "nothing left running")
	local plan, why = w.Route.Get(129)
	T.eq(plan, nil, "no plan")
	T.eq(why, "failed", "why")
end)

T.case("B3: the list and the Route tab share the 2 tries, whichever asks first", function()
	for _, first in ipairs({ "list", "tab" }) do
		local w = RW.World{ line = 129, skill = 1, max = 75 }
		w.PriceAll(10)
		local state = Breaking(w)
		Reporting(function()
			if first == "list" then Redraw(w, 129, 1) else Asks(w, 129, 1) end
			T.eq(state.n, 1, first .. " first: one try")
			if first == "list" then Asks(w, 129, 1) else Redraw(w, 129, 1) end
			T.eq(state.n, 2, first .. " first: the other takes the second")
			Redraw(w, 129, 20)
			Asks(w, 129, 20)
		end)
		T.eq(state.n, 2, first .. " first: no third from either")
	end
end)

T.case("B3: a bag change grants no try", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local state = Breaking(w)
	Reporting(function()
		Asks(w, 129, 20)
		for _ = 1, 5 do
			w.ns.Store.version = w.ns.Store.version + 1
			Redraw(w, 129, 2)
			Asks(w, 129, 2)
		end
	end)
	T.eq(state.n, 2, "5 bag reads later: still 2 solves")
end)

-- (F3. The game fires it with nothing changed too. The skill is moved here without w.SetSkill, which
-- forgets the route and the prices itself.)
T.case("B3: the skill list event alone grants no try; a skill point with it does", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local state = Breaking(w)
	Reporting(function()
		Asks(w, 129, 20)
		T.eq(state.n, 2, "2 solves")
		for _ = 1, 5 do
			w.Fire("SKILL_LINES_CHANGED")
			Redraw(w, 129, 2)
			Asks(w, 129, 2)
		end
		T.eq(state.n, 2, "5 events, the same skill: still 2")
		w.Learn(129, 2, 75)
		w.ns.state.skill = 2
		w.Fire("SKILL_LINES_CHANGED")
		Asks(w, 129, 20)
		T.eq(state.n, 4, "skill 2: 2 more, no further")
	end)
end)

T.case("B3: each real change grants 2 more tries: a setting, prices, the data, a profession learned", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local state = Breaking(w)
	local changes = {
		{ "a setting", function() w.Route.Forget("settings") end },
		{ "prices", function() w.Calc.Forget() end },
		{ "the data", function() w.RD.Forget() end },
		{ "a profession learned", function() w.Learn(197, 1, 75) w.Fire("SKILL_LINES_CHANGED") end },
	}
	Reporting(function()
		Asks(w, 129, 20)
		T.eq(state.n, 2, "2 solves")
		for i, c in ipairs(changes) do
			c[2]()
			Asks(w, 129, 20)
			T.eq(state.n, 2 + 2 * i, "after " .. c[1])
		end
	end)
end)

T.case("B3: a kept plan whose next solves fail is still given, not marked as updating, why failed", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local state = Breaking(w)
	state.ok = true
	local plan = w.Route.Solve(129)
	state.n, state.ok = 0, false
	w.Route.Forget("test")
	Reporting(function() Asks(w, 129, 20) end)
	T.eq(state.n, 2, "2 solves")
	local got, why = w.Route.Get(129)
	T.ok(plan ~= nil and got == plan, "the last plan")
	T.eq(why, "failed", "why")
	T.ok(not got.stale, "no solve is coming: not stale")
end)

T.case("B3: a fight's end alone starts the line the list asked for in it", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	Fighting(function()
		w.Route.Warm(129)
		T.ok(not w.Updating(), "nothing starts in the fight")
	end)
	w.Fire("PLAYER_REGEN_ENABLED")
	T.ok(w.Updating(), "started, no redraw")
	w.Updates(100000)
	T.ok(w.Route.Step(129), "its step")
end)

T.case("B3: 20 asks in a fight use up nothing", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	Fighting(function()
		for _ = 1, 20 do w.Route.Warm(129) end
		T.ok(not w.Updating(), "nothing starts in a fight")
	end)
	Redraw(w, 129)
	T.ok(w.Route.Step(129), "after it: the step")
end)

T.case("B: a fight mid-solve pauses it; its end resumes it", function()
	local w = TwoLines()
	w.Route.Warm(197)
	Frame(w)
	T.ok(w.Updating(), "(under way)")
	Fighting(function()
		Frame(w)
		T.ok(not w.Updating(), "paused: no OnUpdate left")
		T.eq(w.Route.Get(197, true), nil, "nothing kept yet")
		w.Route.Warm(197)
		T.ok(not w.Updating(), "a redraw in the fight starts nothing")
	end)
	w.Fire("PLAYER_REGEN_ENABLED")
	T.ok(w.Updating(), "resumed")
	w.Updates(100000)
	T.ok(w.Route.Step(197), "solved")
end)

T.case("B: a finished plan is warmed once, however often the list draws", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local state = Breaking(w)
	state.ok = true
	Redraw(w, 129, 20)
	T.ok(w.Route.Step(129), "its step")
	T.eq(state.n, 1, "one solve for 20 redraws")
end)

-- ---- Review fixes ------------------------------------------------------------------------------

-- Two steps buying the same material share one ladder: the second buys from where the first stopped.
T.case("review: two steps sharing a material cost what one purchase of both would", function()
	local w = RW.World{ line = 129, skill = 1, max = 300 }
	local g = ThreeWay(w)
	g.recipes[9000003].reagents = { { 9101, 1 } }   -- C and D both take 9101
	g.recipes[9000002] = nil
	w.price[9101] = 100
	-- The ladder: 5 at 1s, then 100 at 2s (all exact).
	local function Ladder(n)
		return 100 * math.min(n, 5) + 200 * math.max(0, math.min(n, 105) - 5)
	end
	w.Calc.PlanCost = function(item, n)
		if item ~= 9101 then return nil, false, "none" end
		return Ladder(n or 1), true, "exact", "auction"
	end
	local plan = w.Route.Solve(129)
	local need, sum, steps = 0, 0, 0
	for _, st in ipairs(plan.steps) do
		if st.all and st.all.need[9101] then
			need = need + st.all.need[9101]
			sum = sum + st.all.cost
			steps = steps + 1
		end
	end
	T.ok(steps >= 2, "two steps buy it (" .. steps .. ")")
	T.ok(need > 5, "more than the cheap five in all")
	T.eq(sum, Ladder(need), "the steps' sum is one purchase of " .. need)
	T.eq(plan.total.cost, Ladder(need), "and so is the total")
end)

-- A material the route makes is in its consumer's per-craft cost, at the maker step's own cost.
T.case("review: a route-made material is in the per-craft cost at its maker's cost", function()
	local w = RW.World{ line = 197, skill = 1, max = 300 }
	w.PriceAll(20)
	for _, bolt in ipairs({ 2996, 2997, 4305, 4339 }) do w.price[bolt] = 1000000 end
	local plan = w.Route.Solve(197)
	local guide = w.RD.Build(197)
	local unit = {}
	local checked = 0
	for _, st in ipairs(plan.steps) do
		local r = st.spell and guide.recipes[st.spell]
		if r and st.perCraft then
			local want, made = 0, false
			for _, m in ipairs(st.perCraft.mats) do
				if m[3] then
					made = true
					if unit[m[1]] then want = want + unit[m[1]] * m[2] else want = nil break end
				elseif want then
					want = want + (w.price[m[1]] or 0) * m[2]
				end
			end
			if made and want then
				T.ok(math.abs(st.perCraft.cost - want) < 0.5, "step " .. st.spell .. ": per craft " .. st.perCraft.cost .. " = " .. want)
				checked = checked + 1
			end
			if r.makes and st.all and (st.crafts or 0) > 0 and not unit[r.makes] then
				-- (A step with Make n More makes its extra crafts too, at the same cost each.)
				local crafts = st.crafts + (st.makeMore and st.makeMore.crafts or 0)
				unit[r.makes] = st.all.cost / (crafts * (r.yield or 1))
			end
		end
	end
	T.ok(checked > 0, "a step that uses a made bolt was checked")
end)

-- The kept route's steps are cut at a rank's cap as a fresh solve's are (a book rank rides nothing).
T.case("review: a kept step over a pending rank's cap is shown in two parts", function()
	local w = RW.World{ line = 129, skill = 140, max = 150 }
	local X = 9000010
	local g = { recipes = { [X] = { learn = 100, yellow = 170, green = 180, grey = 200, ups = 1, src = "trainer", step = true,
		reagents = { { 9101, 1 } }, npcs = {}, fee = 0 } }, items = {}, prep = {}, craftOnly = {},
		ranks = { { name = "Expert", kind = "book", skill = 125, cap = 150, fee = 0 } }, npcs = {}, side = "A" }
	w.RD.Build = function() return g end
	w.price[9101] = 100
	w.Know(X)
	w.char.route = { [129] = { committed = { b = { steps = { { 140, 200, X } }, skill = 140 } } } }
	local plan = w.Route.Solve(129)
	local parts = {}
	for _, st in ipairs(plan.steps) do if st.spell == X then parts[#parts + 1] = st end end
	T.eq(#parts, 2, "two parts")
	T.eq(parts[1] and parts[1].to, 150, "the first ends at the cap")
	T.eq(parts[2] and parts[2].from, 150, "the second starts there")
	local row = plan.ranks[1]
	T.ok(row and row.before == 2, "the rank row between them")
	local whole = w.Guide.Crafts(g.recipes[X], 140, 200)
	T.eq((parts[1].crafts or 0) + (parts[2].crafts or 0), whole, "the parts sum to the step's count")
end)

-- Cached readers keep the kept route after a skill-up (the list mark, tooltips, the queue).
T.case("review: a skill point later, Route.Step still answers from the kept route", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	local plan = w.Route.Solve(129)
	local first = plan.steps[1]
	w.SetSkill(first.from + 1, 75)
	local cached, why = w.Route.Get(129, true)
	T.ok(cached, "the kept plan, cached")
	T.eq(why, "stale", "marked stale")
	T.ok(cached.stale, "plan.stale")
	local st = w.Route.Step(129)
	T.ok(st and st.spell == first.spell, "the step, not nil")
	T.eq(st.from, first.from + 1, "counted from the skill now")
	T.ok(not w.Updating(), "no solve started by the cached read")
	-- Past the first step: the next one.
	w.SetSkill(first.to, 75)
	st = w.Route.Step(129)
	T.ok(st and st.from >= first.to, "the step after it")
	T.ok(next(w.Route.Needs()) ~= nil, "Route.Needs still answers")
end)

T.case("5.2.0 keep for later: a step making what later steps use; how many of its crafts give points", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	local guide = { recipes = {
		[1] = { makes = 500, yield = 1, reagents = { { 2589, 2 } }, learn = 1, yellow = 20, grey = 40 },
		[2] = { makes = 600, reagents = { { 500, 3 } } },
		[3] = { makes = 700, reagents = { { 500, 1 }, { 2589, 1 } } },
	} }
	local steps = {
		{ spell = 1, from = 10, to = 15, crafts = 20 },
		{ spell = 2, from = 15, to = 20, crafts = 4 },
		{ spell = 3, from = 20, to = 25, crafts = 5 },
	}
	w.Route.Keep(guide, steps)
	T.ok(steps[1].keep, "the maker keeps some")
	T.eq(steps[1].keep.count, 3 * 4 + 1 * 5, "what the two later steps use")
	T.eq(table.concat(steps[1].keep.spells, ","), "2,3", "for those recipes")
	T.ok(steps[1].ups and steps[1].ups < 20, "fewer crafts give points: " .. tostring(steps[1].ups))
	T.eq(steps[2].keep, nil, "a step whose make nothing later uses: nothing kept")
end)

T.case("5.2.0 Route.Later: the later steps' recipes, not the current one's; the kept plan only", function()
	local w = RW.World{ line = 129, skill = 1, max = 75 }
	w.PriceAll(10)
	T.eq(next(w.Route.Later(129)), nil, "nothing worked out: nothing")
	local plan = w.Route.Solve(129)
	local first = plan.steps[1].spell
	local later = w.Route.Later(129)
	T.eq(later[first], nil, "the current step's recipe: not faint")
	local n, want = 0, {}
	for _, st in ipairs(plan.steps) do if st.spell and st.spell ~= first then want[st.spell] = true end end
	for spell in pairs(later) do n = n + 1 T.ok(want[spell], "a later step's recipe") end
	for spell in pairs(want) do T.ok(later[spell], "each later recipe marked") end
	T.ok(n > 0, "some later steps")
end)

-- A price over three days old steers no more than none: a fresh dearer material wins.
T.case("review: an old cheap material does not win the route over a fresh one", function()
	local w = RW.World{ line = 129, skill = 1, max = 300 }
	TwoWay(w)
	w.price[9101], w.grade[9101] = 1, "old"
	w.price[9102] = 100
	local plan = w.Route.Solve(129)
	T.eq(plan.steps[1].spell, 9000002, "the fresh one (B), not the weeks-old cheap one")
end)

-- Rank fees and requirements from Ranks.lua as the route shows them (the 2026-12-08 facts check:
-- wow-professions.com's Forever guides and ForeverDB.net's ladder agree).
T.case("rank rows: Leatherworking's Expert and Artisan fees, in the training total", function()
	local w = RW.World{ line = 165, skill = 120, max = 150 }
	local plan = w.Route.Solve(165)
	local fee, training = {}, plan.total and plan.total.training or 0
	for _, row in ipairs(plan.ranks or {}) do fee[row.rank.name] = row.rank.fee end
	T.eq(fee[w.ns.L["Expert"]], 5000, "Train Expert: 50s (was no fee)")
	T.eq(fee[w.ns.L["Artisan"]], 50000, "Train Artisan: 5g (was no fee)")
	T.ok(training >= 55000, "Training to the top counts both: " .. training)
end)

T.case("rank rows: Cooking's Artisan quest needs 225, not 200", function()
	local w = RW.World{ line = 185, skill = 210, max = 225, level = 60 }
	local plan = w.Route.Solve(185)
	local artisan
	for _, row in ipairs(plan.ranks or {}) do
		if row.rank.name == w.ns.L["Artisan"] then artisan = row end
	end
	T.ok(artisan ~= nil, "an Artisan rank row")
	T.eq(artisan and artisan.rank.skill, 225, "Clamlette Surprise asks Cooking 225")
	T.ok(artisan and (artisan.at or 0) >= 225, "and the route never plans it below 225: " .. tostring(artisan and artisan.at))
end)

T.case("specializations: the row says the skill the group opens at, past it too", function()
	local w = RW.World{ line = 165, skill = 239, max = 300 }
	local rows = w.ns.RouteSpecs.Rows(165, 239)
	T.ok(#rows > 0, "Leatherworking's specialization offered at 239")
	T.eq(rows[1] and rows[1].opens, 225, "opens at 225 (quests 5141 and the rest)")
	T.eq(rows[1] and rows[1].at, 239, "at: the skill the route stands at, as before")
end)


-- 2026-12-14: the route world loads Data/EGLink.lua as the game does (players' own trainer windows):
-- Thick Armor Kit's Alliance trainers are Telonis and Drakk Stonehand, not Telonis alone.
T.case("the route world has EG Link's trainers: Drakk Stonehand teaches Thick Armor Kit", function()
	local w = RW.World{ side = "A", line = 165, skill = 177, max = 225 }
	w.PriceAll(10)
	local plan = w.Route.Solve(165)
	local found
	for _, st in ipairs(plan and plan.steps or {}) do
		if st.spell == 10487 and st.learn then found = st.learn end
	end
	T.ok(found ~= nil, "the Alliance route at 177 learns Thick Armor Kit")
	local ids = {}
	for _, id in ipairs(found and found.npcs or {}) do ids[id] = true end
	T.ok(ids[11097] and ids[4212], "taught by Drakk Stonehand (11097) and Telonis (4212)")
	T.ok(not ids[3007] and not ids[11098], "no Horde trainer for an Alliance route")
end)

-- TRAINER TRIPS (RouteSolver.lua, owner 2026-12-14): Alliance Leatherworking at 177 of 225, every material
-- 100. Before, the route went to a trainer at 197 for Nightscape Headband (14 points) and again at 211;
-- Thick Armor Kit carries 197-211 for less than 50% more, so that trip is left out. Artisan still rides a
-- visit.
T.case("trainer trips: Alliance Leatherworking at 177 leaves out the Nightscape Headband trip", function()
	local function Run(trips)
		local w = RW.World{ side = "A", line = 165, skill = 177, max = 225, level = 60 }
		w.PriceAll(100)
		w.ns.RouteSolver.TRIPS = trips
		return w.Route.Solve(165)
	end
	local function Trips(plan)
		local n, at = 0, {}
		for _, v in ipairs(plan.visits) do
			if not v.pattern then n = n + 1 at[v.skill] = v end
		end
		return n, at
	end
	local function Has(plan, spell)
		for _, st in ipairs(plan.steps) do if st.spell == spell then return true end end
		return false
	end
	local off, on = Run(false), Run(true)
	local nOff, nOn = Trips(off), Trips(on)
	T.ok(Has(off, 10507) and not Has(on, 10507), "Nightscape Headband (10507) only without the rule")
	T.eq(nOn, nOff - 1, "one trainer trip fewer")
	local artisan
	for _, row in ipairs(on.ranks) do if row.rank.name == "Artisan" then artisan = row end end
	T.ok(artisan and artisan.visit and not artisan.visit.pattern, "Artisan rides a trainer visit")
end)

-- Clamlette Surprise (Artisan Cooking's quest) asks 12 Giant Egg, 10 Zesty Clam Meat and 20 Alterac Swiss
-- (Ranks.lua; EG Link's quest 6610). Before 2026-12-14 Ranks.ForRoute dropped them: no row, no cost.
T.case("Artisan Cooking's quest: what it asks to bring is listed and in the training cost", function()
	local w = RW.World{ side = "A", line = 185, skill = 200, max = 225, level = 60 }
	w.PriceAll(100)
	local plan = w.Route.Solve(185)
	local row, list
	for _, r in ipairs(plan.ranks or {}) do
		if r.rank.kind == "quest" then row = r list = plan.bring and plan.bring[r] end
	end
	T.ok(row ~= nil, "the quest rank is on the route")
	T.eq(list and #list, 3, "three things to bring")
	local sum, items = 0, {}
	for _, b in ipairs(list or {}) do sum = sum + (b.cost or 0) items[b.item] = b.need end
	T.eq(items[8932], 20, "20 Alterac Swiss")
	T.ok(sum > 0, "priced")
	-- (The rank's own fee: none, it is a quest; so the route's training holds at least the materials.)
	T.ok(plan.total.training >= sum, "in Total Training Cost: " .. plan.total.training .. " >= " .. sum)
end)

-- Total Purchase Cost and what owned materials take off it, by where they came from (owner, 2026-12-15;
-- Origins.lua's ledger, oldest first): gathered, bought earlier (with what was paid), unknown. The three
-- add up to Total Purchase Cost less Still to Buy, and follow the ledger.
T.case("owned materials by origin: gathered, bought earlier, unknown add up to what is owned", function()
	local function Solve(held, ledger)
		local w = RW.World{ side = "A", line = 165, skill = 177, max = 225 }
		w.PriceAll(100)
		for item, n in pairs(held or {}) do w.held[item] = n end
		w.char.origins, w.char.originsSince = ledger, ledger and 1 or nil
		return w.Route.Solve(165)
	end
	local first = Solve()
	local st = first and first.steps[1]
	local item
	for it, n in pairs(st and st.all and st.all.need or {}) do
		if n >= 9 and (not item or it < item) then item = it end
	end
	T.ok(item ~= nil, "the first step uses a material at least 9 times")
	if not item then return end
	-- (9 owned: the 4 oldest gathered, then 3 bought at 50 copper each, then 2 the ledger does not know.)
	local plan = Solve({ [item] = 9 }, { [item] = { { "g", 4 }, { "b", 3, 50 }, { "u", 2 } } })
	local t = plan.total
	local o = t.owned
	T.ok(o.gathered > 0 and o.bought > 0 and o.unknown > 0, "gathered, bought and unknown all take some off")
	T.eq(o.gathered + o.bought + o.unknown, t.cost - t.toBuy, "and add up to Total Purchase Cost less Still to Buy")
	T.eq(o.paid, 150, "what the 3 bought ones cost: 150")
	T.eq(o.boughtN, 3, "3 bought")
	T.ok(math.abs(o.gathered - 2 * o.unknown) <= 2, "4 gathered are worth twice the 2 unknown: " .. o.gathered .. " vs " .. o.unknown)
	-- (No ledger: everything owned is unknown.)
	local none = Solve({ [item] = 9 }).total
	T.eq(none.owned.gathered + none.owned.bought, 0, "no ledger: nothing gathered or bought")
	T.eq(none.owned.unknown, none.cost - none.toBuy, "all of it unknown")
end)

-- With a price ladder (cheap listings first), the units owned in an early step keep later steps
-- costing more than what they still buy. Before 2026-12-15's fix that part was on no row: Total
-- Purchase Cost less the owned rows was not Still to Buy (release triage, finding 2).
T.case("a price ladder: the owned rows still add up to Total Purchase Cost less Still to Buy", function()
	local CHEAP = math.huge   -- (units at 100 before the ladder climbs to 300)
	local function Solve(held, ledger)
		local w = RW.World{ side = "A", line = 165, skill = 177, max = 225 }
		w.PriceAll(100)
		local flat = w.Calc.PlanCost
		w.Calc.PlanCost = function(item, n)
			local c, exact, grade, src = flat(item, n)
			if not c then return c, exact, grade, src end
			n = n or 1
			return 100 * math.min(n, CHEAP) + 300 * math.max(n - CHEAP, 0), exact, grade, src
		end
		for item, k in pairs(held or {}) do w.held[item] = k end
		w.char.origins, w.char.originsSince = ledger, ledger and 1 or nil
		return w.Route.Solve(165)
	end
	local first = Solve()
	local count, firstNeed = {}, {}
	for _, st in ipairs(first and first.steps or {}) do
		for it, k in pairs(st.all and st.all.need or {}) do
			count[it] = (count[it] or 0) + 1
			firstNeed[it] = firstNeed[it] or k
		end
	end
	local item
	for it, k in pairs(count) do if k >= 2 and firstNeed[it] >= 3 and (not item or it < item) then item = it end end
	T.ok(item ~= nil, "a material more than one step uses")
	if not item then return end
	-- (Cheap listings last one unit past the first step: the next step's cost and what it buys differ.)
	CHEAP = firstNeed[item] + 1
	local plan = Solve({ [item] = 3 }, { [item] = { { "g", 3 } } })
	local t = plan.total
	T.eq(t.owned.gathered + t.owned.bought + t.owned.unknown, t.cost - t.toBuy, "the owned rows add up")
	T.eq(t.owned.unknown, 0, "all of it gathered: nothing on Owned, Origin Unknown")
	for i, st in ipairs(plan.steps) do
		local o = st.all and st.all.owned
		if o and st.all.cost then
			T.eq(o.gathered + o.bought + o.unknown, st.all.cost - st.all.toBuy, "step " .. i .. ": adds up too")
		end
	end
end)

return T.done()
