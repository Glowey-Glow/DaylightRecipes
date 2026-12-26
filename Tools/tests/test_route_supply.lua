-- What a route's own crafts give to its later steps: a material something else gives too (leather: never a part,
-- RouteData), and what a part's maker that makes several at a time leaves over. The page's figures (st.all,
-- plan.total), the queue and the shopping list it leaves (Queue.Needs) must say the same. Real recipes; each route is
-- a saved one, so its steps are these whatever the prices: no cheaper route replaces it here (BETTER_BY), and NEXT, a
-- made-up recipe with no material, gives the points between and after them.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local NEXT = 9100000

-- o: line, skill, steps = { { from, to, spell }... }, gather, held, with (other professions), price. Every recipe of the
-- steps and of `known` is learned (an unlearned maker's part stays on the shopping list by design). colors: recipe -> its
-- orange, yellow, green and gray skill here.
local function Saved(o)
	local profs = { { o.line, o.skill, 300 } }
	for _, line in ipairs(o.with or {}) do profs[#profs + 1] = { line, 300, 300 } end
	local w = RW.World{ line = o.line, skill = o.skill, max = 300, gatherData = true, professions = profs }
	for spell, at in pairs(o.colors or {}) do w.ns.Recipes[spell][2] = at end
	w.PriceAll(1000)
	for item, c in pairs(o.price or {}) do w.price[item] = c end
	for item, n in pairs(o.held or {}) do w.held[item] = n end
	for _, st in ipairs(o.steps) do w.Know(st[3]) end
	for _, id in ipairs(o.known or {}) do w.Know(id) end
	w.settings.routeGather = o.gather == true
	local Build = w.RD.Build
	w.RD.Build = function(...)
		local g = Build(...)
		if g and g.line == o.line then
			g.recipes[NEXT] = g.recipes[NEXT] or { learn = 1, yellow = 300, green = 300, grey = 300, ups = 1, src = "auto", step = true,
				reagents = {}, yield = 1 }
		end
		return g
	end
	w.Route.BETTER_BY = 2
	local steps, at = {}, o.skill
	for _, st in ipairs(o.steps) do
		if st[1] > at then steps[#steps + 1] = { at, st[1], NEXT } end
		steps[#steps + 1], at = st, st[2]
	end
	steps[#steps + 1] = { at, 300, NEXT }
	w.char.route = { [o.line] = { committed = { [o.gather and "g" or "b"] = { steps = steps, skill = o.skill } } } }
	w.Route.Forget("test")
	local plan = w.Route.Solve(o.line)
	local mine = {}
	for _, st in ipairs(plan.steps) do if st.spell ~= NEXT then mine[#mine + 1] = st end end
	for i, st in ipairs(o.steps) do
		local got = mine[i] or {}
		T.eq(("%s %s-%s"):format(tostring(got.spell), tostring(got.from), tostring(got.to)), ("%d %d-%d"):format(st[3], st[1], st[2]), "(the saved step " .. i .. ")")
	end
	return w, plan, mine
end
-- Units of `item` the plan's steps still need past the owned.
local function Short(plan, item)
	local n = 0
	for _, st in ipairs(plan.steps) do
		local all = st.all or {}
		n = n + (all.need and all.need[item] or 0) - (all.have and all.have[item] or 0)
	end
	return n
end
local function Queued(w, spell)
	local n = 0
	for _, e in ipairs(w.Queue.List()) do if e.spell == spell then n = n + e.count end end
	return n
end
-- The queue's shopping for the whole route equals the page's, for each of `items`.
local function Agree(w, plan, line, items, what)
	w.Queue.Clear()
	w.Route.Queue(line, 300)
	local needs = w.Queue.Needs()
	for _, item in ipairs(items) do
		T.eq(math.max(0, (needs[item] or 0) - (w.held[item] or 0)), Short(plan, item), what .. ": shopping and page, item " .. item)
	end
end

-- Leather: what is made, its maker and the maker's step, where the step that takes it ends, what the maker takes.
local LEATHER = {
	{ name = "Light", item = 2318, maker = 2881, from = 1, mid = 21, to = 39, raw = 2934 },
	{ name = "Medium", item = 2319, maker = 20648, from = 75, mid = 81, to = 90, raw = 2318 },
	{ name = "Heavy", item = 4234, maker = 20649, from = 125, mid = 130, to = 145, raw = 2319 },
	{ name = "Thick", item = 4304, maker = 20650, from = 175, mid = 180, to = 190, raw = 4234 },
}
-- The recipe (the lowest id) that takes `item` and gives points over the range.
local function User(w, L)
	local g = w.RD.Build(165)
	local best
	for id, r in pairs(g.recipes) do
		if r.step and (r.learn or 0) <= L.mid and r.grey >= L.to and id ~= L.maker and not g.prep[r.makes or 0] and (not best or id < best) then
			local leather, part = nil, false
			for _, pair in ipairs(r.reagents) do
				if pair[1] == L.item then leather = pair[2] end
				if g.prep[pair[1]] or g.craftOnly[pair[1]] then part = true end
			end
			if leather and not part then best = id end
		end
	end
	return best, g
end
for _, L in ipairs(LEATHER) do
	for _, gather in ipairs({ false, true }) do
		local what = L.name .. " Leather, " .. (gather and "Gather It Yourself" or "Buy")
		T.case(what .. ": what the earlier step makes is not bought or gathered again", function()
			local user, g = User(RW.World{ line = 165, skill = L.mid, max = 300, gatherData = true }, L)
			T.ok(user, "(a recipe that takes it)")
			local each
			for _, pair in ipairs(g.recipes[user].reagents) do if pair[1] == L.item then each = pair[2] end end
			T.eq(g.prep[L.item], nil, "(no part)")
			local w, plan, at = Saved{ line = 165, skill = L.from, gather = gather, with = { 393 }, steps = { { L.from, L.mid, L.maker }, { L.mid, L.to, user } } }
			local made, takes = at[1].crafts, at[2].crafts * each
			T.ok(made > 0 and takes > made, "(more taken than made: " .. made .. " of " .. takes .. ")")
			T.eq(at[2].all.need[L.item], takes - made, "the later step's need")
			T.eq(at[1].makeMore, nil, "no Make n More: it isn't a part")
			if gather then T.eq(at[2].all.gather[L.item], takes - made, "to gather") end
			if not gather then
				local c = 0
				for _, pair in ipairs(g.recipes[user].reagents) do c = c + pair[2] * at[2].crafts * w.price[pair[1]] end
				T.eq(at[2].all.cost, c - made * w.price[L.item], "the step's cost")
				T.eq(at[2].all.toBuy, at[2].all.cost, "nothing owned: all of it bought")
			end
			Agree(w, plan, 165, { L.item, L.raw }, what)
		end)
	end
end

T.case("leather made by a later step gives an earlier one nothing", function()
	local w, _, at = Saved{ line = 165, skill = 125, with = { 393 }, steps = { { 125, 127, 3780 }, { 127, 132, 20649 } } }
	T.eq(at[1].all.need[4234], at[1].crafts * 5, "every Heavy Leather of the kits still bought")
	T.eq(at[1].perCraft.mats[1][3], nil, "not said to be made on the route")
	T.eq(#at[1].perCraft.unpriced, 0, "and priced")
	T.eq(w.Route.SkillOf(165), 125, "(the skill)")
end)

T.case("leather: the made units first, then the owned, then bought", function()
	local _, _, at = Saved{ line = 165, skill = 125, held = { [4234] = 10 }, steps = { { 125, 130, 20649 }, { 130, 145, 3780 } } }
	local all, made, takes = at[2].all, at[1].crafts, at[2].crafts * 5
	T.eq(all.need[4234], takes - made, "needed past the made ones")
	T.eq(all.have[4234], 10, "owned")
	T.eq(at[2].perCraft.cost, 5 * 1000 + 1000, "per craft: a leather at its price, not its maker's")
end)

T.case("leather that covers the whole step is the route's own", function()
	local _, _, at = Saved{ line = 165, skill = 125, steps = { { 125, 134, 20649 }, { 134, 136, 3780 } } }
	local st = at[2]
	T.ok(at[1].crafts >= st.crafts * 5, "(enough made)")
	T.eq(st.all.need[4234], nil, "none to get")
	T.eq(st.perCraft.mats[1][1] == 4234 and st.perCraft.mats[1][3], true, "made on the route")
	T.eq(st.all.cost, st.crafts * 1000, "its thread only")
end)

T.case("leather, chained: Medium into Heavy into the kits, each taken once", function()
	local w, plan, at = Saved{ line = 165, skill = 75, with = { 393 }, steps = { { 75, 80, 20648 }, { 80, 95, 3763 }, { 125, 130, 20649 }, { 130, 145, 3780 } } }
	local a, c, d = at[1], at[3], at[4]
	T.eq(c.all.need[2319], c.crafts * 5 - a.crafts, "the Medium Leather")
	T.eq(d.all.need[4234], d.crafts * 5 - c.crafts, "the Heavy Leather")
	Agree(w, plan, 165, { 2318, 2319, 4234 }, "chained")
end)

-- A maker of several at a time (Silver Contact: 5 from 1 Silver Bar) between steps, no step of its own. It and the
-- blasting powder's (3945) give no point here, gray where a step takes their part: each step counts its range, 16 and 7.
local CONTACT, CONTACTS, BAR = 4404, 3973, 2842
local function Bars(steps, held)
	local w, _, at = Saved{ line = 202, skill = steps[1][1], gather = true, with = { 186 }, steps = steps, known = { CONTACTS, 3926, 3938, 3942 },
		held = held, price = { [BAR] = 100 }, colors = { [CONTACTS] = { 90, 95, 100, 105 }, [3945] = { 125, 130, 135, 140 } } }
	w.Queue.Clear()
	w.Route.Queue(202, steps[#steps][2])
	return w, at
end
T.case("a part made five at a time: what the first step's crafts leave over serves the next", function()
	local w, at = Bars({ { 105, 121, 3941 }, { 140, 146, 3950 } })
	local a, b = at[1], at[2]
	-- (A contact each: 23, so 5 crafts; 4 and 2 step by step.)
	T.eq(a.crafts .. " " .. b.crafts, "16 7", "(the steps' crafts)")
	local units = a.crafts + b.crafts
	local crafts = math.ceil(units / 5)
	T.ok(math.ceil(a.crafts / 5) + math.ceil(b.crafts / 5) > crafts, "(each step by itself would make one craft more)")
	T.eq((a.all.make[CONTACT] or 0) + (b.all.make[CONTACT] or 0), units, "contacts to make")
	T.eq(Queued(w, CONTACTS), crafts, "queued")
	T.eq((a.all.need[BAR] or 0) + (b.all.need[BAR] or 0), crafts, "the page's Silver Bars")
	T.eq(w.Queue.Needs()[BAR], crafts, "the shopping list's")
end)
T.case("a part made five at a time, 3 owned: the leftovers and the owned ones both count", function()
	local w, at = Bars({ { 105, 121, 3941 }, { 140, 146, 3950 } }, { [CONTACT] = 3 })
	local crafts = math.ceil((at[1].crafts + at[2].crafts - 3) / 5)
	T.eq(Queued(w, CONTACTS), crafts, "queued")
	T.eq((at[1].all.need[BAR] or 0) + (at[2].all.need[BAR] or 0), crafts, "the page's Silver Bars")
	T.eq(w.Queue.Needs()[BAR], crafts, "the shopping list's")
end)
T.case("control: a part made one at a time", function()
	local TUBE, COPPER = 4361, 2840
	-- (Two steps apart: next to each other they are one.)
	local w, _, at = Saved{ line = 202, skill = 60, gather = true, with = { 186 }, steps = { { 60, 65, 3925 }, { 70, 75, 3925 } }, known = { 3924, 3922 } }
	T.eq(#at, 2, "(two steps)")
	w.Queue.Clear()
	w.Route.Queue(202, 75)
	local tubes, bars, guns = 0, 0, 0
	for _, st in ipairs(at) do
		guns = guns + st.crafts
		tubes, bars = tubes + (st.all.make and st.all.make[TUBE] or 0), bars + (st.all.need[COPPER] or 0)
		T.eq(st.all.make and st.all.make[TUBE], st.crafts, "a tube a Boomstick")
	end
	T.eq(tubes, guns, "as many tubes as Boomsticks")
	T.eq(bars, w.Queue.Needs()[COPPER], "the page's and the shopping list's Copper Bars")
end)

-- A made-up Engineering: EARLY takes a part before its maker's step, LATE after it. Owned parts EARLY uses are gone for
-- LATE, whichever way its shortfall is covered: made at the maker's step (Make n More), never counted twice.
T.case("Gather It Yourself: owned parts used before their maker's step aren't counted again after it", function()
	local LINE, EARLY, MAKER, LATE = 202, 9000101, 9000102, 9000103
	local PART, RAW, METAL = 9208, 9203, 9204
	local function Rec(from, to, ...)
		return { learn = from, yellow = to, green = to, grey = to, ups = 1, src = "trainer", step = true, reagents = { ... }, npcs = {}, fee = 0 }
	end
	local function Plan(held, early)
		local w = RW.World{ line = LINE, skill = 1, max = 75, gatherData = true }
		local g = { recipes = { [EARLY] = Rec(1, 6, { PART, 1 }), [MAKER] = Rec(1, 10, { RAW, 1 }), [LATE] = Rec(10, 30, { PART, 1 }, { METAL, 1 }) },
			items = { [PART] = { craftedBy = { LINE } } }, prep = { [PART] = MAKER }, craftOnly = {}, ranks = {}, npcs = {}, side = "A", line = LINE }
		g.recipes[MAKER].makes = PART
		w.RD.Build = function() return g end
		w.settings.routeGather = true
		w.PriceAll(1000)
		w.price[RAW], w.price[METAL], w.held[PART] = 1000, 1000, held
		w.Route.BETTER_BY = 2
		w.char.route = { [LINE] = { committed = { g = { steps = { { 1, 6, EARLY }, { 6, 10, MAKER }, { 10, 30, LATE } }, skill = 1 } } } }
		w.Route.Forget("test")
		local plan = w.Route.Solve(LINE)
		local at = {}
		for _, st in ipairs(plan.steps) do if st.spell then at[st.spell] = st end end
		T.ok(at[EARLY] and at[MAKER] and at[LATE], "(the three steps)")
		T.eq(at[EARLY].crafts .. " " .. at[MAKER].crafts .. " " .. at[LATE].crafts, early .. " 4 20", held .. " owned: (the crafts)")
		return at, plan
	end
	-- (held; made at EARLY; Make n More at MAKER: 20 for LATE less its 4 and what EARLY leaves of the owned; EARLY's crafts:
	-- each part made for it gives a point too. 0 held: 3 parts to 4, 3 crafts to 6, its gray; 2 end at 5. 3 held: 4 crafts,
	-- 1 part to 2, then to 6; 3 end at 4. From 5 held none is made: 5.)
	for _, c in ipairs({ { 0, 3, 16, 3 }, { 3, 1, 16, 4 }, { 5, 0, 16, 5 }, { 9, 0, 12, 5 }, { 21, 0, 0, 5 }, { 30, 0, 0, 5 } }) do
		local at, plan = Plan(c[1], c[4])
		local what = c[1] .. " owned: "
		local mm = at[MAKER].makeMore
		T.eq(at[EARLY].all.make and at[EARLY].all.make[PART] or 0, c[2], what .. "made for the first step")
		T.eq(mm and mm.crafts or 0, c[3], what .. "Make n More")
		T.eq(at[LATE].all.make and at[LATE].all.make[PART] or 0, 0, what .. "none left for the last step to make apart")
		T.eq(#plan.toMake, c[2] > 0 and 1 or 0, what .. "Still to Make has the first step's only")
	end
end)
return T.done()
