-- 06l, track 3 (director decision 2; DDS-04's ruling, reports/04.md section 3, batch 20261220-144123): what the page claims
-- about a cheaper route when a price is unknown. K = Total Purchase Cost on the known prices only.
--   1 exact (every price known): "Cheaper Route Saves" X, Switch lowers the bottom line by X (unchanged).
--   2/3 the shown route only has an unknown purchase (a pattern with no price; a material with no price): "Cheaper Route
--     Saves at Least" X, X = K(shown) - K(other); after Switch the bottom line (known) is X lower. Never also the exact row.
--   3n the same with K(shown) <= K(other): no positive bound, so no row and no Switch.
--   4 both routes buy a pattern with no price, different ones: blocked (no row, no Switch), as before.
--   4b both routes buy the same pattern with no price: it cancels, exact as before.
--   5 the cheaper route only: blocked (no row, no Switch), as before.
--   6 a currency-only pattern ("90 Merchant's Favor") in one route: no unknown gold; the gold amount exact, the currency
--     named beside it, never converted: "Also Costs 90 Merchant's Favor" (only the cheaper route buys it) or "Also Saves
--     90 Merchant's Favor" (only the shown one).
--   7 Auction House patterns, the kept route buying a pattern with no price: "AH Patterns Save at Least".
-- English keys: "Cheaper Route Saves at Least (Estimate)", "AH Patterns Save at Least (Estimate)" (this fixture's
-- prices are the Auction House's: every saving here is an estimate), "Also Costs %s", "Also Saves %s". The test reads the English text (the mock's L is the key).
-- Fixture: test_route_offer's Leatherworking 1, buying, kept at Moved(3); recipes made unpriced or currency-priced after
-- the solve in the guide the plan reads (Route.Get dresses again, no new solve); a material's price removed before the
-- solve for cases 3 and 3n. Expected: core (j-2) fails cases 2, 3, 6, 7 and passes 1, 3n, 4, 4b, 5; t3-l passes all.
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local LEATHER, SKINNING, TAILORING = 165, 393, 197
local NOPRICE, COIN = 9000921, 9000922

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
-- (keep: test_route_offer's BETTER_BY 10, the route in the save stays when a price goes missing and the new solve
-- steers around it.)
local function World(price, save, hole, keep)
	local w = RW.World{ line = LEATHER, skill = 1, max = 75, side = "A", level = 60,
		professions = { { LEATHER, 1, 75 }, { SKINNING, 300, 300 } } }
	w.settings.routeGather = false
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == LEATHER then
			for i = 1, #data[3], 2 do
				local item = data[3][i]
				-- (hole: true, no price; a number, that price.)
				local h = hole and hole[item]
				if h == true then w.price[item] = nil elseif h then w.price[item] = h else w.price[item] = price(item) end
			end
		end
	end
	for k, v in pairs(Copy(save or {})) do w.char[k] = v end
	w.line = LEATHER
	if keep then w.Route.BETTER_BY = 10 end
	w.Route.Forget("test")
	return w, w.Route.Solve(LEATHER)
end
local function Kept(hole, keep)
	local a = World(Spread)
	return World(Moved(3), a.char, hole, keep)
end
local function Read(w)
	w.ns.Store.version = w.ns.Store.version + 1
	w.Route.Get(w.line)
	w.Updates(100000)
	return w.Route.Get(w.line)
end
local function Set(p, field)
	local set = {}
	for _, st in ipairs(p and p.steps or {}) do
		if field == "spell" then
			if st.spell then set[st.spell] = true end
		else
			for item in pairs(st.all and st.all.need or {}) do set[item] = true end
		end
	end
	return set
end
local function Split(a, b)
	local both, onlyA, onlyB = {}, {}, {}
	for k in pairs(a) do if b[k] then both[#both + 1] = k else onlyA[#onlyA + 1] = k end end
	for k in pairs(b) do if not a[k] then onlyB[#onlyB + 1] = k end end
	table.sort(both) table.sort(onlyA) table.sort(onlyB)
	return both, onlyA, onlyB
end
local function Recipe(w, spell, words)
	local r = w.ns.RouteData.Build(w.line).recipes[spell]
	r.src, r.fee, r.fees, r.price, r.priceWords = "vendor", nil, nil, nil, words
	r.pattern = (words and COIN or NOPRICE) + spell % 1000
end
-- The page: the saving rows ({ left, amount, sub }), the bottom line's amount, Switch.
local function Page(w)
	PG.Doc(w.ns)
	w.ns.Tips = { LineName = function() return "Profession" end }
	w.ns.Calc.Money = function(c) return "<" .. math.floor((c or 0) + 0.5) .. ">" end
	PG.Load(w.ns, "RoutePage.lua")
	local d = PG.NewDoc()
	w.ns.RoutePage.Draw(d, { redraw = function() end }, w.line)
	local p = { d = d, rows = {} }
	for _, e in ipairs(d.items) do
		if e.kind == "row" then
			local left, right = PG.Plain(e.left or ""), PG.Plain(e.right or "")
			local amount = tonumber(right:match("<(%-?%d+)>"))
			if left:find("Purchase %a+ to ") then p.bottom = amount end
			if left:find("^Cheaper Route") or left:find("^AH Patterns Save") then
				p.rows[left] = { amount = amount, sub = PG.Plain(e.sub or "") }
			end
		end
	end
	p.switch = d:Button("Switch") ~= nil
	return p
end
local function Known(p) return p.total.cost + p.total.training + p.total.patterns end
-- Switch pressed; the bottom line's fall.
local function Falls(w, before)
	before.d:Click("Switch")
	w.Route.Solve(w.line)
	return before.bottom - Page(w).bottom
end
local function Blocked(p, what)
	T.ok(p.bottom ~= nil, what .. ": the page drawn")
	T.eq(next(p.rows), nil, what .. ": no saving row")
	T.eq(p.switch, false, what .. ": no Switch")
end

local base = {}
-- The recipes to change: none that a step names as an "or" (RoutePlan's Ors, worked out at the solve: changed after
-- it, the next solve, Switch's, picks another "or" with another fee, which no claim before it could know; measured
-- on t3-l, logs/q1-06l-t3-l: 3774, an "or", made a pattern, the bottom line fell 500 less). The material: the one
-- costing the least in the shown route (its loss must leave the shown route dearer in known prices than the other).
local function Base()
	if base.done then return end
	local _, plan = Kept()
	local alt = plan.others.alt
	local ors = {}
	for _, p in ipairs({ plan, alt }) do
		for _, st in ipairs(p.steps) do for _, id in ipairs(st.ors or {}) do ors[id] = true end end
	end
	local function NoOrs(list)
		local out = {}
		for _, id in ipairs(list) do if not ors[id] then out[#out + 1] = id end end
		return out
	end
	local both, onlyShown, onlyAlt = Split(Set(plan, "spell"), Set(alt, "spell"))
	base.both, base.onlyShown, base.onlyAlt = NoOrs(both), NoOrs(onlyShown), NoOrs(onlyAlt)
	T.ok(base.both[1] and base.onlyShown[1] and base.onlyAlt[1], "recipes no step names as an or, in both, shown only, other only")
	base.mBoth, base.mShown = Split(Set(plan, "item"), Set(alt, "item"))
	local units = {}
	for _, st in ipairs(plan.steps) do
		for item, n in pairs(st.all and st.all.need or {}) do units[item] = (units[item] or 0) + n end
	end
	base.units = units
	local price = Moved(3)
	table.sort(base.mShown, function(a, b)
		local x, y = price(a) * (units[a] or 0), price(b) * (units[b] or 0)
		return x < y or x == y and a < b
	end)
	base.done = true
end

T.case("1 exact, every price known: Cheaper Route Saves X, Switch lowers the bottom line by X", function()
	local w = Kept()
	local p = Page(w)
	local row = p.rows["Cheaper Route Saves (Estimate)"]
	T.ok(row and row.amount and row.amount > 0, "the exact row")
	T.eq(p.rows["Cheaper Route Saves at Least (Estimate)"], nil, "no lower bound")
	if row then T.eq(Falls(w, p), row.amount, "the bottom line falls by it") end
end)

T.case("2 the shown route only buys a pattern with no price: Saves at Least the known difference", function()
	Base()
	local w = Kept()
	Recipe(w, base.onlyShown[1])
	local plan = Read(w)
	local p = Page(w)
	T.eq(p.rows["Cheaper Route Saves (Estimate)"], nil, "no exact claim")
	local row = p.rows["Cheaper Route Saves at Least (Estimate)"]
	T.ok(row and row.amount, "the lower bound said")
	if row then
		T.eq(row.amount, Known(plan) - Known(plan.others.alt), "the shown route's known cost less the other's")
		T.eq(plan.better, nil, "plan.better (exact) not set with a bound")
		T.eq(Falls(w, p), row.amount, "the bottom line (known) falls by it")
	end
end)

-- (Case 3: the price of X, a material only the shown route uses, gone; the new solve keeps the saved route
-- (test_route_offer's BETTER_BY 10) and steers the other route around X. Measured on t3-l, logs/q2-06l-t3-l
-- p_savings S3: X's loss alone leaves the shown route cheaper in known prices (1460002 against 1474625), so no claim
-- (case 3n pins that). Case 3: Y, the other material only the shown route uses, made dearer by X's cost and 10000
-- more, so the shown route stays dearer in known prices and the bound is positive.)
T.case("3 the shown route only uses a material with no price: Saves at Least", function()
	Base()
	T.ok(#base.mShown >= 2, "two materials only the shown route uses: " .. #base.mShown)
	local x, y = base.mShown[1], base.mShown[2]
	if not y then return end
	local price = Moved(3)
	local extra = price(x) * base.units[x] + 10000
	local w, plan = Kept({ [x] = true, [y] = price(y) + math.ceil(extra / base.units[y]) }, true)
	T.ok(plan.total.unpriced > 0, "the shown route has it, unpriced")
	local alt = plan.others and plan.others.alt
	T.ok(alt and alt.total and alt.total.unpriced == 0, "the other route has no unknown price")
	T.ok(alt and Known(plan) > Known(alt), "the shown route dearer in known prices: " .. Known(plan) .. " against " ..
		tostring(alt and Known(alt)))
	local p = Page(w)
	T.eq(p.rows["Cheaper Route Saves (Estimate)"], nil, "no exact claim")
	local row = p.rows["Cheaper Route Saves at Least (Estimate)"]
	T.ok(row and row.amount, "the lower bound said")
	if row then
		T.eq(row.amount, Known(plan) - Known(alt), "the shown route's known cost less the other's")
		T.eq(Falls(w, p), row.amount, "the bottom line (known) falls by it")
	end
end)

T.case("3n the shown route only uses a material with no price, its known sum below the other's: no claim, no Switch", function()
	Base()
	local x = base.mShown[#base.mShown]
	local w, plan = Kept({ [x] = true }, true)
	T.ok(plan.total.unpriced > 0, "the shown route has it, unpriced")
	local alt = plan.others and plan.others.alt
	T.ok(alt and alt.total and Known(plan) <= Known(alt), "the shown route's known sum not above the other's: " .. Known(plan) ..
		" against " .. tostring(alt and alt.total and Known(alt)))
	Blocked(Page(w), "no positive bound")
end)

T.case("4 both routes buy a pattern with no price, different ones: blocked", function()
	Base()
	local w = Kept()
	Recipe(w, base.onlyShown[1])
	Recipe(w, base.onlyAlt[1])
	Read(w)
	Blocked(Page(w), "both unknown")
end)

T.case("4b both routes buy the same pattern with no price: it cancels, exact", function()
	Base()
	local w = Kept()
	Recipe(w, base.both[1])
	local plan = Read(w)
	local p = Page(w)
	local row = p.rows["Cheaper Route Saves (Estimate)"]
	T.ok(row and row.amount, "the exact row")
	T.eq(p.rows["Cheaper Route Saves at Least (Estimate)"], nil, "no bound")
	if row then
		T.eq(row.amount, Known(plan) - Known(plan.others.alt), "K(shown) - K(other)")
		T.eq(Falls(w, p), row.amount, "the bottom line falls by it")
	end
end)

T.case("5 the cheaper route only buys a pattern with no price: blocked, as before", function()
	Base()
	local w = Kept()
	Recipe(w, base.onlyAlt[1])
	Read(w)
	Blocked(Page(w), "the cheaper route only")
end)

T.case("6 a currency-only pattern in one route: the gold amount exact, the currency named beside it", function()
	Base()
	for _, which in ipairs({ "alt", "shown" }) do
		local w = Kept()
		Recipe(w, which == "alt" and base.onlyAlt[1] or base.onlyShown[1], "90 Merchant's Favor")
		Read(w)
		local p = Page(w)
		local row = p.rows["Cheaper Route Saves (Estimate)"]
		T.ok(row and row.amount, which .. ": the exact gold amount")
		if row then
			local want = (which == "alt" and "Also Costs " or "Also Saves ") .. "90 Merchant's Favor"
			T.eq(row.sub, want, which .. ": the currency named on the row")
			T.ok(not row.sub:find("50000", 1, true) and not row.sub:find("<", 1, true), which .. ": never as copper")
			T.eq(Falls(w, p), row.amount, which .. ": the bottom line falls by the gold amount")
		end
	end
end)

-- test_route_offer's Seeded(1), Tailoring 100-150: the kept route buys Pattern: Mooncloth Reagent Bag (no price).
T.case("7 Auction House patterns, the kept route buying a pattern with no price: Save at Least", function()
	local w = RW.World{ line = TAILORING, skill = 100, max = 150, side = "A", level = 60 }
	-- (DDS-07's repaired data prices 254134 at Dala Fairmaw in beads, batch 20261220-222224-812760: this case's pattern
	-- with no price is rebuilt in this world only by taking that one row out (no text, and Polestar's {"v",256629} has
	-- no price), as the 128 vendor rows with no price recorded still are. Nothing is priced by it.)
	if w.ns.RecipeVendorCosts then w.ns.RecipeVendorCosts[254134] = nil end
	local g = w.RD.Build(TAILORING)
	w.PriceAll(1000)
	local ids, x = {}, 1 * 7919 + 17
	for item in pairs(w.price) do ids[#ids + 1] = item end
	table.sort(ids)
	for _, item in ipairs(ids) do
		x = (x * 16807) % 2147483647
		w.price[item] = math.floor(20 * 10 ^ (2 * x / 2147483647))
	end
	for id, r in pairs(g.recipes) do
		if r.pattern and r.src ~= "vendor" then w.price[r.pattern] = 1 + id % 50 end
		if r.limited and r.src == "vendor" then
			for _, pair in ipairs(r.reagents) do
				if not (g.items[pair[1]] and g.items[pair[1]].unlimited) then w.price[pair[1]] = math.ceil(w.price[pair[1]] / 3) end
			end
		end
	end
	w.line = TAILORING
	w.Route.Forget("test")
	local plan = w.Route.Solve(TAILORING)
	T.ok(plan and plan.offer, "an Auction House offer")
	local p = Page(w)
	T.eq(p.rows["AH Patterns Save (Estimate)"], nil, "no exact claim")
	local row = p.rows["AH Patterns Save at Least (Estimate)"]
	T.ok(row and row.amount == plan.offer.saves, "the lower bound said: " .. tostring(row and row.amount))
end)
return T.done()
