-- The queue hold's life (Route.QueueHeld; DDS-01 ruling 2026-12-20, director CURRENT.md "Stale queue"): a press on a
-- plan stale for another route setting or Fishing rank, out of a fight, waits for the solve; the hold ends when the
-- solve lands, fails (left alone) or a fight holds it, and never sticks on mixed or late skill reads. The old route's
-- steps never stay beside the new one's (r-1: 18238@225-300 beside 18241@225-300). Existing behavior stays for a
-- skill-up, a recipe learned, a price change, a fight and a plan left alone. Nothing queued is ever taken out.
-- Expected queues come from the solved plan or from the same presses in a world with no stale press.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local COOKING, FISHING = 185, 356
local OWN = 2540                     -- Roasted Boar Meat: the player's own entry

local function Ser(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local out = {}
	for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. Ser(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end
local function Copy(v)
	if type(v) ~= "table" then return v end
	local o = {}
	for k, x in pairs(v) do o[k] = Copy(x) end
	return o
end
local function Cook(fishing)
	local profs = { { COOKING, 1, 300 } }
	if fishing then profs[2] = { FISHING, fishing, 300 } end
	local w = RW.World{ line = COOKING, skill = 1, max = 300, professions = profs, gatherData = true, level = 60 }
	w.settings.routeGather = false
	w.PriceAll(100)
	w.Route.SetFishingRoute(true)
	w.ns.ChangedSoon = function() end
	w.Route.Forget("t")
	return w
end
local function SetFish(w, rank)
	if rank == nil then w.Unlearn(FISHING) return end
	for _, p in pairs(w.profs) do if p.line == FISHING then p.rank = rank return end end
	w.Learn(FISHING, rank, 300)
end
local function Entries(w)
	local list = {}
	for _, e in ipairs(w.Queue.List()) do
		local r = type(e.route) == "table" and e.route or nil
		list[#list + 1] = (r and ("%d@%s-%s%s%s"):format(e.spell, tostring(r.from), tostring(r.to), r.more and " more" or "",
			r.part and (" part of " .. r.part) or "") or ("%d mine"):format(e.spell)) .. " x " .. e.count
	end
	table.sort(list)
	return table.concat(list, "; ")
end
-- Route entries of two different recipes over overlapping skill (two routes mixed), as text.
local function Mixed(w)
	local bad, list = {}, w.Queue.List()
	for i, a in ipairs(list) do
		for j = i + 1, #list do
			local b = list[j]
			local ra, rb = type(a.route) == "table" and a.route, type(b.route) == "table" and b.route
			if ra and rb and not ra.part and not rb.part and not ra.more and not rb.more and a.spell ~= b.spell
				and ra.from and rb.from and ra.from < rb.to and rb.from < ra.to then
				bad[#bad + 1] = ("%d@%s-%s / %d@%s-%s"):format(a.spell, ra.from, ra.to, b.spell, rb.from, rb.to)
			end
		end
	end
	table.sort(bad)
	return table.concat(bad, "; ")
end
local function Press(w)
	return w.Route.Queue(COOKING, 300) + w.Route.QueueStep(COOKING)
end
local function Land(w)
	w.Route.Get(COOKING)
	w.Updates()
	local plan = w.Route.Get(COOKING)
	T.ok(plan ~= nil and not plan.stale, "(the solve landed)")
	return plan
end
local function Frame(w)
	for _, f in ipairs(w.frames) do
		local up = f:GetScript("OnUpdate")
		if up and f:IsShown() then up(f, 0.016) end
	end
end
local function Fight(fn)
	-- luacheck: globals InCombatLockdown (stood in for, then put back)
	local real = InCombatLockdown
	InCombatLockdown = function() return true end
	local good, err = pcall(fn)
	InCombatLockdown = real
	if not good then error(err, 0) end
end
local CHANGE = {
	gain = function(w) SetFish(w, 300) w.Fire("SKILL_LINES_CHANGED") end,
	gather = function(w) w.settings.routeGather = true w.Route.Forget("routeGather") end,
}
local START = { gain = 1, gather = 300 }
-- The reference: the same character, the change, the solve landed, then one press each.
local function Reference(kind)
	local w = Cook(START[kind])
	w.Route.Solve(COOKING)
	w.Queue.Add(OWN, 2)
	CHANGE[kind](w)
	Land(w)
	Press(w)
	return Entries(w)
end

T.case("r-1's defect: the old route's step beside the new one's (18238 beside 18241) never comes", function()
	local w = Cook(1)
	w.Route.Solve(COOKING)
	CHANGE.gain(w)
	Press(w)
	Land(w)
	Press(w)
	local has = {}
	for _, e in ipairs(w.Queue.List()) do
		local r = type(e.route) == "table" and e.route
		if r and not r.part and not r.more then has[e.spell .. "@" .. tostring(r.from) .. "-" .. tostring(r.to)] = true end
	end
	SAY("queue:", Entries(w))
	T.ok(not (has["18238@225-300"] and has["18241@225-300"]), "18238@225-300 and 18241@225-300 not both queued")
	T.eq(Mixed(w), "", "no two recipes queued over the same skill")
end)

for _, kind in ipairs({ "gain", "gather" }) do
	T.case(kind .. ": rapid presses while stale add nothing; after the solve, the same as one press", function()
		local want = Reference(kind)
		local w = Cook(START[kind])
		w.Route.Solve(COOKING)
		w.Queue.Add(OWN, 2)
		local saved = Ser(w.char.route)
		CHANGE[kind](w)
		local before = Entries(w)
		local added = 0
		for _ = 1, 5 do added = added + Press(w) end
		T.eq(added, 0, kind .. ": five presses of each while stale: nothing")
		T.eq(Entries(w), before, kind .. ": the queue as it was")
		T.eq(Ser(w.char.route), saved, kind .. ": the saved route (locks) untouched by the held presses")
		Land(w)
		for _ = 1, 3 do Press(w) end
		T.eq(Entries(w), want, kind .. ": three presses after the solve = one press with no stale press")
		T.eq(Mixed(w), "", kind .. ": no two routes mixed")
	end)
end

T.case("an interrupted solve: held while it runs, a few slices in; recovered when it lands", function()
	local want = Reference("gather")
	local w = Cook(START.gather)
	w.Route.Solve(COOKING)
	w.Queue.Add(OWN, 2)
	CHANGE.gather(w)
	w.Route.SLICE_MS = 0                 -- (one slice a frame, as test_route_bought has it)
	w.Route.Get(COOKING)                 -- (the page's ask: the solve starts)
	for _ = 1, 2 do Frame(w) end
	T.ok(w.Updating(), "(the solve still running)")
	T.eq(Press(w), 0, "pressed mid-solve: held")
	w.Queue.Add(OWN, 1)                  -- (the player's own add still works meanwhile)
	w.Updates()
	local plan = w.Route.Get(COOKING)
	T.ok(plan and not plan.stale, "(landed)")
	T.ok(Press(w) > 0, "pressed after it landed: queued")
	T.eq(Entries(w), (want:gsub(OWN .. " mine x 2", OWN .. " mine x 3")), "the same as one press with no stale press (the player's 2 + 1)")
end)

T.case("a cancelled solve (it keeps failing, left alone): the shown route is queued; recovered on the next solve", function()
	local w = Cook(START.gather)
	w.Route.Solve(COOKING)
	CHANGE.gather(w)
	-- luacheck: globals geterrorhandler (stood in for, then put back)
	local real, handler = w.Solver.Plan, geterrorhandler
	w.Solver.Plan = function() error("no solve", 0) end
	geterrorhandler = function() return function() end end
	local why
	for _ = 1, 6 do
		local _, y = w.Route.Get(COOKING)
		why = y
		if why == "failed" then break end
		w.Updates()
	end
	geterrorhandler, w.Solver.Plan = handler, real
	T.eq(why, "failed", "(left alone)")
	T.ok(Press(w) > 0, "left alone: the shown route queued, never held for good")
	w.Route.Forget("t")
	Land(w)
	T.ok(Press(w) >= 0, "(pressed again after a solve)")
	T.ok(w.Route.Get(COOKING, true).stale ~= true, "(current)")
end)

T.case("Switch: held until the new route lands, then it queues the new route's steps", function()
	local w0 = Cook(1)
	w0.Route.Solve(COOKING)
	local save = Copy(w0.char)
	local w = Cook(300)
	for k, v in pairs(save) do w.char[k] = v end
	w.Route.BETTER_BY = 0.99
	w.Route.Forget("t")
	local q = w.Route.Solve(COOKING)
	T.ok(q and q.better and q.better.saves > 0, "(an offer)")
	if not (q and q.better) then return end
	w.Queue.Add(OWN, 2)
	T.ok(w.Route.Switch(COOKING), "(switched)")
	local before = Entries(w)
	T.eq(Press(w), 0, "pressed after Switch, before the new route: nothing")
	T.eq(Entries(w), before, "the queue as it was")
	local plan = Land(w)
	T.ok(Press(w) > 0, "pressed after it landed: queued")
	local queued = {}
	for _, e in ipairs(w.Queue.List()) do queued[e.spell] = true end
	for _, st in ipairs(plan.steps) do
		if st.spell and (st.crafts or 0) > 0 then T.ok(queued[st.spell], "the new route's step " .. st.spell .. " queued") end
	end
	T.ok(Entries(w):find(OWN .. " mine x 2", 1, true) ~= nil, "the player's entry kept")
end)

T.case("a late SKILL_LINES_CHANGED: no hold before the game says so; held after; never after the solve", function()
	local w = Cook(1)
	w.Route.Solve(COOKING)
	SetFish(w, 300)                      -- (the rank moved; the event not here yet: the list read is the last one)
	T.ok(w.Route.Get(COOKING, true).stale ~= true, "(not stale yet)")
	T.ok(w.Route.QueueStep(COOKING) > 0, "before the event: queued as before")
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(Press(w), 0, "after the event, the solve not landed: held")
	Land(w)
	T.ok(Press(w) > 0, "after the solve: queued")
	w.Fire("SKILL_LINES_CHANGED")        -- (the same list again: nothing moved)
	T.ok(w.Route.QueueStep(COOKING) > 0, "the same list again: not held")
end)

T.case("the gathering list behind the professions list (two readers of the Fishing rank): the hold never sticks", function()
	for _, to in ipairs({ 300, false }) do
		local label = to and "rank 1 -> 300" or "Fishing unlearned"
		local w = Cook(1)
		w.Route.Solve(COOKING)
		SetFish(w, to or nil)
		w.ns.Character.Forget()          -- (the professions list read again; Gathering's kept answer not yet)
		T.eq(Press(w), 0, label .. ": the list read moved: held until the solve")
		Land(w)
		T.ok(w.Route.QueueStep(COOKING) > 0, label .. ": after the solve: queued (no hold left)")
		w.Fire("SKILL_LINES_CHANGED")    -- (Gathering catches up)
		local plan = w.Route.Get(COOKING, true)
		if plan and plan.stale then
			Land(w)
		end
		T.ok(Press(w) > 0 or w.Route.Get(COOKING, true).stale ~= true, label .. ": after Gathering caught up and any solve: not held")
		T.eq(w.Route.QueueHeld and w.Route.QueueHeld(COOKING) or false, false, label .. ": no hold left")
	end
end)

-- Existing behavior: a plan stale for these is queued at once, as before.
local KEEP = {
	{ "a skill-up", function(w, plan)
		for _, st in ipairs(plan.steps) do
			if st.spell and st.to - st.from >= 4 then w.SetSkill(st.from + 2, 300) return end
		end
	end },
	{ "a recipe learned", function(w, plan)
		for _, st in ipairs(plan.steps) do
			if st.spell and not w.known[st.spell] then w.Know(st.spell) return end
		end
	end },
	{ "a price change", function(w)
		for item, p in pairs(w.price) do w.price[item] = p + (item % 3) end
		w.Route.Forget("prices")
	end },
}
for _, c in ipairs(KEEP) do
	T.case("control, " .. c[1] .. ": the stale plan queued at once", function()
		local w = Cook(300)
		local plan = w.Route.Solve(COOKING)
		c[2](w, plan)
		T.ok(w.Route.Get(COOKING, true).stale, "(stale)")
		T.ok(w.Route.QueueStep(COOKING) > 0, "Queue This Step queued")
	end)
end
T.case("control, a fight: the stale plan (another setting) queued at once", function()
	local w = Cook(300)
	w.Route.Solve(COOKING)
	CHANGE.gather(w)
	Fight(function()
		local _, why = w.Route.Get(COOKING)
		T.eq(why, "combat", "(the solve waits for the fight)")
		T.ok(w.Route.QueueStep(COOKING) > 0, "Queue This Step queued")
	end)
end)

return T.done()
