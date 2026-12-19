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
-- luacheck: ignore 212/self
local ROOT = ADDON_ROOT

local function read(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end

local DAY = 86400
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

T.case("every installed addon is offered, in order, after Automatic and our own", function()
	T.eq(table.concat(S.ORDER, ","), "auto,own,auctionator,tsm,auctionmaster,ahdb,auctioneer,ffauction,oribos", "choices")
	T.eq(#S.INSTALLED, 7, "seven installed")
	-- (5.2.0: the dropdown's closed box holds about 15 characters (~108 px). Each addon by its own
	-- name, short where it has one: AHDB (its CurseForge title, "Auction House DataBase aka AHDB"),
	-- ForeverForge AH (its /ffah command); measured at 12 px in Daylight UI's fonts: 35 and 99 px.)
	T.eq(S.CHOICES.ahdb, "AHDB", "AHDB's own short name")
	T.eq(S.CHOICES.ffauction, "ForeverForge AH", "ForeverForge Auction, short")
	for id, name in pairs(S.CHOICES) do
		T.ok(#name <= 16, "dropdown choice fits the closed box: " .. id .. " = " .. name)
	end
	T.eq(S.CHOICES.mogul, nil, "no DaylightMogul installed: not offered")
	local keys = {}
	for _, k in ipairs(S.KINDS) do keys[#keys + 1] = k.key .. "=" .. k.default end
	T.eq(table.concat(keys, ","), "ahKind_tsm=DBMarket,ahKind_auctionmaster=market,ahKind_ahdb=median,ahKind_ffauction=rate,ahKind_oribos=market",
		"the kinds rows and their defaults")
end)

T.case("each reader gives copper and an age, the default kind first", function()
	local want = {
		auctionator = { 110, 2 * DAY }, tsm = { 120, nil }, auctionmaster = { 125, 600 }, ahdb = { 105, 3600 },
		auctioneer = { 140, nil }, ffauction = { 99, 120 }, oribos = { 150, 7200 + DAY },
	}
	for id, w in pairs(want) do
		Pick(id)
		T.eq(S.Choice(), id, id .. " picked")
		local copper, age = S.Get(2589)
		T.eq(copper, w[1], id .. " price")
		T.eq(age, w[2], id .. " age")
		T.eq(S.Get(2592), nil, id .. ": an item it doesn't know has no price")
	end
	T.eq(calls.auctionator, "Glowey's Recipes", "Auctionator is told who asks")
end)

T.case("the other kinds", function()
	local want = {
		{ "tsm", "DBMinBuyout", 100 }, { "tsm", "DBRecent", 115 }, { "tsm", "DBRegionMarketAvg", 130 },
		{ "auctionmaster", "lowest", 90 }, { "ahdb", "lowest", 95 }, { "ahdb", "typical", 108 },
		{ "ffauction", "low", 88 }, { "ffauction", "usual", 101 }, { "oribos", "region", 160 },
	}
	for _, w in ipairs(want) do
		Pick(w[1], w[2])
		T.eq((S.Get(2589)), w[3], w[1] .. " " .. w[2])
	end
	Pick("tsm", "NotAKind")
	T.eq((S.Get(2589)), 120, "a kind that isn't one: the default")
	T.eq(calls.tsm, "DBMarket|i:2589", "TSM is asked by a dot call with its item string")
end)

T.case("TSM: its lowest buyout when the picked kind has none for the item", function()
	Pick("tsm", "DBRecent")
	T.eq((S.Get(2593)), 66, "DBRecent empty: DBMinBuyout")
	T.eq((S.Get(2589)), 115, "DBRecent there: DBRecent")
	T.eq(S.Get(2592), nil, "neither: none")
end)

T.case("a reader that errors or changed shape answers nil, never an error", function()
	Pick("auctioneer")
	local was = AucAdvanced.API.GetMarketValue
	AucAdvanced.API.GetMarketValue = function() error("boom") end
	T.eq(S.Get(2589), nil, "it errors")
	AucAdvanced.API.GetMarketValue = was
	Pick("ahdb")
	local last = AuctionDB.LastPrice
	AuctionDB.LastPrice = function() return "not a table" end
	T.eq(S.Get(2589), nil, "a value of another shape")
	AuctionDB.LastPrice = last
	Pick("oribos")
	OEMarketInfo = nil
	T.eq(S.Choice(), "own", "gone after an update: back to our own")
	Install()
end)

T.case("the pick falls back: not loaded, our own while DaylightMogul runs, Automatic", function()
	Pick("auctionmaster")
	installed.AuctionMaster = nil
	T.eq(S.Choice(), "own", "not loaded now: Automatic, which is our own")
	installed.AuctionMaster = true
	T.eq(S.Choice(), "auctionmaster", "loaded again")
	Pick("auto")
	T.eq(S.Choice(), "own", "Automatic without DaylightMogul")
	DaylightMogul = { API = { Price = function() return 77 end } }
	T.eq(S.Choice(), "mogul", "Automatic with DaylightMogul")
	Pick("own")
	T.eq(S.Choice(), "mogul", "our own isn't one while DaylightMogul runs the house")
	Pick("oribos")
	T.eq(S.Choice(), "oribos", "an addon can be picked over DaylightMogul")
	DaylightMogul = nil
	Pick("mogul")
	T.eq(S.Choice(), "own", "DaylightMogul picked, not loaded")
	GAME.settings.useAH = false
	Pick("oribos")
	T.eq(S.External(), nil, "Auction House prices off: no addon's")
	GAME.settings.useAH = true
end)

T.case("Calc uses the picked addon's price, and per item falls back to what it used before", function()
	local Calc = RealCalc()
	NS.Prices.Get = function(id) if id == 2592 then return 33 end end
	Pick("auctionator")
	T.eq(Calc.AH(2589), 110, "the picked price")
	T.eq(Calc.AH(2592), 33, "an item it has none for: our own")
	T.eq(Calc.AHAge(2589), 2 * DAY, "its age")
	T.ok(Calc.HasAH(), "Auction House prices are there")
	Pick("tsm")
	T.eq(Calc.AHAge(2589), nil, "TSM keeps no age: none (never called stale)")
	Pick("own")
	T.eq(Calc.AH(2589), nil, "our own: theirs isn't read")
	T.eq(Calc.AH(2592), 33, "our own")
end)

T.case("Lowest Posting reads each addon's lowest buyout; one with none falls back to ours (P2, P8)", function()
	local want = { auctionator = 110, tsm = 100, auctionmaster = 90, ahdb = 95, ffauction = 88 }
	for id, copper in pairs(want) do
		Pick(id)
		T.eq((S.Get(2589, true)), copper, id .. ": its lowest buyout")
		T.ok(S.HasLow(), id .. " has one")
	end
	Pick("tsm")
	S.Get(2589, true)
	T.eq(calls.tsm, "DBMinBuyout|i:2589", "TSM is asked for DBMinBuyout")
	for _, id in ipairs({ "auctioneer", "oribos" }) do
		Pick(id)
		T.eq(S.Get(2589, true), nil, id .. ": no lowest buyout")
		T.eq(S.HasLow(), false, id .. " says so")
	end
	local Calc = RealCalc()
	NS.Prices.Get = function(id) if id == 2589 then return 44 end end
	Pick("oribos", "market")
	GAME.settings.priceBasis = "lowest"
	Calc.Forget()
	T.eq(Calc.AH(2589), 44, "Oribos Exchange with Lowest Posting: our own (or Daylight UI's) price")
	GAME.settings.priceBasis = nil
	Calc.Forget()
	T.eq(Calc.AH(2589), 150, "Median: its market price as before")
	NS.Prices.Get = nil
end)

T.case("P3: AHDB and ForeverForge say how many were up", function()
	Pick("ahdb")
	T.eq(S.Quantity(2589), 40, "AHDB: LastPrice's fourth value")
	Pick("ffauction")
	T.eq(S.Quantity(2589), 50, "ForeverForge: Market:Get's qty")
	Pick("auctionmaster")
	T.eq(S.Quantity(2589), nil, "AuctionMaster before 11.9.3: not said")
	AuctionMaster.API.GetAvailableQuantity = function(item) return item == 2589 and 30 or nil end
	T.eq(S.Quantity(2589), 30, "AuctionMaster 11.9.3: GetAvailableQuantity")
	AuctionMaster.API.GetAvailableQuantity = nil
	Pick("auctionator")
	T.eq(S.Quantity(2589), nil, "Auctionator: not said")
	Pick("ahdb")
	local last = AuctionDB.LastPrice
	AuctionDB.LastPrice = function() return { NOW, 95, 105, "forty" } end
	T.eq(S.Quantity(2589), nil, "not a count: nil")
	AuctionDB.LastPrice = last
end)

T.case("our own full scan stands down for an addon that scans, not for one that ships its data", function()
	for _, id in ipairs({ "auctionator", "auctionmaster", "ahdb", "auctioneer", "ffauction" }) do
		Pick(id)
		T.ok(S.ScanHandedOff(), id .. " scans: ours isn't offered")
	end
	for _, id in ipairs({ "tsm", "oribos", "own" }) do
		Pick(id)
		T.ok(not S.ScanHandedOff(), id .. ": ours is still offered")
	end
end)

T.case("AHDB's busy flag: set while ours run, cleared only when we set it", function()
	S.Busy("scan", true)
	T.eq(AuctionDB.ahBusy, true, "set while our scan runs")
	S.Busy("check", true)
	S.Busy("scan", false)
	T.eq(AuctionDB.ahBusy, true, "still set: a price check runs")
	S.Busy("check", false)
	T.eq(AuctionDB.ahBusy, nil, "cleared when both ended")
	AuctionDB.ahBusy = true          -- another addon's
	S.Busy("scan", true)
	S.Busy("scan", false)
	T.eq(AuctionDB.ahBusy, true, "another addon's flag is left as it was")
	AuctionDB.ahBusy = nil
end)

T.case("AuctionMaster's change listener throws our worked-out prices away", function()
	Pick("auctionmaster")
	local touched = 0
	NS.Prices.Changed = function() touched = touched + 1 end
	-- (PLAYER_LOGIN: the listener is added.)
	Fire("PLAYER_LOGIN")
	T.ok(calls.amListener ~= nil, "a listener was added")
	calls.amListener()
	T.ok(touched >= 1, "told")
	-- (Closing the Auction House reads the picked addon's prices again.)
	local was = touched
	Fire("AUCTION_HOUSE_CLOSED")
	T.ok(touched > was, "read again when the Auction House closes")
	-- Auctionator says when its scans' prices are stored (RegisterForDBUpdate).
	Pick("auctionator")
	T.ok(calls.atrListener ~= nil, "Auctionator was asked to tell us")
	was = touched
	calls.atrListener()
	T.ok(touched > was, "told by Auctionator")
end)

T.case("the question: asked for addons not asked about, Apply saves the pick for all of them", function()
	DaylightRecipesDB = {}
	local set = {}
	NS.DUI = { Set = function(_, scope, key, value) set[#set + 1] = scope .. "." .. key .. "=" .. tostring(value) end }
	NS.Host = { Ink = function() end }
	local handed = {}
	NS.Win = { Dress = function(part, kind) handed[#handed + 1] = kind return part end }
	Pick("auto")
	T.ok(S.ShowDialog(), "shown")
	local f = _G.DaylightRecipesPriceSource
	NS.Win = nil
	T.eq(table.concat(handed, ","), "close", "its X handed to the dressers as a close button (API.OnDress)")
	T.ok(f and f:IsShown(), "on screen")
	local ids = {}
	for _, row in ipairs(f.rows) do if row:IsShown() then ids[#ids + 1] = row.id end end
	T.eq(table.concat(ids, ","), "own,auctionator,tsm,auctionmaster,ahdb,auctioneer,ffauction,oribos", "its rows")
	T.eq(f.pick, "own", "on what is in use now")
	-- (A row clicked: that one on, every other off.)
	f.rows[3]:GetScript("OnMouseUp")(f.rows[3], "LeftButton")
	T.eq(f.pick, "tsm", "picked TSM")
	local on = 0
	for _, row in ipairs(f.rows) do if row.switch.on then on = on + 1 end end
	T.eq(on, 1, "one switch on")
	f.apply:GetScript("OnClick")(f.apply)
	T.eq(set[1], "DaylightRecipes.ahSource=tsm", "saved")
	T.ok(DaylightRecipesDB.priceAsk.OribosExchange and DaylightRecipesDB.priceAsk.Auctionator, "every addon asked about")
	T.ok(not f:IsShown(), "closed")
end)

-- (Audit PROOF-A-1: it said "Plugins > Recipes > Prices" whatever the setup.)
T.case("the question names where Prices is, as it shows", function()
	local f = _G.DaylightRecipesPriceSource
	f:Hide()
	local path = "Plugins > Glowey's Recipes > Recipes > Prices"
	local was = NS.SettingsPath
	NS.SettingsPath = function(group) T.eq(group, "Prices", "asked for the Prices group") return path end
	T.ok(S.ShowDialog(), "shown")
	T.ok(f.lead:GetText():find(path, 1, true) ~= nil, "names Daylight UI's way: " .. tostring(f.lead:GetText()))
	f:Hide()
	path = "/glowey > Recipes > Prices"
	T.ok(S.ShowDialog(), "shown again")
	T.ok(f.lead:GetText():find(path, 1, true) ~= nil, "names Glowey's own window: " .. tostring(f.lead:GetText()))
	T.ok(not f.lead:GetText():find("Plugins > Recipes", 1, true), "no fixed path")
	f:Hide()
	NS.SettingsPath = was
end)

T.case("at login: waits for the Professionally Lost window (Retire.lua), then asks only about a newly installed addon", function()
	-- (The login was fired above; its question is due 10 s on.)
	local f = _G.DaylightRecipesPriceSource
	f:Hide()
	DaylightRecipesDB.priceAsk.OribosExchange = nil      -- installed since the last answer
	local due = true
	local was = NS.Retire
	NS.Retire = { Due = function() return due end }
	T.ok(S.Due(), "still to come at this login")
	T.run(12)
	T.ok(not f:IsShown(), "not while the Professionally Lost window is still to come")
	due = false
	T.run(3)
	T.ok(f:IsShown(), "asked once it has had its turn")
	T.ok(not S.Due(), "no longer to come")
	f.later:GetScript("OnClick")(f.later)
	T.ok(not DaylightRecipesDB.priceAsk.OribosExchange, "Ask Me Later records nothing: asked again next login")
	NS.Retire = was
end)

-- R3 fix round 1 (ADV-7, ADV-8, R3-BASIS-2): a Median or 7-Day Average short of its days stands
-- in the lowest posting and calls it Lowest Posting, so the number is each addon's lowest buyout
-- whatever kind the player picked for "the price now"; an addon with none (Auctioneer) gives no
-- number under that word: our own and Daylight UI's lowest stand in, or nothing.
T.case("ADV-7: Median short with TSM on DBMarket: the Lowest Posting stand-in is DBMinBuyout", function()
	local Calc = RealCalc()
	Pick("tsm", "DBMarket")
	GAME.settings.priceBasis = nil
	Calc.Forget()
	local copper, how, short = Calc.Basis(2589)
	T.eq(how, "lowest", "the stand-in is the lowest posting")
	T.eq(short, true, "and says it stood in")
	T.eq(copper, 100, "TSM's DBMinBuyout 100, not its DBMarket 120")
	T.eq((Calc.AHSource(2589)), 120, "the price now stays the player's pick (DBMarket)")
	Pick("ahdb", "median")
	Calc.Forget()
	T.eq((Calc.Basis(2589)), 95, "AHDB on Last Scan Median: its lowest 95, not the median 105")
	Pick("ffauction", "rate")
	Calc.Forget()
	T.eq((Calc.Basis(2589)), 88, "ForeverForge AH on Going Rate: its low 88, not the rate 99")
	Pick("auctionmaster", "market")
	Calc.Forget()
	T.eq((Calc.Basis(2589)), 90, "AuctionMaster on Market Value: its lowest 90, not 125")
	Pick("auto")
end)

T.case("ADV-8: Median short with Auctioneer: its market value is never called Lowest Posting", function()
	local Calc = RealCalc()
	Pick("auctioneer")
	GAME.settings.priceBasis = nil
	NS.Prices.Get = function() return nil end
	Calc.Forget()
	local copper, how = Calc.Basis(2589)
	T.ok(not (how == "lowest" and copper == 140), "Auctioneer's 140 is not the Lowest Posting (got "
		.. tostring(copper) .. ", " .. tostring(how) .. ")")
	T.eq(copper, nil, "no lowest posting of ours either: no number")
	NS.Prices.Get = function(id) if id == 2589 then return 44 end end
	Calc.Forget()
	copper, how = Calc.Basis(2589)
	T.eq(copper, 44, "our own lowest posting stands in")
	T.eq(how, "lowest", "called Lowest Posting, rightly")
	T.eq((Calc.AHSource(2589)), 140, "the price now stays Auctioneer's market value")
	NS.Prices.Get = nil
	Pick("auto")
end)

-- R3-P8-3: a reader's lowest-buyout kind answers only its lowest buyout: nil when the addon has
-- none for the item, never its median or going rate (the history would file those as a day's low).
T.case("R3-P8-3: AHDB's and ForeverForge AH's lowest kinds are strict", function()
	local wasLast, wasGet = AuctionDB.LastPrice, ForeverForgeAuction.Market.Get
	function AuctionDB:LastPrice(id, house)
		if house ~= "Alliance" or id ~= 2589 then return nil end
		return { NOW - 3600, nil, 105, 40 }
	end
	function ForeverForgeAuction.Market:Get(key) if key == "2589" then return { rate = 99, qty = 50, t = NOW - 120 } end end
	Pick("ahdb", "median")
	T.eq((S.Get(2589)), 105, "AHDB's median as the price now")
	T.eq((S.Get(2589, true)), nil, "no min: no lowest buyout (not the median)")
	Pick("ffauction", "rate")
	T.eq((S.Get(2589)), 99, "ForeverForge's going rate as the price now")
	T.eq((S.Get(2589, true)), nil, "no low: no lowest buyout (not the rate)")
	AuctionDB.LastPrice, ForeverForgeAuction.Market.Get = wasLast, wasGet
	Pick("auto")
end)

-- Round 7 (ADV3-COV-EMPTYREAD-auctioneer): Auctioneer files no lowest buyout, so its own last full
-- scan of this house (GetScanStats().LastFullScan) is its read of it; read only while its scan data
-- (Auc-ScanData, load on demand) is loaded, so Recipes never loads it.
T.case("Auctioneer's last full scan is its read of the house, only while its scan data is loaded", function()
	local asked = 0
	AucAdvanced.API.GetScanStats = function(key)
		asked = asked + 1
		if key ~= nil then error("this server's") end
		return { LastScan = NOW - 60, LastFullScan = NOW - 3600 }
	end
	Pick("auctioneer")
	T.eq(S.LastRead(), nil, "scan data not loaded: not asked")
	T.eq(asked, 0, "GetScanStats not called (it would load Auc-ScanData)")
	installed["Auc-ScanData"] = true
	T.eq(S.LastRead(), NOW - 3600, "its last full scan, not its last partial one")
	AucAdvanced.API.GetScanStats = function() error("boom") end
	T.eq(S.LastRead(), nil, "an error: nil")
	AucAdvanced.API.GetScanStats = function() return { LastScan = NOW } end
	T.eq(S.LastRead(), nil, "no full scan yet: nil")
	AucAdvanced.API.GetScanStats = function() return { LastFullScan = NOW - 10 } end
	for _, id in ipairs({ "auctionator", "tsm", "oribos", "own" }) do
		Pick(id)
		T.eq(S.LastRead(), nil, id .. ": nil (files its own prices, ships its data, or is ours)")
	end
	installed["Auc-ScanData"] = nil
	AucAdvanced.API.GetScanStats = nil
	Pick("auto")
end)

-- P7 (a), owner 2026-12-10: an addon with no price age (TSM) files a price only when it changes,
-- so a steady price adds no Price Day: its popup row says so; an addon with an age doesn't.
T.case("the popup names the no-age limit on TSM's row only", function()
	DaylightRecipesDB = {}
	NS.DUI = { Set = function() end }
	NS.Host = { Ink = function() end }
	Pick("auto")
	T.ok(S.ShowDialog(), "shown")
	local f = _G.DaylightRecipesPriceSource
	local said = {}
	for _, row in ipairs(f.rows) do if row:IsShown() then said[row.id] = row.what:GetText() or "" end end
	local limit = "An unchanged price adds no Price Day."
	T.ok(said.tsm and said.tsm:find(limit, 1, true) ~= nil, "TSM's row names it")
	for _, id in ipairs({ "own", "auctionator", "oribos", "auctioneer" }) do
		T.ok(said[id] and said[id]:find(limit, 1, true) == nil, id .. "'s row doesn't")
	end
	f:Hide()
end)

return T.done()
