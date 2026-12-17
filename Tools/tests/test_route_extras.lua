-- 5.2.0, Professionally Lost's phase-2 route extras (RouteExtras.lua; PL's Plan.Supplement,
-- Impromptu.IsRaw, Plan.Sides, Engine/Trip.lua, DisenchantTab.MadeForDust): supplements from raw
-- loot on hand under the current step, side crafts from stock-only materials, what a far trainer's
-- town also has, and the gear another route makes for Enchanting's dust. Engine side, on small
-- guides in RouteData's shape inside the real route world (mocks_route.lua).
-- luacheck: globals C_Map
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

-- A guide: the step's recipe 1 (hard loot: item 100), and what could stand beside it.
--   2: learned, raw loot 200 + vendor 300: cheaper a point -> a supplement
--   3: a trainer recipe (learn 100, fee 900), raw loot 200 only -> a supplement (Learn at Trainer)
--   4: learned, takes made item 400 (not raw) -> never
--   5: a pattern recipe not learned -> never
--   6: learned, takes stock-only 500 (Black Lotus style) -> a side craft
local function Guide()
	return {
		recipes = {
			[1] = { learn = 100, yellow = 130, green = 145, grey = 160, reagents = { { 100, 2 } }, src = "trainer" },
			[2] = { learn = 90, yellow = 120, green = 140, grey = 150, reagents = { { 200, 3 }, { 300, 1 } }, src = "trainer" },
			[3] = { learn = 100, yellow = 125, green = 135, grey = 150, reagents = { { 200, 2 } }, src = "trainer", fee = 900 },
			[4] = { learn = 90, yellow = 140, green = 150, grey = 170, reagents = { { 400, 1 } }, src = "trainer" },
			[5] = { learn = 100, yellow = 140, green = 150, grey = 170, reagents = { { 200, 1 } }, src = "pattern" },
			[6] = { learn = 100, yellow = 125, green = 140, grey = 155, reagents = { { 500, 1 }, { 300, 2 } }, src = "trainer" },
		},
		items = { [100] = {}, [200] = {}, [300] = { unlimited = true }, [400] = {}, [500] = { stockOnly = true } },
		prep = {},
	}
end

local function Ctx(w, o)
	o = o or {}
	local g = Guide()
	-- (Loots a unit: 100 is a 10% drop, 200 a sure one.)
	w.ns.RouteData.SteerWeight = function(item) return ({ [100] = 10, [200] = 1 })[item], "src" .. item end
	w.ns.GatherItems = { [100] = true, [200] = true }
	local price = { [100] = 10, [200] = 1, [300] = 5, [400] = 50, [500] = 1 }
	return { guide = g, gather = o.gather ~= false, skill = 110, line = 197,
		learned = { [1] = true, [2] = true, [4] = true, [6] = true },
		allow = function() return true end,
		price = function(item, info)
			if info and info.unlimited then return 0.1, "collect" end
			return price[item], "collect"
		end }
end

local function Step(from, to, spell) return { spell = spell or 1, from = from, to = to } end

T.case("raw loot: gathered, looted or sold without limit; never a made item", function()
	local w = RW.World{ line = 197, skill = 110 }
	local X = w.ns.RouteExtras
	T.ok(X and X.IsRaw, "RouteExtras loaded")
	local g = Guide()
	w.ns.GatherItems = { [200] = true }
	T.eq(X.IsRaw(g, 200), true, "in the gathering data")
	T.eq(X.IsRaw(g, 300), true, "a vendor sells it without limit")
	T.eq(X.IsRaw(g, 2996), false, "Bolt of Linen Cloth: a recipe makes it")
	T.eq(X.IsRaw(g, 400), false, "unknown and not trade goods: not raw")
end)

T.case("supplements: cheaper points from loot on hand under a hard step", function()
	local w = RW.World{ line = 197, skill = 110 }
	local X = w.ns.RouteExtras
	local ctx = Ctx(w)
	w.held[200] = 30
	local have = function(item) return w.held[item] or 0 end
	local list = X.Supplements(ctx, Step(110, 130), have, { [200] = 6 })
	T.ok(list and #list == 2, "two offers (most " .. X.SUPPLEMENT_MAX .. ")")
	local by = {}
	for _, s in ipairs(list or {}) do by[s.spell] = s end
	T.ok(by[2] and by[2].learned and by[2].crafts == 8, "recipe 2: 8 crafts (24 spare of 200, 3 a craft)")
	T.ok(by[3] and not by[3].learned and by[3].fee == 900, "recipe 3: a trainer's, with its fee")
	T.eq(by[4], nil, "a made material: never")
	T.eq(by[5], nil, "a pattern not learned: never")
	T.ok(list[1].points >= list[2].points, "most points first")
	for _, s in ipairs(list or {}) do T.eq(s.per, nil, "steer figures stay inside") end
	-- What every route still needs comes first: nothing spare, nothing offered.
	T.eq(X.Supplements(ctx, Step(110, 130), have, { [200] = 30 }), nil, "no spare loot: none")
	-- An easy step (its hardest material under 5 loots a unit): none.
	w.ns.RouteData.SteerWeight = function() return 1 end
	T.eq(X.Supplements(ctx, Step(110, 130), have, {}), nil, "an easy step: none")
end)

T.case("side crafts: a stock-only material on hand, each recipe once", function()
	local w = RW.World{ line = 197, skill = 110 }
	local X = w.ns.RouteExtras
	local ctx = Ctx(w)
	w.held[500] = 4
	local have = function(item) return w.held[item] or 0 end
	local steps = { Step(110, 113), Step(113, 130) }
	X.Sides(ctx, steps, have)
	local s = steps[1].side
	T.ok(s and s.spell == 6 and s.rare == 500, "recipe 6 beside the first step, on item 500")
	T.eq(s and s.crafts, 3, "crafts: the step's 3 orange points (4 held)")
	T.eq(steps[2].side, nil, "offered once")
	-- None held: none.
	w.held[500] = 0
	steps = { Step(110, 113) }
	X.Sides(ctx, steps, have)
	T.eq(steps[1].side, nil, "nothing held: none")
end)

T.case("only under Gather It Yourself, and the solve adds them to the plan", function()
	local w = RW.World{ line = 197, skill = 110 }
	local X = w.ns.RouteExtras
	w.held[500], w.held[200] = 4, 30
	local have = function(item) return w.held[item] or 0 end
	local plan = { steps = { Step(110, 113) } }
	X.Dress(Ctx(w, { gather = false }), plan, have, {})
	T.eq(plan.steps[1].side, nil, "buying: no side craft")
	T.eq(plan.steps[1].supplements, nil, "buying: no supplement")
	X.Dress(Ctx(w), plan, have, {})
	T.ok(plan.steps[1].side, "gathering: a side craft")
	T.ok(plan.steps[1].supplements, "gathering: supplements on the first step")
	-- The real solve hands its plan over (RoutePlan's Make), with every route's needs.
	local seen
	X.Dress = function(ctx, p, _, needs) seen = { ctx = ctx, plan = p, needs = needs } end
	w.settings.routeGather = true
	w.PriceAll(10)
	local solved = w.Route.Solve(197)
	T.ok(seen and seen.plan == solved, "Make passes the plan")
	T.ok(seen and seen.ctx.allow and seen.ctx.price, "with the solve's filter and prices")
	T.ok(seen and type(seen.needs) == "table", "and what the routes still need")
	seen = nil
	w.settings.routeGather = false
	w.Route.Solve(197)
	T.eq(seen, nil, "buying: not asked")
end)

T.case("while there: what a far trainer's town also has, and the gold to bring", function()
	local w = RW.World{ line = 197, skill = 150 }
	local X = w.ns.RouteExtras
	local spots = { [1] = { 1456, 40, 40 }, [2] = { 1456, 43, 42 }, [3] = { 1456, 44, 38 }, [4] = { 1456, 80, 80 }, [5] = { 1456, 41, 41 } }
	w.ns.Where.Npc = function(id)
		local s = spots[id]
		if s then return "Npc" .. id, { zone = "Thunder Bluff", mapID = s[1], x = s[2], y = s[3] } end
	end
	local map = 1411
	C_Map = { GetBestMapForUnit = function() return map end }
	local guide = { recipes = { [10] = { learn = 150 }, [11] = { learn = 150 }, [12] = { learn = 160 }, [13] = { learn = 140 },
		[14] = { learn = 150 }, [20] = { learn = 100 } } }
	local plan = { skill = 150, ranks = { { rank = { kind = "trainer", name = "Artisan", skill = 150, fee = 5000, npcs = { 2 } } } },
		steps = {
			{ spell = 10, from = 150, to = 160, learn = { how = "trainer", fee = 1000, npcs = { 1 } } },
			{ spell = 11, from = 160, to = 170, learn = { how = "trainer", fee = 2000, npcs = { 2 } } },   -- in town
			{ spell = 12, from = 170, to = 180, learn = { how = "trainer", fee = 3000, npcs = { 2 } } },   -- learn 160: not yet
			{ spell = 13, from = 180, to = 190, learn = { how = "vendor", fee = 4000, npcs = { 3 } } },    -- a pattern in town
			{ spell = 14, from = 190, to = 200, learn = { how = "trainer", fee = 7000, npcs = { 4 } } },   -- across the city
		} }
	local others = { { line = 164, plan = { skill = 100, steps = { { spell = 20, from = 100, to = 110,
		learn = { how = "trainer", fee = 300, npcs = { 5 } } } } }, guide = guide } }
	local trip = X.Trip(plan, plan.steps[1], guide, others, 60)
	T.ok(trip, "a far trainer: a trip")
	local train = {}
	for _, it in ipairs(trip and trip.train or {}) do train[#train + 1] = it.name or it.spell end
	T.eq(table.concat(train, ","), "Artisan,11", "the rank and the recipe trainable now in that town")
	T.ok(trip and #trip.buy == 1 and trip.buy[1].spell == 13, "the pattern sold in that town")
	T.ok(trip and #trip.others == 1 and trip.others[1].line == 164, "another profession's trainer there")
	T.eq(trip and trip.gold, 5000 + 2000 + 4000 + 300, "the gold to bring: every fee")
	-- Already on that map: no trip.
	map = 1456
	T.eq(X.Trip(plan, plan.steps[1], guide, others, 60), nil, "on the trainer's map: nothing")
	-- The names: three, then +n More.
	T.eq(X.Names({ { name = "A" }, { name = "B" }, { name = "C" }, { name = "D" }, { name = "E" } }), "A, B, C +2 More", "three, then +2 More")
	C_Map = nil
end)

T.case("made for Enchanting: the gear the current step makes for dust Enchanting still needs", function()
	local w = RW.World{ line = 197, skill = 110 }
	local X, R = w.ns.RouteExtras, w.ns.Route
	local guide = { recipes = { [1] = { makes = 7000 }, [2] = { makes = 7001 } } }
	w.ns.Calc.Disenchant = function(item)
		if item == 7000 then return { mats = { { itemID = 10940 } } } end
		return { mats = { { itemID = 11083 } } }
	end
	T.eq(X.DustFor(guide, 1, { [10940] = 27 })[1][2], 27, "Strange Dust x27 still owed")
	T.eq(X.DustFor(guide, 2, { [10940] = 27 }), nil, "another dust: nothing")
	T.eq(X.DustFor(guide, 1, nil), nil, "Plan for Enchanting off: nothing")
	R.KeptLines = function() return { 197 } end
	R.Kept = function() return { plan = { skill = 110, steps = { { spell = 1, from = 100, to = 120 } } }, ctx = { guide = guide } } end
	R.EnchantWants = function() return { [10940] = 27 } end
	T.eq(X.MadeForDust()[7000], true, "the current step's gear")
	R.EnchantWants = function() return nil end
	T.eq(next(X.MadeForDust()), nil, "nothing wanted: nothing")
end)

T.case("Cooking's fish: a recipe without fish beside a fish step; with fish left out, the fish recipe", function()
	local w = RW.World{ line = 185, skill = 100 }
	local X = w.ns.RouteExtras
	w.ns.RouteData.Gather = function(item) return item == 6289 and "fish" or nil end
	-- (A character with Fishing: without it nothing of fishing is said, test_routes_gates.lua.)
	w.ns.Route.FishingRank = function() return 100 end
	local guide = { recipes = {
		[1] = { learn = 90, yellow = 120, green = 130, grey = 140, reagents = { { 6289, 1 } }, src = "trainer" },   -- fish
		[2] = { learn = 80, yellow = 105, green = 115, grey = 125, reagents = { { 2672, 1 } }, src = "trainer" },   -- meat
		[3] = { learn = 90, yellow = 110, green = 120, grey = 130, reagents = { { 2673, 1 } }, src = "pattern" },   -- not learnable here
	} }
	local ctx = { line = 185, guide = guide, learned = { [1] = true }, skill = 100, fishing = true, gather = true,
		allow = function() return true end }
	local plan = { steps = { { spell = 1, from = 100, to = 120 }, { spell = 2, from = 120, to = 125 } } }
	X.Fish(ctx, plan)
	T.eq(plan.fishing, true, "the plan says fish are planned")
	T.eq(plan.steps[1].noFish, nil, "the next step's recipe is no stand-in")
	T.eq(plan.steps[2].withFish, nil, "fish planned: no fish row beside the meat step")
	plan = { steps = { { spell = 1, from = 100, to = 120 } } }
	X.Fish(ctx, plan)
	local nf = plan.steps[1].noFish
	T.ok(nf and nf.spell == 2 and not nf.learned, "the fish step: meat recipe 2 from the trainer")
	T.eq(nf and nf.upto, nil, "over the whole step (gray at 125)")
	ctx.fishing = false
	plan = { steps = { { spell = 2, from = 100, to = 120 } } }
	X.Fish(ctx, plan)
	T.ok(plan.steps[1].withFish and plan.steps[1].withFish.spell == 1, "fish left out: the fish recipe beside the step")
	ctx.line = 197
	plan = { steps = { { spell = 1, from = 100, to = 120 } } }
	X.Fish(ctx, plan)
	T.eq(plan.steps[1].noFish, nil, "Cooking only")
end)

T.case("route patterns sold in a zone: the vendors, a count once on entering", function()
	local w = RW.World{ line = 197, skill = 110 }
	local X, R, W = w.ns.RouteExtras, w.ns.Route, w.ns.Where
	local plan = { skill = 110, steps = {
		{ spell = 1, from = 110, to = 120, learn = { how = "vendor", npcs = { 5 }, item = 900 } },
		{ spell = 2, from = 120, to = 130, learn = { how = "rep", npcs = { 5, 6 }, item = 901 } },
		{ spell = 3, from = 130, to = 140, learn = { how = "trainer", npcs = { 5 } } },
		{ spell = 4, from = 140, to = 150, learn = { how = "vendor", npcs = { 7 }, item = 902 } },   -- another zone
		{ spell = 5, from = 150, to = 160, learn = { how = "vendor", npcs = { 5 }, item = 903 } },   -- held already
	} }
	R.KeptLines = function() return { 197 } end
	R.Kept = function() return { plan = plan, ctx = { guide = { recipes = {} } } } end
	W.NpcIn = function(id, zone) return zone == 1429 and (id == 5 or id == 6) end
	W.Npc = function(id) return "Npc" .. id, { mapID = 1429, x = 40, y = 60, zone = "Elwynn Forest" } end
	w.held[903] = 1
	local list = X.PatternsIn(1429)
	T.eq(#list, 2, "two vendors here")
	T.eq(list[1].name, "Npc5", "by name")
	T.eq(table.concat(list[1].spells, ","), "1,2", "Npc5: the vendor and reputation patterns, not the trainer's or the held one")
	T.eq(X.PatternCount(list), 2, "two patterns, each once")
	local said = {}
	w.ns.Print = function(m) said[#said + 1] = m end
	W.HereZone = function() return 1429 end
	T.eq(X.OnZone(), 2, "entering: counted")
	T.ok(said[1] and said[1]:find("2 route patterns sold in this zone", 1, true), "one chat line: " .. tostring(said[1]))
	X.OnZone()
	T.eq(#said, 1, "once per zone")
	W.HereZone = function() return 12 end
	X.OnZone()
	T.eq(#said, 1, "a zone with none: nothing said")
	w.settings.zoneVendors = false
	W.HereZone = function() return 1429 end
	T.eq(X.OnZone(), nil, "Route Pattern Vendors off: nothing")
	-- At the vendor: what its shelf sells of them (Shop's patterns question).
	local onShelf = X.PatternsOnShelf({ [900] = { index = 4, unit = 1500, stack = 1 }, [903] = { index = 5, unit = 10, stack = 1 },
		[950] = { index = 6, unit = 1, stack = 1 } })
	T.eq(#onShelf, 1, "the route's unheld pattern only (not the held one, not a stranger)")
	T.eq(onShelf[1].item, 900, "which")
	T.eq(onShelf[1].index, 4, "its shelf slot")
	T.eq(onShelf[1].price, 1500, "and price")
end)

return T.done()
