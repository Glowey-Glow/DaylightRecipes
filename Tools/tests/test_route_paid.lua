-- What the solver charges for made parts when the plan pays for them (opts.partsPaid: RouteSolver.lua, Whole), on made-up
-- recipes orange throughout: a craft a point.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
-- A finished world can be collected: each world's CreateFrame wraps the one before it, and mocks.lua lists every frame in
-- ALL and EVENTS, so all worlds stayed in memory (over the runner's 1 GB). A world keeps its own frames in w.frames.
-- luacheck: globals CreateFrame ALL EVENTS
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
local INNER, MAKER, LATE, MID, OUTER, LAST = 9000201, 9000202, 9000203, 9000204, 9000205, 9000206
local SUB, PART, RAW, BIG = 9000301, 9000302, 9000303, 9000304
local function Rec(makes, ...)
	return { learn = 1, yellow = 300, green = 300, grey = 300, ups = 1, yield = 1, src = "trainer", step = true, npcs = {}, fee = 0,
		reagents = { ... }, makes = makes }
end
-- The route's sums for prices `p`; o: held, off (no partsPaid), how (item -> a price's source), change(recipes, guide).
local function Ask(p, o)
	o = o or {}
	local w = RW.World{ line = 202, skill = 1, max = 75 }
	local g = { recipes = { [INNER] = Rec(SUB, { RAW, 1 }), [MAKER] = Rec(PART, { SUB, 1 }), [LATE] = Rec(nil, { PART, 1 }),
		[MID] = Rec(nil, { SUB, 1 }), [OUTER] = Rec(BIG, { PART, 1 }, { SUB, 1 }), [LAST] = Rec(nil, { BIG, 1 }, { SUB, 1 }) },
		items = {}, prep = { [SUB] = INNER, [PART] = MAKER, [BIG] = OUTER }, craftOnly = {}, ranks = {}, npcs = {}, side = "A" }
	if o.change then o.change(g.recipes, g) end
	local steps = w.Solver.Plan(g, 1, {}, function(item) return p[item], o.how and o.how[item] end, function() return true end, {}, o.held or {},
		{ fillGaps = true, fees = true, partsPaid = not o.off or nil })
	return function(...)
		local list = {}
		for i, s in ipairs({ ... }) do list[i] = { spell = s[1], from = s[2], to = s[3] } end
		return steps.total(list)
	end, g
end
local function Near(got, want, what) T.ok(math.abs(got - want) < 0.01, ("%s: ranked %.2f, wanted %.2f"):format(what, got, want)) end

T.case("1: no earlier maker: the price; a maker's run after it changes nothing", function()
	local cost, bought = Ask({ [RAW] = 1, [SUB] = 30, [PART] = 400 })({ LATE, 1, 11 })
	Near(cost, 4000, "bought")
	T.eq(bought[PART], true, "said bought")
	Near((Ask({ [RAW] = 1, [SUB] = 30, [PART] = 400 })({ LATE, 1, 11 }, { MAKER, 11, 13 })), 4000 + 60, "maker later")
	Near((Ask({ [RAW] = 1, [SUB] = 30, [PART] = 400 }, { off = true })({ LATE, 1, 11 })), 300, "control: off, made, SUB bought inside (a craft counts Solver.CRAFT_PRICE)")
end)
T.case("1: no price: its materials, the part inside at its own price, or at its materials too", function()
	local cost, bought, guess = Ask({ [RAW] = 1, [SUB] = 30 })({ LATE, 1, 11 })
	Near(cost, 300, "SUB bought")
	T.ok(not bought[PART] and bought[SUB] and not guess, "PART not said bought, SUB is, no stand-in")
	cost, bought, guess = Ask({ [RAW] = 1 })({ LATE, 1, 11 })
	Near(cost, 10, "nothing priced but RAW")
	T.ok(next(bought) == nil and not guess, "nothing bought")
	cost, bought, guess = Ask({ [SUB] = nil })({ LATE, 1, 11 })   -- luacheck: ignore 311/bought
	Near(cost, 10 * 50000, "RAW's stand-in")
	T.eq(guess, true, "said a guess")
end)
T.case("1: a steer weight is never paid: made", function()
	local cost, bought = Ask({ [RAW] = 1, [SUB] = 3, [PART] = 2 }, { how = { [PART] = "collect", [SUB] = "collect" } })({ LATE, 1, 11 })
	Near(cost, 10, "made")
	T.eq(next(bought), nil, "none bought")
end)
T.case("1, 5: owned parts first, the rest at the price", function()
	Near((Ask({ [RAW] = 1, [SUB] = 30, [PART] = 400 }, { held = { [PART] = 4 } })({ LATE, 1, 11 })), 6 * 400, "4 owned")
	Near((Ask({ [RAW] = 1, [SUB] = 30, [PART] = 400 }, { held = { [SUB] = 9 } })({ MAKER, 1, 5 }, { LATE, 5, 15 })), 30, "5 of SUB owned and left over for 6 more")
end)
T.case("2: the cheaper of the two, the maker's fee once", function()
	local function fee(r) r[MAKER].fee = 70 end
	local p = { [RAW] = 1, [SUB] = 30, [PART] = 31 }
	local cost, bought = Ask(p, { change = fee })({ MAKER, 1, 3 }, { LATE, 3, 13 })
	Near(cost, 70 + 10 * 30, "made, one fee")
	T.ok(not bought[PART], "not bought")
	p[PART] = 29
	cost, bought = Ask(p, { change = fee })({ MAKER, 1, 3 }, { LATE, 3, 13 })
	Near(cost, 70 + 2 * 30 + 8 * 29, "bought")
	T.eq(bought[PART], true, "said so")
end)
T.case("3: leftovers lent to the extra parts are gone: the later step pays the price, not the making", function()
	local ask = Ask({ [RAW] = 1, [SUB] = 3000, [PART] = 5000 })
	-- 10 SUB, 4 used, 6 left: LATE's 6 extra take them, MID's 6 are bought. The same 6 units with MID first.
	Near((ask({ INNER, 1, 11 }, { MAKER, 11, 15 }, { LATE, 15, 25 }, { MID, 25, 31 })), 10 + 6 * 3000, "MID after")
	Near((ask({ INNER, 1, 11 }, { MAKER, 11, 15 }, { MID, 15, 21 }, { LATE, 21, 31 })), 10 + 6 * 3000, "MID before")
	-- Made again between: MID's 2 come from those, the 6 stay lent.
	Near((ask({ INNER, 1, 11 }, { MAKER, 11, 15 }, { LATE, 15, 25 }, { INNER, 25, 27 }, { MID, 27, 29 })), 12, "2 more made for MID")
	-- MID past what INNER made: Make n More counts its 4 past the 6, the 6 lent are bought.
	Near((ask({ INNER, 1, 11 }, { MAKER, 11, 15 }, { LATE, 15, 25 }, { MID, 25, 35 })), 10 + 6 * 3000 + 4 * 1, "4 more SUB")
end)
T.case("4: bought early, made by a later run, made for a later shortage: not in the set", function()
	local p = { [RAW] = 1, [SUB] = 30, [PART] = 400 }
	local cost, bought = Ask(p)({ LATE, 1, 6 }, { MAKER, 6, 8 }, { LATE, 8, 18 })
	Near(cost, 5 * 400 + 10 * 30, "each as paid")
	T.ok(not bought[PART], "PART not in it")
	T.eq(bought[SUB], true, "SUB in it")
	T.eq(select(2, Ask(p)({ LATE, 1, 6 }, { MAKER, 6, 8 }))[PART], true, "control: only bought")
end)

T.case("2, 4: shortages of one part are made or bought alike, as the plan reads the set", function()
	-- 6 made from the leftovers; the last one costs 3000 to make, 2500 to buy: the plan makes it.
	local cost, bought = Ask({ [RAW] = 1, [SUB] = 3000, [PART] = 2500 })({ INNER, 1, 11 }, { MAKER, 11, 15 }, { LATE, 15, 25 }, { MID, 25, 26 }, { LATE, 26, 27 })
	Near(cost, 10 + 3000 + 3000, "MID's and the last one's SUB")
	T.ok(not bought[PART], "PART made")
end)

-- What the plan makes of `list` with the set `buys`: RoutePlan's MakeMore, then Dress's count in Buy mode (all priced).
local function PlanCost(g, list, p, held, buys)
	local made, supply, have, maker, more = {}, {}, {}, {}, {}
	for _, s in ipairs(list) do if g.recipes[s[1]].makes then made[g.recipes[s[1]].makes] = true end end
	for k, v in pairs(held) do have[k] = v end
	local function Take(from, item, n)
		local t = math.min(from[item] or 0, n)
		from[item] = (from[item] or 0) - t
		return n - t
	end
	for i, s in ipairs(list) do
		local r, crafts = g.recipes[s[1]], s[3] - s[2]
		for _, pair in ipairs(r.reagents) do
			local item = pair[1]
			if made[item] and not buys[item] then
				local need = Take(have, item, Take(supply, item, pair[2] * crafts))
				if maker[item] then more[maker[item]] = (more[maker[item]] or 0) + need end
			end
		end
		if r.makes then supply[r.makes], maker[r.makes] = (supply[r.makes] or 0) + crafts, i end
	end
	supply, have = {}, {}
	for k, v in pairs(held) do have[k] = v end
	local cost = 0
	for i, s in ipairs(list) do
		local r, crafts = g.recipes[s[1]], s[3] - s[2] + (more[i] or 0)
		for _, pair in ipairs(r.reagents) do
			cost = cost + p[pair[1]] * Take(have, pair[1], Take(supply, pair[1], pair[2] * crafts))
		end
		if r.makes then supply[r.makes] = (supply[r.makes] or 0) + crafts end
	end
	return cost
end
local function Rand(seed) local x = seed * 7919 + 17 return function(n) x = (x * 16807) % 2147483647 return 1 + x % n end end
local ALL = { INNER, MAKER, LATE, MID, OUTER, LAST }
local function Random(off, each)
	for seed = 1, 60 do
		local R = Rand(seed)
		local p = { [RAW] = R(30), [SUB] = R(60), [PART] = R(120), [BIG] = R(240) }
		local held = {}
		for _, item in ipairs({ SUB, PART, BIG }) do if R(3) == 1 then held[item] = R(12) end end
		local ask, g = Ask(p, { held = held, off = off, change = function(r)
			r[OUTER].reagents[1][2], r[MAKER].reagents[1][2] = R(2), R(3)
		end })
		for _ = 1, 40 do
			local list, at, was = {}, 1, nil
			for _ = 1, 3 + R(7) do
				local id = ALL[R(#ALL)]
				if id ~= was then
					local n = R(12)
					list[#list + 1], at, was = { id, at, at + n }, at + n, id
				end
			end
			each(seed, g, list, p, held, ask(unpack(list)))
		end
	end
end
T.case("2400 random routes: ranked exactly as the plan with the set given would cost", function()
	local bad, n, mixed = 0, 0, 0
	Random(false, function(seed, g, list, p, held, cost, bought)
		n = n + 1
		local want = PlanCost(g, list, p, held, bought)
		if next(bought) then mixed = mixed + 1 end
		if math.abs(cost - want) > 0.01 then
			bad = bad + 1
			if bad <= 5 then
				local t = {}
				for _, s in ipairs(list) do t[#t + 1] = (s[1] - 9000200) .. ":" .. s[3] - s[2] end
				SAY("seed", seed, table.concat(t, " "), "ranked", cost, "plan", want)
			end
		end
	end)
	SAY("routes", n, "with a bought part", mixed, "apart", bad)
	T.eq(bad, 0, "routes ranked apart from the plan")
end)
-- (The two numbers: what these routes summed to before partsPaid was added, the same on final-2: reports/06w.md, 15-h1.md.)
T.case("control: off, the sums as they were before partsPaid", function()
	local sum, sets = 0, 0
	Random(true, function(seed, _, _, _, _, cost, bought)
		sum = (sum * 31 + cost * 1000) % 2147483647
		for item in pairs(bought) do sets = (sets + item * seed) % 2147483647 end
	end)
	SAY("OFF", ("%.6f"):format(sum), sets)
	T.ok(sum > 0, "summed")
	T.ok(math.abs(sum - 885938604) < 1e-6, ("the sums' checksum: %.6f, wanted 885938604"):format(sum))
	T.eq(sets, 421630566, "the bought sets' checksum")
end)
return T.done()
