-- Use Disenchants (routeDisenchant, 2026-12-19): Enchanting's route counts what the character's planned
-- crafts (the other kept routes) and bag gear are expected to disenchant into, off Still to Buy only:
-- the steps, the need, what is owned and Total Purchase Cost stay.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local ENCHANTING, TAILORING = 333, 197
local DUST = 10940   -- Strange Dust

local function World(on, o)
	o = o or {}
	local w = RW.World{ line = ENCHANTING, skill = 1, max = 300, gatherData = true,
		professions = { { ENCHANTING, 1, 300 }, { o.other or TAILORING, 1, 300 } } }
	w.char.prof[o.other or TAILORING] = { skill = 1, max = 300 }
	w.settings.routeDisenchant = on
	w.settings.routeEnchant = false
	w.settings.routeGather = o.gather == true
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == ENCHANTING or data[1] == TAILORING then
			for i = 1, #data[3], 2 do w.price[data[3][i]] = 100 end
		end
	end
	w.bag, w.deVersion = {}, 1
	w.ns.Disenchant = { Bag = function() return w.bag end, Version = function() return w.deVersion end }
	w.Route.Forget("test")
	return w
end
local function Steps(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do out[#out + 1] = tostring(st.spell) .. ":" .. st.from .. "-" .. st.to end
	return table.concat(out, " ")
end
local function Sum(plan, key, item)
	local n = 0
	for _, st in ipairs(plan.steps) do n = n + (st.all and st.all[key] and st.all[key][item] or 0) end
	return n
end
local function Used(plan, item)
	for _, e in ipairs(plan.dust and plan.dust.items or {}) do if e.item == item then return e.used, e end end
	return 0
end
-- The receipt: Still to Buy, the owned rows and the disenchants add up to Total Purchase Cost.
local function AddsUp(plan, what)
	local t = plan.total
	T.eq(t.toBuy + t.dust + t.owned.gathered + t.owned.bought + t.owned.unknown, t.cost, what .. ": the rows add up")
end

T.case("off: no estimate, the totals as ever", function()
	local w = World(false)
	w.Route.Solve(TAILORING)
	local plan = w.Route.Solve(ENCHANTING)
	T.eq(plan.dust, nil, "nothing counted")
	T.eq(plan.total.dust, 0, "nothing saved")
	T.eq(plan.total.toBuy, plan.total.cost, "all still bought")
end)

T.case("on: Tailoring's planned gear comes off Still to Buy; the steps, need and cost stay", function()
	for _, gather in ipairs({ false, true }) do
		local mode = gather and "gather" or "buy"
		local off = World(false, { gather = gather })
		off.Route.Solve(TAILORING)
		local was = off.Route.Solve(ENCHANTING)
		local w = World(true, { gather = gather })
		w.Route.Solve(TAILORING)
		local plan = w.Route.Solve(ENCHANTING)
		T.eq(Steps(plan), Steps(was), mode .. ": the same steps")
		T.eq(Sum(plan, "need", DUST), Sum(was, "need", DUST), mode .. ": the same need")
		T.eq(plan.total.cost, was.total.cost, mode .. ": the same Total Purchase Cost")
		T.ok(plan.total.dust > 0, mode .. ": some is expected (" .. plan.total.dust .. ")")
		T.eq(plan.total.toBuy, was.total.toBuy - plan.total.dust, mode .. ": Still to Buy less that")
		AddsUp(plan, mode)
		for _, e in ipairs(plan.dust.items) do
			local expected = e.bags
			for _, n in pairs(e.lines) do expected = expected + n end
			T.ok(e.used <= expected + 1e-6, mode .. ": never more than expected, item " .. e.item)
			T.ok(e.used <= Sum(plan, "need", e.item), mode .. ": never more than needed, item " .. e.item)
		end
	end
end)

T.case("what Tailoring still crafts, by its average yield; crafts behind the skill don't count", function()
	local w = World(true)
	local tailoring = w.Route.Solve(TAILORING)
	local guide = w.Route.Kept(TAILORING).ctx.guide
	local want = 0
	for _, st in ipairs(tailoring.steps) do
		local r = guide.recipes[st.spell]
		local de = r and r.makes and w.Calc.Disenchant(r.makes)
		for _, m in ipairs(de and de.mats or {}) do
			if m.itemID == DUST then want = want + m.each * (st.crafts * (r.yield or 1) - (st.keep and st.keep.count or 0)) end
		end
	end
	local X = w.ns.RouteExtras
	local skills = { [TAILORING] = 1, [ENCHANTING] = 1 }
	T.ok(want > 0, "(the route makes gear that gives Strange Dust: " .. want .. ")")
	T.ok(math.abs(X.DustSupply(skills)[DUST].n - want) < 1e-6, "each craft at its average")
	T.eq(X.DustSupply({})[DUST], nil, "a profession not known: nothing")
	-- The same kept plan at the end of the skill: nothing left to craft.
	w.char.prof[TAILORING].skill = 300
	for _, p in pairs(w.profs) do if p.line == TAILORING then p.rank = 300 end end
	w.Fire("SKILL_LINES_CHANGED")
	T.eq(X.DustSupply(skills)[DUST], nil, "all its steps done: nothing more")
end)

T.case("bag gear counts, less what is worth more sold; a bag change follows with no new solve", function()
	local w = World(true, { other = 182 })
	local plan = w.Route.Solve(ENCHANTING)
	local solved = Steps(plan)
	T.eq(#plan.dust.items, 0, "nothing in the bags: nothing")
	T.eq(plan.dust.waiting, nil, "no gear profession: nothing to wait for")
	local function Gear(n, sell) return { itemID = 1, sell = sell, de = { mats = { { itemID = DUST, each = n } } } } end
	w.bag = { Gear(2.6), Gear(1.5), Gear(50, true) }
	w.deVersion = 2
	local again = w.Route.Get(ENCHANTING, true)
	T.eq(again, plan, "the same kept plan")
	T.eq(Used(again, DUST), 4, "4.1 expected: 4 counted, the Sell Instead one left out")
	T.eq(Steps(again), solved, "the same steps")
	AddsUp(again, "bags")
	-- Owned dust first, then the estimate.
	local need = Sum(again, "need", DUST)
	w.held[DUST] = need - 1
	w.ns.Store.version = w.ns.Store.version + 1
	T.eq(Used(w.Route.Get(ENCHANTING, true), DUST), 1, "all but one owned: one counted")
	AddsUp(plan, "owned and bags")
	-- The switch off and on again: the kept plan follows.
	w.settings.routeDisenchant = false
	T.eq(w.Route.Get(ENCHANTING, true).dust, nil, "switched off: gone")
	w.settings.routeDisenchant = true
	T.eq(Used(w.Route.Get(ENCHANTING, true), DUST), 1, "switched on: back")
end)

T.case("the page asks: Tailoring's route worked out after Enchanting's, then counted, and it settles", function()
	local w = World(true)
	local plan = w.Route.Solve(ENCHANTING)
	T.eq(plan.dust.waiting and plan.dust.waiting[1], TAILORING, "Tailoring's route is waited for")
	T.eq(plan.total.dust, 0, "nothing counted yet")
	w.Route.Get(ENCHANTING, true)
	T.ok(not w.Updating(), "a tooltip's ask starts nothing")
	w.Route.Get(ENCHANTING)
	T.ok(w.Updating(), "the page's does")
	w.Updates(100000)
	T.ok(w.Route.Kept(TAILORING) ~= nil, "Tailoring's route kept")
	plan = w.Route.Get(ENCHANTING)
	T.eq(plan.dust.waiting, nil, "nothing waited for")
	T.ok(plan.total.dust > 0, "counted")
	for _ = 1, 3 do
		w.Route.Get(ENCHANTING)
		T.ok(not w.Updating(), "settled: no solve after solve")
	end
	-- With Plan for Enchanting on, Tailoring hangs on Enchanting's needs: still no loop.
	w.settings.routeEnchant = true
	w.Route.Forget("set")
	local rounds = 0
	repeat
		w.Route.Get(ENCHANTING)
		local busy = w.Updating()
		if busy then w.Updates(100000) rounds = rounds + 1 end
	until not busy or rounds > 10
	T.ok(rounds <= 4, "both on: settled after " .. rounds .. " solves")
end)

return T.done()
