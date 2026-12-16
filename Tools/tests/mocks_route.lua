-- Team A's world for the route tests (test_route_*): the plugin's real Calc.lua, Zone.lua,
-- Where.lua, Ranks.lua, Queue.lua and the Route*.lua files over its real data tables, in a
-- namespace of their own, over mocks.lua's stand-in for the game.
--   local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
--   local w = RW.World{ side = "A", line = 129, skill = 1, max = 75, known = { spell... } }
--   w.ns, w.Route, w.Guide, w.Solver, w.RD, w.RS, w.Specs, w.Queue, w.Calc
--   w.price[item] = copper (Calc.RoutePrice and Calc.PlanCost answer from it; none: unpriced),
--   w.grade[item] = "old" | ...; w.held[item] = n; w.SetSkill(skill, max); w.Know(spell)
-- Prices come from the stand-in (w.price), not Calc's pipeline: the price pipeline is Team B's and
-- tested on its own (mocks_prices.lua). Thresholds and skill-ups are the real Calc's.
-- luacheck: globals UnitFactionGroup wipe C_Map Enum UnitLevel GetItemInfo C_TradeSkillUI C_Reputation
-- luacheck: globals IsPlayerSpell C_Item UnitGUID
-- luacheck: globals CreateFrame
-- luacheck: read globals GAME LoadGloweyLib ADDON_ROOT EVENTS
local RW = {}
local ROOT = rawget(_G, "ADDON_ROOT") or "."

function wipe(t) for k in pairs(t) do t[k] = nil end return t end
C_Map = {
	GetBestMapForUnit = function() return 1454 end,
	GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end,
	GetMapInfo = function(id) return { name = "map" .. id, mapType = 3, parentMapID = nil } end,
}
Enum = Enum or { UIMapType = { Continent = 2 } }
C_Reputation = { GetFactionDataByID = function(id) return { name = "Faction" .. id, reaction = 4 } end }

local function Load(ns, file)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

-- Every file the route reads, in the toc's order. EGLink last, as the data addon's toc loads it: it adds
-- to the tables before it (2026-12-14: without it the tests' routes missed trainers the game's have).
RW.FILES = { "Floors.lua", "Calc.lua", "Ignore.lua", "Zone.lua", "Ranks.lua", "Where.lua", "Queue.lua", "RouteGuide.lua", "RouteSolver.lua",
	"RouteData.lua", "RouteSourcing.lua", "RouteSpecs.lua", "RoutePlan.lua", "RouteExtras.lua", "Origins.lua" }
RW.DATA = { "Recipes", "Sources", "Client", "Fixes", "Npcs", "Polestar", "Corrections", "VendorLimited", "Specs", "ForeverDB", "ToolVendors", "NpcFactions",
	"Disenchant", "GatherItems", "EGLink" }

function RW.World(o)
	o = o or {}
	local w = { price = {}, grade = {}, held = {}, known = {}, level = o.level or 60, side = o.side or "A",
		spells = {}, settings = { routeGather = false, routeFish = true, routeEnchant = true } }
	local ns = { ok = true, state = {} }
	w.ns = ns
	function UnitFactionGroup() return w.side == "H" and "Horde" or "Alliance" end
	function UnitLevel() return w.level end
	function UnitGUID() return nil end
	function IsPlayerSpell(id) return w.spells[id] == true end
	-- Every item the data names is one Forever has shown, unless the test says otherwise.
	w.hidden = {}
	function GetItemInfo(id)
		if w.hidden[id] then return nil end
		return "Item" .. id, nil, 1, nil, nil, nil, nil, nil, nil, nil, 0, nil, nil, 0
	end
	C_Item = { GetItemInfo = function(id) return GetItemInfo(id) end,
		GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 0, 0 end,
		RequestLoadItemDataByID = function() end,
		GetItemMaxStackSizeByID = function() return 20 end }
	LoadGloweyLib(ns)
	Load(ns, "Locales/Locales.lua")
	for _, f in ipairs(RW.DATA) do Load(ns, "DaylightRecipes_Data/Data/" .. f .. ".lua") end
	ns.HasData = function() return true end
	ns.Faction = function() return w.side end
	ns.Get = function(key)
		if w.settings[key] ~= nil then return w.settings[key] end
		if key == "talents" then return true end
		return nil
	end
	ns.Ask = function(name, ...)
		local fn = C_TradeSkillUI and C_TradeSkillUI[name]
		if type(fn) ~= "function" then return nil end
		return fn(...)
	end
	ns.SpellName = function(id) return ns.RecipeNames and ns.RecipeNames[id] or ("Spell" .. id) end
	ns.Fold = function(s) return type(s) == "string" and s:lower() or "" end
	w.changed = 0
	ns.Changed = function() w.changed = w.changed + 1 end
	ns.Print = function() end
	local char = { prof = {}, known = {}, queue = {} }
	w.char = char
	ns.Store = {
		version = 0,
		Char = function() return char end,
		Slot = function(key)
			char[key] = type(char[key]) == "table" and char[key] or {}
			return char[key]
		end,
		Count = function(id)
			local n = w.held[id] or 0
			return { mine = n, bags = n, bank = 0, mail = 0, alts = {}, altTotal = 0 }
		end,
		WhoKnows = function() return {} end,
		SeenVendor = function() return nil end,
		SaveKnown = function() end,
	}
	ns.Prices = { Mogul = function() return false end, Has = function() return false end, Get = function() return nil end,
		Age = function() return nil end, Quantity = function() return nil end }
	ns.Shop = { Refresh = function() end }
	-- The game's profession list: the open profession's known recipes and their colors (from the
	-- data's thresholds, as Calc reads the live color).
	C_TradeSkillUI = {
		GetAllRecipeIDs = function()
			local out = {}
			for id in pairs(w.known) do out[#out + 1] = id end
			return out
		end,
		GetRecipeInfo = function(id)
			if not w.known[id] then return { learned = false, canSkillUp = false, numSkillUps = 0 } end
			local t = ns.Recipes[id] and ns.Recipes[id][2]
			local s = ns.state.skill or 0
			local color = 0
			if t then
				if s >= t[4] then color = 3 elseif s >= t[3] then color = 2 elseif s >= t[2] then color = 1 end
			end
			return { learned = true, relativeDifficulty = color, canSkillUp = color ~= 3, numSkillUps = color ~= 3 and 1 or 0 }
		end,
	}
	-- (This world's frames, so a test can fire an event at them or play their OnUpdate.)
	w.frames = {}
	local real = CreateFrame
	CreateFrame = function(...)
		local f = real(...)
		w.frames[#w.frames + 1] = f
		return f
	end
	for _, f in ipairs(RW.FILES) do Load(ns, f) end
	CreateFrame = function(...)
		local f = real(...)
		w.frames[#w.frames + 1] = f
		return f
	end
	function w.Fire(event, ...)
		for _, f in ipairs(w.frames) do
			local on = f.GetScript and f:GetScript("OnEvent")
			if on and EVENTS[event] and EVENTS[event][f] then on(f, event, ...) end
		end
	end
	-- Every OnUpdate played a frame at a time until all have stopped; the frames it took (an
	-- OnUpdate that never stops fails the test).
	function w.Updates(most)
		for n = 1, most or 1000 do
			local any = false
			for _, f in ipairs(w.frames) do
				local up = f:GetScript("OnUpdate")
				if up and f:IsShown() then
					any = true
					up(f, 0.016)
				end
			end
			if not any then return n - 1 end
		end
		error("an OnUpdate never stopped")
	end
	-- Whether some frame of this world runs an OnUpdate now.
	function w.Updating()
		for _, f in ipairs(w.frames) do
			if f:GetScript("OnUpdate") then return true end
		end
		return false
	end
	local Calc = ns.Calc
	Calc.Talents = function() return 0, 0, { overtime = 0, overtimeRank = 0, bartering = 0, barteringRank = 0 } end
	-- Prices: the test's (Team B's pipeline is tested on its own); the shape is Calc's.
	Calc.RoutePrice = function(item)
		local p = w.price[item]
		if not p then return nil, nil, "none" end
		return p, "auction", w.grade[item] or "fresh"
	end
	Calc.PlanCost = function(item, n)
		local p = w.price[item]
		local grade = w.grade[item] or "fresh"
		if not p or grade == "old" then return nil, false, p and "old" or "none" end
		return p * (n or 1), grade == "exact", grade, "auction"
	end
	w.Calc, w.Route, w.Guide, w.Solver = Calc, ns.Route, ns.RouteGuide, ns.RouteSolver
	w.RD, w.RS, w.Specs, w.Queue = ns.RouteData, ns.RouteSourcing, ns.RouteSpecs, ns.Queue

	function w.SetSkill(skill, max)
		local line = w.line
		ns.state.line, ns.state.skill, ns.state.max, ns.state.linked = line, skill, max or ns.state.max or 300, false
		char.prof[line] = { skill = skill, max = max or ns.state.max }
		if Calc.Forget then Calc.Forget() end
		ns.Route.Forget("test")
	end
	function w.Know(spell)
		w.known[spell] = true
		char.known[w.line] = char.known[w.line] or {}
		char.known[w.line][spell] = true
		ns.Route.Forget("test")
	end
	-- Every material of `line`'s recipes priced at `each` copper (a test lays its own over it).
	function w.PriceAll(each)
		for _, data in pairs(ns.Recipes) do
			if data[1] == w.line then
				for i = 1, #data[3], 2 do w.price[data[3][i]] = w.price[data[3][i]] or each end
			end
		end
	end
	ns.Where.KnownSet = function() return w.known end
	w.line = o.line or 129
	for _, id in ipairs(o.known or {}) do w.Know(id) end
	w.SetSkill(o.skill or 1, o.max or 75)
	return w
end

return RW
