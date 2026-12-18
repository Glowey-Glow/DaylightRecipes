-- One price history (Prices.lua, PLAN-FINAL §4.3 and C#5): each item's lowest price of each day,
-- 14 days, on the server's clock; the same day keeps the lower low; Daylight UI's daily lows
-- merged when read; Glowey's Recipes: Profit's old history folded in once (both its layouts);
-- the picked addon's and DaylightMogul's lowest buyouts filed when the Auction House closes (a
-- house reader's once each visit day, P7); old days pruned once a login (P10). And the one usual
-- price (Calc.Usual): the median of the last 14 days' lows, none with fewer than 3 days (D2).
-- On the real Calc.lua, Store.lua and Prices.lua (mocks_prices.lua).
-- luacheck: globals DaylightRecipesProfitDB DaylightMogul DaylightUI
-- luacheck: globals GAME
-- luacheck: read globals T ADDON_ROOT
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local DAY = PW.DAY
local RECIPES = { [100] = { 197, { 1, 10, 20, 30 }, { 2589, 2, 2592, 1 }, { 2996, 1 } } }
local function today() return math.floor(GAME.clock / DAY) end
local function days(h)
	local out = {}
	for _, e in ipairs(h) do out[#out + 1] = (e.day - today()) .. "=" .. e.low end
	return table.concat(out, ",")
end

T.case("a browse at the Auction House files the day's low; the same day keeps the lower", function()
	local w = PW.World({ recipes = RECIPES })
	w.Fire("AUCTION_HOUSE_SHOW")
	PW.browse = { { itemKey = { itemID = 2589 }, minPrice = 120, totalQuantity = 40 } }
	w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
	w.Updates()
	GAME.clock = GAME.clock + 60
	PW.browse = { { itemKey = { itemID = 2589 }, minPrice = 150, totalQuantity = 30 } }
	w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
	w.Updates()
	local h = w.Prices.History(2589)
	T.eq(#h, 1, "one day")
	T.eq(h[1].low, 120, "the lower low of the day stays")
	T.eq(h[1].qty, 40, "with the larger count up")
	T.eq(w.Prices.Get(2589), 150, "while the price now is the latest seen")
	T.eq(w.Prices.History(9999)[1], nil, "an item never seen: no days")
end)

-- (Audit OPT-A-2, 2026-12-17: results were read and saved with the switch off.)
T.case("Use Auction House Prices off: a browse files nothing; on again, it does", function()
	local w = PW.World({ recipes = RECIPES, settings = { useAH = false } })
	w.Fire("AUCTION_HOUSE_SHOW")
	PW.browse = { { itemKey = { itemID = 2589 }, minPrice = 120, totalQuantity = 40 } }
	w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
	w.Updates()
	T.eq(w.Prices.History(2589)[1], nil, "off: no day filed")
	w.settings.useAH = true
	w.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
	w.Updates()
	T.eq(w.Prices.History(2589)[1] and w.Prices.History(2589)[1].low, 120, "on: the day's low filed")
end)

T.case("14 days kept; Daylight UI's lows merged when read, the lower of a day winning", function()
	local w = PW.World({ recipes = RECIPES })
	for i = 16, 0, -1 do w.Day(2589, 100 + i, today() - i) end
	w.Prices.History(2589)
	-- (A new sighting prunes what's past two weeks.)
	w.Own(2589, 90, 0)
	local h = w.Prices.History(2589)
	T.eq(h[1].day, today() - 13, "the oldest day kept: 13 days ago")
	T.eq(#h, 14, "14 days")
	local module = { enabled = true, ns = {
		Ruleset = { Key = function() return "US-PvP" end },
		Store = { Min = function() end, SeenAt = function() end,
			Lows = function() return { today() - 1, 50, today() - 2, 500, today() - 20, 7 } end },
	} }
	DaylightUI = { GetModule = function(_, n) return n == "AuctionHouse" and module or nil end }
	h = w.Prices.History(2589)
	local byDay = {}
	for _, e in ipairs(h) do byDay[e.day - today()] = e end
	T.eq(byDay[-1].low, 50, "Daylight UI's lower low wins its day")
	T.eq(byDay[-1].src, "dui", "said whose")
	T.eq(byDay[-2].low, 102, "ours is lower on that day: ours")
	T.eq(#h, 14, "its day past two weeks is left out")
	DaylightUI = nil
end)

T.case("the usual price: the median of the last 14 days' lows, 3 days needed", function()
	local w = PW.World({ recipes = RECIPES })
	w.Days(2589, { 100, 140 })
	local usual, n = w.Calc.Usual(2589)
	T.eq(usual, nil, "two days: no usual price")
	T.eq(n, 2, "and how many days there are")
	w.Days(2592, { 300, 100, 200 })
	T.eq((w.Calc.Usual(2592)), 200, "three days: their median")
	for _, d in ipairs({ { -14, 1 }, { -12, 90 }, { -8, 95 }, { -3, 100 }, { -2, 120 }, { -1, 110 }, { 0, 130 } }) do
		w.Day(2996, d[2], today() + d[1])
	end
	T.eq((w.Calc.Usual(2996)), 105, "the last 14 days only (14 days ago doesn't count): the middle two's mean")
	T.eq((w.Calc.Usual(2996, 7)), nil, "7 days asked of 14 holding 6: none")
	T.eq((w.Calc.Usual(2996, 6)), 105, "6 asked: there")
	local info = w.Calc.PriceInfo(2592)
	T.eq(info.days, 3, "what's known says the days")
	T.eq(info.usual, 200, "and the usual price")
end)

T.case("P1: scans a week apart still make a usual price (the owner's cadence)", function()
	local w = PW.World({ recipes = RECIPES })
	for _, d in ipairs({ { -12, 120 }, { -8, 100 }, { -1, 110 } }) do w.Day(2589, d[2], today() + d[1]) end
	local usual, n = w.Calc.Usual(2589, 3)
	T.eq(n, 3, "3 days in the last 14 (a 7-day window held 1)")
	T.eq(usual, 110, "their median")
	T.eq(w.Calc.PriceInfo(2589).days, 3, "Price Days counts the 14")
end)

T.case("Profit's old history is folded in once: its first layout and its second", function()
	DaylightRecipesProfitDB = { market = { ["US-PvP"] = {
		[2589] = { today() - 3, 100, 12, today() - 2, 110, 9 },
	} } }
	local w = PW.World({ recipes = RECIPES })
	T.eq(days(w.Prices.History(2589)), "-3=100,-2=110", "triples: day, price, listed")
	T.eq(w.Prices.History(2589)[1].qty, 12, "its count kept")
	T.ok(DaylightRecipesDB.historyFolded ~= nil, "marked folded")
	-- (Read only: Profit's own saved data is left as it was.)
	T.eq(#DaylightRecipesProfitDB.market["US-PvP"][2589], 6, "Profit's data untouched")
	-- A second login: not folded again.
	DaylightRecipesProfitDB.market["US-PvP"][2589] = { today() - 1, 5, 1 }
	T.eq(w.Prices.FoldProfit(), false, "only once")
	T.eq(days(w.Prices.History(2589)), "-3=100,-2=110", "nothing new")
	DaylightRecipesProfitDB = { marketV = 2, market = { ["US-PvP"] = { [2592] = { today() - 4, 70, today() - 1, 80 } } } }
	local w2 = PW.World({ recipes = RECIPES })
	T.eq(days(w2.Prices.History(2592)), "-4=70,-1=80", "pairs: day, price")
	DaylightRecipesProfitDB = nil
	local w3 = PW.World({ recipes = RECIPES })
	T.eq(DaylightRecipesDB.historyFolded, nil, "no Profit: nothing marked (folded once it's there)")
	T.ok(w3 ~= nil, "loads")
end)

T.case("DaylightMogul's prices: filed when the Auction House closes, a changed price a new day", function()
	local price = 100
	DaylightMogul = { API = { Price = function(id) if id == 2589 then return price end end } }
	local w = PW.World({ recipes = RECIPES })
	for _, p in ipairs({ 100, 120, 110 }) do
		price = p
		w.Calc.Forget()
		w.Fire("AUCTION_HOUSE_CLOSED")
		w.Updates()
		GAME.clock = GAME.clock + DAY
	end
	GAME.clock = GAME.clock - DAY
	w.Calc.Forget()
	T.eq(days(w.Prices.History(2589)), "-2=100,-1=120,0=110", "three visit days")
	T.eq((w.Calc.Usual(2589)), 110, "a usual price from them")
	-- The same price again on a later visit day: DaylightMogul keeps no age, so it isn't known to be
	-- a new read of the house (R3-P7-MOGUL): no new day.
	GAME.clock = GAME.clock + DAY
	w.Calc.Forget()
	w.Fire("AUCTION_HOUSE_CLOSED")
	w.Updates()
	T.eq(#w.Prices.History(2589), 3, "unchanged on a new day: not filed")
	-- A changed one is.
	price = 105
	w.Calc.Forget()
	w.Fire("AUCTION_HOUSE_CLOSED")
	w.Updates()
	T.eq(#w.Prices.History(2589), 4, "changed: filed")
	-- A second visit the same day: nothing new.
	w.Calc.Forget()
	w.Fire("AUCTION_HOUSE_CLOSED")
	w.Updates()
	T.eq(#w.Prices.History(2589), 4, "the same day again: not filed twice")
	DaylightMogul = nil
end)

T.case("TSM (no age): the same price three visits running is one day", function()
	local w = PW.World({ recipes = RECIPES })
	w.ns.Sources = {
		Get = function(id) if id == 2589 then return 200, nil end end,
		External = function() return { id = "tsm", name = "TradeSkillMaster" } end,
		Busy = function() end, ScanHandedOff = function() return false end,
	}
	for _ = 1, 3 do
		w.Calc.Forget()
		w.Fire("AUCTION_HOUSE_SHOW")
		w.Fire("AUCTION_HOUSE_CLOSED")
		w.Updates()
		GAME.clock = GAME.clock + DAY
	end
	T.eq(#w.Prices.History(2589), 1, "one day filed")
	T.eq((w.Calc.Usual(2589)), nil, "no usual price from one number")
end)

T.case("an addon that gives an age: filed under the day it was seen, up to three days old", function()
	local w = PW.World({ recipes = RECIPES })
	local ages = { [2589] = 2 * DAY, [2592] = 5 * DAY }
	w.ns.Sources = {
		Get = function(id) if ages[id] then return 77, ages[id] end end,
		External = function() return { id = "auctionator", name = "Auctionator", scans = true } end,
		Busy = function() end, ScanHandedOff = function() return true end,
	}
	w.Calc.Forget()
	w.Fire("AUCTION_HOUSE_SHOW")
	w.Fire("AUCTION_HOUSE_CLOSED")
	w.Updates()
	T.eq(days(w.Prices.History(2589)), "-2=77", "two days old: under that day")
	T.eq(#w.Prices.History(2592), 0, "five days old: not filed")
end)

T.case("P8: only lowest buyouts are filed; an addon with none files nothing", function()
	local w = PW.World({ recipes = RECIPES })
	local asked = {}
	local reader = { id = "tsm", name = "TradeSkillMaster", lowKind = "DBMinBuyout" }
	w.ns.Sources = {
		Get = function(id, low)
			asked[#asked + 1] = tostring(low)
			if id ~= 2589 then return nil end
			if low then return reader.lowKind and 90 or nil end
			return 150
		end,
		External = function() return reader end,
		Busy = function() end, ScanHandedOff = function() return false end,
	}
	w.Fire("AUCTION_HOUSE_SHOW")
	w.Fire("AUCTION_HOUSE_CLOSED")
	w.Updates()
	T.eq(days(w.Prices.History(2589)), "0=90", "TSM: its lowest buyout, not its market value")
	T.eq(asked[1], "true", "asked for the lowest kind")
	-- Oribos Exchange (medians only): nothing goes in.
	reader = { id = "oribos", name = "Oribos Exchange" }
	w.Fire("AUCTION_HOUSE_CLOSED")
	w.Updates()
	T.eq(#w.Prices.History(2592), 0, "no lowest kind: nothing filed")
	T.eq(days(w.Prices.History(2589)), "0=90", "and nothing changed")
end)

T.case("P7: an addon that scans files an unchanged lowest buyout each day it read the house; DaylightMogul's minbuyout", function()
	local w = PW.World({ recipes = RECIPES })
	-- (AHDB gives each low's age, its scan's ts: PriceSources.lua. A scan each visit day.)
	local scannedAt = GAME.clock
	w.ns.Sources = {
		Get = function(id, low) if id == 2589 and low then return 80, GAME.clock - scannedAt end end,
		External = function() return { id = "ahdb", name = "AHDB", scans = true, lowKind = "lowest" } end,
		Busy = function() end, ScanHandedOff = function() return true end,
	}
	for _ = 1, 3 do
		scannedAt = GAME.clock - 60
		w.Calc.Forget()
		w.Fire("AUCTION_HOUSE_CLOSED")
		w.Updates()
		GAME.clock = GAME.clock + DAY
	end
	GAME.clock = GAME.clock - DAY
	T.eq(#w.Prices.History(2589), 3, "three days it scanned, the same copper: three days")
	T.eq((w.Calc.Usual(2589)), 80, "a usual price from them")
	-- R3-P7-MOGUL: visits on which it didn't scan (the same age) add no day.
	for _ = 1, 2 do
		GAME.clock = GAME.clock + DAY
		w.Calc.Forget()
		w.Fire("AUCTION_HOUSE_CLOSED")
		w.Updates()
	end
	T.eq(#w.Prices.History(2589), 3, "two visits without a scan: still three days")
	w.ns.Sources = nil
	local kinds = {}
	DaylightMogul = { API = { Price = function(id, kind) kinds[#kinds + 1] = kind if id == 2592 then return 55 end end } }
	local w2 = PW.World({ recipes = RECIPES })
	w2.Fire("AUCTION_HOUSE_CLOSED")
	w2.Updates()
	T.eq(days(w2.Prices.History(2592)), "0=55", "DaylightMogul's filed")
	local mins = 0
	for _, k in ipairs(kinds) do if k == "minbuyout" then mins = mins + 1 end end
	T.ok(mins > 0 and mins == #kinds, "asked only for its minbuyout (" .. table.concat(kinds, ",") .. ")")
	-- R3-P7-MOGUL: DaylightMogul keeps no age; its unchanged number on later visit days may be
	-- from no new scan at all: no new Price Day. A changed number is one.
	for _ = 1, 2 do
		GAME.clock = GAME.clock + DAY
		w2.Calc.Forget()
		w2.Fire("AUCTION_HOUSE_CLOSED")
		w2.Updates()
	end
	T.eq(#w2.Prices.History(2592), 1, "the same minbuyout on two more visit days: still 1 day")
	DaylightMogul.API.Price = function(id) if id == 2592 then return 57 end end
	w2.Calc.Forget()
	w2.Fire("AUCTION_HOUSE_CLOSED")
	w2.Updates()
	T.eq(#w2.Prices.History(2592), 2, "a changed one: 2 days")
	DaylightMogul = nil
end)

T.case("P10: old days of an item never filed again are pruned once a login", function()
	local w = PW.World({ recipes = RECIPES })
	local h = w.Store.HistoryBook()
	h[2589] = { today() - 20, 50, 0, "own", today() - 15, 60, 0, "own", today() - 2, 70, 0, "own" }
	h[2592] = { today() - 30, 50, 0, "own" }
	local shelf = w.Store.HistoryBook(nil, "sighted")
	shelf[2589] = { "tsm", 70, today() - 1 }
	shelf[2592] = { "tsm", 50 }
	shelf[2996] = { "tsm", 50, today() - 20 }
	shelf[2997] = "junk"
	T.eq(w.Prices.Prune(), true, "a sweep to do")
	w.Updates()
	T.eq(#h[2589], 4, "2589 keeps its one recent day")
	T.eq(h[2589][1], today() - 2, "the recent one")
	T.eq(h[2592], nil, "an item left with no days goes")
	T.ok(shelf[2589] ~= nil, "a recent sighting stays")
	-- (The shelf is what stops TSM's unchanged number being filed as a new day: never pruned by age.)
	T.ok(shelf[2592] ~= nil, "one with no day (5.2.0's shape) stays")
	T.ok(shelf[2996] ~= nil, "an old one stays")
	T.eq(shelf[2997], nil, "an entry that isn't one goes")
end)

-- The sighted shelf and TSM (R3 fix round 1, ADV-1): an addon that keeps no age files a number
-- only when it changed. A prune must not drop the shelf's entry, or the same number comes back as
-- a Price Day that never happened.
local function TSMOver(w, item, copper)
	w.ns.Sources = {
		External = function() return { id = "tsm", name = "TradeSkillMaster", scans = false, lowKind = "DBMinBuyout" } end,
		Get = function(id) if id == item then return copper end end,
		HasLow = function() return true end,
		Quantity = function() return nil end,
		ScanHandedOff = function() return false end,
	}
end

T.case("ADV-1: an unchanged TSM price after the update (5.2.0's shelf entry) is not a new Price Day", function()
	local MAT, PRODUCT = 2589, 2575
	local R = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 2 }, { PRODUCT, 1 } } }
	local w1 = PW.World({ recipes = R, known = { [500] = true } })
	w1.Day(PRODUCT, 500, today() - 5)
	w1.ns.Store.HistoryBook(nil, "sighted")[PRODUCT] = { "tsm", 500 }
	local db = DaylightRecipesDB
	local w2 = PW.World({ db = db, recipes = R, known = { [500] = true } })
	w2.Updates()
	T.eq(#w2.Prices.History(PRODUCT), 1, "one day before the visit")
	TSMOver(w2, PRODUCT, 500)
	w2.Prices.Sightings()
	w2.Updates()
	T.eq(#w2.Prices.History(PRODUCT), 1, "TSM's unchanged 500 is not a second Price Day")
	TSMOver(w2, PRODUCT, 480)
	w2.Prices.Sightings()
	w2.Updates()
	T.eq(#w2.Prices.History(PRODUCT), 2, "a changed number is a new day")
end)

T.case("ADV-1b: a TSM number unchanged for over 14 days is not filed again as today", function()
	local MAT, PRODUCT = 2589, 2575
	local R = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 2 }, { PRODUCT, 1 } } }
	local w = PW.World({ recipes = R, known = { [500] = true } })
	w.ns.Store.HistoryBook(nil, "sighted")[PRODUCT] = { "tsm", 500, today() - 15 }
	w.Prices.Prune()
	w.Updates()
	TSMOver(w, PRODUCT, 500)
	w.Prices.Sightings()
	w.Updates()
	T.eq(#w.Prices.History(PRODUCT), 0, "no day for a number unchanged since it was filed")
end)

-- Round 6 (report shortfall 7): 5.2.0 filed the picked addon's price of the kind picked into the
-- history (TSM's Market Value by default, AuctionMaster's market, AHDB's last-scan median,
-- ForeverForge's going rate, Auctioneer's and Oribos Exchange's market value, DaylightMogul's
-- market). From 5.3.0 the history is lowest buyouts only, and the Median reads it. Once, at login
-- (DaylightRecipesDB.lowsOnly): every house's days filed by an addon whose kind was not its lowest
-- buyout go; our own, Daylight UI's, Profit's and a lowest-buyout addon's days stay.
local function LoadSources(w)
	assert(loadfile(ADDON_ROOT .. "/PriceSources.lua"))("DaylightRecipes", w.ns)
end
local function Old52(db, house)
	local t = today()
	db.books = type(db.books) == "table" and db.books or {}
	db.books.history = { [house] = {
		[2589] = { t - 3, 100, 0, "own", t - 2, 500, 0, "tsm", t - 1, 90, 0, "auctionator" },
		[2592] = { t - 4, 700, 0, "auctioneer", t - 3, 710, 0, "oribos", t - 2, 720, 0, "mogul" },
		[2996] = { t - 5, 300, 0, "ahdb", t - 4, 310, 0, "profit", t - 3, 320, 0, "auctionmaster", t - 2, 330, 0, "ffauction" },
	}, ["EU-PvE"] = { [2589] = { t - 2, 999, 0, "tsm" } } }
	return db
end
local function Sources(h)
	local out = {}
	for i = 4, #(h or {}), 4 do out[#out + 1] = h[i] end
	return table.concat(out, ",")
end

T.case("the 5.2.0 market-value days go once at login; lowest buyouts stay", function()
	local db = {}
	local w = PW.World({ db = db, settings = { ahKind_ahdb = "lowest" }, beforeLogin = function(w0)
		LoadSources(w0)
		Old52(DaylightRecipesDB, w0.ns.Store.RealmKey())
	end })
	local h = w.Store.HistoryBook()
	T.eq(Sources(h[2589]), "own,auctionator", "TSM's Market Value day gone; ours and Auctionator's (its lowest) stay")
	T.eq(h[2592], nil, "Auctioneer's, Oribos Exchange's and DaylightMogul's market: all gone, the item with them")
	T.eq(Sources(h[2996]), "ahdb,profit", "AHDB set to its lowest buyout stays; AuctionMaster's market and ForeverForge's going rate go")
	T.eq(w.Store.HistoryBook("EU-PvE")[2589], nil, "every house's book, not only this one's")
	T.ok(DaylightRecipesDB.lowsOnly ~= nil, "marked done")
	-- Once: a 5.3.0 day filed by TSM (its lowest buyout now) is never purged again.
	h[2589][#h[2589] + 1], h[2589][#h[2589] + 2], h[2589][#h[2589] + 3], h[2589][#h[2589] + 4] = today(), 95, 0, "tsm"
	T.eq(w.Prices.PurgeMarket(), false, "a second run does nothing")
	T.eq(Sources(h[2589]), "own,auctionator,tsm", "the 5.3.0 TSM day stays")
	local w2 = PW.World({ db = DaylightRecipesDB, beforeLogin = LoadSources })
	T.eq(Sources(w2.Store.HistoryBook()[2589]), "own,auctionator,tsm", "nor at the next login")
end)

T.case("the purge waits for the price readers; the median no longer reads the market days", function()
	local w = PW.World({ beforeLogin = function(w0) Old52(DaylightRecipesDB, w0.ns.Store.RealmKey()) end })
	T.eq(DaylightRecipesDB.lowsOnly, nil, "no readers known (PriceSources.lua not loaded): not done, nothing lost")
	LoadSources(w)
	T.eq(w.Prices.PurgeMarket(), true, "done once they are")
	local hist = w.Prices.History(2592)
	T.eq(#hist, 0, "Auctioneer's market value no longer a Price Day")
end)

return T.done()
