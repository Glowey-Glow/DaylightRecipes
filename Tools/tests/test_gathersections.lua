-- The Gathering page, one section per gathering profession (owner request 2026-12-10):
--   * a heading that folds for each gathering profession of the player's, in the game's order
--     (WindowMenu's MyProfessions: GetProfessions' slots), the profession's row itself: icon, name,
--     skill / cap, where to level it under it; a right-click (a controller's Y) its own page;
--   * under each, only what that profession gathers: In This Zone and the planned zone by the zone
--     row's own profession (G.ZoneList's line), Route Needs by the item's category (G.Category);
--     its own category drawn with no heading (no "Herbs" inside Herbalism);
--   * In This Zone / Plan Another Zone / Route Needs as headings only when a section has more than one;
--   * what none of them gathers (cloth, a kill's meat, a profession the player doesn't have) under
--     Other Materials, by category;
--   * one zone picker for every section;
--   * open to start: the first still gaining points, the rest folded with a count; a press opens one;
--   * Route Needs' items stay out of Materials for the Queue, folded or not (said once).
-- Item classes are the client's own (E:\daylight\gamedata\1.60.1.71346\DBFilesClient\item.csv,
-- ClassID/SubclassID), as test_gathercats.lua lists them.
-- luacheck: globals ADDON_ROOT C_Map UnitLevel GetProfessions GetProfessionInfo C_Item
-- luacheck: read globals T
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end

local HERB, MINE, SKIN, FISH = 182, 186, 393, 356
local CLASS = { [2447] = { 7, 9 }, [785] = { 7, 9 }, [2452] = { 7, 9 }, [3820] = { 7, 9 }, [2770] = { 7, 7 },
	[774] = { 7, 11 }, [2318] = { 7, 6 }, [4306] = { 7, 5 }, [6358] = { 7, 11 }, [6291] = { 7, 8 }, [6289] = { 7, 8 },
	[769] = { 7, 8 }, [6351] = { 15, 0 } }

local WORLD = {
	GatherLoot = {
		g1415 = { 2447, 100, 1 },                       -- Peacebloom node
		g1417 = { 785, 100, 1, 2452, 20, 1 },           -- Mageroyal node: Swiftthistle 20%
		g1733 = { 3820, 100, 1 },                       -- Stranglekelp node
		g1502 = { 2770, 100, 1, 774, 1, 1 },            -- Copper vein: Malachite 1%
		g17440 = { 6358, 85, 1, 3820, 5, 1 },           -- Oily Blackmouth School
		f14 = { 6291, 58.8, 1, 6289, 40, 1, 6351, 0.4, 1 }, -- open water
		t1437 = { 6289, 63.2, 1, 6291, 36.8, 1 },
		s20 = { 2318, 100, 1 },                         -- a skinnable beast: Light Leather
		c21 = { 769, 50, 1 },                           -- a boar's meat (Cooking: no gathering profession)
	},
	GatherNodes = { [1618] = { 1, "g1415", HERB, "Peacebloom" }, [1620] = { 50, "g1417", HERB, "Mageroyal" },
		[2045] = { 85, "g1733", HERB, "Stranglekelp" }, [1731] = { 1, "g1502", MINE, "Copper Vein" },
		[180582] = { false, "g17440", FISH, "Oily Blackmouth School" } },
	GatherMobs = { [20] = { 5, 6, SKIN, "s20" }, [21] = { 5, 6, 185, "c21" } },
	GatherZones = {
		[100] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, fish = { -70, "f14" },
			nodes = { [1618] = { 30, "!!!!\"" }, [1620] = { 10, "!!!!\"" }, [2045] = { 5, "!!!!\"" }, [1731] = { 12, "!!!!\"" },
				[180582] = { 3, "!!!!\"" } },
			mobs = { [20] = { 8, "!!!!\"" }, [21] = { 8, "!!!!\"" } },
			cloth = { [4306] = { { 30, 28, 32, 40, 0.3, "!!!!\"", 7 } } } },
		[1437] = { map = 0, w = 2000, h = 1000, lo = 20, hi = 30, fish = { 55, "t1437" } },
	},
	GatherTerritory = {},
	GatherLanes = { A = {}, H = {} },
	GatherBands = {},
}

-- The player: Mining (capped at 75), Herbalism 100 of 150 and Fishing 50 of 75, in the game's
-- order Mining, Herbalism, Fishing (not the old Herbalism-first order, nor by name).
local PROFS = {
	{ game = MINE, line = MINE, name = "Mining", icon = 1, skill = 75, max = 75, slot = 1 },
	{ game = HERB, line = HERB, name = "Herbalism", icon = 2, skill = 100, max = 150, slot = 2 },
	{ game = FISH, line = FISH, name = "Fishing", icon = 3, skill = 50, max = 75, slot = 3 },
}

local itemWas
local function World(profs)
	profs = profs or PROFS
	itemWas = C_Item
	C_Item = { GetItemInfoInstant = function(id)
		local c = CLASS[id]
		if not c then return nil end
		return id, "", "", "", 1, c[1], c[2]
	end }
	local Any
	Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
	local ns = { ok = true }
	for k, v in pairs(WORLD) do ns[k] = v end
	ns.Faction = function() return "A" end
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	ns.Get = function() return nil end
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Plural = function(n, one, many) return n == 1 and one or many end
	ns.Tips = { LineName = function(line)
		return ({ [HERB] = "Herbalism", [MINE] = "Mining", [SKIN] = "Skinning", [FISH] = "Fishing", [197] = "Tailoring" })[line]
	end }
	ns.ItemNameOf = function(id) return "Item " .. id end
	ns.Calc = { ItemInfo = function(id) return "Item " .. id end }
	ns.Doc = setmetatable({ SkillAt = function(s, l) return (type(l) == "number" and l > 1) and ("Skill %d (Minimum Level %d)"):format(s, l) or ("Skill %d"):format(s) end, Color = function() return 1, 1, 1 end,
		ItemName = function(id) return "Item " .. id, "icon" end }, { __index = function() return Any end })
	-- The queue: Silk Cloth 5 (cloth), boar meat 3 (a kill's), Peacebloom 4 (also a route's need).
	ns.Queue = { Needs = function() return { [4306] = 5, [769] = 3, [2447] = 4 } end }
	ns.Store = { Char = function() return {} end, Count = function() return { mine = 0 } end }
	-- The routes: Copper Ore (Mining's), Light Leather (no Skinning: Other), Peacebloom (Herbalism's).
	ns.Route = { Needs = function()
		return { [2770] = { need = 10, have = 0, lines = { [197] = 10 } }, [2318] = { need = 6, have = 1, lines = { [197] = 6 } },
			[2447] = { need = 20, have = 2, lines = { [197] = 20 } } }
	end }
	ns.PolestarNames = { quest = {} }
	ns.ProfLost = {}
	ns.API, ns.me = Any, { On = function() end }
	ns.Win = { MyProfessions = function() return profs end }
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
	GetProfessions = function()
		local out = {}
		for i = 1, #profs do out[i] = i end
		return unpack(out)
	end
	GetProfessionInfo = function(i) return profs[i].name, nil, profs[i].skill, profs[i].max, 0, 0, profs[i].game end
	ns.Gathering.Forget()
	return ns, ns.Gathering, ns.GatherPage
end
local function Restore()
	C_Item, C_Map, UnitLevel, GetProfessions, GetProfessionInfo = itemWas, nil, nil, nil, nil
end

-- A doc that records what is drawn, in order: { kind = "fold" | "row" | "line", ... }, its state kept
-- between drawings; a fold as Doc.lua's D:Fold decides it (o.right: the right text stays, the count
-- goes after the sub while folded).
local function NewDoc(state)
	local d = { items = {}, folds = {}, pickers = 0, state = state or {} }
	function d:Heading(t) self.items[#self.items + 1] = { kind = "line", text = t } end
	function d:Line(t, _, _, indent) self.items[#self.items + 1] = { kind = "line", text = t, indent = indent } end
	function d:Row(o)
		o.kind = "row"
		self.items[#self.items + 1] = o
		return { left = { SetTextColor = function() end } }
	end
	function d:Pickers() self.pickers = self.pickers + 1 end
	function d.Buttons() end
	function d.Gap() end
	function d:Fold(o)
		self.state.fold = self.state.fold or {}
		local open = self.state.fold[o.key]
		if open == nil then open = o.open == true end
		local count = o.count
		if not open and type(count) == "function" then count = count() end
		local sub = o.sub
		if not open and o.right and type(count) == "string" then sub = sub and (sub .. " · " .. count) or count end
		local f = { kind = "fold", key = o.key, title = o.title, open = open, count = count, sub = sub, right = o.right,
			icon = o.icon, indent = o.indent, alt = o.alt, tip = o.tip,
			press = function() self.state.fold[o.key] = not open end }
		self.folds[#self.folds + 1] = f
		self.items[#self.items + 1] = f
		return open
	end
	return d
end
local function Fold(d, key)
	for _, f in ipairs(d.folds) do if f.key == key then return f end end
end
local function Top(key) return key:match("^gather/[^/]+$") ~= nil end
-- What a profession's section draws (between its heading and the next one): { rows, folds, lines }.
local function Section(d, key)
	local out = { rows = {}, folds = {}, lines = {} }
	local inside = false
	for _, e in ipairs(d.items) do
		if e.kind == "fold" and Top(e.key) then inside = e.key == key
		elseif inside then
			if e.kind == "row" then out.rows[#out.rows + 1] = e
			elseif e.kind == "fold" then out.folds[#out.folds + 1] = e
			else out.lines[#out.lines + 1] = e end
		end
	end
	return out
end
local function Items(rows)
	local set, n = {}, 0
	for _, r in ipairs(rows) do
		local id = tonumber((r.left or ""):match("^Item (%d+)$"))
		if id and not set[id] then
			set[id] = true
			n = n + 1
		end
	end
	return set, n
end
local function Same(set, list, what)
	local want = {}
	for _, id in ipairs(list) do want[id] = true end
	for id in pairs(set) do T.ok(want[id], what .. ": item " .. id .. " is not its own") end
	for id in pairs(want) do T.ok(set[id], what .. ": item " .. id .. " missing") end
end
-- Every section open, and its lists' headings open too.
local function AllOpen()
	local fold = {}
	for _, k in ipairs({ "186", "182", "356", "other" }) do
		fold["gather/" .. k] = true
		for _, b in ipairs({ "here", "plan", "routes" }) do fold["gather/" .. k .. "/" .. b] = true end
	end
	return { fold = fold }
end

T.case("one heading a gathering profession, in the game's order, then Other Materials", function()
	local _, _, GP = World()
	local d = NewDoc()
	GP.PartPage(d)
	local tops = {}
	for _, f in ipairs(d.folds) do if Top(f.key) then tops[#tops + 1] = f.title end end
	T.eq(table.concat(tops, ","), "Mining,Herbalism,Fishing,Other Materials", "the game's order (MyProfessions), Other last")
	local herb = Fold(d, "gather/182")
	T.eq(herb.right, "100 / 150", "its skill on the right")
	T.eq(herb.icon, 2, "its icon")
	T.ok(type(herb.sub) == "string" and herb.sub ~= "", "where to level it (or why not) under it: " .. tostring(herb.sub))
	-- (No right-click to "its own page" since 2026-12-16, routes redesign 9b: this is the one Gathering
	-- page, and a profession's own page opens it on its section.)
	T.eq(herb.alt, nil, "no right-click to another page")
	T.eq(d.pickers, 1, "one zone picker for every section")
	for _, e in ipairs(d.items) do
		T.ok(not (e.kind == "line" and e.text == "Gathering Professions"), "no separate Gathering Professions list")
	end
	Restore()
end)

T.case("each section holds only its own materials; the rest under Other Materials", function()
	local _, _, GP = World()
	local d = NewDoc(AllOpen())
	GP.PartPage(d)
	Same((Items(Section(d, "gather/182").rows)), { 2447, 785, 3820 }, "Herbalism: its herb nodes (Peacebloom also a route's)")
	Same((Items(Section(d, "gather/186").rows)), { 2770 }, "Mining: its vein's ore, here and a route's")
	Same((Items(Section(d, "gather/356").rows)), { 6358, 6291 }, "Fishing: its pool and open water")
	Same((Items(Section(d, "gather/other").rows)), { 4306, 769, 2318 }, "Other: cloth, a kill's meat, leather with no Skinning")
	-- (No category heading that is the profession itself.)
	for _, k in ipairs({ "182", "186", "356" }) do
		for _, f in ipairs(Section(d, "gather/" .. k).folds) do
			local cat = f.key:match("/([%a]+)$")
			T.ok(cat ~= "herb" and cat ~= "ore" and cat ~= "fish", "no " .. f.title .. " heading inside its own profession")
		end
	end
	-- (List headings only where a section has more than one list.)
	T.ok(Fold(d, "gather/182/here") and Fold(d, "gather/182/routes"), "Herbalism: In This Zone and Route Needs, both headed")
	T.eq(Fold(d, "gather/356/here"), nil, "Fishing: only In This Zone, so just its rows")
	T.ok(Fold(d, "gather/other/routes") ~= nil, "Other Materials: its two lists headed")
	-- (Other Materials: a list of one category has no heading, as before; queue materials under their label.)
	T.ok(Fold(d, "gather/other/routes/leather") == nil, "one category alone in a list: no heading")
	local said = false
	for _, l in ipairs(Section(d, "gather/other").lines) do if l.text == "Materials for the Queue" then said = true end end
	T.ok(said, "cloth and meat in this zone: under Materials for the Queue")
	Restore()
end)

T.case("open to start: the first still gaining points; the rest folded with a count; a press opens one", function()
	local _, _, GP = World()
	local state = {}
	local d = NewDoc(state)
	GP.PartPage(d)
	T.eq(Fold(d, "gather/186").open, false, "Mining, capped: folded")
	T.eq(Fold(d, "gather/182").open, true, "Herbalism, the first still gaining points: open")
	T.eq(Fold(d, "gather/356").open, false, "Fishing: folded")
	T.eq(Fold(d, "gather/other").open, false, "Other Materials: folded")
	T.eq(#Section(d, "gather/356").rows, 0, "folded: nothing drawn under it")
	local fish = Fold(d, "gather/356")
	T.eq(fish.count, "2 items", "folded: its count")
	T.ok(fish.sub:find(" · 2 items", 1, true) ~= nil, "the count after its sub: " .. tostring(fish.sub))
	T.eq(fish.right, "50 / 75", "the skill stays on the right")
	fish.press()
	local d2 = NewDoc(state)
	GP.PartPage(d2)
	T.eq(Fold(d2, "gather/356").open, true, "pressed: open")
	T.eq(#Section(d2, "gather/356").rows, 2, "its rows drawn")
	T.eq(Fold(d2, "gather/182").open, true, "the others as they were")
	-- (No profession still gaining points: the first one open.)
	local _, _, GPc = World({ { game = MINE, line = MINE, name = "Mining", skill = 75, max = 75 },
		{ game = FISH, line = FISH, name = "Fishing", skill = 300, max = 300 } })
	local dc = NewDoc()
	GPc.PartPage(dc)
	T.eq(Fold(dc, "gather/186").open, true, "all capped: the first open")
	Restore()
end)

T.case("Route Needs' items stay out of Materials for the Queue, folded or not", function()
	local _, _, GP = World()
	local d = NewDoc({ fold = { ["gather/182"] = true, ["gather/other"] = true, ["gather/other/here"] = true } })
	GP.PartPage(d)
	T.eq(Fold(d, "gather/182/routes").open, false, "Herbalism's Route Needs: folded")
	for _, e in ipairs(d.items) do
		T.ok(not (e.kind == "row" and e.left == "Item 2447" and e.right == "need 4 more"),
			"Peacebloom, a route's need: not again under Materials for the Queue")
	end
	local cloth
	for _, e in ipairs(Section(d, "gather/other").rows) do if e.left == "Item 4306" then cloth = e end end
	T.ok(cloth and cloth.right == "need 5 more", "Silk Cloth, no route's: under Materials for the Queue")
	local d2 = NewDoc(AllOpen())
	GP.PartPage(d2)
	local route
	for _, e in ipairs(Section(d2, "gather/182").rows) do if e.left == "Item 2447" and e.right == "2 / 20" then route = e end end
	T.ok(route ~= nil, "opened: Peacebloom under Herbalism's Route Needs")
	Restore()
end)

T.case("a planned zone: each section lists what its profession finds there", function()
	local _, _, GP = World()
	GP.Plan(1437)
	local d = NewDoc(AllOpen())
	GP.PartPage(d)
	T.eq(d.pickers, 1, "still one picker")
	T.ok(Fold(d, "gather/356/plan") ~= nil, "Fishing: Plan Another Zone beside In This Zone, headed")
	Same((Items(Section(d, "gather/356").rows)), { 6358, 6291, 6289 }, "Fishing: here and Wetlands' open water")
	T.eq(Fold(d, "gather/182/plan"), nil, "Herbalism: nothing in Wetlands, no list for it")
	GP.Plan(nil)
	Restore()
end)

-- ---- routes redesign 9b (2026-12-16, owner answer 9): one Gathering page --------------------------
-- A gathering profession's own page is this page opened on its section, and each section holds what
-- that page had: Leveling (the train stop and the zones giving points now) and the Leveling Guide.
-- Fails on v5.6.1 (PartPage took no profession; no Leveling in the sections).
T.case("9b: each open section has its Leveling, folded, keyed per profession", function()
	-- (The game's wipe, which Where.lua's rank lookup uses.)
	if not rawget(_G, "wipe") then rawset(_G, "wipe", function(t) for k in pairs(t) do t[k] = nil end return t end) end
	local _, _, GP = World()

	local d = NewDoc(AllOpen())
	GP.PartPage(d)
	for _, k in ipairs({ "186", "182", "356" }) do
		local f = Fold(d, "gather/" .. k .. "/level")
		T.ok(f ~= nil and f.title == "Leveling", "section " .. k .. ": a Leveling heading")
		T.eq(f and f.open, false, "folded to start")
	end
	T.eq(Fold(d, "gather/other/level"), nil, "Other Materials: none")
	local d2 = NewDoc(AllOpen())
	d2.state.fold["gather/182/level"] = true
	GP.PartPage(d2)
	local lines = {}
	for _, e in ipairs(Section(d2, "gather/182").lines) do lines[#lines + 1] = e.text end
	local said = table.concat(lines, " | ")
	T.ok(said:find("Journeyman", 1, true) or said:find("zone gives points", 1, true) or said:find("Expert", 1, true),
		"opened: its train stop or leveling zones, as its own page had: " .. said)
	Restore()
end)

T.case("9b: opened on a profession, its section is open (once), the others as they were", function()
	local _, _, GP = World()
	local d = NewDoc()
	GP.PartPage(d, FISH)
	T.eq(Fold(d, "gather/356").open, true, "Fishing's page: Fishing's section open")
	T.eq(Fold(d, "gather/182").open, false, "Herbalism folded (only the asked one opens)")
	Fold(d, "gather/356").press()
	local d2 = NewDoc(d.state)
	GP.PartPage(d2, FISH)
	T.eq(Fold(d2, "gather/356").open, false, "folded by a press: stays folded while the same page shows")
	GP.PartPage(NewDoc(d.state), nil)
	local d3 = NewDoc(d.state)
	GP.PartPage(d3, FISH)
	T.eq(Fold(d3, "gather/356").open, true, "asked for again: open again")
	Restore()
end)

T.case("9b: a gathering profession's own page is the Gathering page", function()
	local f = assert(io.open(ROOT .. "/WindowMenu.lua", "rb"))
	local src = f:read("*a")
	f:close()
	local body = src:match("function Menu%.GatherPage%(d%)(.-)\nend")
	T.ok(body and body:find("GP.PartPage(d, p.game)", 1, true), "Menu.GatherPage draws GP.PartPage on its profession")
	T.ok(not body:find("GP.Sections", 1, true), "never the old per-profession sections")
end)

return T.done()

