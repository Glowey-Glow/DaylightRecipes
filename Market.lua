-- How an item's Auction House price and supply moved over the last two weeks: a small history of
-- one sighting a day, read from whichever prices Glowey's Recipes uses (R.Price: the picked
-- addon's, DaylightMogul's, Daylight UI's or its own scans), and what it says (Market.Signal):
--   usual    the median of the last week's daily prices (at least three days of them)
--   trend    how far the price now is from that, -0.12 for 12% under
--   sold     about how many leave the Auction House a day: where fewer are listed the next day
--            (and the price didn't fall, so they weren't undercut away), that many went. An
--            estimate: the game says nothing of sales, and auctions also run out. Only from the
--            prices that tell how many are listed (Glowey's Recipes' own scans, Daylight UI's).
--   pace     "selling" (a quarter or more of what's listed goes in a day, or the price is rising
--            with fewer listed), "slow" (more and more listed while the price falls), "steady"
--            otherwise; nil with fewer than three days.
-- Kept per Auction House (R.HouseKey, as Glowey's Recipes' price book) in
-- DaylightRecipesProfitDB.market: itemID -> a flat list day, price, listed (-1: not told), oldest
-- first, DAYS of them at most. A price is filed under the day it was seen, not the day it was
-- read here, so a two-day-old scan never passes for today's. Recorded by Profit.lua's search for
-- every item it prices, and after prices change (R.OnPrices -> Market.Soon: the items already
-- tracked, a few hundred a frame, at most once an hour).
-- Days missing from that history are filled from Daylight UI's Auction House when it's in use
-- (R.DaylightLows: the lowest price of each of its last 14 days, without how many were listed),
-- so the usual price and the trend are there from the first day rather than after three days of
-- scans; "selling" and the daily sales still need our own days, which know how many were listed.
-- Nothing runs while nothing asks.
local _, ns = ...
if not ns.ok then return end

local Market = {}
ns.Market = Market
local R = ns.R

local floor, max, min = math.floor, math.max, math.min

local DAY = 86400
local DAYS = 14               -- days kept per item
local WEEK = 7                -- days the usual price is the median of
local LEAST = 3               -- days before anything is said
local OLDEST = 3 * DAY        -- a price older than this when read isn't filed (better none than a guess)
local SWEEP_EVERY = 3600      -- Market.Soon's least time between two sweeps
local PER_FRAME = 300         -- items a sweep records per frame

-- The clock (the tests' own: Market._SetClock).
local function Now() return time() end

local function Book()
	local db = ns.DB()
	db.market = type(db.market) == "table" and db.market or {}
	local ok, key = pcall(R.HouseKey)
	key = ok and key or "?"
	local book = db.market[key]
	if type(book) ~= "table" then
		book = {}
		db.market[key] = book
	end
	return book
end
Market.Book = Book

-- Files today's sighting of an item: its price in use, under the day it was seen. A second
-- sighting of the same day takes its place (the later is the truer).
function Market.Record(itemID, book)
	if type(itemID) ~= "number" then return end
	local copper = R.Price(itemID)
	if not copper or copper <= 0 then return end
	local age = R.PriceAge(itemID) or 0
	if age > OLDEST then return end
	book = book or Book()
	if not book then return end
	local day = floor((Now() - max(0, age)) / DAY)
	local q = R.Listed(itemID)
	q = type(q) == "number" and q >= 0 and floor(q) or -1
	local h = book[itemID]
	if type(h) ~= "table" then
		h = {}
		book[itemID] = h
	end
	Market.Drop(itemID)
	local n = #h
	if n >= 3 and h[n - 2] == day then
		h[n - 1], h[n] = copper, q
		return
	end
	-- (A sighting older than the newest kept: a source that lags. It's left out, not slotted in.)
	if n >= 3 and h[n - 2] > day then return end
	h[n + 1], h[n + 2], h[n + 3] = day, copper, q
	while #h > DAYS * 3 do
		table.remove(h, 1)
		table.remove(h, 1)
		table.remove(h, 1)
	end
end

-- An item's days as Signal reads them: ours, with the days we lack from Daylight UI's daily lows
-- (listed: -1, not told), oldest first, the last DAYS days.
local function Series(itemID, book)
	local h = book and book[itemID]
	local lows = R.DaylightLows and R.DaylightLows(itemID)
	if type(lows) ~= "table" or #lows < 2 then return h end
	local byDay, days = {}, {}
	for i = 1, #lows - 1, 2 do
		local day = lows[i]
		if not byDay[day] then days[#days + 1] = day end
		byDay[day] = { lows[i + 1], -1 }
	end
	for i = 1, #(h or {}) - 2, 3 do
		local day = h[i]
		if not byDay[day] then days[#days + 1] = day end
		byDay[day] = { h[i + 1], h[i + 2] }
	end
	table.sort(days)
	local out, n = {}, 0
	for i = math.max(1, #days - DAYS + 1), #days do
		local d = days[i]
		out[n + 1], out[n + 2], out[n + 3] = d, byDay[d][1], byDay[d][2]
		n = n + 3
	end
	return out
end

local function Median(list)
	local n = #list
	if n == 0 then return nil end
	table.sort(list)
	if n % 2 == 1 then return list[(n + 1) / 2] end
	return (list[n / 2] + list[n / 2 + 1]) / 2
end

-- What an item's history says (above), or nil with none. days: how many days are kept.
local signals = {}         -- itemID -> the answer, until the history or the prices change
local signalsAt = -1
function Market.Drop(itemID) signals[itemID] = nil end
function Market.Signal(itemID)
	local version = R.Version()
	if version ~= signalsAt then
		signals, signalsAt = {}, version
	end
	local kept = signals[itemID]
	if kept ~= nil then return kept or nil end
	local h = Series(itemID, Book())
	local n = type(h) == "table" and floor(#h / 3) or 0
	if n == 0 then
		signals[itemID] = false
		return nil
	end
	local out = { days = n }
	signals[itemID] = out
	local now = R.Price(itemID) or h[#h - 1]
	out.now = now
	if n < LEAST then return out end
	-- The usual price: the median of the last week's days.
	local today = floor(Now() / DAY)
	local week = {}
	for i = 1, n do
		local day, p = h[i * 3 - 2], h[i * 3 - 1]
		if day > today - WEEK then week[#week + 1] = p end
	end
	if #week < LEAST then return out end
	out.usual = Median(week)
	if now and out.usual and out.usual > 0 then out.trend = (now - out.usual) / out.usual end
	-- What left: from one day to the next (no more than three apart), fewer listed and the price
	-- held (within 10%): that many a day went. Days with more listed count as none sold.
	local gone, pairsSeen, listed, firstQ, lastQ = 0, 0, {}, nil, nil
	for i = 2, n do
		local d0, p0, q0 = h[i * 3 - 5], h[i * 3 - 4], h[i * 3 - 3]
		local d1, p1, q1 = h[i * 3 - 2], h[i * 3 - 1], h[i * 3]
		local gap = d1 - d0
		if q0 >= 0 and q1 >= 0 and gap >= 1 and gap <= 3 then
			pairsSeen = pairsSeen + 1
			if q1 < q0 and p1 >= p0 * 0.9 then gone = gone + (q0 - q1) / gap end
		end
		if q1 >= 0 then
			listed[#listed + 1] = q1
			lastQ = q1
			firstQ = firstQ or q1
		end
	end
	local q0 = h[3]
	if q0 >= 0 then
		table.insert(listed, 1, q0)
		firstQ = q0
	end
	out.listed = lastQ
	if pairsSeen >= 2 then out.sold = gone / pairsSeen end
	local usualQ = Median(listed)
	local trend = out.trend or 0
	if out.sold and usualQ and usualQ > 0 and out.sold / usualQ >= 0.25 then
		out.pace = "selling"
	elseif trend >= 0.1 and firstQ and lastQ and lastQ <= firstQ then
		out.pace = "selling"
	elseif firstQ and lastQ and firstQ > 0 and lastQ >= firstQ * 1.25 and trend <= -0.1 then
		out.pace = "slow"
	else
		out.pace = "steady"
	end
	return out
end

-- A conservative price to sell at: the lower of now and the usual (one cheap undercut or one
-- dear listing then doesn't move a plan), or now while there is no usual yet.
function Market.SellPrice(itemID)
	local now = R.Price(itemID)
	if not now then return nil end
	local s = Market.Signal(itemID)
	if s and s.usual then return min(now, s.usual), s end
	return now, s
end

-- How many the market takes without the price giving way: about what sells in a day when that's
-- known (three days of our own scans, which know how many are listed), else a guess kept small:
-- a tenth of what's listed, GUESS_MAX at most (a big pile says more about supply than sales, and
-- a plan built on a guess shouldn't buy hundreds), else `fallback`. At least 1.
local GUESS_SHARE, GUESS_MAX = 0.1, 10
function Market.Takes(itemID, fallback)
	local s = Market.Signal(itemID)
	if s and s.sold and s.sold > 0 then return max(1, floor(s.sold + 0.5)) end
	local q = s and s.listed
	if not q then q = R.Listed(itemID) end
	if type(q) == "number" and q > 0 then return max(1, min(GUESS_MAX, floor(q * GUESS_SHARE))) end
	return fallback or 5
end

-- ---------------------------------------------------------------------------------------------
-- The sweep: the tracked items recorded again after prices change
-- ---------------------------------------------------------------------------------------------

local sweepAt = -SWEEP_EVERY
local sweeping, list, head = false, nil, 1
local worker
local function Step()
	local book = Book()
	if not book or not list then
		sweeping = false
		worker:Hide()
		return
	end
	local stop = min(#list, head + PER_FRAME - 1)
	for i = head, stop do Market.Record(list[i], book) end
	head = stop + 1
	if head > #list then
		sweeping, list = false, nil
		worker:Hide()
	end
end

-- Prices changed: the tracked items are recorded again, soon, a few hundred a frame (at most once
-- an hour: a day keeps one sighting, so more often adds nothing but the latest).
function Market.Soon()
	if sweeping or Now() - sweepAt < SWEEP_EVERY then return end
	local book = Book()
	if not book or next(book) == nil then return end
	sweepAt = Now()
	list, head, sweeping = {}, 1, true
	for itemID in pairs(book) do list[#list + 1] = itemID end
	if not worker then
		worker = CreateFrame("Frame")
		worker:Hide()
		worker:SetScript("OnUpdate", Step)
	end
	worker:Show()
end

R.OnPrices(Market.Soon)

-- Glowey's Recipes reads the same history for its Leveling Guide (how many of what a route makes
-- the Auction House takes): our days, which know how many were listed, handed over read-only.
-- (A Glowey's Recipes from before R.AddHistory has no use for them.)
if type(R.AddHistory) == "function" then
	R.AddHistory(function(itemID)
		local book = Book()
		return book and book[itemID] or nil
	end)
end

-- (For the tests: the clock.)
function Market._SetClock(fn) Now = fn or function() return time() end end
