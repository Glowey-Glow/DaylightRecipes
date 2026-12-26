-- 06f, track 3: Cooking with the Fishing Route, gathered materials in Shop, Make X First tools.
-- DDS-01 rulings 2026-12-20: a unit the plan catches adds 0 to Total Purchase Cost, Still to Buy and the price
-- ladders; it still shows as needed and to gather; catching needs the rank; Shop shows it as a reminder, never a
-- buy row; a tool the plan makes is queued so its materials are listed. Expected values are worked out here
-- from the recipes, the counts and the flat test price (100 a unit), not read from Dress's totals.
-- luacheck: read globals T ADDON_ROOT SAY
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local COOKING, FISHING, ENCH = 185, 356, 333
local P = 100

local function Cook(o)
	local profs = { { COOKING, o.skill or 1, 300 } }
	if o.fishing then profs[#profs + 1] = { FISHING, o.fishing, 300 } end
	local w = RW.World{ line = COOKING, skill = o.skill or 1, max = 300, professions = profs, gatherData = true, level = 60 }
	w.settings.routeGather = o.gather == true
	w.PriceAll(P)
	if o.fishRoute ~= nil then w.Route.SetFishingRoute(o.fishRoute) end
	for item, n in pairs(o.held or {}) do w.held[item] = n end
	w.Route.Forget("t")
	return w
end
local function Shop(w)
	local ns = w.ns
	if not ns.Shop or not ns.Shop.List then
		PG.Doc(ns)
		ns.API = setmetatable({}, { __index = function() return function() end end })
		PG.Load(ns, "Shop.lua")
	end
	return ns.Shop
end
local function IsFish(w, item) return w.RD.Gather(item) == "fish" end
local function Catchable(w, ctx, item) return w.ns.Can.Fish(item, ctx.skills, true).ok == true end

-- The ledger: every unit each step takes, from its recipe and counts (crafts + Make n More), less what
-- earlier steps of the route make. { [item] = units }, and the items some step makes.
local function Ledger(w, plan)
	local guide = w.Route.Kept(COOKING).ctx.guide
	local units, made, supply = {}, {}, {}
	for _, st in ipairs(plan.steps) do
		local r = st.spell and guide.recipes[st.spell]
		if r then
			local crafts = (st.crafts or 0) + (st.makeMore and st.makeMore.crafts or 0)
			for _, pair in ipairs(r.reagents) do
				local n = pair[2] * crafts
				local take = math.min(supply[pair[1]] or 0, n)
				supply[pair[1]] = (supply[pair[1]] or 0) - take
				units[pair[1]] = (units[pair[1]] or 0) + n - take
			end
			if r.makes then
				made[r.makes] = true
				supply[r.makes] = (supply[r.makes] or 0) + crafts * (r.yield or 1)
			end
		end
	end
	return units, made
end
local function OwnedSum(t) local o = t.owned or {} return (o.gathered or 0) + (o.bought or 0) + (o.unknown or 0) end
local function Receipt(t) return t.toBuy + OwnedSum(t) + (t.dust or 0) end

-- The page's Total Purchase Cost and the rows above it, as drawn.
local function Page(w)
	local ns = w.ns
	if not ns.RoutePage then
		PG.Doc(ns)
		ns.Tips = { LineName = function(l) return "Line" .. l end }
		ns.Set = function() end
		ns.Calc.PriceInfo = function() return nil end
		PG.Load(ns, "RoutePage.lua")
		ns.Calc.Money = function(c) return "<" .. tostring(math.floor((c or 0) + 0.5)) .. ">" end
	end
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, COOKING)
	local total, above, from = nil, 0, false
	for _, e in ipairs(d.items) do
		local l = PG.Plain(e.left or e.text or "")
		local v = tonumber(tostring(e.right or ""):match("<(%-?%d+)>"))
		if l:find("Still to Buy to", 1, true) or l:find("Total Training", 1, true) or l:find("Patterns to", 1, true) then from = true end
		if l:find("Purchase %a+ to") then total = v from = false
		elseif from and v and e.kind ~= "rule" then above = above + v end
	end
	return total, above
end

T.case("Buy, Fishing Route, Fishing 300: caught fish cost nothing; the receipt adds up", function()
	local w = Cook{ fishing = 300, fishRoute = true }
	local plan = w.Route.Solve(COOKING)
	local ctx = w.Route.Kept(COOKING).ctx
	local units, made = Ledger(w, plan)
	local bought, caught = 0, 0
	for item, n in pairs(units) do
		if not made[item] then
			if IsFish(w, item) and Catchable(w, ctx, item) then caught = caught + n else bought = bought + n end
		end
	end
	SAY("units bought", bought, "caught", caught, "cost", plan.total.cost, "toBuy", plan.total.toBuy)
	T.ok(caught > 0, "the route catches fish")
	T.eq(plan.total.toBuy, bought * P, "Still to Buy: the bought units at 100")
	T.eq(plan.total.cost, bought * P, "Total Purchase Cost: nothing for the caught fish")
	T.eq(plan.total.cost, Receipt(plan.total), "the receipt rows add up to the total")
	local g = 0
	for _, st in ipairs(plan.steps) do for item, n in pairs(st.all and st.all.gather or {}) do if IsFish(w, item) then g = g + n end end end
	T.eq(g, caught, "every caught unit still listed to gather")
	-- Per craft and per point follow the total.
	for _, st in ipairs(plan.steps) do
		local r = st.spell and ctx.guide.recipes[st.spell]
		if r and st.perCraft and st.perCraft.cost and (st.crafts or 0) > 0 then
			local each = 0
			for _, pair in ipairs(r.reagents) do
				local fish = IsFish(w, pair[1]) and Catchable(w, ctx, pair[1])
				if not fish and not made[pair[1]] then each = each + pair[2] * P end
			end
			if not made[r.reagents[1][1]] then T.eq(st.perCraft.cost, each, "Cost per Craft, " .. st.spell) end
		end
	end
	local total, above = Page(w)
	T.eq(total, plan.total.cost + plan.total.training + plan.total.patterns, "page bottom line")
	T.eq(above, total, "page rows above the line sum to the bottom line")
end)

-- (DDS-01 ruling F7, 2026-12-20: a caught fish is 0 held or still to catch; held ones are had, at 0. Was: at their worth.)
T.case("Buy, Fishing Route, 5 of a caught fish owned: had, at 0; the total doesn't move", function()
	local w0 = Cook{ fishing = 300, fishRoute = true }
	local p0 = w0.Route.Solve(COOKING)
	local fish
	for _, st in ipairs(p0.steps) do for item, n in pairs(st.all and st.all.gather or {}) do if n >= 5 then fish = fish or item end end end
	T.ok(fish, "a caught fish")
	local w = Cook{ fishing = 300, fishRoute = true, held = { [fish] = 5 } }
	local p = w.Route.Solve(COOKING)
	T.eq(p.total.toBuy, p0.total.toBuy, "Still to Buy unchanged: the fish were never bought")
	T.eq(p.total.cost, p0.total.cost, "Total Purchase Cost: the 5 held at 0")
	T.eq(OwnedSum(p.total), 0, "owned rows: nothing for caught fish")
	local had = 0
	for _, st in ipairs(p.steps) do had = had + (st.all.have[fish] or 0) end
	T.eq(had, 5, "the 5 still shown as had")
	T.eq(p.total.cost, Receipt(p.total), "receipt adds up")
	local total, above = Page(w)
	T.eq(above, total, "page rows add up")
end)

T.case("Buy, Fishing Route, Fishing 1: a fish over the rank is bought and priced", function()
	local w = Cook{ fishing = 1, fishRoute = true }
	local plan = w.Route.Solve(COOKING)
	local ctx = w.Route.Kept(COOKING).ctx
	local units, made = Ledger(w, plan)
	local bought, caught, over = 0, 0, 0
	for item, n in pairs(units) do
		if not made[item] then
			if IsFish(w, item) and Catchable(w, ctx, item) then caught = caught + n
			else
				bought = bought + n
				if IsFish(w, item) then over = over + n end
			end
		end
	end
	SAY("Fishing 1: over the rank", over, "caught", caught, "bought", bought, "cost", plan.total.cost)
	-- (Hunk 4: the ranking prices a fish over the rank at its gold, one the rank catches at its loots.)
	local overFish, caughtFish
	for item, info in pairs(ctx.guide.items) do
		if IsFish(w, item) and not info.unlimited and not info.stock and not info.craftedBy then
			if Catchable(w, ctx, item) then caughtFish = caughtFish or item else overFish = overFish or item end
		end
	end
	T.ok(overFish, "a fish over Fishing 1")
	T.eq((ctx.price(overFish, ctx.guide.items[overFish])), P, "ranking: a fish over the rank at its gold")
	if caughtFish then T.eq((ctx.price(caughtFish, ctx.guide.items[caughtFish])), w.RD.SteerWeight(caughtFish) or 1, "ranking: a catchable fish at its loots") end
	for _, st in ipairs(plan.steps) do
		for item in pairs(st.all and st.all.gather or {}) do
			T.ok(Catchable(w, ctx, item), "listed to catch only when the rank reaches it: " .. item)
		end
	end
	T.eq(plan.total.toBuy, bought * P, "Still to Buy: fish over the rank priced")
	T.eq(plan.total.cost, Receipt(plan.total), "receipt adds up")
end)

-- A deliberate offer: a route saved at Fishing 1 (fish over the rank bought), kept at Fishing 300 with BETTER_BY
-- raised so the cheaper fish route is offered, not taken. Savings = the change in Total Purchase Cost, caught fish at 0.
local function Copy(v) if type(v) ~= "table" then return v end local o = {} for k, x in pairs(v) do o[k] = Copy(x) end return o end
local function Expect(w, plan)
	local ctx = w.Route.Kept(COOKING).ctx
	local units, made = Ledger(w, plan)
	local bought = 0
	for item, n in pairs(units) do
		if not made[item] and not (IsFish(w, item) and Catchable(w, ctx, item)) then bought = bought + n end
	end
	return bought * P + plan.total.training + plan.total.patterns
end
T.case("Switch with the Fishing Route: Savings = change in Total Purchase Cost, caught fish at 0", function()
	local w = Cook{ fishing = 1, fishRoute = true }
	w.Route.Solve(COOKING)
	local w2 = Cook{ fishing = 300 }
	for k, v in pairs(Copy(w.char)) do w2.char[k] = v end
	w2.Route.BETTER_BY = 0.99
	w2.Route.Forget("t")
	local q = w2.Route.Solve(COOKING)
	T.ok(q.better and q.better.saves > 0, "an offer")
	local before = Expect(w2, q)
	local tq = q.total
	T.eq(tq.cost + tq.training + tq.patterns, before, "kept route's Total: bought units, caught fish 0")
	local saves = q.better.saves
	w2.Route.Switch(COOKING)
	local r = w2.Route.Solve(COOKING)
	local after = Expect(w2, r)
	T.eq(r.total.cost + r.total.training + r.total.patterns, after, "new route's Total: bought units, caught fish 0")
	SAY("offer: before", before, "after", after, "saves", saves)
	T.eq(saves, before - after, "Savings = change in Total Purchase Cost")
end)

T.case("Control: Fishing Route off, Buy: every fish bought and priced (unchanged)", function()
	local w = Cook{ fishing = 300, fishRoute = false }
	local plan = w.Route.Solve(COOKING)
	local units, made = Ledger(w, plan)
	local bought = 0
	for item, n in pairs(units) do if not made[item] then bought = bought + n end end
	T.eq(plan.total.toBuy, bought * P, "Still to Buy: all")
	T.eq(plan.total.cost, bought * P, "Total: all")
end)

T.case("Shop, Buy with the Fishing Route: caught fish are a reminder, never a buy row", function()
	local w = Cook{ fishing = 300, fishRoute = true }
	local plan = w.Route.Solve(COOKING)
	w.Route.Queue(COOKING, 300)
	local rows, _, gathering = Shop(w).List()
	local fishBuy, other = 0, 0
	for _, r in ipairs(rows) do if IsFish(w, r.itemID) then fishBuy = fishBuy + r.buy else other = other + r.buy end end
	local g = 0
	for _, r in ipairs(gathering or {}) do g = g + r.gather end
	local caught = 0
	for _, st in ipairs(plan.steps) do for _, n in pairs(st.all.gather or {}) do caught = caught + n end end
	SAY("shop fish to buy", fishBuy, "reminder", g, "caught in plan", caught, "other", other)
	T.eq(fishBuy, 0, "no caught fish to buy")
	T.eq(g, caught, "the reminder holds every caught unit")
	T.eq(other * P, plan.total.toBuy, "what Shop buys = Still to Buy")
end)

T.case("Shop: a fish the player queued by hand is still bought (no route entry takes it)", function()
	local w = Cook{ fishing = 300, fishRoute = true }
	local plan = w.Route.Solve(COOKING)
	local spell
	for _, st in ipairs(plan.steps) do
		for _ in pairs(st.all.gather or {}) do if not spell then spell = st.spell end end
	end
	T.ok(spell, "a fish recipe")
	w.Queue.Add(spell, 2)
	local rows, _, gathering = Shop(w).List()
	local fishBuy = 0
	for _, r in ipairs(rows) do if IsFish(w, r.itemID) then fishBuy = fishBuy + r.buy end end
	T.ok(fishBuy > 0, "manual entry: its fish bought")
	T.eq(#(gathering or {}), 0, "no reminder without the route's entries")
end)

T.case("Gather It Yourself, Fishing Route: gathered materials off the buy rows; Shop = Still to Buy", function()
	local w = Cook{ fishing = 300, fishRoute = true, gather = true }
	local plan = w.Route.Solve(COOKING)
	w.Route.Queue(COOKING, 300)
	local rows, _, gathering = Shop(w).List()
	local gathered = {}
	for _, st in ipairs(plan.steps) do for item, n in pairs(st.all.gather or {}) do gathered[item] = (gathered[item] or 0) + n end end
	local bad, buy, g, want = 0, 0, 0, 0
	for _, r in ipairs(rows) do
		buy = buy + r.buy * P
		if gathered[r.itemID] then bad = bad + 1 end
	end
	for _, r in ipairs(gathering or {}) do g = g + r.gather end
	for _, n in pairs(gathered) do want = want + n end
	T.eq(bad, 0, "no gathered material on a buy row")
	T.eq(g, want, "every gathered unit in the reminder")
	T.eq(buy, plan.total.toBuy, "Shop buys what Still to Buy says")
end)

T.case("Make X First: a tool the plan makes is queued once, its materials on the shopping list", function()
	local w = RW.World{ line = ENCH, skill = 1, max = 300, professions = { { ENCH, 1, 300 } }, level = 60 }
	w.PriceAll(P)
	w.Route.Forget("t")
	local plan = w.Route.Solve(ENCH)
	local tools = {}
	for _, st in ipairs(plan.steps) do
		for _, need in ipairs(st.tools or {}) do if need.kind == "make" then tools[#tools + 1] = { need = need, step = st.spell } end end
	end
	T.ok(tools[1], "the route makes a tool")
	w.Route.Queue(ENCH, 300)
	local q = w.Queue.List()
	for _, t in ipairs(tools) do
		local at, stepAt, n = nil, nil, 0
		for i, e in ipairs(q) do
			if e.spell == t.need.spell then at = at or i n = n + e.count end
			if e.spell == t.step and not (e.route and e.route.part) then stepAt = stepAt or i end
		end
		T.eq(n, 1, "tool " .. t.need.spell .. " queued once")
		T.ok(at and stepAt and at < stepAt, "before its step")
	end
	-- The tool's materials: the queue takes them (less what the queue makes itself).
	local need = w.Queue.Needs()
	local guide = w.Route.Kept(ENCH).ctx.guide
	for _, t in ipairs(tools) do
		for _, m in ipairs(t.need.mats) do
			local madeByRoute = false
			for _, st in ipairs(plan.steps) do local r = guide.recipes[st.spell or 0] if r and r.makes == m[1] then madeByRoute = true end end
			if not madeByRoute then T.ok((need[m[1]] or 0) >= m[2], "tool material " .. m[1] .. " listed") end
		end
	end
	-- (DDS-07: the Silver, Golden and Truesilver Rods are Blacksmithing's: a bought row, never a queued craft.)
	for _, e in ipairs(q) do T.ok(guide.recipes[e.spell] ~= nil, "queued craft is Enchanting's own: " .. e.spell) end
	for _, rod in ipairs({ 6338, 11128, 11144 }) do
		local inTool = false
		for _, t in ipairs(tools) do for _, m in ipairs(t.need.mats) do if m[1] == rod then inTool = true end end end
		if inTool then T.ok((need[rod] or 0) >= 1, "rod " .. rod .. " on the shopping list, to get") end
	end
	-- Pressed again: still once.
	w.Route.Queue(ENCH, 300)
	local n = 0
	for _, e in ipairs(w.Queue.List()) do if e.spell == tools[1].need.spell then n = n + e.count end end
	T.eq(n, 1, "queued twice: the tool once")
end)

T.case("Make X First: a tool already owned (reused) is not queued", function()
	local w = RW.World{ line = ENCH, skill = 1, max = 300, professions = { { ENCH, 1, 300 } }, level = 60 }
	w.PriceAll(P)
	w.Route.Forget("t")
	local plan = w.Route.Solve(ENCH)
	local first
	for _, st in ipairs(plan.steps) do for _, need in ipairs(st.tools or {}) do if need.kind == "make" then first = first or need end end end
	T.ok(first, "a tool")
	w.held[first.item] = 1
	w.ns.Store.version = w.ns.Store.version + 1
	w.Route.Forget("t")
	w.Route.Solve(ENCH)
	w.Route.Queue(ENCH, 300)
	for _, e in ipairs(w.Queue.List()) do T.ok(e.spell ~= first.spell, "owned tool's maker not queued") end
end)

return T.done()
