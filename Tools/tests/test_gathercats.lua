-- The gathering pages by category, with drop chances (owner request 2026-12-10):
--   * a material's category comes from facts (Gathering.lua's G.Category: the item's own class from
--     C_Item.GetItemInfoInstant, else what gives it in the gathering data), never from its name;
--   * GatherPage.lua's lists (In This Zone, Plan Another Zone, Route Needs) draw a folding heading a
--     category (D:Fold, "<section>/<category>"), open for the player's own gathering professions
--     and Cloth, a count while folded; a list of one category has no heading;
--   * an herb row's tooltip lists the node's other drops with their chance, and the other nodes and
--     pools giving the same herb (Also From);
--   * an open-water row says its catch chance in the zone, and its tooltip lists the zone's catches;
--   * ItemTree's tables (t<zone>, i<entry>) are shown like the classic ones, with a short note
--     (owner decision 2026-12-10).
-- Item classes are the client's own (E:\daylight\gamedata\1.60.1.71346\DBFilesClient\item.csv,
-- ClassID/SubclassID): 2447 Peacebloom 7/9, 785 Mageroyal 7/9, 2452 Swiftthistle 7/9, 3820
-- Stranglekelp 7/9, 2770 Copper Ore 7/7, 774 Malachite 7/11, 2318 Light Leather 7/6, 4306 Silk Cloth
-- 7/5, 6358 Oily Blackmouth 7/11, 6291 Raw Brilliant Smallfish 7/8, 6289 Raw Longjaw Mud Snapper 7/8,
-- 769 Chunk of Boar Meat 7/8, 6351 Dented Crate 15/0.
-- luacheck: globals ADDON_ROOT C_Map UnitLevel GetProfessions GetProfessionInfo C_Item wipe
-- luacheck: read globals T
-- (The game's wipe: Where.lua's nearest-NPC look for a rank's trainers, Herbalism's too.)
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

local CLASS = { [2447] = { 7, 9 }, [785] = { 7, 9 }, [2452] = { 7, 9 }, [3820] = { 7, 9 }, [2770] = { 7, 7 },
	[774] = { 7, 11 }, [2318] = { 7, 6 }, [4306] = { 7, 5 }, [6358] = { 7, 11 }, [6291] = { 7, 8 }, [6289] = { 7, 8 },
	[769] = { 7, 8 }, [6351] = { 15, 0 } }
-- Names that would mislead any rule read from them: the category must not follow these.
local NAMES = { [2447] = "Copper Bloom Ore", [2770] = "Peace Herb", [774] = "Malachite Fish", [6358] = "Oily Herb",
	[4306] = "Silk Leather Hide" }

-- A small world (point strings are irrelevant here: one spot each).
local WORLD = {
	GatherLoot = {
		g1415 = { 2447, 100, 1 },                       -- Peacebloom node
		g1417 = { 785, 100, 1, 2452, 20, 1 },           -- Mageroyal node: Swiftthistle 20%
		g1733 = { 3820, 100, 1 },                       -- Stranglekelp node
		g1502 = { 2770, 100, 1, 774, 1, 1 },            -- Copper vein: Malachite 1%
		g17440 = { 6358, 85, 1, 3820, 5, 1 },           -- Oily Blackmouth School: Stranglekelp 5%
		f14 = { 6291, 58.8, 1, 6289, 40, 1, 6351, 0.4, 1 }, -- open water (classic-db fishing table)
		t1437 = { 6289, 63.2, 1, 6291, 36.8, 1 },       -- open water as ItemTree's players recorded it
		s20 = { 2318, 100, 1 },
		i22 = { 2934, 60, 1, 2318, 40, 1 },             -- a creature's skins as ItemTree's players recorded them
		c21 = { 769, 50, 1 },
	},
	GatherNodes = { [1618] = { 1, "g1415", 182, "Peacebloom" }, [1620] = { 50, "g1417", 182, "Mageroyal" },
		[2045] = { 85, "g1733", 182, "Stranglekelp" }, [1731] = { 1, "g1502", 186, "Copper Vein" },
		[180582] = { false, "g17440", 356, "Oily Blackmouth School" } },
	GatherMobs = { [20] = { 5, 6, 393, "s20" }, [21] = { 5, 6, 185, "c21" }, [22] = { 1, 1, 393, "i22" } },
	GatherZones = {
		[100] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, fish = { -70, "f14" },
			nodes = { [1618] = { 30, "!!!!\"" }, [1620] = { 10, "!!!!\"" }, [2045] = { 5, "!!!!\"" }, [1731] = { 12, "!!!!\"" },
				[180582] = { 3, "!!!!\"" } },
			mobs = { [20] = { 8, "!!!!\"" }, [21] = { 8, "!!!!\"" }, [22] = { 4, "!!!!\"" } },
			cloth = { [4306] = { { 30, 28, 32, 40, 0.3, "!!!!\"", 7 } } } },
		[1437] = { map = 0, w = 2000, h = 1000, lo = 20, hi = 30, fish = { 55, "t1437" } },
	},
	GatherTerritory = {},
	GatherLanes = { A = {}, H = {} },
	GatherBands = {},
}

local function World(skills)
	local Any
	Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
	local ns = { ok = true }
	for k, v in pairs(WORLD) do ns[k] = v end
	ns.Faction = function() return "A" end
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	ns.Get = function() return nil end
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Plural = function(n, one, many) return math.floor(math.abs(n)) == 1 and one or many end
	ns.Tips = { LineName = function(line)
		return ({ [182] = "Herbalism", [186] = "Mining", [393] = "Skinning", [356] = "Fishing", [197] = "Tailoring" })[line]
	end }
	ns.ItemNameOf = function(id) return NAMES[id] or ("Item " .. id) end
	ns.Calc = { ItemInfo = function(id) return NAMES[id] or ("Item " .. id) end }
	ns.Doc = setmetatable({ SkillAt = function(s, l) return (type(l) == "number" and l > 1) and ("Skill %d (Minimum Level %d)"):format(s, l) or ("Skill %d"):format(s) end, Color = function() return 1, 1, 1 end,
		ItemName = function(id) return NAMES[id] or ("Item " .. id), "icon" end }, { __index = function() return Any end })
	ns.Queue = { Needs = function() return {} end }
	ns.Store = { Char = function() return {} end, Count = function() return { mine = 0 } end }
	ns.PolestarNames = { quest = {} }
	ns.ProfLost = {}
	ns.API, ns.me = Any, { On = function() end }
	C_Map = { GetMapInfo = function(id) return ({ [100] = { name = "Littlewood" }, [1437] = { name = "Wetlands" } })[id] end,
		GetBestMapForUnit = function() return 100 end }
	setmetatable(ns, { __index = function() return Any end })
	load("Ranks.lua", ns)
	load("GatherTips.lua", ns)
	load("Where.lua", ns)
	load("Pages.lua", ns)
	load("GatherLoop.lua", ns)
	load("GatherPage.lua", ns)
	UnitLevel = function() return 20 end
	local list = {}
	for line, rank in pairs(skills) do list[#list + 1] = { line, rank } end
	GetProfessions = function()
		local out = {}
		for i = 1, #list do out[i] = i end
		return unpack(out)
	end
	GetProfessionInfo = function(i) return "P", nil, list[i][2], 300, 0, 0, list[i][1] end
	ns.Gathering.Forget()
	return ns, ns.Gathering, ns.GatherPage
end

local itemWas
local function Classes()
	itemWas = C_Item
	C_Item = { GetItemInfoInstant = function(id)
		local c = CLASS[id]
		if not c then return nil end
		return id, "", "", "", 1, c[1], c[2]
	end }
end
local function Restore()
	C_Item, C_Map, UnitLevel, GetProfessions, GetProfessionInfo = itemWas, nil, nil, nil, nil
end

-- A doc that records lines, rows and folding headings, its state kept between drawings.
local function NewDoc(state)
	local d = { lines = {}, rows = {}, folds = {}, state = state or {} }
	function d:Heading(t) self.lines[#self.lines + 1] = t end
	function d:Line(t) self.lines[#self.lines + 1] = t end
	function d:Row(o)
		self.rows[#self.rows + 1] = o
		return { left = { SetTextColor = function() end } }
	end
	function d.Pickers() end
	function d.Buttons() end
	function d.Gap() end
	function d:Fold(o)
		self.state.fold = self.state.fold or {}
		local open = self.state.fold[o.key]
		if open == nil then open = o.open == true end
		local count = o.count
		if not open and type(count) == "function" then count = count() end
		local f = { key = o.key, title = o.title, open = open, count = count, indent = o.indent,
			press = function() self.state.fold[o.key] = not open end }
		self.folds[#self.folds + 1] = f
		self.rows[#self.rows + 1] = { fold = o.key, left = o.title }
		return open
	end
	return d
end
local function Fold(d, key)
	for _, f in ipairs(d.folds) do if f.key == key then return f end end
end
-- The rows drawn under a folding heading (up to the next heading).
local function Under(d, key)
	local out, inside = {}, false
	for _, r in ipairs(d.rows) do
		if r.fold then inside = r.fold == key
		elseif inside then out[#out + 1] = r end
	end
	return out
end
-- A row's tooltip as read: { lines = { text, ... }, pairs = { [left] = right } }.
local function Tip(r)
	local t = { lines = {}, pairs = {}, order = {} }
	local tip = { SetText = function(_, s) t.lines[#t.lines + 1] = s end, SetItemByID = function() end,
		AddLine = function(_, s) t.lines[#t.lines + 1] = s end,
		AddDoubleLine = function(_, l, rr) t.pairs[l] = rr t.order[#t.order + 1] = l end }
	r.tip(tip)
	local function has(s) for _, v in ipairs(t.lines) do if v == s then return true end end return false end
	t.has = has
	return t
end
local function RowOf(d, left)
	for _, r in ipairs(d.rows) do if r.left == left and not r.fold then return r end end
end

T.case("a material's category: the item's own class, else what gives it; never its name", function()
	Classes()
	local _, G = World({ [182] = 100 })
	T.eq(G.Category(2447), "herb", "Peacebloom (named 'Copper Bloom Ore' here): Trade Goods, Herb")
	T.eq(G.Category(2770), "ore", "Copper Ore (named 'Peace Herb'): Metal & Stone")
	T.eq(G.Category(2318), "leather", "Light Leather: Leather")
	T.eq(G.Category(4306), "cloth", "Silk Cloth: Cloth")
	T.eq(G.Category(774), "ore", "Malachite (class Other, named '... Fish'): a mining node gives it")
	T.eq(G.Category(6358), "fish", "Oily Blackmouth (class Other, named '... Herb'): a fishing pool gives it")
	T.eq(G.Category(6291), "fish", "a raw fish (Trade Goods, Cooking): open water gives it")
	T.eq(G.Category(769), "cook", "boar meat (Trade Goods, Cooking), a kill's: Cooking")
	T.eq(G.Category(6351), "other", "a fished-up crate (Junk): Other, never Fish")
	T.eq(G.Category(3820), "herb", "Stranglekelp: its class (Herb) before the pools that also give it")
	Restore()
end)

T.case("Route Needs: a folding heading a category, open for the player's professions and Cloth", function()
	Classes()
	local ns, _, GP = World({ [182] = 100, [356] = 50 })
	ns.Route = { Needs = function()
		return { [4306] = { need = 40, have = 0, lines = { [197] = 40 } }, [2447] = { need = 20, have = 2, lines = { [197] = 20 } },
			[2770] = { need = 10, have = 0, lines = { [197] = 10 } }, [6291] = { need = 5, have = 0, lines = { [197] = 5 } },
			[785] = { need = 3, have = 0, lines = { [197] = 3 } } }
	end }
	local state = { fold = { routes = true } }
	local d = NewDoc(state)
	GP.RouteNeeds(d)
	local herb, ore, fish, cloth = Fold(d, "routes/herb"), Fold(d, "routes/ore"), Fold(d, "routes/fish"), Fold(d, "routes/cloth")
	T.ok(herb and herb.title == "Herbs" and herb.open, "Herbs: open (Herbalism is the player's)")
	T.ok(fish and fish.title == "Fish" and fish.open, "Fish: open (Fishing is the player's)")
	T.ok(cloth and cloth.title == "Cloth" and cloth.open, "Cloth: open")
	T.ok(ore and ore.title == "Ore & Stone" and ore.open == false, "Ore & Stone: folded (no Mining)")
	T.eq(ore.count, "1 Item", "folded: its count")
	T.eq(ore.indent, 8, "inside Route Needs: indented")
	local order = {}
	for _, f in ipairs(d.folds) do order[#order + 1] = f.key end
	T.eq(table.concat(order, ","), "routes,routes/herb,routes/ore,routes/fish,routes/cloth", "in the categories' order")
	local herbs = Under(d, "routes/herb")
	T.eq(#herbs, 2, "two herbs under Herbs")
	T.eq(herbs[1].left, "Copper Bloom Ore", "the herb named like ore is under Herbs (by its class)")
	T.eq(#Under(d, "routes/ore"), 0, "folded: nothing drawn under Ore & Stone")
	T.eq(Under(d, "routes/cloth")[1].left, "Silk Leather Hide", "Silk Cloth under Cloth")
	ore.press()
	local d2 = NewDoc(state)
	GP.RouteNeeds(d2)
	T.eq(Fold(d2, "routes/ore").open, true, "pressed: open")
	T.eq(Under(d2, "routes/ore")[1].left, "Peace Herb", "Copper Ore under Ore & Stone")
	-- Its tooltip: the nodes and pools giving it, with the chance.
	local t = Tip(RowOf(d2, "Copper Bloom Ore"))
	T.ok(t.has("Gathered From"), "Gathered From")
	T.eq(t.pairs["Copper Bloom Ore Node"], "100%", "its node, 100%")
	Restore()
end)

T.case("In This Zone: by category; one category alone has no heading", function()
	Classes()
	local _, _, GP = World({ [182] = 100, [186] = 50 })
	local d = NewDoc()
	GP.Here(d)
	T.ok(Fold(d, "here/herb") and Fold(d, "here/herb").open, "Herbs: open")
	T.ok(Fold(d, "here/ore") and Fold(d, "here/ore").open, "Ore & Stone: open (Mining)")
	T.eq(#Under(d, "here/herb"), 3, "Peacebloom, Mageroyal, Stranglekelp")
	T.eq(Under(d, "here/herb")[1].indent, 16, "rows under a category: indented")
	T.eq(Under(d, "here/ore")[1].left, "Peace Herb", "the vein's ore")
	local h = NewDoc()
	GP.Sections(h, { game = 182, line = 182, name = "Herbalism", skill = 100, max = 150 })
	T.eq(Fold(h, "here/herb"), nil, "an Herbalism page: one category, no heading")
	T.ok(RowOf(h, "Item 785") ~= nil, "its rows drawn as before")
	Restore()
end)

T.case("an herb row's tooltip: the node's other drops with their chance, and Also From", function()
	Classes()
	local _, _, GP = World({ [182] = 100 })
	local d = NewDoc()
	GP.Here(d)
	local t = Tip(RowOf(d, "Item 785"))
	T.ok(t.has("Other Drops"), "Other Drops")
	T.eq(t.pairs["Item 2452"], "20%", "Swiftthistle 20%, from the node's loot table")
	local kelp = Tip(RowOf(d, "Item 3820"))
	T.ok(kelp.has("Also From"), "Stranglekelp: Also From")
	T.eq(kelp.pairs["Oily Herb Pool"], "5%", "the pool that gives it, named by what it gives most of: 5%")
	T.ok(not kelp.has("Other Drops"), "its own node gives nothing else: no Other Drops")
	T.ok(not kelp.has("Chances Recorded by Players"), "classic tables: no note")
	local m = NewDoc()
	local _, _, GPm = World({ [186] = 100 })
	GPm.Here(m)
	T.eq(Tip(RowOf(m, "Peace Herb")).pairs["Malachite Fish"], "1%", "a vein's Malachite: 1%")
	T.eq(GP.Pct(0.4), "<1%", "<1%")
	T.eq(GP.Pct(58.8), "59%", "rounded")
	T.eq(GP.PctRange(2.6, 2.9), "3%", "the same once rounded: one number")
	T.eq(GP.PctRange(20, 40), "20% to 40%", "else a range")
	Restore()
end)

T.case("an open-water row: its catch chance in the zone, every catch in its tooltip", function()
	Classes()
	local _, _, GP = World({ [356] = 50 })
	local d = NewDoc()
	GP.Here(d)
	local r = RowOf(d, "Item 6291")
	T.ok(r ~= nil, "the zone's open-water fish")
	T.eq(r.sub, "Fishing · Open Water 59%", "its chance in the zone's open-water table, on the row")
	local t = Tip(r)
	T.ok(t.has("Open Water Catches"), "Open Water Catches")
	T.eq(t.order[1], "Item 6291", "the row's fish first")
	T.eq(t.pairs["Item 6291"], "59%", "58.8%")
	T.eq(t.pairs["Item 6289"], "40%", "the other catch")
	T.eq(t.pairs["Item 6351"], "<1%", "the crate")
	Restore()
end)

T.case("ItemTree's open-water table (t<zone>): shown like the classic ones, with a short note", function()
	Classes()
	local _, G, GP = World({ [356] = 50 })
	T.eq(G.LootSource("t1437"), "players", "t<zone>: players' records")
	T.eq(G.LootSource("i5"), "players", "i<entry>: players' records")
	T.eq(G.LootSource("f14"), "db", "f: the classic database")
	GP.Plan(1437)
	local d = NewDoc({ fold = { plan = true } })
	GP.Planner(d)
	local r = RowOf(d, "Item 6289")
	T.ok(r ~= nil, "Wetlands' open-water fish")
	T.eq(r.sub, "Fishing · Open Water 63%", "its recorded chance")
	local t = Tip(r)
	T.eq(t.pairs["Item 6291"], "37%", "the other catch")
	T.ok(t.has("Chances Recorded by Players"), "the note")
	GP.Plan(nil)
	Restore()
end)

-- Fix 2026-12-10 (release triage, finding 4): a skinning row kept no loot keys (G.ZoneList's
-- creature rows), so its tooltip never said a chance and ItemTree's 34 skinning tables never showed.
T.case("a skinning row's tooltip: its creatures' skins with their chance; ItemTree's with the note", function()
	Classes()
	local _, _, GP = World({ [393] = 50 })
	local d = NewDoc()
	GP.Here(d)
	local scraps = RowOf(d, "Item 2934")
	T.ok(scraps ~= nil, "the ItemTree creature's main skin is a row")
	local t = Tip(scraps)
	T.ok(t.has("Skinning Drops"), "Skinning Drops")
	T.eq(t.order[1], "Item 2934", "the row's own skin first")
	T.eq(t.pairs["Item 2934"], "60%", "its chance, from the creature's recorded skins")
	T.eq(t.pairs["Item 2318"], "40%", "the other skin")
	T.ok(t.has("Chances Recorded by Players"), "ItemTree's numbers: the note")
	local leather = Tip(RowOf(d, "Item 2318"))
	T.ok(leather.has("Skinning Drops"), "a classic creature's skinning row too")
	T.eq(leather.pairs["Item 2318"], "100%", "its chance")
	T.ok(not leather.has("Chances Recorded by Players"), "classic table: no note")
	Restore()
end)

-- Fix 2026-12-10 (release triage, finding 6): a gathering profession's own page lists Route Needs
-- again, only that profession's materials (as its section on the Gathering page).
T.case("a gathering profession's page: Route Needs, only its own materials", function()
	Classes()
	local ns, _, GP = World({ [182] = 100, [356] = 50 })
	-- (The game's wipe, which the page's Leveling Guide reaches through Where.lua.)
	local wipeWas = rawget(_G, "wipe")
	wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	ns.Route = { Needs = function()
		return { [4306] = { need = 40, have = 0, lines = { [197] = 40 } }, [2447] = { need = 20, have = 2, lines = { [197] = 20 } },
			[2770] = { need = 10, have = 0, lines = { [197] = 10 } }, [6291] = { need = 5, have = 0, lines = { [197] = 5 } },
			[785] = { need = 3, have = 0, lines = { [197] = 3 } } }
	end }
	local state = { fold = { routes = true } }
	local h = NewDoc(state)
	GP.Sections(h, { game = 182, line = 182, name = "Herbalism", skill = 100, max = 150 })
	local f = Fold(h, "routes")
	T.ok(f ~= nil, "Herbalism's page has Route Needs")
	local names = {}
	for _, r in ipairs(Under(h, "routes")) do names[#names + 1] = r.left end
	table.sort(names)
	T.eq(table.concat(names, ","), "Copper Bloom Ore,Item 785", "only the herbs (Peacebloom, Mageroyal): no cloth, ore or fish")
	local fish = NewDoc(state)
	GP.Sections(fish, { game = 356, line = 356, name = "Fishing", skill = 50, max = 75 })
	local fishNames = {}
	for _, r in ipairs(Under(fish, "routes")) do fishNames[#fishNames + 1] = r.left end
	T.eq(table.concat(fishNames, ","), "Item 6291", "Fishing's page: only the fish")
	wipe = wipeWas
	Restore()
end)

return T.done()
