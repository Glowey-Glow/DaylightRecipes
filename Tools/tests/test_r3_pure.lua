-- Fix round 2 (ADV-PURE), from the round 2 tester's adv_sources.lua (the stand-ins are
-- test_pricesources.lua's): with no number at Price Basis there is no sale, never the price now.
-- PriceSources.lua: Auction House prices from another addon. Each of the seven readers against a
-- stand-in for that addon shaped as its own code is (the calls PriceSources.lua's header cites),
-- the pick and its fall-backs, the real Calc.lua using the picked price and falling back per item,
-- our own full scan standing down for an addon that scans, AHDB's busy flag (set and cleared only
-- by us), the options' choices, and the question at login (asked once per newly installed addon,
-- after the window that retires Professionally Lost, never in a fight).
-- luacheck: globals GAME ERRORS DaylightRecipesDB DaylightUI DaylightMogul UnitName C_AddOns
-- luacheck: globals Auctionator TSM_API AuctionMaster AuctionDB AucAdvanced ForeverForgeAuction OEMarketInfo
-- luacheck: globals NS
-- luacheck: read globals T ADDON_ROOT Fire
-- luacheck: ignore 212/self 241/calls
local ROOT = ADDON_ROOT

local function read(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end

local NOW = GAME.clock

-- The addons installed (folder -> true) and loaded, as the game's C_AddOns tells.
local installed = {}
function UnitName() return "Tester" end
C_AddOns.DoesAddOnExist = function(folder) return installed[folder] == true end
C_AddOns.GetAddOnEnableState = function(folder) return installed[folder] and 2 or 0 end
C_AddOns.IsAddOnLoaded = function(folder) return installed[folder] == true, installed[folder] == true end

-- Stand-ins, each answering for item 2589 (Linen Cloth) only.
local calls = {}
local function Install()
	installed = { Auctionator = true, TradeSkillMaster = true, AuctionMaster = true, AuctionDB = true,
		["Auc-Advanced"] = true, ForeverForge_Auction = true, OribosExchange = true }
	Auctionator = { API = { v1 = {
		GetAuctionPriceByItemID = function(caller, id)
			if type(caller) ~= "string" or caller == "" then error("Invalid callerID. Use the name of your add-on.") end
			calls.auctionator = caller
			return id == 2589 and 110 or nil
		end,
		GetAuctionAgeByItemID = function(_, id) return id == 2589 and 2 or nil end,
		RegisterForDBUpdate = function(caller, fn)
			if type(caller) ~= "string" or type(fn) ~= "function" then error("Usage RegisterForDBUpdate(string, function)") end
			calls.atrListener = fn
		end,
	} } }
	TSM_API = {}
	function TSM_API.GetCustomPriceValue(price, item)
		if price == TSM_API then error("colon call") end
		if not item:match("^[ip]:%d+") then error("bad item string") end
		calls.tsm = price .. "|" .. item
		-- (2593: only a lowest buyout known.)
		if item == "i:2593" then return price == "DBMinBuyout" and 66 or nil end
		if item ~= "i:2589" then return nil, "no data" end
		return ({ DBMarket = 120, DBMinBuyout = 100, DBRecent = 115, DBRegionMarketAvg = 130 })[price]
	end
	AuctionMaster = { API = {
		GetLowestPrice = function(item) return item == 2589 and 90 or nil end,
		GetMarketPrice = function(item) return item == 2589 and 125 or nil end,
		GetDataAge = function(item) return item == 2589 and 600 or nil end,
		AddDataChangeListener = function(fn) calls.amListener = fn return true end,
	} }
	AuctionDB = {}
	function AuctionDB:PlayerHouse() return "Alliance" end
	function AuctionDB:LastPrice(id, house)
		if house ~= "Alliance" or id ~= 2589 then return nil end
		return { NOW - 3600, 95, 105, 40 }
	end
	function AuctionDB:Typical(id) if id == 2589 then return 97, 108, 12 end end
	AucAdvanced = { API = { GetMarketValue = function(link)
		if type(link) ~= "string" then error("needs a link") end
		if link == "item:2589" then return 140, 30, 3 end
	end } }
	local Market = {}
	function Market.KeyFor(id) return tostring(id) end
	function Market:Get(key) if key == "2589" then return { low = 88, rate = 99, qty = 50, t = NOW - 120 } end end
	function Market:Usual(key) if key == "2589" then return 101, 14 end end
	ForeverForgeAuction = { Market = Market }
	function OEMarketInfo(item, t)
		if item == 0 then return true end
		if item ~= 2589 then return nil end
		t = t or {}
		for k in pairs(t) do t[k] = nil end
		t.market, t.region, t.days, t.age = 150, 160, 1, 7200
		return t
	end
end

-- PriceSources.lua loaded again over NS (as the game loads it: before Core.lua, with what's
-- installed now), and the real Calc.lua again over the mocks' stand-in.
local S
local function Load()
	assert(loadstring(read("PriceSources.lua"), "@PriceSources.lua"))("DaylightRecipes", NS)
	S = NS.Sources
end
local function RealCalc()
	assert(loadstring(read("Floors.lua"), "@Floors.lua"))("DaylightRecipes", NS)
	assert(loadstring(read("Calc.lua"), "@Calc.lua"))("DaylightRecipes", NS)
	return NS.Calc
end

local function Pick(id, kind)
	GAME.settings.ahSource = id
	if kind then GAME.settings["ahKind_" .. id] = kind end
	if NS.Calc and NS.Calc.Forget then NS.Calc.Forget() end
end

Install()
Load()


-- ===== tester round 2 =====
-- The sale/cost number when Calc.Basis has nothing (picked addon with no lowest buyout, no history
-- of ours): what reaches the player must be called what it is. ADV-8's fix makes Calc.Basis nil,
-- but Calc.SaleUnit / Worth / BuyEstimate then take the price now (Auctioneer's market value)
-- while Profit's tooltip says "Sale priced at the Median (14 Days)." and shows no basis line.
T.case("ADV-PURE-1: Auctioneer, Median, no history: the sale number is not Auctioneer's market value under the Median's name", function()
	local Calc = RealCalc()
	Pick("auctioneer")
	GAME.settings.priceBasis = nil
	NS.Prices.Get = function() return nil end
	Calc.Forget()
	local basis = Calc.Basis(2589)
	local sale = Calc.SaleUnit(2589)
	local info = Calc.PriceInfo(2589)
	-- Player view: Profit's tooltip labels the sale with R.BasisWord(s.basisHow) only when s.basis;
	-- its footer says "Sale priced at the Median (14 Days)." whatever.
	T.ok(not (sale and not basis), ("a sale of %s is used (Calc.SaleUnit) with no basis (Calc.Basis nil): it is Auctioneer's market value %s, called Median on the Profit tab"):format(tostring(sale), tostring(info and info.price)))
	T.eq(info and info.price, 140, "the price now is still known (Check Prices, the material's line)")
	Calc.Vendor = function() return nil end   -- (Linen Cloth: no vendor sells it)
	T.eq((Calc.PlanCost(2589, 1)), nil, "no cost at the market value either (BuyEstimate at the basis only)")
	T.eq((Calc.RoutePrice(2589)), 140, "the route's solver may still steer by it (never shown)")
	NS.Prices.Get = nil
	Pick("auto")
end)

T.case("ADV-PURE-2: TSM on DBMarket, item with no DBMinBuyout, Median short: cost/sale at DBMarket unlabeled", function()
	local Calc = RealCalc()
	local was = TSM_API.GetCustomPriceValue
	TSM_API.GetCustomPriceValue = function(price, item)
		if item == "i:2594" then return price == "DBMarket" and 500 or nil end
		return was(price, item)
	end
	Pick("tsm", "DBMarket")
	GAME.settings.priceBasis = nil
	NS.Prices.Get = function() return nil end
	Calc.Forget()
	local basis = Calc.Basis(2594)
	local sale = Calc.SaleUnit(2594)
	T.ok(not (sale and not basis), ("sale %s used with Calc.Basis nil (TSM DBMarket under the Median's name)"):format(tostring(sale)))
	TSM_API.GetCustomPriceValue = was
	NS.Prices.Get = nil
	Pick("auto")
end)

-- Readers with junk shapes never error and never give a lowest that isn't one.
T.case("readers: junk min/low/qty shapes", function()
	local wasLast, wasGet = AuctionDB.LastPrice, ForeverForgeAuction.Market.Get
	function AuctionDB:LastPrice(id) if id == 2589 then return { "ts", "95", -1, { 3 } } end end
	function ForeverForgeAuction.Market:Get(key) if key == "2589" then return { low = -5, rate = 0 / 0, qty = "50", t = "x" } end end
	Pick("ahdb", "lowest")
	T.eq((S.Get(2589, true)), nil, "AHDB string min: nil")
	T.eq(S.Quantity(2589), nil, "AHDB table qty: nil")
	Pick("ffauction", "low")
	local ok, v = pcall(S.Get, 2589, true)
	T.ok(ok, "no error")
	T.eq(v, nil, "negative low: nil")
	local ok2, v2 = pcall(S.Get, 2589)
	T.ok(ok2 and (v2 == nil), "NaN rate, negative low: nil (got " .. tostring(v2) .. ")")
	AuctionDB.LastPrice, ForeverForgeAuction.Market.Get = wasLast, wasGet
	local wq = AuctionMaster.API.GetAvailableQuantity
	AuctionMaster.API.GetAvailableQuantity = function() error("boom") end
	Pick("auctionmaster", "market")
	T.eq((S.Get(2589)), 125, "AuctionMaster price still read when its count throws")
	T.eq(S.Quantity(2589), nil, "count nil")
	AuctionMaster.API.GetAvailableQuantity = wq
	Pick("auto")
end)

return T.done()
