-- Team B's world for the price tests (test_grade, test_history, test_makeorbuy, test_worthit,
-- test_chanceat, test_scan): the plugin's real Store.lua, Calc.lua, Prices.lua and API.lua loaded
-- into a namespace of their own over mocks.lua's stand-in for the game, with nothing of mocks.lua's
-- Calc stand-in laid over them (run.py's AfterLoad touches only NS, not this one).
--   local PW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_prices.lua")
--   local w = PW.World{ recipes = {...}, known = {...}, items = {...}, vendors = {...} }
--   w.ns, w.Calc, w.Prices, w.API, w.Store; w.Own(itemID, copper, ageSeconds, qty); w.Day(...)
--   w.Fire(event, ...): the event to this world's frames only; w.Updates(): their OnUpdate scripts
--   played until they stop.
-- luacheck: globals DaylightRecipesDB DaylightRecipesProfitDB DaylightUI C_AuctionHouse GetCurrentRegion
-- luacheck: globals RegionalUniqueNamesEnabled C_GameRules GetRealmName UnitGUID UnitName UnitClass
-- luacheck: globals UnitFactionGroup Enum GetItemInfo C_Item CreateFrame
-- luacheck: read globals GAME LoadGloweyLib ADDON_ROOT EVENTS
local PW = {}
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local DAY = 86400
PW.DAY = DAY

-- The game facts Store.lua's rules key is made of ("US-PvP"), as test_rules.lua has them.
GetCurrentRegion = function() return 1 end
RegionalUniqueNamesEnabled = function() return true end
Enum = Enum or {}
Enum.GameRule = { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 }
C_GameRules = { IsGameRuleActive = function(rule) return rule == 2 end }
GetRealmName = function() return "" end
UnitGUID = function() return "Player-6800-0000BBBB" end
UnitName = function() return "Moo" end
UnitClass = function() return "Mage", "MAGE" end
UnitFactionGroup = function() return "Horde" end

-- The Auction House: what a browse holds now (PW.browse), each page's rows.
PW.browse = {}
C_AuctionHouse = {
	GetBrowseResults = function() return PW.browse end,
	HasFullBrowseResults = function() return PW.full == true end,
	RequestMoreBrowseResults = function() PW.asked = (PW.asked or 0) + 1 end,
	SendBrowseQuery = function() PW.sent = (PW.sent or 0) + 1 end,
	IsThrottledMessageSystemReady = function() return true end,
}

function PW.World(o)
	o = o or {}
	DaylightRecipesDB = o.db or {}
	DaylightUI = nil
	local w = { settings = { useAH = true }, frames = {} }
	for k, v in pairs(o.settings or {}) do w.settings[k] = v end
	local items = o.items or {}
	C_Item = C_Item or {}
	C_Item.GetItemInfo = function(id)
		local i = items[id]
		if not i then return nil end
		-- name, link, quality, level, minLevel, type, subType, stack, equip, icon, sell, class, sub, bind
		return i.name or ("Item " .. id), nil, i.quality or 1, i.level or 1, 1, "", "", 20, "", 1, i.sell or 0, 7, 0, i.bind or 0
	end
	GetItemInfo = C_Item.GetItemInfo
	local ns = { ok = true, L = setmetatable({}, { __index = function(_, k) return k end }), state = o.state or {} }
	ns.Recipes = o.recipes or {}
	ns.Faction = function() return "H" end
	ns.Get = function(key) return w.settings[key] end
	ns.Set = function(key, value)
		w.settings[key] = value
		w.set = (w.set or 0) + 1
		return true
	end
	ns.Print = function(msg) w.printed = msg end
	ns.ShowingPlan = function() return false end
	ns.Changed = function() end
	ns.Ask = function(name, spell)
		if name == "GetRecipeInfo" then return o.recipeInfo and o.recipeInfo[spell] or { learned = false } end
		return nil
	end
	ns.AutomaticRecipes = {}
	ns.Where = { KnownSet = function() return o.known or {} end }
	ns.VendorSellers = {}
	for id, price in pairs(o.vendors or {}) do ns.VendorSellers[id] = { { price = price, npc = 1, name = "Vendor Bob" } } end
	ns.Npcs = {}
	ns.Cooldowns = o.cooldowns
	ns.RecipeMeta = o.meta
	local real = CreateFrame
	CreateFrame = function(...)
		local f = real(...)
		w.frames[#w.frames + 1] = f
		return f
	end
	LoadGloweyLib(ns)
	for _, file in ipairs({ "Floors.lua", "Calc.lua", "Store.lua", "Prices.lua", "API.lua" }) do
		assert(loadfile(ROOT .. "/" .. file))("DaylightRecipes", ns)
	end
	CreateFrame = real
	ns.Doc = { Ago = function(at) return ("%d s ago"):format(GAME.clock - at) end,
		AgoLabel = function(at) return ("%d Sec Ago"):format(GAME.clock - at) end }
	w.ns, w.Calc, w.Prices, w.Store, w.API = ns, ns.Calc, ns.Prices, ns.Store, _G.DaylightRecipes.API
	function w.Fire(event, ...)
		for _, f in ipairs(w.frames) do
			local on = f.GetScript and f:GetScript("OnEvent")
			if on and EVENTS[event] and EVENTS[event][f] then on(f, event, ...) end
		end
	end
	function w.Updates()
		for _ = 1, 1000 do
			local any = false
			for _, f in ipairs(w.frames) do
				local up = f:GetScript("OnUpdate")
				if up and f:IsShown() then
					any = true
					up(f, 0.016)
				end
			end
			if not any then return end
		end
		error("an OnUpdate never stopped")
	end
	-- A sighting of our own, `age` seconds ago (Prices' book), and its day in the history.
	function w.Own(itemID, copper, age, qty)
		local book = ns.Store.PriceBook()
		book.items[itemID] = { p = copper, t = GAME.clock - (age or 0), q = qty }
		w.Day(itemID, copper, math.floor((GAME.clock - (age or 0)) / DAY), qty)
		ns.Calc.Forget()
	end
	-- One day's low straight into the history (days: days since 1970).
	function w.Day(itemID, copper, day, qty)
		local h = ns.Store.HistoryBook()
		local list = h[itemID] or {}
		h[itemID] = list
		list[#list + 1], list[#list + 2], list[#list + 3], list[#list + 4] = day, copper, qty or 0, "own"
		ns.Calc.Forget()
	end
	-- Lows on `n` days before today, oldest first: w.Days(id, { 100, 110, 105 }) (the last is today).
	function w.Days(itemID, lows, qty)
		local today = math.floor(GAME.clock / DAY)
		for i, low in ipairs(lows) do w.Day(itemID, low, today - (#lows - i), qty) end
	end
	-- (o.beforeLogin(w): what a test sets up before the login runs, e.g. PriceSources.lua loaded.)
	if o.beforeLogin then o.beforeLogin(w) end
	w.Fire("PLAYER_LOGIN")
	return w
end

return PW
