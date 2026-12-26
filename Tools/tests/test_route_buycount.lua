-- Buy mode's craft counts. The plan makes a part only with a step before that makes it (Make n More); any other
-- is bought, and bought parts give no skill points. The solver still lowered a step's crafts for the points of
-- making its parts first: Linen Belt 40-55 asked for 11 belts and 11 bolts to buy where 16 are needed, the
-- player stopped at 51, and the same route solved again said 16. Counts only: recipes and ranges stay.
-- FROM THE DATA: the real guides; prices are the test's own. Counts by hand: one over the chance of a point,
-- (gray - skill) / (gray - yellow) from yellow on, summed.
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
local TAILORING, ENGINEERING = 197, 202
local BELT, BOLT, LINEN, MAKER = 8776, 2996, 2589, 2963
local GEAR_STEP = 3978          -- the second case's step, 117-150
local CAPE = 2402

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
local function Ranges(steps)
	local out = {}
	for _, st in ipairs(steps or {}) do if st.spell then out[#out + 1] = st.spell .. ":" .. st.from .. "-" .. st.to end end
	return table.concat(out, " ")
end
local function ByHand(r, from, to)
	local n = 0
	for s = from, to - 1 do n = n + (s < r.yellow and 1 or (r.grey - r.yellow) / (r.grey - s)) end
	return math.ceil(n - 1e-9)
end
-- Log-uniform prices, 20 to 2000 copper, the same for a seed.
local function Seeded(w, seed)
	w.PriceAll(1000)
	local ids = {}
	for item in pairs(w.price) do ids[#ids + 1] = item end
	table.sort(ids)
	local x = seed * 7919 + 17
	for _, item in ipairs(ids) do
		x = (x * 16807) % 2147483647
		w.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647))
	end
end
-- Vendor goods at the vendor's price, the rest 300; Linen 40 and its bolt 88 (80 made).
local function Flat(w)
	for _, r in pairs(w.ns.Recipes) do
		for i = 1, #r[3], 2 do
			local v = w.Calc.Vendor(r[3][i])
			w.price[r[3][i]] = v and v > 0 and v or 300
		end
	end
	for item, copper in pairs({ [2592] = 10, [2997] = 33, [LINEN] = 40, [BOLT] = 88 }) do w.price[item] = copper end
end
-- o: line, skill, max, gather, prices, old (solved without opts.partsBought: the counts as they were); save: a
-- world's character. w.raw: the solver's own steps (the first answer), before a rank cuts them.
local function World(o, save)
	local w = RW.World{ side = "A", line = o.line, skill = o.skill, max = o.max or 75, level = 60, gatherData = o.gather }
	w.settings.routeGather = o.gather == true
	for spell in pairs(w.ns.AutomaticRecipes) do if w.ns.Recipes[spell][1] == o.line then w.Know(spell) end end
	o.prices(w)
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	local real = w.Solver.Plan
	w.Solver.Plan = function(guide, skill, learned, price, allow, prefer, held, opts)
		if o.old then opts.partsBought = nil end
		-- (The plain route, without other professions: Buy mode solves it only for Enchanting. Always here.)
		if o.plain then
			opts.plain = { allow = allow, price = price, touched = function() return true end, causes = function() return {} end }
		end
		local steps, cost = real(guide, skill, learned, price, allow, prefer, held, opts)
		w.raw = w.raw or { steps = steps, offer = steps.offer, plain = steps.plain, total = (steps.total(steps)) }
		return steps, cost
	end
	w.Route.Forget("test")
	return w, w.Route.Solve(o.line)
end
local function StepOf(plan, spell)
	for _, st in ipairs(plan.steps) do if st.spell == spell then return st end end
end

T.case("Linen Belt 40-55 on bought bolts: 16 belts, and as many bolts listed and queued", function()
	local o = { line = TAILORING, skill = 40, prices = Flat }
	local w, plan = World(o)
	local belt = plan.steps[1]
	T.eq(belt.spell .. " " .. belt.from .. "-" .. belt.to, BELT .. " 40-55", "the first step")
	T.eq(ByHand(w.RD.Build(TAILORING).recipes[BELT], 40, 55), 16, "by hand: 10, then 5.31")
	T.eq(belt.crafts, 16, "belts")
	T.eq(belt.all.need[BOLT], 16, "bolts to buy")
	T.eq(#plan.toMake, 0, "nothing Still to Make")
	T.eq(w.Guide.Play(w.RD.Build(TAILORING).recipes[BELT], 40, belt.crafts) >= 55, true, "they end at 55")
	w.Route.QueueStep(TAILORING)
	local list = w.Queue.List()
	T.eq(#list, 1, "one queue entry")
	T.eq(list[1].spell .. " x" .. list[1].count, BELT .. " x16", "the queue")
	T.eq(w.Queue.Needs()[BOLT], 16, "the shopping list's bolts")
	T.eq(w.Queue.Needs()[LINEN], nil, "no linen")
	local _, again = World(o, w.char)
	T.eq(again.steps[1].crafts, 16, "the route restored from its save: the same belts")
end)

T.case("Engineering from 40, a step on bought parts: the count by hand, fresh and restored", function()
	local o = { line = ENGINEERING, skill = 40, prices = function(w) Seeded(w, 2) end }
	local w, plan = World(o)
	local st = StepOf(plan, GEAR_STEP)
	T.eq(st and st.from .. "-" .. st.to, "117-150", "its range")
	local hand = ByHand(w.RD.Build(ENGINEERING).recipes[GEAR_STEP], 117, 150)
	T.eq(hand, 41, "by hand")
	T.eq(st and st.crafts, hand, "its crafts")
	local _, again = World(o, w.char)
	T.eq(Ranges(again.steps), Ranges(plan.steps), "the same route restored")
	T.eq((StepOf(again, GEAR_STEP) or {}).crafts, hand, "its crafts restored")
end)

T.case("control, Buy mode: bolts an earlier step makes are still made, Make n More as before", function()
	local o = { line = TAILORING, skill = 40, prices = function(w) Seeded(w, 3) end }
	local w, plan = World(o)
	local bolts, belt = plan.steps[1], plan.steps[2]
	T.eq(bolts.spell .. " " .. bolts.from .. "-" .. bolts.to .. " x" .. bolts.crafts, MAKER .. " 40-42 x6", "the bolts' step")
	T.eq(belt.spell .. " " .. belt.from .. "-" .. belt.to .. " x" .. belt.crafts, BELT .. " 42-50 x8", "the belts' step")
	T.eq(bolts.makeMore and bolts.makeMore.crafts, 2, "Make 2 More")
	T.eq(belt.all.need[BOLT], nil, "no bolt bought for the belts")
	w.Route.QueueStep(TAILORING)
	T.eq(w.Queue.Needs()[LINEN], 16, "linen for 8 bolts")
end)

T.case("control, Gather It Yourself: parts are made first there, the count stays lowered", function()
	local w, plan = World{ line = TAILORING, skill = 75, max = 150, gather = true, prices = function(w) w.PriceAll(1000) end }
	local st = plan.steps[1]
	T.eq(st.spell .. " " .. st.from .. "-" .. st.to, CAPE .. " 75-77", "the first step")
	T.eq(ByHand(w.RD.Build(TAILORING).recipes[CAPE], 75, 77), 2, "its range alone takes 2")
	T.eq(st.crafts, 1, "1, its bolts' points counted")
end)

T.case("sweep, Buy mode: only counts change; each step's, an offer's and the plain route's are their range's", function()
	local seen = { routes = 0, changed = 0, offers = 0, plain = 0 }
	local which = { route = "steps", offers = "offers", plain = "plain" }
	for _, line in ipairs({ 165, 197, 202, 164, 333 }) do
		for _, skill in ipairs({ 1, 40, 60 }) do
			for seed = 1, 3 do
				local o = { line = line, skill = skill, plain = true, prices = function(w)
					Seeded(w, seed)
					-- (Patterns at the Auction House for next to nothing: offers.)
					for _, r in pairs(w.RD.Build(line).recipes) do if r.pattern and r.src ~= "vendor" then w.price[r.pattern] = 1 end end
				end }
				local w, plan = World(o)
				o.old = true
				local was, before = World(o)
				local at = line .. " from " .. skill .. ", prices " .. seed
				T.eq(Ranges(plan.steps), Ranges(before.steps), at .. ": recipes and ranges")
				T.eq(w.raw.total, was.raw.total, at .. ": what the solver ranks by")
				T.eq(Ranges(w.raw.offer and w.raw.offer.steps), Ranges(was.raw.offer and was.raw.offer.steps), at .. ": the offer's")
				seen.routes = seen.routes + 1
				for i, st in ipairs(plan.steps) do if st.crafts ~= before.steps[i].crafts then seen.changed = seen.changed + 1 end end
				local lists = { steps = w.raw.steps, offers = w.raw.offer and w.raw.offer.steps, plain = w.raw.plain }
				for what, key in pairs(which) do
					local list = lists[key]
					if list and seen[key] then seen[key] = seen[key] + 1 end
					for _, st in ipairs(list or {}) do
						local r = st.spell and w.RD.Build(line).recipes[st.spell]
						if r then T.eq(st.crafts, w.Guide.Crafts(r, st.from, st.to), at .. ", " .. what .. ": " .. st.spell) end
					end
				end
			end
		end
	end
	SAY("SWEEP routes", seen.routes, "steps with another count", seen.changed, "offers", seen.offers, "plain", seen.plain)
	T.ok(seen.offers > 0 and seen.plain > 0, "offers and plain routes among them")
end)

return T.done()
