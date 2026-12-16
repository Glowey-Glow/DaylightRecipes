-- The whole-route check (RouteSolver.lua, the route trial of 2026-12-11): a route is judged by what it
-- costs in all. Fees and patterns once, made parts made or bought, the guaranteed craft at about the
-- same money, a green one where it is far cheaper, never dearer than the point-by-point route by
-- either chance rule; then what the plan says about it (the page: test_route_page.lua). Each case but the
-- never-dearer one fails on 5.4.1.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local w = RW.World{ line = 129, skill = 1, max = 300 }
local Solver, Guide = w.Solver, w.Guide

local function R(t)
	t.reagents = t.reagents or { { t.item or 1, 1 } }
	t.ups, t.src, t.step, t.learn = t.ups or 1, t.src or "trainer", true, t.learn or 1
	t.green = t.green or math.floor((t.yellow + t.grey) / 2)
	return t
end
local function G1(recipes, prep)
	return { recipes = recipes, items = {}, prep = prep or {}, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
end
local function Solve(g, skill, prices, opts)
	opts = opts or {}
	opts.fillGaps = true
	if opts.fees == nil then opts.fees = true end
	return (Solver.Plan(g, skill, opts.learned or {}, function(item) return prices[item] end, function() return true end, {}, {}, opts))
end
local function Has(steps, id)
	for _, st in ipairs(steps) do if st.spell == id then return st end end
	return nil
end
-- The route in all, fees once, by `chance(r, s)` (no made parts).
local function Cost(g, steps, prices, chance)
	local total, know = 0, {}
	for _, st in ipairs(steps) do
		local r = g.recipes[st.spell]
		if not know[st.spell] then know[st.spell] = true total = total + (r.src == "trainer" and r.fee or r.price or 0) end
		for s = st.from, st.to - 1 do
			for _, pair in ipairs(r.reagents) do total = total + prices[pair[1]] * pair[2] / chance(r, s) end
		end
	end
	return total
end
local function Line(r, s) return math.min(1, s <= r.yellow and 1 or (r.grey - s) / (r.grey - r.yellow)) end
local function Steps(r, s) return s < r.yellow and 1 or s < r.green and 0.75 or 0.25 end

T.case("a fee is paid once: not learned for the few points its saving doesn't pay for", function()
	-- 2 saves 40 a craft while it is sure, 10 points, and costs 1,000 to learn (5.4.1 spread the fee to
	-- its gray and took it).
	local g = G1({ [1] = R{ yellow = 60, grey = 90, item = 101 }, [2] = R{ learn = 20, yellow = 30, grey = 70, item = 102, fee = 1000 } })
	T.ok(not Has(Solve(g, 1, { [101] = 100, [102] = 60 }), 2), "a fee of 1,000 to save under 600: no")
	g.recipes[2].fee = 100
	-- (The trip rule off: 2 saves 40% on its points, within TRAINER TRIPS' 50%, and this case is the fee.)
	Solver.TRIPS = false
	T.ok(Has(Solve(g, 1, { [101] = 100, [102] = 60 }), 2), "a fee of 100: yes")
	Solver.TRIPS = true
end)

-- TRAINER TRIPS (owner, 2026-12-14: Alliance Leatherworking went back to Drakk Stonehand at 225 for
-- Rugged Armor Kit, though the Nightscape Pants learned at 219 gave points to 245). 1 is known; 2 is a
-- trainer recipe from 40, a trip of its own.
local function Trip(price2, ranks)
	local g = G1({ [1] = R{ yellow = 290, grey = 300, item = 101 }, [2] = R{ learn = 40, yellow = 290, grey = 300, item = 102 } })
	g.ranks = ranks or {}
	return Solve(g, 1, { [101] = 100, [102] = price2 }, { learned = { [1] = true }, maxSkill = ranks and 75 or nil })
end
T.case("trainer trips: a trip is left out when the recipe before carries its points for at most 50% more", function()
	T.ok(not Has(Trip(80), 2), "2 at 80 a craft, 1 at 100 (25% more): no trip for 2")
	T.ok(Has(Trip(40), 2), "2 at 40 (1 is 150% more): the trip is worth it")
	Solver.TRIPS = false
	T.ok(Has(Trip(80), 2), "with the rule off, 2 is learned for its 20%")
	Solver.TRIPS = true
end)
T.case("trainer trips: the only visit a rank rides stays", function()
	-- (A trainer rank from 30 that lifts the cap of 75: the player goes to the trainer at 40 anyway.)
	local ranks = { { skill = 30, cap = 75, kind = "trainer", name = "Journeyman", fee = 500 } }
	T.ok(Has(Trip(80, ranks), 2), "2's visit is the rank's: kept")
end)

T.case("a pattern's price counts", function()
	local g = G1({ [1] = R{ yellow = 60, grey = 90, item = 101 }, [2] = R{ learn = 20, yellow = 60, grey = 90, item = 102, src = "vendor", pattern = 9, price = 100000 } })
	T.ok(not Has(Solve(g, 1, { [101] = 1000, [102] = 900 }), 2), "a 10 gold pattern that saves under 1 gold: no")
	g.recipes[2].price = 1000
	T.ok(Has(Solve(g, 1, { [101] = 1000, [102] = 900 }), 2), "a 10 silver one: yes")
end)

T.case("a pattern sold for a currency isn't free", function()
	local g = G1({ [1] = R{ yellow = 60, grey = 90, item = 101 }, [2] = R{ learn = 20, yellow = 60, grey = 90, item = 102, src = "vendor", pattern = 9 } })
	T.ok(not Has(Solve(g, 1, { [101] = 1000, [102] = 900 }), 2), "Merchant's Favor for a few silver saved: no")
end)

T.case("a green recipe where the guaranteed one costs far more", function()
	-- From 50: 1 is green (gray at 75), 2 is sure and 100 times dearer.
	local g = G1({ [1] = R{ yellow = 10, green = 40, grey = 75, item = 101 }, [2] = R{ learn = 50, yellow = 100, grey = 130, item = 102 } })
	local steps = Solve(g, 45, { [101] = 1000, [102] = 100000 })
	T.ok(steps[1].spell == 1 and steps[1].to >= 65, "green to 65 or more, not 10 gold a point")
end)

T.case("the guaranteed point at about the same money, not where it is far dearer", function()
	-- 1 fades from 30 (600 a craft): a point costs 720 at 40, 771 at 43 and 783 at 44. 2 always gives one,
	-- at 780: the cheaper from 44 on, worth it a few points before. 4's fee (the case above) is the money
	-- the route saves: the whole is never dearer than before.
	local function From(price)
		local g = G1({ [1] = R{ learn = 30, yellow = 30, green = 60, grey = 90, item = 101 }, [2] = R{ learn = 30, yellow = 80, grey = 110, item = 102 },
			[3] = R{ yellow = 30, grey = 34, item = 103 }, [4] = R{ learn = 10, yellow = 20, grey = 50, item = 104, fee = 1000 } })
		local st = Has(Solve(g, 1, { [101] = 600, [102] = price, [103] = 100, [104] = 60 }), 2)
		return st and st.from or 999
	end
	T.ok(From(780) <= 42, "the guaranteed recipe before it is the cheaper one: from " .. From(780))
	T.ok(From(3000) >= 65, "five times the price: 1 until it is nearly gray: from " .. From(3000))
end)

T.case("a made part is bought when that costs less", function()
	-- 2 makes part 201 (10 cloth at 100); on the Auction House it is 50.
	local g = G1({ [1] = R{ yellow = 60, grey = 90, reagents = { { 201, 1 } } },
		[2] = R{ yellow = 1, green = 2, grey = 3, item = 101, makes = 201, yield = 1, maker = true } }, { [201] = 2 })
	g.recipes[2].reagents = { { 101, 10 } }
	local steps = Solve(g, 5, { [101] = 100, [201] = 50 })
	T.ok(steps.bought and steps.bought[201], "the part is bought")
	steps = Solve(g, 5, { [101] = 1, [201] = 50 })
	T.ok(steps.bought and not steps.bought[201], "made where the cloth is cheap")
end)

-- The real data: the stand-in prices below are the items' ids spread over 20 copper to 60 silver.
local LINES = { 129, 164, 165, 171, 185, 197, 202, 333 }
local function Priced(line, overtime)
	local x = RW.World{ line = line, skill = 1, max = 300 }
	for _, data in pairs(x.ns.Recipes) do
		for i = 1, #data[3], 2 do
			local item = data[3][i]
			x.price[item] = x.price[item] or 20 + (item * 7919) % 6000
		end
	end
	if overtime then
		x.Calc.Talents = function() return overtime, 0, { overtime = overtime, overtimeRank = 5, bartering = 0, barteringRank = 0 } end
	end
	x.SetSkill(1, 300)
	return x
end

T.case("every profession: never dearer than the point-by-point route, by either chance rule, Overtime or not", function()
	for _, overtime in ipairs({ false, 0.20 }) do
		for _, line in ipairs(LINES) do
			local x = Priced(line, overtime or nil)
			local costs = {}
			for i, whole in ipairs({ false, true }) do
				x.Solver.WHOLE = whole
				x.Route.Forget("test")
				local plan = x.Route.Solve(line)
				local g, prices = x.RD.Build(line), x.price
				local up = 1 + (overtime or 0)
				local simple = true
				for _, st in ipairs(plan.steps) do
					for _, pair in ipairs(st.spell and g.recipes[st.spell].reagents or {}) do
						if not prices[pair[1]] or g.prep[pair[1]] then simple = false end
					end
				end
				costs[i] = { total = plan.total.cost + plan.total.training + plan.total.patterns, simple = simple }
				if simple then
					local steps = {}
					for _, st in ipairs(plan.steps) do if st.spell then steps[#steps + 1] = st end end
					costs[i].line = Cost(g, steps, prices, function(r, s) return math.min(1, Line(r, s) * up) end)
					costs[i].old = Cost(g, steps, prices, function(r, s) return math.min(1, Steps(r, s) * up) end)
				end
			end
			local a, b = costs[1], costs[2]
			local what = line .. (overtime and " with Overtime" or "")
			-- (The plan's own totals: whole crafts and the tools with them, so a hair of slack.)
			T.ok(b.total <= a.total * 1.005, ("%s: %d to %d in all"):format(what, a.total, b.total))
			if a.simple and b.simple then
				T.ok(b.line <= a.line + 1, ("%s: the chance line, %d to %d"):format(what, a.line, b.line))
				T.ok(b.old <= a.old + 1, ("%s: 75%% and 25%%, %d to %d"):format(what, a.old, b.old))
			end
		end
	end
end)

T.case("Working Overtime: a point it lifts to 100% is guaranteed", function()
	local r = R{ yellow = 100, grey = 140, item = 1 }
	local was = Guide.boost
	Guide.boost = 1
	T.ok(Guide.Sure(r, 90, 101) and not Guide.Sure(r, 90, 103), "without it: sure up to the yellow skill itself")
	Guide.boost = 1.20
	T.ok(Guide.Sure(r, 90, 107), "rank 5: (140-106)/40 x 1.20 is over 1")
	T.ok(not Guide.Sure(r, 90, 108), "(140-107)/40 x 1.20 is not")
	Guide.boost = was
end)

local function Saves(x, line)
	x.Route.Forget("test")
	local plan = x.Route.Solve(line)
	return plan, x.RD.Build(line)
end
T.case("why a step isn't all guaranteed points: the dearer sure recipe, or that there is none", function()
	local said, none = 0, 0
	for _, line in ipairs(LINES) do
		local x = Priced(line)
		local plan, g = Saves(x, line)
		for _, st in ipairs(plan.steps) do
			if st.other then
				T.ok(not st.sure, "only where a craft may give no point")
				if st.other.none then
					none = none + 1
				else
					said = said + 1
					T.ok(st.other.each > st.perPoint, line .. ": dearer a point than the step's own")
					local from = st.from
					while x.Guide.Chance(g.recipes[st.spell], from) >= 1 do from = from + 1 end
					T.ok(x.Guide.Sure(g.recipes[st.other.spell], from, st.to), line .. ": sure at every point the step isn't")
				end
			end
		end
	end
	T.ok(said > 0, "some steps name a dearer sure recipe (" .. said .. ", none at all: " .. none .. ")")
end)

T.case("a kept route: changed only for one 10% cheaper in all, and what Switch saves counts the learning", function()
	local kept, switched = 0, 0
	for _, line in ipairs(LINES) do
		local x = Priced(line)
		-- (Trips off: the first route has none of the whole check's rules, and TRAINER TRIPS may cost
		-- up to its own slack, which the owner chose apart from this one.)
		x.Solver.WHOLE, x.Solver.TRIPS = false, false
		local first = x.Route.Solve(line)
		local function InAll(p) return p.total.cost + p.total.training + p.total.patterns end
		x.Solver.WHOLE = true
		x.Route.Forget("test")
		local now = x.Route.Solve(line)
		if now.better then
			kept = kept + 1
			local saves = now.better.saves
			T.eq(InAll(now), InAll(first), line .. ": the kept route still shown")
			x.Route.Switch(line)
			local after = x.Route.Solve(line)
			T.eq(InAll(now) - InAll(after), saves, line .. ": Switch saves what it said, fees and patterns in")
		elseif InAll(now) < InAll(first) then
			switched = switched + 1
			T.ok(InAll(now) <= InAll(first) * 0.92, line .. ": taken by itself only for about 10% or more")
		end
	end
	T.ok(kept > 0, ("kept %d, changed by itself %d"):format(kept, switched))
end)

T.case("patterns only the Auction House has: said with price and saving, never planned", function()
	local offered = 0
	for _, line in ipairs(LINES) do
		local x = Priced(line)
		local g = x.RD.Build(line)
		for _, r in pairs(g.recipes) do if r.pattern then x.price[r.pattern] = 100 end end
		local plan = Saves(x, line)
		if plan.offer then
			offered = offered + 1
			T.ok(plan.offer.saves >= 1 and plan.offer.price == 100 * #plan.offer.spells, line .. ": the patterns' prices added")
			for _, spell in ipairs(plan.offer.spells) do T.ok(not Has(plan.steps, spell), line .. ": not in the route: " .. spell) end
		end
	end
	T.ok(offered > 0, "some profession has one worth saying (" .. offered .. ")")
end)

return T.done()
