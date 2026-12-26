-- 06f: a Make X First tool's maker follows the parts' contract (DDS-01 ruling, 2026-12-21, in place of the one of
-- 2026-12-20): the queue makes the parts and tools the route plans. The maker is queued, once, when it is learned,
-- automatic, or taught by the route at or below the skill the step's entry starts from, whether the step's own recipe
-- is learned or not; then its materials are needed and the tool is no shopping row. Engineering: Arclight Spanner (item 6219,
-- maker 7430, 6 Copper Bar 2840).
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local ENG, SPANNER, MAKER, BAR = 202, 6219, 7430, 2840

local function Shop(w)
	local ns = w.ns
	if not ns.Shop or not ns.Shop.List then
		PG.Doc(ns)
		ns.API = setmetatable({}, { __index = function() return function() end end })
		PG.Load(ns, "Shop.lua")
	end
	return ns.Shop
end
local function World(o)
	local w = RW.World{ line = ENG, skill = 1, max = 300, side = "A", level = 60, gatherData = true, professions = { { ENG, 1, 300 } } }
	w.settings.routeGather = o.gather == true
	for spell in pairs(w.ns.AutomaticRecipes or {}) do if w.ns.Recipes[spell] and w.ns.Recipes[spell][1] == ENG then w.Know(spell) end end
	w.PriceAll(100)
	for item, n in pairs(o.held or {}) do w.held[item] = n end
	w.Route.Forget("t")
	return w
end
-- The step whose tools make the Spanner, in the kept plan.
local function ToolStep(w)
	local plan = w.Route.Solve(ENG)
	for i, st in ipairs(plan.steps) do
		for _, need in ipairs(st.tools or {}) do
			if need.kind == "make" and need.spell == MAKER then return st, i, plan end
		end
	end
	return nil, nil, plan
end
local function Queued(w, spell)
	local n, at = 0, nil
	for i, e in ipairs(w.Queue.List()) do if e.spell == spell then n = n + e.count at = at or i end end
	return n, at
end
local function ShopRow(w, item)
	for _, r in ipairs((Shop(w).List())) do if r.itemID == item then return r.buy end end
	return 0
end
-- What the queue's crafts take of `item`, entry by entry (gross); only: one recipe's entries.
local function Gross(w, item, only)
	local n = 0
	for _, e in ipairs(w.Queue.List()) do
		for _, m in ipairs((not only or e.spell == only) and w.Calc.Materials(e.spell) or {}) do
			if m[1] == item then n = n + m[2] * e.count end
		end
	end
	return n
end

T.case("learned step, tool maker still to learn, taught with the step: the maker queued, no Spanner row", function()
	local w = World{}
	local st = ToolStep(w)
	T.ok(st, "a step needs the Spanner made")
	w.Know(st.spell)
	w.Route.Forget("t")
	local st2 = ToolStep(w)
	T.ok(st2 and st2.spell == st.spell, "the step still needs it, now learned")
	T.ok(not w.known[MAKER], "the maker isn't learned")
	w.Route.Queue(ENG, 300)
	local n, at = Queued(w, MAKER)
	local _, stepAt = Queued(w, st2.spell)
	T.eq(n, 1, "the maker queued once, though the step is learned")
	T.ok(at and stepAt and at < stepAt, "before its step")
	T.eq(ShopRow(w, SPANNER), 0, "no Spanner row: it is made")
	T.eq(Gross(w, BAR, MAKER), 6, "the Spanner's 6 Copper Bars (1 craft x 6)")
	T.eq(w.Queue.Needs()[BAR], Gross(w, BAR), "Copper Bars: every queued craft's, the Spanner's 6 among them")
end)

T.case("control: learned step, learned maker: the maker queued before it, no Spanner row", function()
	local w = World{}
	local st = ToolStep(w)
	w.Know(st.spell)
	w.Know(MAKER)
	w.Route.Forget("t")
	local st2 = ToolStep(w)
	T.ok(st2, "the step still needs it made")
	w.Route.Queue(ENG, 300)
	local n, at = Queued(w, MAKER)
	local _, stepAt = Queued(w, st2.spell)
	T.eq(n, 1, "maker queued once")
	T.ok(at and stepAt and at < stepAt, "before its step")
	T.eq(ShopRow(w, SPANNER), 0, "no Spanner row: it is made")
end)

T.case("unlearned step, maker taught at a visit at or before it: the maker queued", function()
	local w = World{}
	local st = ToolStep(w)
	T.ok(st and not w.known[st.spell], "the step isn't learned")
	-- (The plan teaches a tool's maker with the step that first needs it: the tool's learn, its fee in the route's
	-- training (Dress), said on the step's card. Visits list step recipes only.)
	local need
	for _, n in ipairs(st.tools) do if n.spell == MAKER then need = n end end
	T.ok(need and need.learn and not w.known[MAKER], "the plan teaches the maker with the step")
	w.Route.Queue(ENG, 300)
	T.eq((Queued(w, MAKER)), 1, "maker queued once")
	T.eq(ShopRow(w, SPANNER), 0, "no Spanner row")
end)

T.case("control: the Spanner owned: nothing queued for it, no row", function()
	local w = World{ held = { [SPANNER] = 1 } }
	w.Route.Queue(ENG, 300)
	T.eq((Queued(w, MAKER)), 0, "maker not queued")
	T.eq(ShopRow(w, SPANNER), 0, "no row")
end)

-- DDS-14's plan 202-1-s1 rebuilt (Gather It Yourself, its seeded prices): the Copper Bar ledger with the tool counted.
T.case("ledger 202-1-s1: Copper Bars = the steps' 159 + the Spanner's 6", function()
	local w = World{ gather = true }
	w.PriceAll(1000)
	local ids, x = {}, 1 * 7919 + 17
	for item in pairs(w.price) do ids[#ids + 1] = item end
	table.sort(ids)
	for _, item in ipairs(ids) do x = (x * 16807) % 2147483647 w.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647)) end
	w.Route.Forget("t")
	local plan = w.Route.Solve(ENG)
	local g = w.Route.Kept(ENG).ctx.guide
	local steps = 0
	for _, st in ipairs(plan.steps) do
		local r = st.spell and g.recipes[st.spell]
		for _, p in ipairs(r and r.reagents or {}) do
			if p[1] == BAR then steps = steps + p[2] * (st.crafts + (st.makeMore and st.makeMore.crafts or 0)) end
		end
	end
	w.Route.Queue(ENG, 300)
	SAY("bars: steps", steps, "queue", w.Queue.Needs()[BAR])
	T.eq(steps, 159, "the steps' bars")
	T.eq(w.Queue.Needs()[BAR], steps + 6, "and the Spanner's 6")
end)

return T.done()
