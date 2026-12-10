-- Gathering.lua's reads of the gathering data and GatherTips.lua's tooltip lines, on the real data
-- files (DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua): the skill a creature asks for, the game's colors,
-- what a creature and a node give your own gathering professions only, the GUIDs and names that
-- find them, and the words a line says (the game's item names, never the data's English).
-- luacheck: globals ADDON_ROOT C_Item TooltipDataProcessor Enum UnitGUID GetProfessions GetProfessionInfo UnitLevel TradeSkillTypeColor issecretvalue DIFFICULT_DIFFICULTY_COLOR TRIVIAL_DIFFICULTY_COLOR
-- luacheck: read globals T GameTooltip LoadGloweyLib ItemsListening Fire
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

local ns = { ok = true }
LoadGloweyLib(ns)
load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", ns)
-- (The game's own item names, as C_Item would give them in a German client.)
local GAME_NAMES = { [2318] = "Leichtes Leder", [2934] = "Ruinierte Lederfetzen", [2447] = "Friedensblume",
	[765] = "Silberblatt", [785] = "Maguskönigskraut" }
ns.ItemNameOf = function(id) return GAME_NAMES[id] end
-- (The game's item cache: a name only once its item is cached; a request asks the server.)
local uncached, requested = {}, {}
C_Item = {
	IsItemDataCachedByID = function(id) return not uncached[id] end,
	GetItemNameByID = function(id) if not uncached[id] then return GAME_NAMES[id] end end,
	RequestLoadItemDataByID = function(id) requested[id] = (requested[id] or 0) + 1 end,
}
-- (Data/Recipes.lua's English names: what a herb node is matched by.)
ns.ItemNames = { [2447] = "Peacebloom", [765] = "Silverleaf", [785] = "Mageroyal" }
ns.Faction = function() return "A" end
local settings = { gatherTips = true, farmTips = true }
ns.Get = function(k) return settings[k] end
local L = setmetatable({}, { __index = function(_, k) return k end })
ns.L = L
ns.Tips = { LineName = function(line) return ({ [393] = "Kürschnerei", [182] = "Kräuterkunde", [186] = "Bergbau", [356] = "Angeln" })[line] end }
local registered = {}
ns.me = { On = function(event, fn) registered[event] = fn end,
	AddTooltipLines = function(kind, fn) registered[kind] = fn return true end }
ns.API = { Colors = function() return { BAD = { 0.9, 0.2, 0.2 } } end, TooltipStyle = function() return "rich" end }
load("Zone.lua", ns)
load("Gathering.lua", ns)
load("GatherTips.lua", ns)
local G, GT = ns.Gathering, ns.GatherTips

-- ---- the rules -------------------------------------------------------------------------------------
T.case("the Skinning a creature asks for, and the game's gathering colors", function()
	T.eq(G.SkinNeed(5), 1, "level 5: 1")
	T.eq(G.SkinNeed(10), 1, "level 10: 1")
	T.eq(G.SkinNeed(15), 50, "level 15: 50")
	T.eq(G.SkinNeed(20), 100, "level 20: 100")
	T.eq(G.SkinNeed(30), 150, "level 30: 150")
	T.eq(G.SkinNeed(60), 300, "level 60: 300")
	T.eq(G.Difficulty(nil, 1), 0, "no skill: red")
	T.eq(G.Difficulty(49, 50), 0, "short of it: red")
	T.eq(G.Difficulty(50, 50), 1, "at it: orange")
	T.eq(G.Difficulty(74, 50), 1, "24 over: orange")
	T.eq(G.Difficulty(75, 50), 2, "25 over: yellow")
	T.eq(G.Difficulty(100, 50), 3, "50 over: green")
	T.eq(G.Difficulty(150, 50), 4, "100 over: gray")
	-- (The client's globals, ColorMixins from its GlobalColor table. Classic's TradeSkillTypeColor
	-- isn't in this client: set here, it must change nothing.)
	DIFFICULT_DIFFICULTY_COLOR = { r = 0.99, g = 0.51, b = 0.26 }
	TRIVIAL_DIFFICULTY_COLOR = { r = 0.49, g = 0.49, b = 0.49 }
	TradeSkillTypeColor = { optimal = { r = 0, g = 0, b = 1 }, trivial = { r = 0, g = 0, b = 1 } }
	T.eq(GT.Color(0)[1], 0.9, "red is Daylight UI's bad ink")
	T.eq(GT.Color(1)[1], 0.99, "orange is the game's DIFFICULT_DIFFICULTY_COLOR")
	T.eq(GT.Color(1)[2], 0.51, "orange is the game's DIFFICULT_DIFFICULTY_COLOR (g)")
	T.eq(GT.Color(4)[1], 0.49, "gray is the game's TRIVIAL_DIFFICULTY_COLOR")
	T.eq(GT.Color(nil)[1], 1, "no skill to color (a pool): white")
	DIFFICULT_DIFFICULTY_COLOR, TRIVIAL_DIFFICULTY_COLOR, TradeSkillTypeColor = nil, nil, nil
	T.eq(GT.Color(1)[2], 0.5, "the globals missing: GlobalColor's orange (row 103)")
	T.eq(GT.Color(2)[3], 0, "the globals missing: yellow all the same")
end)

T.case("GUIDs: a creature's id and a node's entry, never from a secret or another kind", function()
	T.eq(G.NpcOf("Creature-0-5250-0-36-113-0000ABCDEF"), 113, "a creature")
	T.eq(G.NpcOf("Vehicle-0-5250-0-36-3000-0000ABCDEF"), 3000, "a vehicle")
	T.eq(G.NpcOf("Player-5250-0ABCDEF1"), nil, "a player")
	T.eq(G.NpcOf("Pet-0-5250-0-36-113-0100ABCDEF"), nil, "a pet")
	T.eq(G.NpcOf(nil), nil, "none")
	T.eq(G.ObjectOf("GameObject-0-5250-0-36-1618-0000ABCDEF"), 1618, "a node")
	T.eq(G.ObjectOf("Creature-0-5250-0-36-1618-0000ABCDEF"), nil, "a creature is not a node")
	issecretvalue = function(v) return v == "SECRET" end
	-- (Gathering.lua reads issecretvalue as it loads: a fresh copy sees it.)
	local ns2 = { ok = true }
	LoadGloweyLib(ns2)
	load("Zone.lua", ns2)
	load("Gathering.lua", ns2)
	T.eq(ns2.Gathering.NpcOf("SECRET"), nil, "a secret GUID is never read")
	issecretvalue = nil
end)

-- ---- what they give ---------------------------------------------------------------------------------
T.case("a creature: only your own gathering professions, in your skill's color", function()
	local boar = G.UnitLoot(113, { [393] = 1 })
	T.ok(boar ~= nil and #boar == 1, "Stonetusk Boar: one line, Skinning (its Cooking meat is not a gathering line)")
	T.eq(boar[1].line, 393, "Skinning")
	T.eq(boar[1].need, 1, "level 5: skill 1")
	T.eq(boar[1].difficulty, 1, "at skill 1: orange")
	T.eq(G.UnitLoot(113, { [393] = 120 })[1].difficulty, 4, "at 120: gray")
	T.eq(G.UnitLoot(113, { [182] = 200 }), nil, "no Skinning: nothing")
	T.eq(G.UnitLoot(113, {}), nil, "no gathering profession: nothing")
	T.eq(G.UnitLoot(999999, { [393] = 300 }), nil, "a creature the data doesn't know: nothing")
	local items = {}
	for i = 1, #boar[1].loot, 3 do items[boar[1].loot[i]] = boar[1].loot[i + 1] end
	T.ok(items[2318] and items[2934], "Light Leather and Ruined Leather Scraps")
	local prowler = G.UnitLoot(118, { [393] = 1 })
	T.eq(prowler[1].difficulty, 1, "Prowler (level 9-10) needs 1: orange at 1")
end)

T.case("a node: its profession only, by entry or by the name on its tooltip", function()
	local p = G.NodeLoot(1618, { [182] = 1 })
	T.ok(p ~= nil and p[1].line == 182 and p[1].need == 1 and p[1].difficulty == 1, "Peacebloom at Herbalism 1: orange")
	T.eq(G.NodeLoot(1618, { [186] = 300 }), nil, "no Herbalism: nothing")
	T.eq(G.NodeLoot(2040, { [186] = 100 })[1].difficulty, 0, "Mithril at Mining 100: red")
	T.eq(G.NodeByName("Peacebloom"), 1618, "an English client's name")
	T.eq(G.NodeByName("Friedensblume"), 1618, "a herb by its own name in the client's language")
	T.eq(G.NodeByName("Copper Vein"), 1731, "an English vein")
	T.eq(G.NodeByName("Kupferader"), nil, "a vein in another language: not guessed")
	T.eq(G.NodeByName(""), nil, "no name")
end)

-- ---- the words ----------------------------------------------------------------------------------------
T.case("the line: profession and skill, the game's item names with chances, the color", function()
	local label, value, color = GT.Line(G.UnitLoot(113, { [393] = 1 })[1])
	T.eq(label, "Kürschnerei 1", "the profession's name from the game, and the skill it asks for")
	T.ok(value:find("Leichtes Leder", 1, true) and value:find("Ruinierte Lederfetzen", 1, true), "the game's item names: " .. value)
	T.ok(value:find("%%") ~= nil, "with chances")
	T.ok(not value:find("Light Leather", 1, true), "never the data's English")
	T.ok(type(color) == "table" and #color == 3, "and a color")
	-- More than three items: three, then how many more.
	local many = { line = 393, need = 1, difficulty = 1, loot = { 2318, 50, 1, 2934, 30, 1, 2447, 10, 1, 765, 5, 1, 785, 0.5, 1 } }
	local _, v = GT.Line(many)
	T.ok(v:find("+2 more", 1, true) ~= nil, "three, then +N more: " .. v)
	T.ok(v:find("10%", 1, true) ~= nil, "10% as a whole number")
	-- No name known yet: no line (the tooltip fills again).
	T.eq(GT.Line({ line = 393, need = 1, difficulty = 1, loot = { 4304, 50, 1 } }), nil, "no item name yet: no line")
end)

T.case("a German client: the herb names the game has, never locked to English (the review's probe)", function()
	-- A fresh read of the names, early in the session: Friedensblume's item not cached yet.
	local ns3 = { ok = true, GatherNodes = ns.GatherNodes, GatherLoot = ns.GatherLoot, GatherMobs = ns.GatherMobs,
		GatherZones = ns.GatherZones, ItemNames = ns.ItemNames, Faction = ns.Faction,
		-- (Core.lua's ItemNameOf gives the data's English while the game has nothing: never used here.)
		ItemNameOf = function(id) return ns.ItemNames[id] end }
	LoadGloweyLib(ns3)
	load("Zone.lua", ns3)
	load("Gathering.lua", ns3)
	local G3 = ns3.Gathering
	uncached[2447] = true
	requested = {}
	T.eq(G3.NodeByName("Kupferader"), nil, "the first node tooltip (a copper vein): no match")
	T.eq(requested[2447], 1, "the herb's item asked for")
	T.eq(G3.NodeByName("Friedensblume"), nil, "its name not come yet: no match")
	T.eq(requested[2447], 1, "asked once, not on every tooltip")
	-- (GloweyLib's Items.lua waits for it: the item event heard only while something waits.)
	T.ok(ns3.Items.Waiting(2447, "DaylightRecipes.gather"), "its arrival waited for")
	T.ok(ItemsListening(), "the item event heard while it is waited for")
	Fire("GET_ITEM_INFO_RECEIVED", 2934, true)
	T.ok(ns3.Items.Waiting(2447), "another item's arrival: still waiting")
	uncached[2447] = nil
	Fire("GET_ITEM_INFO_RECEIVED", 2447, true)
	T.ok(not ns3.Items.Waiting(2447), "it came: nothing waits")
	T.ok(not ItemsListening(), "and nothing hears the item event")
	T.eq(G3.NodeByName("Friedensblume"), 1618, "once the game has it: matched by its German name")
	T.eq(G3.NodeByName("Peacebloom"), 1618, "the English name still finds it (an English client)")
	G3.NameArrived(765)
	T.eq(G3.NodeByName("Friedensblume"), 1618, "another item's info: nothing lost")
end)

T.case("a node's GUID before its name, through Daylight UI's world lines", function()
	registered.Login()
	GetProfessions = function() return 1 end
	GetProfessionInfo = function() return "Mining", nil, 1, 75, 0, 0, 186 end
	G.Forget()
	-- (Copper Vein's loot, by the game's names.)
	for i = 1, #ns.GatherLoot[ns.GatherNodes[1731][2]], 3 do
		local item = ns.GatherLoot[ns.GatherNodes[1731][2]][i]
		GAME_NAMES[item] = GAME_NAMES[item] or ("Erz " .. item)
	end
	local pre
	TooltipDataProcessor = { AddTooltipPostCall = function() end,
		AddTooltipPreCall = function(kind, fn) if kind == "Object" then pre = fn end end }
	Enum = { TooltipDataType = { Unit = 2, Object = "Object", Corpse = "Corpse" } }
	registered.Login()
	T.ok(type(pre) == "function", "a pre-call on world objects")
	local rows = {}
	local lines = { Row = function(l, v, c) rows[#rows + 1] = { l, v, c } end }
	pre(GameTooltip, { guid = "GameObject-0-1-0-1-1731-0000000001" })
	registered.world(lines, { name = "Kupferader" })
	local function Lines(t) local n = 0 for _, r in ipairs(t) do if r[3] then n = n + 1 end end return n end
	T.eq(Lines(rows), 1, "a copper vein on a German client: found by its GUID (5.2.0: plus where its color changes)")
	rows = {}
	registered.world(lines, { name = "Kupferader" })
	T.eq(#rows, 0, "the next tooltip without its own GUID: not the last one's")
	TooltipDataProcessor, Enum = nil, nil
	GetProfessions, GetProfessionInfo = nil, nil
	G.Forget()
end)

T.case("through Daylight UI's unit and world lines, with the switch", function()
	registered.Login()
	T.ok(type(registered.unit) == "function" and type(registered.world) == "function", "unit and world lines registered")
	GetProfessions = function() return 1, 2 end
	GetProfessionInfo = function(i) if i == 1 then return "Skinning", nil, 30, 300, 0, 0, 393 end return "Herbalism", nil, 1, 75, 0, 0, 182 end
	G.Forget()
	UnitGUID = function(u) return u == "mouseover" and "Creature-0-1-0-1-113-0000000001" or nil end
	local rows = {}
	local lines = { Row = function(l, v, c) rows[#rows + 1] = { l, v, c } end }
	registered.unit(lines, { unit = "mouseover" })
	local function Lines(t) local n = 0 for _, r in ipairs(t) do if r[3] then n = n + 1 end end return n end
	T.eq(Lines(rows), 1, "the boar: its Skinning line (5.2.0: plus where its color changes)")
	T.eq(rows[1][1], "Kürschnerei 1", "labelled")
	rows = {}
	registered.world(lines, { name = "Friedensblume" })
	T.eq(Lines(rows), 1, "a herb by its German name: its Herbalism line")
	rows = {}
	settings.gatherTips = false
	registered.unit(lines, { unit = "mouseover" })
	registered.world(lines, { name = "Friedensblume" })
	T.eq(#rows, 0, "switched off: nothing")
	settings.gatherTips = true
	registered.unit(lines, { unit = nil })
	T.eq(#rows, 0, "no unit (a secret one comes as nil): nothing")
	GetProfessions, GetProfessionInfo, UnitGUID = nil, nil, nil
	G.Forget()
end)

T.case("Professionally Lost is gone: our lines always show; a pool's catch chance; what the route needs", function()
	GetProfessions = function() return 1, 2, 3 end
	GetProfessionInfo = function(i)
		if i == 1 then return "Skinning", nil, 30, 300, 0, 0, 393 end
		if i == 2 then return "Fishing", nil, 60, 75, 0, 0, 356 end
		return "Herbalism", nil, 1, 75, 0, 0, 182
	end
	G.Forget()
	UnitGUID = function(u) return u == "mouseover" and "Creature-0-1-0-1-113-0000000001" or nil end
	ns.ProfLost = { Handed = function() return true end }
	T.ok(GT.ForUnit("mouseover") ~= nil, "a hand-off answer from an old copy is never asked: our loot lines")
	T.ok(GT.ForNode(nil, "Friedensblume") ~= nil, "and a herb keeps ours")
	local said = {}
	local lines = { Line = function(l, v) said[#said + 1] = { l, v } end }
	GT.FarmText = function() return "Elwynn", true end
	GT.FarmLine(lines, { itemID = 2318 })
	T.eq(#said, 1, "Farm In shows")
	ns.ProfLost = nil
	-- A fishing pool in Durotar (fishing level -70) at Fishing 60: every bite lands (60 + 70 + 5 > 100).
	local pool
	for entry, node in pairs(ns.GatherNodes) do if node[3] == 356 then pool = entry break end end
	G.Here = function() return 1411 end
	local list = GT.ForNode(pool)
	T.ok(list and list[1].bite == 100, "Durotar's water at Fishing 60: a catch chance of 100%")
	local rows = GT.Extra(list[1])
	T.eq(rows[1][1], "Catch Chance", "the row's label")
	T.eq(rows[1][2], "100%", "and its amount")
	G.Here = function() return 1417 end   -- (Arathi Highlands, fishing level 130: 60 - 130 + 5 < 0)
	list = GT.ForNode(pool)
	T.eq(list[1].bite, 0, "Arathi's water at 60: no bite lands")
	G.Here = nil
	-- The route needs 30 Light Leather and has 12: the boar's tooltip says 18 more; asked cached only.
	local askedCached
	ns.Route = { Needs = function(cachedOnly) askedCached = cachedOnly return { [2318] = { need = 30, have = 12, lines = { [165] = 30 } } } end }
	local boar = GT.ForUnit("mouseover")
	local extra = GT.Extra(boar[1])
	local function Row(got, label) for _, r in ipairs(got) do if r[1] == label then return r end end end
	T.eq(askedCached, true, "the routes already worked out only")
	T.eq(Row(extra, "Route Needs") and Row(extra, "Route Needs")[2], "Leichtes Leder 18", "Route Needs: the game's item name, and how many more")
	-- 5.2.0: where the color changes next, and what the main item sells for.
	local band = boar[1].difficulty
	local words = ({ "Orange Until", "Yellow Until", "Green Until" })[band]
	T.ok(words and Row(extra, words) and tonumber(Row(extra, words)[2]) > 30, "the skill its color changes at (" .. tostring(words) .. ")")
	local calcWas = ns.Calc
	ns.Calc = { PlanCost = function(item) return item == boar[1].loot[1] and 1250 or nil end, Money = function(c) return c .. "c" end,
		PriceInfo = function(item) if item == boar[1].loot[1] then return { basis = 1250, grade = "fresh", days = 5, need = 3, window = 14 } end end,
		Usable = function(g) return g == "fresh" end, DataNote = function() return nil end }
	local ah = Row(GT.Extra(boar[1]), "Auction House")
	T.ok(ah and ah[2]:find("1250c each", 1, true), "the Auction House price, each")
	-- (ADV3-GATHERTIP-D2, round 6: the price at Price Basis, with Calc.DataNote's words when too few
	-- Price Days back it, owner decision D2; a vendor's price is never called the Auction House's.)
	ns.Calc.DataNote = function(days, need, window)
		if days >= need then return nil end
		return days <= 0 and "No Price History" or ("Price Days: %d of %d"):format(days, window)
	end
	ns.Calc.Usable = function(g) return g == "exact" or g == "fresh" or g == "stale" end
	local main = boar[1].loot[1]
	ns.Calc.PriceInfo = function(item)
		if item == main then return { price = 1300, basis = 1250, grade = "fresh", days = 1, need = 3, window = 14 } end
	end
	ah = Row(GT.Extra(boar[1]), "Auction House")
	T.ok(ah and ah[2]:find("1250c each", 1, true), "at the basis: " .. tostring(ah and ah[2]))
	T.ok(ah and ah[2]:find("Price Days: 1 of 14", 1, true), "1 day of history: the line says Price Days: 1 of 14 (" .. tostring(ah and ah[2]) .. ")")
	ns.Calc.PriceInfo = function(item)
		if item == main then return { price = 1300, basis = 1250, grade = "fresh", days = 5, need = 3, window = 14 } end
	end
	ah = Row(GT.Extra(boar[1]), "Auction House")
	T.ok(ah and ah[2]:find("1250c each$") and not ah[2]:find("Price", 1, true), "enough days: no note (" .. tostring(ah and ah[2]) .. ")")
	-- Sold by a vendor, no Auction House price: Calc.PlanCost gives the vendor's (how "vendor").
	ns.Calc.PlanCost = function(item) if item == main then return 1250, true, "exact", "vendor" end end
	ns.Calc.PriceInfo = function() return nil end
	T.eq(Row(GT.Extra(boar[1]), "Auction House"), nil, "a vendor's price is not called the Auction House's")
	-- A price over three days old ("old"): no line, as before.
	ns.Calc.PriceInfo = function(item)
		if item == main then return { price = 1300, basis = 1250, grade = "old", days = 5, need = 3, window = 14 } end
	end
	T.eq(Row(GT.Extra(boar[1]), "Auction House"), nil, "an old price: no line")
	ns.Calc = calcWas
	ns.Route = { Needs = function() return { [2318] = { need = 5, have = 5 } } end }
	T.eq(Row(GT.Extra(boar[1]), "Route Needs"), nil, "had already: no line")
	ns.Route = nil
	T.eq(Row(GT.Extra(boar[1]), "Route Needs"), nil, "no route engine: no line")
	-- A pool: the casts a still-needed fish takes (its share of the catch, the bites that land).
	local fish = { line = 356, bite = 50, loot = { 2318, 40, 1 } }
	ns.Route = { Needs = function() return { [2318] = { need = 10, have = 0 } } end }
	local casts = Row(GT.Extra(fish), "Casts for 10")
	T.eq(casts and casts[2], "50", "10 / 40% / 50% = 50 casts")
	ns.Route = nil
	GetProfessions, GetProfessionInfo, UnitGUID = nil, nil, nil
	G.Forget()
end)

-- ---- loaded on demand ----------------------------------------------------------------------------------
-- The gathering tables are their own addon (DataLink.lua's ns.NeedGather loads it on the first
-- G.Has): asked for only when a gathering feature needs them, and what was worked out without them
-- forgotten when they come.
T.case("the gathering tables: asked for only when needed, then everything worked out again", function()
	local data, items = {}, {}
	load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", data)
	load("DaylightRecipes_Data/Data/GatherItems.lua", items)
	local TABLES = { "GatherLoot", "GatherMobs", "GatherNodes", "GatherZones" }
	-- A copy of Glowey's Recipes whose gathering tables come when asked (in a fight: not yet).
	local function Lazy()
		local n = { ok = true, GatherItems = items.GatherItems, asked = 0, fighting = false, arrived = {} }
		LoadGloweyLib(n)
		function n.NeedGather()
			n.asked = n.asked + 1
			if n.fighting then return false end
			for _, name in ipairs(TABLES) do n[name] = data[name] end
			for _, fn in ipairs(n.arrived) do fn() end
			return true
		end
		function n.OnGather(fn) n.arrived[#n.arrived + 1] = fn end
		n.Get = function() return true end
		n.Faction = function() return "A" end
		n.ItemNames, n.L, n.API = ns.ItemNames, ns.L, ns.API
		n.me = { On = function() end }
		load("Zone.lua", n)
		load("Gathering.lua", n)
		load("GatherTips.lua", n)
		return n
	end
	local a = Lazy()
	GetProfessions = function() return nil end
	UnitGUID = function() return "Creature-0-5250-0-36-113-0000ABCDEF" end
	T.eq(a.GatherTips.ForUnit("mouseover"), nil, "no gathering profession: a creature's tooltip has no line")
	T.eq(a.GatherTips.ForNode(1618), nil, "nor a node's")
	T.eq(a.Gathering.Farm(6948), nil, "an item no table gives (a Hearthstone): no Farm In")
	T.eq(a.Gathering.Farmable(6948), false, "not farmable")
	T.eq(a.asked, 0, "and the tables were never asked for")
	T.eq(items.GatherItems[2589], true, "(Linen Cloth is one GatherItems names)")
	T.ok(a.Gathering.Farm(2589) ~= nil, "Linen Cloth's Farm In: the tables asked for, and its zones")
	T.eq(a.asked, 1, "asked once")
	local b = Lazy()
	b.fighting = true
	T.eq(b.Gathering.Farm(2589), nil, "in a fight: no Farm In yet")
	T.eq(b.Gathering.Farmable(2589), false, "nor farmable yet")
	T.eq(b.Gathering.Sources(2589), nil, "no sources yet")
	T.ok(b.asked >= 1, "asked for (DataLink.lua loads them when the fight ends)")
	b.fighting = false
	b.NeedGather()
	T.ok(b.Gathering.Farmable(2589), "the fight over and the tables here: farmable (nothing kept from before)")
	T.ok(#b.Gathering.Farm(2589) > 0, "and Linen Cloth has zones to farm it")
	T.eq(#b.Gathering.Sources(2589), #a.Gathering.Sources(2589), "the same sources as the copy that had them at once")
	GetProfessions, UnitGUID = nil, nil
end)

return T.done()
