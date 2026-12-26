-- The plan shown while it no longer fits (a skill-up, a price change, Switch, a fight): what the other routes save
-- was worked out for what it was solved for, so it isn't said until a solve; and the route a Switch has turned down
-- is never queued. The real RoutePage, plan and queue; prices are the test's own.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SKINNING = 165, 393

local function Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = Copy(x) end
	return out
end
local function Spread(item) return 20 + (item * 7919) % 2000 end
local function Moved(by)
	return function(item) return math.floor(Spread(item) * (0.85 + 0.05 * ((item * (by * 31 + 7)) % 7))) end
end
local function Price(w, price)
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == LEATHER then
			for i = 1, #data[3], 2 do w.price[data[3][i]] = price(data[3][i]) end
		end
	end
	w.Route.Forget("prices")
end
-- Leatherworking from 1, buying: a route saved at one set of prices, kept at another, with a cheaper one offered.
local function Offered()
	local save
	for _, price in ipairs({ Spread, Moved(1) }) do
		local w = RW.World{ line = LEATHER, skill = 1, max = 75, professions = { { LEATHER, 1, 75 }, { SKINNING, 300, 300 } } }
		for k, v in pairs(Copy(save or {})) do w.char[k] = v end
		Price(w, price)
		local plan = w.Route.Solve(LEATHER)
		save = w.char
		if price ~= Spread then
			PG.Doc(w.ns)
			w.ns.Tips = { LineName = function() return "Profession" end }
			PG.Load(w.ns, "RoutePage.lua")
			T.ok(plan.better and plan.better.saves > 0, "(a saving offered)")
			return w, plan
		end
	end
end
local function Draw(w)
	local d = PG.NewDoc()
	w.ns.RoutePage.Draw(d, { redraw = function() end }, LEATHER)
	return d
end
local function Says(w, want, what)
	local d = Draw(w)
	T.eq(d:Has("Cheaper Route Saves"), want, what .. ": the saving said")
	-- (Withheld, it may stay on the page, off and with nothing a press would do: test_route_switchpage.lua.)
	local b = d:Button("Switch")
	T.eq(b ~= nil and (not b.off or b.onClick ~= nil), want, what .. ": a Switch that can be pressed")
	T.ok(d:Has("Total Training Cost to 300"), what .. ": the route still drawn")
	return d
end
local function Fight(fn)
	-- luacheck: globals InCombatLockdown (stood in for, then put back)
	local real = InCombatLockdown
	InCombatLockdown = function() return true end
	local good, err = pcall(fn)
	InCombatLockdown = real
	if not good then error(err, 0) end
end
local function Steps(plan)
	local out = {}
	for _, st in ipairs(plan.steps) do if st.spell then out[#out + 1] = st.spell .. ":" .. st.from .. "-" .. st.to .. "x" .. st.crafts end end
	return table.concat(out, " ")
end
-- The page's total against the save's own: what Switch would really give.
local function Gives(w, plan)
	local was = plan.total.cost + plan.total.training + plan.total.patterns
	w.Route.Switch(LEATHER)
	local now = w.Route.Solve(LEATHER).total
	return was - (now.cost + now.training + now.patterns)
end

local CHANGES = {
	{ "a skill-up", function(w) w.SetSkill(12, 75) end },
	{ "a price change", function(w) Price(w, Moved(4)) end },
	{ "a recipe learned", function(w) w.Know(2149) end },
}
for _, c in ipairs(CHANGES) do
	T.case(c[1] .. ": no old saving on the stale plan, a true one or none after the solve", function()
		local w = Offered()
		Says(w, true, "before")
		c[2](w)
		local solves, real = 0, w.Solver.Plan
		w.Solver.Plan = function(...) solves = solves + 1 return real(...) end
		local d = Says(w, false, "while it no longer fits")
		T.ok(d:Has("Updating the route..."), "and why")
		T.eq(solves, 0, "nothing solved to draw it")
		w.Updates(100000)
		local plan = w.Route.Get(LEATHER)
		T.eq(plan.stale, nil, "(solved)")
		Says(w, plan.better ~= nil, "after the solve")
		if plan.better then T.eq(plan.better.saves, (Gives(w, plan)), "what Switch gives") end
	end)
	T.case(c[1] .. " in a fight: no old saving till it ends", function()
		local w = Offered()
		Fight(function()
			c[2](w)
			Says(w, false, "in the fight")
			w.held[2318] = 5
			w.ns.Store.version = w.ns.Store.version + 1
			Says(w, false, "in the fight, the bags read again")
			T.eq(w.Route.Get(LEATHER, true).better, nil, "nor for one who only reads the kept plan")
		end)
	end)
end
T.case("a bag read on a plan that still fits: the saving stays", function()
	local w, plan = Offered()
	local saves = plan.better.saves
	w.held[2320] = 400
	w.ns.Store.version = w.ns.Store.version + 1
	Says(w, true, "thread in the bags")
	T.eq(w.Route.Get(LEATHER).better.saves, saves, "the same amount")
end)
T.case("the plan fits again without a solve: the saving is said again", function()
	local w, plan = Offered()
	local saves = plan.better.saves
	local _, part = next(w.RD.Build(LEATHER).prep)
	local item = next(w.RD.Build(LEATHER).prep)
	T.ok(part and item, "(a part)")
	w.held[item] = 1
	w.ns.Store.version = w.ns.Store.version + 1
	Fight(function() Says(w, false, "a part in the bags") end)
	w.held[item] = nil
	w.ns.Store.version = w.ns.Store.version + 1
	Fight(function() Says(w, true, "the part gone again") end)
	T.eq(w.Route.Get(LEATHER, true).better.saves, saves, "the same amount")
end)
T.case("the plan fits again with no bag read, a vendor's stock back: the saving is said again", function()
	local w, plan = Offered()
	local saves = plan.better.saves
	local SoldOut = w.ns.RouteSourcing.SoldOut
	w.ns.RouteSourcing.SoldOut = function() return { [1] = true } end
	Fight(function()
		T.eq(Draw(w):Has("Cheaper Route Saves"), false, "sold out: the saving isn't said")
		T.eq(w.Route.Get(LEATHER, true).stale, true, "(stale)")
	end)
	w.ns.RouteSourcing.SoldOut = SoldOut
	Fight(function() Says(w, true, "in stock again") end)
	T.eq(w.Route.Get(LEATHER, true).stale, nil, "(it fits)")
	T.eq(w.Route.Get(LEATHER, true).better.saves, saves, "the same amount")
end)
T.case("AH Patterns Save: not said on a stale plan either", function()
	local w = Offered()
	local kept = w.Route.Kept(LEATHER).plan
	kept.offer = { saves = 777, price = 100, spells = { 2149 } }       -- (as a solve leaves it; its amount is another test's)
	T.ok(Draw(w):Has("AH Patterns Save"), "(said on a plan that fits)")
	w.SetSkill(12, 75)
	T.ok(not Draw(w):Has("AH Patterns Save"), "not once the skill moved")
	T.eq(w.Route.Get(LEATHER, true).offer, nil, "nor kept for another reader")
end)

-- SWITCH, THEN THE QUEUE
local function Queue(w)
	local out = {}
	for _, e in ipairs(w.Queue.List()) do out[#out + 1] = e.spell .. "x" .. e.count .. (e.route and (":" .. e.route.from .. "-" .. e.route.to) or "") end
	return table.concat(out, " ")
end
local function Press(d, w)
	local pressed = 0
	for _, b in ipairs(d.items) do
		if b.kind == "button" and b.text:find("^Queue ") then
			pressed = pressed + 1
			if not b.off then b.onClick() end
		end
	end
	T.eq(pressed, 2, "(both queue buttons)")
	return Queue(w)
end
for _, fight in ipairs({ true, false }) do
	T.case("Switch" .. (fight and " in a fight" or "") .. ": the old route isn't queued, the new one is once it is ready", function()
		local w, plan = Offered()
		w.Queue.Add(2149, 3)
		w.Route.QueueStep(LEATHER)
		local before, old = Queue(w), Steps(plan)
		local function Pending()
			Draw(w):Click("Switch")
			local d = Draw(w)
			T.ok(d:Has(fight and "The route is worked out after the fight." or "Updating the route..."), "the page says why")
			T.eq(d:Button("Queue This Step").off, true, "Queue This Step off")
			T.eq(d:Button("Queue to Skill 75").off, true, "Queue to Skill 75 off")
			T.eq(Press(d, w), before, "nothing queued, nothing taken out")
			T.eq(w.Route.QueueStep(LEATHER), 0, "the step, asked directly")
			T.eq(w.Route.Queue(LEATHER, 300), 0, "the route, asked directly")
			T.eq(Queue(w), before, "nothing queued, nothing taken out")
		end
		if fight then
			Fight(Pending)
			w.Fire("PLAYER_REGEN_ENABLED")
		else
			Pending()
		end
		Draw(w)
		w.Updates(100000)
		local now = w.Route.Get(LEATHER)
		T.ok(Steps(now) ~= old and not now.stale, "(the new route)")
		T.eq(Queue(w), before, "what was queued is still there")
		local d = Draw(w)
		T.ok(not d:Button("Queue This Step").off and not d:Button("Queue to Skill 75").off, "the buttons on again")
		w.Queue.Clear()
		w.Route.Queue(LEATHER, 300)
		local want = {}
		for _, st in ipairs(now.steps) do
			if st.spell then want[#want + 1] = st.spell .. "x" .. st.crafts .. ":" .. st.from .. "-" .. st.to end
			if st.makeMore then want[#want + 1] = st.spell .. "x" .. st.makeMore.crafts .. ":" .. st.from .. "-" .. st.to end
		end
		T.eq(Queue(w), table.concat(want, " "), "the new route queued")
	end)
end
for _, c in ipairs(CHANGES) do
	T.case("control, " .. c[1] .. ", no Switch: the shown route can be queued as before", function()
		local w = Offered()
		c[2](w)
		Fight(function()
			local d = Draw(w)
			T.ok(d:Has("The route is worked out after the fight."), "(stale)")
			T.ok(not d:Button("Queue This Step").off, "the button on")
			T.ok(Press(d, w) ~= "", "queued")
		end)
	end)
end
T.case("Switch, and its solves fail: what is shown can be queued", function()
	local w = Offered()
	Draw(w):Click("Switch")
	-- luacheck: globals geterrorhandler (stood in for, then put back)
	local real, handler = w.Solver.Plan, geterrorhandler
	w.Solver.Plan = function() error("no solve", 0) end
	geterrorhandler = function() return function() end end
	for _ = 1, 3 do
		Draw(w)
		w.Updates(100000)
	end
	geterrorhandler, w.Solver.Plan = handler, real
	local _, why = w.Route.Get(LEATHER)
	T.eq(why, "failed", "(left alone)")
	T.ok(not Draw(w):Button("Queue This Step").off, "the button on")
	T.eq(Draw(w):Has("Cheaper Route Saves"), false, "no saving said")
end)
return T.done()
