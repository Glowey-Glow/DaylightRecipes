-- REC-GATHER-RETENTION: a saved Gather It Yourself route keeps its steps through a small price change, also
-- when its last step is one the character can't gather for yet (the solver's own gap filler, picked again by
-- every solve). Before the fix such a step switched off the 10% rule (Route.BETTER_BY) for the whole route:
-- RoutePlan's RouteCost answered nothing, and the new solve was taken with no comparison.
-- FROM THE DATA: the real Leatherworking guide. Prices are the test's own. Each world is restored from a copy of
-- a save its own Route.Solve made: nothing is written into a save, and no eligibility is changed.
-- CANNOT SHOW: the game's own SavedVariables, the page, or how often characters meet it.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")

local LINE, SKINNING = 165, 393
local GLOVES, KIT, BELT, CLOAK, FILLER = 3756, 3780, 4097, 9198, 1254974
local RAPTOR, SCALE = 4461, 15408          -- Raptor Hide (the belt's, 4 each), Heavy Scorpid Scale (the filler's)
local BASE, RAISED = 1000, 1050
local PRICE = { [4231] = 1, [783] = 100, [4289] = 50, [2318] = 1, [2320] = 1 }   -- all others: 1000
-- What the save plans and must go on planning: from, to, crafts. 19 belts take 76 Raptor Hides.
local WANT = { { KIT, 131, 147, 17 }, { BELT, 147, 165, 19 }, { CLOAK, 165, 175, 10 } }
local WANT_HIDES = 76

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
local function Find(steps, spell)
	for _, st in ipairs(steps) do if st.spell == spell then return st end end
end
-- One character in a world of its own, solved; what it shows as plain data (the mocks' globals are the last world's).
local function Play(rank, raptor, save)
	local w = RW.World{ line = LINE, skill = 60, max = 75, side = "A", level = 60, known = { 3761, 3816 }, gatherData = true,
		professions = { { LINE, 60, 75 }, { SKINNING, rank, rank } } }
	w.settings.routeGather = true
	for item, copper in pairs(PRICE) do w.price[item] = copper end
	w.price[RAPTOR] = raptor
	w.PriceAll(1000)
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	w.Route.Forget("test")
	local plan = w.Route.Solve(LINE)
	local out = { mode = plan.mode, steps = {}, saved = {}, hides = 0, queue = {}, rank = w.LiveRank(SKINNING),
		quote = w.Calc.PlanCost(RAPTOR, 1), answers = w.ns.Can.PartBuyCount() + w.ns.Can.BuyInsteadCount() }
	for _, st in ipairs(plan.steps) do
		if st.spell then
			out.steps[#out.steps + 1] = { spell = st.spell, from = st.from, to = st.to, crafts = st.crafts, locked = st.locked == true,
				needs = Copy(st.needs), refused = st.needs ~= nil or st.gapfill == true }
			out.hides = out.hides + (st.all.need[RAPTOR] or 0)
		end
	end
	out.save = Copy(w.char)
	local committed = w.char.route[LINE].committed
	for key in pairs(committed) do out.keys = (out.keys or "") .. key end
	for _, f in ipairs(committed.g.steps) do out.saved[#out.saved + 1] = { from = f[1], to = f[2], spell = f[3] } end
	w.Route.Queue(LINE, 300)
	for _, e in ipairs(w.Queue.List()) do out.queue[e.spell] = (out.queue[e.spell] or 0) + e.count end
	out.needs = w.Queue.Needs()[RAPTOR]
	return out
end

local function Run(rank)
	local r = { save = Play(rank, BASE) }
	r.same = Play(rank, BASE, r.save.save)
	r.dearer = Play(rank, RAISED, r.save.save)
	r.fresh = Play(rank, RAISED)      -- (the new solve by itself: what the kept route is weighed against)
	return r
end

local function Setup(name, r, rank, refused)
	T.case(name .. " setup: the character and its own save", function()
		T.eq(r.save.mode, "gather", "a Gather It Yourself plan")
		T.eq(r.save.keys, "g", "saved under the gather key only")
		T.eq(r.save.rank, rank, "Skinning")
		T.eq(r.save.answers, 0, "no Buy Instead answers")
		for _, want in ipairs(WANT) do
			local st = Find(r.save.steps, want[1])
			T.ok(st, "the save plans " .. want[1])
			T.eq(st.from, want[2], want[1] .. " from")
			T.eq(st.to, want[3], want[1] .. " to")
			T.eq(st.crafts, want[4], want[1] .. " crafts")
		end
		T.eq(r.save.hides, WANT_HIDES, "its Raptor Hides")
	end)
	T.case(name .. " setup: the lock and the price", function()
		for _, p in ipairs({ r.same, r.dearer }) do
			local st = p.steps[1]
			T.eq(st.spell, GLOVES, "the first step")
			T.eq(st.from .. "-" .. st.to, "60-79", "its range")
			T.ok(st.locked, "locked after the restore")
		end
		T.eq(r.same.quote, BASE, "the unchanged price")
		T.eq(r.dearer.quote, RAISED, "the raised price")
		-- (Without a save the dearer hide moves the kit's end: the price reaches the solve.)
		T.eq(Find(r.fresh.steps, KIT).to, 148, "a new solve at the raised price is another route")
	end)
	T.case(name .. " setup: the steps it can't do", function()
		for what, p in pairs({ saved = r.save, candidate = r.fresh }) do
			local n, last = 0, p.steps[#p.steps]
			for _, st in ipairs(p.steps) do if st.refused then n = n + 1 end end
			T.eq(n, refused and 1 or 0, what .. ": steps refused")
			if refused then
				T.eq(last.spell, FILLER, what .. ": the refused step")
				T.eq(last.from .. "-" .. last.to, "295-300", what .. ": its range")
				local why = last.needs.items[1]
				T.eq(why.item, SCALE, what .. ": what it lacks")
				T.eq(why.line, SKINNING, what .. ": the skill for it")
				T.eq(why.need, 265, what .. ": the rank for it")
				T.eq(why.why, "rank", what .. ": why")
			end
		end
	end)
end

local function Stable(name, p, save)
	T.case(name .. ": the steps shown stay", function()
		for _, want in ipairs(WANT) do
			local st = Find(p.steps, want[1])
			T.ok(st, want[1] .. " is shown")
			T.eq(("%d-%d x%d"):format(st.from, st.to, st.crafts), ("%d-%d x%d"):format(want[2], want[3], want[4]), want[1] .. " as saved")
		end
	end)
	T.case(name .. ": the route saved stays", function()
		for _, want in ipairs(WANT) do
			local st = Find(p.saved, want[1])
			T.ok(st, want[1] .. " is saved")
			T.eq(st.from .. "-" .. st.to, want[2] .. "-" .. want[3], want[1] .. " range saved")
		end
		T.eq(#p.saved, #save.saved, "as many steps saved")
	end)
	T.case(name .. ": the Raptor Hides to get stay", function()
		T.eq(p.hides, WANT_HIDES, "Raptor Hides in the plan")
	end)
	T.case(name .. ": the whole route's queue stays", function()
		for _, want in ipairs(WANT) do T.eq(p.queue[want[1]], want[4], want[1] .. " queued") end
		for spell, n in pairs(save.queue) do T.eq(p.queue[spell], n, spell .. " queued as from the save") end
		T.eq(p.needs, WANT_HIDES, "Raptor Hides the queue needs")
	end)
end

local low, high = Run(75), Run(300)
Setup("Skinning 75", low, 75, true)
Setup("Skinning 300", high, 300, false)
Stable("Skinning 75, restored at the same prices", low.same, low.save)
Stable("Skinning 75, Raptor Hide 5% dearer", low.dearer, low.save)
Stable("Skinning 300, restored at the same prices", high.same, high.save)
Stable("Skinning 300, Raptor Hide 5% dearer", high.dearer, high.save)

return T.done()
