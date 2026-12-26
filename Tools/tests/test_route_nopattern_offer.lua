-- RESTATED 2026-12-20 (batch 20261220-144123, director decision 2; j-2 version SHA-256 d657b065...): the shown-route-only
-- case was an exact saving (plan.better); decision 2 makes it a lower bound: plan.least = K(shown) - K(other), plan.better
-- nil, and after Switch the known total falls by at least it. The other cases are unchanged. Recipes named as an "or"
-- by a step are left out of the picks (the ors are the solve's; a recipe changed after it changes Switch's new solve's
-- "or" and its fee: measured, logs/q1-06l-t3-l, 3774). In this fixture that only drops 3774 from the shown-only list
-- (logs/q2-06l-t3-l p_savings FIXTURE: ors left out both 0, shown only 1, other only 0).
-- 06l (DDS-15 F6, DDS-01 ruling 2026-12-20): Cheaper Route Saves while a pattern has no price. As with a material whose
-- price is missing (test_route_offer: no offer), a saving is said only when it is definite: when both routes buy the same
-- unpriced patterns (each adds the same unknown), the saving stays and is still the fall in the page's total; when the
-- cheaper route buys one the shown route doesn't, nothing is offered (the saving could be less, or none). One only the
-- shown route buys: the saving is at least the amount said (test_route_offer's accepted 18411 offer, 520475, has the
-- kept route buying Pattern: Mooncloth Reagent Bag, which the offer leaves out), so it stays, the fall in the total. Fixture: test_route_offer's Leatherworking 1, buying, kept route at moved prices
-- (Moved(3): a real saving, 13 recipes in both routes, 2 in the shown one only, 1 in the other only). A recipe is made a pattern with no price (vendor, no price, no currency) after the solve, in the guide
-- the plan reads; Route.Get dresses both routes again (no new solve). Control: nothing changed, the offer as it was.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local LEATHER, SKINNING = 165, 393
local PATTERN = 9000921  -- an item no one holds

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
-- (fx: the fixture, test_route_offer's Real ones: line, skill, max, by.)
local LW = { line = LEATHER, skill = 1, max = 75, by = 3 }
local function World(price, save, fx)
	local w = RW.World{ line = fx.line, skill = fx.skill, max = fx.max, side = "A", level = 60,
		professions = { { fx.line, fx.skill, fx.max }, { SKINNING, 300, 300 } } }
	w.settings.routeGather = false
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == fx.line then
			for i = 1, #data[3], 2 do w.price[data[3][i]] = price(data[3][i]) end
		end
	end
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	w.Route.Forget("test")
	return w, w.Route.Solve(fx.line)
end
local function Spread(item) return 20 + (item * 7919) % 2000 end
local function Moved(by)
	return function(item) return math.floor(Spread(item) * (0.85 + 0.05 * ((item * (by * 31 + 7)) % 7))) end
end
local function Kept(fx)
	fx = fx or LW
	local a = World(Spread, nil, fx)
	local w, plan = World(Moved(fx.by), a.char, fx)
	w.fx = fx
	return w, plan
end
local function Read(w)
	w.ns.Store.version = w.ns.Store.version + 1
	w.Route.Get(w.fx.line)
	w.Updates(100000)
	return w.Route.Get(w.fx.line)
end
local function InAll(p) return p.total.cost + p.total.training + p.total.patterns end
local function Spells(p)
	local set = {}
	for _, st in ipairs(p.steps) do if st.spell then set[st.spell] = true end end
	return set
end
-- (The recipe made a pattern with no price, in the guide the kept plan reads.)
local function Unpriced(w, spell)
	local r = w.ns.RouteData.Build(w.fx.line).recipes[spell]
	r.src, r.fee, r.fees, r.price, r.priceWords, r.pattern = "vendor", nil, nil, nil, nil, PATTERN
end
-- One spell in both routes, one in the shown route only, one in the other only (sorted: the same pick every run).
local function Picks(plan)
	local mine, alt = Spells(plan), Spells(plan.others.alt)
	local ors = {}
	for _, p in ipairs({ plan, plan.others.alt }) do
		for _, st in ipairs(p.steps) do for _, id in ipairs(st.ors or {}) do ors[id] = true end end
	end
	local both, onlyMine, onlyAlt = {}, {}, {}
	for s in pairs(mine) do
		if not ors[s] then if alt[s] then both[#both + 1] = s else onlyMine[#onlyMine + 1] = s end end
	end
	for s in pairs(alt) do if not mine[s] and not ors[s] then onlyAlt[#onlyAlt + 1] = s end end
	table.sort(both) table.sort(onlyMine) table.sort(onlyAlt)
	return both, onlyMine, onlyAlt
end

T.case("control: every pattern priced, the saving offered", function()
	local _, plan = Kept()
	T.ok(plan.better and plan.better.saves > 0, "offered: " .. tostring(plan.better and plan.better.saves))
	T.ok(plan.others and plan.others.alt, "the other route kept beside the plan")
end)

T.case("the same unpriced pattern in both routes: the saving stays, the fall in the page's total", function()
	local w, plan = Kept()
	local both = Picks(plan)
	T.ok(#both > 0, "a recipe in both routes")
	Unpriced(w, both[1])
	local now = Read(w)
	T.ok(now.better and now.better.saves > 0, "still offered: " .. tostring(now.better and now.better.saves))
	if now.better then
		T.eq(now.better.saves, InAll(now) - InAll(now.others.alt), "the saving is the fall in Total Purchase Cost")
	end
end)

T.case("an unpriced pattern in the shown route only: Saves at Least K(shown) - K(other), the known total falls by at least it", function()
	local w, plan = Kept()
	local _, onlyMine = Picks(plan)
	T.ok(#onlyMine > 0, "a recipe in the shown route only")
	if onlyMine[1] then
		Unpriced(w, onlyMine[1])
		local now = Read(w)
		T.eq(now.better, nil, "no exact saving")
		T.ok(now.least and now.least.saves > 0, "a lower bound: " .. tostring(now.least and now.least.saves))
		if now.least then
			T.eq(now.least.saves, InAll(now) - InAll(now.others.alt), "K(shown) - K(other)")
			w.Route.Switch(w.fx.line)
			local after = w.Route.Solve(w.fx.line)
			T.ok(InAll(now) - InAll(after) >= now.least.saves, "Switch: the known total falls by at least it (" ..
				(InAll(now) - InAll(after)) .. ")")
		end
	end
end)
for _, which in ipairs({ "other" }) do
	T.case("an unpriced pattern in the " .. which .. " route only: no definite saving, nothing offered", function()
		local w, plan = Kept()
		local _, onlyMine, onlyAlt = Picks(plan)
		local list = which == "shown" and onlyMine or onlyAlt
		T.ok(#list > 0, which .. ": a recipe in that route only")
		if list[1] then
			Unpriced(w, list[1])
			local now = Read(w)
			T.eq(now.better, nil, which .. " route only (" .. list[1] .. "): " .. tostring(now.better and now.better.saves) .. " said")
		end
	end)
end
return T.done()
