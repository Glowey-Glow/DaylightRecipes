-- luacheck: read globals T ADDON_ROOT SAY unpack
-- D3 (batch 20261220-181338-010299, DDS-06s; contract reports/04.md): the whole-route ranking (RouteSolver Whole, W.Cost)
-- charges each reusable tool once per evaluated route, nested in a made tool's maker or asked for directly, in either
-- order, as the page gives each once (RouteData.ToolNeeds, `given`). Before: toolCost added a maker's own tools on every
-- call, known or not, so the Blacksmith Hammer was charged again inside the Arclight Spanner (DDS-07, t7_tooltwice_r3:
-- 36 for 12599, 54 for Engineering 100's route, measured on the fallback).
-- FROM THE DATA (client export 1.60.1.71542 dbfilesclient, read 2026-12-20): ItemSparse 5956 Blacksmith Hammer BuyPrice
-- 18; SpellTotems 12599 Mithril Casing asks totem categories 162 (hammer) and 14 (spanner); 7430 Arclight Spanner, 12590
-- Gyromatic Micro-Adjustor and 12589 Mithril Tube ask 162. So a route that buys the hammer pays 18 once.
-- Measure: the ranking's own sum (Plan's total) of the same steps, a hammer held against not held: the difference is
-- what the ranking charges for the hammer. Fees off unless a case says otherwise.
-- NEGATIVE CONTROL (last case): the seam Solver.ToolHad (the walk's "the route has this tool already") answering no for
-- one case, as if the check were taken out: the ranking must charge 36 again, so the cases above would fail.
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local ENG, HAMMER, PRICE, HAMMER_KEY, SPANNER_KEY = 202, 5956, 18, 162, 14
local CASING, SPANNER, GYRO = 12599, 7430, 12590

local function Seeded(w, seed)
	w.PriceAll(1000)
	local ids, x = {}, seed * 7919 + 17
	for item in pairs(w.price) do ids[#ids + 1] = item end
	table.sort(ids)
	for _, item in ipairs(ids) do
		x = (x * 16807) % 2147483647
		w.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647))
	end
end
local function Setup(skill)
	local w = RW.World{ line = ENG, skill = skill, max = 300, side = "A", level = 60, gatherData = false, professions = { { ENG, skill, 300 } } }
	w.settings.routeGather = false
	Seeded(w, ENG + skill)
	local args
	local real = w.Solver.Plan
	w.Solver.Plan = function(...) args = { ... } return real(...) end
	w.Route.Forget("test")
	local plan = w.Route.Solve(ENG)
	w.Solver.Plan = real
	return w, plan, args, real
end
-- The ranking's total function of a solve with `list` fixed, `extra` held (item -> n) on top of the solve's own.
local function Totals(real, args, list, extra, fees)
	local guide, sk, learned, price, allow, prefer, held, opts = unpack(args, 1, 8)
	local h = {}
	for k, v in pairs(held or {}) do h[k] = v end
	for k, v in pairs(extra or {}) do h[k] = v end
	local fixed = {}
	for _, st in ipairs(list) do for s = math.max(st.from, sk), st.to - 1 do fixed[s] = st.spell end end
	local o = {}
	for k, v in pairs(opts or {}) do o[k] = v end
	o.fixed, o.cuts, o.offers, o.plain, o.fees = fixed, nil, nil, nil, fees
	return real(guide, sk, learned, price, allow, prefer, h, o).total
end
-- What the ranking charges for the hammer on `list`: not held minus held.
local function Charged(real, args, list, extra, fees)
	local with = {}
	for k, v in pairs(extra or {}) do with[k] = v end
	with[HAMMER] = 1
	local a = Totals(real, args, list, extra, fees)(list)
	local b = Totals(real, args, list, with, fees)(list)
	return a - b, a, b
end
-- A step of `id` from `from` (at least its learn skill), up to `n` points, within the recipe's grey.
local function Step(guide, id, from, n)
	local r = guide.recipes[id]
	local a = math.max(from, r.learn or 0)
	local b = math.min(a + n, r.grey or a)
	return { spell = id, from = a, to = b }
end
local function Has(list, v) for _, x in ipairs(list or {}) do if x == v then return true end end return false end
local function PageHammers(plan)
	local n, paid = 0, 0
	for _, st in ipairs(plan.steps) do
		for _, t in ipairs(st.tools or {}) do
			if t.item == HAMMER then n = n + 1 if t.kind == "buy" then paid = paid + (t.price or 0) end end
		end
	end
	return n, paid
end

T.case("the data: the hammer sold at 18, the casing asks hammer and spanner, the spanner's maker asks the hammer", function()
	local w = Setup(200)
	local g = w.RD.Build(ENG)
	local t = g.tools[HAMMER_KEY]
	T.eq(t and t.buy, HAMMER, "the hammer's key bought as 5956")
	T.eq(t and t.price, PRICE, "at 18 (ItemSparse 5956 BuyPrice)")
	T.ok(Has(g.recipes[CASING].tools, HAMMER_KEY) and Has(g.recipes[CASING].tools, SPANNER_KEY), "12599 asks 162 and 14")
	T.ok(Has(g.recipes[SPANNER].tools, HAMMER_KEY), "7430 asks 162")
	T.ok(Has(g.recipes[GYRO].tools, HAMMER_KEY), "12590 asks 162")
	T.ok(Has(g.tools[SPANNER_KEY] and g.tools[SPANNER_KEY].makers, SPANNER), "the spanner's makers: 7430")
end)

T.case("12599 alone (hammer, and the spanner made with the hammer): the hammer once", function()
	local w, _, args, real = Setup(200)
	T.ok(args ~= nil, "solved")
	if not args then return end
	local list = { Step(w.RD.Build(ENG), CASING, 215, 30) }
	local d, a, b = Charged(real, args, list)
	SAY("ALONE", a, b, d)
	T.eq(d, PRICE, "the hammer charged once")
end)

T.case("12599, its tools in both orders: the hammer once each way", function()
	local w, _, args, real = Setup(200)
	if not args then T.ok(false, "solved") return end
	local r = w.RD.Build(ENG).recipes[CASING]
	local was = r.tools
	for _, order in ipairs({ { SPANNER_KEY, HAMMER_KEY }, { HAMMER_KEY, SPANNER_KEY } }) do
		r.tools = order   -- (a new table: the data's own stays as it is)
		local ok, d = pcall(Charged, real, args, { Step(w.RD.Build(ENG), CASING, 215, 30) })
		r.tools = was
		T.ok(ok, "solved (" .. tostring(not ok and d or "") .. ")")
		SAY("ORDER", order[1], order[2], d)
		T.eq(d, PRICE, "order " .. order[1] .. "," .. order[2] .. ": the hammer once")
	end
end)

T.case("shared: 12590 (hammer direct) and 12599 (hammer direct and in the spanner), both orders", function()
	local w, _, args, real = Setup(200)
	if not args then T.ok(false, "solved") return end
	local g = w.RD.Build(ENG)
	local gyro, casing = Step(g, GYRO, 200, 10), Step(g, CASING, 215, 10)
	T.ok(gyro.to > gyro.from and casing.to > casing.from and gyro.to <= casing.from, "two steps, one after the other")
	local d1 = Charged(real, args, { gyro, casing })
	-- (The other order: the casing first, then the micro-adjustor from the skill after it, while it still gives points.)
	local casing2 = Step(g, CASING, 215, 5)
	local gyro2 = { spell = GYRO, from = casing2.to, to = math.min(casing2.to + 5, g.recipes[GYRO].grey or 0) }
	local d2 = gyro2.to > gyro2.from and Charged(real, args, { casing2, gyro2 }) or nil
	SAY("SHARED", d1, d2)
	T.eq(d1, PRICE, "micro-adjustor then casing: the hammer once")
	if d2 then T.eq(d2, PRICE, "casing then micro-adjustor: the hammer once") end
end)

T.case("the spanner made at its own step first: the casing pays neither again", function()
	local w, _, args, real = Setup(50)
	if not args then T.ok(false, "solved") return end
	local g = w.RD.Build(ENG)
	local list = { Step(g, SPANNER, 50, 5), Step(g, CASING, 215, 10) }
	T.ok(list[1].to > list[1].from, "a spanner step")
	local d = Charged(real, args, list)
	SAY("MADE FIRST", d)
	T.eq(d, PRICE, "the hammer once")
end)

T.case("owned spanner: the hammer still once (the casing asks it directly)", function()
	local w, _, args, real = Setup(200)
	if not args then T.ok(false, "solved") return end
	local g = w.RD.Build(ENG)
	local spanner = g.tools[SPANNER_KEY].items[1]
	T.ok(spanner ~= nil and not Has(g.tools[HAMMER_KEY].items, spanner), "a spanner item that is no hammer")
	local d = Charged(real, args, { Step(g, CASING, 215, 30) }, { [spanner] = 1 })
	T.eq(d, PRICE, "spanner held: the hammer once")
end)

T.case("fees on: the hammer once", function()
	local w, _, args, real = Setup(200)
	if not args then T.ok(false, "solved") return end
	local d = Charged(real, args, { Step(w.RD.Build(ENG), CASING, 215, 30) }, nil, true)
	SAY("FEES", d)
	T.eq(d, PRICE, "the hammer once with fees")
end)

T.case("competing routes keep their own totals", function()
	local w, _, args, real = Setup(200)
	if not args then T.ok(false, "solved") return end
	local g = w.RD.Build(ENG)
	local A = { Step(g, GYRO, 200, 10), Step(g, CASING, 215, 10) }
	local B = { Step(g, CASING, 215, 10) }
	local total = Totals(real, args, A)
	local a1 = total(A)
	local b1 = total(B)
	local a2 = total(A)
	local b2 = Totals(real, args, B)(B)
	SAY("COMPETING", a1, b1, a2, b2)
	T.eq(a2, a1, "A again: the same")
	T.eq(b2, b1, "B on its own: the same as after A")
end)

for _, skill in ipairs({ 1, 100, 200 }) do
	T.case("Engineering " .. skill .. ": the shown route charges the hammer as the page pays it", function()
		local _, plan, args, real = Setup(skill)
		T.ok(args ~= nil and plan ~= nil, "solved")
		if not (args and plan) then return end
		local list = {}
		for _, st in ipairs(plan.steps) do if st.spell then list[#list + 1] = { spell = st.spell, from = st.from, to = st.to } end end
		local n, paid = PageHammers(plan)
		local d = Charged(real, args, list)
		SAY("ROUTE", skill, "ranked charge", d, "| page hammer rows", n, "paid", paid)
		T.ok(n <= 1, "the page gives the hammer at most once")
		T.eq(paid, n > 0 and PRICE or 0, "the page pays 18 for it, once")
		T.eq(d, paid, "the ranking charges what the page pays")
	end)
end

T.case("negative control: with Solver.ToolHad off, the hammer is charged twice again", function()
	local w, _, args, real = Setup(200)
	if not args then T.ok(false, "solved") return end
	local Solver = w.ns.RouteSolver
	T.eq(type(Solver.ToolHad), "function", "the seam")
	if type(Solver.ToolHad) ~= "function" then return end
	local list = { Step(w.RD.Build(ENG), CASING, 215, 30) }
	local was = Solver.ToolHad
	Solver.ToolHad = function() return false end
	local ok, d = pcall(Charged, real, args, list)
	Solver.ToolHad = was
	T.ok(ok, "solved (" .. tostring(not ok and d or "") .. ")")
	SAY("MUTANT", d)
	T.eq(d, 2 * PRICE, "without the check: 36 again")
	T.eq((Charged(real, args, list)), PRICE, "the seam back: 18")
end)

return T.done()
