-- Card Look (Preview), slice 0b: the Route tab's read-only views, from their contracts
-- (CLAUDE_TEAM/REVAMP_BUILD_PLAN.md, part 2), written before the code.
--   C1 RoutePage.StepView(plan, st, line)        what one step's card says; badge "trainer" | "pattern" | "quest"
--      ... StepView(plan, st, line, places)      the same with RoutePage.StepPlaces(plan), training apart (C1.9 to C1.15)
--   C2 RoutePage.ChancePoints(line, spell, a, b) the chance of a point at every skill of a range
--   C3 Route.CraftsFrom(line, st, s)             the crafts from skill s to the step's end, by the chances alone
--   C6 RoutePage.RouteMaterials(plan)            rows, total, { ah, missing, tools }: what the rest of the route takes
--   C9 RoutePage.Parts                           the page's own drawing parts, callable one by one, and what else LookViews asks:
--                                                UnpricedPatterns (C9.4), RoutePage.OtherTotals and OtherWords (C9.5)
-- C1 and C2 are held against the page RoutePage.Draw draws (mocks_page.lua's doc and plans); C2 and C3 against the
-- chance worked out here from the recipe's yellow and gray skill; C6 against a plan written out below and, on real
-- routes (mocks_route.lua), against prices times units added up here; C9 against the same page's rows and buttons.
-- "FAULT": a one-line break the case catches.
-- luacheck: globals CreateFrame ALL EVENTS
-- luacheck: read globals T ADDON_ROOT LoadGloweyLib NS
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
-- (A finished world can be collected, as in test_route_buycount.lua.)
local NewWorld, PlainFrame = RW.World, CreateFrame
ALL = setmetatable({}, { __mode = "v" })
EVENTS = setmetatable({}, { __index = function(t, event)
	t[event] = setmetatable({}, { __mode = "k" })
	return t[event]
end })
function RW.World(o)
	CreateFrame = PlainFrame
	return NewWorld(o)
end

local TAILORING, FIRSTAID, ALCHEMY, HERBALISM = 197, 129, 171, 182

-- The chance of a point, from the recipe's own numbers: sure below yellow, then falling to none at gray.
local function Chance(r, s)
	if s < r.yellow then return r.ups or 1 end
	if s >= r.grey then return 0 end
	return (r.grey - s) / (r.grey - r.yellow) * (r.ups or 1)
end
local function ByHand(r, from, to)
	local n = 0
	for s = from, to - 1 do n = n + 1 / Chance(r, s) end
	return math.ceil(n - 1e-9)
end

-- ---- a page on a fixture plan ------------------------------------------------------------------------------
-- o.recipes: the kept solve's recipes (spell -> { yellow, grey, ups }); o.preview: New Layout on.
local function Page(plan, o)
	o = o or {}
	local ns = { ok = true, state = { mode = "win", line = TAILORING, skill = plan.skill, max = 300, linked = false } }
	LoadGloweyLib(ns)
	PG.Load(ns, "Locales/Locales.lua")
	PG.Doc(ns)
	local SET = { newLayout = o.preview == true, window = "recipes" }
	ns.Get = function(key) return SET[key] end
	ns.SpellName = function(id) return "Spell " .. id end
	ns.Changed = function() end
	ns.Tips = { LineName = function() return "Tailoring" end }
	ns.Calc = {
		Money = function(c) return ns.Text.Money(c) end,
		Vendor = function() return nil end,
		PriceInfo = function() return { price = 100, age = 3600, grade = "fresh" } end,
		PlanCost = function() return nil, false, "none" end,
		ChanceFor = NS.Calc.ChanceFor,
	}
	ns.Where = {
		Npc = function(id) if id == 3004 then return "Tepa", { zone = "Thunder Bluff", mapID = 1456, x = 44, y = 45 } end end,
		Go = function() return true end,
		KnownSet = function() return {} end,
		Faction = function(id) return "Faction " .. id end,
		StandingName = function(s) return "Standing " .. tostring(s) end,
	}
	ns.Store = { Count = function() return { bags = 0 } end }
	ns.Prices = { CanCheck = function() return false end, Checking = function() return nil end, Check = function() return true end }
	ns.CostItems = {}
	ns.FocusNames = { [7] = "Loom" }
	PG.Load(ns, "RouteGuide.lua")
	local R = PG.Route(ns, { [TAILORING] = plan })
	R.Kept = function(line)
		if line ~= TAILORING or not o.recipes then return nil end
		return { plan = plan, ctx = { guide = { recipes = o.recipes } } }
	end
	PG.Load(ns, "WindowPreview.lua")
	PG.Load(ns, "RoutePage.lua")
	local w = { ns = ns, RP = ns.RoutePage, plan = plan }
	function w.Draw(open)
		local d = PG.NewDoc()
		if open then d.state.fold = { [open] = true } end
		w.RP.Draw(d, { redraw = function() end }, TAILORING)
		return d
	end
	function w.Money(c) return PG.Plain(ns.Text.Money(c)) end
	function w.View(i) return w.RP.StepView(plan, plan.steps[i], TAILORING) end
	return w
end

local function Yes(v) return v ~= nil and v ~= false and v ~= 0 and not (type(v) == "table" and next(v) == nil) end
local function ListRow(d, st)
	local left = ("%d-%d  Spell %d"):format(st.from, st.to, st.spell)
	for _, e in ipairs(d.items) do if e.kind == "row" and e.left == left then return e end end
	error("no row in the step list: " .. left, 2)
end

-- Every step's view against what the page draws of it: its row in the step list, and the current step's card.
local function AsDrawn(plan, what)
	local w = Page(plan)
	local d = w.Draw()
	local seen = 0
	for i, st in ipairs(plan.steps) do
		local v, name = w.View(i), what .. ", step " .. i
		T.eq(type(v), "table", name .. ": a view")
		if st.spell then
			seen = seen + 1
			local row = ListRow(d, st)
			T.ok(v.spell == st.spell and v.from == st.from and v.to == st.to, name .. ": its recipe and skills")
			T.eq(v.index, seen, name .. ": where it stands")
			T.eq(v.cost and v.cost > 0 and w.Money(v.cost) or nil, row.right, name .. ": the list's amount")
			local sub = row.sub or ""
			if row.right then T.eq(Yes(v.costAH), sub:find("Cost Estimate", 1, true) ~= nil, name .. ": an estimate as the list says") end
			T.eq(Yes(v.missing), sub:find("Known Cost", 1, true) ~= nil, name .. ": a price missing as the list says")
			T.eq(v.now == true, row.leftInk == "VALUE", name .. ": the current one as the list marks it")
			T.eq(v.done == true, st.to <= plan.skill, name .. ": passed")
			T.eq(v.gain, st.to - st.from, name .. ": the skill points it gives")
			if v.now then
				T.eq(("Step %d of %d"):format(v.index, v.count), d:Find("Spell " .. st.spell).right, name .. ": the card's step")
				T.eq(Yes(v.sure) and tostring(v.crafts) or "About " .. v.crafts, d:Find("Crafts").right, name .. ": the card's crafts")
				local train = d:Find("Total Training Cost")
				T.eq((v.training or 0) > 0 and w.Money(v.training) or nil, train and train.right, name .. ": the card's training")
				T.eq(v.station and "Needs " .. tostring(v.station) or nil, d:Find("Needs ", true) and d:Find("Needs ", true).left, name .. ": the card's station")
			end
		end
	end
	for i, st in ipairs(plan.steps) do if st.spell then T.eq(w.View(i).count, seen, what .. ": of how many") end end
	return w
end

-- FAULT: count the gap as a step; or take `index` from the plan's own list; or all.toBuy for the cost.
T.case("C1.1 the first step, now: numbers, cost, training, who teaches it, the rank before it", function()
	local plan = PG.Plan()
	plan.steps[1].station = 7
	local w = AsDrawn(plan, "at 150")
	local v = w.View(1)
	T.ok(v.now == true and v.index == 1 and v.count == 2 and v.crafts == 12, "step 1 of 2, 12 crafts")
	T.ok(v.cost == 54000 and v.training == 15500, "54000 of materials; 5500 + 10000 of training")
	T.eq(v.badge, "trainer", "a trainer's")
	T.ok(#v.stops == 1 and v.stops[1] == plan.ranks[1], "Expert before it")
	T.eq(#(w.View(2).stops or {}), 0, "none before the second")
	T.eq(w.View(2).badge, nil, "nothing to learn: no badge")
end)

-- FAULT: `now = st.to >= plan.skill`; or done from the index of the current step alone.
T.case("C1.2 passed, current and later steps", function()
	local plan = PG.Plan()
	plan.skill = 170
	plan.ranks[1].before = 2
	local w = AsDrawn(plan, "at 170")
	T.ok(w.View(1).done == true and not w.View(1).now, "the first is passed")
	T.ok(w.View(2).now == true and not w.View(2).done, "the second is now")
	T.eq(w.View(2).stops[1], plan.ranks[1], "the rank stands before the second")
	plan.skill = 165
	T.ok(w.View(1).done == true and w.View(2).now == true, "at its very end the first is passed")
	plan.skill = 190
	T.ok(not w.View(1).now and not w.View(2).now, "all passed: none is now")
end)

-- FAULT: return nil, or a step's fields, for a gap.
T.case("C1.3 a gap, no plan, no step", function()
	local plan = PG.Plan()
	local w = Page(plan)
	local v = w.View(3)
	T.ok(v.gap == true and v.from == 190 and v.to == 300, "the gap 190-300")
	T.ok(v.spell == nil and v.cost == nil and not v.now, "no recipe, cost or place")
	T.eq(w.RP.StepView(nil, plan.steps[1], TAILORING), nil, "no plan")
	T.eq(w.RP.StepView(plan, nil, TAILORING), nil, "no step")
end)

-- FAULT: badge = st.learn and "trainer"; or `sure` left out.
T.case("C1.4 a pattern to get; every point sure; what it keeps and makes for later", function()
	local plan = PG.Plan({ sure = true })
	plan.steps[1].learn = { how = "vendor", item = 99001, fee = 700, npcs = { 3004 } }
	plan.steps[1].gate = nil
	plan.steps[1].keep = { count = 9, spells = { 8762 } }
	plan.steps[1].makeMore = { crafts = 4, spells = { 8762 } }
	local w = AsDrawn(plan, "a pattern")
	local v = w.View(1)
	T.eq(v.badge, "pattern", "a pattern's")
	T.eq(v.training or 0, 0, "a pattern is no training")
	T.ok(Yes(v.sure), "every craft gives a point")
	T.eq(type(v.keep) == "table" and v.keep.count or v.keep, 9, "9 kept")
	T.eq(type(v.makeMore) == "table" and v.makeMore.crafts or v.makeMore, 4, "4 more made")
	T.ok(not Yes(w.View(2).keep) and not Yes(w.View(2).makeMore), "none on the second")
end)

-- FAULT: `cost = all.cost or 0`; or leave per.old out of `missing`.
T.case("C1.5 prices: none, some, old, the Auction House's", function()
	local plan = PG.Plan({ unpriced = 999 })
	AsDrawn(plan, "one unpriced")
	T.ok(Yes(Page(plan).View(1).missing), "one unpriced: said")
	AsDrawn(PG.Plan({ old = 998 }), "one old")
	plan = PG.Plan({ unpriced = 999 })
	plan.steps[1].all.cost, plan.steps[1].all.toBuy, plan.steps[1].perCraft.cost = 0, 0, 0
	local v = AsDrawn(plan, "nothing priced").View(1)
	T.ok(v.cost == nil and Yes(v.missing), "nothing priced: no cost, never 0")
	plan = PG.Plan()
	plan.steps[1].all.ah = true
	local w = AsDrawn(plan, "Auction House")
	T.ok(Yes(w.View(1).costAH) and not Yes(w.View(2).costAH), "an estimate on the first alone")
end)

-- FAULT: `cost = all.cost` whatever the mode; or costAH from all.ah in it.
T.case("C1.6 Gather It Yourself: what is still bought", function()
	local plan = PG.Plan({ gather = true })
	plan.steps[1].all.ah = true
	local w = AsDrawn(plan, "gather")
	T.eq(w.View(1).cost, 40000, "Still to Buy")
	T.ok(not Yes(w.View(1).costAH), "the Auction House's are gathered: no estimate")
	plan.steps[1].all.toBuyAH = true
	T.ok(Yes(AsDrawn(plan, "gather, some bought there").View(1).costAH), "some still bought there: one")
end)

-- FAULT: badge = how whatever it is; or leave out the first-step or the Known test.
T.case("C1.7 the badge: how it is learned, while unlearned, on the recipe's first step only", function()
	for how, badge in pairs({ trainer = "trainer", quest = "quest", vendor = "pattern", rep = "pattern", pattern = "pattern" }) do
		local plan = PG.Plan()
		plan.steps[1].learn = { how = how, item = how ~= "trainer" and how ~= "quest" and 99001 or nil, npcs = { 3004 } }
		T.eq(Page(plan).View(1).badge, badge, how)
	end
	local plan = PG.Plan()
	plan.steps[2].spell, plan.steps[2].learn = plan.steps[1].spell, plan.steps[1].learn
	local w = Page(plan)
	T.eq(w.View(1).badge, "trainer", "the recipe's first step")
	T.eq(w.View(2).badge, nil, "its second step: learned by then")
	w.ns.Where.KnownSet = function() return { [plan.steps[1].spell] = true } end
	T.eq(w.View(1).badge, nil, "learned already: none")
end)

-- FAULT: clamp `before` to the last step; or hand the stops after it to the gap.
T.case("C1.8 a rank after the last step is no step's stop; the page draws it", function()
	local plan = PG.Plan()
	plan.ranks[1].before = #plan.steps + 1
	local w = Page(plan)
	for i = 1, #plan.steps do T.eq(#(w.View(i).stops or {}), 0, "step " .. i .. ": no stop") end
	T.ok(w.Draw():Find("Train Expert"), "(the page has its row)")
end)

-- A page that asks for every step hands StepView what StepPlaces worked out once. Every field of every step the same
-- as without it, but the training, which isn't worked out then. Answers the places.
local function SameWithPlaces(RP, plan, line, what)
	local places = RP.StepPlaces(plan)
	for i, st in ipairs(plan.steps) do
		local name = what .. ", step " .. i
		local plain, quick = RP.StepView(plan, st, line), RP.StepView(plan, st, line, places)
		local keys = {}
		for k in pairs(plain) do keys[k] = true end
		for k in pairs(quick) do keys[k] = true end
		T.ok(keys.from and keys.to, name .. ": a view")
		for k in pairs(keys) do
			if k == "training" then
				T.eq(type(plain.training), "number", name .. ": its training without the places")
				T.eq(quick.training, nil, name .. ": none with them")
			elseif k == "stops" then
				T.eq(#quick.stops, #plain.stops, name .. ": as many ranks before it")
				for n, row in ipairs(plain.stops) do T.eq(quick.stops[n], row, name .. ": rank " .. n) end
			else
				T.eq(quick[k], plain[k], name .. ": " .. k)
			end
		end
	end
	return places
end

-- FAULT: `now = places.current ~= nil`; or the stops by the step's number, not its place; or training worked out with places.
T.case("C1.9 with StepPlaces: every field of every step as without it, training apart", function()
	SameWithPlaces(Page(PG.Plan()).RP, PG.Plan(), TAILORING, "at 150")
	local plan = PG.Plan()
	plan.skill, plan.ranks[1].before = 170, 2
	plan.ranks[2] = { rank = { name = "Artisan", kind = "trainer", fee = 50000, skill = 200, cap = 225, level = 35 }, before = 2, at = 170 }
	local w = Page(plan)
	local places = SameWithPlaces(w.RP, plan, TAILORING, "at 170, two ranks before the second")
	T.eq(#w.RP.StepView(plan, plan.steps[2], TAILORING, places).stops, 2, "both of them")
	for what, o in pairs({ ["one unpriced"] = { unpriced = 999 }, ["one old"] = { old = 998 }, gather = { gather = true } }) do
		plan = PG.Plan(o)
		SameWithPlaces(Page(plan).RP, plan, TAILORING, what)
	end
	plan = PG.Plan({ sure = true })
	local st = plan.steps[1]
	st.learn, st.station = { how = "vendor", item = 99001, fee = 700, npcs = { 3004 } }, 7
	st.keep, st.makeMore = { count = 9, spells = { 8762 } }, { crafts = 4, spells = { 8762 } }
	w = Page(plan)
	places = SameWithPlaces(w.RP, plan, TAILORING, "a pattern")
	local v = w.RP.StepView(plan, st, TAILORING, places)
	T.ok(v.badge == "pattern" and v.station == "Loom" and v.keep == st.keep and v.makeMore == st.makeMore, "(its badge, station and extra crafts are there)")
end)

-- FAULT: clamp `before` to the last step.
T.case("C1.10 with StepPlaces: a rank after the last step is kept there, no step's", function()
	local plan = PG.Plan()
	plan.ranks[1].before = #plan.steps + 1
	local w = Page(plan)
	local places = SameWithPlaces(w.RP, plan, TAILORING, "a rank after them all")
	T.eq(places.stops[#plan.steps + 1][1], plan.ranks[1], "after the last")
	for i, st in ipairs(plan.steps) do T.eq(#(w.RP.StepView(plan, st, TAILORING, places).stops or {}), 0, "step " .. i .. ": no stop") end
end)

-- FAULT: `out.index[s] = i`; or count = #plan.steps; or the stops by the step's number.
T.case("C1.11 with StepPlaces: a gap isn't counted, but has its place", function()
	local plan = PG.Plan()
	local first, second = plan.steps[1], plan.steps[2]
	local gap = { from = 165, to = 170, crafts = 0, gap = true }
	second.from = 170
	plan.steps, plan.ranks[1].before = { first, gap, second }, 3
	local w = Page(plan)
	local places = SameWithPlaces(w.RP, plan, TAILORING, "a gap between two steps")
	T.ok(places.count == 2 and places.index[second] == 2 and places.index[gap] == nil, "two steps, the gap none of them")
	T.eq(places.place[second], 3, "the second is the third of the list")
	local v = w.RP.StepView(plan, second, TAILORING, places)
	T.ok(v.index == 2 and v.count == 2 and v.stops[1] == plan.ranks[1], "step 2 of 2, the rank before it")
	v = w.RP.StepView(plan, gap, TAILORING, places)
	T.ok(v.gap == true and v.from == 165 and v.to == 170 and v.index == nil, "the gap: its skills alone")
end)

-- FAULT: `out.first[s.spell] = s`, the last step of a recipe.
T.case("C1.12 with StepPlaces: a recipe in two steps has its badge on the first only", function()
	local plan = PG.Plan()
	plan.steps[2].spell, plan.steps[2].learn = plan.steps[1].spell, plan.steps[1].learn
	local w = Page(plan)
	local places = SameWithPlaces(w.RP, plan, TAILORING, "one recipe twice")
	T.eq(w.RP.StepView(plan, plan.steps[1], TAILORING, places).badge, "trainer", "the first")
	T.eq(w.RP.StepView(plan, plan.steps[2], TAILORING, places).badge, nil, "the second: learned by then")
end)

-- FAULT: `s.to >= plan.skill`; or the last step when none is left.
T.case("C1.13 with StepPlaces: every step done, none is now", function()
	local plan = PG.Plan()
	plan.skill = 190
	local w = Page(plan)
	local places = SameWithPlaces(w.RP, plan, TAILORING, "at 190")
	T.eq(places.current, nil, "no current step")
	for i = 1, 2 do
		local v = w.RP.StepView(plan, plan.steps[i], TAILORING, places)
		T.ok(v.done == true and v.now == false, "step " .. i .. ": done, not now")
	end
end)

-- FAULT: go over plan.steps or plan.ranks without `or {}`; or look at the places before the plan.
T.case("C1.14 with StepPlaces: no steps, no ranks, no plan", function()
	local plan = PG.Plan()
	local row, steps = plan.ranks[1], plan.steps
	local w = Page(plan)
	for what, none in pairs({ ["an empty list"] = {}, ["no list"] = false }) do
		plan.steps, plan.ranks = none or nil, { row }
		local places = w.RP.StepPlaces(plan)
		T.ok(places.count == 0 and places.current == nil and next(places.index) == nil and next(places.first) == nil, "steps, " .. what .. ": nothing")
		T.eq(places.stops[1][1], row, "steps, " .. what .. ": the rank still there")
		plan.steps, plan.ranks = steps, none or nil
		places = SameWithPlaces(w.RP, plan, TAILORING, "ranks, " .. what)
		T.eq(next(places.stops), nil, "ranks, " .. what .. ": no stops")
	end
	plan.ranks = { row }
	local places = w.RP.StepPlaces(plan)
	T.eq(w.RP.StepView(nil, plan.steps[1], TAILORING, places), nil, "no plan")
	T.eq(w.RP.StepView(plan, nil, TAILORING, places), nil, "no step")
end)

-- ---- C2 ----------------------------------------------------------------------------------------------------
local CUFFS, BAG = 1257487, 1257492
local RECIPES = { [CUFFS] = { yellow = 265, grey = 295, ups = 1 }, [BAG] = { yellow = 270, grey = 300, ups = 1 } }
local function OneStep(spell, from, to, sure)
	return { line = TAILORING, skill = from, cap = 300, target = to, mode = "buy", solvedAt = 1, visits = {}, ranks = {},
		steps = { { spell = spell, from = from, to = to, crafts = 5, sure = sure, perPoint = 1,
			perCraft = { mats = { { 14048, 1 } }, cost = 10, exact = false, unpriced = {}, old = {} },
			all = { cost = 50, toBuy = 50, exact = false, need = { [14048] = 5 }, have = {}, gather = {} } } },
		total = { cost = 50, training = 0, patterns = 0, unpriced = 0, old = 0, toSkill = to, toBuy = 50, unpricedItems = {}, oldItems = {} } }
end
local function Pct(p) return math.floor(p * 100 + 0.5) .. "%" end
local function CraftsWord(p)
	local n = 1 / p
	local whole = math.floor(n + 0.5)
	return n < 10 and math.abs(n - whole) > 0.05 and ("%.1f"):format(n) or tostring(whole)
end

-- FAULT: `for s = from, to do`; or leave the ups out; or hand back { p } without its skill.
T.case("C2.1 the points are the page's Chance by Skill Point rows, each skill once", function()
	for _, o in ipairs({ { CUFFS, 252, 270 }, { CUFFS, 266, 275 }, { CUFFS, 270, 295 }, { BAG, 295, 300 } }) do
		local spell, from, to = o[1], o[2], o[3]
		local what = ("%d at %d-%d"):format(spell, from, to)
		local w = Page(OneStep(spell, from, to), { preview = true, recipes = RECIPES })
		local pts, grey = w.RP.ChancePoints(TAILORING, spell, from, to)
		T.eq(type(pts), "table", what .. ": points")
		T.eq(#pts, to - from, what .. ": one a skill")
		T.eq(grey, RECIPES[spell].grey, what .. ": where it turns gray")
		local at = {}
		for i, e in ipairs(pts) do
			T.eq(e.s, from + i - 1, what .. ": in order")
			T.ok(math.abs(e.p - Chance(RECIPES[spell], e.s)) < 1e-9, what .. ": the chance at " .. e.s .. " by hand")
			at[e.s] = e.p
		end
		local d, told = w.Draw("ledger-chance"), 0
		for _, e in ipairs(d.items) do
			if e.kind == "row" then
				local s, pct = e.left:match("^Skill (%d+) · (%d+%%) · Crafts$")
				local a, b, hi, lo = e.left:match("^Skill (%d+)%-(%d+) · (%d+%%) to (%d+%%)$")
				local x, y = e.left:match("^Skill (%d+)%-(%d+) · Every Craft$")
				if not x then x = e.left:match("^Skill (%d+) · Every Craft$") y = x end
				if s then
					T.ok(Pct(at[tonumber(s)]) == pct and CraftsWord(at[tonumber(s)]) == e.right, what .. ": the row at " .. s)
					told = told + 1
				elseif a then
					T.ok(Pct(at[tonumber(a)]) == hi and Pct(at[tonumber(b)]) == lo, what .. ": the row " .. a .. "-" .. b)
					told = told + b - a + 1
				elseif x then
					for k = tonumber(x), tonumber(y) do T.ok(at[k] >= 1, what .. ": sure at " .. k) end
					told = told + y - x + 1
				end
			end
		end
		T.eq(told, #pts, what .. ": the page's rows tell every point")
	end
end)

-- FAULT: keep ChanceRows' `st.sure` return in ChancePoints; or skip an unknown point instead of answering nil.
T.case("C2.2 sure ranges have points too; one unknown point: nil", function()
	local w = Page(OneStep(CUFFS, 252, 260, true), { preview = true, recipes = RECIPES })
	local pts = w.RP.ChancePoints(TAILORING, CUFFS, 252, 260)
	T.ok(pts and #pts == 8 and pts[1].p == 1 and pts[8].p == 1, "252-260: 8 sure points")
	T.ok(not w.Draw("ledger-chance"):Has("Every Craft"), "the page still draws none for a sure step")
	T.eq(w.RP.ChancePoints(TAILORING, 1, 252, 260), nil, "a recipe nobody knows")
	w = Page(OneStep(CUFFS, 252, 260), { preview = true })
	w.ns.Calc.ChanceAt = function(_, s) if s ~= 257 then return 0.5, 0.5 end end
	w.ns.Calc.RouteThresholds = function() return 1, 240, 250, 270 end
	T.eq(w.RP.ChancePoints(TAILORING, CUFFS, 252, 260), nil, "257 unknown: none at all")
	pts = w.RP.ChancePoints(TAILORING, CUFFS, 252, 257)
	T.ok(pts and #pts == 5 and pts[5].p == 0.5, "up to 257: known")
end)

-- ---- real routes -------------------------------------------------------------------------------------------
-- o: line, skill, max, gather, professions, held, prepare(w)
local function Real(o)
	local w = RW.World{ line = o.line, skill = o.skill, max = o.max, level = 60, gatherData = o.gather, professions = o.professions }
	w.settings.routeGather = o.gather == true
	w.PriceAll(10)
	for item, n in pairs(o.held or {}) do w.held[item] = n end
	if o.prepare then o.prepare(w) end
	PG.Doc(w.ns)
	w.ns.Calc.PriceInfo = function() return nil end
	w.ns.Tips = { LineName = function() return "Profession" end }
	PG.Load(w.ns, "RoutePage.lua")
	local plan = w.Route.Solve(o.line)
	T.ok(plan and plan.steps[1], "(a route for " .. o.line .. ")")
	return w, plan
end

-- FAULT: as C1.9's.
T.case("C1.15 with StepPlaces: a real route's steps, from skill 1 and from 100", function()
	local w, plan = Real{ line = FIRSTAID, skill = 1, max = 75 }
	SameWithPlaces(w.ns.RoutePage, plan, FIRSTAID, "First Aid from 1")
	w, plan = Real{ line = FIRSTAID, skill = 100, max = 150 }
	SameWithPlaces(w.ns.RoutePage, plan, FIRSTAID, "First Aid from 100")
end)

-- FAULT: count from st.from whatever s is; or answer 0 or math.huge where the recipe is gray; or nil at the end.
T.case("C3.1 the crafts from a skill to the step's end", function()
	local w, plan = Real{ line = FIRSTAID, skill = 1, max = 75 }
	local recipes = w.Route.Kept(FIRSTAID).ctx.guide.recipes
	local first
	for i, st in ipairs(plan.steps) do
		if st.spell then
			first = first or st
			T.eq(w.Route.CraftsFrom(FIRSTAID, st, st.from), st.ups or st.crafts, "step " .. i .. ": from its start, its own skill-up crafts")
			for s = st.from, st.to - 1 do
				T.eq(w.Route.CraftsFrom(FIRSTAID, st, s), ByHand(recipes[st.spell], s, st.to), "step " .. i .. " from " .. s .. ": by hand")
			end
			T.eq(w.Route.CraftsFrom(FIRSTAID, st, st.to), 0, "step " .. i .. ": at its end")
			T.eq(w.Route.CraftsFrom(FIRSTAID, st, st.to + 5), 0, "step " .. i .. ": past it")
			T.eq(w.Route.CraftsFrom(FIRSTAID, st), ByHand(recipes[st.spell], st.from, st.to), "step " .. i .. ": no skill said, from its start")
		end
	end
	local grey = recipes[first.spell].grey
	T.eq(w.Route.CraftsFrom(FIRSTAID, { spell = first.spell, from = first.from, to = grey + 1 }, grey), nil, "past gray: endless, nil")
	T.eq(w.Route.CraftsFrom(FIRSTAID, { spell = 1, from = 1, to = 5 }, 1), nil, "no such recipe")
	T.eq(w.Route.CraftsFrom(TAILORING, first, first.from), nil, "no route kept for that profession")
end)

-- The route of test_route_counts.lua ("Tailoring from 53, Gather It Yourself"): the bolts made for its second step give
-- points of their own, so the step has fewer crafts than its range alone takes.
-- FAULT: answer st.crafts, or Route.CraftsLeft, at the step's start.
T.case("C3.2 Gather It Yourself: by the chances alone, so a step whose parts give points has fewer crafts", function()
	local w, plan = Real{ line = TAILORING, skill = 53, max = 75, gather = true, professions = { { TAILORING, 53, 75 }, { 393, 300, 300 } },
		prepare = function(world)
			for spell in pairs(world.ns.AutomaticRecipes) do if world.ns.Recipes[spell][1] == TAILORING then world.Know(spell) end end
			local ids, x = {}, 1 * 7919 + 17
			for item in pairs(world.price) do ids[#ids + 1] = item end
			table.sort(ids)
			for _, item in ipairs(ids) do
				x = (x * 16807) % 2147483647
				world.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647))
			end
			world.Route.Forget("test")
		end }
	local recipes = w.Route.Kept(TAILORING).ctx.guide.recipes
	local more = 0
	for i, st in ipairs(plan.steps) do
		if st.spell then
			local n = w.Route.CraftsFrom(TAILORING, st, st.from)
			T.eq(n, ByHand(recipes[st.spell], st.from, st.to), "step " .. i .. ": by hand")
			if n > st.crafts then more = more + 1 end
		end
	end
	T.ok(more > 0, "(a step whose parts give points is among them)")
end)

-- ---- C6 ----------------------------------------------------------------------------------------------------
local function RowsOf(rows)
	local by = {}
	for _, r in ipairs(rows) do
		T.eq(by[r.itemID], nil, "item " .. r.itemID .. ": one row")
		by[r.itemID] = r
	end
	return by
end
-- FAULT: add up every step (no `st.to <= plan.skill`); or `buy = costOf`; or put the vendor's units in the
-- Auction House lane.
T.case("C6.1 added up by item over the steps left; passed ones, the gap and other steps' items apart", function()
	local A, B, C, D, E, GONE = 101, 102, 103, 104, 105, 199
	local plan = PG.Plan()
	local function Step(spell, from, to, all)
		return { spell = spell, from = from, to = to, crafts = 1, perCraft = { mats = {}, unpriced = {}, old = {} }, all = all }
	end
	plan.skill = 160
	plan.steps = {
		Step(1, 150, 160, { need = { [GONE] = 100, [A] = 50 }, have = {}, gather = {}, src = { [GONE] = { ah = 100 }, [A] = { ah = 50 } },
			costOf = { [GONE] = 900, [A] = 500 }, buyOf = { [GONE] = 900, [A] = 500 }, buyAH = { [GONE] = true, [A] = true } }),
		Step(2, 160, 170, { need = { [A] = 36, [B] = 12, [C] = 10 }, have = { [A] = 8, [B] = 12, [C] = 2 }, gather = { [C] = 8 },
			src = { [A] = { bags = 8, vendor = 5, ah = 23 }, [B] = { bags = 12 }, [C] = { bags = 2, gather = 8 } },
			costOf = { [A] = 1300, [B] = 240, [C] = 70 }, buyOf = { [A] = 1000 }, buyAH = { [A] = true }, buyAHUnits = { [A] = 23 } }),
		Step(3, 170, 190, { need = { [A] = 60, [D] = 4, [E] = 6 }, have = { [E] = 1 }, gather = {}, make = { [D] = 4 },
			src = { [A] = { bags = 0, ah = 60 }, [E] = { bags = 1, dust = 2, none = 3 } },
			costOf = { [A] = 3000 }, buyOf = { [A] = 3000 }, buyAH = { [A] = true }, buyAHUnits = { [A] = 60 } }),
		{ from = 190, to = 300, crafts = 0, gap = true },
	}
	local w = Page(plan)
	local rows, total, about = w.RP.RouteMaterials(plan)
	T.eq(#rows, 5, "five materials: the passed step's own is gone")
	for i, item in ipairs({ A, B, C, D, E }) do T.eq(rows[i].itemID, item, "row " .. i .. ": as the steps need them, then by item") end
	local by = RowsOf(rows)
	local want = {   -- need, held, gather, make, dust, vendorUnits, ahUnits, buy
		[A] = { 96, 8, 0, 0, 0, 5, 83, 4000 }, [B] = { 12, 12, 0, 0, 0, 0, 0, 0 }, [C] = { 10, 2, 8, 0, 0, 0, 0, 0 },
		[D] = { 4, 0, 0, 4, 0, 0, 0, 0 }, [E] = { 6, 1, 0, 0, 2, 0, 0, 0 } }
	for item, n in pairs(want) do
		local r = by[item]
		T.ok(r, "item " .. item .. ": a row")
		for i, key in ipairs({ "need", "held", "gather", "make", "dust", "vendorUnits", "ahUnits", "buy" }) do
			T.eq(r[key] or 0, n[i], ("item %d: %s"):format(item, key))
		end
		T.eq(Yes(r.ah), item == A, "item " .. item .. ": an Auction House price in it")
		T.eq(r.missing or 0, item == E and 3 or 0, "item " .. item .. ": units with no price")
		T.eq(Yes(r.done), item == B, "item " .. item .. ": done")
	end
	T.eq(total, 4000, "the total")
	T.ok(about.ah == true and about.missing == true and about.tools == 0, "an estimate, a known part, no tools")
	T.eq(w.RP.RouteMaterials(nil), nil, "no plan")
	plan.skill = 190
	T.eq(#w.RP.RouteMaterials(plan), 0, "every step passed: nothing left")
	T.ok(plan.steps[2].all.need[A] == 36 and plan.steps[2].all.src[A].ah == 23, "the plan is only read")
end)

-- FAULT: leave the tools out of `total`; or give a bought one a row; or drop a made tool's materials, which are on no src.
T.case("C6.5 tools: bought ones in the total with no row, a made one's materials among the rows", function()
	local F, G, H, TOOL, ROD = 106, 107, 108, 500, 501
	local plan = PG.Plan()
	-- (buyAHUnits: the Auction House's units, as the plan has them since F3.)
	local function Step(spell, from, to, need, have, buyOf, buyAH, tools)
		return { spell = spell, from = from, to = to, crafts = 1, perCraft = { mats = {}, unpriced = {}, old = {} }, tools = tools,
			all = { need = need, have = have, gather = {}, src = {}, buyOf = buyOf, buyAH = buyAH, buyAHUnits = buyAH[G] and { [G] = 2 } or {} } }
	end
	plan.skill = 160
	plan.steps = {
		Step(1, 150, 160, {}, {}, {}, {}, { { kind = "buy", item = TOOL, price = 900 } }),
		Step(2, 160, 170, { [F] = 4, [G] = 2, [H] = 3 }, { [H] = 1 }, { [F] = 40, [G] = 90 }, { [G] = true },
			{ { kind = "buy", item = TOOL, price = 150 }, { kind = "make", item = ROD, spell = 9, mats = { { F, 4 }, { G, 2 }, { H, 3 } } } }),
	}
	local w = Page(plan)
	w.ns.Calc.PlanCost = function(id, n)
		if id == F then return 10 * n, true, "exact", "vendor" end
		if id == G then return 45 * n, false, "fresh", "auction" end
		return nil, false, "none"
	end
	local rows, total, about = w.RP.RouteMaterials(plan)
	local by = RowsOf(rows)
	T.ok(#rows == 3 and not by[TOOL] and not by[ROD], "three materials, no row for a tool")
	T.ok(by[F].vendorUnits == 4 and by[F].ahUnits == 0 and by[F].buy == 40 and not Yes(by[F].ah), "4 at a vendor, 40")
	T.ok(by[G].ahUnits == 2 and by[G].vendorUnits == 0 and by[G].buy == 90 and Yes(by[G].ah), "2 on the Auction House, 90, an estimate")
	T.ok(by[H].held == 1 and by[H].missing == 2 and by[H].buy == 0, "1 held, 2 with no price")
	T.eq(total, 40 + 90 + 150, "the total: with the tool still to buy, not the passed step's")
	T.ok(about.tools == 150 and about.ah == true and about.missing == true, "said beside it")
	plan.dust = { items = { { item = H, used = 2 } } }
	local dusted, _, said = w.RP.RouteMaterials(plan)
	local h = RowsOf(dusted)[H]
	T.ok(h.dust == 2 and h.missing == 0 and said.missing == false, "expected from disenchanting: not missing")
end)

-- A real plan's view against sums made here. PriceOf(item, units): what that many cost, bought.
local function Sums(w, plan, PriceOf, what)
	local need, bought, tools = {}, 0, 0
	for _, st in ipairs(plan.steps) do
		if st.spell then
			for item, n in pairs(st.all.need) do need[item] = (need[item] or 0) + n end
			for _, copper in pairs(st.all.buyOf) do bought = bought + copper end
			for _, t in ipairs(st.tools or {}) do if t.kind == "buy" then tools = tools + (t.price or 0) end end
		end
	end
	T.eq(bought + tools, plan.total.toBuy, what .. ": the sum of buyOf (and the tools bought) is the route's Still to Buy")
	local rows, total, about = w.ns.RoutePage.RouteMaterials(plan)
	local by, sum = RowsOf(rows), 0
	for item, n in pairs(need) do
		local r = by[item]
		T.ok(r and r.need == n, what .. ", " .. item .. ": needed")
		T.eq(r.held or 0, math.min(w.held[item] or 0, n), what .. ", " .. item .. ": held")
		local left = n - (r.held or 0) - (r.gather or 0) - (r.make or 0) - (r.dust or 0) - (r.missing or 0)
		T.eq((r.vendorUnits or 0) + (r.ahUnits or 0), left, what .. ", " .. item .. ": the rest is bought")
		T.eq(r.buy or 0, PriceOf(item, left), what .. ", " .. item .. ": its price, units times price")
		T.eq(Yes(r.done), n <= (r.held or 0), what .. ", " .. item .. ": done")
		sum = sum + PriceOf(item, left)
	end
	T.eq(total, sum + tools, what .. ": the total, the tools bought in it")
	T.eq(about.tools, tools, what .. ": how much of it is tools")
	T.eq(total, plan.total.toBuy, what .. ": nothing passed yet, so the route's Still to Buy")
	return by
end
local function Flat(_, n) return 10 * n end
-- The first material of the route's first step, and all the route takes of it.
local function Main(plan)
	local item = plan.steps[1].perCraft.mats[1][1]
	local n = 0
	for _, st in ipairs(plan.steps) do n = n + (st.all and st.all.need[item] or 0) end
	return item, n
end

-- FAULT: `all.buyOf[item] = b` (not added up); or `buyOf + c` (the whole need's cost).
T.case("C6.2 a real route: nothing held, some held, all held; the page's Still to Buy", function()
	local w, plan = Real{ line = FIRSTAID, skill = 1, max = 75 }
	local item, n = Main(plan)
	Sums(w, plan, Flat, "nothing held")
	w, plan = Real{ line = FIRSTAID, skill = 1, max = 75, held = { [item] = 7 } }
	T.ok(n > 7, "(the route takes more than 7: " .. n .. ")")
	Sums(w, plan, Flat, "7 held")
	local d = PG.NewDoc()
	w.ns.RoutePage.Draw(d, { redraw = function() end }, FIRSTAID)
	local _, total = w.ns.RoutePage.RouteMaterials(plan)
	local still = d:Find("Still to Buy to ", true)
	T.eq(still and still.right, PG.Plain(w.ns.Text.Money(total)), "the page's Still to Buy")
	w, plan = Real{ line = FIRSTAID, skill = 1, max = 75, held = { [item] = 100000 } }
	T.ok(Yes(Sums(w, plan, Flat, "all held")[item].done), "all held: done")
end)

-- FAULT: put the price in both lanes; or take buyAH from the whole need instead of what is bought.
T.case("C6.3 bought at a vendor with 7 in stock and on the Auction House: units in both, the price once", function()
	local _, first = Real{ line = FIRSTAID, skill = 1, max = 75 }
	local item = Main(first)
	local function Ladder(id, n)
		if id ~= item then return 10 * n end
		return 4 * math.min(n, 7) + 9 * math.max(0, n - 7)
	end
	local w, plan = Real{ line = FIRSTAID, skill = 1, max = 75, prepare = function(world)
		world.Calc.VendorStock = function(id) return id == item and 7 or nil end
		local plain = world.Calc.PlanCost
		world.Calc.PlanCost = function(id, n)
			if id ~= item then return plain(id, n) end
			n = n or 1
			local past = math.max(0, n - 7)
			return Ladder(id, n), false, "fresh", past > 0 and "auction" or "vendor", past
		end
	end }
	local r = Sums(w, plan, Ladder, "both places")[item]
	T.ok(r and r.vendorUnits == 7 and (r.ahUnits or 0) > 0, "7 at the vendor, the rest on the Auction House")
	T.ok(Yes(r.ah), "an estimate")
end)

-- FAULT: leave the gathered units in ahUnits; or charge them.
T.case("C6.4 Gather It Yourself: what is gathered isn't bought", function()
	local w, plan = Real{ line = ALCHEMY, skill = 1, max = 75, gather = true, professions = { { ALCHEMY, 1, 75 }, { HERBALISM, 300, 300 } } }
	T.eq(plan.mode, "gather", "(the route gathers)")
	local herbs, bought = 0, 0
	for _, r in pairs(Sums(w, plan, Flat, "gather")) do
		if (r.gather or 0) > 0 then
			herbs = herbs + 1
			T.ok((r.buy or 0) == 0 and (r.ahUnits or 0) == 0 and (r.vendorUnits or 0) == 0, r.itemID .. ": gathered, not bought")
			T.ok(not Yes(r.done), r.itemID .. ": still to gather")
		elseif (r.buy or 0) > 0 then
			bought = bought + 1
		end
	end
	T.ok(herbs > 0 and bought > 0, ("both kinds: %d gathered, %d bought"):format(herbs, bought))
end)

-- ---- F1 to F4 (the plan's part "DDS-01": the repairs before slice 3) ------------------------------------------
-- Each fails on the source before its repair. A price "gone" here: Calc.PlanCost has none for it while the solver still
-- steers by one, so the route is the same and only its amounts miss it.
local HEAVY_HIDE, CURED_HEAVY, COPPER_ROD, COPPER_ROD_MAKER, COPPER_BAR = 4235, 4236, 6217, 7421, 2840
local LEATHER, ENCHANTING, ENGINEERING = 165, 333, 202
local function Gone(world, item)
	local plain = world.Calc.PlanCost
	world.Calc.PlanCost = function(id, n)
		if id == item then return nil, false, "none" end
		return plain(id, n)
	end
end
-- Units of a step still to buy with no price, by the plan's own sources.
local function NoPrice(st)
	local n = 0
	for _, src in pairs(st.all.src) do n = n + (src.none or 0) end
	return n
end

-- (The plan's all.short: units still to buy have no price.)
-- FAULT: `missing` from the per-craft lists alone.
T.case("F1.1 Gather It Yourself, only parts to make, their material without a price: no cost and a price missing, never 0", function()
	local plan = PG.Plan({ gather = true })
	local all = plan.steps[1].all
	all.make, all.gather, all.toBuy, all.cost = { [4306] = 36 }, {}, 0, 0
	all.partial, all.short = true, true
	local v = Page(plan).View(1)
	T.ok(v.cost == nil and Yes(v.missing), "got cost " .. tostring(v.cost) .. ", missing " .. tostring(v.missing))
	all.toBuy = 700
	v = Page(plan).View(1)
	T.ok(v.cost == 700 and Yes(v.missing), "700 of it known: a known part")
end)

-- (Leatherworking 150, Buy Instead answered for Heavy Hide: test_route_gather_parts.lua's route, Cured Heavy Hide made.)
-- FAULT: RoutePlan's Charge leaves all.short unset.
T.case("F1.2 a real route: the hide of a part to make has no price", function()
	local w, plan = Real{ line = LEATHER, skill = 150, max = 225, gather = true, professions = { { LEATHER, 150, 225 } }, prepare = function(world)
		for item in pairs(world.price) do world.price[item] = 5000 end
		world.ns.Can.SetBuyInstead(HEAVY_HIDE, true)
		Gone(world, HEAVY_HIDE)
		world.Route.Forget("test")
	end }
	T.eq(plan.mode, "gather", "(the route gathers)")
	local seen = 0
	for i, st in ipairs(plan.steps) do
		if st.spell then
			local v = w.ns.RoutePage.StepView(plan, st, LEATHER)
			T.eq(Yes(v.missing), NoPrice(st) > 0, "step " .. i .. ": a price missing as its sources say")
			if v.missing then T.ok(v.cost == nil or v.cost > 0, "step " .. i .. ": never 0") end
			if st.all.make and st.all.make[CURED_HEAVY] and NoPrice(st) > 0 then seen = seen + 1 end
		end
	end
	T.ok(seen > 0, "(a step makes Cured Heavy Hide from hides with no price)")
end)

-- FAULT: RoutePlan sets all.short in Charge only, not for a tool made first.
T.case("F1.3 Buy mode: a tool made first takes something without a price", function()
	local w, plan = Real{ line = ENCHANTING, skill = 1, max = 300, prepare = function(world)
		world.Solver.WHOLE = false
		Gone(world, COPPER_ROD)
		world.Route.Forget("test")
	end }
	local step
	for _, st in ipairs(plan.steps) do
		for _, t in ipairs(st.tools or {}) do if t.kind == "make" and t.spell == COPPER_ROD_MAKER then step = step or st end end
	end
	T.ok(step and (step.all.need[COPPER_ROD] or 0) > 0, "(a step makes the Runed Copper Rod first)")
	T.eq(#step.perCraft.unpriced + #step.perCraft.old, 0, "(every material of its own is priced)")
	local v = w.ns.RoutePage.StepView(plan, step, ENCHANTING)
	T.ok(Yes(v.missing), "a price is missing")
	T.ok(v.cost == nil or v.cost > 0, "never 0")
end)

-- FAULT: all.short set wherever a price is missing, bought or not; or the per-craft lists read in gather mode too.
T.case("F1.4 a step all gathered or held needs no price: nothing missing", function()
	local plan = PG.Plan({ gather = true, unpriced = 999 })
	local all = plan.steps[1].all
	all.gather, all.toBuy, all.partial = { [4306] = 28, [2321] = 12, [999] = 24 }, 0, true
	T.ok(not Yes(Page(plan).View(1).missing), "gathered")
	local herbs = {}
	local function Alchemy(prepare)
		return Real{ line = ALCHEMY, skill = 1, max = 75, gather = true, professions = { { ALCHEMY, 1, 75 }, { HERBALISM, 300, 300 } }, prepare = prepare }
	end
	local _, first = Alchemy()
	for _, st in ipairs(first.steps) do for item in pairs(st.all and st.all.gather or {}) do herbs[item] = true end end
	T.ok(next(herbs), "(herbs to gather)")
	local w, again = Alchemy(function(world)
		for item in pairs(herbs) do Gone(world, item) end
		world.Route.Forget("test")
	end)
	local seen = 0
	for i, st in ipairs(again.steps) do
		if st.spell then
			local unpriced = #st.perCraft.unpriced > 0
			if unpriced and NoPrice(st) == 0 then seen = seen + 1 end
			T.eq(Yes(w.ns.RoutePage.StepView(again, st, ALCHEMY).missing), NoPrice(st) > 0, "step " .. i .. ": only what is bought needs a price")
		end
	end
	T.ok(seen > 0, "(a step whose gathered herb has no price)")
end)

-- FAULT: units with `buy` 0 left in vendorUnits.
T.case("F2 a tool's material past a vendor's stock, with no Auction House price: missing, not bought for 0", function()
	local H, ROD = 108, 501
	local plan = PG.Plan()
	plan.steps = { { spell = 1, from = 150, to = 160, crafts = 1, perCraft = { mats = {}, unpriced = {}, old = {} },
		tools = { { kind = "make", item = ROD, spell = 9, mats = { { H, 5 } } } },
		all = { need = { [H] = 5 }, have = {}, gather = {}, src = {}, buyOf = {}, buyAH = {}, buyAHUnits = {} } } }
	local w = Page(plan)
	w.ns.Calc.VendorStock = function() return 2 end
	w.ns.Calc.PlanCost = function(_, n)
		if n <= 2 then return 10 * n, true, "exact", "vendor", 0 end
		return nil, false, "none"
	end
	local rows, total, about = w.RP.RouteMaterials(plan)
	T.eq(#rows, 1, "one row")
	T.eq(rows[1].missing, 5, "all 5 without a price")
	T.ok(rows[1].vendorUnits == 0 and rows[1].ahUnits == 0 and rows[1].buy == 0 and total == 0, "none bought, nothing paid")
	T.eq(about.missing, true, "the total is a known part")
end)

-- (The step's own 2 are the vendor's whole stock, 20 copper; the tool's 5 past them have no price: `missing` is "units with
-- no usable price".)
-- FAULT: only a step whose `buy` is 0 looked at.
T.case("F2.2 the same in a step that buys some of it itself: its own bought, the tool's missing", function()
	local H, ROD = 108, 501
	local plan = PG.Plan()
	plan.steps = { { spell = 1, from = 150, to = 160, crafts = 2, perCraft = { mats = { { H, 1 } }, unpriced = {}, old = {} },
		tools = { { kind = "make", item = ROD, spell = 9, mats = { { H, 5, 0 } } } },
		all = { need = { [H] = 7 }, have = { [H] = 0 }, gather = {}, src = { [H] = { bags = 0, vendor = 2 } }, cost = 20, toBuy = 20,
			buyOf = { [H] = 20 }, buyAH = {}, buyAHUnits = { [H] = 0 }, partial = true, short = true } } }
	local w = Page(plan)
	w.ns.Calc.VendorStock = function() return 2 end
	w.ns.Calc.PlanCost = function(_, n)
		if n <= 2 then return 10 * n, true, "exact", "vendor", 0 end
		return nil, false, "none"
	end
	local rows, total, about = w.RP.RouteMaterials(plan)
	T.eq(rows[1].vendorUnits, 2, "the vendor's: its stock")
	T.eq(rows[1].missing, 5, "the tool's 5 without a price")
	T.ok(rows[1].buy == 20 and total == 20 and about.missing == true, "20 copper, a known part")
end)

-- (Engineering from 1: the Arclight Spanner takes Copper Bars, as the steps before it do.)
-- FAULT: a tool's units all put where the first one is sold; or buyAHUnits set, not added up.
T.case("F3 a tool's material after the vendor's stock is gone: its units on the Auction House", function()
	local STOCK = 7
	local function Ladder(id, n)
		if id ~= COPPER_BAR then return 10 * n end
		return 4 * math.min(n, STOCK) + 9 * math.max(0, n - STOCK)
	end
	local w, plan = Real{ line = ENGINEERING, skill = 1, max = 300, prepare = function(world)
		world.Solver.WHOLE = false
		world.Calc.VendorStock = function(id) return id == COPPER_BAR and STOCK or nil end
		local plain = world.Calc.PlanCost
		world.Calc.PlanCost = function(id, n)
			if id ~= COPPER_BAR then return plain(id, n) end
			n = n or 1
			local past = math.max(0, n - STOCK)
			return Ladder(id, n), false, "fresh", past > 0 and "auction" or "vendor", past
		end
		world.Route.Forget("test")
	end }
	local inTool, need = 0, 0
	for _, st in ipairs(plan.steps) do
		need = need + (st.all and st.all.need[COPPER_BAR] or 0)
		for _, t in ipairs(st.tools or {}) do
			for _, m in ipairs(t.kind == "make" and t.mats or {}) do if m[1] == COPPER_BAR then inTool = inTool + m[2] end end
		end
	end
	T.ok(inTool > 0 and need - inTool > STOCK, ("(a tool takes %d, the steps more than the stock: %d)"):format(inTool, need - inTool))
	local r = RowsOf((w.ns.RoutePage.RouteMaterials(plan)))[COPPER_BAR]
	T.eq(r.vendorUnits, STOCK, "the vendor's: no more than it has")
	T.eq(r.ahUnits, need - STOCK, "the rest on the Auction House")
	T.eq(r.buy, Ladder(COPPER_BAR, need), "at its price")
end)

-- FAULT: RouteMaterials asks Route.SkillOf.
T.case("F4 a skill ahead of the plan: both views pass the same steps, by the plan's skill", function()
	local plan = PG.Plan()
	local w = Page(plan)
	w.ns.Route.SkillOf = function() return 170 end
	T.ok(w.View(1).done == false, "the first step isn't passed on its card")
	local by = RowsOf((w.RP.RouteMaterials(plan)))
	T.eq(by[4306] and by[4306].need, 36 + 60, "so its materials are counted")
	T.eq(by[2321] and by[2321].need, 12, "and the ones only it takes")
	plan.skill = 165
	by = RowsOf((w.RP.RouteMaterials(plan)))
	T.ok(w.View(1).done == true and by[2321] == nil and by[4306].need == 60, "a plan at 165: passed on both")
end)

-- ---- C9 ----------------------------------------------------------------------------------------------------
-- What a player sees of one drawn piece.
local function Seen(e)
	local out = {}
	for i, key in ipairs({ "kind", "key", "label", "text", "left", "right", "sub", "leftInk", "rightInk", "subInk", "indent", "off", "marked" }) do
		out[i] = tostring(e[key])
	end
	return table.concat(out, " | ")
end
-- Where `part`'s pieces stand on `page`, all of them, one after the other; nil: nowhere.
local function Within(page, part)
	for at = 0, #page - #part do
		local same = true
		for i = 1, #part do if Seen(page[at + i]) ~= Seen(part[i]) then same = false break end end
		if same then return at + 1 end
	end
end
local function Gives(v) return function() return v end end
local ITEM, OTHER = 4306, 8762
local function Kept(w, plan)
	w.ns.Route.Kept = Gives({ plan = plan, ctx = { guide = { recipes = {} } } })
end
-- Each part: { its name, the plan's options (preview: New Layout on), what the plan needs for it to draw something
-- (plan, the current step, the world), its call with the documented arguments }.
local PARTS = {
	{ "Bank", {}, function(_, _, w) w.ns.Store.Count = Gives({ bags = 0, bank = 5, mail = 2 }) end, function(P, d, _, st) P.Bank(d, st) end },
	{ "Learn", {}, nil, function(P, d, _, st) P.Learn(d, st, false, false) end },
	{ "Tools", {}, function(_, st) st.tools = { { kind = "buy", item = ITEM, price = 150, npcs = { 3004 } }, { kind = "none", item = ITEM } } end,
		function(P, d, _, st) P.Tools(d, st) end },
	{ "Gate", {}, nil, function(P, d, plan, st) P.Gate(d, st, plan) end },
	{ "Get", { preview = true }, function(_, st) st.learn = { how = "vendor", item = 99001, fee = 700, npcs = { 3004 } } end,
		function(P, d, _, st) P.Get(d, st) end },
	{ "WayOut", { preview = true, better = 1200 }, nil, function(P, d, plan) P.WayOut(d, plan) end },
	{ "Cause", {}, function(_, st) st.cause = { lines = { 182 }, items = { { item = ITEM, line = 182, kind = "gather" } } } end,
		function(P, d, _, st) P.Cause(d, st) end },
	{ "PatternFallback", {}, function(_, st) st.fallback = { spell = OTHER, crafts = 9, upto = 160 } end,
		function(P, d, _, st, ctx) P.PatternFallback(d, st, ctx, TAILORING) end },
	{ "Fish", {}, function(_, st) st.noFish = { spell = OTHER, crafts = 9, upto = 160 } end, function(P, d, _, st, ctx) P.Fish(d, st, ctx, TAILORING) end },
	{ "Side", {}, function(_, st) st.side = { spell = OTHER, rare = ITEM, crafts = 2 } end, function(P, d, _, st, ctx) P.Side(d, st, ctx, TAILORING) end },
	{ "Supplement", {}, function(_, st) st.supplements = { { spell = OTHER, crafts = 3, points = 2.5, learned = true } } end,
		function(P, d, plan, st, ctx) P.Supplement(d, st, ctx, TAILORING, plan.skill) end },
	{ "Trip", {}, function(plan, _, w)
		Kept(w, plan)
		w.ns.RouteExtras = { Trip = Gives({ train = { { name = "Expert", fee = 500 } }, buy = {}, others = {}, gold = 500, unpriced = true }),
			Names = Gives("Expert") }
	end, function(P, d, plan, st) P.Trip(d, plan, st, TAILORING) end },
	{ "Dust", {}, function(plan, _, w)
		Kept(w, plan)
		w.ns.Route.EnchantWants = Gives({ [ITEM] = 3 })
		w.ns.RouteExtras = { DustFor = Gives({ { ITEM, 3 } }) }
	end, function(P, d, _, st) P.Dust(d, st, TAILORING) end },
	{ "Rank", {}, function(plan)
		plan.ranks[2] = { rank = { name = "Artisan", kind = "trainer", fee = 50000, skill = 160, cap = 225, level = 35, npcs = { 3004 } }, before = 2, at = 165 }
	end, function(P, d, plan) P.Rank(d, plan.ranks[2], plan) end },
	{ "Materials", {}, nil, function(P, d, plan, st) P.Materials(d, st, plan.fishing, plan.fishKnown, false) end },
	{ "Money", {}, nil, function(P, d, _, st) P.Money(d, st, false) end },
	{ "Fallback", {}, function(plan)
		plan.steps = { { from = 150, to = 300, crafts = 0, gap = true } }
		plan.fallbacks = { { spell = OTHER, chance = 0.5, can = 2 } }
	end, function(P, d, plan, _, ctx) P.Fallback(d, plan, ctx, TAILORING) end },
	{ "Bags", {}, function(plan) plan.bags = { { spell = OTHER, chance = 0.5, can = 2 } } end,
		function(P, d, plan, _, ctx) P.Bags(d, plan, ctx, TAILORING) end },
	{ "LimitedRows", { limited = true }, nil, function(P, d, plan, st) P.LimitedRows(d, plan, st) end },
	{ "FishingAsk", {}, function(_, _, w) w.ns.Route.AskFishing = Gives(true) end, function(P, d) P.FishingAsk(d, TAILORING) end },
	{ "CantGatherAsk", { gather = true }, function(plan, st, w)
		Kept(w, plan)
		w.ns.Can = { BuyInstead = function() end }
		st.needs = { items = { { item = ITEM, text = "Needs Mining" } } }
	end, function(P, d) P.CantGatherAsk(d, TAILORING) end },
	{ "StillToMake", { gather = true }, function(plan) plan.toMake = { { item = ITEM, count = 4, spell = OTHER } } end,
		function(P, d, plan) P.StillToMake(d, plan) end },
	{ "FromDisenchanting", {}, function(plan) plan.dust = { items = { { item = ITEM, used = 2, lines = {}, bags = 2 } } } end,
		function(P, d, plan) P.FromDisenchanting(d, plan) end },
	{ "WhereToFarm", { gather = true }, function(_, _, w) w.ns.Gathering = { Farm = Gives({ { zone = 1 } }), ZoneName = Gives("Durotar") } end,
		function(P, d, plan) P.WhereToFarm(d, plan) end },
	-- (Exact: the card then says nothing the totals would leave out, their price lines being said once a page.)
	{ "Totals", { exact = true }, nil, function(P, d, plan, _, ctx) P.Totals(d, plan, ctx, TAILORING, {}, nil) end },
	{ "Spec", {}, function(_, _, w) w.ns.Route.specs[TAILORING] = { { group = "main", at = 200, list = { { spell = OTHER, unlocks = 2 } } } } end,
		function(P, d, _, _, ctx) P.Spec(d, TAILORING, ctx) end },
	{ "All", {}, function(_, st, w)
		w.ns.Route.All = Gives({ { line = TAILORING, skill = 150, step = st }, { line = ALCHEMY, skill = 20, step = nil } })
	end, function(P, d) P.All(d, TAILORING) end },
	{ "PlanOr", {}, function(plan) plan.stale = true end, function(P, d, plan)
		local got, wait = P.PlanOr(d, TAILORING)
		T.ok(got == plan and wait == "Updating the route...", "PlanOr: the plan and the line over it")
	end },
}

-- FAULT: a part left out of the table, or under another's name; a part that needs something only DrawCard had.
T.case("C9.1 every part, called alone with its documented arguments, draws what the page draws there", function()
	-- (They draw nothing: C9.2, C9.3, C9.4.)
	local listed = { StepButtons = true, FreshDraw = true, PickedStep = true, UnpricedPatterns = true }
	for _, part in ipairs(PARTS) do
		local name, o, prepare, call = part[1], part[2], part[3], part[4]
		listed[name] = true
		local plan = PG.Plan(o)
		local st = plan.steps[1]
		local w = Page(plan, { preview = o.preview })
		if prepare then prepare(plan, st, w) end
		local page, d = w.Draw(), PG.NewDoc()
		T.eq(type(w.RP.Parts[name]), "function", name .. ": a part")
		local ok, err = pcall(call, w.RP.Parts, d, plan, st, { redraw = function() end })
		T.ok(ok, name .. ": called alone (" .. tostring(err) .. ")")
		T.ok(#d.items > 0, name .. ": draws something")
		T.ok(Within(page.items, d.items), name .. ": the page's own rows and buttons, in its order")
	end
	for name in pairs(Page(PG.Plan()).RP.Parts) do T.ok(listed[name], "a part no case calls: " .. name) end
	for name in pairs(listed) do T.ok(Page(PG.Plan()).RP.Parts[name], "a part of the contract missing: " .. name) end
end)

-- FAULT: draw the buttons in StepButtons too; or hand back the skill button only.
T.case("C9.2 StepButtons draws nothing and hands back the page's buttons", function()
	local plan = PG.Plan({ cap = 225 })
	local w, d = Page(plan), PG.NewDoc()
	local list = w.RP.Parts.StepButtons(d, plan, plan.steps[1], TAILORING, nil)
	T.eq(#d.items, 0, "nothing drawn")
	T.eq(#list, 2, "two buttons")
	local page = w.Draw()
	for i, text in ipairs({ "Queue This Step", "Queue to Skill 225" }) do
		local b = page:Button(text)
		T.ok(b, "(the page has " .. text .. ")")
		T.ok(list[i].text == text and (list[i].off == true) == (b.off == true), text .. ": the same, on or off")
		list[i].onClick()
	end
	local calls = w.ns.Route.calls
	T.ok(#calls == 2 and calls[1][1] == "QueueStep" and calls[2][1] == "Queue" and calls[2][3] == 225, "pressed: this step, then to 225")
	plan.switched = true
	list = w.RP.Parts.StepButtons(d, plan, plan.steps[1], TAILORING, "Updating the route...")
	T.ok(list[1].off == true and list[2].off == true and type(list[1].tip) == "function" and #d.items == 0, "a route turned down: both off, and why")
end)

-- FAULT: PickedStep(d, plan, line); or a FreshDraw that is fresh every time.
T.case("C9.3 PickedStep takes no doc; FreshDraw: once fresh, then the same page", function()
	local plan = PG.Plan()
	local w, d = Page(plan, { preview = true }), PG.NewDoc()
	local P = w.RP.Parts
	T.eq(P.PickedStep(plan, TAILORING), plan.steps[1], "no pick: the current step")
	w.RP.Pick(TAILORING, OTHER, { redraw = function() end }, 165)
	T.eq(P.PickedStep(plan, TAILORING), plan.steps[2], "picked: that one")
	T.eq(P.FreshDraw(d, TAILORING, plan), true, "first drawn: fresh")
	T.eq(P.FreshDraw(d, TAILORING, plan), false, "the same plan again: not")
	T.eq(P.FreshDraw(d, ALCHEMY, plan), true, "another profession: fresh")
	T.eq(#d.items, 0, "neither draws")
end)

-- FAULT: `learn.fee == nil` or the bank left out of UnpricedPatterns; or a pattern named once for each step it is in; or
-- the steps' own patterns alone, without the tool makers'.
T.case("C9.4 UnpricedPatterns: the patterns with no price anywhere, the ones the page's totals name", function()
	local function Pattern(over)
		local learn = { how = "vendor", item = 99001, npcs = { 3004 } }
		for k, v in pairs(over or {}) do learn[k] = v end
		return learn
	end
	-- One step's pattern: what the part answers and what the page's own row says.
	local function Of(learn, prepare)
		local plan = PG.Plan()
		plan.steps[1].learn, plan.steps[1].gate = learn, nil
		local w = Page(plan)
		if prepare then prepare(w.ns, plan) end
		local ids = w.RP.Parts.UnpricedPatterns(plan)
		T.eq(type(ids), "table", "a list, whatever there is")
		local row = w.Draw():Find("Patterns to 190")
		T.eq(row and row.sub, ids[1] and "No Price: " .. w.RP.Names(ids) or nil, "the page's row names the same ones")
		if ids[1] then T.eq(row.right, "No Price Yet", "and no amount") end
		return table.concat(ids, " ")
	end
	T.eq(Of(Pattern()), "99001", "sold for nobody knows what: named")
	T.eq(Of(Pattern({ fee = 700 })), "", "a price: not")
	T.eq(Of({ how = "trainer", npcs = { 3004 } }), "", "a trainer's without a fee: no pattern")
	T.eq(Of(Pattern(), function(ns) ns.Calc.Vendor = function(id) return id == 99001 and 700 or nil end end), "", "a vendor price seen: not")
	for _, place in ipairs({ "bags", "bank", "mail" }) do
		T.eq(Of(Pattern(), function(ns)
			ns.Store.Count = function(id)
				local c = { bags = 0, bank = 0, mail = 0 }
				if id == 99001 then c[place] = 1 end
				return c
			end
		end), "", "one in the " .. place .. ": nothing to buy")
	end
	T.eq(Of(Pattern(), function(_, plan) plan.steps[2].spell, plan.steps[2].learn = plan.steps[1].spell, plan.steps[1].learn end), "99001",
		"its recipe in two steps: once")
	T.eq(Of(Pattern(), function(_, plan) plan.steps[2].learn = Pattern({ item = 99002 }) end), "99001 99002", "two patterns: both, in the route's order")
	-- (A tool made first, its recipe not learned. The rows of such a tool aren't this case's.)
	local plan = PG.Plan()
	plan.steps[1].tools = { { kind = "make", item = 501, spell = 9, mats = {}, learn = Pattern({ item = 99003 }) } }
	T.eq(table.concat(Page(plan).RP.Parts.UnpricedPatterns(plan), " "), "99003", "a tool's recipe too")
end)

-- FAULT: OtherTotals' amounts set, not added up; or OtherWords without the amount; or a pattern paid in tokens called
-- unpriced with New Layout on.
T.case("C9.5 what costs something other than gold: OtherTotals and OtherWords say it as the page does", function()
	local function New(preview)
		local plan = PG.Plan()
		plan.steps[1].gate = nil
		plan.steps[1].learn = { how = "vendor", item = 99001, npcs = { 3004 } }
		plan.steps[2].learn = { how = "vendor", item = 99002, npcs = { 3004 } }
		local w = Page(plan, { preview = preview })
		w.ns.RecipeVendorCosts = { [99001] = { [3004] = "90 Merchant's Favor" }, [99002] = { [3004] = "10 Merchant's Favor" } }
		return w, plan
	end
	local w, plan = New(true)
	local list = w.RP.OtherTotals(plan, PG.NewDoc())
	T.eq(#list, 1, "one kind of token: one total")
	T.eq(list[1] and list[1].amount, 100, "90 and 10")
	T.eq(list[1] and w.RP.OtherWords(list[1]), "100 Merchant's Favor", "in words")
	T.eq(#w.RP.Parts.UnpricedPatterns(plan), 0, "neither is without a price")
	local d = w.Draw()
	local row = d:Find("Patterns to 190")
	T.eq(row and row.sub, "100 Merchant's Favor", "the page's Patterns row")
	T.ok(d:Find("100 Merchant's Favor") ~= nil, "and its own row under Other Costs")
	T.eq(w.RP.OtherWords({ amount = 5, name = "Tokens", open = true }), "5 Tokens · Cheapest", "a seller still to choose: the cheapest, said")
	T.eq(w.RP.OtherWords({ name = "Three Moons" }), "Three Moons", "words without an amount as they are")
	w, plan = New(false)
	T.eq(table.concat(w.RP.Parts.UnpricedPatterns(plan), " "), "99001 99002", "New Layout off: today's page calls them unpriced")
end)

return T.done()
