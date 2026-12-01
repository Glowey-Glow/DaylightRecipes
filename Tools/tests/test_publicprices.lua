-- Prices.lua reads Daylight UI's Auction House prices through its public DaylightUI.AuctionPrices
-- (API.md "Auction House prices": Shown, Offer, ScannedAt, 1.15/1.18) and hears its
-- "AuctionPricesChanged" from API 1.15; its module's own tables only when that isn't there. Both
-- ways give the same answers over the same store. Here on a stand-in shaped by API.md; checked on
-- Daylight UI 2.5.4's real Auction House module (Store, Items, Bridge.lua) in the validation run of
-- 2026-11-30.
-- luacheck: globals DaylightUI
-- luacheck: read globals T NS GAME Fire
local Prices = NS.Prices
local now = GAME.clock
local ITEMS = {
	["2589"] = { m = 120, t = now - 3600, q = 40 },
	["2592"] = { m = 900, t = now - 20 * 3600, q = 0 },
	["2996"] = { m = 55, t = now - 20 * 86400, q = 3 },
	["2770"] = { m = 77, t = now - 10, q = 9 },
	["2771"] = { m = 88, t = now - 7200, q = 2 },
}
local LAST = now - 10
local function item(key) return ITEMS[key] end
local Store = {
	Min = function(_, k) local i = item(k) return i and i.m end,
	SeenAt = function(_, k) local i = item(k) return i and i.t end,
	Qty = function(_, k) local i = item(k) return i and i.q end,
	Seen = function(_, k) local i = item(k) return i and { min = i.m, t = i.t, q = i.q } end,
	Count = function() return 5 end,
	LastAt = function() return LAST end,
	Lows = function() return nil end,
}
local heard = {}
local mns = {
	Ruleset = { Key = function() return "rules" end },
	Store = Store,
	On = function(name, fn) heard[name] = fn end,
}
-- API.md's AuctionPrices, over the same store: Shown = the last sighting's lowest and when; Offer's
-- third answer = how many were up; ScannedAt = when anything was last seen. (Item answers a market
-- price after 12 hours, which must not be what Recipes reads: it is a number nobody saw.)
local calls = 0
local P = {
	Shown = function(id) calls = calls + 1 local i = item(tostring(id)) if not i then return nil, nil, true end return i.m, i.t, true end,
	Offer = function(id) calls = calls + 1 local i = item(tostring(id)) if not i then return nil end return 999999, i.t, i.q end,
	ScannedAt = function() calls = calls + 1 return LAST end,
	Item = function() calls = calls + 1 return 999999, now end,
}
local fired = {}
DaylightUI = {
	API = { major = 1, minor = 18 },
	On = function(name, fn) fired[name] = fn end,
	GetModule = function(_, name) return name == "AuctionHouse" and { enabled = true, ns = mns } or nil end,
}
local book = NS.Store.PriceBook and NS.Store.PriceBook()
if book and book.items then
	book.items[2770] = { p = 70, t = now - 500 }
	book.items[2771] = { p = 66, t = now - 60, q = 1 }
end
local ids = { 2589, 2592, 2996, 2770, 2771, 12345 }
local function snap()
	if NS.Calc and NS.Calc.Forget then NS.Calc.Forget() end
	local out = {}
	for _, id in ipairs(ids) do
		out[#out + 1] = table.concat({ id, tostring(Prices.Get(id)), tostring(Prices.Age(id)), tostring(Prices.Quantity(id)) }, "/")
	end
	out[#out + 1] = "daylight=" .. tostring(Prices.Daylight())
	out[#out + 1] = "at=" .. tostring(Prices.DaylightAt())
	out[#out + 1] = "has=" .. tostring(Prices.Has())
	return table.concat(out, " | ")
end

T.case("the public table read, the same answers as the module's own tables", function()
	DaylightUI.AuctionPrices = nil
	calls = 0
	local internal = snap()
	T.eq(calls, 0, "no public call without it")
	DaylightUI.AuctionPrices = P
	local public = snap()
	T.ok(calls > 0, "read through AuctionPrices (" .. calls .. " calls)")
	T.eq(public, internal, "identical")
	T.ok(public:find("2589/120/", 1, true) ~= nil, "the sighting's lowest, not Item's market price: " .. public)
	T.ok(public:find("2589/120/3600/40", 1, true) ~= nil, "its count from Offer")
	Store.Count = nil
	T.eq(Prices.Has(), true, "its count not reachable: ScannedAt says it saw something")
	Store.Count = function() return 5 end
	DaylightUI.ahMogul = true
	calls = 0
	snap()
	T.eq(calls, 0, "DaylightMogul owns the house: not read")
	DaylightUI.ahMogul = nil
end)

T.case("API 1.15 and later: hears AuctionPricesChanged, not the module's own event", function()
	Fire("PLAYER_LOGIN")
	T.ok(fired.AuctionPricesChanged ~= nil, "listening on DaylightUI.On('AuctionPricesChanged')")
	T.eq(heard.PricesChanged, nil, "the module's own PricesChanged left alone")
end)

DaylightUI = nil
return T.done()
