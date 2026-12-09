-- One price history (Prices.lua, PLAN-FINAL §4.3 and C#5): each item's lowest price of each day,
-- 14 days, on the server's clock; the same day keeps the lower low; Daylight UI's daily lows
-- merged when read; Glowey's Recipes: Profit's old history folded in once (both its layouts);
-- the picked addon's and DaylightMogul's prices filed when the Auction House closes. And the one
-- usual price (Calc.Usual): the median of the last 7 days' lows, none with fewer than 3 days.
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

T.case("the usual price: the median of the last 7 days' lows, 3 days needed", function()
	local w = PW.World({ recipes = RECIPES })
	w.Days(2589, { 100, 140 })
	local usual, n = w.Calc.Usual(2589)
	T.eq(usual, nil, "two days: no usual price")
	T.eq(n, 2, "and how many days there are")
	w.Days(2592, { 300, 100, 200 })
	T.eq((w.Calc.Usual(2592)), 200, "three days: their median")
	for _, d in ipairs({ { -9, 1 }, { -8, 1 }, { -7, 1 }, { -3, 100 }, { -2, 120 }, { -1, 110 }, { 0, 130 } }) do
		w.Day(2996, d[2], today() + d[1])
	end
	T.eq((w.Calc.Usual(2996)), 115, "the last 7 days only (7 to 9 days ago don't count): the middle two's mean")
	T.eq((w.Calc.Usual(2996, 5)), nil, "5 days asked of a week holding 4: none")
	T.eq((w.Calc.Usual(2996, 3)), 115, "3 asked: there")
	local info = w.Calc.PriceInfo(2592)
	T.eq(info.days, 3, "what's known says the days")
	T.eq(info.usual, 200, "and the usual price")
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
	-- The same price again on a later visit: no new day.
	GAME.clock = GAME.clock + DAY
	w.Calc.Forget()
	w.Fire("AUCTION_HOUSE_CLOSED")
	w.Updates()
	T.eq(#w.Prices.History(2589), 3, "unchanged: not filed")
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

return T.done()
