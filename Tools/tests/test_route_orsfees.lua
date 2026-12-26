-- PM (director decision 3, batch 20261220-165000): the "Or Craft" recipes beside a limited pattern are a stand-by, learned
-- only if the pattern can't be had. Their trainer fees are optional: taught at the same visit as before, shown apart ("Or
-- each "Or Craft" row, its fee with "Optional Training" under it), never in Total Training Cost, Total Purchase Cost or a
-- saving. One switch: RouteGuide.ORS_OPTIONAL (DDS-04's contract).
-- Required training is charged once on the page, as the ranking (RouteSolver Whole, feeOf) already charges it.
-- Fixtures: test_route_offer's Leatherworking 60, Gather It Yourself (3760 named beside a limited pattern; training 70350
-- before PM), DDS-07's Engineering 1 seed 2 (t3fee_sweep_b: after a skill-up of 5 a Switch "saves" 1291, made of the
-- 1350 "or" fees of 3955 and 3953), and test_route_offer's Leatherworking 1 kept at Moved(3) for Switch's outcome.
-- Expected: r-1 fails cases 1, 2, 3 and passes 4, 5; t4-pm passes all.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SKINNING, ENGINEERING = 165, 393, 202

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
-- (test_route_offer's World and Fixture.)
local FIX = { [4231] = 1, [783] = 100, [4289] = 50, [2318] = 1, [2320] = 1 }
local function Fixture(item) return FIX[item] or 1000 end
local function Spread(item) return 20 + (item * 7919) % 2000 end
local function Moved(by)
	return function(item) return math.floor(Spread(item) * (0.85 + 0.05 * ((item * (by * 31 + 7)) % 7))) end
end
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
local LW60 = { line = LEATHER, skill = 60, max = 75, rank = 75, gather = true, known = { 3761, 3816 }, price = Fixture }
-- (DDS-07's sweep world and prices, t3fee_sweep_b.)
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
local function Total(plan)
	local t = plan.total
	return (plan.mode == "gather" and t.toBuy or t.cost) + t.training + t.patterns
end
-- The "or" recipes a plan's steps name, trainer-taught and not learned: spell -> recipe.
local function Ors(w, plan, line)
	local guide = w.ns.RouteData.Build(line)
	local out = {}
	for _, st in ipairs(plan.steps) do
		for _, spell in ipairs(st.ors or {}) do
			local r = guide.recipes[spell]
			if r and r.src == "trainer" and not w.known[spell] then out[spell] = r end
		end
	end
	return out, guide
end
local function Page(w, line, card)
	PG.Doc(w.ns)
	w.ns.Tips = { LineName = function() return "Profession" end }
	w.ns.Calc.Money = function(c) return "<" .. math.floor((c or 0) + 0.5) .. ">" end
	PG.Load(w.ns, "RoutePage.lua")
	local d = PG.NewDoc()
	if card then w.ns.RoutePage.Card(d, line, {}) else w.ns.RoutePage.Draw(d, { redraw = function() end }, line) end
	return d
end
-- The recipes the plan needs whatever the patterns: its steps' own (TrainStops' first pass; "mandatory wins").
local function StepSpells(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do if st.spell then out[st.spell] = true end end
	return out
end
local function Amount(e) return e and tonumber(PG.Plain(e.right or ""):match("<(%-?%d+)>")) end

T.case("1 the or recipes taught at their visit, their fees optional; each required fee once in the training", function()
	local w, plan = World(LW60)
	local ors, guide = Ors(w, plan, LEATHER)
	T.ok(ors[3760] ~= nil, "3760 named beside a limited pattern")
	local taught, optional, optionalSum = {}, {}, 0
	for _, stop in ipairs(plan.visits) do
		local mandatory = 0
		for i, spell in ipairs(stop.spells) do
			T.eq(taught[spell], nil, spell .. ": taught at one visit only")
			taught[spell] = true
			local fee = stop.optional and stop.optional[spell]
			if fee then
				T.ok(ors[spell] ~= nil, spell .. ": only an or recipe is optional")
				T.eq(fee, guide.recipes[spell].fee or 0, spell .. ": its fee")
				optional[spell], optionalSum = true, optionalSum + fee
			elseif not stop.pattern then
				mandatory = mandatory + (stop.recipes[i].fee or 0)
			end
		end
		if not stop.pattern and not stop.fees then
			T.eq(stop.fee, mandatory, "visit at " .. stop.skill .. ": its fee is its required recipes' fees")
		end
		local own = 0
		for _, f in pairs(stop.optional or {}) do own = own + f end
		T.eq(stop.optionalFee or 0, own, "visit at " .. stop.skill .. ": optionalFee is its optional fees' sum")
	end
	-- (An or recipe that is also a step of the route is mandatory, TrainStops' first pass: its fee in the visit's, never
	-- optional (DDS-04: mandatory wins). Here 3780, Heavy Armor Kit (750 at the trainer, Sources.lua), named as an or row
	-- yet charged: r-1's 70350 less 69750 is 600, 3760's fee alone (Sources.lua).)
	local steps = StepSpells(plan)
	for spell in pairs(ors) do
		T.ok(taught[spell], spell .. ": the or recipe still taught at a visit")
		if steps[spell] then
			T.eq(optional[spell], nil, spell .. ": a step too, so mandatory: its fee not optional")
		else
			T.ok(optional[spell], spell .. ": its fee optional")
		end
	end
	SAY("LW60 training", plan.total.training, "optional", optionalSum)
	T.ok(optionalSum > 0, "or fees there: " .. optionalSum)
	T.eq(plan.total.training + optionalSum, 70350, "the training and the optional fees: r-1's 70350 in all")
end)

T.case("2 the page: each Or Craft row says its optional fee; Total Training Cost and the bottom line without it", function()
	local w, plan = World(LW60)
	local optional = {}
	for _, stop in ipairs(plan.visits) do for spell, fee in pairs(stop.optional or {}) do optional[spell] = fee end end
	-- (The first step with an or row whose fee is optional: the card as the player sees it on reaching that step, the
	-- same plan read at that step's start. Only the card's place moves; the visits and fees are the plan's.)
	local st, want
	for _, s2 in ipairs(plan.steps) do
		for _, spell in ipairs(s2.spell and s2.ors or {}) do
			if not st and (optional[spell] or 0) > 0 then st, want = s2, spell end
		end
	end
	T.ok(st ~= nil, "a step with an or row whose fee is optional")
	if st then
		local real = w.ns.Route.Get
		w.ns.Route.Get = function() return setmetatable({ skill = st.from }, { __index = plan }) end
		local ok, d = pcall(Page, w, LEATHER, true)
		w.ns.Route.Get = real
		T.ok(ok, "the card drawn: " .. tostring(not ok and d or ""))
		local rows = {}
		for _, e in ipairs(ok and d.items or {}) do
			if e.kind == "row" and PG.Plain(e.left or ""):find("^Or Craft: ") then
				rows[#rows + 1] = e
				SAY("CARD", PG.Plain(e.left), PG.Plain(e.right or ""), PG.Plain(e.sub or ""))
			end
		end
		local said = 0
		for _, e in ipairs(rows) do
			if Amount(e) == optional[want] and PG.Plain(e.sub or "") == "Optional Training" then said = said + 1 end
		end
		T.eq(said, 1, want .. "'s row: its fee " .. optional[want] .. ", Optional Training")
	end
	local d = Page(w, LEATHER)
	local training, bottom
	for _, e in ipairs(d.items) do
		if e.kind == "row" then
			local left = PG.Plain(e.left or "")
			if left:find("^Total Training Cost to ") then training = Amount(e) end
			if left:find("Purchase %a+ to ") then bottom = Amount(e) end
			T.ok(left ~= "Optional Training", "no optional row among the totals")
		end
	end
	T.eq(training, plan.total.training, "Total Training Cost is the plan's training")
	T.eq(bottom, Total(plan), "the bottom line: materials, training and patterns, no optional fee")
end)

T.case("3 Engineering 1 seed 2, a skill-up of 5: no Switch made of optional or fees", function()
	local w = RW.World{ line = ENGINEERING, skill = 1, max = 225, side = "A", level = 60 }
	w.settings.routeGather = false
	Seeded(w, 2)
	w.Route.Forget("test")
	local plan = w.Route.Solve(ENGINEERING)
	T.ok(plan and plan.steps, "a route")
	w.SetSkill(6)
	local p2 = w.Route.Solve(ENGINEERING)
	local alt = p2.others and p2.others.alt
	local function Opt(p)
		local s = 0
		for _, stop in ipairs(p and p.visits or {}) do s = s + (stop.optionalFee or 0) end
		return s
	end
	SAY("ENG", "better", tostring(p2.better and p2.better.saves), "shown total", Total(p2), "alt total",
		tostring(alt and alt.total and Total(alt)), "optional shown", Opt(p2), "optional alt", Opt(alt))
	T.eq(p2.better and p2.better.saves, nil, "no cheaper route (DDS-07: 1291 of 1350 or fees on r-1)")
	T.eq(p2.least and p2.least.saves, nil, "nor a lower bound")
end)

T.case("4 trainer visits as before: every recipe a step, part or or row needs, taught at a visit", function()
	local w, plan = World(LW60)
	local ors = Ors(w, plan, LEATHER)
	local taught = {}
	for _, stop in ipairs(plan.visits) do for _, spell in ipairs(stop.spells) do taught[spell] = stop.skill end end
	for _, st in ipairs(plan.steps) do
		if st.spell and st.learn and st.learn.how == "trainer" and not w.known[st.spell] then
			T.ok(taught[st.spell] ~= nil, st.spell .. ": the step's recipe taught")
		end
	end
	for spell in pairs(ors) do T.ok(taught[spell] ~= nil, spell .. ": the or recipe taught") end
	SAY("VISITS", #plan.visits)
end)

T.case("5 Switch: the page total falls by exactly the saving claimed", function()
	local o = { line = LEATHER, skill = 1, max = 75, price = Spread }
	local a = World(o)
	o.price = Moved(3)
	local w, plan = World(o, a.char)
	local claim = plan.better or plan.least
	T.ok(claim and claim.saves > 0, "a saving claimed: " .. tostring(claim and claim.saves))
	if claim then
		local before = Total(plan)
		w.Route.Switch(LEATHER)
		local after = w.Route.Solve(LEATHER)
		T.eq(before - Total(after), claim.saves, "the fall after Switch")
	end
end)
return T.done()
