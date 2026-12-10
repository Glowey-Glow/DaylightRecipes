-- Fix round 2 (ADV-COV-UNCACHED), from the round 2 tester's adv_cov.lua: coverage count edge cases,
-- API copies, Prune.
-- luacheck: read globals T ADDON_ROOT
-- luacheck: globals GAME
local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
local DAY = PW.DAY
local function today() return math.floor(GAME.clock / DAY) end

-- A bind-on-pickup product the client hasn't cached yet (GetItemInfo nil at first, as at login for
-- an unlearned recipe's output). The chat line must not tell the player to scan for it.
T.case("ADV-COV-UNCACHED: an uncached bind-on-pickup product isn't counted as 'no price'", function()
	local BOP, MAT = 7000, 2589
	local R = { [501] = { 197, { 1, 10, 20, 30 }, { MAT, 1 }, { BOP, 1 } } }
	local w = PW.World({ recipes = R, known = { [501] = true }, items = {} })  -- nothing cached
	w.Days(MAT, { 10, 20, 30 }, 40)
	w.ns.state.line = 197
	w.ns.Plural = function(n, one, many) return n == 1 and one or many end
	local got
	w.Calc.BasisCoverage(function(r) got = r end)
	w.Updates()
	local lines = w.Calc.CoverageLines(got)
	-- (BOP is bind 1 in the client's data; here the client hasn't loaded it yet.)
	T.eq(got.none, 0, "the BoP product isn't 'no price' (chat said: " .. table.concat(lines, " / ") .. ")")
end)

T.case("API.Coverage() with no count yet: nil, no error", function()
	local w = PW.World({ recipes = {} })
	local ok, v = pcall(w.API.Coverage)
	T.ok(ok, "no error: " .. tostring(v))
	T.eq(v, nil, "nil")
end)

T.case("AH prices off: BasisCoverage false, nothing starts, Coverage nil", function()
	local w = PW.World({ recipes = {}, settings = { useAH = false } })
	local called = false
	T.eq(w.Calc.BasisCoverage(function() called = true end), false, "false")
	local running = 0
	for _, f in ipairs(w.frames) do if f:GetScript("OnUpdate") and f:IsShown() then running = running + 1 end end
	T.eq(running, 0, "no job left running")
	T.eq(called, false, "callback not called")
	T.eq(w.Calc.DataNote(0, 3), "No Price History", "note words still there")
end)

-- A count running when the basis changes: the first caller is answered with the final count,
-- and the job ends.
T.case("basis switched mid-count: one job, ends, Coverage holds for the new basis", function()
	local R, items = {}, {}
	for i = 1, 600 do
		R[1000 + i] = { 197, { 1, 10, 20, 30 }, { 20000 + i, 1 }, { 30000 + i, 1 } }
		items[20000 + i], items[30000 + i] = {}, {}   -- (cached: an uncached item isn't counted)
	end
	local w = PW.World({ recipes = R, items = items })
	w.ns.state.line = 197
	w.ns.Plural = function(n, one, many) return n == 1 and one or many end
	local a, b
	w.Calc.BasisCoverage(function(r) a = r end)
	-- one frame
	for _, f in ipairs(w.frames) do local up = f:GetScript("OnUpdate") if up and f:IsShown() then up(f, 0.016) end end
	w.Calc.SetBasis("lowest")
	w.Calc.BasisCoverage(function(r) b = r end)
	w.Updates()
	T.ok(a ~= nil and b ~= nil, "both told")
	T.eq(b.basis, "lowest", "the new basis")
	T.eq(b.total, 1200, "every item once")
	T.ok(w.Calc.Coverage() ~= nil, "holds")
end)

-- Prune: a history whose entries are junk shapes doesn't loop forever or error.
T.case("Prune with junk history shapes: ends, keeps today's day", function()
	local w = PW.World({ recipes = {} })
	local h = w.ns.Store.HistoryBook()
	h[1] = { today() - 30, 5, 0, "own", today(), 7, 0, "own" }
	h[2] = "junk"
	h[3] = { "x", 1, 2, 3 }
	h[4] = {}
	local sighted = w.ns.Store.HistoryBook(nil, "sighted")
	sighted[5] = { "tsm", 100 }       -- 5.2.0 shape
	sighted[6] = 12                   -- junk
	T.ok(w.Prices.Prune(), "started")
	w.Updates()
	T.eq(#(h[1] or {}), 4, "the 30-day-old day dropped, today's kept")
	T.eq(h[2], nil, "junk dropped")
	T.eq(h[4], nil, "empty dropped")
	T.ok(sighted[5] ~= nil, "5.2.0 sighted entry kept")
	T.eq(sighted[6], nil, "junk sighted dropped")
end)

-- ADV3-COV-EMPTYREAD (round 6): a visit to the Auction House counts as a read of the house (what
-- stops "Scan the Auction House" for 14 days, Prices.HouseRead) only when the picked addon's
-- prices filed at least one day for this house. Before, any visit set it, even one that read none.
local function ReaderOver(w, prices, age)
	w.ns.Sources = {
		External = function() return { id = "aux", name = "Reader", scans = true, lowKind = "low" } end,
		Get = function(id) return prices[id], age end,
		HasLow = function() return true end,
		Quantity = function() return nil end,
		ScanHandedOff = function() return false end,
	}
end

T.case("ADV3-COV-EMPTYREAD: a visit that filed no price is no read of the house", function()
	local MAT, PRODUCT = 2589, 2575
	local R = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 2 }, { PRODUCT, 1 } } }
	local w = PW.World({ recipes = R, known = { [500] = true } })
	ReaderOver(w, {})                                  -- the picked addon knows no price here
	T.eq(w.Prices.HouseRead(), false, "no read before the visit")
	w.Prices.Sightings()
	w.Updates()
	T.eq(w.Prices.HouseRead(), false, "a visit that filed nothing: still not read (the scan line stays)")
	ReaderOver(w, { [MAT] = 50 }, 5 * DAY)             -- only a price seen 5 days ago: not filed
	w.Prices.Sightings()
	w.Updates()
	T.eq(w.Prices.HouseRead(), false, "a price too old to file: still not read")
	ReaderOver(w, { [MAT] = 50 }, 3600)                -- read an hour ago: filed
	w.Prices.Sightings()
	w.Updates()
	T.eq(w.Prices.HouseRead(), true, "a visit that filed a price: read")
end)

T.case("ADV3-COV-EMPTYREAD: an unchanged number with no age files nothing and is no read", function()
	local MAT, PRODUCT = 2589, 2575
	local R = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 2 }, { PRODUCT, 1 } } }
	local w = PW.World({ recipes = R, known = { [500] = true } })
	w.ns.Store.HistoryBook(nil, "sighted")[MAT] = { "aux", 50, today() - 6 }
	ReaderOver(w, { [MAT] = 50 })
	w.Prices.Sightings()
	w.Updates()
	T.eq(w.Prices.HouseRead(), false, "the same number as 6 days ago: nothing filed, not read")
	ReaderOver(w, { [MAT] = 45 })
	w.Prices.Sightings()
	w.Updates()
	T.eq(w.Prices.HouseRead(), true, "a changed number is filed: read")
end)

-- Round 7 (ADV3-COV-EMPTYREAD-refile): a reader that gives an age, whose price is the same day's
-- already filed, files nothing: that visit is no new read (the 14-day window isn't stretched).
T.case("ADV3-COV-EMPTYREAD-refile: an aged price already filed is no new read", function()
	local MAT, PRODUCT = 2589, 2575
	local R = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 2 }, { PRODUCT, 1 } } }
	local w = PW.World({ recipes = R, known = { [500] = true } })
	ReaderOver(w, { [MAT] = 50 }, 3600)
	w.Prices.Sightings()
	w.Updates()
	local first = w.ns.Store.PriceBook().sighted
	T.ok(type(first) == "number", "the first visit filed a price: read")
	T.eq(first, GAME.clock - 3600, "read when the price was seen (an hour ago)")
	GAME.clock = GAME.clock + DAY
	ReaderOver(w, { [MAT] = 50 }, 3600 + DAY)          -- not scanned again: the same price, a day older
	w.Prices.Sightings()
	w.Updates()
	T.eq(w.ns.Store.PriceBook().sighted, first, "a visit that filed nothing new doesn't move the read")
	ReaderOver(w, { [MAT] = 48 }, 600)                 -- scanned again today: a new day filed
	w.Prices.Sightings()
	w.Updates()
	T.eq(w.ns.Store.PriceBook().sighted, GAME.clock - 600, "a new day filed: read when it was seen")
end)

-- Round 8 (ADV3-COV-EMPTYREAD-aged-now, the round 7 tester's test_zadv_aged.lua): an aged reader's
-- price never filed before (the first visit after the addon is picked, a material just wanted) is
-- filed under the day it was seen; the house read is that time too, not the visit's, so the 14-day
-- window isn't stretched by up to three days.
T.case("ADV3-COV-EMPTYREAD-aged-now: an aged price marks the house read when it was seen", function()
	local MAT, PRODUCT = 2589, 2575
	local R = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 2 }, { PRODUCT, 1 } } }
	local w = PW.World({ recipes = R, known = { [500] = true } })
	local age = math.floor(2.9 * DAY)
	ReaderOver(w, { [MAT] = 50 }, age)
	w.Prices.Sightings()
	w.Updates()
	local s = w.ns.Store.PriceBook().sighted
	T.eq(s, GAME.clock - age, "sighted is the reader's read (~2.9 days ago)")
	GAME.clock = GAME.clock + 11 * DAY
	T.eq(w.Prices.HouseRead(), true, "13.9 days after the read: read")
	GAME.clock = GAME.clock + DAY
	T.eq(w.Prices.HouseRead(), false, "14.9 days after the read: not read in the last 14 days")
	-- (Two prices on one visit: the newest one's time.)
	local w2 = PW.World({ recipes = R, known = { [500] = true } })
	w2.ns.Sources = {
		External = function() return { id = "aux", name = "Reader", scans = true, lowKind = "low" } end,
		Get = function(id) if id == MAT then return 50, 2 * DAY end if id == PRODUCT then return 900, DAY end end,
		HasLow = function() return true end,
		Quantity = function() return nil end,
		ScanHandedOff = function() return false end,
	}
	w2.Prices.Sightings()
	w2.Updates()
	T.eq(w2.ns.Store.PriceBook().sighted, GAME.clock - DAY, "the newest filed price's time (a day ago)")
end)

-- Round 7 (ADV3-COV-EMPTYREAD-auctioneer): Auctioneer scans the house itself (our scan stands down)
-- and has no lowest buyout, so it files nothing; its own full scan of this house is the read.
local function Auctioneer(w, lastFull)
	local r = { id = "auctioneer", name = "Auctioneer", scans = true }
	w.ns.Sources = {
		External = function() return r end,
		Get = function(_, low) if low then return nil end return 5000 end,
		HasLow = function() return false end,
		Quantity = function() return nil end,
		ScanHandedOff = function() return true end,
		LastRead = function() return lastFull end,
	}
end

T.case("ADV3-COV-EMPTYREAD-auctioneer: Auctioneer's full scan of the house is a read", function()
	local MAT, PRODUCT = 2589, 2575
	local R = { [500] = { 197, { 1, 10, 20, 30 }, { MAT, 2 }, { PRODUCT, 1 } } }
	local w = PW.World({ recipes = R, known = { [500] = true } })
	Auctioneer(w, nil)
	w.Prices.Sightings()
	w.Updates()
	T.eq(w.Prices.HouseRead(), false, "no Auctioneer full scan: not read")
	Auctioneer(w, GAME.clock - 20 * DAY)
	T.eq(w.Prices.HouseRead(), false, "its last full scan 20 days ago: not read")
	Auctioneer(w, GAME.clock - 600)
	T.eq(w.Prices.HouseRead(), true, "a full scan 10 minutes ago: read")
	w.Prices.Sightings()
	w.Updates()
	-- (Kept with the house: still read once Auctioneer's scan data isn't loaded, at a later login.)
	Auctioneer(w, nil)
	T.eq(w.Prices.HouseRead(), true, "kept after the visit")
	GAME.clock = GAME.clock + 15 * DAY
	T.eq(w.Prices.HouseRead(), false, "15 days later: not read")
end)

return T.done()
