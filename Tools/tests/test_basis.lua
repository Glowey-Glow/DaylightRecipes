-- Price Basis (owner item 3, decisions D1-D3, 2026-12-09): one setting, Median (14 days) /
-- Lowest Posting / 7-Day Average, that every Auction House cost and sale is worked out at, with no
-- blend around it; a basis short of Price Days' days uses the other one and says so; the count of
-- items it covers (the warning when one is picked); Price Days 2/3/5/7 over 14 days (P1); the
-- plain note when too few days back a verdict (D2); Deposit at the player's own duration (P4);
-- steps that don't cover a purchase are an Estimate ("stale", P10). On the real Calc.lua,
-- Prices.lua and API.lua (mocks_prices.lua).
-- luacheck: globals C_AuctionHouse C_CVar AUCTION_DURATION_ONE AUCTION_DURATION_TWO AUCTION_DURATION_THREE
-- luacheck: read globals T ADDON_ROOT
-- luacheck: globals GAME
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local DAY = PW.DAY
local MAT, PRODUCT, DUST = 2589, 2575, 10940
local RECIPES = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 2 }, { PRODUCT, 1 } } }
local function today() return math.floor(GAME.clock / DAY) end

-- Lows 100 (12 days ago), 200 (5 days ago), 900 (today), and a lowest posting now of 150: median
-- 200 (14 days), 7-day average 550 (200 and 900), lowest 150.
local function World(o)
	o = o or {}
	local w = PW.World({ recipes = RECIPES, known = { [500] = true }, settings = o.settings,
		items = { [PRODUCT] = { sell = 0 }, [MAT] = {} } })
	w.Day(PRODUCT, 100, today() - 12, 40)
	w.Day(PRODUCT, 200, today() - 5, 40)
	w.Day(PRODUCT, 900, today(), 40)
	w.Day(MAT, 10, today() - 12, 40)
	w.Day(MAT, 30, today() - 5, 40)
	w.Day(MAT, 20, today(), 40)
	local book = w.ns.Store.PriceBook()
	book.items[PRODUCT] = { p = 150, t = GAME.clock - 60, q = 40 }
	book.items[MAT] = { p = 25, t = GAME.clock - 60, q = 40 }
	w.Calc.Forget()
	return w
end

local function ahRoute(w)
	for _, r in ipairs(w.Calc.Worth(500).routes) do if r.label == "Auction House" then return r end end
end

T.case("each basis: median 200, lowest 150, 7-day average 550", function()
	local w = World()
	local c, how, short = w.Calc.Basis(PRODUCT)
	T.eq(c, 200, "Median (the default): the median of 14 days' lows")
	T.eq(how, "median", "said which")
	T.eq(short, false, "not short: 3 days")
	w.settings.priceBasis = "lowest"
	w.Calc.Forget()
	T.eq((w.Calc.Basis(PRODUCT)), 150, "Lowest Posting: the price now")
	w.settings.priceBasis = "average"
	w.Calc.Forget()
	local avg, how1, sh = w.Calc.Basis(PRODUCT)
	T.eq(sh, true, "7-Day Average: 2 days in the last 7 of 3 asked: short")
	T.eq(avg, 150, "so the lowest posting stands in")
	T.eq(how1, "lowest", "and says so")
	w.settings.profitDays = 2
	w.Calc.Forget()
	local avg2, how2, sh2 = w.Calc.Basis(PRODUCT)
	T.eq(avg2, 550, "Price Days 2: the mean of the last 7 days' lows (12 days ago left out)")
	T.eq(how2, "average", "said")
	T.eq(sh2, false, "not short")
end)

T.case("the sale and the cost are the basis itself (no blend: D3)", function()
	local w = World()
	-- Median: the sale 200 x 0.95 = 190; materials 2 x median 20 = 40.
	local r = ahRoute(w)
	T.eq(r.value, 190, "the sale at the median (the old blend said min(150, 200) = 143)")
	T.eq(r.cost, 40, "the cost at the median (the old blend said max(25, 20) x 2 = 50)")
	T.eq((w.Calc.PlanCost(MAT, 3)), 60, "PlanCost: 3 x 20")
	w.settings.priceBasis = "lowest"
	w.Calc.Forget()
	r = ahRoute(w)
	T.eq(r.value, 143, "Lowest Posting: 150 x 0.95")
	T.eq(r.cost, 50, "materials at 25")
	T.eq(w.Calc.SaleUnit(PRODUCT), 150, "SaleUnit follows the basis")
	T.eq(w.API.PriceInfo(PRODUCT).basisHow, "lowest", "the API's PriceInfo says it")
end)

T.case("short: Median with one day uses the lowest posting; Lowest with none uses the median", function()
	local w = PW.World({ recipes = RECIPES, settings = {} })
	w.Own(PRODUCT, 150, 60, 10)
	local c, how, short = w.Calc.Basis(PRODUCT)
	T.eq(c, 150, "1 day: the lowest posting stands in")
	T.eq(how, "lowest", "said")
	T.eq(short, true, "short")
	local info = w.Calc.PriceInfo(PRODUCT)
	T.eq(info.basisShort, true, "PriceInfo carries it")
	-- Lowest picked, its price over three days old: the median of the history.
	local w2 = World({ settings = { priceBasis = "lowest" } })
	w2.ns.Store.PriceBook().items[PRODUCT].t = GAME.clock - 4 * DAY
	w2.Calc.Forget()
	local c2, how2, short2 = w2.Calc.Basis(PRODUCT)
	T.eq(c2, 200, "no price from the last 3 days: the median")
	T.eq(how2, "median", "said")
	T.eq(short2, true, "short")
end)

T.case("fresh price steps keep costs Exact whatever the basis", function()
	local w = World({ settings = { priceBasis = "average", profitDays = 2 } })
	w.Prices.Steps = function(id) if id == MAT then return { at = GAME.clock, list = { { q = 5, p = 12 } } } end end
	w.Calc.Forget()
	local copper, exact, grade = w.Calc.PlanCost(MAT, 2)
	T.eq(copper, 24, "the steps' price")
	T.eq(exact, true, "Exact")
	T.eq(grade, "exact", "graded exact")
	-- P10: steps that don't cover n: the rest at the dearest step, an Estimate.
	local c2, ex2, g2 = w.Calc.PlanCost(MAT, 8)
	T.eq(c2, 96, "8 at 12")
	T.eq(ex2, false, "not exact")
	T.eq(g2, "stale", "graded stale (was fresh)")
end)

T.case("SetBasis: from a pick only, a bad key refused, the kept answers dropped", function()
	local w = World()
	local v = w.Calc.version
	T.eq(w.Calc.SetBasis("bogus"), false, "not a basis: refused")
	T.eq(w.settings.priceBasis, nil, "not saved")
	T.eq(w.Calc.SetBasis("average"), true, "saved")
	T.eq(w.settings.priceBasis, "average", "written")
	T.ok(w.Calc.version > v, "Calc.version moved (Profit's kept search re-keys on it)")
	T.eq(w.API.Basis(), "average", "the API reads it")
	T.eq(w.API.SetBasis("lowest"), true, "the API sets it")
	T.eq(w.API.minor, 2, "API minor 2")
	local keys = {}
	for _, c in ipairs(w.API.BasisChoices()) do keys[#keys + 1] = c.key .. "=" .. c.label end
	T.eq(table.concat(keys, ","), "median=Median,lowest=Lowest Posting,average=7-Day Average", "choices, each fits (<=15)")
	w.settings.priceBasis = "weird"
	T.eq(w.Calc.BasisKey(), "median", "a saved value that isn't one reads as Median")
end)

T.case("P1: Price Days 2/3/5/7 of 14; WorthIt passes days with 3 days in 14", function()
	local w = World()
	local f
	for _, c in ipairs(w.Calc.FLOORS) do if c.field == "days" then f = c end end
	T.eq(table.concat(f.choices, ","), "2,3,5,7", "the choices")
	T.eq(f.default, 3, "default 3")
	local _, fails, v = w.Calc.WorthIt(500)
	local days = false
	for _, x in ipairs(fails) do if x == "days" then days = true end end
	T.eq(days, false, "3 days in 14 (1 in the last 7): days pass")
	T.eq(v.days, 3, "said")
	T.eq(v.need, 3, "and what Price Days asks")
end)

T.case("D2: a verdict with too few Price Days says so plainly", function()
	local w = PW.World({ recipes = RECIPES, known = { [500] = true }, items = { [PRODUCT] = { sell = 0 } },
		vendors = { [MAT] = 10 } })
	w.Own(PRODUCT, 1000, 60, 10)
	local v = w.Calc.Verdict(500)
	T.eq(v.word, "Under Profit Floors", "under the floors")
	T.eq(v.note, "Price Days: 1 of 14", "with the days that back it")
	T.eq(w.Calc.DataNote(0, 3), "No Price History", "none at all")
	T.eq(w.Calc.DataNote(3, 3), nil, "enough: no note")
	T.eq(w.Calc.DataNote(nil, 3), nil, "a vendor's price: no note")
	local w2 = World()
	T.eq(w2.Calc.Verdict(500).note, nil, "3 of 3: no note")
end)

T.case("the count of items a basis covers, a slice a frame, then it stops", function()
	local w = World({ settings = { priceBasis = "average" } })
	w.ns.state.line = 197
	local got
	T.eq(w.Calc.BasisCoverage(function(r) got = r end), true, "started")
	T.eq(got, nil, "nothing counted in the call")
	w.Updates()
	T.ok(got ~= nil, "told when done")
	T.eq(got.total, 2, "the open profession's product and material")
	T.eq(got.short, 2, "both short of 3 days in the last 7")
	T.eq(got.none, 0, "none unpriced")
	T.eq(w.Calc.Coverage(), got, "kept while it holds")
	local lines = w.Calc.CoverageLines(got)
	T.eq(lines[1], "7-Day Average: 2 of 2 items lack 3 days of prices; they use Lowest Posting.", "the chat line")
	w.Calc.SetBasis("median")
	T.eq(w.Calc.Coverage(), nil, "another basis: no longer holds")
	local frames = 0
	for _, f in ipairs(w.frames) do if f:GetScript("OnUpdate") and f:IsShown() then frames = frames + 1 end end
	T.eq(frames, 0, "nothing left running")
end)

-- R3-COV-1: a vendor-sold material (thread, flux, vials) and a product that binds when made never
-- have an Auction House price, and no scan can give them one: they aren't counted, so "Scan the
-- Auction House." is said only of what a scan can price.
T.case("R3-COV-1: the coverage count leaves out vendor-sold and bind-on-pickup items", function()
	local THREAD, BOP, PLAIN, BOPMAT = 2320, 7000, 7001, 7002
	local R = {
		[500] = { 197, { 1, 10, 20, 30 }, { MAT, 2, THREAD, 1 }, { PRODUCT, 1 } },
		[501] = { 197, { 1, 10, 20, 30 }, { THREAD, 1, BOPMAT, 1 }, { BOP, 1 } },
		[502] = { 197, { 1, 10, 20, 30 }, { THREAD, 1 }, { PLAIN, 1 } },
	}
	local w = PW.World({ recipes = R, known = { [500] = true, [501] = true, [502] = true },
		items = { [PRODUCT] = { sell = 0 }, [MAT] = {}, [PLAIN] = {}, [BOP] = { bind = 1 }, [BOPMAT] = { bind = 1 } },
		vendors = { [THREAD] = 10 } })
	w.Day(PRODUCT, 100, today() - 2, 40)
	w.Day(PRODUCT, 200, today() - 1, 40)
	w.Day(PRODUCT, 300, today(), 40)
	w.Day(MAT, 10, today() - 2, 40)
	w.Day(MAT, 20, today() - 1, 40)
	w.Day(MAT, 30, today(), 40)
	w.Calc.Forget()
	w.ns.state.line = 197
	local got
	w.Calc.BasisCoverage(function(r) got = r end)
	w.Updates()
	T.ok(got ~= nil, "counted")
	T.eq(got.total, 3, "the product, its material and the plain product (not the thread, the bound product or bound material)")
	T.eq(got.none, 1, "only the plain product a scan can price has none")
	T.eq(got.short, 0, "nothing short")
	w.ns.Plural = w.ns.Plural or function(n, one, many) return n == 1 and one or many end
	local lines = w.Calc.CoverageLines(got)
	T.eq(lines[1], "1 item has no price. Scan the Auction House.", "said of the one a scan can price")
	T.eq(#lines, 1, "one line")
	-- R3-COV-NONE: once the whole house has been read (a full scan of ours, or the picked addon's
	-- prices after a visit), an item still never priced isn't posted: no scan clears it, not said.
	w.ns.Store.PriceBook().scanned = GAME.clock - 3600
	w.Calc.Forget()
	got = nil
	w.Calc.BasisCoverage(function(r) got = r end)
	w.Updates()
	T.eq(got.none, 0, "after a full read: the never-priced plain product isn't 'no price'")
	T.eq(got.total, 2, "and not counted")
	T.eq(#w.Calc.CoverageLines(got), 0, "nothing said")
	w.ns.Store.PriceBook().scanned = GAME.clock - 15 * 86400
	w.Calc.Forget()
	w.Calc.BasisCoverage(function(r) got = r end)
	w.Updates()
	T.eq(got.none, 1, "a read over 14 days old: counted again")
	w.ns.Store.PriceBook().scanned = nil
	w.ns.Store.PriceBook().sighted = GAME.clock - 60
	w.Calc.Forget()
	w.Calc.BasisCoverage(function(r) got = r end)
	w.Updates()
	T.eq(got.none, 0, "the picked addon's prices read after a visit count as a read")
end)

-- TEXT-NOLOW: the line for an addon with no lowest posting names Daylight UI only while its prices
-- are read (standalone: never).
T.case("TEXT-NOLOW: no Daylight UI in the line without Daylight UI prices", function()
	local w = World()
	local r = { basis = "lowest", total = 1, short = 0, none = 0, noLow = "Auctioneer" }
	w.ns.Gold = nil
	local lines = w.Calc.CoverageLines(r)
	T.eq(lines[1], "Auctioneer has no lowest posting: Glowey's Recipes prices used.", "standalone words")
	w.ns.Prices.Daylight = function() return true end
	T.eq(w.Calc.CoverageLines(r)[1], "Auctioneer has no lowest posting: Glowey's Recipes and Daylight UI prices used.", "with Daylight UI's prices")
end)

-- ADV-5: Use Auction House Prices off: no Auction House number at any basis leaks out of the API.
T.case("ADV-5: Auction House prices off: no basis price from the API", function()
	local w = World()
	w.settings.useAH = false
	w.Calc.Forget()
	T.eq(w.Calc.PriceInfo(PRODUCT), nil, "PriceInfo: nil")
	T.eq(w.Calc.SaleUnit(PRODUCT), nil, "SaleUnit: nil")
	T.eq((w.Calc.Basis(PRODUCT)), nil, "Calc.Basis: nil")
	T.eq((w.API.Basis(PRODUCT)), nil, "API.Basis: nil")
	w.settings.useAH = true
	w.Calc.Forget()
	T.eq((w.API.Basis(PRODUCT)), 200, "on again: the median")
end)

T.case("P4: the deposit asks for the player's own duration, 24 hours when not set", function()
	local w = World()
	local asked
	C_AuctionHouse.CalculateCommodityDeposit = function(_, duration) asked = duration return 300 end
	local cvar
	C_CVar = { GetCVar = function(name) if name == "auctionHouseDurationDropdown" then return cvar end end }
	AUCTION_DURATION_ONE, AUCTION_DURATION_TWO, AUCTION_DURATION_THREE = "2 Hours", "8 Hours", "24 Hours"
	T.eq(w.Calc.Deposit(PRODUCT, 1), 300, "the game's deposit")
	T.eq(asked, 3, "nothing set: 3, the 24 hours (index 2 is 8 hours on this client)")
	cvar = "1"
	w.Calc.Deposit(PRODUCT, 1)
	T.eq(asked, 1, "the sell frame's pick")
	local _, words = w.Calc.Duration()
	T.eq(words, "2 Hours", "in the game's words")
	cvar = "9"
	w.Calc.Deposit(PRODUCT, 1)
	T.eq(asked, 3, "a value out of range: 24 hours")
	C_AuctionHouse.CalculateCommodityDeposit, C_CVar = nil, nil
end)

T.case("disenchanting sells at the basis too", function()
	local w = World({ settings = { priceBasis = "median" } })
	w.Day(DUST, 100, today() - 10)
	w.Day(DUST, 300, today() - 9)
	w.Own(DUST, 500, 60, 5)
	T.eq(w.Calc.SaleUnit(DUST), 300, "the median of 100, 300, 500")
end)

-- TEXT-LEN: every language's Price Basis choice fits a closed dropdown (the house rule: about 15
-- characters, ~108 px; DUI options dropdowns don't size to their text).
T.case("TEXT-LEN: Price Basis choices are at most 15 characters in all six languages", function()
	local long = {}
	for _, lang in ipairs({ "deDE", "esES", "frFR", "koKR", "ruRU", "zhCN" }) do
		local fh = assert(io.open(ADDON_ROOT .. "/Locales/" .. lang .. ".lua", "rb"))
		local src = fh:read("*a")
		fh:close()
		for _, key in ipairs({ "Median", "Lowest Posting", "7-Day Average" }) do
			local v = src:match('\nL%["' .. key:gsub("%-", "%%-") .. '"%] = "([^"\n]*)"')
			T.ok(v ~= nil, lang .. " has " .. key)
			local n = v and select(2, v:gsub("[^\128-\191]", "")) or 0
			if n > 15 then long[#long + 1] = lang .. " " .. key .. " = " .. tostring(v) .. " (" .. n .. ")" end
		end
	end
	T.eq(table.concat(long, "; "), "", "none over 15")
end)

-- Round 6: under the 7-Day Average, an item with history only 8-14 days ago has a valid median but
-- no day in the last 7: its note counts the 7 ("Price Days: 0 of 7"), never "No Price History".
T.case("7-Day Average, no day in the last 7: 'Price Days: 0 of 7', not 'No Price History'", function()
	local w = PW.World({ recipes = RECIPES, known = { [500] = true }, settings = { priceBasis = "average" },
		items = { [PRODUCT] = { sell = 0 }, [MAT] = {} } })
	w.Day(PRODUCT, 100, today() - 12, 40)
	w.Day(PRODUCT, 120, today() - 10, 40)
	w.Day(PRODUCT, 110, today() - 9, 40)
	w.Calc.Forget()
	local info = w.Calc.PriceInfo(PRODUCT)
	T.eq(info and info.usual, 110, "the 14-day median is valid")
	T.eq(info and info.days, 0, "no day in the last 7")
	T.eq(w.Calc.DataNote(info.days, info.need, info.window), "Price Days: 0 of 7", "counted over the 7")
	T.eq(w.Calc.DataNote(0), "Price Days: 0 of 7", "the current basis' window when not said")
	w.settings.priceBasis = "median"
	w.Calc.Forget()
	T.eq(w.Calc.DataNote(0), "No Price History", "Median: none in 14 days is no history")
end)

-- Round 7 (LOC-frFR-gender): French basis names differ in gender ("Prix minimum" is masculine,
-- "Médiane" and "Moyenne" feminine), so "No price at the %s." takes no article right before the
-- name ("Aucun prix à la Prix minimum." was wrong).
T.case("frFR: 'No price at the %s.' puts no gendered article before the basis name", function()
	local fh = assert(io.open(ADDON_ROOT .. "/Locales/frFR.lua", "rb"))
	local src = fh:read("*a")
	fh:close()
	local v = src:match('\nL%["No price at the %%s%."%] = "([^"\n]*)"')
	T.ok(v ~= nil, "frFR has the line")
	for _, art in ipairs({ "la", "le", "l'", "au", "du", "des", "aux" }) do
		T.ok(not (v or ""):find("%f[%a]" .. art .. " %%s"), "no '" .. art .. " %s' in " .. tostring(v))
	end
end)

return T.done()
