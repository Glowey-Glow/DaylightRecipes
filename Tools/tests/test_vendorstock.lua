-- Vendor stock (routes research 2026-12-16, REPORT B1; redesign phase 5; owner answers 2, 2b, 7): a vendor
-- that sells a material only a few a visit (EG Link's limited stock, Data/EGLink.lua from Tools/eglink.py)
-- is never "unlimited"; a route plans one visit's stock from it and the rest at the Auction House (or no
-- price); a seller nobody recorded of a material every recorded seller limits holds the smallest stock seen
-- elsewhere, said "(Max Qty Unknown)". Every case fails on v5.6.1 (raw fish sold 5 a visit were unlimited
-- there, and a Cooking 1-300 route bought 437 of them from vendors).
-- luacheck: read globals T ADDON_ROOT
local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")

-- The 27 route materials every seller EG Link recorded sells in limited stock (vendor-stock/FINDINGS.md,
-- research run on eg-link-output-wowf 10a5995, 2026-12-16).
local ALWAYS_LIMITED = { 10940, 2449, 2447, 765, 10938, 3356, 4603, 6308, 6362, 4371, 785, 6289, 6303, 3827, 3355,
	4361, 3385, 4364, 4357, 4404, 929, 3013, 3357, 4363, 4382, 4389, 8959 }
local RAW_FISH = { 6303, 6289, 6308, 6362, 4603, 8959 }
local LINES = { 129, 164, 165, 171, 185, 197, 202, 333 }

-- Calc's own price rules over the route (not the harness' stand-in): the vendor prices of the data, and
-- `ah` (item -> copper) as the Auction House's price at the basis.
local function RealPrices(w, ah)
	local Calc = w.Calc
	Calc.PlanCost, Calc.RoutePrice = w.real.PlanCost, w.real.RoutePrice
	Calc.PriceInfo = function(item)
		local p = ah and ah[item]
		if p then return { price = p, basis = p, grade = "fresh" } end
		return nil
	end
	if Calc.Forget then Calc.Forget() end
	w.Route.Forget("t")
end

local function Cooking(side)
	local w = RW.World{ side = side, line = 185, skill = 1, max = 300, level = 60 }
	for spell in pairs(w.ns.AutomaticRecipes) do if w.ns.Recipes[spell][1] == 185 then w.Know(spell) end end
	return w
end

-- Per item over the route: bought units (need less held), and the units its steps' sources name.
local function Bought(plan, item)
	local n, src = 0, { vendor = 0, ah = 0, none = 0, any = false }
	for _, st in ipairs(plan.steps) do
		local all = st.all or {}
		local need = all.need and all.need[item]
		if need then
			n = n + need - (all.have and all.have[item] or 0)
			local s = all.src and all.src[item]
			if s then
				src.any = true
				src.vendor, src.ah, src.none = src.vendor + (s.vendor or 0), src.ah + (s.ah or 0), src.none + (s.none or 0)
			end
		end
	end
	return n, src
end

T.case("data: the 27 materials every recorded seller limits each have a stock, never 'unlimited'", function()
	local w = RW.World{ side = "A", line = 185, skill = 1, max = 75 }
	local ns = w.ns
	T.ok(type(ns.VendorStock) == "table" and type(ns.VendorStockFloor) == "table", "the stock tables are in the data")
	for _, item in ipairs(ALWAYS_LIMITED) do
		local at = ns.VendorStock and ns.VendorStock[item]
		T.ok(type(at) == "table" and next(at) ~= nil, "item " .. item .. ": stock at its sellers")
		T.ok(type(ns.VendorStockFloor and ns.VendorStockFloor[item]) == "number", "item " .. item .. ": limited at every seller")
	end
	-- (FINDINGS' spec values: the most over builds, not the newest window.)
	local S = ns.VendorStock or {}
	T.eq(S[6303] and S[6303][8931], 5, "Raw Slitherskin Mackerel at vendor 8931: 5")
	T.eq(S[10940] and S[10940][4617], 4, "Strange Dust at Thaddeus Webb: 4 (builds 3/4/3/3/4)")
	T.eq(S[10938] and S[10938][4617], 2, "Lesser Magic Essence at Thaddeus Webb: 2 (its newest window: 1)")
	-- Every route guide on both sides: a material any recorded seller limits is 'unlimited' only with a
	-- seller of that side that has no limit.
	local Calc = w.Calc
	local wrong = {}
	for _, side in ipairs({ "A", "H" }) do
		w.side = side
		Calc.Forget()
		for _, line in ipairs(LINES) do
			local guide = w.RD.Build(line)
			for _, item in ipairs(ALWAYS_LIMITED) do
				local info = guide.items[item]
				if info and info.unlimited then wrong[#wrong + 1] = side .. ":" .. line .. ":" .. item end
				if info and info.vendor and type(info.stock) ~= "number" and #wrong < 40 then
					wrong[#wrong + 1] = side .. ":" .. line .. ":" .. item .. " (no stock)"
				end
			end
			for item, info in pairs(guide.items) do
				if info.unlimited and S[item] then
					local free = false
					for _, v in ipairs(ns.VendorSellers[item] or {}) do
						local f = v.faction
						if (not f or f == side or f == "N") and type(Calc.SellerStock(item, v.npc)) ~= "number" then free = true end
					end
					if not free then wrong[#wrong + 1] = side .. ":" .. line .. ":" .. item .. " (unlimited, every seller limited)" end
				end
			end
		end
	end
	T.eq(#wrong, 0, "no limited material marked unlimited: " .. table.concat(wrong, ", "))
end)

T.case("T-STOCK: Cooking 1-300, no Fishing, vendor prices only: one visit's raw fish, the rest unpriced", function()
	for _, side in ipairs({ "H", "A" }) do
		local w = Cooking(side)
		RealPrices(w)
		local plan = w.Route.Solve(185)
		T.ok(plan and #plan.steps > 0, side .. ": a route")
		local Calc = w.Calc
		for _, item in ipairs(RAW_FISH) do
			local n, src = Bought(plan, item)
			if n > 0 then
				-- (Every fish seller holds 5 a visit: FINDINGS, 97 of 97 pairs; no restock assumed.)
				local c, exact, _, how = Calc.PlanCost(item, n)
				T.ok(n <= 5 or not (c and exact and how == "vendor"), side .. " fish " .. item .. ": " .. n
					.. " bought, never all at the vendor's price (got " .. tostring(c) .. " " .. tostring(how) .. ")")
				T.ok(src.any, side .. " fish " .. item .. ": its steps say where the units come from")
				T.ok(src.vendor <= 5, side .. " fish " .. item .. ": at most one visit's 5 from the vendor (got " .. src.vendor .. ")")
				T.eq(src.vendor + src.ah + src.none, n, side .. " fish " .. item .. ": every bought unit has a source")
				T.eq(src.ah, 0, side .. " fish " .. item .. ": no Auction House price, none from it")
			end
		end
		-- The steer price past the stock: none (the solver's UNKNOWN_PRICE), never the vendor's.
		T.eq(Calc.RoutePrice(6303), nil, side .. ": Raw Slitherskin Mackerel steers with no price past 5")
	end
end)

T.case("T-STOCK with Auction House prices: 5 from the vendor, the rest at the Auction House", function()
	local w = Cooking("H")
	local ah = {}
	for _, item in ipairs(RAW_FISH) do ah[item] = 100 end
	RealPrices(w, ah)
	local Calc = w.Calc
	local unit = Calc.Vendor(6303)
	T.ok(unit and unit < 100, "the vendor is cheaper (" .. tostring(unit) .. ")")
	T.eq(Calc.VendorStock(6303), 5, "one visit: 5")
	local c, exact, _, how = Calc.PlanCost(6303, 50)
	T.eq(c, math.floor(5 * unit + 45 * 100 + 0.5), "50 cost 5 at the vendor's price and 45 at the Auction House's")
	T.eq(exact, false, "an Estimate (the Auction House part)")
	T.eq(how, "auction", "past the stock: the Auction House")
	T.eq(Calc.PlanCost(6303, 5), math.floor(5 * unit + 0.5), "5 fit in one visit: the vendor's price")
	T.eq(Calc.RoutePrice(6303), 100, "the solver steers by the unit past the stock")
	local plan = w.Route.Solve(185)
	for _, item in ipairs(RAW_FISH) do
		local n, src = Bought(plan, item)
		if n > 5 then
			T.eq(src.vendor, 5, "fish " .. item .. ": 5 from the vendor")
			T.eq(src.ah, n - 5, "fish " .. item .. ": the rest at the Auction House")
		end
	end
end)

T.case("the steer: every material at the Auction House, fish dearer there: the route moves off vendor fish", function()
	-- (Cooking's materials at 60c, raw fish at 100c on the Auction House and 20c at a vendor that holds 5.
	-- v5.6.1 planned 170 raw fish, all at the vendor's 20c; past 5 a fish costs 100c, so the cheaper
	-- recipes win.)
	local w = Cooking("H")
	local ah = {}
	for _, data in pairs(w.ns.Recipes) do
		if data[1] == 185 then for i = 1, #data[3], 2 do ah[data[3][i]] = 60 end end
	end
	for _, item in ipairs(RAW_FISH) do ah[item] = 100 end
	RealPrices(w, ah)
	local plan = w.Route.Solve(185)
	local fish = 0
	for _, item in ipairs(RAW_FISH) do fish = fish + Bought(plan, item) end
	T.ok(fish <= 5 * #RAW_FISH, "raw fish planned: " .. fish .. " (one visit's 5 of each at most)")
end)

T.case("the route page: Vendor Has 5, then an Auction House row for the rest", function()
	local w = Cooking("H")
	local ah = {}
	for _, item in ipairs(RAW_FISH) do ah[item] = 100 end
	RealPrices(w, ah)
	local ns = w.ns
	PG.Doc(ns)
	ns.Tips = { LineName = function() return "Cooking" end }
	PG.Load(ns, "RoutePage.lua")
	local plan = w.Route.Solve(185)
	local st = w.Route.Step(185)
	T.ok(plan and st, "a route and its step")
	local fish
	for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do
		for _, item in ipairs(RAW_FISH) do if m[1] == item then fish = item end end
	end
	T.ok(fish ~= nil, "the first step uses a raw fish")
	local need = st.all.need[fish] - (st.all.have[fish] or 0)
	T.ok(need > 5, "it needs more than one visit's 5 (" .. tostring(need) .. ")")
	local d = PG.NewDoc()
	ns.RoutePage.Draw(d, { redraw = function() end }, 185)
	local at, vendorRow
	for i, e in ipairs(d.items) do
		if e.kind == "row" and e.left == "Vendor Has 5" then at, vendorRow = i, e end
	end
	T.ok(vendorRow ~= nil, "a Vendor Has 5 row")
	T.eq(vendorRow and vendorRow.right, "5", "5 from the vendor, alone on the right")
	local nextRow = at and d.items[at + 1]
	T.eq(nextRow and nextRow.left, "Auction House", "then the Auction House row")
	T.eq(nextRow and nextRow.right, tostring(need - 5), "the rest on the right")
	T.ok(not d:Find("Vendor Has 5 (Max Qty Unknown)"), "a recorded seller: no (Max Qty Unknown)")
end)

T.case("(Max Qty Unknown): a seller nobody recorded, of a material every recorded seller limits", function()
	local w = RW.World{ side = "A", line = 185, skill = 40, max = 75, professions = { { 185, 40, 75 } } }
	local Calc = w.Calc
	-- (Lesser Mana Potion 3385: Balai Lok'Wein 13476 recorded at 3; Dewin Shimmerdawn 1453 never recorded.)
	local n, guess = Calc.SellerStock(3385, 13476)
	T.eq(n, 3, "the recorded seller: 3")
	T.eq(guess, false, "recorded: no guess")
	n, guess = Calc.SellerStock(3385, 1453)
	T.eq(n, 3, "the unrecorded seller: the smallest seen elsewhere, 3")
	T.eq(guess, true, "a guess")
	T.eq(Calc.SellerStock(159, 151), false, "Refreshing Spring Water at Brog Hamfist: seen without a limit")
	n, guess = w.ns.Can.Stock(3385)
	T.eq(n, 3, "Can.Stock: one visit to the vendor Calc.Vendor names (Dewin Shimmerdawn, Alliance)")
	T.eq(guess, true, "and it is a guess")
	-- The material row's words (Pages.SourceWord, the Queue and Recipe pages).
	local ns = w.ns
	PG.Doc(ns)
	ns.API = setmetatable({}, { __index = function() return function() end end })
	PG.Load(ns, "Shop.lua")
	ns.Tips = { LineName = function(l) return RW.NAME[l] or tostring(l) end }
	ns.Craft = { Count = function() return 0 end, Will = function(_, k) return k end, Making = function() return nil end }
	ns.Calc.Stale = function() return false end
	PG.Load(ns, "Pages.lua")
	T.eq(ns.Pages.SourceWord(3385, "vendor"), "Vendor Has 3 (Max Qty Unknown)", "the row says the guess")
	T.eq(ns.Pages.SourceWord(6303, "vendor"), "Vendor Has 5", "a recorded seller: just the stock")
	T.eq(ns.Pages.SourceWord(159, "vendor"), "Vendor", "no limit: Vendor")
	-- The route page's row too.
	PG.Load(ns, "RoutePage.lua")
	local d = PG.NewDoc()
	w.Route.Get = function()
		return { line = 185, skill = 40, cap = 75, target = 75, mode = "buy", solvedAt = 1, visits = {}, ranks = {},
			total = { cost = 0, training = 0, unpriced = 0, old = 0, exact = false, toSkill = 75, toBuy = 0 },
			steps = { { spell = 7752, from = 40, to = 60, crafts = 10, perCraft = { mats = { { 3385, 1 } }, unpriced = {}, old = {} },
				all = { cost = 0, need = { [3385] = 10 }, have = {}, gather = {}, src = { [3385] = { vendor = 3, ah = 7 } } } } } }
	end
	w.Route.Step = function() return w.Route.Get().steps[1] end
	ns.RoutePage.Draw(d, { redraw = function() end }, 185)
	local row = d:Find("Vendor Has 3 (Max Qty Unknown)")
	T.ok(row ~= nil, "the route's row: Vendor Has 3 (Max Qty Unknown)")
	T.eq(row and row.right, "3", "3 from that vendor")
	T.eq(d:Find("Auction House") and d:Find("Auction House").right, "7", "the rest at the Auction House")
end)

-- Engineering 1-300 (phase-8 check, 2026-12-16): limited goods the line makes (Rough and Coarse
-- Blasting Powder, Copper and Bronze Tube: EG Link stock 1-4 a visit) are prep now (RouteData: not
-- unlimited). What that changes: a powder an earlier step of the route makes feeds the later step
-- that uses it, never bought again (v5.6.1 bought 9 Rough Blasting Powder after step 1 made 20, and
-- 12 Coarse after step 5 made 11); a made material is only ever one a step of the route makes; what
-- is still bought past a vendor's one visit is at the Auction House's price.
T.case("Engineering: the route's own powders feed its later steps; nothing made that no step makes", function()
	for _, side in ipairs({ "A", "H" }) do
		local w = RW.World{ side = side, line = 202, skill = 1, max = 300, level = 60 }
		for spell in pairs(w.ns.AutomaticRecipes) do if w.ns.Recipes[spell][1] == 202 then w.Know(spell) end end
		-- (An Auction House price for every material: twice the vendor's, else 50 silver.)
		local ah = setmetatable({}, { __index = function(_, item)
			local v = w.Calc.Vendor(item)
			return v and v * 2 or 5000
		end })
		RealPrices(w, ah)
		local plan = w.Route.Solve(202)
		T.ok(plan and #plan.steps > 10, side .. ": a route to 300")
		local makes = {}
		for _, st in ipairs(plan.steps) do
			local data = w.ns.Recipes[st.spell]
			local out = data and data[4]
			if type(out) == "table" then makes[out[1]] = (makes[out[1]] or 0) + (st.crafts or 0) end
		end
		for _, st in ipairs(plan.steps) do
			for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do
				if m[3] then T.ok((makes[m[1]] or 0) > 0, side .. ": made " .. m[1] .. " is made by a step of the route") end
			end
		end
		-- Rough Blasting Powder (4357): step 3918 makes it before 3919 uses it.
		T.ok((makes[4357] or 0) > 0, side .. ": the route makes Rough Blasting Powder")
		local n = Bought(plan, 4357)
		T.eq(n, 0, side .. ": Rough Blasting Powder never bought (the route makes more than its later step uses)")
		-- Coarse Blasting Powder (4364): what the route makes counts first; only the rest is bought.
		local need = 0
		for _, st in ipairs(plan.steps) do
			for _, m in ipairs(st.perCraft and st.perCraft.mats or {}) do
				if m[1] == 4364 then need = need + m[2] * (st.crafts or 0) end
			end
		end
		local bought = Bought(plan, 4364)
		T.ok(bought <= math.max(0, need - (makes[4364] or 0)), side .. ": Coarse Blasting Powder bought only past what the route makes ("
			.. bought .. " of " .. need .. ", made " .. tostring(makes[4364]) .. ")")
		-- A tube bought past one visit: the Auction House's price steers, never the vendor's.
		T.eq(w.Calc.RoutePrice(4371), ah[4371], side .. ": Bronze Tube steers at the Auction House's price past the stock")
	end
end)

return T.done()
