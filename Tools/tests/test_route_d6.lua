-- D6 (director, 2026-12-20): a held press changes nothing. Once a new solve finishes, an explicit queue press may
-- replace overlapping entries owned by that same route under the existing rule. Manual entries, unrelated routes,
-- non-overlapping work and ambiguous ownership are kept. Switch alone never removes work.
-- One queue holds all of them: the player's own entry, another profession's route entries (a step and its part),
-- an old entry of this route over a range no new step covers, an entry of this route over a range a new step
-- overlaps, and one of this route with no range (whose step it was can't be told). Then Switch, presses while the
-- new route is worked out, the solve landing and an explicit press; a fight and a price-only change as controls.
-- The real RoutePage, plan and queue; prices are the test's own (as test_route_stale's).
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SKINNING, OTHER = 165, 393, 197

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
local function Spread(item) return 20 + (item * 7919) % 2000 end
local function Moved(by)
	return function(item) return math.floor(Spread(item) * (0.85 + 0.05 * ((item * (by * 31 + 7)) % 7))) end
end
local function Price(w, price)
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == LEATHER then
			for i = 1, #data[3], 2 do w.price[data[3][i]] = price(data[3][i]) end
		end
	end
	w.Route.Forget("prices")
end
-- Leatherworking from 1, buying: a route saved at one set of prices, kept at another, with a cheaper one offered.
local function Offered()
	local save
	for _, price in ipairs({ Spread, Moved(1) }) do
		local w = RW.World{ line = LEATHER, skill = 1, max = 75, professions = { { LEATHER, 1, 75 }, { SKINNING, 300, 300 } } }
		for k, v in pairs(Copy(save or {})) do w.char[k] = v end
		Price(w, price)
		local plan = w.Route.Solve(LEATHER)
		save = w.char
		if price ~= Spread then
			PG.Doc(w.ns)
			w.ns.Tips = { LineName = function() return "Profession" end }
			PG.Load(w.ns, "RoutePage.lua")
			T.ok(plan.better and plan.better.saves > 0, "(a saving offered)")
			return w, plan
		end
	end
end
local function Draw(w)
	local d = PG.NewDoc()
	w.ns.RoutePage.Draw(d, { redraw = function() end }, LEATHER)
	return d
end
local function Fight(fn)
	-- luacheck: globals InCombatLockdown (stood in for, then put back)
	local real = InCombatLockdown
	InCombatLockdown = function() return true end
	local good, err = pcall(fn)
	InCombatLockdown = real
	if not good then error(err, 0) end
end

-- An entry as saved, every field (sorted keys, nested tables in full).
local function Ser(v)
	if type(v) ~= "table" then return type(v) == "string" and ("%q"):format(v) or tostring(v) end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local out = {}
	for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. Ser(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end
local function Entries(w)
	local out = {}
	for i, e in ipairs(w.Queue.List()) do out[i] = Ser(e) end
	return out
end
local function Whole(w) return table.concat(Entries(w), "\n") end
local function Overlaps(r, from, to) return r.from ~= nil and r.to ~= nil and r.from < to and from < r.to end

-- The world: the plan, the offered route's step the overlapping entry is for, and the queue before anything.
-- (Picked from the offered route, plan.others.alt, the one Switch takes: a step of two skill points or more, so a
-- range one point shorter overlaps it with another end.)
local function Queued()
	local w, plan = Offered()
	local skill = w.Route.SkillOf(LEATHER) or 1
	local pick
	for _, st in ipairs(plan.others.alt.steps) do
		if st.spell and st.from >= skill and st.to - st.from >= 2 and (st.crafts or 0) > 0 and st.crafts < math.huge then pick = st break end
	end
	T.ok(pick ~= nil, "(a step of the offered route to overlap)")
	local spell = pick.spell
	-- Another profession's two recipes (the lowest ids, for a fixed pick).
	local other = {}
	for id, data in pairs(w.ns.Recipes) do
		if data[1] == OTHER then other[#other + 1] = id end
	end
	table.sort(other)
	T.ok(other[2] ~= nil, "(another profession's recipes)")
	local q = w.Queue.List()
	-- (In this order, each of this route's own before the one a press may set: the queue is read in order.)
	w.Queue.Add(spell, 3)                                                                  -- the player's own
	w.Queue.Add(other[1], 4, { route = { line = OTHER, from = 100, to = 110 } })           -- another route's step
	q[#q + 1] = { spell = other[2], count = 2, line = OTHER,                               -- and its part
		route = { line = OTHER, part = other[1], from = 100, to = 110 } }
	q[#q + 1] = { spell = spell, count = 5, line = LEATHER, route = { line = LEATHER } }   -- this route's, no range
	w.Queue.Add(spell, 6, { route = { line = LEATHER, from = 76, to = 80 } })              -- this route's, no step there
	w.Queue.Add(spell, 1, { route = { line = LEATHER, from = pick.from, to = pick.to - 1 } }) -- overlapping
	T.eq(#w.Queue.List(), 6, "(six entries)")
	local list = w.Queue.List()
	local fixed = {
		manual = Ser(list[1]), step = Ser(list[2]), part = Ser(list[3]), loose = Ser(list[4]), apart = Ser(list[5]),
	}
	return w, plan, { spell = spell, from = pick.from, to = pick.to - 1, fixed = fixed, before = Whole(w) }
end

-- What must be kept exactly, in the order it was: every entry but the overlapping one.
local KEPT = { { "manual", "the player's own entry" }, { "step", "another profession's route step" },
	{ "part", "another profession's route part" }, { "loose", "this route's entry with no range" },
	{ "apart", "this route's entry no new step overlaps" } }
local function Kept(w, f, what)
	local list, at = Entries(w), 0
	for _, k in ipairs(KEPT) do
		local found
		for i = at + 1, #list do
			if list[i] == f.fixed[k[1]] then found = i break end
		end
		T.ok(found ~= nil, what .. ": " .. k[2] .. ", kept exactly and in its order")
		at = found or at
	end
end
-- Every entry now is one of those kept, or this route's (a step, its Make n More crafts or a part).
local function OnlyThisRoute(w, f, what)
	local kept = {}
	for _, k in ipairs(KEPT) do kept[f.fixed[k[1]]] = (kept[f.fixed[k[1]]] or 0) + 1 end
	local stray = 0
	for _, e in ipairs(w.Queue.List()) do
		local s = Ser(e)
		if kept[s] and kept[s] > 0 then
			kept[s] = kept[s] - 1
		elseif not (type(e.route) == "table" and e.route.line == LEATHER and e.route.from and e.route.to) then
			stray = stray + 1
		end
	end
	T.eq(stray, 0, what .. ": nothing else added or changed outside this route's own")
end
local function Held(w, f, what)
	for n = 1, 2 do
		local press = what .. (n == 1 and "" or ", a second press")
		T.eq(w.Route.QueueStep(LEATHER), 0, press .. ": Queue This Step queues nothing")
		T.eq(w.Route.Queue(LEATHER, 300), 0, press .. ": Queue to Skill queues nothing")
		T.eq(Whole(w), f.before, press .. ": the queue as it was, every field")
	end
end
-- After the new route lands: the press queues it; only the overlapping entry of this route is set to the new step.
local function Landed(w, f, what)
	Draw(w)
	w.Updates(100000)
	local now = w.Route.Get(LEATHER)
	T.ok(now and not now.stale and not now.switched, what .. ": (the new route solved)")
	T.eq(Whole(w), f.before, what .. ": the solve landing changes nothing in the queue")
	local st
	for _, s in ipairs(now.steps) do
		if s.spell == f.spell and Overlaps(s, f.from, f.to) then st = s break end
	end
	T.ok(st ~= nil, what .. ": (a new step the old entry overlaps)")
	T.ok(w.Route.Queue(LEATHER, 300) > 0, what .. ": the explicit press queues the new route")
	Kept(w, f, what .. ", pressed")
	OnlyThisRoute(w, f, what .. ", pressed")
	local same, old = 0, 0
	for _, e in ipairs(w.Queue.List()) do
		local r = type(e.route) == "table" and e.route or nil
		if e.spell == f.spell and r and r.line == LEATHER and not r.more and not r.part then
			if r.from == st.from and r.to == st.to then
				same = same + 1
				T.eq(e.count, st.crafts, what .. ": the overlapping entry has the new step's crafts")
			elseif r.from == f.from and r.to == f.to then
				old = old + 1
			end
		end
	end
	T.eq(same, 1, what .. ": one entry for the new step (the overlapping one replaced, none beside it)")
	T.eq(old, 0, what .. ": the overlapping entry's old range is gone")
	local n = #w.Queue.List()
	w.Route.Queue(LEATHER, 300)
	T.eq(#w.Queue.List(), n, what .. ": pressed again, nothing more")
	Kept(w, f, what .. ", pressed again")
end

for _, fight in ipairs({ false, true }) do
	local how = fight and "in a fight" or "out of a fight"
	T.case("D6 " .. how .. ": Switch removes nothing, a held press changes nothing, the press after the solve sets only this route's overlapping entry", function()
		local w, _, f = Queued()
		local function Pending()
			Draw(w):Click("Switch")
			T.eq(Whole(w), f.before, "Switch alone: the queue as it was, every field")
			Held(w, f, "held")
			Draw(w)
			T.eq(Whole(w), f.before, "drawn again: the queue as it was")
		end
		if fight then
			Fight(Pending)
			w.Fire("PLAYER_REGEN_ENABLED")
			T.eq(Whole(w), f.before, "the fight over: the queue as it was")
		else
			Pending()
		end
		Landed(w, f, "landed")
	end)
end

-- Controls, no Switch: the shown plan is queued as before. A price-only change out of a fight, and a fight.
for _, c in ipairs({ { "a price change", false }, { "a price change, in a fight", true } }) do
	T.case("D6 control, " .. c[1] .. ", no Switch: the shown route is queued, everything else kept", function()
		local w, _, f = Queued()
		Price(w, Moved(4))
		T.eq(Whole(w), f.before, "the prices moved: the queue as it was")
		local function Press()
			T.eq(w.Route.Get(LEATHER, true).stale, true, "(stale)")
			T.ok(w.Route.Queue(LEATHER, 300) > 0, "the press queues the shown route")
		end
		if c[2] then Fight(Press) else Press() end
		Kept(w, f, "pressed")
		OnlyThisRoute(w, f, "pressed")
	end)
end
return T.done()
