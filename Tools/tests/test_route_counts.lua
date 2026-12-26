-- A route's crafts, solved and then restored from its own save at the same prices and skill: the same, step for step.
-- A save has each step's recipe and range only, so a step saved in parts at a rank's cap counts once, and a step whose
-- parts are made right before it counts their points again. A locked step too: a lock holds its recipe and range, never
-- a count. Real recipes.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local COOKING, ALCHEMY, TAILORING, ENGINEERING, SMITH = 185, 171, 197, 202, 164
local TUBE, GUN, TUBES, NEXT, BOLT = 4361, 3925, 3924, 9100000, 4359

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
-- o: line, skill, max, gather, seed, with (another profession at 300), known; `save`: the character's saved data.
local function World(o, save)
	local profs = { { o.line, o.skill, o.max } }
	if o.with then profs[2] = { o.with, 300, 300 } end
	local w = RW.World{ line = o.line, skill = o.skill, max = o.max, gatherData = true, professions = profs }
	for spell in pairs(w.ns.AutomaticRecipes) do if w.ns.Recipes[spell][1] == o.line then w.Know(spell) end end
	for _, spell in ipairs(o.known or {}) do w.Know(spell) end
	w.settings.routeGather = o.gather == true
	w.PriceAll(1000)
	if o.seed then
		local ids = {}
		for item in pairs(w.price) do ids[#ids + 1] = item end
		table.sort(ids)
		local x = o.seed * 7919 + 17
		for _, item in ipairs(ids) do
			x = (x * 16807) % 2147483647
			w.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647))
		end
	end
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	w.Route.Forget("test")
	return w, w.Route.Solve(o.line)
end
local function Steps(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do if st.spell then out[#out + 1] = ("%d:%d-%d x%d"):format(st.spell, st.from, st.to, st.crafts) end end
	return table.concat(out, ", ")
end
-- The steps that stand in parts: { spell, from, to, crafts of all its parts }.
local function Cut(plan)
	local out, last = {}, nil
	for _, st in ipairs(plan.steps) do
		if last and st.spell and last.spell == st.spell and last.to == st.from then
			last.to, last.crafts, last.parts = st.to, last.crafts + st.crafts, 2
		else
			last = { spell = st.spell, from = st.from, to = st.to, crafts = st.crafts, parts = 1 }
			out[#out + 1] = last
		end
	end
	local cut = {}
	for _, c in ipairs(out) do if c.spell and c.parts > 1 then cut[#cut + 1] = c end end
	return cut
end

for _, o in ipairs({
	{ "Cooking from 1, buying", line = COOKING, skill = 1, max = 75, seed = 1 },
	{ "Cooking from 1, Gather It Yourself", line = COOKING, skill = 1, max = 75, seed = 1, gather = true },
	{ "Alchemy from 60, buying", line = ALCHEMY, skill = 60, max = 75, seed = 4 },
	{ "Alchemy from 40, buying: its first step cut", line = ALCHEMY, skill = 40, max = 75, seed = 2 },
	{ "Tailoring from 40, Gather It Yourself", line = TAILORING, skill = 40, max = 75, seed = 2, gather = true },
}) do
	T.case(o[1] .. ": a step cut at a rank's cap counts once, fresh, restored and queued", function()
		local a, fresh = World(o)
		local cut = Cut(fresh)
		T.ok(#cut > 0, "(a step cut at a cap)")
		for _, max in ipairs({ o.max, 150 }) do           -- (150: the next rank learned since)
			local p = Copy(o)
			p.max = max
			local w, kept = World(p, a.char)
			if max == o.max then T.eq(Steps(kept), Steps(fresh), "restored") end
			local by = {}
			for _, st in ipairs(kept.steps) do
				if st.spell then by[st.spell] = (by[st.spell] or 0) + st.crafts end
			end
			for _, c in ipairs(cut) do
				T.eq(by[c.spell], w.Guide.Crafts(w.Route.Kept(o.line).ctx.guide.recipes[c.spell], c.from, c.to), "cap " .. max .. ": " .. c.spell .. " from " .. c.from .. " to " .. c.to)
			end
			w.Queue.Clear()
			w.Route.Queue(o.line, 300)
			local queued = {}
			for _, e in ipairs(w.Queue.List()) do if not (e.route and e.route.part) then queued[e.spell] = (queued[e.spell] or 0) + e.count end end
			for _, c in ipairs(cut) do T.eq(queued[c.spell], by[c.spell], "cap " .. max .. ": " .. c.spell .. " queued") end
		end
	end)
end

-- Bolts are made first for the second step, Woolen Cape 75-77: the Bolts' own point leaves one Cape to make.
T.case("Tailoring from 53, Gather It Yourself: a later step's parts' points count again when restored", function()
	local o = { line = TAILORING, skill = 53, max = 75, gather = true, seed = 1, with = 393 }
	local a, fresh = World(o)
	local st = fresh.steps[2]
	local full = st.spell and a.Guide.Crafts(a.Route.Kept(TAILORING).ctx.guide.recipes[st.spell], st.from, st.to)
	T.ok(full and st.crafts < full, "(fewer than its range alone takes)")
	local _, kept = World(o, a.char)
	T.eq(kept.steps[2].locked, nil, "(not locked)")
	T.eq(Steps(kept), Steps(fresh), "restored")
end)

-- A saved Engineering route of these steps, whatever is cheaper (BETTER_BY): Rough Boomsticks take a Copper Tube each.
-- NEXT, a made-up recipe with no material, gives the points after them.
-- o.bolts: Handful of Copper Bolts held. o.save: a character's saved data instead of `steps`. o.only: the save ends with
-- `steps`, and the solve goes on with Boomsticks alone up to 75 (NEXT from there), a Copper Tube giving points only up
-- to 60: so the step is locked in part, and no step of tubes stands between.
-- The plan's steps, and the world.
local function Guns(steps, skill, held, buy, noPrice, o)
	o = o or {}
	local w = RW.World{ line = ENGINEERING, skill = skill, max = 75, gatherData = true, professions = { { ENGINEERING, skill, 75 }, { 186, 300, 300 } } }
	if o.only then w.ns.Recipes[TUBES][2] = { 50, 60, 60, 60 } end
	for _, spell in ipairs({ TUBES, GUN, 3922 }) do w.Know(spell) end
	w.settings.routeGather = not buy
	w.PriceAll(1000)
	w.Route.BETTER_BY = 2
	local Build = w.RD.Build
	w.RD.Build = function(...)
		local g = Build(...)
		if g and g.line == ENGINEERING then
			g.recipes[NEXT] = g.recipes[NEXT] or { learn = 1, yellow = 300, green = 300, grey = 300, ups = 1, src = "auto", step = true,
				reagents = {}, yield = 1 }
			if o.only then
				g.recipes[NEXT].learn = 75
				for id, r in pairs(g.recipes) do
					if id ~= NEXT and id ~= GUN and id ~= TUBES and id ~= 3922 then r.src, r.step = "drop", false end
				end
			end
		end
		return g
	end
	if noPrice then w.price[TUBE] = nil end
	w.held[TUBE], w.held[BOLT] = held, o.bolts
	if o.save then
		for k, v in pairs(Copy(o.save)) do w.char[k] = v end
	else
		if not o.only then steps[#steps + 1] = { steps[#steps][2], 300, NEXT } end
		w.char.route = { [ENGINEERING] = { committed = { [buy and "b" or "g"] = { steps = steps, skill = skill } } } }
	end
	w.Route.Forget("test")
	local plan = w.Route.Solve(ENGINEERING)
	local out = {}
	for _, st in ipairs(plan.steps) do if st.spell and st.spell ~= NEXT then out[#out + 1] = st end end
	return { steps = out }, w
end
T.case("Copper Tubes 53-57, Boomsticks 57-60: 4 and 3, restored or with two made", function()
	T.eq(Steps(Guns({ { 53, 57, TUBES }, { 57, 60, GUN } }, 53)), "3924:53-57 x4, 3925:57-60 x3", "restored")
	T.eq(Steps(Guns({ { 53, 57, TUBES }, { 57, 60, GUN } }, 55, 2)), "3924:55-57 x2, 3925:57-60 x3", "at 55 with two tubes")
end)
T.case("Boomsticks 57-70, not locked: fewer where their tubes are made first, the full count where they are bought", function()
	local function Saved() return { { 53, 57, 3922 }, { 57, 70, GUN } } end
	local made, bought = Guns(Saved(), 53), Guns(Saved(), 53, nil, true)
	local unsold = Guns(Saved(), 53, nil, true, true)
	T.eq(made.steps[2].spell .. " " .. bought.steps[2].spell, GUN .. " " .. GUN, "(the saved step)")
	T.eq(made.steps[2].locked or bought.steps[2].locked, nil, "(not locked)")
	T.eq(bought.steps[2].crafts, 13, "buying: a craft a point")
	T.eq(unsold.steps[2].crafts, 13, "with no price for a tube either: the plan makes none")
	T.ok(made.steps[2].crafts < 13, "Gather It Yourself: the tubes' points counted (" .. made.steps[2].crafts .. ")")
end)
-- Boomsticks and tubes give a point a craft up to 80, a bolt (60 - skill) / 15 of one from 52 to 60.
T.case("a locked step counts its parts' points; its range's count where they are bought", function()
	-- (Bolts held. 4: 4 tubes to 57, 4 Boomsticks to 61. 3: 56, 59. As far from 60: the larger.)
	T.eq(Steps(Guns({ { 53, 60, GUN } }, 53, nil, nil, nil, { bolts = 20 })), "3925:53-60 x4", "Boomsticks 53-60, bolts held")
	-- (Bolts made too. 3: 3 tubes to 56, 3 bolts to 56.8, 3 Boomsticks to 59.8. 4: 57, 57.8, 61.8.)
	T.eq(Steps(Guns({ { 53, 60, GUN } }, 53)), "3925:53-60 x3", "Boomsticks 53-60, no bolts")
	T.eq(Steps(Guns({ { 53, 75, GUN } }, 53, nil, true)), "3925:53-75 x22", "buying: a craft a point")
end)

-- The route's crafts of a recipe in the queue.
local function InQueue(w, spell)
	local n = 0
	for _, e in ipairs(w.Queue.List()) do if e.spell == spell and e.route then n = n + e.count end end
	return n
end
-- 11: 11 tubes to 64, 11 Boomsticks to 75. Tubes gray at 60 (o.only) 15: 7 of its 15 tubes to 60, 15 Boomsticks to 75.
for _, c in ipairs({
	{ "locked whole", count = 11, steps = { { 53, 75, GUN } } },
	{ "saved in two parts", count = 11, steps = { { 53, 60, GUN }, { 60, 75, GUN } } },
	{ "locked in part, 53-60 of 53-75", count = 15, steps = { { 53, 60, GUN } }, only = true },
}) do
	T.case("Boomsticks 53-75, " .. c[1] .. ": one count solved, restored and queued again", function()
		local want = "3925:53-75 x" .. c.count
		local fresh, w = Guns(Copy(c.steps), 53, nil, nil, nil, { bolts = 20, only = c.only })
		T.eq(Steps(fresh), want, "solved")
		T.eq(fresh.steps[1].locked, true, "(locked)")
		local function Press(what)
			w.Route.QueueStep(ENGINEERING)
			T.eq(InQueue(w, GUN) .. " " .. InQueue(w, TUBES), c.count .. " " .. c.count, what .. ": Boomsticks and tubes")
		end
		Press("queued")
		local kept
		kept, w = Guns(nil, 53, nil, nil, nil, { bolts = 20, only = c.only, save = w.char })
		T.eq(Steps(kept), want, "restored")
		T.eq(kept.steps[1].locked, true, "restored: (locked)")
		Press("restored, queued again")
		Press("and again")
		w.Route.Queue(ENGINEERING, 75)
		T.eq(InQueue(w, GUN) .. " " .. InQueue(w, TUBES), c.count .. " " .. c.count, "Queue to Skill 75: the same")
	end)
end

T.case("a step cut at a rank's cap: each part ends at its own end by itself", function()
	-- (11 tubes to 64, 11 Boomsticks to 75. From 75: 3 of each to 81, 2 to 79, as far from 80: the larger.)
	T.eq(Steps(Guns({ { 53, 80, GUN } }, 53, nil, nil, nil, { bolts = 20 })), "3925:53-75 x11, 3925:75-80 x3", "from 53")
	-- (2 of each to 75; then the same 3.)
	T.eq(Steps(Guns({ { 71, 80, GUN } }, 71, nil, nil, nil, { bolts = 20 })), "3925:71-75 x2, 3925:75-80 x3", "from 71")
end)

-- The queue's first entry crafted, again and again, a point for each craft below its recipe's yellow. Between crafts:
-- the queue button pressed on the plan made before, a new solve, a reload.
for _, c in ipairs({
	{ "53-75", to = 75, count = 11, steps = { { 53, 75, GUN } } },
	{ "53-60", to = 60, count = 4, steps = { { 53, 60, GUN } } },
	{ "53-75, 5 tubes held", to = 75, count = 14, held = 5, steps = { { 53, 75, GUN } } },   -- (9 tubes to 62, 14 to 76; 13: 74.)
	{ "53-75, locked in part", to = 75, count = 15, steps = { { 53, 60, GUN } }, only = true },
}) do
	T.case("Boomsticks " .. c[1] .. " crafted one by one: the end is reached, the count never grows back", function()
		local skill, tubes, bolts = 53, c.held or 0, 20
		local plan, w = Guns(Copy(c.steps), skill, tubes, nil, nil, { bolts = bolts, only = c.only })
		T.eq(plan.steps[1].crafts, c.count, "(its count)")
		w.Route.QueueStep(ENGINEERING)
		local guns = InQueue(w, GUN)
		T.eq(guns, c.count, "queued")
		local crafted, grew, odd = 0, nil, nil
		while skill < c.to and crafted < 100 do
			local e = w.Queue.List()[1]
			if not e then break end
			local spell = e.spell
			crafted = crafted + 1
			w.Queue.Made(spell, e)
			if spell == TUBES then
				tubes = tubes + 1
			else
				tubes, bolts, guns = tubes - 1, bolts - 1, guns - 1
			end
			if (spell ~= TUBES and spell ~= GUN) or tubes < 0 or bolts < 0 then odd = odd or crafted end
			w.held[TUBE], w.held[BOLT] = tubes, bolts
			w.ns.Store.version = w.ns.Store.version + 1
			if skill < w.ns.Recipes[spell][2][2] then
				skill = skill + 1
				w.SetSkill(skill, 75)
				w.Fire("SKILL_LINES_CHANGED")
			end
			if skill < c.to then
				if crafted % 5 == 2 then w.Route.QueueStep(ENGINEERING) end
				if crafted % 5 == 3 then w.Route.Queue(ENGINEERING, c.to) end
				if crafted % 5 == 4 then
					w.Route.Solve(ENGINEERING)
					w.Route.QueueStep(ENGINEERING)
				end
				if crafted == 6 then
					local _
					_, w = Guns(nil, skill, tubes, nil, nil, { bolts = bolts, only = c.only, save = w.char })
					w.Route.QueueStep(ENGINEERING)
				end
				local now = InQueue(w, GUN)
				if now > guns then grew = grew or ("craft " .. crafted .. ": " .. guns .. " to " .. now) end
				guns = now
			end
		end
		T.eq(odd, nil, "(only tubes and Boomsticks, their parts in the bags each time)")
		T.eq(grew, nil, "never more Boomsticks than were left")
		T.eq(skill, c.to, "the end is reached, in " .. crafted .. " crafts")
	end)
end
-- The save ends inside the step and what comes after it can't be done: a new route is taken, the saved part locked.
T.case("Blacksmithing from 45, buying: a saved first step whose recipe the new route goes on with: one count in all", function()
	local o = { line = SMITH, skill = 45, max = 75, seed = 5 }
	local a, fresh = World(o)
	local first = Cut(fresh)[1]
	T.ok(first and first.from == 45 and first.to > 75, "(the first step, past the cap)")
	for _, upto in ipairs({ 50, 75 }) do
		local save = Copy(a.char)
		save.route[SMITH].committed = { b = { steps = { { 45, upto, first.spell } }, skill = 45 } }
		local w, plan = World(o, save)
		local c = Cut(plan)[1]
		T.eq(plan.steps[1].locked, true, "saved to " .. upto .. ": (locked)")
		T.eq(c and c.spell .. ":" .. c.from, first.spell .. ":45", "saved to " .. upto .. ": (the same recipe goes on)")
		T.eq(c and c.crafts, w.Guide.Crafts(w.Route.Kept(SMITH).ctx.guide.recipes[first.spell], 45, c and c.to or 45), "saved to " .. upto .. ": as whole")
	end
end)
-- Made-up recipes: USER takes PART, whose maker gives points up to 72.
-- The chance of a point from 62 on: USER (110 - skill) / 48, MAKER (72 - skill) / 10; below, every craft gives one.
-- Whole, 60-80: 14 parts to 69.3 and 14 crafts to 79.7 (15: 80.6). Cut, each part from its own start:
--   at 65: 3 parts to 63, 3 crafts to 65.9 (2: 64.0); from 65, 13 parts to 70.4, 13 crafts to 79.9 (12: 79.1, 14: 80.7)
--   at 70: 6 parts to 65.4, 6 crafts to 70.7 (5: 69.2); from 70, 12 parts to 71.7, 12 crafts to 80.3 (11: 79.6)
--   at 75: 9 parts to 67.3, 9 crafts to 74.7 (10: 75.8); from 75, the maker gray, 7 crafts to 79.8 (6: 79.2, 8: 80.4)
T.case("a step cut at a cap whose parts are made first: each part counted from its own start to its own end", function()
	local w = RW.World{ line = COOKING, skill = 50, max = 300 }
	local USER, MAKER, PART = 9000302, 9000303, 9311
	local g = { prep = { [PART] = MAKER }, recipes = {
		[USER] = { yellow = 62, green = 90, grey = 110, ups = 1, reagents = { { PART, 1 } } },
		[MAKER] = { yellow = 62, green = 68, grey = 72, ups = 1, reagents = {}, makes = PART, yield = 1 } } }
	local function Crafts(...)
		local steps = {}
		for i, to in ipairs({ ... }) do steps[i] = { spell = USER, from = i > 1 and steps[i - 1].to or 60, to = to, crafts = 0 } end
		for _, st in ipairs(steps) do st.crafts = w.Guide.Crafts(g.recipes[USER], st.from, st.to) end
		w.Guide.CountOnce(g, steps)
		w.Solver.MadeFirst(g, steps, {}, nil)
		local out = {}
		for i, st in ipairs(steps) do out[i] = st.crafts end
		return table.concat(out, " ")
	end
	T.eq(w.Guide.Crafts(g.recipes[USER], 60, 80), 25, "(its range alone)")
	T.eq(Crafts(80), "14", "whole")
	for _, c in ipairs({ { 65, "3 13" }, { 70, "6 12" }, { 75, "9 7" } }) do T.eq(Crafts(c[1], 80), c[2], "cut at " .. c[1]) end
	-- (From 79, no part: 2 crafts to 80.3, 1 to 79.6.)
	T.eq(Crafts(79, 80):match("%d+$"), "2", "one point left: its own crafts, never none")
end)
-- `canMake` (RoutePlan's): a part whose maker isn't had for a step gives it no point. A point a craft all through.
T.case("a part nobody makes for the step gives no point, as one bought", function()
	local w = RW.World{ line = COOKING, skill = 10, max = 300 }
	local USER, MAKER, PART = 9000302, 9000303, 9311
	local g = { prep = { [PART] = MAKER }, recipes = {
		[USER] = { yellow = 60, green = 70, grey = 80, ups = 1, reagents = { { PART, 1 } } },
		[MAKER] = { yellow = 60, green = 70, grey = 80, ups = 1, reagents = {}, makes = PART, yield = 1 } } }
	local function Count(canMake)
		local steps = { { spell = USER, from = 10, to = 20, crafts = 10 }, { spell = USER, from = 30, to = 40, crafts = 10 } }
		w.Solver.MadeFirst(g, steps, {}, nil, canMake)
		return steps[1].crafts .. " " .. steps[2].crafts
	end
	T.eq(Count(nil), "5 5", "made: 5 parts, 5 crafts")
	T.eq(Count(function() return false end), "10 10", "never made: a craft a point")
	T.eq(Count(function(id, item, from) return id == MAKER and item == PART and from >= 30 end), "10 5", "its maker taught at 30")
end)
-- 10-20, USER gray at 20, its part's maker a point a craft: 5 parts to 15, 5 crafts to 20; 6 to 10 of each end at 20 too, 4 at 18.
T.case("a step that ends at its recipe's gray: the fewest crafts that get there", function()
	local w = RW.World{ line = COOKING, skill = 10, max = 300 }
	local USER, MAKER, PART = 9000302, 9000303, 9311
	local g = { prep = { [PART] = MAKER }, recipes = {
		[USER] = { yellow = 20, green = 20, grey = 20, ups = 1, reagents = { { PART, 1 } } },
		[MAKER] = { yellow = 60, green = 70, grey = 80, ups = 1, reagents = {}, makes = PART, yield = 1 } } }
	-- (4 held: 1 part to 11, 5 crafts end at 16; 7: 3 to 13, 7 to 20; 6 end at 18. 10 held: none made, a craft a point.)
	for _, c in ipairs({ { 0, 5 }, { 4, 7 }, { 10, 10 } }) do
		local steps = { { spell = USER, from = 10, to = 20, crafts = 10 } }
		w.Solver.MadeFirst(g, steps, { [PART] = c[1] }, nil)
		T.eq(steps[1].crafts, c[2], c[1] .. " held")
	end
	local steps = { { spell = USER, from = 10, to = 20, crafts = 10 } }
	w.Solver.MadeFirst(g, steps, {}, { [PART] = true })
	T.eq(steps[1].crafts, 10, "bought: no point of its")
end)
-- What the dust estimate counts of a started step is what Route.Step shows and the queue takes, never its range alone.
T.case("the dust expected of a started step: Route.Step's count", function()
	local _, w = Guns({ { 53, 75, GUN } }, 53, nil, nil, nil, { bolts = 20 })
	-- (Every Boomstick gives one of item 1 here; nothing else does.)
	w.ns.Calc.Disenchant = function(item)
		return { mats = item == w.RD.Build(ENGINEERING).recipes[GUN].makes and { { itemID = 1, each = 1 } } or {} }
	end
	w.ns.Disenchant = nil
	local function Dust() return (w.ns.RouteExtras.DustSupply({ [ENGINEERING] = 53 })[1] or { n = 0 }).n end
	T.eq(Dust(), 11, "at 53: the step's 11")
	-- (8 tubes to 68, 8 to 76; 7 end at 74. The range alone: 15.)
	w.SetSkill(60, 75)
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(Dust(), 8, "at 60: 8")
	T.eq(w.Route.Step(ENGINEERING).crafts, 8, "Route.Step: the same")
	-- (11 tubes in the bags since, at 64: 11 Boomsticks to 75, whoever asks first.)
	w.SetSkill(64, 75)
	w.Fire("SKILL_LINES_CHANGED")
	w.held[TUBE] = 11
	w.ns.Store.version = w.ns.Store.version + 1
	T.eq(Dust(), 11, "at 64 with 11 tubes: 11")
	T.eq(w.Route.Step(ENGINEERING).crafts, 11, "Route.Step: the same")
end)
-- The bags alone move, the skill doesn't: 5 tubes looted at 53, the plan not asked for since (9 tubes to 62, 14 to 76).
T.case("the dust expected once parts come into the bags: counted again before the plan is asked for", function()
	local _, w = Guns({ { 53, 75, GUN } }, 53, nil, nil, nil, { bolts = 20 })
	w.ns.Calc.Disenchant = function(item)
		return { mats = item == w.RD.Build(ENGINEERING).recipes[GUN].makes and { { itemID = 1, each = 1 } } or {} }
	end
	w.ns.Disenchant = nil
	w.held[TUBE] = 5
	w.ns.Store.version = w.ns.Store.version + 1
	T.eq((w.ns.RouteExtras.DustSupply({ [ENGINEERING] = 53 })[1] or { n = 0 }).n, 14, "14")
	T.eq(w.Route.Step(ENGINEERING).crafts, 14, "Route.Step: the same")
end)
T.case("a step in parts past its grey skill: its counts stay as they are", function()
	local w = World({ line = COOKING, skill = 1, max = 75 })
	local guide = w.Route.Kept(COOKING).ctx.guide
	local spell, r
	for id, x in pairs(guide.recipes) do if x.grey and x.grey < 200 and (not spell or id < spell) then spell, r = id, x end end
	local steps = { { spell = spell, from = r.learn, to = r.grey, crafts = 5 }, { spell = spell, from = r.grey, to = r.grey + 10, crafts = 6 } }
	w.Guide.CountOnce(guide, steps)
	T.eq(steps[1].crafts .. " " .. steps[2].crafts, "5 6", "left alone")
end)
return T.done()
