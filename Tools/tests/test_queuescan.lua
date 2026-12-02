-- The Queue tab's Auction House line and our own scan (Pages.Prices, Prices.lua): the Scan button is
-- offered only while the Auction House is open, the scan asks the game for the whole house and reads
-- its pages, and the page showing it is drawn again each time that changes: at the Auction House
-- opening, the scan starting and ending, and the Auction House closing (else a Scan button, or
-- "Reading Auction House prices...", would stay on the page after the Auction House is gone).
-- luacheck: globals GAME PRINTS ERRORS DaylightRecipesDB NS C_AuctionHouse Enum
-- luacheck: read globals T Fire
local ns = NS
local Prices = ns.Prices

local AH = { ready = true, sent = 0, more = 0, full = false, results = {} }
C_AuctionHouse = {
	IsThrottledMessageSystemReady = function() return AH.ready end,
	SendBrowseQuery = function() AH.sent = AH.sent + 1 end,
	RequestMoreBrowseResults = function() AH.more = AH.more + 1 end,
	HasFullBrowseResults = function() return AH.full end,
	GetBrowseResults = function() return AH.results end,
}
Enum = { AuctionHouseSortOrder = { Price = 4 } }
ns.ShowingPlan = function() return true end    -- (the Queue tab on show)

Fire("PLAYER_LOGIN")
local function Redraws() return GAME.redraws or 0 end

T.ok(not Prices.CanScan(), "away from the Auction House: no scan offered")

local was = Redraws()
Fire("AUCTION_HOUSE_SHOW")
T.ok(Redraws() > was, "the Auction House opening draws the page again")
T.ok(Prices.CanScan(), "at the Auction House: the scan is offered")

was = Redraws()
Prices.Scan()
T.eq(AH.sent, 1, "Scan asks the game for the whole house")
T.ok(Prices.Scanning() and not Prices.CanScan(), "scanning: no second scan offered")
T.ok(Redraws() > was, "the scan starting draws the page again")

Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
T.run(0.5)
T.ok(AH.more >= 1, "a page in, the next asked for")
AH.full = true
was = Redraws()
Fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", {})
T.run(0.5)
T.ok(not Prices.Scanning(), "every page read: the scan ends")
T.ok(Prices.LastScan() ~= nil, "and its time is kept")
T.ok(Redraws() > was, "the scan ending draws the page again")
T.ok(Prices.CanScan(), "and a scan is offered again")

was = Redraws()
Fire("AUCTION_HOUSE_CLOSED")
T.ok(not Prices.CanScan(), "the Auction House closed: no scan offered")
T.ok(Redraws() > was, "the Auction House closing draws the page again (its Scan button goes)")

-- Closed mid-scan: the scan stops, and the page stops saying it is reading.
AH.full = false
Fire("AUCTION_HOUSE_SHOW")
Prices.Scan()
T.ok(Prices.Scanning(), "a second scan under way")
was = Redraws()
Fire("AUCTION_HOUSE_CLOSED")
T.ok(not Prices.Scanning(), "closed mid-scan: the scan stops")
T.ok(Redraws() > was, "and the page is drawn again without its Reading line")
T.run(30)
T.ok(not Prices.Scanning(), "and nothing starts it again")

return T.done()
