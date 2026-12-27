-- Whose check of prices the Auction House strip may end (ruling 24, 2026-12-26). Profit's Check Prices goes through
-- API.CheckPrices; every answer redraws the strip, and the strip stopped any check that wasn't for the list it shows, or
-- any at all with an empty list. So Profit's ended after the first item.
-- Real: Calc.lua, Prices.lua, Shop.lua (run.py loads them) and API.lua. The test's own: the game's Auction House, which
-- answers a search 0.3 s later while AH.answers is on.
-- luacheck: globals GAME DaylightRecipesDB NS AuctionHouseFrame C_AuctionHouse Enum
-- luacheck: read globals T Fire NewObj ADDON_ROOT C_Timer
local ns = NS
assert(loadfile(ADDON_ROOT .. "/API.lua"))("DaylightRecipes", ns)
local API, Prices, Calc = _G.DaylightRecipes.API, ns.Prices, ns.Calc

-- (Profit's plan buys the first three, the shopping list has the other two.)
local THREAD, VIAL, GEM, CLOTH, ORE = 2320, 3371, 7777, 2589, 2770
GAME.reagents = { [THREAD] = true, [VIAL] = true, [GEM] = true, [CLOTH] = true, [ORE] = true }
local PLAN = { THREAD, VIAL, GEM }

-- ---- the game's Auction House --------------------------------------------------------------------------------------------
local AH = { sent = {}, answers = true, open = false }
C_AuctionHouse = {
	GetNumCommoditySearchResults = function() return 1 end,
	GetCommoditySearchResultInfo = function() return { quantity = 50, unitPrice = 100 } end,
	HasFullCommoditySearchResults = function() return true end,
	IsThrottledMessageSystemReady = function() return true end,
	MakeItemKey = function(itemID) return { itemID = itemID } end,
	GetItemKeyInfo = function() return {} end,
	SendSearchQuery = function(key)
		AH.sent[#AH.sent + 1] = key.itemID
		C_Timer.After(0.3, function()
			if AH.answers and AH.open then Fire("COMMODITY_SEARCH_RESULTS_UPDATED", key.itemID) end
		end)
	end,
}
Enum = { AuctionHouseSortOrder = { Price = 4 } }
Fire("PLAYER_LOGIN")

GAME.npc = NewObj("Frame", "FakeNpcWindow")
GAME.npc.w, GAME.npc.h = 520, 540
AuctionHouseFrame = NewObj("Frame", "AuctionHouseFrame")
AuctionHouseFrame.w, AuctionHouseFrame.h = 800, 538
AuctionHouseFrame.shown = false
AuctionHouseFrame.BuyDialog = NewObj("Frame")
AuctionHouseFrame.BuyDialog.shown = false

local function Close()
	AH.open = false
	AuctionHouseFrame.shown = false
	Fire("AUCTION_HOUSE_CLOSED")
end
-- The Auction House open, with this shopping list (itemID -> how many). answers = false: no search is answered.
local function Open(list, answers)
	if AH.open then Close() end
	Prices.StopCheck()
	T.run(30)
	GAME.clock = GAME.clock + 3600       -- (what an earlier case read is too old)
	GAME.queue, GAME.queueBy, GAME.bags, GAME.removed, GAME.vendorPrice = list, nil, {}, {}, {}
	GAME.db.prices = { ["Realm-A"] = { items = {} } }
	for id in pairs(GAME.reagents) do GAME.db.prices["Realm-A"].items[id] = { p = 100, t = GAME.clock, q = 50 } end
	DaylightRecipesDB = { shop = { vendor = true, auction = true } }
	Calc.Forget()
	AH.answers, AH.open = answers ~= false, true
	AuctionHouseFrame.shown = true
	Fire("AUCTION_HOUSE_SHOW")
	T.run(2)
	AH.sent = {}
end
local function Strip() return _G.DaylightRecipesAHStrip end
local function StripShown() local s = Strip() return s ~= nil and s:IsShown() end
local function Asked() return table.concat(AH.sent, ", ") end
local function Running() return Prices.Checking() ~= nil end
-- The shopping list changes; the strip hears of it as of any bag event.
local function ListNow(list)
	GAME.queue = list
	T.bagEvent()
	T.run(0.5)
end
-- Profit's Check Prices. Answers how often it was told of the end.
local function PlanCheck()
	local ended = { n = 0 }
	T.ok(API.CheckPrices(PLAN, function() ended.n = ended.n + 1 end), "(the plan's check starts)")
	return ended
end
local function ReadsAll(what)
	local ended = PlanCheck()
	T.run(6)
	T.eq(Asked(), table.concat(PLAN, ", "), what .. ": every item of the plan is searched for, once")
	for _, id in ipairs(PLAN) do T.ok(Prices.Steps(id), what .. ": the prices of item " .. id .. " are read") end
	T.eq(Running(), false, what .. ": then the check is over")
	T.eq(ended.n, 1, what .. ": and Profit is told, once")
end

-- ---- Profit's check ---------------------------------------------------------------------------------------------------------
T.case("24 the plan's check with an empty shopping list: all three items", function()
	Open({})
	T.eq(StripShown(), false, "(no strip)")
	ReadsAll("an empty shopping list")
end)

T.case("24 the plan's check with other items on the shopping list: all three items", function()
	Open({ [CLOTH] = 10, [ORE] = 7 })
	T.eq(StripShown(), true, "(the strip is up)")
	ReadsAll("a list of other items")
end)

T.case("24 the plan's check goes on when the shopping list changes under it", function()
	Open({ [CLOTH] = 10, [ORE] = 7 }, false)
	PlanCheck()
	ListNow({ [CLOTH] = 10 })
	T.eq(Running(), true, "one item fewer on the list: it runs")
	ListNow({})
	T.eq(StripShown(), false, "(the list is empty, the strip gone)")
	T.eq(Running(), true, "the list emptied: it runs")
end)

-- ---- the strip's own check --------------------------------------------------------------------------------------------------
T.case("24 the strip's own check, its list unchanged: every item on it", function()
	Open({ [CLOTH] = 10, [ORE] = 7 })
	Strip().main:Click()
	T.run(5)
	T.eq(Asked(), CLOTH .. ", " .. ORE, "both searched for")
	T.eq(Running(), false, "and over")
end)

T.case("24 the strip's own check ends when its list changes", function()
	Open({ [CLOTH] = 10, [ORE] = 7 }, false)
	Strip().main:Click()
	T.run(0.5)
	T.eq(Running(), true, "(it runs)")
	ListNow({ [CLOTH] = 10 })
	T.eq(Running(), false, "an item gone from the list: the check for the old list ends")
	Strip().main:Click()
	T.eq(Running(), true, "(another one)")
	ListNow({})
	T.eq(Running(), false, "the list emptied: it ends")
	T.run(20)
	T.eq(#AH.sent, 2, "nothing more is searched for: one search in each")
end)

-- ---- what ends any ----------------------------------------------------------------------------------------------------------
T.case("24 the strip's Stop ends the plan's check too", function()
	Open({ [CLOTH] = 10, [ORE] = 7 }, false)
	local ended = PlanCheck()
	T.run(0.5)
	T.eq(Strip().main.text:GetText(), "Stop", "while it runs the strip's button says Stop")
	Strip().main:Click()
	T.eq(Running(), false, "pressed: the plan's check ends")
	T.eq(ended.n, 1, "and Profit is told, once")
	T.eq(Strip().main.text:GetText(), "Check Prices", "the button is back to its word")
	T.run(20)
	T.eq(Asked(), tostring(THREAD), "nothing more is searched for")
end)

T.case("24 the strip's Stop ends its own", function()
	Open({ [CLOTH] = 10, [ORE] = 7 }, false)
	Strip().main:Click()
	T.run(0.5)
	T.eq(Strip().main.text:GetText(), "Stop", "(it runs)")
	Strip().main:Click()
	T.eq(Running(), false, "pressed: it ends")
	T.run(20)
	T.eq(Asked(), tostring(CLOTH), "nothing more is searched for")
end)

T.case("24 closing the Auction House ends any check", function()
	Open({ [CLOTH] = 10, [ORE] = 7 }, false)
	local ended = PlanCheck()
	T.eq(Running(), true, "(the plan's runs)")
	Close()
	T.eq(Running(), false, "closed: the plan's check ends")
	T.eq(ended.n, 1, "and Profit is told, once")
	T.run(20)
	T.eq(Asked(), tostring(THREAD), "nothing is searched for in a closed Auction House")
	Open({ [CLOTH] = 10, [ORE] = 7 }, false)
	Strip().main:Click()
	T.eq(Running(), true, "(the strip's runs)")
	Close()
	T.eq(Running(), false, "closed: the strip's own ends")
	T.run(20)
	T.eq(Asked(), tostring(CLOTH), "and searches for nothing more")
end)

if AH.open then Close() end
T.run(30)
DaylightRecipesDB = nil
return T.done()
