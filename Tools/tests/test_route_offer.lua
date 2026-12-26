-- Cheaper Route Saves says what Switch gives. A route restored from its save was weighed against the new solve
-- by unlike counts: the recipes named beside a limited pattern's (their trainer fee in the shown route's
-- training only), and the crafts (a save has ranges only, the new solve can count a first part's points too).
-- So the same steps at the same prices "saved" 600 copper, Switch changed nothing, and it was offered again.
-- FROM THE DATA: the real guides; prices are the test's own. CANNOT SHOW: the game's own SavedVariables.
-- luacheck: read globals T ADDON_ROOT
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
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, AID, SMITH, SKINNING = 165, 129, 164, 393

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
local function Steps(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do if st.spell then out[#out + 1] = st.spell .. ":" .. st.from .. "-" .. st.to end end
	return table.concat(out, " ")
end
local function InAll(plan) return plan.total.cost + plan.total.training + plan.total.patterns end

-- o: line, skill, max, rank (Skinning), gather, known, price (item -> copper); save: another world's character.
local function World(o, save)
	local w = RW.World{ line = o.line, skill = o.skill, max = o.max, side = "A", level = 60, known = o.known, gatherData = o.gather,
		professions = { { o.line, o.skill, o.max }, { SKINNING, o.rank or 300, o.rank or 300 } } }
	w.settings.routeGather = o.gather == true
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == o.line then
			for i = 1, #data[3], 2 do w.price[data[3][i]] = o.price(data[3][i]) end
		end
	end
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	w.Route.Forget("test")
	return w, w.Route.Solve(o.line)
end
local function Page(w, line)
	PG.Doc(w.ns)
	w.ns.Tips = { LineName = function() return "Profession" end }
	PG.Load(w.ns, "RoutePage.lua")
	local d = PG.NewDoc()
	w.ns.RoutePage.Draw(d, { redraw = function() end }, line)
	return d
end

-- The retention fixture's prices.
local FIX = { [4231] = 1, [783] = 100, [4289] = 50, [2318] = 1, [2320] = 1 }
local function Fixture(item) return FIX[item] or 1000 end
-- A spread of prices, 20 to 2019 copper by item; Moved: each 85% to 115% of it.
local function Spread(item) return 20 + (item * 7919) % 2000 end
local function Moved(by)
	return function(item) return math.floor(Spread(item) * (0.85 + 0.05 * ((item * (by * 31 + 7)) % 7))) end
end

local function Unchanged(name, o)
	T.case(name .. ", restored at the same prices: no saving offered, nothing to switch to", function()
		local a, first = World(o)
		local w, plan = World(o, a.char)
		T.eq(Steps(plan), Steps(first), "the steps saved")
		T.eq(plan.better, nil, "no cheaper route (" .. tostring(plan.better and plan.better.saves) .. " copper said)")
		local d = Page(w, o.line)
		T.ok(d:Has("Total Training Cost to 300"), "the page's totals are drawn")
		T.ok(not d:Has("Cheaper Route Saves"), "the page offers none")
		T.eq(d:Button("Switch"), nil, "no Switch button")
	end)
end
for _, rank in ipairs({ 75, 300 }) do
	Unchanged("Leatherworking 60, Gather It Yourself, Skinning " .. rank,
		{ line = LEATHER, skill = 60, max = 75, rank = rank, gather = true, known = { 3761, 3816 }, price = Fixture })
end
Unchanged("Leatherworking 1, buying", { line = LEATHER, skill = 1, max = 75, price = Spread })
-- (Its pattern's other recipes cost no more to learn: here the counts alone made the saving.)
Unchanged("First Aid 60, buying: a first part's points counted", { line = AID, skill = 60, max = 75, price = Spread })

T.case("the shown route still counts the recipes named beside a limited pattern", function()
	local o = { line = LEATHER, skill = 60, max = 75, rank = 75, gather = true, known = { 3761, 3816 }, price = Fixture }
	local _, plan = World(o)
	local named
	for _, st in ipairs(plan.steps) do for _, spell in ipairs(st.ors or {}) do if spell == 3760 then named = true end end end
	T.ok(named, "3760 named beside Hillman's Cloak's pattern or another")
	-- (PM, director decision 3: the "or" recipes' fees are optional, out of the training: 70350 before, 600 of them "or"
	-- fees (measured with them out, 06l logs/06l-all-a3 of batch 112538: 69750).)
	T.eq(plan.total.training, 69750, "Total Training Cost, the or fees apart")
end)

-- Real savings: offered, and Switch gives exactly what was said.
local function Real(name, o, by, least)
	T.case(name .. ": a real saving is offered, and Switch gives it", function()
		local a, first = World(o)
		local p = Copy(o)
		p.price = Moved(by)
		local w, plan = World(p, a.char)
		T.eq(Steps(plan), Steps(first), "the saved route is kept")
		local saves = plan.better and plan.better.saves or 0
		T.ok(saves >= least, "the saving offered (" .. saves .. ")")
		local d = Page(w, o.line)
		T.ok(d:Has("Cheaper Route Saves"), "said on the page")
		d:Click("Switch")
		local after = w.Route.Solve(o.line)
		T.ok(Steps(after) ~= Steps(plan), "Switch changes the route")
		T.eq(InAll(plan) - InAll(after), saves, "by what was said")
		T.eq(after.better, nil, "and nothing is left to offer")
	end)
end
Real("Leatherworking 1, buying", { line = LEATHER, skill = 1, max = 75, price = Spread }, 1, 1000)
Real("Blacksmithing 1, buying", { line = SMITH, skill = 1, max = 75, price = Spread }, 1, 1000)
Real("First Aid 60, buying", { line = AID, skill = 60, max = 75, price = Spread }, 2, 1000)

-- (The same recipes in the same order, only their ranges moved: a saving too.)
local function Order(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do if st.spell and st.spell ~= out[#out] then out[#out + 1] = st.spell end end
	return table.concat(out, " ")
end
for name, c in pairs({ ["First Aid"] = { AID, 3 }, ["Blacksmithing"] = { SMITH, 6 } }) do
	T.case(name .. ", the same recipes over other ranges: the saving is offered, and Switch gives it", function()
		local o = { line = c[1], skill = 1, max = 75, price = Spread }
		local a = World(o)
		o.price = Moved(c[2])
		local w, plan = World(o, a.char)
		local saves = plan.better and plan.better.saves or 0
		T.ok(saves > 0, "offered (" .. saves .. ")")
		w.Route.Switch(c[1])
		local after = w.Route.Solve(c[1])
		T.eq(Order(after), Order(plan), "the same recipes")
		T.ok(Steps(after) ~= Steps(plan), "over other ranges")
		T.eq(InAll(plan) - InAll(after), saves, "by what was said")
	end)
end

-- GATHER IT YOURSELF: the page's Total Purchase Cost is what is still bought there, training and patterns, and
-- both "Saves" rows are said by it (they were by every material's price, gathered ones too: "saves 867" for a
-- route whose total was 153 more). What is still bought follows the bags, and so does the amount.
local TAILORING = 197
local function Bottom(w, line)
	w.ns.Calc.Money = function(c) return "<" .. math.floor((c or 0) + 0.5) .. ">" end
	local d = Page(w, line)
	for _, e in ipairs(d.items) do
		if e.kind == "row" and (e.left or ""):find("^Total Purchase %a+ to ") then return tonumber((e.right or ""):match("<(%-?%d+)>")), d end
	end
end
-- The plan as the page gets it after the bags change, its solve (if any) done.
local function Read(w, line)
	w.ns.Store.version = w.ns.Store.version + 1
	w.Route.Get(line)
	w.Updates(100000)
	return w.Route.Get(line)
end
-- What the page's total falls by with Switch pressed.
local function Falls(w, line)
	local was, d = Bottom(w, line)
	local shown = d:Has("Cheaper Route Saves")
	T.eq(d:Button("Switch") ~= nil, shown, "the button with the row")
	w.Route.Switch(line)
	w.Route.Solve(line)
	return was - Bottom(w, line), shown
end
local function Kept(line, gather, by)
	local o = { line = line, skill = 60, max = 75, gather = gather, price = Spread }
	local a = World(o)
	o.price = Moved(by)
	return World(o, a.char)
end

T.case("Gather It Yourself, Tailoring 60: a real saving is the fall in the page's total", function()
	local w, plan = Kept(TAILORING, true, 1)
	T.eq(plan.better and plan.better.saves, 11100, "what is said")
	local falls, shown = Falls(w, TAILORING)
	T.ok(shown, "on the page")
	T.eq(falls, 11100, "what the page's total falls by")
	T.eq(w.Route.Solve(TAILORING).better, nil, "nothing left to offer")
end)
T.case("Gather It Yourself, Tailoring 60: a route whose total is 153 more is not offered", function()
	local w, plan = Kept(TAILORING, true, 4)
	T.eq(plan.better, nil, "no offer (" .. tostring(plan.better and plan.better.saves) .. " said)")
	local falls, shown = Falls(w, TAILORING)
	T.eq(shown, false, "none on the page")
	T.eq(falls, -153, "the other route's total")
end)
T.case("Gather It Yourself, the bags change: the amount follows, without a solve", function()
	local _, first = Kept(TAILORING, true, 1)
	local items, seen = {}, {}
	for _, st in ipairs(first.steps) do
		for item in pairs(st.all and st.all.need or {}) do if not seen[item] then seen[item] = true items[#items + 1] = item end end
	end
	table.sort(items)
	local gone, kept = 0, 0
	for _, item in ipairs(items) do
		local w, plan = Kept(TAILORING, true, 1)
		w.held[item] = 400
		local now = Read(w, TAILORING)
		if now == plan then kept = kept + 1 end
		local said = now.better and now.better.saves or 0
		if said == 0 then gone = gone + 1 end
		T.eq(said, math.max(0, (Falls(w, TAILORING))), "400 of " .. item .. " in the bags")
	end
	T.ok(kept > 0 and gone > 0, kept .. " plans only dressed again, " .. gone .. " offers gone")
	-- (And back: the material used up elsewhere.)
	local w = Kept(TAILORING, true, 1)
	w.held[2321] = 400
	T.eq(Read(w, TAILORING).better, nil, "thread in the bags: nothing saved")
	w.held[2321] = nil
	local back = Read(w, TAILORING).better
	T.eq(back and back.saves, 11100, "the thread gone: the saving again")
end)
T.case("Gather It Yourself, a price missing or old in the route: no offer, for a gathered material too", function()
	local _, first = Kept(TAILORING, true, 1)
	local gathered, bought = {}, {}
	for _, st in ipairs(first.steps) do
		for item, n in pairs(st.all and st.all.need or {}) do
			if (st.all.gather[item] or 0) >= n then gathered[item] = true else bought[item] = true end
		end
	end
	for name, items in pairs({ gathered = gathered, bought = bought }) do
		local seen = 0
		for item in pairs(items) do
			for _, old in ipairs({ false, true }) do
				local w, plan = Kept(TAILORING, true, 1)
				T.ok(plan.better, "offered with every price")
				if old then w.grade[item] = "old" else w.price[item] = nil end
				w.Route.Forget("test")
				local now = w.Route.Solve(TAILORING)
				-- (Without its price the new solve can leave a bought one out: nothing is missing then.)
				if now.total.unpriced + now.total.old > 0 then
					seen = seen + 1
					T.eq(now.better, nil, name .. " " .. item .. (old and ", old price" or ", no price"))
				end
			end
		end
		T.ok(seen > 0, name .. ": seen with a price missing")
	end
end)
-- (By hand: the kept route's step 5 makes 7 Heavy Leather, 125-130, that its kits, 142-160, use: 7 x 1119 = 7833 never
-- paid. Counted as bought too, as before 2026-12-20, the amount was 11906; 11906 - 7833 = 4073, what Switch gives.)
T.case("control, buying: the amount stays the fall in every material's price, whatever is owned", function()
	local w, plan = Kept(LEATHER, false, 1)
	T.eq(plan.better and plan.better.saves, 4073, "what is said")
	w.held[2320] = 400          -- (Coarse Thread: a bought material of both routes)
	local now = Read(w, LEATHER)
	T.ok(now.total.toBuy < now.total.cost, "some of it owned")
	T.eq(now.better and now.better.saves, 4073, "the same")
	T.eq((Falls(w, LEATHER)), 4073, "what the page's total falls by")
end)

-- AUCTION HOUSE PATTERNS SAVE: against the offered route itself, kept by a character who has the patterns, at
-- the same prices. A limited recipe the offer buys needs no other beside it; the route's other limited ones do.
local function Offered(o, save, known)
	local w = RW.World{ line = o.line, skill = o.skill, max = o.max, side = o.side, level = 60, known = known }
	o.prices(w, w.RD.Build(o.line))
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	w.Route.BETTER_BY = save and 10 or o.least or w.Route.BETTER_BY       -- (10: the route in the save stays)
	local offer
	local real = w.Solver.Plan
	w.Solver.Plan = function(...)
		local steps, cost = real(...)
		offer = steps.offer
		return steps, cost
	end
	w.Route.Forget("test")
	return w, w.Route.Solve(o.line), offer
end
-- (A rank's cap cuts a step in two: joined again.)
local function Joined(plan)
	local out, last = {}, nil
	for _, st in ipairs(plan.steps) do
		if st.spell then
			if last and last.spell == st.spell and last.to == st.from then last.to = st.to else
				last = { spell = st.spell, from = st.from, to = st.to }
				out[#out + 1] = last
			end
		end
	end
	return Steps({ steps = out })
end
local function PatternsSave(o)
	local w, plan, offer = Offered(o)
	T.ok(plan.offer, "offered")
	local save = Copy(w.char)
	local steps = {}
	for _, st in ipairs(offer.steps) do if st.spell then steps[#steps + 1] = { st.from, st.to, st.spell } end end
	save.route[o.line].committed.b.steps = steps
	local _, kept = Offered(o, save, plan.offer.spells)
	T.eq(Joined(kept), Joined(offer), "the offered route kept")
	T.eq(plan.offer.saves, InAll(plan) - InAll(kept) - plan.offer.price, "what it saves, after the patterns' price")
	local beside = {}
	for _, st in ipairs(offer.steps) do for _, id in ipairs(st.ors or {}) do beside[id] = st.spell end end
	return plan, kept, beside
end
T.case("patterns: no fee for a recipe beside one whose pattern is bought (9146)", function()
	local plan, _, beside = PatternsSave{ line = LEATHER, skill = 1, max = 300, side = "H", prices = function(w, g)
		setmetatable(w.price, { __index = function(_, item) return type(item) == "number" and Spread(item) or nil end })
		for _, pair in ipairs(g.recipes[9146].reagents) do w.price[pair[1]] = 1 end
		w.price[g.recipes[9146].pattern] = 10
	end }
	-- (PM: 248595 before; the shown route's "or" fees, 10000 more than the offer's, out of both totals: 238595, measured
	-- with them out, 06l logs/06l-all-a3 of batch 112538.)
	T.eq(plan.offer.saves, 238595, "the amount (7135's fee required; 10647's or fee, 10000, optional and out)")
	T.eq(next(beside), nil, "none named")
end)
-- Log-uniform prices, 20 to 2000 copper, the same for a seed; limited vendor recipes' materials at a third, so some
-- are in the route. Patterns next to nothing, or only `one`'s (its materials too), the rest too dear to offer.
local function Seeded(seed, one)
	return function(w, g)
		w.PriceAll(1000)
		local ids, x = {}, seed * 7919 + 17
		for item in pairs(w.price) do ids[#ids + 1] = item end
		table.sort(ids)
		for _, item in ipairs(ids) do
			x = (x * 16807) % 2147483647
			w.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647))
		end
		for id, r in pairs(g.recipes) do
			if r.pattern and r.src ~= "vendor" then w.price[r.pattern] = not one and 1 + id % 50 or id == one and 10 or 1e7 end
			if r.limited and r.src == "vendor" then
				for _, pair in ipairs(r.reagents) do
					if not (g.items[pair[1]] and g.items[pair[1]].unlimited) then w.price[pair[1]] = math.ceil(w.price[pair[1]] / 3) end
				end
			end
		end
		for _, pair in ipairs(one and g.recipes[one].reagents or {}) do w.price[pair[1]] = 1 end
	end
end
local function Taught(plan, spell)
	for _, stop in ipairs(plan.visits) do for _, id in ipairs(stop.spells) do if id == spell then return true end end end
	return false
end
T.case("patterns: beside another limited step, one the offer buys needs no trainer (18411 beside 3857)", function()
	local plan, kept, beside = PatternsSave{ line = TAILORING, skill = 100, max = 150, side = "A", prices = Seeded(1) }
	T.eq(plan.offer.saves, 520475, "the amount (800 less with 3813's fee)")
	T.eq(beside[18411], 3857, "named: its pattern is bought")
	T.eq(Taught(kept, 3813), false, "3813 is not")
end)
T.case("patterns: the fee of one beside another limited step still counts (3756 beside 7953)", function()
	-- (A small saving: any is an offer here.)
	local plan, kept, beside = PatternsSave{ line = LEATHER, skill = 60, max = 150, side = "H", least = 0, prices = Seeded(4, 9146) }
	T.eq(plan.offer.saves, 513, "the amount (150 more without the fee)")
	T.eq(beside[3756], 7953, "named")
	T.eq(Taught(kept, 3756), true, "taught at its visit, its fee optional (PM)")
end)

return T.done()
