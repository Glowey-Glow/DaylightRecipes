-- Fix round 2 (R3-D2-SELLAT, ADV-D2-SELLAT, R3-D2-AVG): owner decision D2 on the recipe page's
-- sell-at lines and the Disenchants Into rows, and Price Days counted over the basis' own window.
-- (From the round 2 tester's adv_d2_pages.lua; the cases after the control are the fix's own.)
-- luacheck: read globals T ADDON_ROOT GAME
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local PG = dofile(ADDON_ROOT .. "/Tools/tests/mocks_page.lua")
local MAT, PRODUCT = 2589, 2575
local RECIPES = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 1 }, { PRODUCT, 1 } } }

local function World(o)
	local w = PW.World({ recipes = RECIPES, known = { [500] = true }, vendors = o.cost and { [MAT] = o.cost } or {},
		items = { [PRODUCT] = { sell = o.sell or 0 } }, settings = o.settings })
	if o.price then
		local lows = {}
		for i = 1, (o.days or 3) do lows[i] = o.price end
		if (o.days or 3) > 0 then w.Days(PRODUCT, lows, o.listed) end
		local book = w.ns.Store.PriceBook()
		book.items[PRODUCT] = { p = o.price, t = GAME.clock - (o.age or 60), q = o.listed }
		w.Calc.Forget()
	end
	local ns = w.ns
	ns.Plural = function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end
	ns.SpellName = function(id) return "Spell " .. id end
	ns.HasData = function() return true end
	PG.Doc(ns)
	PG.Load(ns, "Pages.lua")
	PG.Load(ns, "RoutePage.lua")
	function w.Worth()
		local d = PG.NewDoc()
		ns.Pages.Worth(d, 500)
		return d
	end
	return w
end

local function Dump(d)
	local out = {}
	for _, e in ipairs(d.items) do
		out[#out + 1] = tostring(e.kind) .. ":" .. tostring(e.left or e.text) .. (e.right and (" =" .. PG.Plain(e.right)) or "")
			.. (e.sub and (" [" .. PG.Plain(e.sub) .. "]") or "")
	end
	return table.concat(out, " | ")
end

local function SaysDays(d)
	for _, e in ipairs(d.items) do
		local s = PG.Plain((e.sub or "") .. " " .. (e.text or "") .. " " .. (e.left or ""))
		if s:find("Price Days", 1, true) or s:find("No Price History", 1, true) then return true end
	end
	return false
end

-- A sell-at amount on 1 day of prices, its material unpriced (so no verdict row is drawn): the
-- page still shows "AH Estimate, After the 5% Cut  <amount>". D2: the amount must say that only
-- 1 day backs it.
T.case("ADV-D2-SELLAT: a sell-at amount with no verdict under it still says its Price Days", function()
	local w = World({ price = 20000, days = 1, listed = 20 })
	local d = w.Worth()
	local shown
	for _, e in ipairs(d.items) do if e.kind == "row" and e.left == "AH Estimate, After the 5% Cut" then shown = e end end
	T.ok(shown and shown.right, "the sell-at amount is drawn: " .. Dump(d))
	T.ok(SaysDays(d), "and the page marks it as short on Price Days: " .. Dump(d))
end)

-- Same with a price addon number and NO history at all: "No Price History".
T.case("ADV-D2-SELLAT-0: a sell-at amount with zero history days says No Price History", function()
	local w = World({ price = 20000, days = 0, listed = 20 })
	local d = w.Worth()
	T.ok(SaysDays(d), "marked: " .. Dump(d))
end)

-- Control: with a verdict row (material priced at a vendor), the note is there (implementer's case).
T.case("control: verdict row carries the note", function()
	local w = World({ price = 20000, days = 1, listed = 20, cost = 100 })
	local d = w.Worth()
	T.ok(SaysDays(d), "marked: " .. Dump(d))
end)

-- Price Days 2 with exactly 2 days: Profit per Craft, no note (edge: the new choice 2).
T.case("Price Days 2 of 2: passes, no note", function()
	local w = World({ price = 20000, days = 2, listed = 20, cost = 100, settings = { profitDays = 2 } })
	local d = w.Worth()
	T.ok(not SaysDays(d), "no note: " .. Dump(d))
	T.ok(d:Has("Profit per Craft"), "profit shown: " .. Dump(d))
end)

-- A saved Price Days that's not a choice (a hand-edited or future value): read as the default 3,
-- the note and the floor agree.
T.case("saved Price Days 4 (not a choice): floor and note both 3", function()
	local w = World({ price = 20000, days = 3, listed = 20, cost = 100, settings = { profitDays = 4 } })
	local d = w.Worth()
	local fl = w.Calc.Floors()
	T.eq(fl.days, 3, "floor reads 3")
	T.ok(not SaysDays(d), "3 days: no note: " .. Dump(d))
	T.ok(d:Has("Profit per Craft"), "profit: " .. Dump(d))
end)

local function RowOf(d, left)
	for _, e in ipairs(d.items) do if e.kind == "row" and e.left == left then return e end end
end
local function Count(d, word)
	local n = 0
	for _, e in ipairs(d.items) do
		local s = PG.Plain((e.sub or "") .. " " .. (e.text or ""))
		local at = 1
		while true do
			local i = s:find(word, at, true)
			if not i then break end
			n, at = n + 1, i + 1
		end
	end
	return n
end

T.case("D2: the note is on the sell-at amount's own row, and not said twice under it", function()
	local w = World({ price = 20000, days = 1, listed = 20 })
	local row = RowOf(w.Worth(), "AH Estimate, After the 5% Cut")
	T.ok(row and row.sub and PG.Plain(row.sub):find("Price Days: 1 of 14", 1, true), "on the amount's row: " .. tostring(row and row.sub))
	local w2 = World({ price = 20000, days = 1, listed = 20, cost = 100 })
	local d2 = w2.Worth()
	T.ok(PG.Plain(RowOf(d2, "AH Estimate, After the 5% Cut").sub or ""):find("Price Days: 1 of 14", 1, true), "with a verdict too: " .. Dump(d2))
	T.eq(Count(d2, "Price Days"), 1, "said once on the card: " .. Dump(d2))
end)

T.case("D2: enough Price Days, no note on the sell-at row", function()
	local w = World({ price = 20000, days = 3, listed = 20 })
	local row = RowOf(w.Worth(), "AH Estimate, After the 5% Cut")
	T.ok(row and not (row.sub and PG.Plain(row.sub):find("Price Days", 1, true)), "no note: " .. tostring(row and row.sub))
end)

T.case("D2: a Disenchants Into row's estimate says its Price Days", function()
	local DUST = 10940
	local w = World({ price = 20000, days = 3, listed = 20 })
	w.ns.DisenchantItems = { [PRODUCT] = { 1 } }
	w.ns.DisenchantProfiles = { [1] = { { DUST, 1, 1, 2 } } }
	w.Own(DUST, 500, 60, 10)   -- one day of history
	local d = w.Worth()
	local row = RowOf(d, "Item " .. DUST)
	T.ok(row and row.right and PG.Plain(row.sub or ""):find("Estimate per Disenchant", 1, true), "the estimate's row is drawn: " .. Dump(d))
	T.ok(row and row.sub and PG.Plain(row.sub):find("Price Days: 1 of 14", 1, true), "it says 1 of 14: " .. Dump(d))
	local de = RowOf(d, "Disenchant Estimate, on Average")
	T.ok(de and de.sub and PG.Plain(de.sub):find("Price Days: 1 of 14", 1, true), "the Disenchant amount too: " .. Dump(d))
end)

T.case("R3-D2-AVG: under the 7-Day Average, days older than 7 don't count", function()
	-- 3 days of history, all 8-10 days old: the 14-day count is 3 (the floor), the 7-day one 0.
	local w = World({ price = 20000, days = 0, listed = 20, cost = 100, settings = { priceBasis = "average" } })
	local today = math.floor(GAME.clock / 86400)
	for _, back in ipairs({ 8, 9, 10 }) do w.Day(PRODUCT, 20000, today - back, 20) end
	local info = w.Calc.PriceInfo(PRODUCT)
	T.eq(info.days, 0, "Price Days count the last 7")
	T.eq(info.window, 7, "window 7")
	T.eq(info.days14, 3, "the 14-day count kept for the sure rule")
	local ok, fails = w.Calc.WorthIt(500)
	T.ok(not ok, "the floor fails on days: " .. table.concat(fails, ","))
	local d = w.Worth()
	-- (Round 6, report shortfall 7: history 8-14 days old beside a valid median is not "No Price
	-- History": the row counts the 7.)
	T.ok(PG.Plain(RowOf(d, "AH Estimate, After the 5% Cut").sub or ""):find("Price Days: 0 of 7", 1, true), "the row says it: " .. Dump(d))
	-- Median: the same history is 3 of 14, enough.
	w.settings.priceBasis = "median"
	w.Calc.Forget()
	T.eq(w.Calc.PriceInfo(PRODUCT).days, 3, "median: 3 of 14")
	T.eq(w.Calc.DataNote(2, 3), "Price Days: 2 of 14", "the note's window follows the basis")
	w.settings.priceBasis = "average"
	w.Calc.Forget()
	T.eq(w.Calc.DataNote(2, 3), "Price Days: 2 of 7", "7 under the average")
end)

return T.done()
