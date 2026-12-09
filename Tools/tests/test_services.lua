-- GloweyLib's shared services as Glowey's Recipes uses them (Libs/GloweyLib, the library's own files):
--   * Settings: Core.lua's ns.Get keeps what Daylight UI answered once logged in, and every write of
--     a setting of ours (DaylightUI:Set, ns.Set) drops it, before any handler of ours reads it again;
--   * Items: nothing hears GET_ITEM_INFO_RECEIVED until a page waits for an item (Doc.lua's D:Wait),
--     its arrival redraws through ns.ItemArrived, and a page drawn anew lets its waits go;
--   * AH: our scans' and checks' claims on the shared list _G.GloweyAHBusy, beside the claim code of
--     Recipes before this move (the same shape Gear's sweep shares) and Gear 1.3.2's own flag.
-- luacheck: globals GAME NS ADDON_ROOT DaylightUI AuctionDB GloweyAHBusy C_Item IsLoggedIn wipe SlashCmdList
-- luacheck: read globals T Fire EVENTS ItemsListening LoadGloweyLib UIParent
local ROOT = ADDON_ROOT
local function read(file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	return src
end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end

-- Anything: indexed and called without error (what Core.lua touches at load and no case looks at).
local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })

-- (Nothing of ours heard the item event as the files loaded: run.py loaded Calc, Prices and Shop.)
T.case("no listener for every item the game loads, at load", function()
	T.eq(next(EVENTS.GET_ITEM_INFO_RECEIVED or {}), nil, "no frame registered GET_ITEM_INFO_RECEIVED")
end)

-- ---- Settings -------------------------------------------------------------------------------------
-- Daylight UI as Core.lua sees it: API.GetSetting reads the saved values; DaylightUI:Set writes one,
-- then fires SettingChanged to every handler in the order they were registered (DaylightUI\Core.lua
-- :901-934, API.lua's PASSED_ON).
local saved, handlers = {}, {}
local function FireUI(event, ...)
	for _, fn in ipairs(handlers[event] or {}) do fn(...) end
end
local me = { On = function(event, fn)
	handlers[event] = handlers[event] or {}
	table.insert(handlers[event], fn)
end }
local API = setmetatable({ major = 1,
	For = function() return me end,
	GetSetting = function(scope, path) return saved[scope .. "." .. path] end,
}, { __index = function() return Any end })
local reads = 0
local realGet = API.GetSetting
API.GetSetting = function(...) reads = reads + 1 return realGet(...) end
local DUI = setmetatable({ API = API }, { __index = function() return Any end })
function DUI.Set(_, scope, path, value)
	saved[scope .. "." .. path] = value
	FireUI("SettingChanged", scope, path, value)
	return true
end

local ns = { DUI = DUI, API = API, state = {} }
SlashCmdList = SlashCmdList or {}
IsLoggedIn = function() return false end
LoadGloweyLib(ns)
assert(loadstring(read("Locales/Locales.lua"), "@Locales/Locales.lua"))("DaylightRecipes", ns)
assert(loadstring(read("Floors.lua"), "@Floors.lua"))("DaylightRecipes", ns)
assert(loadstring(read("Core.lua"), "@Core.lua"))("DaylightRecipes", ns)

T.case("Core.lua loads on GloweyLib's Settings: ns.Get and ns.Set are its", function()
	T.ok(ns.ok, "Core.lua ran to its end")
	T.eq(type(ns.Get), "function", "ns.Get")
	T.eq(type(ns.Set), "function", "ns.Set")
	T.eq(ns.Get("winScale"), 1, "a default while nothing is saved")
	T.eq(ns.Get("tooltips"), true, "another default")
end)

T.case("before login nothing is kept; after it, a value read once is kept", function()
	saved["DaylightRecipes.soldHere"] = true
	T.eq(ns.Get("soldHere"), true, "before login: read")
	saved["DaylightRecipes.soldHere"] = false
	T.eq(ns.Get("soldHere"), false, "before login: read again, nothing kept")
	FireUI("Login")
	reads = 0
	T.eq(ns.Get("soldHere"), false, "logged in: read")
	T.eq(ns.Get("soldHere"), false, "and again")
	T.eq(reads, 1, "asked of Daylight UI once")
	-- (A value written behind Daylight UI's back, with no SettingChanged, isn't seen: nothing of ours
	-- writes that way, every write goes through DaylightUI:Set.)
	saved["DaylightRecipes.soldHere"] = true
	T.eq(ns.Get("soldHere"), false, "kept")
	saved["DaylightRecipes.soldHere"] = false
end)

T.case("a default for a nil answer is never kept", function()
	reads = 0
	T.eq(ns.Get("paneWidth"), 300, "the default")
	T.eq(ns.Get("paneWidth"), 300, "the default again")
	T.eq(reads, 2, "asked each time: the module may not answer yet")
	saved["DaylightRecipes.paneWidth"] = 340
	T.eq(ns.Get("paneWidth"), 340, "the saved value as soon as it is there")
end)

T.case("every write of ours drops what was kept, before our own handlers read it", function()
	T.eq(ns.Get("soldHere"), false, "kept: off")
	T.eq(ns.Set("soldHere", true), true, "ns.Set (the Missing tab's Sold in This Zone) wrote it")
	T.eq(ns.Get("soldHere"), true, "read anew")
	-- (Core.lua's own SettingChanged handler, registered after Settings.New's: it hands
	-- "vendorMarks" to Learn.Refresh, which reads it.)
	local seen, learn = nil, ns.Learn
	ns.Learn = { Refresh = function() seen = ns.Get("vendorMarks") end }
	T.eq(ns.Get("vendorMarks"), true, "kept: on")
	DUI:Set("DaylightRecipes", "vendorMarks", false)
	T.eq(seen, false, "our handler read the new value")
	T.eq(ns.Get("vendorMarks"), false, "and so does everyone after")
	-- (The options window, the price pick's Apply, the window's height, the Leveling Guide's
	-- window pick: all DaylightUI:Set.)
	T.eq(ns.Get("ahSource"), "auto", "the default price pick")
	DUI:Set("DaylightRecipes", "ahSource", "own")
	T.eq(ns.Get("ahSource"), "own", "the pick written by the dialog's Apply")
	DUI:Set("DaylightRecipes", "winHeight", 610)
	T.eq(ns.Get("winHeight"), 610, "the window's height")
	ns.Learn = learn
end)

T.case("another addon's setting changing keeps ours", function()
	T.eq(ns.Get("soldHere"), true, "kept")
	saved["DaylightRecipes.soldHere"] = false
	DUI:Set("general", "buttonGlow", "comet")
	T.eq(ns.Get("soldHere"), true, "still kept: the change was Daylight UI's own")
	DUI:Set("DaylightRecipes", "soldHere", false)
	T.eq(ns.Get("soldHere"), false, "ours: read anew")
end)

T.case("a new login asks everything again", function()
	saved["DaylightRecipes.winScale"] = 1.2
	T.eq(ns.Get("winScale"), 1.2, "read")
	saved["DaylightRecipes.winScale"] = 1.1
	FireUI("Login")
	T.eq(ns.Get("winScale"), 1.1, "read anew after Login")
end)

T.case("Core.lua hears no item event of its own", function()
	T.eq(next(EVENTS.GET_ITEM_INFO_RECEIVED or {}), nil, "still no frame registered GET_ITEM_INFO_RECEIVED")
end)

-- ---- Items ----------------------------------------------------------------------------------------
-- The game's item cache: an item's data only once it is cached; a request asks the server.
local uncached, requested = {}, {}
C_Item = {
	IsItemDataCachedByID = function(id) return not uncached[id] end,
	GetItemInfo = function(id) if not uncached[id] then return "Item " .. id end end,
	RequestLoadItemDataByID = function(id) requested[id] = (requested[id] or 0) + 1 end,
}
assert(loadstring(read("Doc.lua"), "@Doc.lua"))("DaylightRecipes", NS)
local arrived = {}
NS.ItemArrived = function(id) arrived[#arrived + 1] = id end

T.case("a page waits for an item: the event heard only then, its arrival redraws once", function()
	local d = NS.Doc.New(UIParent)
	uncached[2589] = true
	T.ok(not ItemsListening(), "nothing waits: the item event not heard")
	d:Wait(2589)
	T.ok(d:Waiting(2589), "the page notes it")
	T.ok(NS.Items.Waiting(2589, d), "Items.lua waits for it")
	T.eq(requested[2589], 1, "the game asked for it")
	T.ok(ItemsListening(), "the item event heard while it waits")
	Fire("GET_ITEM_INFO_RECEIVED", 2592, true)
	T.eq(#arrived, 0, "another item: nothing redrawn")
	uncached[2589] = nil
	Fire("GET_ITEM_INFO_RECEIVED", 2589, true)
	T.eq(table.concat(arrived, ","), "2589", "it came: ns.ItemArrived told once")
	T.ok(not ItemsListening(), "nothing waits: the event let go")
	Fire("GET_ITEM_INFO_RECEIVED", 2589, true)
	T.eq(#arrived, 1, "not told again")
end)

T.case("a page drawn anew lets its waits go", function()
	wipe(arrived)
	local d = NS.Doc.New(UIParent)
	uncached[4306] = true
	d:Wait(4306)
	T.ok(ItemsListening(), "waiting")
	d:Begin()
	T.ok(not d:Waiting(4306), "the new page waits for nothing")
	T.ok(not NS.Items.Waiting(4306), "nor does Items.lua")
	T.ok(not ItemsListening(), "the event let go")
	Fire("GET_ITEM_INFO_RECEIVED", 4306, true)
	T.eq(#arrived, 0, "its arrival draws nothing")
end)

T.case("two pages waiting on one item: each told", function()
	wipe(arrived)
	local a, b = NS.Doc.New(UIParent), NS.Doc.New(UIParent)
	uncached[2996] = true
	a:Wait(2996)
	b:Wait(2996)
	b:Begin()
	T.ok(NS.Items.Waiting(2996, a), "the first still waits")
	uncached[2996] = nil
	Fire("GET_ITEM_INFO_RECEIVED", 2996, true)
	T.eq(#arrived, 1, "told once, for the page still waiting")
	T.ok(not ItemsListening(), "nothing waits")
end)

T.case("an item already cached is not waited for", function()
	local d = NS.Doc.New(UIParent)
	d:Wait(2318)
	T.ok(not NS.Items.Waiting(2318), "nothing to wait for")
	T.ok(not ItemsListening(), "the event not heard")
end)

-- ---- AH claims ------------------------------------------------------------------------------------
AuctionDB = { LastPrice = function() end }
assert(loadstring(read("PriceSources.lua"), "@PriceSources.lua"))("DaylightRecipes", NS)
local S = NS.Sources

-- Recipes' claim code before this move (PriceSources.lua at 80f503f, word for word): the same list
-- and shape Gear's sweep shares, here claiming for another owner.
local function Claims()
	local c = rawget(_G, "GloweyAHBusy")
	if type(c) ~= "table" or type(c.owners) ~= "table" then
		c = { owners = {}, set = false }
		rawset(_G, "GloweyAHBusy", c)
	end
	return c
end
local function OldClaim(owner, on)
	local A = rawget(_G, "AuctionDB")
	local c = Claims()
	c.owners[owner] = on and true or nil
	if type(A) ~= "table" or type(A.LastPrice) ~= "function" then return end
	if next(c.owners) ~= nil then
		if not A.ahBusy then
			A.ahBusy = true
			c.set = true
		end
	elseif c.set then
		c.set = false
		if A.ahBusy == true then A.ahBusy = nil end
	end
end
-- Gear 1.3.2's sweep (Sweep.lua's TellAHDB, word for word): its own note, no list.
local weSetBusy = false
local function GearSweep(busy)
	local A = rawget(_G, "AuctionDB")
	if type(A) ~= "table" or type(A.LastPrice) ~= "function" then return end
	if busy and not A.ahBusy then
		A.ahBusy, weSetBusy = true, true
	elseif not busy and weSetBusy then
		weSetBusy = false
		if A.ahBusy == true then A.ahBusy = nil end
	end
end

T.case("our scan and price check each claim the shared list", function()
	S.Busy("scan", true)
	T.eq(GloweyAHBusy.owners["DaylightRecipes:scan"], true, "the scan's claim")
	T.eq(AuctionDB.ahBusy, true, "AHDB's flag set")
	S.Busy("check", true)
	S.Busy("scan", false)
	T.eq(GloweyAHBusy.owners["DaylightRecipes:scan"], nil, "the scan's claim gone")
	T.eq(AuctionDB.ahBusy, true, "still set: the check runs")
	T.ok(NS.AH.Busy("DaylightRecipes:scan"), "busy for anyone but the check")
	S.Busy("check", false)
	T.eq(AuctionDB.ahBusy, nil, "cleared with the last claim")
	T.eq(next(GloweyAHBusy.owners), nil, "nobody claims")
end)

T.case("beside the list's older claim code: the flag goes only with the last claim", function()
	S.Busy("scan", true)
	OldClaim("GloweyGear", true)
	S.Busy("scan", false)
	T.eq(AuctionDB.ahBusy, true, "its claim holds the flag")
	OldClaim("GloweyGear", false)
	T.eq(AuctionDB.ahBusy, nil, "cleared by the last one out")
	-- (The other way round: its claim first, ours last out.)
	OldClaim("GloweyGear", true)
	S.Busy("check", true)
	OldClaim("GloweyGear", false)
	T.eq(AuctionDB.ahBusy, true, "our check holds it")
	T.ok(NS.AH.Busy("GloweyGear"), "it sees our claim")
	S.Busy("check", false)
	T.eq(AuctionDB.ahBusy, nil, "cleared by us, last out")
end)

T.case("beside Gear 1.3.2's own flag: its flag is never cleared by us", function()
	GearSweep(true)
	S.Busy("scan", true)
	T.ok(NS.AH.Busy("DaylightRecipes:scan"), "its sweep counts as busy")
	S.Busy("scan", false)
	T.eq(AuctionDB.ahBusy, true, "its flag left as it was")
	GearSweep(false)
	T.eq(AuctionDB.ahBusy, nil, "it cleared its own")
	-- (Ours first: its sweep sees the flag set and leaves it to us.)
	S.Busy("scan", true)
	GearSweep(true)
	GearSweep(false)
	T.eq(AuctionDB.ahBusy, true, "ours still holds it")
	S.Busy("scan", false)
	T.eq(AuctionDB.ahBusy, nil, "cleared by us")
end)

T.case("another addon's flag is left as it was", function()
	AuctionDB.ahBusy = true
	S.Busy("scan", true)
	S.Busy("scan", false)
	T.eq(AuctionDB.ahBusy, true, "not ours: left")
	T.ok(NS.AH.Busy(), "busy: someone else's")
	AuctionDB.ahBusy = nil
end)

return T.done()
