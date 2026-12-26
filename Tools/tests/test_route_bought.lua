-- The kept plan is dressed, compared and queued with its own bought parts. They are kept on the guide, one table
-- for all solves of a profession: a solve under way, or dropped in its last slices (the mode switched and back
-- while another profession's page was asked for), left its own there, and the next bag read showed Tailoring
-- 1-300 at 2290694 where it costs 1087691, with a "Cheaper Route Saves" of 1200492 that wasn't there.
-- FROM THE DATA: the real guides; prices are the test's own (a save made at the first ones, then they moved).
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local TAILORING, LEATHER = 197, 165
local SMITH, MINING, COOKING = 164, 186, 185
local PART, STEP = 9920, 10013     -- Solid Grinding Stone, a part, and the Blacksmithing step that needs 36 of it
-- What the plan costs (Buy) or still has to buy (Gather It Yourself), bags empty.
local RIGHT = { buy = 1087691, gather = 634735 }

-- Any value as text, in a fixed order; a plan without what no reader is shown (bought) or the clock sets.
local SKIP = { solvedAt = true, stale = true, bought = true }
local function Text(v, seen)
	if type(v) ~= "table" then return tostring(v) end
	seen = seen or {}
	if seen[v] then return "<again>" end
	seen[v] = true
	local keys, out = {}, {}
	for k in pairs(v) do if not SKIP[k] then keys[#keys + 1] = k end end
	table.sort(keys, function(a, b)
		if type(a) ~= type(b) then return type(a) == "number" end
		return a < b
	end)
	for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. Text(v[k], seen) end
	seen[v] = nil
	return "{" .. table.concat(out, ",") .. "}"
end
local function Set(list)
	local out = {}
	for item, on in pairs(list or {}) do if on then out[#out + 1] = item end end
	table.sort(out)
	return table.concat(out, " ")
end

local function Price(w, moved)
	for item in pairs(w.price) do w.price[item] = nil end
	for _, r in pairs(w.ns.Recipes) do
		for i = 1, #r[3], 2 do
			local item = r[3][i]
			local base = 20 + (item * 7919) % 2000
			w.price[item] = moved and math.floor(base * (0.85 + 0.05 * ((item * 38) % 7))) or base
		end
	end
end
-- Tailoring and Leatherworking at 1 of 300, Tailoring's route kept; a frame is one slice. w.guide: Tailoring's.
-- smith: Blacksmithing and Cooking in their place, its parts' recipes learned once its route is kept (only parts
-- the character can make are queued), prices unmoved.
local function World(gather, smith)
	collectgarbage()
	local main, other = smith and SMITH or TAILORING, smith and COOKING or LEATHER
	local w = RW.World{ line = main, skill = 1, max = 300, side = "A", level = 60, gatherData = true,
		professions = { { main, 1, 300 }, { smith and MINING or 333, 300, 300 } } }
	w.settings.routeGather, w.settings.routeEnchant = gather, false
	w.SetProfessions({ { main, 1, 300 }, { other, 1, 300 }, smith and { MINING, 300, 300 } or nil })
	w.ns.Character.Lines()
	w.Route.SLICE_MS = 0
	w.gather, w.main, w.other = gather, main, other
	Price(w)
	w.Route.Forget("test")
	w.Route.Solve(main)
	for _, spell in pairs(smith and w.Route.Kept(main).ctx.guide.prep or {}) do w.Know(spell) end
	Price(w, not smith)
	w.Route.Forget("test")
	w.Route.Solve(other)
	w.Route.Solve(main)
	w.guide = w.Route.Kept(main).ctx.guide
	return w
end
local function Frame(w)
	for _, f in ipairs(w.frames) do
		local up = f:GetScript("OnUpdate")
		if up and f:IsShown() then up(f, 0.016) end
	end
end
local function BagRead(w)
	w.ns.Store.version = w.ns.Store.version + 1
	return (w.Route.Get(w.main))
end
-- The mode switched on the page: a solve starts, and runs until it has written its bought parts.
local function Switched(w)
	local own = w.guide.bought
	w.settings.routeGather = not w.gather
	w.Route.Get(w.main)
	for _ = 1, 100000 do
		if w.guide.bought ~= own or not w.Updating() then break end
		Frame(w)
	end
	T.ok(w.Updating() and w.guide.bought ~= own, "stopped between the search and the solve's end")
	T.ok(Set(w.guide.bought) ~= Set(own), "the solve under way buys other parts")
end
-- That solve dropped: the other profession's page asked for, its solve under way (`through`: let it end), the mode back.
local function Dropped(w, through)
	Switched(w)
	w.Route.Get(w.other)
	w.settings.routeGather = w.gather
	if through then
		w.Route.Get(w.other)
		w.Updates(100000)
	end
end
local function Right(w, plan, what)
	T.eq(w.gather and plan.total.toBuy or plan.total.cost, RIGHT[w.gather and "gather" or "buy"], what .. ": the total")
	T.eq(plan.better and plan.better.saves, nil, what .. ": no cheaper route")
	T.eq(plan.offer and plan.offer.saves, nil, what .. ": no pattern offered")
end
-- The queue as it stands: each entry's recipe, crafts and whether it is a part.
local function Queued(w)
	local out = {}
	for _, pair in ipairs(w.Queue.Of()) do
		local e = pair[1]
		out[#out + 1] = e.spell .. "x" .. e.count .. (type(e.route) == "table" and e.route.part and "p" or "")
	end
	return table.concat(out, " ")
end
-- One case a mode.
local function Both(what, fn)
	for _, gather in ipairs({ false, true }) do
		local name = gather and "Gather" or "Buy"
		T.case(what .. ", " .. name, function() fn(gather, name) end)
	end
end

Both("control: a kept plan read again with no other solve", function(gather, name)
	local w = World(gather)
	local before = Text(w.Route.Kept(TAILORING).plan)
	local plan = BagRead(w)
	Right(w, plan, name)
	T.eq(Text(plan), before, name .. ": nothing moved")
	T.ok(w.Route.Kept(TAILORING).plan.others.alt ~= nil, name .. ": another route is compared")
end)

Both("a solve dropped in its last slices: the next bag read", function(gather, name)
	local w = World(gather)
	local before = Text(BagRead(w))
	Dropped(w, true)
	local plan = BagRead(w)
	Right(w, plan, name)
	T.eq(Text(plan), before, name .. ": the whole plan as it was")
	T.eq(plan.stale, nil, name .. ": and not stale")
end)

Both("a bag read while the solve runs: the old plan right, the solve's own unchanged", function(gather, name)
	local w = World(gather)
	Switched(w)
	w.Updates(100000)
	local alone, list = Text(w.Route.Get(TAILORING)), Set(w.guide.bought)
	w = World(gather)
	local before = Text(BagRead(w))
	Switched(w)
	local its, reads = w.guide.bought, 0
	while w.Updating() and reads < 50 do
		reads = reads + 1
		local held = w.guide.bought
		local plan = BagRead(w)
		Right(w, plan, name .. ", read " .. reads)
		T.eq(Text(plan), before, name .. ": the whole plan as it was, read " .. reads)
		T.ok(w.guide.bought == held, name .. ": the running solve has its list back, read " .. reads)
		Frame(w)
	end
	T.ok(its ~= nil and reads > 0, name .. ": read during the solve")
	w.Updates(100000)
	w.Route.Get(TAILORING)
	w.Updates(100000)
	T.eq(Set(w.guide.bought), list, name .. ": the solve ends with the same bought parts")
	T.eq(Text(w.Route.Get(TAILORING)), alone, name .. ": and the same plan as with no read")
end)

Both("another profession's solve under way at the read", function(gather, name)
	local w = World(gather)
	local before = Text(BagRead(w))
	Dropped(w)
	w.settings.routeGather = not gather      -- (Leatherworking's solve goes on in the other mode)
	w.Updates(100000)
	local other, list = Text(w.Route.Get(LEATHER)), Set(w.Route.Kept(LEATHER).ctx.guide.bought)
	w = World(gather)
	Dropped(w)
	T.ok(w.Updating(), name .. ": Leatherworking's solve runs")
	local leather = w.Route.Kept(LEATHER).ctx.guide
	T.ok(leather ~= w.guide, name .. ": on a guide of its own")
	local own = w.guide.bought
	for i = 1, 3 do
		local held = leather.bought
		local plan = BagRead(w)
		Right(w, plan, name .. ", read " .. i)
		T.eq(Text(plan), before, name .. ": the whole plan as it was, read " .. i)
		T.ok(leather.bought == held and w.guide.bought == own, name .. ": both guides' lists as they were, read " .. i)
		Frame(w)
	end
	w.settings.routeGather = not gather
	w.Updates(100000)
	T.eq(Set(leather.bought), list, name .. ": Leatherworking ends with its own bought parts")
	T.eq(Text(w.Route.Get(LEATHER)), other, name .. ": and the same plan")
end)

T.case("the route queued after a dropped solve, or under a running one, with no bag read between", function()
	for _, how in ipairs({ "Queue", "QueueStep" }) do
		local function Press(w)
			if how == "Queue" then
				w.Route.Queue(SMITH, 300)
			else
				for _, st in ipairs(w.Route.Kept(SMITH).plan.steps) do if st.spell == STEP then w.SetSkill(st.from, 300) end end
				w.Route.QueueStep(SMITH)
			end
			return Queued(w)
		end
		local want = Press(World(true, true))
		T.ok(want:find(PART .. "x36p " .. STEP .. "x36", 1, true) ~= nil, how .. ": the step's 36 parts are queued before it")
		local w = World(true, true)
		Dropped(w, true)
		T.eq(Press(w), want, how .. ": after a dropped solve")
		-- (Under a running solve for another route setting the press is held: Route.QueueHeld, DDS-01 ruling 2026-12-20 on
		-- DDS-14's terms. It adds nothing and the solve has its list back; once the solve lands, a press queues what the
		-- solved route says, each part before its step; nothing already queued is taken out. Expected from the plan.)
		w = World(true, true)
		w.Queue.Add(2540, 2)                -- (the player's own entry, another profession's)
		Switched(w)
		local held = w.guide.bought
		local before = Queued(w)
		T.eq(Press(w), before, how .. ": under a running solve: held, nothing queued")
		T.ok(w.guide.bought == held, how .. ": which has its list back")
		w.Updates(100000)
		w.Route.Get(SMITH)
		w.Updates(100000)
		local plan = w.Route.Get(SMITH)
		T.ok(plan ~= nil and not plan.stale, how .. ": (the solve landed)")
		local had = {}
		for _, pair in ipairs(w.Queue.Of()) do had[#had + 1] = pair[1] end
		local steps = {}
		if how == "Queue" then
			w.Route.Queue(SMITH, 300)
			for _, st in ipairs(plan and plan.steps or {}) do
				if st.spell and (st.crafts or 0) > 0 and st.crafts < math.huge then steps[#steps + 1] = st end
			end
		else
			for _, st in ipairs(plan and plan.steps or {}) do if st.spell == STEP then w.SetSkill(st.from, 300) end end
			steps[1] = w.Route.Step(SMITH)
			w.Route.QueueStep(SMITH)
		end
		T.ok(steps[1] ~= nil, how .. ": the solved route has a step to queue")
		local list = {}
		for _, pair in ipairs(w.Queue.Of()) do list[#list + 1] = pair[1] end
		local function At(match)
			for i, e in ipairs(list) do if match(e) then return i, e end end
		end
		for _, e in ipairs(had) do T.ok(At(function(x) return x == e end) ~= nil, how .. ": " .. e.spell .. " still queued") end
		local guide = w.Route.Kept(SMITH).ctx.guide
		for _, st in ipairs(steps) do
			local at, e = At(function(x)
				local r = type(x.route) == "table" and x.route
				return r and not r.part and not r.more and x.spell == st.spell and r.to == math.min(st.to, 300)
			end)
			T.eq(e and e.count, st.crafts, how .. ": step " .. st.spell .. " to " .. st.to .. ": its crafts")
			for item, n in pairs(st.all and st.all.make or {}) do
				local maker = guide.prep[item]
				local r = maker and guide.recipes[maker]
				if n > 0 and maker and w.known[maker] and e then
					local pat, p = At(function(x)
						local q = type(x.route) == "table" and x.route
						return q and q.part == st.spell and x.spell == maker and q.to == e.route.to
					end)
					T.eq(p and p.count, math.ceil(n / (r and r.yield or 1)), how .. ": part " .. maker .. " for step " .. st.spell)
					T.ok(pat ~= nil and pat < at, how .. ": part " .. maker .. " before its step")
				end
			end
		end
	end
end)

-- Dress reads the tools of a route's steps first: raised there for one route's steps only.
T.case("an error while a kept plan is read: said as before, the list put back", function()
	local w = World(true)
	local plan = w.Route.Kept(TAILORING).plan
	local before = Text(BagRead(w))
	local real, broken = w.RD.ToolNeeds, nil
	w.RD.ToolNeeds = function(guide, steps, ...)
		if steps == broken then error("test: no tools", 0) end
		return real(guide, steps, ...)
	end
	Switched(w)
	for _, at in ipairs({ { "its own", plan.steps }, { "the other route's", plan.others.alt.steps } }) do
		local held = w.guide.bought
		broken = at[2]
		local ok, err = pcall(BagRead, w)
		T.eq(ok, false, at[1] .. " dressing: the error comes out")
		T.eq(err, "test: no tools", at[1] .. " dressing: as it was raised")
		T.ok(w.guide.bought == held, at[1] .. " dressing: the running solve has its list back")
	end
	broken = nil
	T.eq(Text(BagRead(w)), before, "the next read is right")
	-- The queue's parts. (Under this running solve for another route setting a press is held, Route.QueueHeld:
	-- nothing read, nothing queued, the list as it was; the raising answer stays in place to prove nothing was read.
	-- In a fight the hold doesn't apply and the kept plan is read for the queue as before: the error comes out there.)
	local Can, held = w.ns.Can, w.guide.bought
	local buy = Can.PartBuy
	Can.PartBuy = function() error("test: no answer", 0) end
	T.ok(w.Updating(), "the solve still runs")
	if w.Route.QueueHeld then T.eq(w.Route.QueueHeld(TAILORING), true, "the press is held") end
	local queued = Queued(w)
	for _, press in ipairs({ "queueing held", "queueing held, a second press" }) do
		local okHeld, n = pcall(w.Route.Queue, TAILORING, 300)
		T.eq(okHeld, true, press .. ": nothing read")
		T.eq(n, 0, press .. ": nothing queued")
		T.eq(Queued(w), queued, press .. ": the queue as it was")
		T.ok(w.guide.bought == held, press .. ": the running solve has its list back")
	end
	T.ok(w.Updating(), "the solve still runs")
	local was = rawget(_G, "InCombatLockdown")
	rawset(_G, "InCombatLockdown", function() return true end)
	local ok, err = pcall(w.Route.Queue, TAILORING, 300)
	rawset(_G, "InCombatLockdown", was)
	Can.PartBuy = buy
	T.eq(ok, false, "queueing: the error comes out")
	T.eq(err, "test: no answer", "queueing: as it was raised")
	T.ok(w.guide.bought == held, "queueing: the running solve has its list back")
end)

return T.done()
