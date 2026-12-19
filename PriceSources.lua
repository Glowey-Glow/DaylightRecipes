-- Glowey's Recipes: Auction House prices from another addon, when the player picks one. Seven
-- price addons for this client are known here; each is read through its own small reader below,
-- every call guarded (pcall, type checks), so a name gone in a later version of that addon makes
-- the reader answer nil and Recipes falls back to the prices it would use without it (its own,
-- Daylight UI's or DaylightMogul's: Calc.lua). Nothing of theirs is ever
-- written or switched from here, except AHDB's documented "another addon is using the Auction
-- House" flag (S.Busy below).
--
-- What other files use:
--   ns.Sources.Choice()       -> "own" | "mogul" | a reader's id   what prices are in use
--   ns.Sources.External()     -> reader or nil    the picked addon, when it is one of the seven
--                                                  and loaded
--   ns.Sources.Get(itemID, low) -> copper, age (seconds, or nil when that addon keeps none) or nil;
--                                  low: its lowest buyout (the reader's lowKind), nil when it has none
--   ns.Sources.HasLow()       -> bool   the picked addon has a lowest buyout (Price Basis: Lowest
--                                       Posting; the history files only lowest buyouts: Prices.lua)
--   ns.Sources.Quantity(itemID) -> how many were up, when the picked addon says (AHDB, ForeverForge,
--                                  AuctionMaster 11.9.3)
--   ns.Sources.ScanHandedOff()-> bool   the picked addon scans the Auction House itself, so our
--                                       own full scan isn't offered (Prices.CanScan)
--   ns.Sources.LastRead()     -> time() of the picked addon's last full scan of this house, or nil
--                                (only a reader that scans and has no lowest buyout to file says:
--                                Auctioneer; Prices.HouseRead)
--   ns.Sources.Busy(key, on)  tells AHDB that one of our scans is using the Auction House
--   ns.Sources.Due()          -> bool   the "which prices" window is still to come at this login
--   ns.Sources.ShowDialog()   the window that asks which prices to use
--   ns.Sources.CHOICES / KINDS  for the options page (Core.lua)
--
-- Source read for every name used (downloaded 2026-11-24 from CurseForge, read only; Auctionator
-- from the installed copy):
--   Auctionator 353      Source/API/v1/GetAuctionPrice.lua:1-16 GetAuctionPriceByItemID(callerID,
--                        itemID) -> copper or nil (the lowest buyout of its last scan that had the
--                        item, Source/Database/Mixin.lua:82-88); GetAuctionAge.lua:1-3
--                        GetAuctionAgeByItemID -> whole days or nil; Source/API/Internal.lua:9-13
--                        callerID must be a non-empty string; database made at PLAYER_LOGIN.
--                        (352) Source_ModernAH/API/v1/RegisterForDBUpdate.lua:1-19
--                        RegisterForDBUpdate(callerID, callback): callback() after each of its
--                        scans' prices are stored (IncrementalScan PricesProcessed, FullScan
--                        ScanComplete).
--   TradeSkillMaster 4.15.9  App/API.lua:279-284 TSM_API.GetCustomPriceValue(priceString,
--                        itemString) -> copper or nil, err (a dot call; :554-558 errors on a colon
--                        call); :535-544 itemString "i:<id>"; LibTSMApp/Source/Config/
--                        AuctionDBConfig.lua:30-54 the DB* sources; their data only comes from the
--                        TSM desktop app (LibTSMService/Source/AppHelper/AppHelper.lua:108), loaded
--                        at login; no per-item age.
--   AuctionMaster 11.8.4 src/api/API.lua:24-46 AuctionMaster.API.GetLowestPrice / GetMarketPrice
--                        (item) -> copper or nil, GetDataAge(item) -> seconds or nil; :60-73
--                        AddDataChangeListener(fn), told once a scan or search, next frame.
--                        Re-read in 11.9.3 (CurseForge file 10142192, 2026-12-09): the same, plus
--                        GetAvailableQuantity(item) -> the latest scan's count (:47-54).
-- Re-read 2026-12-09 from CurseForge downloads (R3 P9): Auctionator 359 (file 10115300):
-- GetAuctionPriceByItemID is Database:GetPrice's .m, "Last seen minimum price" (Source/Database/
-- Mixin.lua:15-26, ProcessScan's min of each item); its ModernAH folder loads on Forever (toc
-- [AllowLoadGameType cata, mists, mainline]; Forever's own Blizzard tocs use "[AllowLoadGameType
-- mainline] [ExcludeLoadGameType camelot]", so mainline takes in Forever's camelot). AHDB v2.8.4
-- (file 10091729): History.lua:318-325 LastPrice -> { ts, min, median, qty }, qty the scan's total
-- quantity (Scan.lua:231-252), a day's average quantity in its daily rollup (History.lua:5-6).
-- Re-read 2026-12-10 from CurseForge downloads (P9): TSM v4.15.12 (file 10038686): App/API.lua:279-284,
-- :535-544, :554-558 and AuctionDBConfig.lua:38-50 unchanged; its data times (AuctionDB.lua:60
-- GetAppDataUpdateTimes) are internal, not in TSM_API: no age to read. Oribos Exchange
-- 1.5.20261210 (file 10184908): OribosExchange.lua:1-38, :161-189, :220-260, :404-456 unchanged;
-- Forever data ships in dynamic\forever\data.*f.lua (toc [ExcludeLoadGameType standard]).
-- Auctioneer has two Forever ports, both folder Auc-Advanced, both read the same way: Auctioneer
-- Suite 4.0.16 (project 1722215, file 10144990) CoreAPI.lua:203 GetMarketValue, :1010-1013 a bare
-- "item:<id>" is its own item string, :584 GetScanStats, CoreScan.lua:2094 LastFullScan; and
-- Auctioneer Advanced Revisited 1.12.7.10 (project 1794685, file 10182542) CoreAPI.lua:141
-- GetMarketValue(link, key, conf, itemKey), GetSigFromLink takes an unwrapped string, :582
-- GetScanStats, CoreScan.lua:3001 LastFullScan. Auc-ScanData is load-on-demand in both.
-- ForeverForge Auction 2.16.3 (file 10183754): Market.lua:384-401 KeyFor / Get unchanged; e.low
-- the scan's lowest unit price, e.qty its total quantity, e.t time() (Market.lua:72, 1164).
--   AHDB 2.8.3           folder AuctionDB, global AuctionDB (AuctionDB.lua:16); no public API:
--                        History.lua:319-324 ADB:LastPrice(itemID, house) -> { ts (server time),
--                        min, median, qty } of the last scan that saw it, else of its last day;
--                        :329-346 ADB:Typical(itemID, house, days) -> median of daily lows, median
--                        of daily medians, days; AuctionDB.lua:178 ADB:PlayerHouse(); the house's
--                        realm is set at PLAYER_LOGIN (:124). Scan.lua:291-296 and Live.lua:267
--                        AuctionDB.ahBusy: set by other addons while they use the Auction House.
--   Auctioneer 4.0.9     folder Auc-Advanced; CoreAPI.lua:125 AucAdvanced.API.GetMarketValue(
--                        itemLink, serverKey, confidence) -> copper, seen, modules or nil; it can
--                        error (:222, :242); a number goes through GetItemInfo (nil until cached),
--                        so "item:<id>" is passed; its server key exists only after the first
--                        PLAYER_ENTERING_WORLD (CoreMain.lua:677-722): nil before.
--                        CoreAPI.lua:499-503 AucAdvanced.API.GetScanStats(serverKey) -> its scan
--                        stats (nil key: this server, Auc-ScanData ScanData.lua:379-383);
--                        CoreScan.lua:1899, 2081-2085 .LastFullScan = time() at the end of a whole
--                        unfiltered scan that wasn't cut short. Its scan data is a load-on-demand
--                        addon (Auc-ScanData) that GetScanStats loads when it isn't
--                        (CoreScan.lua:187-213, 273-281), so it is read only while loaded.
--   ForeverForge Auction 2.8.14  folder ForeverForge_Auction (needs the ForeverForge core: every
--                        file returns without it, Market.lua:41); no public API: Market.lua:376-379
--                        ForeverForgeAuction.Market.KeyFor(itemID, link) -> key; :381-397
--                        Market:Get(key) -> { low, rate (the average of the cheapest ~15%), qty,
--                        t (time()) }; :434-458 Market:Usual(key, minDays) -> 14-day usual price.
--   Oribos Exchange 1.4  OribosExchange.lua:1-38, :209-216 OEMarketInfo(item, reuse) -> table
--                        { market (4-day median on this house), region, days (since last seen,
--                        251 = over 250), age (seconds since its data was compiled) } or nil;
--                        OEMarketInfo(0) -> data loaded; data loads at the first
--                        PLAYER_ENTERING_WORLD (:460-484). Ships its data: never scans.

-- Loaded before Core.lua (its options page is built from S.CHOICES / S.KINDS as that file loads),
-- so nothing here touches Core's names until the player is logged in.

local ADDON, ns = ...
local L = ns.L

local S = {}
ns.Sources = S

local CALLER = "Glowey's Recipes"     -- Auctionator's callerID: the name of the addon asking
local DAY = 86400

local function Now() return _G.GetServerTime and _G.GetServerTime() or time() end

-- A function inside a global table, or nil.
local function Fn(t, name)
	return type(t) == "table" and type(t[name]) == "function" and t[name] or nil
end

local function Copper(v)
	return type(v) == "number" and v > 0 and v or nil
end

-- ---------------------------------------------------------------------------------------------
-- The readers. kinds: the price kinds the player can pick (Core.lua's options), the first is the
-- default. scans: the addon reads the Auction House itself (our own full scan stands down for it).
-- lowKind: the kind that is the lowest buyout of a scan ("native": its only price is one), read for
-- Price Basis' Lowest Posting and the only kind filed into the price history (a market value or a
-- median filed as a day's low would make the median of lows mean something else); nil: it has no
-- lowest buyout (Auctioneer's market value, Oribos Exchange's medians). get's third answer: how many
-- were up, when the addon says.
-- ---------------------------------------------------------------------------------------------

local oeTable = {}

local READERS = {
	{ id = "auctionator", folder = "Auctionator", name = "Auctionator", scans = true, lowKind = "native",
	  desc = L["Lowest buyout from Auctionator's last scan of the item."],
	  ready = function()
		local A = _G.Auctionator
		return Fn(type(A) == "table" and type(A.API) == "table" and A.API.v1 or nil, "GetAuctionPriceByItemID") ~= nil
	  end,
	  get = function(itemID)
		local api = _G.Auctionator.API.v1
		local ok, copper = pcall(api.GetAuctionPriceByItemID, CALLER, itemID)
		copper = ok and Copper(copper) or nil
		if not copper then return nil end
		local age
		local getAge = Fn(api, "GetAuctionAgeByItemID")
		if getAge then
			local got, days = pcall(getAge, CALLER, itemID)
			if got and type(days) == "number" then age = days * DAY end
		end
		return copper, age
	  end },

	{ id = "tsm", folder = "TradeSkillMaster", name = "TradeSkillMaster", scans = false, lowKind = "DBMinBuyout", noAge = true,
	  desc = L["TSM's prices come from the TSM desktop app; without it they're empty and Glowey's Recipes uses its own."],
	  kinds = { { "DBMarket", L["Market Value"] }, { "DBMinBuyout", L["Lowest Buyout"] },
		{ "DBRecent", L["Recent Value"] }, { "DBRegionMarketAvg", L["Region Market Average"] } },
	  ready = function() return Fn(_G.TSM_API, "GetCustomPriceValue") ~= nil end,
	  get = function(itemID, kind)
		local ok, copper = pcall(_G.TSM_API.GetCustomPriceValue, kind, "i:" .. itemID)
		copper = ok and Copper(copper) or nil
		-- (Its kind has none for the item: its lowest buyout instead.)
		if not copper and kind ~= "DBMinBuyout" then
			ok, copper = pcall(_G.TSM_API.GetCustomPriceValue, "DBMinBuyout", "i:" .. itemID)
			copper = ok and Copper(copper) or nil
		end
		return copper, nil
	  end },

	{ id = "auctionmaster", folder = "AuctionMaster", name = "AuctionMaster", scans = true, lowKind = "lowest",
	  desc = L["AuctionMaster's market price from many scans, or its latest scan's lowest buyout."],
	  kinds = { { "market", L["Market Value"] }, { "lowest", L["Lowest Buyout"] } },
	  ready = function()
		local M = _G.AuctionMaster
		return Fn(type(M) == "table" and M.API or nil, "GetLowestPrice") ~= nil
	  end,
	  get = function(itemID, kind)
		local api = _G.AuctionMaster.API
		local fn = kind == "lowest" and api.GetLowestPrice or Fn(api, "GetMarketPrice") or api.GetLowestPrice
		local ok, copper = pcall(fn, itemID)
		copper = ok and Copper(copper) or nil
		if not copper then return nil end
		local age
		local getAge = Fn(api, "GetDataAge")
		if getAge then
			local got, secs = pcall(getAge, itemID)
			if got and type(secs) == "number" then age = secs end
		end
		-- (How many its latest scan saw: GetAvailableQuantity, 11.9.3 src/api/API.lua:47-54, the
		-- count ItemStore.Get keeps; older versions have none.)
		local qty
		local getQty = Fn(api, "GetAvailableQuantity")
		if getQty then
			local got, n = pcall(getQty, itemID)
			if got and type(n) == "number" and n > 0 then qty = n end
		end
		return copper, age, qty
	  end },

	{ id = "ahdb", folder = "AuctionDB", name = "AHDB", scans = true, lowKind = "lowest",
	  desc = L["AHDB's own scan prices, for your faction's Auction House."],
	  kinds = { { "median", L["Last Scan Median"] }, { "lowest", L["Lowest Buyout"] },
		{ "typical", L["30-Day Typical Price"] } },
	  ready = function()
		local A = _G.AuctionDB
		return Fn(A, "LastPrice") ~= nil and Fn(A, "PlayerHouse") ~= nil
	  end,
	  get = function(itemID, kind)
		local A = _G.AuctionDB
		local okH, house = pcall(A.PlayerHouse, A)
		if not okH or type(house) ~= "string" then return nil end
		local ok, p = pcall(A.LastPrice, A, itemID, house)
		if not ok or type(p) ~= "table" then return nil end
		local age = type(p[1]) == "number" and math.max(0, Now() - p[1]) or nil
		-- (p[4]: how many were up at that scan, History.lua:319-324; read only when it's a count.)
		local qty = type(p[4]) == "number" and p[4] > 0 and p[4] or nil
		if kind == "typical" and Fn(A, "Typical") then
			local got, _, median = pcall(A.Typical, A, itemID, house)
			if got and Copper(median) then return median, age, qty end
		end
		-- (Its lowest buyout is only ever its min: never the median in its place, or the history
		-- would file a median as a day's low.)
		local copper
		if kind == "lowest" then copper = Copper(p[2]) else copper = Copper(p[3]) or Copper(p[2]) end
		if not copper then return nil end
		return copper, age, qty
	  end },

	{ id = "auctioneer", folder = "Auc-Advanced", name = "Auctioneer", scans = true,
	  desc = L["Auctioneer's market value, from its price statistics."],
	  ready = function()
		local A = _G.AucAdvanced
		return Fn(type(A) == "table" and A.API or nil, "GetMarketValue") ~= nil
	  end,
	  get = function(itemID)
		local ok, copper = pcall(_G.AucAdvanced.API.GetMarketValue, "item:" .. itemID)
		return ok and Copper(copper) or nil, nil
	  end,
	  -- (Its last full scan of this house: it files no lowest buyout, so this is its read of it.)
	  lastRead = function()
		if not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Auc-ScanData")) then return nil end
		local A = _G.AucAdvanced
		local f = Fn(type(A) == "table" and A.API or nil, "GetScanStats")
		if not f then return nil end
		local ok, stats = pcall(f)
		if not ok or type(stats) ~= "table" then return nil end
		local at = stats.LastFullScan
		return type(at) == "number" and at > 0 and at or nil
	  end },

	{ id = "ffauction", folder = "ForeverForge_Auction", name = "ForeverForge AH", scans = true, lowKind = "low",
	  desc = L["ForeverForge Auction's going rate (average of the cheapest listings), lowest buyout or usual price."],
	  kinds = { { "rate", L["Going Rate"] }, { "low", L["Lowest Buyout"] }, { "usual", L["Usual Price"] } },
	  ready = function()
		local A = _G.ForeverForgeAuction
		local M = type(A) == "table" and A.Market or nil
		return Fn(M, "KeyFor") ~= nil and Fn(M, "Get") ~= nil
	  end,
	  get = function(itemID, kind)
		local M = _G.ForeverForgeAuction.Market
		local okK, key = pcall(M.KeyFor, itemID)
		if not okK or key == nil then return nil end
		local ok, e = pcall(M.Get, M, key)
		if not ok or type(e) ~= "table" then return nil end
		local age = type(e.t) == "number" and math.max(0, time() - e.t) or nil
		local qty = type(e.qty) == "number" and e.qty > 0 and e.qty or nil
		if kind == "usual" and Fn(M, "Usual") then
			local got, usual = pcall(M.Usual, M, key, 2)
			if got and Copper(usual) then return usual, age, qty end
		end
		-- (Its lowest buyout is only ever its low: never the going rate in its place.)
		local copper
		if kind == "low" then copper = Copper(e.low) else copper = Copper(e.rate) or Copper(e.low) end
		if not copper then return nil end
		return copper, age, qty
	  end },

	{ id = "oribos", folder = "OribosExchange", name = "Oribos Exchange", scans = false,
	  desc = L["Oribos Exchange's prices ship with the addon (no scanning): the 4-day median for your Auction House or the region."],
	  kinds = { { "market", L["This Auction House"] }, { "region", L["Region Median"] } },
	  ready = function()
		if type(_G.OEMarketInfo) ~= "function" then return false end
		local ok, loaded = pcall(_G.OEMarketInfo, 0)
		return ok and loaded == true
	  end,
	  get = function(itemID, kind)
		local ok, o = pcall(_G.OEMarketInfo, itemID, oeTable)
		if not ok or type(o) ~= "table" then return nil end
		local copper = Copper(o[kind == "region" and "region" or "market"])
		if not copper then return nil end
		-- (How old: since its data was compiled, plus the days the item had then not been seen.
		-- 252 means a vendor sells it without limit: no age to add.)
		local age = type(o.age) == "number" and o.age or nil
		local days = tonumber(o.days)
		if age and days and days <= 251 then age = age + math.min(days, 250) * DAY end
		return copper, age
	  end },
}
S.READERS = READERS

local byId = {}
for _, r in ipairs(READERS) do byId[r.id] = r end

-- Installed and switched on for this character (the game's own list, so it can be read before
-- those addons load: the options page is built from it as the file loads).
local function Installed(folder)
	local A = C_AddOns
	if type(A) ~= "table" or type(A.DoesAddOnExist) ~= "function" or type(A.GetAddOnEnableState) ~= "function" then
		return false
	end
	local okE, exists = pcall(A.DoesAddOnExist, folder)
	if not okE or not exists then return false end
	-- (Asked for this character by GUID, as the game's own addon list asks: by name it answered
	-- for all characters, so an addon switched off here still counted.)
	local okG, guid = pcall(UnitGUID, "player")
	local okS, state
	if okG and type(guid) == "string" then okS, state = pcall(A.GetAddOnEnableState, folder, guid) end
	if not okS or type(state) ~= "number" then
		okS, state = pcall(A.GetAddOnEnableState, folder)
	end
	return okS and type(state) == "number" and state > 0 or false
end

local function Loaded(folder)
	return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(folder) and true or false
end

-- The readers of the addons installed now, in READERS' order.
local installed = {}
for _, r in ipairs(READERS) do
	if Installed(r.folder) then installed[#installed + 1] = r end
end
S.INSTALLED = installed

local function MogulLoaded()
	local M = _G.DaylightMogul
	return type(M) == "table" and type(M.API) == "table" and type(M.API.Price) == "function"
end

-- The options page's choices (Core.lua): "auto" (as before any of this: DaylightMogul's when it's
-- loaded, else our own), our own, DaylightMogul's when it's installed, and each installed addon.
S.CHOICES = { auto = L["Automatic"], own = "Glowey's Recipes" }
S.ORDER = { "auto", "own" }
if Installed("DaylightMogul") then
	S.CHOICES.mogul = "Daylight Mogul"
	S.ORDER[#S.ORDER + 1] = "mogul"
end
for _, r in ipairs(installed) do
	S.CHOICES[r.id] = r.name
	S.ORDER[#S.ORDER + 1] = r.id
end

-- Per reader with kinds: its options row's values and order, and its setting's key.
S.KINDS = {}
for _, r in ipairs(installed) do
	if r.kinds then
		local values, order = {}, {}
		for _, k in ipairs(r.kinds) do
			values[k[1]] = k[2]
			order[#order + 1] = k[1]
		end
		S.KINDS[#S.KINDS + 1] = { id = r.id, name = r.name, key = "ahKind_" .. r.id, values = values, order = order,
			default = r.kinds[1][1] }
	end
end

function S.Kind(r)
	if not r.kinds then return nil end
	local k = ns.Get("ahKind_" .. r.id)
	for _, kind in ipairs(r.kinds) do
		if kind[1] == k then return k end
	end
	return r.kinds[1][1]
end

-- What prices are in use. A pick whose addon is not loaded now falls back to "auto".
function S.Choice(get)
	local c = (get or ns.Get)("ahSource") or "auto"
	if c == "mogul" and not MogulLoaded() then c = "auto" end
	if c == "own" and MogulLoaded() then c = "auto" end
	local r = byId[c]
	if r and not (Loaded(r.folder) and r.ready()) then c = "auto" end
	if c == "auto" then return MogulLoaded() and "mogul" or "own" end
	return c
end

function S.External()
	if not ns.Get("useAH") then return nil end
	return byId[S.Choice()]
end

function S.Get(itemID, low)
	local r = S.External()
	if not r or type(itemID) ~= "number" then return nil end
	if low and not r.lowKind then return nil end
	local ok, copper, age = pcall(r.get, itemID, low and r.lowKind or S.Kind(r))
	if not ok or not Copper(copper) then return nil end
	return copper, type(age) == "number" and age or nil
end

function S.HasLow()
	local r = S.External()
	return r ~= nil and r.lowKind ~= nil
end

function S.Quantity(itemID)
	local r = S.External()
	if not r or type(itemID) ~= "number" then return nil end
	local ok, copper, _, qty = pcall(r.get, itemID, S.Kind(r))
	if not ok or not Copper(copper) then return nil end
	return type(qty) == "number" and qty > 0 and qty or nil
end

function S.ScanHandedOff()
	local r = S.External()
	return r ~= nil and r.scans == true
end

function S.LastRead()
	local r = S.External()
	if not (r and r.scans == true and type(r.lastRead) == "function") then return nil end
	local ok, at = pcall(r.lastRead)
	return ok and type(at) == "number" and at > 0 and at or nil
end

function S.Name()
	local r = S.External()
	return r and r.name or nil
end

-- ---------------------------------------------------------------------------------------------
-- AHDB's flag: it holds its own browse pass while another addon uses the Auction House (the
-- client keeps only the newest pending request, so one of the two would go unanswered). Set
-- while one of our scans or price checks runs, and cleared only when we were the ones to set it.
-- ---------------------------------------------------------------------------------------------

-- (One claim list shared with Glowey's Gear's sweep, _G.GloweyAHBusy, through GloweyLib's AH.lua:
-- each use of the Auction House is a claim of its own ("DaylightRecipes:scan", ":check"), and the
-- flag is cleared only when nobody is left. The same table and shape as the claim code before it
-- and Gear's, so each sees the others' claims; an addon that sets the flag its own way, Gear 1.3.2
-- and Recipes 3.4.0 among them, keeps it: it is cleared only when we set it.)
function S.Busy(key, on)
	ns.AH.Claim("DaylightRecipes:" .. tostring(key), on)
end

-- ---------------------------------------------------------------------------------------------
-- Prices change: theirs after their scans (AuctionMaster and Auctionator say so; the others are
-- read again when the Auction House closes) and when the pick changes (Core.lua's settings hook
-- forgets Calc).
-- ---------------------------------------------------------------------------------------------

local function Changed()
	if not S.External() then return end
	if ns.Prices and ns.Prices.Changed then ns.Prices.Changed() end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_LOGIN" then
		self:UnregisterEvent("PLAYER_LOGIN")
		pcall(self.RegisterEvent, self, "AUCTION_HOUSE_CLOSED")
		-- (Oribos Exchange and Auctioneer are ready only from the first PLAYER_ENTERING_WORLD.)
		self:RegisterEvent("PLAYER_ENTERING_WORLD")
		local M = _G.AuctionMaster
		local add = Fn(type(M) == "table" and M.API or nil, "AddDataChangeListener")
		if add then pcall(add, Changed) end
		local A = _G.Auctionator
		local reg = Fn(type(A) == "table" and type(A.API) == "table" and A.API.v1 or nil, "RegisterForDBUpdate")
		if reg then pcall(reg, CALLER, Changed) end
		return
	end
	if event == "PLAYER_ENTERING_WORLD" then self:UnregisterEvent("PLAYER_ENTERING_WORLD") end
	Changed()
end)

-- ---------------------------------------------------------------------------------------------
-- The window: which prices to use, asked when a price addon is installed that it hasn't asked
-- about before (kept per account in DaylightRecipesDB.priceAsk: folder -> true).
-- ---------------------------------------------------------------------------------------------

local function Record()
	DaylightRecipesDB = type(DaylightRecipesDB) == "table" and DaylightRecipesDB or {}
	local db = DaylightRecipesDB
	db.priceAsk = type(db.priceAsk) == "table" and db.priceAsk or {}
	return db.priceAsk
end

-- The readers loaded and ready now.
local function Ready()
	local list = {}
	for _, r in ipairs(installed) do
		if Loaded(r.folder) and r.ready() then list[#list + 1] = r end
	end
	return list
end

local function Unasked()
	local rec = Record()
	for _, r in ipairs(Ready()) do
		if not rec[r.folder] then return true end
	end
	return false
end

local API                 -- Daylight UI's or Host.lua's (ns.API, set by Core.lua), when the window is made
local W, EDGE = 560, 18
local dialog

local function Ink(fs, role) ns.Host.Ink(fs, role) end

local function Pick(id)
	dialog.pick = id
	for _, row in ipairs(dialog.rows) do
		if row:IsShown() then row.switch.SetOn(row.id == id) end
	end
end

local function Row(f)
	local row = CreateFrame("Frame", nil, f)
	row:EnableMouse(true)
	row.name = API.Text(row, "body", "LEFT")
	row.name:SetPoint("TOPLEFT", 4, -6)
	Ink(row.name, "VALUE")
	row.switch = API.Switch(row)
	row.switch:SetPoint("RIGHT", -4, 0)
	row.what = API.Text(row, "small", "LEFT")
	row.what:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
	row.what:SetWidth(W - EDGE * 2 - 4 - 70)
	row.what:SetWordWrap(true)
	Ink(row.what, "TEXT")
	-- (One pick: a switch turned on turns the others off; the one on stays on.)
	row.switch:SetScript("OnClick", function() Pick(row.id) end)
	row:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" then Pick(self.id) end
	end)
	return row
end

local function Build()
	API = ns.API
	local f = CreateFrame("Frame", "DaylightRecipesPriceSource", UIParent)
	f:SetWidth(W)
	f:SetPoint("CENTER", 0, 60)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:Hide()
	ns.SkinWindow(f, { solid = true })
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "DaylightRecipesPriceSource") end

	f.title = API.Text(f, "title", "LEFT")
	f.title:SetPoint("TOPLEFT", EDGE, -EDGE)
	f.title:SetPoint("RIGHT", f, "RIGHT", -44, 0)
	f.title:SetText(L["Which Auction House Prices?"])
	Ink(f.title, "VALUE")
	f.lead = API.Text(f, "body", "LEFT")
	f.lead:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
	f.lead:SetWidth(W - EDGE * 2)
	f.lead:SetWordWrap(true)
	-- (Its words are set as it shows, S.ShowDialog: the way to the settings is asked then.)
	Ink(f.lead, "TEXT")
	local close = API.Close(f, function() f:Hide() end)
	close:SetPoint("TOPRIGHT", -10, -10)
	-- (Another addon's look on it, as on the window's X: DaylightRecipes.API.OnDress, WindowList.lua.)
	if ns.Win and ns.Win.Dress then ns.Win.Dress(close, "close") end

	f.rows = {}
	f.foot = API.Text(f, "small", "LEFT")
	f.foot:SetWidth(W - EDGE * 2 - 8)
	f.foot:SetWordWrap(true)
	f.foot:SetText(L["Items the picked addon lacks keep the old price, from your own browsing and scans."])
	Ink(f.foot, "LABEL")

	f.apply = API.Button(f, L["Apply"], 26)
	f.apply.FitWidth(150)
	f.apply:SetPoint("BOTTOMLEFT", EDGE, EDGE)
	if type(API.MainButton) == "function" then pcall(API.MainButton, f.apply, true) end
	f.apply:SetScript("OnClick", function()
		local rec = Record()
		for _, r in ipairs(Ready()) do rec[r.folder] = true end
		f:Hide()
		-- (DaylightUI:Set, or Host.lua's stand-in without it: saved in the player's profile and
		-- told to Core.lua's settings hook, which forgets every worked-out price.)
		local DUI = ns.DUI or _G.DaylightUI
		if dialog.pick and type(DUI) == "table" and type(DUI.Set) == "function" then
			pcall(DUI.Set, DUI, ADDON, "ahSource", dialog.pick)
		end
	end)
	f.later = API.Button(f, L["Ask Me Later"], 26)
	f.later.FitWidth(150)
	f.later:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
	f.later:SetScript("OnClick", function() f:Hide() end)

	f.padFirst = function() return f.apply end
	if ns.Pad then ns.Pad.Follow(f, function() f:Hide() end) end
	f:HookScript("OnShow", function() if ns.Guide and ns.Guide.Hold then ns.Guide.Hold("prices", true) end end)
	f:HookScript("OnHide", function() if ns.Guide and ns.Guide.Hold then ns.Guide.Hold("prices", false) end end)
	dialog = f
end

function S.ShowDialog()
	local ready = Ready()
	if #ready == 0 or InCombatLockdown() then return false end
	if not dialog then Build() end
	local f = dialog
	-- Where Prices is, asked now (ns.SettingsPath, RecipesGuide.lua): Daylight UI's options rail
	-- names it as it is today, or Glowey's own window (/glowey) without Daylight UI.
	local where = ns.SettingsPath and ns.SettingsPath(L["Prices"]) or L["Prices"]
	f.lead:SetText(L["An Auction House addon is installed. Pick whose prices Glowey's Recipes uses for materials, sales and disenchants. Change it any time in %s."]:format(where))
	-- Ours (or DaylightMogul's, which stands in for ours while it's loaded) first, then each addon.
	local choices = {}
	if MogulLoaded() then
		choices[1] = { id = "mogul", name = "DaylightMogul", desc = L["DaylightMogul's prices, as before."] .. " " .. L["An unchanged price adds no Price Day."] }
	else
		choices[1] = { id = "own", name = "Glowey's Recipes",
			desc = L["What you browse and scan at the Auction House, plus Daylight UI's prices when it has them."] }
	end
	-- (An addon that gives no age (TSM) and DaylightMogul file a price only when it changes: a
	-- steady price adds no Price Day. Said on their rows, owner decision P7 (a), 2026-12-10.)
	for _, r in ipairs(ready) do
		choices[#choices + 1] = { id = r.id, name = r.name, desc = r.noAge and (r.desc .. " " .. L["An unchanged price adds no Price Day."]) or r.desc }
	end
	local y = EDGE + math.ceil(f.title:GetStringHeight() or 20) + 8 + math.ceil(f.lead:GetStringHeight() or 30) + 12
	for i, c in ipairs(choices) do
		local row = f.rows[i] or Row(f)
		f.rows[i] = row
		row.id = c.id
		row.name:SetText(c.name)
		row.what:SetText(c.desc)
		local h = 6 + math.ceil(row.name:GetStringHeight() or 14) + 3 + math.ceil(row.what:GetStringHeight() or 12) + 8
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE, -y)
		row:SetPoint("RIGHT", f, "RIGHT", -EDGE, 0)
		row:SetHeight(h)
		row:Show()
		y = y + h
	end
	for i = #choices + 1, #f.rows do f.rows[i]:Hide() end
	f.foot:ClearAllPoints()
	f.foot:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE + 4, -(y + 8))
	y = y + 8 + math.ceil(f.foot:GetStringHeight() or 14)
	f:SetHeight(y + 16 + 26 + EDGE)
	ns.SkinWindow(f, { solid = true })
	-- (On what is in use now.)
	Pick(S.Choice())
	f:Show()
	return true
end

-- At login, after everything else of ours that asks (the welcome or What's New, the window that
-- retires Professionally Lost: Retire.lua). Looked at every 2 seconds for 5 minutes; not
-- answered, asked again at the next login.
local WAIT, TRIES = 2, 150
local due = false
function S.Due() return due end

local function Busy()
	if InCombatLockdown() then return true end
	local G = ns.Guide
	if G and G.Busy and G.Busy() then return true end
	local R = ns.Retire
	if type(R) == "table" and type(R.Due) == "function" and R.Due() then return true end
	return false
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(self)
	self:UnregisterEvent("PLAYER_LOGIN")
	-- (Core.lua ran: ns.ok. Ready() needs the addons' own login work done: a few seconds on.)
	if not ns.ok then return end
	local tries = 0
	due = #installed > 0
	if not due then return end
	local function ask()
		tries = tries + 1
		if Busy() then
			if tries < TRIES then C_Timer.After(WAIT, ask) else due = false end
			return
		end
		due = false
		if Unasked() then S.ShowDialog() end
	end
	C_Timer.After(10, ask)
end)
