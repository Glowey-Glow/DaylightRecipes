-- 06f correction round on j-1 (DDS-15 F7, H4). DDS-01 rulings 2026-12-20:
-- F7: a fish the plan catches (the rank reaches it) carries 0 purchase cost, held or still to catch; held ones still
--     show as had. A fish the rank can't reach is priced as before, held or bought.
-- H4: Shop's gather deduction applies only to the gathering profession's own route entries.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local COOKING, FISHING, ALCHEMY = 185, 356, 171
local P = 100

local function Cook(o)
	local profs = { { COOKING, 1, 300 }, { FISHING, o.fishing or 300, 300 } }
	local w = RW.World{ line = COOKING, skill = 1, max = 300, professions = profs, gatherData = true, level = 60 }
	w.PriceAll(P)
	w.Route.SetFishingRoute(true)
	for item, n in pairs(o.held or {}) do w.held[item] = n end
	w.Route.Forget("t")
	return w
end
local function TPC(t) return t.cost + t.training + t.patterns end
local function Copy(v) if type(v) ~= "table" then return v end local o = {} for k, x in pairs(v) do o[k] = Copy(x) end return o end

-- The caught fish of the plan at Fishing 300 and how many the route takes of each.
local function Caught()
	local w = Cook{}
	local p = w.Route.Solve(COOKING)
	local fish = {}
	for _, st in ipairs(p.steps) do for item, n in pairs(st.all.gather or {}) do fish[item] = (fish[item] or 0) + n end end
	return fish, TPC(p.total), p.total.toBuy
end

T.case("F7: holding 0, 20 or all of a caught fish gives the same Total Purchase Cost and Still to Buy", function()
	local fish, base, toBuy = Caught()
	local item, most
	for i, n in pairs(fish) do if not most or n > most or (n == most and i < item) then item, most = i, n end end
	T.ok(item and most >= 20, "a caught fish used 20 times or more")
	for _, held in ipairs({ 20, most }) do
		local w = Cook{ held = { [item] = held } }
		local p = w.Route.Solve(COOKING)
		SAY("held", held, "TPC", TPC(p.total), "base", base)
		T.eq(TPC(p.total), base, "TPC with " .. held .. " held")
		T.eq(p.total.toBuy, toBuy, "Still to Buy with " .. held .. " held")
		local had, short = 0, 0
		for _, st in ipairs(p.steps) do
			had = had + (st.all.have[item] or 0)
			short = short + (st.all.gather[item] or 0)
		end
		T.eq(had, held, "the held ones still shown as had")
		T.eq(short, most - held, "the rest still to catch")
	end
	-- Every caught fish held.
	local w = Cook{ held = Copy(fish) }
	local p = w.Route.Solve(COOKING)
	T.eq(TPC(p.total), base, "TPC with every caught fish held")
end)

T.case("F7 control: a fish over the rank, held, keeps its worth in the total (as any owned material)", function()
	local w0 = Cook{ fishing = 1 }
	local p0 = w0.Route.Solve(COOKING)
	local ctx = w0.Route.Kept(COOKING).ctx
	local over
	for _, st in ipairs(p0.steps) do
		for item, n in pairs(st.all.need or {}) do
			if w0.RD.Gather(item) == "fish" and not w0.ns.Can.Fish(item, ctx.skills, true).ok and n >= 5 then over = over or item end
		end
	end
	T.ok(over, "a fish over Fishing 1 in the route")
	local w = Cook{ fishing = 1, held = { [over] = 5 } }
	local p = w.Route.Solve(COOKING)
	T.eq(TPC(p.total), TPC(p0.total), "TPC unchanged: the 5 are owned, at their worth")
	T.eq(p.total.toBuy, p0.total.toBuy - 5 * P, "Still to Buy: 5 fewer bought")
end)

T.case("F7: Savings after Switch don't move with the caught fish held", function()
	local fish = Caught()
	local saves = {}
	for _, held in ipairs({ false, true }) do
		local w = Cook{ fishing = 1 }
		w.Route.Solve(COOKING)
		local w2 = Cook{ held = held and Copy(fish) or nil }
		for k, v in pairs(Copy(w.char)) do w2.char[k] = v end
		w2.Route.BETTER_BY = 0.99
		w2.Route.Forget("t")
		local q = w2.Route.Solve(COOKING)
		T.ok(q.better, "an offer")
		local before, s = TPC(q.total), q.better and q.better.saves
		w2.Route.Switch(COOKING)
		local r = w2.Route.Solve(COOKING)
		T.eq(s, before - TPC(r.total), "Savings = change in TPC")
		saves[#saves + 1] = s
	end
	SAY("saves without and with the fish held", saves[1], saves[2])
	T.eq(saves[2], saves[1], "the same Savings, fish held or not")
end)

-- H4: Cooking's kept plan catches Deviate Fish 6522 (stubbed, as no real route does: DDS-15 logs/15-h4); Alchemy's
-- route entry 8240 needs it too. Recipes.lua:395-396.
local DEVIATE, COOK_SPELL, ALCH_SPELL = 6522, 8238, 8240
local function ShopWorld()
	local w = RW.World{ line = COOKING, skill = 1, max = 300, gatherData = true, level = 60,
		professions = { { COOKING, 100, 300 }, { ALCHEMY, 100, 300 }, { FISHING, 300, 300 } } }
	w.Route.Gathers = function() return { [DEVIATE] = 10 }, { [COOKING] = { [DEVIATE] = 10 } } end
	PG.Doc(w.ns)
	w.ns.API = setmetatable({}, { __index = function() return function() end end })
	PG.Load(w.ns, "Shop.lua")
	w.price[DEVIATE] = P
	return w
end
local function Row(list, item) for _, r in ipairs(list or {}) do if r.itemID == item then return r end end end
local function Uses(w, spell)
	for _, m in ipairs(w.Calc.Materials(spell)) do if m[1] == DEVIATE then return m[2] end end
	return 0
end

T.case("H4: another profession's route entry still buys the fish Cooking catches", function()
	local w = ShopWorld()
	T.ok(Uses(w, ALCH_SPELL) > 0, "Alchemy 8240 takes Deviate Fish")
	w.Queue.Add(ALCH_SPELL, 5, { route = { line = ALCHEMY, from = 100, to = 105 } })
	local rows, _, gathering = w.ns.Shop.List()
	local r = Row(rows, DEVIATE)
	SAY("alchemy entry: buy", r and r.buy, "to gather", Row(gathering, DEVIATE) and Row(gathering, DEVIATE).gather)
	T.eq(r and r.buy or 0, 5 * Uses(w, ALCH_SPELL), "Alchemy's fish bought")
	T.eq(Row(gathering, DEVIATE), nil, "no reminder for Alchemy's")
end)

T.case("H4 control: Cooking's own route entry: its fish are a reminder; Alchemy's beside it still bought", function()
	local w = ShopWorld()
	T.ok(Uses(w, COOK_SPELL) > 0, "Cooking 8238 takes Deviate Fish")
	w.Queue.Add(COOK_SPELL, 2, { route = { line = COOKING, from = 100, to = 102 } })
	w.Queue.Add(ALCH_SPELL, 5, { route = { line = ALCHEMY, from = 100, to = 105 } })
	local cook, alch = 2 * Uses(w, COOK_SPELL), 5 * Uses(w, ALCH_SPELL)
	local rows, _, gathering = w.ns.Shop.List()
	local g = Row(gathering, DEVIATE)
	T.eq(g and g.gather or 0, math.min(cook, 10), "Cooking's, up to its plan's catch")
	T.eq(Row(rows, DEVIATE) and Row(rows, DEVIATE).buy or 0, cook + alch - math.min(cook, 10), "the rest bought")
end)

return T.done()
