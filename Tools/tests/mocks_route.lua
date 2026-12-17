-- Team A's world for the route tests (test_route_*): the plugin's real Calc.lua, Zone.lua,
-- Where.lua, Ranks.lua, Queue.lua and the Route*.lua files over its real data tables, in a
-- namespace of their own, over mocks.lua's stand-in for the game.
--   local RW = dofile(ADDON_ROOT .. "/Tools/tests/mocks_route.lua")
--   local w = RW.World{ side = "A", line = 129, skill = 1, max = 75, known = { spell... } }
--   w.ns, w.Route, w.Guide, w.Solver, w.RD, w.RS, w.Specs, w.Queue, w.Calc
--   w.price[item] = copper (Calc.RoutePrice and Calc.PlanCost answer from it; none: unpriced),
--   w.grade[item] = "old" | ...; w.held[item] = n; w.SetSkill(skill, max); w.Know(spell)
-- The game's professions list (2026-12-16, routes research B18): GetProfessions answers its 7
-- positional slots WITH nil holes, as Forever's own code reads them (Blizzard_Professions/Camelot/
-- Blizzard_ProfessionsFrame.lua:4 prim1, prim2, sec1..sec5; the Camelot professions book :21 prof1,
-- prof2, faid, fish, cook), each slot a spell-tab index GetProfessionInfo takes (name, icon, rank,
-- maxRank, numSpells, spellOffset, skillLine: the book's :55). The route's own line is learned there
-- unless o.professions says otherwise: { { line, rank, max }... }; w.Learn(line, rank, max),
-- w.Unlearn(line), w.SetProfessions(list) change it (no event fired: w.Fire does that).
-- o.gatherData: the real gathering data and Gathering.lua loaded too (G.Skills reads the list).
-- RW.SETS: the profession-set matrix every route and map rule is checked over.
-- Prices come from the stand-in (w.price), not Calc's pipeline: the price pipeline is Team B's and
-- tested on its own (mocks_prices.lua). Thresholds and skill-ups are the real Calc's.
-- luacheck: globals UnitFactionGroup wipe C_Map Enum UnitLevel GetItemInfo C_TradeSkillUI C_Reputation
-- luacheck: globals IsPlayerSpell C_Item UnitGUID GetProfessions GetProfessionInfo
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

local function Exists(file)
	local f = io.open(ROOT .. "/" .. file, "rb")
	if f then f:close() end
	return f ~= nil
end
RW.Exists = Exists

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
-- (Files of the redesign, loaded when this checkout has them: the same harness runs on v5.6.1 to
-- prove a new test fails there.)
RW.NEW_FILES = { "Character.lua", "Can.lua" }
RW.DATA = { "Recipes", "Sources", "Client", "Fixes", "Npcs", "Polestar", "Corrections", "VendorLimited", "Specs", "ForeverDB", "ToolVendors", "NpcFactions",
	"Disenchant", "GatherItems", "EGLink" }

-- The game's professions: a line's slot (primary ones take 1 then 2) and the name the game gives it.
RW.SLOT = { [129] = 3, [356] = 4, [185] = 5 }
RW.NAME = { [129] = "First Aid", [356] = "Fishing", [185] = "Cooking", [182] = "Herbalism", [186] = "Mining",
	[393] = "Skinning", [171] = "Alchemy", [164] = "Blacksmithing", [165] = "Leatherworking", [197] = "Tailoring",
	[202] = "Engineering", [333] = "Enchanting", [755] = "Jewelcrafting" }
-- (Spell-tab indexes, never the slot numbers themselves: code that mixes the two up fails.)
local INDEX0 = 40

-- The profession-set matrix (REPORT B18, DESIGN 4): what the character knows now, by name. "stale":
-- nothing gathered now, Herbalism and Mining only in the saved table (unlearned in the game's book).
RW.SETS = {
	{ name = "none", lines = {} },
	{ name = "fishing", lines = { 356 } },
	{ name = "herbalism", lines = { 182 } },
	{ name = "mining", lines = { 186 } },
	{ name = "herb+mine", lines = { 182, 186 } },
	{ name = "stale saved only", lines = {}, saved = { 182, 186 } },
}

-- Whether a list of { line... } fits the game's two primary slots (Cooking, Fishing, First Aid have
-- their own).
function RW.Fits(lines)
	local primary = 0
	for _, line in ipairs(lines) do if not RW.SLOT[line] then primary = primary + 1 end end
	return primary <= 2
end

function RW.World(o)
	o = o or {}
	local w = { price = {}, grade = {}, held = {}, known = {}, level = o.level or 60, side = o.side or "A",
		spells = {}, settings = { routeGather = false, routeFish = true, routeEnchant = true } }
	local ns = { ok = true, state = {} }
	w.ns = ns
	-- The game's professions list: slot -> { line, rank, max } (see the header).
	w.profs = {}
	local function SlotFor(line)
		for slot, p in pairs(w.profs) do if p.line == line then return slot end end
		if RW.SLOT[line] then return RW.SLOT[line] end
		if not w.profs[1] then return 1 end
		if not w.profs[2] then return 2 end
		return nil
	end
	function w.Learn(line, rank, max)
		local slot = SlotFor(line)
		assert(slot, "no free profession slot for line " .. tostring(line))
		w.profs[slot] = { line = line, rank = rank or 1, max = max or 75 }
	end
	function w.Unlearn(line)
		for slot, p in pairs(w.profs) do if p.line == line then w.profs[slot] = nil end end
	end
	function w.SetProfessions(list)
		wipe(w.profs)
		for _, p in ipairs(list or {}) do w.Learn(p[1], p[2], p[3]) end
	end
	function w.LiveRank(line)
		for _, p in pairs(w.profs) do if p.line == line then return p.rank, p.max end end
		return nil
	end
	function GetProfessions()
		local s = {}
		for slot = 1, 7 do s[slot] = w.profs[slot] and (INDEX0 + slot) or nil end
		return s[1], s[2], s[3], s[4], s[5], s[6], s[7]
	end
	function GetProfessionInfo(index)
		local p = type(index) == "number" and w.profs[index - INDEX0]
		if not p then return nil end
		return RW.NAME[p.line] or ("Line" .. p.line), 136240, p.rank, p.max, 2, 0, p.line, 0, nil, nil, RW.NAME[p.line]
	end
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
	for _, f in ipairs(RW.FILES) do
		Load(ns, f)
		-- (The redesign's files load before the route's, as the .toc has them.)
		if f == "Calc.lua" then
			for _, new in ipairs(RW.NEW_FILES) do if Exists(new) then Load(ns, new) end end
		end
	end
	if o.gatherData then
		Load(ns, "DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua")
		Load(ns, "Gathering.lua")
	end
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
	-- Prices: the test's (Team B's pipeline is tested on its own); the shape is Calc's. (The real ones
	-- kept for a test of Calc's own rules over the route: w.real.PlanCost, w.real.RoutePrice.)
	w.real = { PlanCost = Calc.PlanCost, RoutePrice = Calc.RoutePrice }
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
		-- (The game's list follows: a skill-up shows there too.)
		for _, p in pairs(w.profs) do
			if p.line == line then p.rank, p.max = skill, max or ns.state.max end
		end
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
	if o.professions then
		w.SetProfessions(o.professions)
	else
		w.Learn(w.line, o.skill or 1, o.max or 75)
	end
	for _, id in ipairs(o.known or {}) do w.Know(id) end
	w.SetSkill(o.skill or 1, o.max or 75)
	return w
end

return RW
