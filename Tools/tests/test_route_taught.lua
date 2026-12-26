-- 06g, track 2: Gather It Yourself, a part whose maker the route still has to teach. The page (RoutePlan
-- Dress, MakePart) makes the part and charges its maker's materials; Guide.TrainStops teaches the maker at a
-- visit before the step (plan.visits). The queue (QueueParts -> PartsFor) skipped every maker not learned now,
-- so Queue.Needs and Shop listed the part where the page lists its materials: the 38 sweep differences.
-- Contract (DDS-01 ruling, 2026-12-21, in place of R1): the queue makes the parts the route plans. The makers the plan
-- teaches at a visit at or below the skill an entry starts from count as known for its parts, whether the entry's own
-- recipe is learned or not.
-- luacheck: read globals T ADDON_ROOT
-- luacheck: globals NS
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local COPPER_TUBE, COPPER_BOLTS, COPPER_BAR, FLUX, STOCK = 4361, 4359, 2840, 2880, 4399
local BOLTS, TUBE, BOOMSTICK = 3922, 3924, 3925

-- The reported Engineering 53 character, saved route Boomstick 53-75, Gather It Yourself; `known` its recipes.
-- THE COUNTS: a tube made for the step gives a point too (orange to 80), so 11 tubes to 64 and 11 Boomsticks to 75; 12 end
-- at 77, 10 at 73. A tube held or bought gives none: 22. (A bolt made below 60 gives part of a point.)
-- o.nopoints: tubes and bolts gray at 53, for a case the count isn't the point of. o.better: Route.BETTER_BY.
local function World(known, o)
	o = o or {}
	local w = RW.World{ line = 202, skill = o.skill or 53, max = 75, gatherData = true,
		professions = { { 202, o.skill or 53, 75 }, { 186, 100, 150 } }, known = known }
	if o.nopoints then w.ns.Recipes[TUBE][2], w.ns.Recipes[BOLTS][2] = { 50, 51, 52, 53 }, { 30, 45, 49, 53 } end
	if o.better then w.Route.BETTER_BY = o.better end
	w.held[COPPER_BAR], w.held[COPPER_BOLTS] = 52, 20
	for item, n in pairs(o.held or {}) do w.held[item] = n end
	w.PriceAll(5000)
	w.settings.routeGather = true
	if o.buy then w.ns.Can.SetPartBuy(o.buy, true) end
	if o.tweak then o.tweak(w.RD.Build(202), w.RD.Build(202).recipes[TUBE]) end
	w.char.route = { [202] = { committed = { g = { steps = o.steps or { { 53, 75, BOOMSTICK } }, skill = 53 } } } }
	w.Route.Forget("test")
	local plan = w.Route.Solve(202)
	return w, plan
end
local function Queued(w, spell, own)
	local n = 0
	for _, e in ipairs(w.Queue.List()) do if e.spell == spell and (own == nil or (e.route == nil) == own) then n = n + e.count end end
	return n
end
local function Before(w, a, b)
	local last, first
	for i, e in ipairs(w.Queue.List()) do
		if e.spell == a then last = i end
		if e.spell == b and not first then first = i end
	end
	return last ~= nil and first ~= nil and last < first
end
-- The sweep's rule (OLD tasks/08 probe_combosc, Agree): every material the page's steps need, parts the plan
-- makes left out, against Queue.Needs. Answers the list of differences, "item:page/queue".
local function Off(w, p)
	local need, made = {}, {}
	for _, e in ipairs(p.toMake or {}) do made[e.item] = true end
	for _, st in ipairs(p.steps) do
		for i, c in pairs(st.all and st.all.need or {}) do need[i] = (need[i] or 0) + c end
		for _, t in ipairs(st.tools or {}) do for _, m in ipairs(t.kind == "make" and t.mats or {}) do need[m[1]] = (need[m[1]] or 0) - m[2] end end
	end
	local q, off = w.Queue.Needs(), {}
	for i, c in pairs(need) do if not made[i] and c > 0 and (q[i] or 0) ~= c then off[#off + 1] = i .. ":" .. c .. "/" .. (q[i] or 0) end end
	for i, c in pairs(q) do if not need[i] then off[#off + 1] = i .. ":none/" .. c end end
	table.sort(off)
	return table.concat(off, " ")
end
-- The real Shop list of the queue: itemID -> count to buy.
local function Shop(w)
	local sq, ss = NS.Queue, NS.Store
	NS.Queue, NS.Store = w.ns.Queue, w.ns.Store
	local ok, list = pcall(NS.Shop.List, "queue")
	NS.Queue, NS.Store = sq, ss
	assert(ok, list)
	local out = {}
	for _, row in ipairs(list) do out[row.itemID] = row.buy end
	return out
end
local function TubeRow(plan)
	for _, e in ipairs(plan.toMake or {}) do if e.item == COPPER_TUBE then return e end end
end
local function Taught(plan, spell)
	for _, v in ipairs(plan.visits or {}) do for _, s in ipairs(v.spells) do if s == spell then return v end end end
end
local function Snapshot(w)
	local o = {}
	for _, e in ipairs(w.Queue.List()) do o[#o + 1] = e.spell .. "x" .. e.count .. (e.route and (e.route.part and "p" or "r") or "m") end
	return table.concat(o, " ")
end

T.case("the page teaches the tube maker before the step and makes the tubes (guidance kept)", function()
	local _, plan = World({ BOLTS })
	local taught = false
	for _, v in ipairs(plan.visits or {}) do for _, s in ipairs(v.spells) do if s == TUBE and v.before == 1 then taught = true end end end
	T.ok(taught, "a visit before step 1 teaches Copper Tube")
	local row
	for _, e in ipairs(plan.toMake or {}) do if e.item == COPPER_TUBE then row = e end end
	T.ok(row ~= nil and row.learn ~= nil and row.learn.how == "trainer", "Still to Make: Copper Tube, learned from a trainer")
	T.eq(row and row.count, 11, "11 tubes to make")
	T.ok(plan.steps[1].learn ~= nil, "the Boomstick step still says to learn it")
end)

T.case("step and tube maker both to learn: the tubes are queued before the step, page = queue", function()
	-- (9 bolts held: 2 to make, gray by then, after the tubes.)
	local w, plan = World({ BOLTS }, { held = { [COPPER_BOLTS] = 9 } })
	w.Route.QueueStep(202)
	T.eq(Queued(w, BOOMSTICK), 11, "11 Boomsticks")
	T.eq(Queued(w, TUBE), 11, "11 Copper Tubes, taught on the same trip")
	T.ok(Before(w, TUBE, BOOMSTICK), "tubes before Boomsticks")
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube to buy")
	T.eq(w.Queue.Needs()[COPPER_BAR], 24, "11 x 2 bars, 2 for the bolts")
	T.eq(w.Queue.Needs()[FLUX], 11, "11 Weak Flux")
	T.eq(w.Queue.Needs()[STOCK], 11, "11 Wooden Stock")
	T.eq(Off(w, plan), "", "page and queue need the same materials")
end)

T.case("queued twice, and then to skill: the same queue", function()
	local w = World({ BOLTS })
	w.Route.QueueStep(202)
	local once = Snapshot(w)
	w.Route.QueueStep(202)
	T.eq(Snapshot(w), once, "Queue This Step twice")
	w.Route.Queue(202, 75)
	T.eq(Snapshot(w), once, "then Queue to Skill 75")
	w.Route.Queue(202, 75)
	T.eq(Snapshot(w), once, "and again")
end)

T.case("Queue to Skill 60, then 75: parts of 4, then all", function()
	-- (4 tubes to 57, 4 Boomsticks to 61; 3 end at 59, as far from 60: the larger.)
	local w, plan = World({ BOLTS })
	w.Route.Queue(202, 60)
	T.eq(Queued(w, BOOMSTICK), 4, "4 Boomsticks")
	T.eq(Queued(w, TUBE), 4, "4 tubes")
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube to buy")
	w.Route.Queue(202, 75)
	T.eq(Queued(w, TUBE), 11, "11 tubes")
	T.eq(Off(w, plan), "", "page and queue agree")
end)

T.case("partial progress: skill 60, 8 crafts left, 8 tubes", function()
	-- (8 tubes to 68, 8 Boomsticks to 76; 7 end at 74, as far from 75: the larger.)
	local w = World({ BOLTS })
	w.SetSkill(60, 75)
	w.Route.QueueStep(202)
	T.eq(Queued(w, BOOMSTICK), 8, "8 Boomsticks left")
	T.eq(Queued(w, TUBE), 8, "8 tubes")
end)

T.case("manual and mixed: the player's 5 tubes stay 5 and count", function()
	local w = World({ BOLTS })
	w.Queue.Add(TUBE, 5)
	w.Route.QueueStep(202)
	w.Route.QueueStep(202)
	T.eq(Queued(w, TUBE, true), 5, "the player's entry as it was")
	T.eq(Queued(w, TUBE), 11, "11 in all, not 16")
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube to buy")
	w.Queue.Add(BOOMSTICK, 3)
	w.Route.QueueStep(202)
	T.eq(Queued(w, BOOMSTICK, true), 3, "a manual Boomstick entry kept")
	T.eq(Queued(w, TUBE, true), 5, "the player's tubes still 5")
end)

T.case("Buy Instead for Copper Tube: bought, never queued (page agrees)", function()
	local w, plan = World({ BOLTS }, { buy = COPPER_TUBE, held = { [COPPER_BOLTS] = 22 } })   -- (No bolt made: no point of its.)
	w.Route.QueueStep(202)
	T.eq(Queued(w, TUBE), 0, "not queued")
	T.eq(w.Queue.Needs()[COPPER_TUBE], 22, "22 to buy")
	T.eq(Off(w, plan), "", "page and queue agree")
end)

T.case("the step learned, the tube maker not: page, queue and Shop make the same 11 tubes", function()
	local w, plan = World({ BOLTS, BOOMSTICK })
	local row = TubeRow(plan)
	T.eq(plan.steps[1].spell .. " x" .. plan.steps[1].crafts, BOOMSTICK .. " x11", "page: 11 Boomsticks")
	T.eq(plan.steps[1].learn, nil, "(learned)")
	T.eq(row and row.count, 11, "page: 11 tubes to make")
	T.ok(row and row.learn and row.learn.how == "trainer" and Taught(plan, TUBE), "page: Copper Tube still to learn, at a visit")
	for _, press in ipairs({ "This Step", "This Step again", "to Skill 75" }) do
		if press == "to Skill 75" then w.Route.Queue(202, 75) else w.Route.QueueStep(202) end
		T.eq(Queued(w, BOOMSTICK) .. " " .. Queued(w, TUBE), "11 11", "Queue " .. press .. ": Boomsticks and tubes")
		T.ok(Before(w, TUBE, BOOMSTICK), "Queue " .. press .. ": tubes first")
	end
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube needed")
	T.eq(Shop(w)[COPPER_TUBE], nil, "Shop: no tube to buy")
	T.eq(Shop(w)[FLUX], 11, "Shop: their 11 Weak Flux")
	T.eq(Off(w, plan), "", "page and queue agree")
	-- The queue crafted in its order, Copper Tube learned when its turn comes: 11 tubes to 64, 11 Boomsticks to 75.
	local skill, tubes, bolts, crafted = 53, 0, 20, 0
	while w.Queue.List()[1] and crafted < 60 do
		local e = w.Queue.List()[1]
		local spell = e.spell
		if spell == TUBE and crafted == 0 then w.Know(TUBE) end
		crafted = crafted + 1
		w.Queue.Made(spell, e)
		if spell == TUBE then tubes = tubes + 1 else tubes, bolts = tubes - 1, bolts - 1 end
		if tubes < 0 then break end
		w.held[COPPER_TUBE], w.held[COPPER_BOLTS] = tubes, bolts
		w.ns.Store.version = w.ns.Store.version + 1
		skill = skill + 1       -- (Both orange to 80: a point a craft.)
		w.SetSkill(skill, 75)
		w.Fire("SKILL_LINES_CHANGED")
	end
	T.eq(crafted .. " crafts to " .. skill, "22 crafts to 75", "the end is reached")
	T.eq(tubes, 0, "every tube used")
end)

T.case("the step learned, the tube maker not, its parts' makers gray: 22 of each, made all the same", function()
	local w, plan = World({ BOLTS, BOOMSTICK }, { nopoints = true })
	T.eq(TubeRow(plan) and TubeRow(plan).count, 22, "page: 22 tubes to make")
	w.Route.QueueStep(202)
	T.eq(Queued(w, BOOMSTICK) .. " " .. Queued(w, TUBE), "22 22", "queue: Boomsticks and tubes")
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube needed")
end)

-- (Queued at 53, two points made elsewhere, the route solved again at 55: its visit is at 55, the entry still says 53.)
T.case("the maker taught at the skill now: an entry queued two points ago keeps its tubes", function()
	local w = World({ BOLTS, BOOMSTICK })
	w.Route.QueueStep(202)
	w.SetSkill(55, 75)
	w.Fire("SKILL_LINES_CHANGED")
	local plan = w.Route.Solve(202)
	T.eq(plan.steps[1].spell .. " x" .. plan.steps[1].crafts, BOOMSTICK .. " x10", "page: 10 tubes to 65, 10 Boomsticks to 75")
	local visit = Taught(plan, TUBE)
	T.eq(visit and visit.skill, 55, "(taught at 55)")
	w.Route.QueueStep(202)
	T.eq(Queued(w, BOOMSTICK) .. " " .. Queued(w, TUBE), "10 10", "queue: the same")
end)

-- (Every tube held at the solve, so no visit teaches Copper Tube for the step; then they are gone, the route not solved
-- again yet.) Nobody makes them, so they give no point.
T.case("held tubes gone, their maker taught by no visit, or Buy Instead: a craft a point, tubes to get", function()
	for _, buy in ipairs({ false, true }) do
		local what = buy and "Buy Instead" or "no visit"
		local w, plan = World({ BOLTS, BOOMSTICK }, { held = { [COPPER_TUBE] = 22, [COPPER_BOLTS] = 22 }, buy = buy and COPPER_TUBE or nil })
		T.eq(plan.steps[1].crafts, 22, what .. ": 22 Boomsticks from the tubes held")
		local visit = Taught(plan, TUBE)
		T.ok(visit == nil or visit.skill > 53, what .. ": (no visit teaches it for this step)")
		w.held[COPPER_TUBE] = 0
		w.ns.Store.version = w.ns.Store.version + 1
		T.eq(w.Route.Step(202).crafts, 22, what .. ": still 22, no point counted from tubes")
		w.Route.QueueStep(202)
		T.eq(Queued(w, BOOMSTICK) .. " " .. Queued(w, TUBE), "22 0", what .. ": queue the same, no tube made")
		T.eq(w.Queue.Needs()[COPPER_TUBE], 22, what .. ": 22 tubes to get")
	end
end)

T.case("learned since: the same tubes, now from the learned maker", function()
	local w = World({ BOLTS })
	w.Route.QueueStep(202)
	local before = Snapshot(w)
	w.Know(TUBE)
	w.Know(BOOMSTICK)
	w.Route.QueueStep(202)
	T.eq(Snapshot(w), before, "nothing doubled or dropped")
end)

T.case("a pending Switch: nothing is queued from the turned-down route", function()
	local w, plan = World({ BOLTS })
	plan.switched = true
	T.eq(w.Route.QueueStep(202), 0, "Queue This Step does nothing")
	T.eq(w.Route.Queue(202, 75), 0, "Queue to Skill does nothing")
	T.eq(Queued(w, TUBE), 0, "no tube")
end)

T.case("PartsFor: a taught maker counts only for a step that carries it", function()
	local ctx = { gather = true, guide = { recipes = {
		[1] = { reagents = { { 201, 7 } } },
		[3] = { makes = 201, yield = 5, reagents = { { 101, 1 } } },
	}, prep = { [201] = 3 }, bought = {} } }
	local P = RW.World{ line = 129, skill = 1, max = 300 }.Route.PartsFor
	local out = P(ctx, { { spell = 1 } }, { 1 }, {}, function() return 0 end, {})
	T.eq(#out[1], 0, "no taught set: none (as before)")
	out = P(ctx, { { spell = 1, taught = { [3] = true } } }, { 1 }, {}, function() return 0 end, {})
	T.eq(#out[1], 1, "taught: one part")
	T.eq(out[1][1] and out[1][1].crafts, 2, "2 crafts make 10")
end)
-- (1) A maker the plan never teaches (Guide.TrainStops skips "auto" and "specialization" makers).
T.case("never taught, an automatic maker (known with the profession, Calc's Knows): made on page, queue and Shop", function()
	local w, plan = World({ BOLTS }, { tweak = function(_, r) r.src = "auto" end })
	T.ok(Taught(plan, TUBE) == nil, "no visit teaches it")
	T.ok(Taught(plan, BOOMSTICK) ~= nil and plan.steps[1].learn ~= nil, "the Boomstick is still to learn, at a visit")
	T.eq(TubeRow(plan) and TubeRow(plan).count, 11, "page: 11 tubes to make")
	w.Route.QueueStep(202)
	T.eq(Queued(w, TUBE), 11, "queue: 11 tubes")
	T.ok(Before(w, TUBE, BOOMSTICK), "before the Boomsticks")
	T.eq(w.Queue.Needs()[COPPER_TUBE], nil, "no tube needed")
	T.eq(Shop(w)[COPPER_TUBE], nil, "Shop: no tube to buy")
	T.eq(Shop(w)[FLUX], 11, "Shop: their 11 Weak Flux")
	T.eq(Off(w, plan), "", "page and queue agree")
end)

T.case("never taught, a specialization maker not held: bought on page, queue and Shop", function()
	local w, plan = World({ BOLTS }, { held = { [COPPER_BOLTS] = 22 }, tweak = function(_, r) r.src = "specialization" end })
	T.ok(Taught(plan, TUBE) == nil, "no visit teaches it")
	T.ok(plan.steps[1].learn ~= nil, "the Boomstick still says to learn it")
	T.eq(TubeRow(plan), nil, "page: no tube to make")
	T.eq(plan.steps[1].all.need[COPPER_TUBE], 22, "page: 22 tubes needed")
	w.Route.QueueStep(202)
	T.eq(Queued(w, TUBE), 0, "queue: no tube")
	T.eq(w.Queue.Needs()[COPPER_TUBE], 22, "22 needed")
	T.eq(Shop(w)[COPPER_TUBE], 22, "Shop: 22 tubes to buy")
	T.eq(Off(w, plan), "", "page and queue agree")
end)

-- (2) A missing trainer. RouteData gives a recipe no trainer of your side as "trainer" only with NPCs
-- (RouteData.lua:295); without any source it isn't a step, so never a part's maker (prep, :368).
T.case("missing trainer, as RouteData builds it (no source, no maker): bought on page, queue and Shop", function()
	local w, plan = World({ BOLTS }, { held = { [COPPER_BOLTS] = 22 }, tweak = function(g, r) r.src, r.step, r.npcs, r.fee, r.fees = nil, nil, nil, nil, nil g.prep[COPPER_TUBE] = nil end })
	T.eq(TubeRow(plan), nil, "page: no tube to make")
	T.eq(plan.steps[1].all.need[COPPER_TUBE], 22, "page: 22 tubes needed")
	T.ok(plan.steps[1].learn ~= nil, "the Boomstick still says to learn it")
	w.Route.QueueStep(202)
	T.eq(Queued(w, TUBE), 0, "queue: no tube")
	T.eq(Shop(w)[COPPER_TUBE], 22, "Shop: 22 tubes to buy")
	T.eq(Off(w, plan), "", "page and queue agree")
end)

T.case("a trainer recipe that lists no trainer (a gap RouteData never builds): taught at the visit, made everywhere", function()
	local w, plan = World({ BOLTS }, { tweak = function(_, r) r.npcs, r.fees = nil, nil end })
	T.ok(Taught(plan, TUBE) ~= nil, "a visit still teaches it")
	local row = TubeRow(plan)
	T.ok(row ~= nil and row.learn ~= nil and row.learn.how == "trainer" and row.learn.npcs == nil, "page: learn at a trainer, none named")
	w.Route.QueueStep(202)
	T.eq(Queued(w, TUBE), 11, "queue: 11 tubes")
	T.eq(Shop(w)[COPPER_TUBE], nil, "Shop: no tube to buy")
	T.eq(Off(w, plan), "", "page and queue agree")
end)

-- (DDS-04's condition) A maker taught only after the step: only makers of visits at or below the skill an
-- entry starts from make its parts. Two saved Boomstick steps, 53-60 and 61-75, 10 tubes held; NEXT, a made-up recipe
-- with no material, between them (next to each other they are one step) and after them. The bags cover step 1's 7 (none
-- made: a craft a point), and step 3 makes the rest: 3 left, 6 tubes to 67, 9 Boomsticks to 76 (8 end at 74, as far from
-- 75: the larger). The real plan teaches the tube on the 53 visit (it rides the Boomstick's); with the tube's learn
-- skill above 53 the solver buys the tube instead (probe_late2), so no real plan here teaches it later. The kept plan's
-- visit is moved to 61, before step 3, by hand: a plan that did.
local function Late(manual)
	local NEXT = 9100000
	local w, plan = World({ BOLTS }, { held = { [COPPER_TUBE] = 10 }, better = 2,
		steps = { { 53, 60, BOOMSTICK }, { 60, 61, NEXT }, { 61, 75, BOOMSTICK }, { 75, 300, NEXT } },
		tweak = function(g)
			g.recipes[NEXT] = { learn = 1, yellow = 300, green = 300, grey = 300, ups = 1, src = "auto", step = true, reagents = {}, yield = 1 }
		end })
	local one, three = plan.steps[1], plan.steps[3] or {}
	T.eq(("%s %s-%s x%s, %s %s-%s x%s"):format(tostring(one.spell), tostring(one.from), tostring(one.to), tostring(one.crafts),
		tostring(three.spell), tostring(three.from), tostring(three.to), tostring(three.crafts)), "3925 53-60 x7, 3925 61-75 x9", "(the two steps)")
	local at53 = Taught(plan, TUBE)
	T.ok(at53 ~= nil and at53.skill == 53, "(the real plan teaches the tube at 53)")
	for k = #at53.spells, 1, -1 do if at53.spells[k] == TUBE then table.remove(at53.spells, k) end end
	table.insert(w.Route.Kept(202).plan.visits, { skill = 61, spells = { TUBE }, recipes = {}, fee = 0, before = 3 })
	if manual then w.Queue.Add(BOOMSTICK, manual) end
	w.Route.Queue(202, 75)
	return w, plan
end
local function PartsAt(w, from)
	local n = 0
	for _, e in ipairs(w.Queue.List()) do
		if e.spell == TUBE and e.route and e.route.part and e.route.from == from then n = n + e.count end
	end
	return n
end
T.case("a maker taught only after the step: made for the later step, page = queue = Shop", function()
	local w, plan = Late()
	local made = TubeRow(plan) and TubeRow(plan).count
	T.ok((made or 0) > 0 and ((plan.steps[1].all.make or {})[COPPER_TUBE] or 0) == 0, "page: tubes made for step 3 only")
	T.eq(made, 6, "page: 9 less the 3 step 1 leaves")
	T.eq(PartsAt(w, 53), 0, "queue: none for step 1, the bags' 7")
	T.eq(PartsAt(w, 61), made, "queue: step 3's, as the page")
	T.eq(Shop(w)[COPPER_TUBE], nil, "Shop: no tube to buy")
	T.eq(Off(w, plan), "", "page and queue agree")
end)
T.case("a maker taught only after the step: that step, short of the part, buys it; it isn't made early", function()
	-- (The player's own 5 Boomsticks ahead take 5 of the 10 tubes: step 1 (53) is 2 short. The maker comes at 61.)
	local w, plan = Late(5)
	T.eq(Queued(w, BOOMSTICK, true), 5, "the player's 5 as they were")
	T.eq(PartsAt(w, 53), 0, "no tube made for step 1: its maker is taught at 61")
	T.eq(PartsAt(w, 61), plan.steps[3].crafts, "step 3: one a craft, the bags spent")
	T.eq(Shop(w)[COPPER_TUBE], 2, "Shop: the 2 step 1 is short of, bought")
	T.ok(plan.steps[1].learn ~= nil, "the step's learn guidance stays")
end)

return T.done()
