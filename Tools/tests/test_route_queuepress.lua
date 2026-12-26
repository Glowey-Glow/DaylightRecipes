-- 06f, batch 20261220-144123-588860, track 2 (c): repeated queue presses with mixed ownership. The route's
-- entries are set, never stacked (Queue to Skill N, Queue This Step, again and again); the player's own entries
-- and Profit's (API.Queue: an entry with no route tag) keep their counts and their order; the saved route (its
-- locks) never moves for a press. Also a press across a Fishing rank change, page kept open (DDS-04 Track 2).
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local COOKING, FISHING = 185, 356

local function Ser(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local out = {}
	for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. Ser(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end
local function Cook(fishing)
	local w = RW.World{ line = COOKING, skill = 1, max = 300, professions = { { COOKING, 1, 300 }, { FISHING, fishing, 300 } },
		gatherData = true, level = 60 }
	w.PriceAll(100)
	w.Route.SetFishingRoute(true)
	w.ns.ChangedSoon = function() end
	w.Route.Forget("t")
	return w
end
-- The player's entries in order ("spell x count"), and the route's (spell@from-to x count, sorted).
local function Shape(w)
	local mine, route = {}, {}
	for _, e in ipairs(w.Queue.List()) do
		if type(e.route) == "table" then
			route[#route + 1] = ("%d@%s-%s%s%s x %d"):format(e.spell, tostring(e.route.from), tostring(e.route.to),
				e.route.more and " more" or "", e.route.part and (" part of " .. e.route.part) or "", e.count)
		else
			mine[#mine + 1] = ("%d x %d"):format(e.spell, e.count)
		end
	end
	table.sort(route)
	return table.concat(mine, ", "), table.concat(route, ", ")
end
local function Needs(w)
	local out = {}
	for item, n in pairs(w.Queue.Needs()) do out[item] = type(n) == "table" and n.need or n end
	return Ser(out)
end
-- The player's entries' places among all entries.
local function MinePlaces(w)
	local out = {}
	for i, e in ipairs(w.Queue.List()) do if type(e.route) ~= "table" then out[#out + 1] = e.spell .. "#" .. i end end
	return table.concat(out, " ")
end

T.case("Queue to Skill 300 pressed three times among the player's and Profit's entries: set once, theirs kept", function()
	local w = Cook(300)
	local plan = w.Route.Solve(COOKING)
	local first, other
	for _, st in ipairs(plan.steps) do if st.spell and (st.crafts or 0) > 0 then first = first or st.spell end end
	for id, data in pairs(w.ns.Recipes) do
		if data[1] == COOKING and id ~= first and not other then
			local used = false
			for _, st in ipairs(plan.steps) do if st.spell == id then used = true end end
			if not used then other = id end
		end
	end
	T.ok(first and other, "a route recipe and one the route doesn't use")
	w.Queue.Add(first, 2)                -- the player's, of a recipe the route queues too
	local saved = Ser(w.char.route)
	w.Route.Queue(COOKING, 300)
	w.Queue.Add(other, 3)                -- Profit's (API.Queue: no tag), after the route's
	local mine1, route1 = Shape(w)
	local need1, places1 = Needs(w), MinePlaces(w)
	SAY("after one press: mine", mine1, "| route", route1)
	for press = 2, 3 do
		w.Route.Queue(COOKING, 300)
		w.Route.QueueStep(COOKING)
		local mine, route = Shape(w)
		T.eq(mine, mine1, "press " .. press .. ": the player's and Profit's entries as they were")
		T.eq(route, route1, "press " .. press .. ": the route's entries set, not stacked")
		T.eq(Needs(w), need1, "press " .. press .. ": the same materials")
		T.eq(MinePlaces(w), places1, "press " .. press .. ": their places kept")
	end
	T.eq(mine1, ("%d x 2, %d x 3"):format(first, other), "the player's 2 and Profit's 3, in their order")
	T.eq(Ser(w.char.route), saved, "the saved route (locks) unchanged by the presses")
	-- The player's own adds still add up.
	w.Queue.Add(first, 1)
	local mine = Shape(w)
	T.eq(mine, ("%d x 3, %d x 3"):format(first, other), "the player's own: 2 + 1")
end)

-- A press while the kept plan is stale (the rank moved, the solve not run yet): what it queues, then a press
-- after the solve. The player's entries stay as they were throughout; no recipe ends up with two route entries
-- of overlapping steps.
T.case("rank 300 -> 1 with the page open: presses before and after the solve", function()
	local w = Cook(300)
	w.Route.Solve(COOKING)
	w.Queue.Add(2540, 4)
	w.Route.Queue(COOKING, 300)
	local mine0 = Shape(w)
	for _, p in pairs(w.profs) do if p.line == FISHING then p.rank = 1 end end
	w.Fire("SKILL_LINES_CHANGED")
	local plan, why = w.Route.Get(COOKING, true)
	SAY("cached ask after the event:", why or "current", "stale", plan and plan.stale)
	local added = w.Route.Queue(COOKING, 300)
	SAY("a press on the stale plan queued", added)
	w.Route.Get(COOKING)
	w.Updates()
	w.Route.Queue(COOKING, 300)
	local mine, route = Shape(w)
	SAY("after the solve and a press: route", route)
	T.eq(mine, mine0, "the player's entry as it was")
	-- No two route entries of one recipe whose steps overlap (Queue.Add's SameStep merges those).
	local bad = 0
	local list = w.Queue.List()
	for i, a in ipairs(list) do
		for j = i + 1, #list do
			local b = list[j]
			local ra, rb = type(a.route) == "table" and a.route, type(b.route) == "table" and b.route
			if ra and rb and a.spell == b.spell and not ra.part and not rb.part and (ra.more and true or false) == (rb.more and true or false)
				and ra.from and rb.from and ra.from < rb.to and rb.from < ra.to then
				bad = bad + 1
			end
		end
	end
	T.eq(bad, 0, "no recipe queued twice for overlapping steps")
end)

return T.done()
