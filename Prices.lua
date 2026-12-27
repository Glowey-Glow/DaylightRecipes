-- Auction House prices of Glowey's Recipes' own, for when DaylightMogul isn't loaded. With Mogul
-- loaded its prices are used and nothing here runs at all: no events heard, no scan offered, so
-- the two never read the Auction House twice.
-- Prices come from what you look at anyway (every browse and search result while the Auction House
-- is open), and from one full scan you can start from the pane: a single "everything" browse, its
-- pages asked for as the server allows, the results gone through a few hundred a frame. Only items
-- recipes use, make or disenchant into are kept (lowest buyout and when it was seen), per realm and
-- faction.
-- Price steps: besides the lowest price, an item's whole ladder as last seen, "4 at 11s 75c, 51 at
-- 12s...", cheapest first (Prices.Steps), so a purchase of many is costed by what's really for sale
-- (Calc.AHCost). Read from every search result that passes while the Auction House is open, and
-- from "Check Prices" on the Auction House's buy list (Prices.Check: one search an item, one at a
-- time). Kept for the session only and trusted for FRESH seconds: a ladder changes with every
-- purchase and undercut, so one from an earlier session would be wrong more often than right.
-- History: each item's lowest price of each day, the last 14 days, per Auction House
-- (DaylightRecipesDB.books.history, Store.HistoryBook): filed from what's read here, from the
-- picked addon's or DaylightMogul's prices once the Auction House closes (Sightings), and once
-- from Glowey's Recipes: Profit's own old history (FoldProfit); Daylight UI's daily lows are merged
-- in when read, never copied. Calc.Usual is the median of its 14 days. Only lowest buyouts go in
-- (a price addon's lowKind, DaylightMogul's minbuyout), so it is a history of daily lows. Old days
-- are dropped once a login (Prices.Prune). Every time here is the server's (GetServerTime), as
-- Daylight UI's.
local _, ns = ...
if not ns.ok then return end
local L = ns.L

local Prices = {}
ns.Prices = Prices

-- A price older than two weeks isn't used (Calc.lua's one freshness table: its "keep").
local STALE = ns.Calc and ns.Calc.GRADES and ns.Calc.GRADES.keep or 14 * 24 * 3600
local PER_FRAME = 400            -- browse results gone through per frame
local DAY = 86400

-- The server's clock: every stamp and age here (Daylight UI's prices are on it too).
local function Now() return _G.GetServerTime and _G.GetServerTime() or time() end

-- Whether DaylightMogul's prices are in use (then this module stays quiet). (GloweyLib's AH.lua.)
function Prices.Mogul()
	return (ns.AH.Mogul())
end

-- This character's price book: its rules key's (Store.PriceBook: one Auction House for a set of
-- rules, both factions). What's read goes there.
local function Book()
	if ns.Store.PriceBook then return ns.Store.PriceBook() end
	local db = ns.Store.DB()
	local key = ns.Store.RealmKey()
	local book = db.prices[key]
	if not book then
		book = { items = {} }
		db.prices[key] = book
	end
	return book
end

-- An item's row for reading: the book's, or the one in an old "Realm-Faction" book of this
-- character's that couldn't be placed (Store.OldPriceBook), when that is the later sighting.
local function Row(itemID)
	local row = Book().items[itemID]
	local old = ns.Store.OldPriceBook and ns.Store.OldPriceBook()
	local was = old and old.items[itemID]
	if type(was) == "table" and (type(row) ~= "table" or (row.t or 0) < (was.t or 0)) then return was end
	return row
end

-- Only what you browsed or scanned is read here: never another addon's own scan. Another price
-- addon's prices come through PriceSources.lua, when it is the one picked.

-- The lowest buyout seen for one item, or nil (none, or too old).
function Prices.Get(itemID)
	local row = Row(itemID)
	if row and row.p and Now() - (row.t or 0) <= STALE then return row.p end
	return nil
end

-- How long ago the price Prices.Get gives was seen, in seconds, or nil.
local function OwnAge(itemID)
	local row = Row(itemID)
	if not (row and row.p) then return nil end
	local age = math.max(0, Now() - (row.t or 0))
	if age > STALE then return nil end
	return age
end

-- Whether any price is known (for the "no Auction House prices" note).
function Prices.Has()
	if next(Book().items) ~= nil then return true end
	local old = ns.Store.OldPriceBook and ns.Store.OldPriceBook()
	return old ~= nil and next(old.items) ~= nil
end

-- When the picked addon last read this whole house itself (S.LastRead: Auctioneer's last full
-- scan, on this computer's clock), on the server's clock as Book() keeps it; nil when not known.
local function ExternalRead()
	local S = ns.Sources
	local at = S and type(S.LastRead) == "function" and S.LastRead() or nil
	if type(at) ~= "number" or at <= 0 then return nil end
	return Now() - math.max(0, time() - at)
end

-- Whether the whole Auction House was read in the last 14 days: our own full scan finished, the
-- picked addon's (or DaylightMogul's) prices read after a visit filed at least one price for
-- this house (Sightings), or the picked addon's own full scan of it (ExternalRead). After one, an
-- item that still has no price at all is taken as not posted (Calc's coverage count), not as
-- waiting for a scan.
function Prices.HouseRead()
	local b = Book()
	local at = math.max(type(b.scanned) == "number" and b.scanned or 0, type(b.sighted) == "number" and b.sighted or 0,
		ExternalRead() or 0)
	return at > 0 and Now() - at <= 14 * DAY
end

-- When the last full scan finished (on this computer's clock, time(), as the pages' "ago" reads
-- it), or nil.
function Prices.LastScan()
	local at = Book().scanned
	if type(at) ~= "number" then return nil end
	return time() - math.max(0, Now() - at)
end

-- itemID -> true: what's worth a price (materials, what recipes make, what disenchanting gives).
local wanted
local function Wanted()
	if wanted then return wanted end
	wanted = {}
	for item in pairs(ns.Store.Reagents()) do wanted[item] = true end
	for _, data in pairs(ns.Recipes or {}) do
		local out = data[4]
		if type(out) == "table" and out[1] then wanted[out[1]] = true end
	end
	for _, profile in pairs(ns.DisenchantProfiles or {}) do
		for _, row in ipairs(profile) do wanted[row[1]] = true end
	end
	return wanted
end
-- (Read only: Calc's Price Basis count goes over it.)
Prices.Wanted = Wanted

local File                -- (below) a day's low into the history

-- quantity: how many are up (a browse result's total), when known: kept as q, added up over an
-- item's keys in one scan.
local function Seen(itemID, copper, items, stamp, quantity)
	if not itemID or not copper or copper <= 0 or not Wanted()[itemID] then return end
	File(itemID, copper, quantity, "own", stamp)
	local row = items[itemID]
	if row and row.t == stamp then
		if type(quantity) == "number" then row.q = (row.q or 0) + quantity end
		-- In one scan an item can show under several keys (its suffixes): the lowest wins.
		if row.p <= copper then return end
		row.p = copper
		return
	end
	items[itemID] = { p = copper, t = stamp, q = type(quantity) == "number" and quantity or nil }
end

-- How many of an item were up when its price was read, or nil (not known).
function Prices.Quantity(itemID)
	local row = Row(itemID)
	if not row or Now() - (row.t or 0) > STALE then return nil end
	return row.q
end

local ExpireLater         -- (below) steps go stale: the pages drawn from them are drawn again
local Touched             -- (below) prices changed: what's drawn from them is drawn again

-- ---------------------------------------------------------------------------------------------
-- Daylight UI's prices
-- ---------------------------------------------------------------------------------------------
-- Daylight UI 2.0's own Auction House keeps a price for every item it sees: its searches, its
-- browses and its Full scan. That scan reads the game's whole-house list, which never passes the
-- browse events heard below, so without this a material Daylight UI has a price for could stand
-- here with none (and the guide then rated every recipe using it as unpriced). Its prices are read
-- here, and one wins over ours when it was seen later. Read only: nothing of its is written, and
-- nothing of its is scanned from here.
-- Read through its public DaylightUI.AuctionPrices (DaylightUI/API.md "Auction House prices", 1.15;
-- Shown 1.18), absent while its Auction House module is off or DaylightMogul owns the house:
--   AuctionPrices.Shown(id): the last sighting's lowest unit buyout however old, and when (the
--     server's clock) (DaylightUI_AuctionHouse/Bridge.lua: Store.Min and Store.SeenAt of the item's
--     key, its ID as text); Offer(id)'s third answer: how many were up then (Store.Qty, 0 when it
--     wasn't told); ScannedAt(): when anything was last seen (Store.LastAt);
--   DaylightUI.On("AuctionPricesChanged", fn): a number moved (after each batch of a scan, a search
--     or a browse; also when it learns a vendor's price, and as the table is published at login).
-- Not in its API, so read through its module's own tables (GloweyLib's AH.Store: every step checked
-- and wrapped, nil while DaylightMogul owns the house or the module isn't on): its daily lows
-- (Store.Lows), how many items it knows (Store.Count), and the same reads as above for a Daylight
-- UI before 1.18 (Store.Min / SeenAt / Seen / LastAt), and its own "PricesChanged" (Base.lua:21)
-- when DaylightUI.On isn't there. When any step is missing our own prices are used as before.
local function DaylightBook()
	return ns.AH.Store()
end

-- Daylight UI's published prices, when it has Shown (1.18); nil otherwise (then DaylightBook).
local function Published()
	if ns.standalone then return nil end
	local D = rawget(_G, "DaylightUI")
	if type(D) ~= "table" or D.ahMogul == true then return nil end
	local P = D.AuctionPrices
	if type(P) == "table" and type(P.Shown) == "function" then return P end
	return nil
end

-- Daylight UI's price for an item: copper and how old it is, or nil (none, or over our two weeks).
local function Daylight(itemID)
	if not ns.Get("useAH") then return nil end
	local copper, at
	local P = Published()
	if P then
		local ok, p, t = pcall(P.Shown, itemID)
		if not ok then return nil end
		copper, at = p, t
	else
		local store, rkey = DaylightBook()
		if not store then return nil end
		local key = tostring(itemID)
		local ok, p = pcall(store.Min, rkey, key)
		if not ok then return nil end
		local got, t = pcall(store.SeenAt, rkey, key)
		copper, at = p, got and t or nil
	end
	if type(copper) ~= "number" or copper <= 0 or type(at) ~= "number" then return nil end
	local age = Now() - at
	if age > STALE then return nil end
	return copper, age
end

-- Whether its price is the one to use: it has one, and ours isn't the later sighting.
local function DaylightWins(itemID)
	local copper, age = Daylight(itemID)
	if not copper then return nil end
	local row = Book().items[itemID]
	if row and row.p and Now() - (row.t or 0) < age then return nil end
	return copper
end

-- Whether Daylight UI's prices are being read, and when it last saw anything (on this clock).
function Prices.Daylight()
	return ns.Get("useAH") and (Published() ~= nil or DaylightBook() ~= nil) or false
end

function Prices.DaylightAt()
	local ok, at
	local P = Published()
	if P and type(P.ScannedAt) == "function" then
		ok, at = pcall(P.ScannedAt)
	else
		local store, rkey = DaylightBook()
		if not store or type(store.LastAt) ~= "function" then return nil end
		ok, at = pcall(store.LastAt, rkey)
	end
	if not ok or type(at) ~= "number" then return nil end
	return time() - math.max(0, Now() - at)
end

local OwnGet, OwnQuantity, OwnHas = Prices.Get, Prices.Quantity, Prices.Has

function Prices.Get(itemID)
	return DaylightWins(itemID) or OwnGet(itemID)
end

-- Whose price Prices.Get gives: "dui" (Daylight UI's) or "own".
function Prices.Source(itemID)
	return DaylightWins(itemID) and "dui" or "own"
end

-- How long ago the price Prices.Get gives was seen, in seconds, or nil (no price). For the
-- "Stale" mark (Calc.Stale).
function Prices.Age(itemID)
	if DaylightWins(itemID) then
		local _, age = Daylight(itemID)
		return age
	end
	return OwnAge(itemID)
end

function Prices.Quantity(itemID)
	if DaylightWins(itemID) then
		local q
		local P = Published()
		if P and type(P.Offer) == "function" then
			local ok, _, _, n = pcall(P.Offer, itemID)
			if ok then q = n end
		else
			local store, rkey = DaylightBook()
			if store and type(store.Seen) == "function" then
				local ok, v = pcall(store.Seen, rkey, tostring(itemID))
				if ok and type(v) == "table" then q = v.q end
			end
		end
		-- (Its 0 is "not told how many", never "none": an item it saw had at least one up.)
		return type(q) == "number" and q > 0 and q or nil
	end
	return OwnQuantity(itemID)
end

-- Daylight UI's daily lows of an item (its Store.Lows, Store.lua:147: the lowest unit buyout of
-- each day, its newest 14 days, a flat list day, low, ... newest last; Market.lua:1-9), as a copy,
-- or nil (none, Daylight UI's prices not read, Auction House prices off). For a plugin's price
-- history (API.lua's DaylightLows).
function Prices.DaylightLows(itemID)
	if not ns.Get("useAH") then return nil end
	local store, rkey = DaylightBook()
	if not store or type(store.Lows) ~= "function" then return nil end
	local ok, lows = pcall(store.Lows, rkey, tostring(itemID))
	if not ok or type(lows) ~= "table" then return nil end
	local out, n = {}, 0
	for i = 1, #lows - 1, 2 do
		local day, copper = lows[i], lows[i + 1]
		if type(day) == "number" and type(copper) == "number" and copper > 0 then
			out[n + 1], out[n + 2] = day, copper
			n = n + 2
		end
	end
	return n > 0 and out or nil
end

function Prices.Has()
	if OwnHas() then return true end
	local store, rkey = DaylightBook()
	if not store or type(store.Count) ~= "function" then
		-- (Its count is not in its API: without it, whether it has seen anything at all.)
		local P = Published()
		if not (P and type(P.ScannedAt) == "function") then return false end
		local ok, at = pcall(P.ScannedAt)
		return ok and type(at) == "number" or false
	end
	local ok, n = pcall(store.Count, rkey)
	return ok and type(n) == "number" and n > 0 or false
end

-- ---------------------------------------------------------------------------------------------
-- History: one low a day
-- ---------------------------------------------------------------------------------------------
-- Kept per Auction House as a flat list per item, oldest first: day (days since 1970, server
-- time), low (copper), quantity up (0: not known), source ("own", "profit", a reader's id,
-- "mogul"), ... The same day keeps the lower low (as Daylight UI's own daily lows) and the larger
-- count. KEEP_DAYS days are kept.
local KEEP_DAYS = 14

local function Today() return math.floor(Now() / DAY) end

-- The history of an Auction House (this character's when not said), or one of its side shelves.
local function HistoryBook(house, shelf)
	if ns.Store.HistoryBook then return ns.Store.HistoryBook(house, shelf) end
	local db = ns.Store.DB()
	local name = shelf or "history"
	db[name] = type(db[name]) == "table" and db[name] or {}
	local key = house or ns.Store.RealmKey()
	local book = db[name][key]
	if type(book) ~= "table" then
		book = {}
		db[name][key] = book
	end
	return book
end

-- One day's low of an item into a book. True when it filed a price: a new day, or a lower low for a
-- day already there (the same or a higher one is nothing new).
local function FileInto(book, itemID, copper, qty, src, day)
	if type(itemID) ~= "number" or type(copper) ~= "number" or copper <= 0 or type(day) ~= "number" then return false end
	local oldest = Today() - KEEP_DAYS
	if day <= oldest or day > Today() + 1 then return false end
	local h = book[itemID]
	if type(h) ~= "table" then
		h = {}
		book[itemID] = h
	end
	qty = type(qty) == "number" and qty > 0 and qty or 0
	local n = #h
	local pos = n + 1
	for i = n - 3, 1, -4 do
		local d = h[i]
		if d == day then
			local lower = copper < h[i + 1]
			if lower then h[i + 1], h[i + 3] = copper, src end
			if qty > (h[i + 2] or 0) then h[i + 2] = qty end
			return lower
		end
		if type(d) == "number" and d < day then break end
		pos = i
	end
	table.insert(h, pos, src)
	table.insert(h, pos, qty)
	table.insert(h, pos, copper)
	table.insert(h, pos, day)
	while type(h[1]) == "number" and h[1] <= oldest do
		for _ = 1, 4 do table.remove(h, 1) end
	end
	return true
end

-- A low seen at `at` (server time).
function File(itemID, copper, qty, src, at)
	if type(at) ~= "number" then return end
	FileInto(HistoryBook(), itemID, copper, qty, src, math.floor(at / DAY))
end

-- An item's days, oldest first: { { day, low, qty (nil: not known), src }, ... }, the last
-- KEEP_DAYS, Daylight UI's daily lows merged in (the lower low of a day wins). {} with none.
function Prices.History(itemID)
	local out = {}
	if type(itemID) ~= "number" then return out end
	local oldest = Today() - KEEP_DAYS
	local byDay = {}
	local h = HistoryBook()[itemID]
	if type(h) == "table" then
		for i = 1, #h - 3, 4 do
			local day, low = h[i], h[i + 1]
			if type(day) == "number" and day > oldest and type(low) == "number" then
				byDay[day] = { day = day, low = low, qty = (h[i + 2] or 0) > 0 and h[i + 2] or nil, src = h[i + 3] }
			end
		end
	end
	local lows = Prices.DaylightLows(itemID)
	for i = 1, #(lows or {}) - 1, 2 do
		local day, low = lows[i], lows[i + 1]
		if day > oldest then
			local e = byDay[day]
			if not e or low < e.low then byDay[day] = { day = day, low = low, qty = e and e.qty or nil, src = "dui" } end
		end
	end
	for _, e in pairs(byDay) do out[#out + 1] = e end
	table.sort(out, function(a, b) return a.day < b.day end)
	return out
end

-- Glowey's Recipes: Profit kept a history of its own before 5.1.0 (DaylightRecipesProfitDB.market:
-- house -> itemID -> day, price, listed, ... (its first layout) or day, price, ... (marketV 2)).
-- Folded into ours once (DaylightRecipesDB.historyFolded); Profit's saved data is only read.
-- True when it folded now.
function Prices.FoldProfit()
	local db = ns.Store.DB()
	if db.historyFolded then return false end
	local P = rawget(_G, "DaylightRecipesProfitDB")
	if type(P) ~= "table" or type(P.market) ~= "table" then return false end
	local step = P.marketV == 2 and 2 or 3
	for house, book in pairs(P.market) do
		if type(house) == "string" and type(book) == "table" then
			local into = HistoryBook(house)
			for itemID, h in pairs(book) do
				itemID = tonumber(itemID)
				if itemID and type(h) == "table" then
					for i = 1, #h - step + 1, step do
						local day, price = tonumber(h[i]), tonumber(h[i + 1])
						local listed = step == 3 and tonumber(h[i + 2]) or nil
						if day and price and price > 0 then FileInto(into, itemID, price, listed, "profit", math.floor(day)) end
					end
				end
			end
		end
	end
	db.historyFolded = Now()
	return true
end

-- 5.2.0 filed the picked addon's price of the kind picked into the history (TSM's Market Value by
-- default, AuctionMaster's market, AHDB's last-scan median, ForeverForge's going rate, Auctioneer's
-- and Oribos Exchange's market value, DaylightMogul's market). From 5.3.0 it holds lowest buyouts
-- only, and the Median and the 7-Day Average read it. Once (DaylightRecipesDB.lowsOnly), at login:
-- in every house's history, the days an addon filed whose kind was not its lowest buyout go (the
-- kind picked now taken for the one picked then). Ours, Daylight UI's, Profit's and a lowest-buyout
-- addon's days stay. Waits (false, nothing done) while the readers (PriceSources.lua) aren't known.
-- True when it ran now. One pass over the saved days, once ever.
function Prices.PurgeMarket()
	local db = ns.Store.DB()
	if db.lowsOnly then return false end
	local S = ns.Sources
	if not (S and type(S.READERS) == "table" and type(S.Kind) == "function") then return false end
	local market = {}
	for _, r in ipairs(S.READERS) do
		local low = r.lowKind ~= nil and (r.kinds == nil or S.Kind(r) == r.lowKind)
		if not low then market[r.id] = true end
	end
	if ns.Get("priceSource") ~= "minbuyout" then market.mogul = true end
	local books = type(db.books) == "table" and db.books.history
	for _, book in pairs(type(books) == "table" and books or {}) do
		if type(book) == "table" then
			for id, h in pairs(book) do
				if type(h) == "table" then
					for i = #h - 3, 1, -4 do
						if market[h[i + 3]] then
							for _ = 1, 4 do table.remove(h, i) end
						end
					end
					if #h == 0 then book[id] = nil end
				end
			end
		end
	end
	db.lowsOnly = Now()
	if ns.Calc then ns.Calc.Forget() end
	return true
end

-- The picked addon's and DaylightMogul's lowest buyouts into the history (our own and Daylight UI's
-- are there already), once a visit to the Auction House ends: every wanted item, a few hundred a
-- frame. Only lowest buyouts (the reader's lowKind; DaylightMogul's minbuyout): an addon with none
-- (Auctioneer, Oribos Exchange) files nothing, so the history stays one of daily lows. An addon
-- that gives a price's age files it under the day it was seen (up to three days old: older, it's
-- not known what day's low it was): so a scanning addon's unchanged low still makes a Price Day on
-- each day it read the house (Auctionator, AuctionMaster, AHDB and ForeverForge all give an age,
-- PriceSources.lua). One that keeps no age (TSM, DaylightMogul, or a reader whose age is missing)
-- files under today, and only when the number changed: this runs on every visit, whether or not
-- that addon read the house on it, so an unchanged number may be days old and is no new day.
local SIGHT_PER_FRAME = 200
-- (read: when the newest price this run filed was seen, on the server's clock; nil when it filed
-- none, which is no read of the house.)
local sight = { list = nil, head = 1, read = nil }
local sightWorker = CreateFrame("Frame")
sightWorker:Hide()

-- When the price it filed was seen (FileInto: a new day or a lower low; one already filed is no
-- read): an aged price's own time (Now() - age), so a price up to three days old doesn't count as a
-- read today (ADV3-COV-EMPTYREAD-aged-now); one with no age, now. Nil when it filed nothing.
local function Sight(itemID, book, last)
	local copper, age, src
	local S = ns.Sources
	local X = S and S.External and S.External()
	if X then
		copper, age = S.Get(itemID, true)
		src = X.id
	elseif Prices.Mogul() then
		local C = ns.Calc
		copper = C and type(C.MogulPrice) == "function" and C.MogulPrice(itemID, "minbuyout") or nil
		src = "mogul"
	end
	if type(copper) ~= "number" or copper <= 0 then return nil end
	if age then
		if age > 3 * DAY then return nil end
		local seen = Now() - math.max(0, age)
		return FileInto(book, itemID, copper, nil, src, math.floor(seen / DAY)) and seen or nil
	end
	local key, today = tostring(src), Today()
	local was = last[itemID]
	if type(was) == "table" and was[1] == key and was[2] == copper then return nil end
	last[itemID] = { key, copper, today }
	return FileInto(book, itemID, copper, nil, src, today) and Now() or nil
end

-- (Shown only while the job runs: hidden once its list is done, or when it has none.)
local SightStep
sightWorker:SetScript("OnUpdate", function() SightStep() end)
function SightStep()
	local list = sight.list
	if not list then
		sightWorker:Hide()
		return
	end
	local book, last = HistoryBook(), HistoryBook(nil, "sighted")
	local stop = math.min(#list, sight.head + SIGHT_PER_FRAME - 1)
	for i = sight.head, stop do
		local seen = Sight(list[i], book, last)
		if seen and seen > (sight.read or 0) then sight.read = seen end
	end
	sight.head = stop + 1
	if sight.head > #list then
		sight.list = nil
		sightWorker:Hide()
		-- (When the picked addon's or DaylightMogul's prices last filed a price for this house after a
		-- visit: what Prices.HouseRead takes for a read of the whole house. The time the newest
		-- price it filed was seen, not the visit's (an aged price may be up to three days old). A
		-- visit that filed none, the addon knowing no price here or only old, unchanged or already
		-- filed ones, is no read: ADV3-COV-EMPTYREAD. An addon that scans with no lowest buyout to
		-- file (Auctioneer) gives the time of its own last full scan of this house instead, kept here
		-- so it still counts once that addon's scan data isn't loaded.)
		local b, mark = Book(), math.max(sight.read or 0, ExternalRead() or 0)
		sight.read = nil
		if mark > 0 and mark > (type(b.sighted) == "number" and b.sighted or 0) then b.sighted = mark end
	end
end

-- Starts the job (a job already running starts over). True when there is one to do.
function Prices.Sightings()
	if not ns.Get("useAH") then return false end
	local external = ns.Sources and ns.Sources.External()
	if not external and not Prices.Mogul() then return false end
	local list = {}
	for itemID in pairs(Wanted()) do list[#list + 1] = itemID end
	if #list == 0 then return false end
	sight.list, sight.head, sight.read = list, 1, nil
	sightWorker:Show()
	return true
end

-- Old days out, once a login (Prices.Prune): FileInto drops an item's old days only when it files
-- that item again, so an item never seen again kept them. Every item's days at or before two
-- weeks ago go, and an item left with none goes. The sighted shelf keeps its entries whatever their
-- age (one small entry an item, only items recipes use, make or disenchant into): each is what
-- stops an unchanged number from an addon that keeps no age (TSM) being filed again as a new day,
-- so dropping one, 5.2.0's { key, copper } included, would give that item a Price Day that never
-- happened. Only an entry that isn't one goes.
-- PRUNE_PER_FRAME items a frame, then it stops (no ticker; its OnUpdate set only while it runs).
local PRUNE_PER_FRAME = 300
local prune = { keys = nil, head = 1 }
local pruneWorker = CreateFrame("Frame")
pruneWorker:Hide()
local function PruneStep(self)
	local keys = prune.keys
	if not keys then
		self:SetScript("OnUpdate", nil)
		return self:Hide()
	end
	local book, last = HistoryBook(), HistoryBook(nil, "sighted")
	local oldest = Today() - KEEP_DAYS
	local stop = math.min(#keys, prune.head + PRUNE_PER_FRAME - 1)
	for i = prune.head, stop do
		local id = keys[i]
		local h = book[id]
		if type(h) == "table" then
			while type(h[1]) == "number" and h[1] <= oldest do
				for _ = 1, 4 do table.remove(h, 1) end
			end
			if #h == 0 then book[id] = nil end
		elseif h ~= nil then
			book[id] = nil
		end
		local was = last[id]
		if was ~= nil and not (type(was) == "table" and type(was[1]) == "string" and type(was[2]) == "number") then
			last[id] = nil
		end
	end
	prune.head = stop + 1
	if prune.head > #keys then
		prune.keys = nil
		self:SetScript("OnUpdate", nil)
		self:Hide()
	end
end

-- Starts the sweep (one under way starts over). True when there is anything to go over.
function Prices.Prune()
	local seen, keys = {}, {}
	for id in pairs(HistoryBook()) do
		seen[id] = true
		keys[#keys + 1] = id
	end
	for id in pairs(HistoryBook(nil, "sighted")) do
		if not seen[id] then keys[#keys + 1] = id end
	end
	if #keys == 0 then return false end
	prune.keys, prune.head = keys, 1
	pruneWorker:SetScript("OnUpdate", PruneStep)
	pruneWorker:Show()
	return true
end

-- Prices changed (Daylight UI's, a scan's batch or a search of its; a price ladder read): what's
-- worked out from prices is forgotten now, which costs nothing until someone asks, and the buy
-- lists follow at once. The pages are drawn again once things have been quiet for half a second,
-- and not at all while a check of prices runs: once, when it ends (now = true).
local later = false
local function Redraw()
	later = false
	if Prices.Checking() then return end
	-- (A plugin hears of it once things are quiet: API.lua's OnPrices.)
	if ns.PricesHeard then ns.PricesHeard() end
	if ns.Route and ns.Route.Forget then ns.Route.Forget("prices") end
	if ns.ShowingPlan() then ns.Changed() end
end
local quietAt = 0
local function Wait()
	local left = quietAt - GetTime()
	if left > 0.01 then
		C_Timer.After(left, Wait)
	else
		Redraw()
	end
end
function Touched(now)
	if ns.Calc then ns.Calc.Forget() end
	if ns.Shop then ns.Shop.Refresh() end
	if now then return Redraw() end
	quietAt = GetTime() + 0.5
	if later then return end
	later = true
	C_Timer.After(0.5, Wait)
end

local function DaylightChanged() Touched() end

-- Prices changed somewhere else (PriceSources.lua: the picked addon's).
function Prices.Changed() Touched() end

local function HearDaylight()
	local D = _G.DaylightUI
	if type(D) ~= "table" or ns.standalone then return end
	-- (Its public event, API.md "Auction House prices", from API 1.15; its module's own before that.
	-- DaylightUI.On takes any name without a word, so the version is what says it will ever fire.)
	local A = rawget(D, "API")
	local major = type(A) == "table" and tonumber(A.major) or 0
	local minor = type(A) == "table" and tonumber(A.minor) or 0
	if (major > 1 or (major == 1 and minor >= 15)) and type(D.On) == "function"
		and pcall(D.On, "AuctionPricesChanged", DaylightChanged) then
		return
	end
	if type(D.GetModule) ~= "function" then return end
	local ok, mod = pcall(D.GetModule, D, "AuctionHouse")
	local m = ok and type(mod) == "table" and mod.ns or nil
	if type(m) == "table" and type(m.On) == "function" then pcall(m.On, "PricesChanged", DaylightChanged) end
end

-- ---------------------------------------------------------------------------------------------
-- Price steps
-- ---------------------------------------------------------------------------------------------

-- A ladder is believed this long. Long enough to check prices, walk the list and buy; short enough
-- that the list doesn't cost a purchase by auctions that were sold a while ago. Past it the buy
-- list goes back to "about": the lowest price times the count.
local FRESH = 15 * 60
Prices.FRESH = FRESH

local steps = {}          -- realm key -> itemID -> { at, list = { { q, p }, ... } cheapest first, full }

local function Ladders()
	local key = ns.Store.RealmKey()
	local t = steps[key]
	if not t then
		t = {}
		steps[key] = t
	end
	return t
end

-- An item's steps as last read, when that was no longer than FRESH ago:
-- { at = time(), list = { { q = how many, p = copper each }, ... }, full = the whole ladder was read }.
-- An empty list: none were for sale. nil: not read, or too long ago.
function Prices.Steps(itemID)
	local e = Ladders()[itemID]
	if not e or Now() - e.at > FRESH then return nil end
	return e
end

-- When steps read at `at` stop being fresh, what was drawn from them ("Exact Costs", "Sure") is
-- drawn again: one C_Timer.After per minute of reads, each firing once (not a ticker, never
-- rescheduled). Calc.Expire throws the kept answers away on the next read as well.
local expiring = {}       -- minute -> true while its one-shot waits
function ExpireLater(at)
	local minute = math.ceil((at + FRESH) / 60)
	if expiring[minute] then return end
	expiring[minute] = true
	C_Timer.After(math.max(1, minute * 60 - Now() + 1), function()
		expiring[minute] = nil
		Touched()
	end)
end

-- Keeps an item's steps: rows = { { q, p }, ... } in any order (rows of one price are joined).
function Prices.SetSteps(itemID, rows, full)
	if type(itemID) ~= "number" or type(rows) ~= "table" or not Wanted()[itemID] then return end
	local list = {}
	for _, r in ipairs(rows) do
		local q, price = tonumber(r.q), tonumber(r.p)
		if q and price and q > 0 and price > 0 then list[#list + 1] = { q = q, p = price } end
	end
	table.sort(list, function(a, b) return a.p < b.p end)
	local joined = {}
	for _, r in ipairs(list) do
		local last = joined[#joined]
		if last and last.p == r.p then last.q = last.q + r.q else joined[#joined + 1] = r end
	end
	Ladders()[itemID] = { at = Now(), list = joined, full = full ~= false }
	ExpireLater(Now())
	-- (The lowest price kept between sessions follows: the first step's, with how many are up.)
	if joined[1] then
		local up = 0
		for _, r in ipairs(joined) do up = up + r.q end
		Seen(itemID, joined[1].p, Book().items, Now(), up)
	end
	Touched()
end

-- `count` of an item bought just now: gone from its cheapest steps (what a purchase takes).
function Prices.Took(itemID, count)
	local e = Ladders()[itemID]
	if not e or type(count) ~= "number" then return end
	while count > 0 and e.list[1] do
		local first = e.list[1]
		if first.q > count then
			first.q = first.q - count
			count = 0
		else
			count = count - first.q
			table.remove(e.list, 1)
		end
	end
	Touched()
end

-- A commodity's search result, every row (GetNumCommoditySearchResults /
-- GetCommoditySearchResultInfo, AuctionHouseDocumentation.lua:504-517, :240-254; a row is
-- { quantity, unitPrice, numOwnerItems, containsOwnerItem, ... } :1620-1634). What's the player's
-- own in a row (numOwnerItems) is left out: it can't be bought.
local function ReadCommodity(itemID)
	local count, get = C_AuctionHouse.GetNumCommoditySearchResults, C_AuctionHouse.GetCommoditySearchResultInfo
	if type(count) ~= "function" or type(get) ~= "function" or type(itemID) ~= "number" then return end
	-- (An item no recipe uses: its rows aren't read. SetSteps would drop them anyway. Audit OPT-A-6.)
	if not Wanted()[itemID] then return end
	local ok, n = pcall(count, itemID)
	if not ok or type(n) ~= "number" then return end
	local rows = {}
	for i = 1, n do
		local got, r = pcall(get, itemID, i)
		if got and type(r) == "table" and type(r.unitPrice) == "number" and type(r.quantity) == "number" then
			local own = r.containsOwnerItem and tonumber(r.numOwnerItems) or 0
			rows[#rows + 1] = { q = r.quantity - math.min(own, r.quantity), p = r.unitPrice }
		end
	end
	local full = true
	if type(C_AuctionHouse.HasFullCommoditySearchResults) == "function" then
		local got, all = pcall(C_AuctionHouse.HasFullCommoditySearchResults, itemID)
		if got and all == false then full = false end
	end
	Prices.SetSteps(itemID, rows, full)
end

-- An item search's result (auctions of single items, :374-388; a row is { quantity, buyoutAmount,
-- containsOwnerItem, ... } :1665-1684): each auction with a buyout that isn't the player's own is
-- a step of its quantity at its buyout (the price of one).
local function ReadItem(itemKey)
	local count, get = C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetItemSearchResultInfo
	if type(count) ~= "function" or type(get) ~= "function" or type(itemKey) ~= "table" or not itemKey.itemID then return end
	if not Wanted()[itemKey.itemID] then return end
	local ok, n = pcall(count, itemKey)
	if not ok or type(n) ~= "number" then return end
	local rows = {}
	for i = 1, n do
		local got, r = pcall(get, itemKey, i)
		if got and type(r) == "table" and type(r.buyoutAmount) == "number" and r.buyoutAmount > 0
			and r.containsOwnerItem ~= true then
			rows[#rows + 1] = { q = tonumber(r.quantity) or 1, p = r.buyoutAmount }
		end
	end
	local full = true
	if type(C_AuctionHouse.HasFullItemSearchResults) == "function" then
		local got, all = pcall(C_AuctionHouse.HasFullItemSearchResults, itemKey)
		if got and all == false then full = false end
	end
	Prices.SetSteps(itemKey.itemID, rows, full)
end

-- ---------------------------------------------------------------------------------------------
-- "Check Prices": the steps of a list of items, one search each, one at a time
-- ---------------------------------------------------------------------------------------------
-- The game takes one Auction House message at a time (C_AuctionHouse.IsThrottledMessageSystemReady,
-- :825-832) and 100 searches a minute (SendSearchQuery's note, :1031-1044; it is not a
-- hardware-only call: no HasRestrictions on it, unlike PlaceBid or StartCommoditiesPurchase).
--
-- With Daylight UI's own Auction House running, every request of its goes through its one line
-- (DaylightUI_AuctionHouse\AH.lua:1-58: one in flight, first in first out, sent only when the
-- game is ready, the searches counted against the 100 a minute). A search of ours sent beside that
-- line would take the game's one slot from under it. So ours go through it: its
-- ns.Search.Item(itemID, done) (Search.lua:1-33, :413-435) queues a search on that line, waits for
-- the item's key, reads every page and answers done(rows, reason, auctions), auctions being the
-- raw rows cheapest first, a commodity's { unit, qty, own } per price, an item's { unit (0: bid
-- only), qty, own } (Search.lua:192-232). Its Buy page shows only what its own calls answered
-- (each caller gets its own copy of the rows, Search.lua:111-129), so a search of ours changes
-- nothing on it. Not part of Daylight UI's API: every step is checked and wrapped, and without it
-- the game is asked directly, as below.
--
-- Without it (the game's own window, a Daylight UI before 2.0): SendSearchQuery(MakeItemKey(id),
-- price order, false) once the game says it is ready and knows the item's key (it ignores a search
-- for a key it has no info on: GetItemKeyInfo first, as Daylight UI found, Search.lua:36-40); the
-- answer is COMMODITY_SEARCH_RESULTS_UPDATED(itemID) or ITEM_SEARCH_RESULTS_UPDATED(itemKey), read
-- by the same code as any other search result. The game's window doesn't change what it shows for
-- a result it didn't ask for: its frame only clears width caches (Blizzard_AuctionHouseFrame.lua:
-- 422-432) and an open price list draws its own item again (Blizzard_AuctionHouseCommoditiesList
-- .lua:46-55).
--
-- Never while a purchase is being made (ours heard through Shop.Buying, Daylight UI's
-- ns.Buy.Pending(), Buy.lua:101, the game's buy dialog or buyout question up), never with
-- DaylightMogul owning the Auction House, and it ends when the window closes.
local GAP = 0.7            -- seconds between two searches of ours (the game's limit is 100 a minute)
local ANSWER = 8           -- seconds an answer is waited for before the next item is asked
local run                  -- { ids, at, total, token, onChange, owner }
local tokens = 0           -- the last token given out: never one twice, so a stopped run's wait can't move the next run on
local ahOpen = false       -- (also the full scan's, below)

-- Daylight UI's Auction House module (GloweyLib's AH.Module), not while DaylightMogul owns the house.
local function DaylightHouse()
	local D = _G.DaylightUI
	if type(D) ~= "table" or D.ahMogul == true then return nil end
	return ns.AH.Module()
end

-- Whether something is being bought right now: nothing is asked of the Auction House then.
local function Buying()
	-- (Ours: the purchase Store.lua heard confirmed and not answered yet, Store.Confirming; a
	-- vendor's buy run, Shop.Buying, which can't be under way at the Auction House but costs nothing
	-- to ask.)
	if ns.Store and ns.Store.Confirming and ns.Store.Confirming() then return true end
	if ns.Shop and ns.Shop.Buying and ns.Shop.Buying() then return true end
	-- (Daylight UI's, the game's buy dialog, its buyout question: GloweyLib's AH.Buying.)
	return ns.AH.Buying()
end

-- AHDB holds its own Auction House requests while ours run (PriceSources.lua: Sources.Busy).
local function Hold(key, on)
	if ns.Sources then ns.Sources.Busy(key, on) end
end

function Prices.CanCheck()
	return ahOpen and not Prices.Mogul() and C_AuctionHouse ~= nil and ns.Get("useAH") and true or false
end

-- done, total while a check runs; nil otherwise.
function Prices.Checking()
	if not run then return nil end
	return run.at - 1, run.total
end

-- (The Auction House strip says how far any check is, whoever started it: drawn again too.)
local function Told()
	if run and ns.Shop then ns.Shop.Refresh() end
	if run and run.onChange then pcall(run.onChange) end
end

-- Ends the check. owner (optional): only one started under that name (Prices.Check), anyone else's goes on.
function Prices.StopCheck(owner)
	if not run or (owner ~= nil and run.owner ~= owner) then return end
	local was = run
	run = nil
	Hold("check", false)
	Touched(true)
	if was.onChange then pcall(was.onChange) end
end

local Next

-- Next, a moment later, for this run and item only: a stopped check's wait does nothing in the one after it.
local function NextIn(wait)
	local token = run.token
	C_Timer.After(wait, function()
		if run and run.token == token then Next() end
	end)
end

-- One item answered (or given up on): on to the next, a moment later.
local function Advance(token, wait)
	if not run or run.token ~= token then return end
	run.at = run.at + 1
	tokens = tokens + 1
	run.token = tokens
	run.waiting, run.tries = nil, 0
	NextIn(wait or 0)
	Told()
end

-- What Daylight UI's search answered, as steps.
local function FromDaylight(itemID, rows, auctions)
	if rows == nil then return end           -- (failed: closed, timeout, uncached... not known)
	local list = {}
	for _, a in ipairs(type(auctions) == "table" and auctions or {}) do
		local unit, qty, own = tonumber(a.unit), tonumber(a.qty), tonumber(a.own) or 0
		if unit and qty and unit > 0 and qty - own > 0 then list[#list + 1] = { q = qty - own, p = unit } end
	end
	Prices.SetSteps(itemID, list, true)
end

function Next()
	if not run then return end
	if not ahOpen or not Prices.CanCheck() then return Prices.StopCheck() end
	local itemID = run.ids[run.at]
	if not itemID then return Prices.StopCheck() end
	if Buying() then
		NextIn(0.5)
		return
	end
	local token = run.token
	local m = DaylightHouse()
	if m and type(m.Search) == "table" and type(m.Search.Item) == "function" then
		-- (Its line: it waits its turn there, and its answer comes here, once.)
		local ok = pcall(m.Search.Item, itemID, function(rows, _, auctions)
			if not run or run.token ~= token then return end
			FromDaylight(itemID, rows, auctions)
			Advance(token, 0)
		end)
		if not ok then Advance(token, 0) end
		return
	end
	-- (Its search not where it was read, but its public Request there, API.md 1.18: asked through
	-- that, in its line. Its answer is only the lowest price and the count, so the steps come from
	-- the game's own result events below, as for anyone's search. Whichever comes first moves on,
	-- Answered or its callback, once (the token); the wait below when neither does.)
	local P = Published()
	if P and type(P.Request) == "function" then
		local ok, started = pcall(P.Request, itemID, function(_, price)
			Advance(token, price ~= nil and GAP or 0)
		end)
		-- (Answered at once, inside that call: the check has moved on, or ended, already.)
		if not run or run.token ~= token then return end
		if ok and started then
			run.waiting = itemID
			C_Timer.After(ANSWER, function() Advance(token, 0) end)
			return
		end
	end
	-- The game asked directly. (Daylight UI's line there but not its search: only while it's idle.)
	if m and type(m.AH) == "table" and type(m.AH.Busy) == "function" then
		local ok, busy = pcall(m.AH.Busy)
		if ok and busy then
			NextIn(0.5)
			return
		end
	end
	local ready = C_AuctionHouse.IsThrottledMessageSystemReady
	if type(ready) == "function" and not ready() then
		NextIn(0.3)
		return
	end
	if type(C_AuctionHouse.MakeItemKey) ~= "function" or type(C_AuctionHouse.SendSearchQuery) ~= "function" then
		return Prices.StopCheck()
	end
	local made, key = pcall(C_AuctionHouse.MakeItemKey, itemID)
	if not made or type(key) ~= "table" then return Advance(token, 0) end
	if type(C_AuctionHouse.GetItemKeyInfo) == "function" then
		local got, info = pcall(C_AuctionHouse.GetItemKeyInfo, key)
		if not got or info == nil then
			-- (Asked for by that call: looked at again shortly, a few times, then passed over.)
			run.tries = (run.tries or 0) + 1
			if run.tries > 10 then return Advance(token, 0) end
			NextIn(0.3)
			return
		end
	end
	local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price
	local sorts = order and { { sortOrder = order, reverseSort = false } } or {}
	if not pcall(C_AuctionHouse.SendSearchQuery, key, sorts, false) then return Advance(token, 0) end
	run.waiting = itemID
	C_Timer.After(ANSWER, function() Advance(token, 0) end)
end

-- Reads the steps of every item in ids ({ itemID, ... }), in order. onChange() after each one and
-- when it ends (for the panel's "Checking prices: 3 of 12"). False when it can't start.
-- owner (optional): the name it is started under, for Prices.StopCheck(owner).
function Prices.Check(ids, onChange, owner)
	if run or not Prices.CanCheck() or type(ids) ~= "table" or #ids == 0 then return false end
	local list = {}
	for _, itemID in ipairs(ids) do
		if type(itemID) == "number" then list[#list + 1] = itemID end
	end
	if #list == 0 then return false end
	tokens = tokens + 1
	run = { ids = list, at = 1, total = #list, token = tokens, tries = 0, onChange = onChange, owner = owner }
	Hold("check", true)
	Told()
	Next()
	return true
end

-- A search result came for an item (ours or anyone's): when it's the one a check waits for, on.
local function Answered(itemID)
	if run and run.waiting == itemID then Advance(run.token, GAP) end
end

-- ---------------------------------------------------------------------------------------------
-- Results, a few hundred a frame
-- ---------------------------------------------------------------------------------------------

-- (An explicit end: `#` can't be trusted on a table whose front has been cleared.)
local queue, head, tail = {}, 1, 0
local stamp               -- one time for a whole scan or browse: the lowest of an item's keys wins
local worker = CreateFrame("Frame")
worker:Hide()
local function Work()
	local items = Book().items
	local stop = math.min(tail, head + PER_FRAME - 1)
	for i = head, stop do
		local r = queue[i]
		local key = r and r.itemKey
		if key and r.minPrice then Seen(key.itemID, r.minPrice, items, stamp, r.totalQuantity) end
	end
	head = stop + 1
	if head > tail then
		queue, head, tail = {}, 1, 0
		worker:Hide()
		-- (Through the quiet wait like every other price change: a scan's pages come one after
		-- another, and each redrawing the pages at once drew them again per page.)
		Touched()
	end
end
worker:SetScript("OnUpdate", Work)

local function Queue(results)
	if type(results) ~= "table" then return end
	if tail == 0 then stamp = Now() end
	for _, r in ipairs(results) do
		tail = tail + 1
		queue[tail] = r
	end
	worker:Show()
end

-- ---------------------------------------------------------------------------------------------
-- The full scan
-- ---------------------------------------------------------------------------------------------

local scanning = false
local firstRead = false   -- a scan's first page has been read
local got = 0             -- results our scan's pages have brought so far

-- (Not while Daylight UI's own Auction House window is the one in use and its prices are read:
-- its Full scan fills the book above, and two scans would share the game's one request line.)
local function DaylightScans()
	if not Prices.Daylight() then return false end
	local D = _G.DaylightUI
	if type(D) ~= "table" or type(D.ahCovers) ~= "function" then return false end
	local ok, covers = pcall(D.ahCovers)
	return ok and covers and true or false
end

-- Who else uses the Auction House now (GloweyLib's AH claims: Glowey's Gear's sweep, AHDB's
-- flag set by another addon), as a name to show, or nil. Our own claims don't count.
local HOLDERS = { GloweyGear = "Glowey's Gear" }
function Prices.Holder()
	local AH = ns.AH
	if not (AH and type(AH.Claims) == "function") then return nil end
	local c = AH.Claims()
	for owner in pairs(type(c) == "table" and type(c.owners) == "table" and c.owners or {}) do
		local who = tostring(owner)
		if who:sub(1, 16) ~= "DaylightRecipes:" then
			-- (A claim is "<addon>:<what>": the addon's own name when it isn't one we know.)
			local name = who:match("^[^:]+") or ""
			return HOLDERS[name] or (name ~= "" and name) or L["Another addon"]
		end
	end
	local A = rawget(_G, "AuctionDB")
	if type(A) == "table" and A.ahBusy and not (type(c) == "table" and c.set) then return "Auction House DataBase" end
	return nil
end

function Prices.CanScan()
	return ahOpen and not scanning and not Prices.Mogul() and C_AuctionHouse ~= nil and not DaylightScans()
		and not (ns.Sources and ns.Sources.ScanHandedOff()) and Prices.Holder() == nil
end

function Prices.Scanning() return scanning end

-- What the scan row says (Pages.lua draws it): state, text (nil: nothing to say).
--   "off"       no scan of ours here: Auction House prices off, DaylightMogul's, the picked
--               addon's own scan, Daylight UI's Full Scan, or the Auction House shut
--   "busy"      another addon uses the Auction House now: named
--   "scanning"  ours runs
--   "ready"     the Auction House is open and ours can start
--   "done"      shut, our last scan's time to say
function Prices.ScanState()
	if not ns.Get("useAH") or Prices.Mogul() then return "off", nil end
	local X = ns.Sources and ns.Sources.External()
	if X and X.scans then
		return "off", L["Scan the Auction House with %s for fresh prices."]:format(X.name)
	end
	if scanning then return "scanning", L["Reading Auction House prices..."] end
	if ahOpen and C_AuctionHouse ~= nil and not DaylightScans() then
		local who = Prices.Holder()
		if who then return "busy", L["%s is using the Auction House."]:format(who) end
		return "ready", L["Scan Auction House Prices"]
	end
	if Prices.LastScan() and ns.Doc and ns.Doc.Ago then
		return "done", L["Auction House prices from your scan %s."]:format(ns.Doc.Ago(Prices.LastScan()))
	end
	if not Prices.Has() then
		return "off", L["No Auction House prices yet: scan from here at the Auction House, or browse it."]
	end
	return "off", nil
end

local function Ready()
	local ready = C_AuctionHouse.IsThrottledMessageSystemReady
	return not ready or ready()
end

-- A page asked for and no answer for this long: asked again, and after a few tries the scan ends
-- with what it has (the server can drop a request).
local WAIT, TRIES = 5, 3
local asked, tries = 0, 0

local function Finish(text)
	scanning = false
	Hold("scan", false)
	if text then ns.Print(text) end
	if ns.ShowingPlan() then ns.Changed() end
end

local More
local function Watch(serial)
	C_Timer.After(WAIT, function()
		if not scanning or serial ~= asked then return end
		tries = tries + 1
		if tries >= TRIES then
			Finish(L["The Auction House stopped answering: prices read so far are kept."])
		else
			More()
		end
	end)
end

function More()
	if not scanning or not ahOpen then
		scanning = false
		Hold("scan", false)
		return
	end
	-- (Someone else took the Auction House meanwhile: its browse is not ours to page through.)
	local who = Prices.Holder()
	if who then
		Finish(L["%s is using the Auction House: prices read so far are kept."]:format(who))
		return
	end
	if C_AuctionHouse.HasFullBrowseResults and C_AuctionHouse.HasFullBrowseResults() then
		Book().scanned = Now()
		Finish(L["Auction House prices read."])
		return
	end
	if not Ready() then C_Timer.After(0.3, More) return end
	pcall(C_AuctionHouse.RequestMoreBrowseResults)
	asked = asked + 1
	Watch(asked)
end

function Prices.Scan()
	if not Prices.CanScan() then return end
	if not Ready() then
		ns.Print(L["The Auction House is busy: try again in a moment."])
		return
	end
	local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
	local ok = pcall(C_AuctionHouse.SendBrowseQuery, { searchString = "", sorts = { { sortOrder = order, reverseSort = false } },
		filters = {}, itemClassFilters = {} })
	if not ok then
		ns.Print(L["The Auction House didn't take the scan."])
		return
	end
	scanning, firstRead, tries, got = true, false, 0, 0
	Hold("scan", true)
	asked = asked + 1
	Watch(asked)
	ns.Print(L["Reading Auction House prices..."])
	if ns.ShowingPlan() then ns.Changed() end
end

-- ---------------------------------------------------------------------------------------------
-- Events (only when DaylightMogul isn't there)
-- ---------------------------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event, arg)
	if event == "PLAYER_LOGIN" then
		self:UnregisterEvent("PLAYER_LOGIN")
		-- (Profit's old history, once; every addon's saved data is in by now. Then the old days out.)
		pcall(Prices.FoldProfit)
		pcall(Prices.PurgeMarket)
		pcall(Prices.Prune)
		if not Prices.Mogul() then HearDaylight() end
		-- (DaylightMogul owns the house: nothing of ours reads it, but its prices still go into the
		-- history once a visit ends.)
		if Prices.Mogul() and C_AuctionHouse then pcall(self.RegisterEvent, self, "AUCTION_HOUSE_CLOSED") end
		if Prices.Mogul() or not C_AuctionHouse then return end
		for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
			"AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED" }) do
			pcall(self.RegisterEvent, self, e)
		end
		return
	end
	if event == "AUCTION_HOUSE_SHOW" then
		ahOpen = true
		if ns.ShowingPlan() then ns.Changed() end
	elseif event == "AUCTION_HOUSE_CLOSED" then
		-- (The picked addon's or DaylightMogul's prices of this visit, into the history.)
		Prices.Sightings()
		if Prices.Mogul() then return end
		ahOpen, scanning = false, false
		Hold("scan", false)
		Prices.StopCheck()
		-- (What Daylight UI saw in its searches this visit is read from here on.)
		if Prices.Daylight() then Touched(true) end
		-- (The Queue tab's Scan button, or its Reading line, goes with the Auction House.)
		if ns.ShowingPlan() then ns.Changed() end
	elseif not ns.Get("useAH") and not scanning then
		-- Use Auction House Prices off: no result is read or saved (every reader of them is off
		-- too: Calc.lua's useAH checks; our scan and Check Prices aren't offered, CanCheck). Audit OPT-A-2.
		return
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		-- (An answer came: the watch on the last request stands down.)
		if scanning then
			asked = asked + 1
			tries = 0
		end
	end
	if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
		-- The whole list so far: read in full for a browse of yours and for a scan's first page;
		-- a scan's later pages come one by one (ADDED below).
		local results = C_AuctionHouse.GetBrowseResults()
		local n = type(results) == "table" and #results or 0
		if scanning and firstRead and n < got then
			-- A list shorter than our pages brought: a browse of someone else's replaced ours (the
			-- game keeps one browse at a time; our own pages only add to the list). It's read like any
			-- browse, and our scan stops paging: its next page would be that browse's.
			Queue(results)
			Finish(L["Another browse took the Auction House: prices read so far are kept."])
			return
		end
		if not scanning or not firstRead then
			Queue(results)
			if scanning then
				firstRead = true
				got = n
			end
		end
		if scanning then C_Timer.After(0.1, More) end
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		Queue(arg)
		if scanning and type(arg) == "table" then got = got + #arg end
		if scanning then C_Timer.After(0.1, More) end
	elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
		-- (Every row, not the first alone: the whole ladder, and its first step the lowest price.)
		ReadCommodity(arg)
		Answered(arg)
	elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
		-- (The rows follow your sort and some are bids only: the buyouts, sorted here.)
		ReadItem(arg)
		if type(arg) == "table" then Answered(arg.itemID) end
	end
end)
