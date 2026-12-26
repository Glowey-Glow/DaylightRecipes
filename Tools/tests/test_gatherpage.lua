-- The gathering pages: Gathering.lua's zone choice for raising a skill (G.LevelZones: the spawns that
-- still give points by color, the guides' bands, your leveling path, the other faction's home, a zone
-- over your level; Fishing by how sure a catch is), a zone's list (G.ZoneList), the zone you're in
-- (G.Here), on a small world made for the rules and on the real data (DaylightRecipes_Data and
-- GatherLanes.lua); and GatherPage.lua's sections drawn on a doc that keeps what was drawn: Leveling,
-- In This Zone with Materials for the Queue, Plan Another Zone, and their waypoints.
-- luacheck: globals ADDON_ROOT C_Map UiMapPoint C_SuperTrack UnitLevel GetProfessions GetProfessionInfo C_Item TomTom wipe
-- (The game's wipe: Where.lua's nearest-NPC look for a rank's trainers, Herbalism's and Skinning's too.)
wipe = rawget(_G, "wipe") or function(t) for k in pairs(t) do t[k] = nil end return t end
-- luacheck: read globals T Fire EVENTS
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
local function Fresh(data, faction)
	local ns = { ok = true }
	for k, v in pairs(data or {}) do ns[k] = v end
	ns.Faction = function() return faction or "A" end
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	return ns, ns.Gathering
end
local function P(x, y, n)   -- one point, as the data writes it (base 92)
	local function d(v) local b = v + 33 if b >= 34 then b = b + 1 end if b >= 92 then b = b + 1 end return string.char(b) end
	local X, Y = math.floor(x * 8463), math.floor(y * 8463)
	return d(math.floor(X / 92)) .. d(X % 92) .. d(math.floor(Y / 92)) .. d(Y % 92) .. d(n or 1)
end

-- ---- a small world -----------------------------------------------------------------------------------
-- Zones of 2 km² each. Herb node 10 (skill 1, item 1), node 11 (skill 100, item 2), a fishing pool 12
-- (item 5); creature 20 (levels 11-12: Skinning 20, item 3). Zone 100 (the Alliance's ground): 30 of
-- node 10 and 24 of creature 20, a guide's pick for Herbalism 1-70 and on the Alliance path at 1-13.
-- Zone 200 (the Horde's ground): 36 of node 10. Zone 300 (contested): 40 of node 11, levels 40-50.
-- Zone 600 (contested): 12 of node 10, too few to be worth the trip. Zone 400: open water, fishing
-- level 50; zone 500: fishing level -70.
local WORLD = {
	GatherLoot = { g1 = { 1, 100, 1 }, g2 = { 2, 100, 1 }, s20 = { 3, 90, 1, 4, 10, 1 }, f1 = { 5, 70, 1, 6, 30, 1 },
		f2 = { 7, 100, 1 } },
	GatherNodes = { [10] = { 1, "g1", 182, "Testbloom" }, [11] = { 100, "g2", 182, "Highweed" },
		[12] = { false, "f1", 356, "Test School" } },
	GatherMobs = { [20] = { 11, 12, 393, "s20" } },
	GatherZones = {
		[100] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, nodes = { [10] = { 30, P(0.2, 0.2) .. P(0.21, 0.2) } },
			mobs = { [20] = { 24, P(0.6, 0.6, 24) } } },
		[200] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, nodes = { [10] = { 36, P(0.5, 0.5) } } },
		[300] = { map = 0, w = 2000, h = 1000, lo = 40, hi = 50, nodes = { [11] = { 40, P(0.5, 0.5) } } },
		[600] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, nodes = { [10] = { 12, P(0.5, 0.5) } } },
		[400] = { map = 0, w = 2000, h = 1000, lo = 30, hi = 40, fish = { 50, "f1" }, nodes = { [12] = { 4, P(0.3, 0.3) } } },
		[500] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, fish = { -70, "f2" } },
		[100900] = { map = 900, w = 2000, h = 1000, lo = 1, hi = 10, inst = 900, nodes = { [10] = { 90, P(0.5, 0.5) } } },
	},
	GatherTerritory = { [100] = "A", [200] = "H" },
	GatherLanes = { A = { { 1, 13, { 100 } } }, H = { { 1, 13, { 200 } } } },
	GatherBands = { [182] = { A = { { 1, 70, { 100 } } }, H = { { 1, 70, { 200 } } } } },
}
local you = function(level, faction) return { level = level, faction = faction or "A" } end

T.case("where to raise a skill: never the other side's ground, a guide's pick, your path, enough spawns", function()
	local _, G = Fresh(WORLD)
	T.eq(G.Territory(100, "A"), "own", "zone 100: the Alliance's ground")
	T.eq(G.Territory(200, "A"), "enemy", "zone 200: the Horde's, for the Alliance")
	T.eq(G.Territory(300, "A"), "contested", "zone 300: contested")
	T.eq(G.Territory(1433, "H"), "theirs", "Redridge: contested ground the Alliance levels on")
	local list = G.LevelZones(182, 1, you(5))
	T.eq(#list, 1, "Herbalism 1 for the Alliance: zone 100 only (200 is the Horde's, 600 has too few, the instance never counts)")
	T.eq(list[1].zone, 100, "zone 100")
	T.eq(list[1].band, true, "a guide's pick")
	T.eq(list[1].lane, true, "on your path")
	T.eq(list[1].ground, "own", "your own ground")
	T.eq(list[1].best.item, 1, "Testbloom's herb gives the points there")
	T.eq(list[1].best.difficulty, 1, "orange at 1")
	local horde = G.LevelZones(182, 1, you(5, "H"))
	T.eq(horde[1].zone, 200, "Horde: zone 200 first")
	for _, z in ipairs(horde) do T.ok(z.zone ~= 100, "and never the Alliance's zone 100") end
	-- The colors' shares: orange 1, yellow 0.75, green only 0.1 (and a green-only zone a tenth again).
	local o = G.GuideZones(182, 1, { side = "A" })
	local y = G.GuideZones(182, 30, { side = "A" })
	local g = G.GuideZones(182, 60, { side = "A" })
	T.ok(math.abs(y[1].score / o[1].score - 0.75) < 1e-6, "yellow counts three quarters of orange")
	T.ok(math.abs(g[1].score / o[1].score - 0.1 * 0.1) < 1e-6, "green: a tenth, and a green-only zone a tenth of that")
	T.eq(g[1].greenOnly, true, "marked green only")
	T.eq(#G.GuideZones(182, 101, { side = "A" }), 1, "Herbalism 101: skill 1's herb is gray; only zone 300")
	T.eq(G.GathersTo(1, 25, { { req = 1 } }), 24, "orange: a point a find")
	T.eq(G.GathersTo(26, 30, { { req = 1 } }), 5, "yellow: four points take about five finds")
	T.eq(G.GathersTo(101, 105, { { req = 1 } }), nil, "gray: no count")
end)

T.case("creatures: Skinning by their highest level", function()
	local _, G = Fresh(WORLD)
	local list = G.LevelZones(393, 20, you(10))
	T.eq(#list, 1, "Skinning 20: zone 100's level 11-12 creatures")
	T.eq(list[1].best.item, 3, "their leather, the most they give")
	T.eq(list[1].best.need, 20, "Skinning 20 (level 12)")
end)

T.case("Fishing: water where every bite lands, and catches to the next rank", function()
	local _, G = Fresh(WORLD)
	local list = G.LevelZones(356, 1, you(5))
	T.eq(#list, 1, "Fishing 1: zone 500 only (zone 400 lands nothing yet)")
	T.eq(list[1].zone, 500, "zone 500")
	T.ok(math.abs(list[1].rate - 0.76) < 1e-6, "76% of casts at 1 in a -70 zone")
	list = G.LevelZones(356, 150, you(35))
	T.eq(list[1].zone, 400, "Fishing 150 at level 35: zone 400 (every bite lands, the higher water first)")
	T.eq(G.CatchRate(145, 50), 1, "every bite from the zone's level + 95")
	T.eq(G.CatchesTo(1, 75), 74, "a point a catch below 75")
	T.eq(G.CatchesTo(75, 76), 1, "at 75: 25 / 25")
	T.eq(G.CatchesTo(100, 101), 2, "at 100: 25 / 50, two catches")
	local ladder = G.Stretches(356, 1, you(5))
	T.eq(#ladder, 4, "Fishing: four stretches, by rank")
	T.eq(ladder[1].gathers, 74, "the first: 74 catches")
end)

T.case("a zone's list: a row a material, by profession then skill, in your skill's color", function()
	local _, G = Fresh(WORLD)
	local list = G.ZoneList(100, { [182] = 30, [393] = 15 })
	T.eq(#list, 2, "the herb and the leather")
	T.eq(list[1].line, 182, "Herbalism first")
	T.eq(list[1].item, 1, "its herb")
	T.eq(list[1].spawns, 30, "30 spawns")
	T.eq(list[1].difficulty, 2, "yellow at 30")
	T.eq(list[2].line, 393, "then Skinning")
	T.eq(list[2].kind, "mob", "from creatures")
	T.eq(list[2].need, 20, "Skinning 20")
	T.eq(list[2].difficulty, 0, "red at 15: not yet")
	T.eq(#G.ZoneList(100, { [186] = 50 }), 0, "a miner: nothing here")
	local fish = G.ZoneList(400, { [356] = 10 })
	T.eq(#fish, 2, "a pool and open water")
	local kinds = {}
	for _, r in ipairs(fish) do kinds[r.kind] = r end
	T.eq(kinds.water.base, 50, "open water: its fishing level")
	T.eq(kinds.node.spawns, 4, "four pools")
	local gives = G.ZoneItems(100)
	T.ok(gives[1] and gives[3] and gives[4], "every material the zone gives, whoever takes it")
	T.eq(gives[3].line, 393, "the leather: Skinning")
	local zones = G.Zones()
	T.eq(#zones, 6, "every zone but the instance, for the picker")
	T.eq(zones[#zones], 300, "by their levels: the level 40 zone last")
end)

T.case("the zone you're in: the map the game puts you on, or the zone around it", function()
	local ns, G = Fresh(WORLD)
	local parent = { [7001] = 100 }
	C_Map = { GetBestMapForUnit = function() return 7001 end,
		GetMapInfo = function(id) return { name = "M" .. id, parentMapID = parent[id] } end }
	T.eq(G.Here(), 100, "a cave's map: its zone")
	C_Map.GetBestMapForUnit = function() return 200 end
	T.eq(G.Here(), 100, "kept until the game says you went into another zone")
	-- (The game's ZONE_CHANGED_NEW_AREA: G.Moved, and the page drawn again.)
	local fired = 0
	G.OnZone = function() fired = fired + 1 end
	G.Moved()
	T.eq(fired, 1, "a page showing it is told")
	T.eq(G.Here(), 200, "read again: the new zone")
	C_Map.GetBestMapForUnit = function() return 100900 end
	G.Moved()
	T.eq(G.Here(), nil, "an instance: no zone to gather in")
	T.ok(ns.Gathering == G, "the same reader")
	C_Map = nil
end)

T.case("one zone source: In This Zone and Sold in This Zone follow Zone.lua's one event frame", function()
	local function Listeners()
		local n = 0
		for _ in pairs(EVENTS.ZONE_CHANGED_NEW_AREA or {}) do n = n + 1 end
		return n
	end
	local before = Listeners()
	local ns, G = Fresh(WORLD)
	T.eq(Listeners(), before + 1, "Zone.lua's frame, and none of Gathering.lua's")
	local Stub
	Stub = setmetatable({}, { __index = function() return Stub end, __call = function() return Stub end })
	ns.Get = function() return false end
	setmetatable(ns, { __index = function() return Stub end })
	load("Where.lua", ns)
	T.eq(Listeners(), before + 1, "nor one of Where.lua's")
	local Where = ns.Where
	local map = 7001
	-- (7001: a cave's own map inside zone 100.)
	C_Map = { GetBestMapForUnit = function() return map end,
		GetMapInfo = function(id) return { name = "M" .. id, mapType = id == 7001 and 5 or 3, parentMapID = id == 7001 and 100 or 1 } end }
	T.eq(G.Here(), 100, "the gathering pages: the cave's zone")
	T.eq(Where.HereZone(), 100, "Sold in This Zone: the same zone")
	map = 200
	T.eq(G.Here(), 100, "kept until the game says you moved")
	T.eq(Where.HereZone(), 100, "kept there too")
	local drawn = 0
	G.OnZone = function() drawn = drawn + 1 end
	for frame in pairs(EVENTS.ZONE_CHANGED_NEW_AREA) do
		if frame.scripts and frame.scripts.OnEvent == ns.Zone.Moved then frame.scripts.OnEvent(frame, "ZONE_CHANGED_NEW_AREA") end
	end
	T.eq(drawn, 1, "the gathering page is told once")
	T.eq(G.Here(), 200, "both read the new zone")
	T.eq(Where.HereZone(), 200, "Sold in This Zone too")
	C_Map = nil
end)

-- ---- the real data -----------------------------------------------------------------------------------
T.case("on the real data: starting zones first, the guides' picks for their bands, your faction's", function()
	local data = {}
	load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", data)
	data.ok = true
	load("GatherLanes.lua", data)
	data.ok = nil
	local _, G = Fresh(data)
	local function top(line, rank, level, side, n)
		local set = {}
		for i, z in ipairs(G.LevelZones(line, rank, you(level, side), n or 3)) do set[z.zone] = i end
		return set
	end
	local a = top(182, 1, 5, "A")
	T.ok(a[1429] or a[1426] or a[1438], "Alliance Herbalism 1: Elwynn, Dun Morogh or Teldrassil")
	T.ok(not a[1411] and not a[1412] and not a[1420], "never the Horde's starting zones")
	local h = top(182, 1, 5, "H")
	T.ok(h[1411] or h[1412] or h[1420], "Horde Herbalism 1: Durotar, Mulgore or Tirisfal")
	T.ok(top(186, 160, 35, "A")[1417] == 1, "Mining 160 at level 35: Arathi Highlands first")
	T.ok(top(393, 50, 10, "H")[1411] == 1, "Horde Skinning 50 at level 10: Durotar first")
	local fish = G.LevelZones(356, 1, you(5, "A"))
	T.ok(fish[1] and fish[1].rate and fish[1].rate >= 0.5, "Fishing 1: a zone that catches")
	for _, z in ipairs(fish) do T.ok(G.Territory(z.zone, "A") ~= "enemy", "never the Horde's ground: " .. z.zone) end
	-- The stretches from 1 to 300, each with its zone and its count of finds.
	local ladder = G.Stretches(182, 1, you(5, "A"))
	T.ok(#ladder >= 3 and #ladder <= 12, "Herbalism: a few stretches (" .. #ladder .. ")")
	T.eq(ladder[1].from, 1, "from 1")
	T.eq(ladder[#ladder].to, 300, "to 300")
	for i, b in ipairs(ladder) do
		T.ok(#b.zones >= 1, ("stretch %d-%d has a zone"):format(b.from, b.to))
		if i > 1 then T.eq(b.from, ladder[i - 1].to, "each starts where the last ended") end
		T.ok(b.gathers == nil or b.gathers >= b.to - b.from, "a count of finds, at least a point each")
		for _, z in ipairs(b.zones) do T.ok(G.Territory(z.zone, "A") ~= "enemy", "never the Horde's ground: " .. z.zone) end
	end
	T.eq(#G.Stretches(356, 1, you(30, "A")), 4, "Fishing: four stretches, by rank")
end)

-- ---- the page -----------------------------------------------------------------------------------------
T.case("the page: Leveling, In This Zone with Materials for the Queue, Plan Another Zone, and their waypoints", function()
	local Any
	Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
	local ns = Fresh(WORLD)
	ns.Get = function() return nil end
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Plural = function(n, one, many) return n == 1 and one or many end
	ns.state = {}
	ns.Tips = { LineName = function(line) return ({ [182] = "Herbalism", [393] = "Skinning", [356] = "Fishing" })[line] end }
	ns.ItemNameOf = function(id) return "Item " .. id end
	ns.API = Any
	ns.me = { On = function() end }
	local names = { [100] = "Littlewood", [200] = "Hordeshire", [300] = "Highrock", [400] = "Bigpond", [500] = "Shallows" }
	C_Map = { GetMapInfo = function(id) return names[id] and { name = names[id] } or nil end,
		GetBestMapForUnit = function() return 100 end,
		CanSetUserWaypointOnMap = function() return true end,
		SetUserWaypoint = function(p) C_Map.pin = p end }
	UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end }
	ns.Doc = setmetatable({ SkillAt = function(s, l) return (type(l) == "number" and l > 1) and ("Skill %d (Minimum Level %d)"):format(s, l) or ("Skill %d"):format(s) end, Color = function() return 1, 1, 1 end, Hex = function() return "" end,
		ItemName = function(id) return "Item " .. id, "icon" end,
		ItemTip = function() return function() end end, SpellTip = function() return function() end end,
		Pct = function(v) return tostring(v) end }, { __index = function() return Any end })
	ns.Calc = { ItemInfo = function(id) return "Item " .. id end }
	-- Your queue needs 6 of item 1, 4 of item 3 and 2 of item 9 (no zone gives it); you hold 2 of item 1.
	ns.Queue = { Needs = function() return { [1] = 6, [9] = 2, [3] = 4 } end }
	ns.Store = { Char = function() return {} end,
		Count = function(id) return { mine = id == 1 and 2 or 0 } end }
	ns.PolestarNames = { quest = {} }
	ns.ProfLost = {}
	local printed = {}
	ns.Print = function(s) printed[#printed + 1] = s end
	setmetatable(ns, { __index = function() return Any end })
	-- (The real Ranks.lua: rank names, and Fishing's book and quest ranks GatherPage reads.)
	rawset(ns, "ok", true)
	load("Ranks.lua", ns)
	load("GatherTips.lua", ns)
	load("Where.lua", ns)
	load("Pages.lua", ns)
	load("GatherLoop.lua", ns)
	load("GatherPage.lua", ns)
	local GP = ns.GatherPage
	-- (state: a doc's memory kept from one drawing to the next, as the window's doc keeps it.)
	local function NewDoc(state)
		local d = { rows = {}, lines = {}, state = state or {}, waiting = {}, pickers = {}, folds = {} }
		function d:Heading(t) self.lines[#self.lines + 1] = t end
		-- (Doc.lua's D:Fold, as it decides: open from state.fold[key], else o.open; the title row says
		-- Hide, or folded its count, else Show; a press flips it.)
		function d:Fold(o)
			local st = self.state
			st.fold = st.fold or {}
			local open = st.fold[o.key]
			if open == nil then open = o.open == true end
			local count = o.count
			if not open and type(count) == "function" then count = count() end
			local right = open and "Hide" or ((type(count) == "string" and count ~= "") and count or "Show")
			self.lines[#self.lines + 1] = o.title
			self.folds[o.key] = { title = o.title, open = open, right = right }
			self.rows[#self.rows + 1] = { left = o.title, right = right, fold = o.key, tip = o.tip,
				onClick = function() st.fold[o.key] = not open end }
			return open
		end
		function d:Line(t) self.lines[#self.lines + 1] = t end
		function d:Row(o)
			self.rows[#self.rows + 1] = o
			local row = { left = { SetTextColor = function(_, r, g, b) o.color = { r, g, b } end } }
			return row
		end
		function d:Pickers(list) for _, p in ipairs(list) do self.pickers[#self.pickers + 1] = p end end
		d.buttons = {}
		function d:Buttons(list) for _, b in ipairs(list) do self.buttons[#self.buttons + 1] = b end end
		function d.Gap() end
		function d.Bar() end
		return d
	end
	local function has(list, text)
		for _, v in ipairs(list) do if v == text then return true end end
		return false
	end
	local function row(d, left)
		for _, r in ipairs(d.rows) do if r.left == left then return r end end
	end
	-- Herbalism 30 of 75, level 5 (the page's own skill, the entry's).
	UnitLevel = function() return 5 end
	GetProfessions = function() return 1 end
	GetProfessionInfo = function() return "Herbalism", nil, 30, 75, 0, 0, 182 end
	local p = { game = 182, line = 182, name = "Herbalism", skill = 30, max = 75 }
	-- (Every folding section open: what each draws. Folded by default: the case below.)
	local function AllOpen() return { fold = { here = true, plan = true, guide = true, routes = true, camp = true,
		["gather/182"] = true, ["gather/182/here"] = true, ["gather/182/plan"] = true, ["gather/182/routes"] = true,
		["gather/other"] = true, ["gather/other/here"] = true, ["gather/other/plan"] = true, ["gather/other/routes"] = true } } end
	local d = NewDoc(AllOpen())
	GP.Sections(d, p)
	T.ok(has(d.lines, "Leveling"), "a Leveling section")
	-- (No level: Herbalism's ranks ask none, EG Link's recorded windows; before 2026-12-14 it said 10.)
	T.ok(has(d.lines, "Journeyman · Skill 75 · Trainer"), "its next train stop, in one line")
	T.ok(not has(d.lines, "Where to gather now, at skill 30:"), "no label line over the zones (the card says the skill)")
	local lw = row(d, "Littlewood")
	T.ok(lw ~= nil, "Littlewood, the guide's pick on your path")
	T.eq(lw.sub, "Item 1", "what gives the points there, only (no skill, no leveling path: said on hover)")
	local lwTip = {}
	lw.tip({ SetText = function() end, AddLine = function(_, t) lwTip[#lwTip + 1] = t end })
	T.eq(lwTip[1], "Item 1 · Herbalism 1 · On the Leveling Path", "the skill it asks and why, in its tooltip")
	lw.onClick()
	T.ok(C_Map.pin and C_Map.pin.m == 100 and math.abs(C_Map.pin.x - 0.205) < 0.02, "a waypoint on Item 1's busiest spot there")
	T.ok(has(d.lines, "In This Zone"), "In This Zone")
	T.ok(has(d.lines, "Littlewood"), "naming the zone you're in")
	local herb = row(d, "Item 1")
	T.ok(herb ~= nil, "the herb here")
	T.eq(herb.sub, "Herbalism 1 · 30 Spawns", "its skill and spawns")
	T.ok(herb.color ~= nil, "in the game's gathering color")
	-- 5.2.0 Farm Loop: the zone's herb, a press picks it (the map loop walks only its nodes).
	T.ok(has(d.lines, "Farm Loop"), "a Farm Loop list")
	local farm
	for _, r in ipairs(d.rows) do if r.left == "Item 1" and r.right == "Pick" then farm = r end end
	T.ok(farm and farm.onClick, "the herb, Pick")
	farm.onClick()
	T.eq(ns.GatherLoop.Farm()[1], true, "picked")
	local dFarm = NewDoc(AllOpen())
	GP.Sections(dFarm, p)
	local picked
	for _, r in ipairs(dFarm.rows) do if r.left == "Item 1" and r.right == "Picked" then picked = r end end
	T.ok(picked, "shown as Picked")
	T.ok(dFarm.buttons[1] and dFarm.buttons[1].text == "Clear Picks", "Clear Picks")
	dFarm.buttons[1].onClick()
	T.eq(next(ns.GatherLoop.Farm()), nil, "cleared")
	local skinRow
	for _, r in ipairs(d.rows) do if r.left == "Item 3" and r.right == nil then skinRow = r end end
	T.eq(skinRow, nil, "the Herbalism page: the leather is no row of its own (another profession's)")
	-- Materials for the Queue: the herb (6 queued, 2 held), the leather; nothing for item 9.
	T.ok(has(d.lines, "Materials for the Queue"), "Materials for the Queue")
	local guided = {}
	for _, r in ipairs(d.rows) do if type(r.right) == "string" and r.right:find("^Need %d+ More$") then guided[#guided + 1] = r end end
	T.eq(#guided, 2, "two of what your queue needs are here")
	T.eq(GP.Needs()[1], 4, "6 queued less the 2 you hold")
	T.eq(GP.Needs()[9], 2, "the rest is still needed")
	-- The Leveling Guide: the guides' bands (here one, 1-70: you're in it), its zones, the train stop in it.
	T.ok(has(d.lines, "Leveling Guide"), "a Leveling Guide")
	local first
	for _, l in ipairs(d.lines) do if l:find("^Skill 30 to %d+ · Now · About %d+ Finds$") then first = l end end
	T.ok(first ~= nil, "the stretch you're in, marked, with its count of finds")
	T.ok(has(d.lines, "Skill 50: train Journeyman."), "the train stop that falls in it")
	local stops = GP.Stops(356)
	T.eq(#stops, 3, "Fishing: three stops")
	T.eq(stops[1].at, 50, "Journeyman from a trainer at 50")
	T.eq(stops[2].at, 125, "Expert: the book, at 125")
	T.ok(stops[2].text:find("^Skill 125[^:]*: buy and read") ~= nil, "said as a book")
	T.eq(stops[3].at, 225, "Artisan: the quest, at 225")
	T.eq(GP.Stops(186)[1].text, "Skill 50: train Journeyman.", "Mining asks no level (Ranks.lua)")
	-- Plan Another Zone.
	T.ok(has(d.lines, "Plan Another Zone"), "Plan Another Zone")
	T.eq(#d.pickers, 1, "a zone picker")
	local pick = d.pickers[1]
	T.eq(pick.current, "", "nothing picked yet")
	T.eq(pick.keys[1], "", "its first choice: none")
	T.eq(#pick.keys, 6, "and every zone with a name")
	T.eq(pick.values["300"], "Highrock (40 to 50)", "each with its levels")
	pick.onPick("300")
	T.eq(GP.Planned(), 300, "picked")
	local d2 = NewDoc(AllOpen())
	GP.Sections(d2, p)
	T.eq(d2.pickers[1].current, "300", "shown as the choice")
	local high = row(d2, "Item 2")
	T.ok(high ~= nil, "Highrock's herb")
	T.eq(high.sub, "Needs Herbalism 100 · 40 Spawns", "red: it asks more than your skill")
	-- A zone with nothing for you.
	pick.onPick("500")
	local d3 = NewDoc(AllOpen())
	GP.Sections(d3, p)
	T.ok(has(d3.lines, "Nothing here for your gathering professions."), "said, for a zone with nothing for you")
	GP.Plan(nil)
	-- Pin to Minimap: a right-click (a controller's Y) is the game's own pin, tracked, even with
	-- Waypoints with TomTom on; a click stays TomTom's.
	local tomtomPins = 0
	TomTom = { AddWaypoint = function() tomtomPins = tomtomPins + 1 end }
	C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) C_SuperTrack.tracked = v end }
	local getWas = ns.Get
	ns.Get = function(k) return k == "tomtom" end
	C_Map.pin = nil
	lw.onClick("LeftButton")
	T.eq(tomtomPins, 1, "a click: TomTom's waypoint, with Waypoints with TomTom on")
	T.eq(C_Map.pin, nil, "not the game's pin")
	T.eq(lw.rightClick, true, "the row hears a right-click")
	lw.onClick("RightButton")
	T.ok(C_Map.pin and C_Map.pin.m == 100, "a right-click: the game's own pin, on the busiest spot")
	T.eq(C_SuperTrack.tracked, true, "tracked, so the minimap and the navigation marker show it")
	T.eq(tomtomPins, 1, "and no TomTom waypoint")
	T.ok(herb.rightClick == true, "a material's row pins too")
	-- Its tooltip names the right-click only while a left click goes to TomTom (else both set the
	-- game's own pin).
	local function Hints(r)
		local lines = {}
		local tip = { SetText = function() end, AddLine = function(_, t) lines[#lines + 1] = t end, AddDoubleLine = function() end }
		if type(r.tip) == "function" then r.tip(tip) end
		for _, t in ipairs(lines) do if t == "Right-click: Pin to Minimap" then return true end end
		return false
	end
	T.eq(Hints(lw), true, "with TomTom: the right-click's hint")
	ns.Get = function() return false end
	T.eq(Hints(lw), false, "Waypoints with TomTom off: no hint (a click is the game's pin already)")
	ns.Get = function(k) return k == "tomtom" end
	-- Clear Pin, under the zones while the game holds a pin.
	C_Map.HasUserWaypoint = function() return C_Map.pin ~= nil end
	C_Map.ClearUserWaypoint = function() C_Map.pin = nil end
	local dp = NewDoc()
	dp.buttons = {}
	function dp:Buttons(list) for _, b in ipairs(list) do self.buttons[#self.buttons + 1] = b end end
	GP.Leveling(dp, p)
	T.eq(dp.buttons[1] and dp.buttons[1].text, "Clear Pin", "Clear Pin under the zones")
	dp.buttons[1].onClick()
	T.eq(C_Map.pin, nil, "cleared")
	T.eq(C_SuperTrack.tracked, false, "and no longer tracked")
	local dq = NewDoc()
	dq.buttons = {}
	function dq:Buttons(list) for _, b in ipairs(list) do self.buttons[#self.buttons + 1] = b end end
	GP.Leveling(dq, p)
	T.eq(#dq.buttons, 0, "no pin: no Clear Pin")
	-- The pin set or cleared anywhere else (the world map): the pages are drawn again, so Clear Pin
	-- comes and goes with it.
	local drawn = 0
	local changedWas, shownWas = rawget(ns, "Changed"), rawget(ns, "Shown")
	ns.Changed, ns.Shown = function() drawn = drawn + 1 end, function() return true end
	Fire("USER_WAYPOINT_UPDATED")
	T.eq(drawn, 1, "USER_WAYPOINT_UPDATED: drawn again")
	ns.Shown = function() return false end
	Fire("USER_WAYPOINT_UPDATED")
	T.eq(drawn, 1, "nothing of ours on show: nothing drawn")
	ns.Changed, ns.Shown = changedWas, shownWas
	-- Route Needs: Tailoring and First Aid both need item 1 (one row, both counts), item 9 can't be
	-- gathered (no row), item 3 is had already (no row); only the cached routes are read.
	local askedCached
	ns.Route = { Needs = function(cachedOnly)
		askedCached = cachedOnly
		return { [1] = { need = 40, have = 6, lines = { [197] = 20, [129] = 20 } }, [9] = { need = 3, have = 0, lines = { [197] = 3 } },
			[3] = { need = 2, have = 2, lines = { [165] = 2 } } }
	end }
	ns.Tips.LineName = function(line) return ({ [182] = "Herbalism", [197] = "Tailoring", [129] = "First Aid", [165] = "Leatherworking" })[line] end
	local dr = NewDoc(AllOpen())
	GP.RouteNeeds(dr)
	T.eq(askedCached, true, "the cached routes only: the page never starts a solve")
	T.ok(has(dr.lines, "Route Needs"), "a Route Needs heading")
	T.eq(dr.rows[1].fold, "routes", "a heading that folds")
	table.remove(dr.rows, 1)
	T.eq(#dr.rows, 1, "one row: item 1 (item 9 has no gathering source, item 3 is had)")
	T.eq(dr.rows[1].left, "Item 1", "item 1")
	T.eq(dr.rows[1].right, "6 / 40", "have / need on the right")
	T.eq(dr.rows[1].sub, "First Aid 20 · Tailoring 20", "both routes, with their counts")
	C_Map.pin = nil
	ns.Get = function() return false end
	dr.rows[1].onClick("LeftButton")
	T.ok(C_Map.pin and C_Map.pin.m == 100, "a click: a waypoint where item 1 is farmed")
	-- Double suggestions: on the Gathering page, an item the routes need (Route Needs) is not
	-- listed again under In This Zone's Materials for the Queue (a queued route step needs what the
	-- route does); a queued item no route needs still is.
	local winWas = rawget(ns, "Win")
	ns.Win = { MyProfessions = function() return { p } end }
	local dpp = NewDoc(AllOpen())
	dpp.buttons = {}
	function dpp:Buttons(list) for _, b in ipairs(list) do self.buttons[#self.buttons + 1] = b end end
	-- 5.2.0: the route patterns a vendor here sells (RouteExtras.PatternsIn), a row a vendor.
	rawset(ns.Doc, "RecipeName", function(id) return "Spell " .. id end)
	local hereWas, wentTo = ns.Where.HereZone, nil
	ns.Where.HereZone = function() return 100 end
	local goWas = ns.Where.Go
	ns.Where.Go = function(name) wentTo = name return true end
	rawset(ns, "RouteExtras", { PatternsIn = function(zone)
		return zone == 100 and { { npc = 5, name = "Npc5", place = { mapID = 100, x = 1, y = 1 }, spells = { 7, 8 } } } or {}
	end })
	GP.PartPage(dpp)
	T.ok(has(dpp.lines, "Route Patterns Here"), "Route Patterns Here")
	local vendorRow
	for _, r in ipairs(dpp.rows) do if r.left == "Npc5" then vendorRow = r end end
	T.ok(vendorRow and vendorRow.right == "2" and vendorRow.onClick, "the vendor, how many patterns")
	vendorRow.onClick()
	T.eq(wentTo, "Npc5", "a press: a waypoint on the vendor")
	ns.Where.HereZone, ns.Where.Go = hereWas, goWas
	rawset(ns, "RouteExtras", nil)
	local item1 = {}
	for _, r in ipairs(dpp.rows) do
		if r.left == "Item 1" and r.right and r.right ~= "Pick" and r.right ~= "Picked" then item1[#item1 + 1] = r.right end
	end
	T.eq(#item1, 1, "item 1: one row with a count on the Gathering page (its Farm Loop pick is no count)")
	T.eq(item1[1], "6 / 40", "the Route Needs row")
	local leather
	for _, r in ipairs(dpp.rows) do if r.left == "Item 3" and r.right == "Need 4 More" then leather = r end end
	T.ok(leather ~= nil, "item 3, which no route still needs: under Materials for the Queue")
	ns.Win = winWas
	ns.Route = { Needs = function() return {} end }
	local de = NewDoc()
	GP.RouteNeeds(de)
	T.eq(#de.lines + #de.rows, 0, "no route needs: no section")
	ns.Route = nil
	ns.Get, TomTom, C_SuperTrack = getWas, nil, nil
	UnitLevel, GetProfessions, GetProfessionInfo, C_Map, UiMapPoint = nil, nil, nil, nil, nil
end)

-- The profession page as drawn (GP.Sections, Herbalism 30 of 75) on a doc that records lines, rows
-- and folding headings, its state kept between drawings: { Draw(), Fold(d, title) }.
local function CompactWorld()
	local Any
	Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
	local ns = Fresh(WORLD)
	ns.Get = function() return nil end
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Plural = function(n, one, many) return n == 1 and one or many end
	ns.Tips = { LineName = function(line) return ({ [182] = "Herbalism", [393] = "Skinning", [356] = "Fishing" })[line] end }
	ns.ItemNameOf = function(id) return "Item " .. id end
	ns.Calc = { ItemInfo = function(id) return "Item " .. id end }
	ns.Doc = setmetatable({ SkillAt = function(s, l) return (type(l) == "number" and l > 1) and ("Skill %d (Minimum Level %d)"):format(s, l) or ("Skill %d"):format(s) end, Color = function() return 1, 1, 1 end, ItemName = function(id) return "Item " .. id, "icon" end },
		{ __index = function() return Any end })
	ns.Queue = { Needs = function() return {} end }
	ns.Store = { Char = function() return {} end, Count = function() return { mine = 0 } end }
	ns.PolestarNames = { quest = {} }
	ns.ProfLost = {}
	ns.API, ns.me = Any, { On = function() end }
	local names = { [100] = "Littlewood", [200] = "Hordeshire", [300] = "Highrock", [400] = "Bigpond", [500] = "Shallows" }
	C_Map = { GetMapInfo = function(id) return names[id] and { name = names[id] } or nil end,
		GetBestMapForUnit = function() return 100 end }
	setmetatable(ns, { __index = function() return Any end })
	rawset(ns, "ok", true)
	load("Ranks.lua", ns)
	load("GatherTips.lua", ns)
	load("Where.lua", ns)
	load("Pages.lua", ns)
	load("GatherLoop.lua", ns)
	load("GatherPage.lua", ns)
	local GP = ns.GatherPage
	UnitLevel = function() return 5 end
	-- A doc that records lines, rows and folding headings, with its state kept between drawings.
	local state = {}
	local function Draw()
		local d = { lines = {}, rows = {}, folds = {}, pickers = {}, state = state }
		function d:Heading(t) self.lines[#self.lines + 1] = t end
		function d:Line(t) self.lines[#self.lines + 1] = t end
		function d:Row(o)
			self.rows[#self.rows + 1] = o
			return { left = { SetTextColor = function() end } }
		end
		function d:Pickers(list) for _, x in ipairs(list) do self.pickers[#self.pickers + 1] = x end end
		function d.Buttons() end
		function d.Gap() end
		function d:Fold(o)
			self.state.fold = self.state.fold or {}
			local open = self.state.fold[o.key]
			if open == nil then open = o.open == true end
			local count = o.count
			if not open and type(count) == "function" then count = count() end
			self.folds[#self.folds + 1] = { key = o.key, title = o.title, open = open, count = count,
				press = function() self.state.fold[o.key] = not open end }
			return open
		end
		GP.Sections(d, { game = 182, line = 182, name = "Herbalism", skill = 30, max = 75 })
		return d
	end
	local function Fold(d, title)
		for _, f in ipairs(d.folds) do if f.title == title then return f end end
	end
	return Draw, Fold
end
local function Has(list, text)
	for _, v in ipairs(list) do if v == text then return true end end
	return false
end

T.case("the profession page is compact: zone rows don't repeat the profession's skill or the leveling path", function()
	local Draw = CompactWorld()
	local d = Draw()
	-- Zone rows: the material only; nothing every row would repeat.
	local zones = 0
	for _, r in ipairs(d.rows) do
		if r.right and tostring(r.right):find("^Levels ") then
			zones = zones + 1
			T.ok(not tostring(r.sub or ""):find("Herbalism", 1, true), "a zone row's line names no profession skill: " .. tostring(r.sub))
			T.ok(not tostring(r.sub or ""):lower():find("leveling path", 1, true), "nor the leveling path: " .. tostring(r.sub))
		end
	end
	T.ok(zones >= 1, "zone rows drawn")
	UnitLevel, C_Map = nil, nil
end)

T.case("the profession page's lower sections fold: In This Zone open, the rest folded; a press opens one", function()
	local Draw, Fold = CompactWorld()
	local d = Draw()
	-- Folded by default: In This Zone open, Plan Another Zone and the Leveling Guide folded (with a count).
	local here, plan, guide = Fold(d, "In This Zone"), Fold(d, "Plan Another Zone"), Fold(d, "Leveling Guide")
	T.ok(here and here.open == true, "In This Zone: open")
	T.ok(plan and plan.open == false, "Plan Another Zone: folded")
	T.ok(guide and guide.open == false, "Leveling Guide: folded")
	local count = guide and tonumber(tostring(guide.count):match("^(%d+) Bands?$"))
	T.ok(count ~= nil and count >= 1, "its folded heading counts its bands: " .. tostring(guide and guide.count))
	T.eq(#d.pickers, 0, "folded: no zone picker drawn")
	for _, l in ipairs(d.lines) do T.ok(not l:find("^Skill %d+ to %d+") and not l:find(" · Now", 1, true), "folded: no band of the guide drawn: " .. l) end
	-- A press on the Leveling Guide's heading: drawn again, open.
	guide.press()
	local d2 = Draw()
	T.eq(Fold(d2, "Leveling Guide").open, true, "pressed: open")
	local band, bands = nil, 0
	for _, l in ipairs(d2.lines) do
		if l:find("^Skill %d+ to %d+ · Now") then band = l end
		if l:find("^Skill %d+ to %d+") then bands = bands + 1 end
	end
	T.ok(band ~= nil, "its bands drawn")
	T.eq(bands, count, "as many as the folded heading said")
	T.ok(Has(d2.lines, "Skill 50: train Journeyman."), "with the train stop in them")
	T.eq(Fold(d2, "Plan Another Zone").open, false, "the others stay as they were")
	UnitLevel, C_Map = nil, nil
end)

T.case("without the gathering tables: the Gathering page says why (in a fight: loading after it)", function()
	local ns, G = Fresh({})
	local state, asked = "wait", 0
	ns.NeedGather = function() asked = asked + 1 return false end
	ns.GatherState = function() return state end
	ns.GATHER_TITLE = "Glowey's Recipes: Gathering Data"
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	local Stub
	Stub = setmetatable({}, { __index = function() return Stub end, __call = function() return Stub end })
	-- (Every other name a stand-in; the gathering tables stay missing.)
	setmetatable(ns, { __index = function(_, k)
		if type(k) == "string" and k:find("^Gather") then return nil end
		return Stub
	end })
	load("GatherPage.lua", ns)
	local function Draw()
		local d = { lines = {} }
		function d:Line(t) self.lines[#self.lines + 1] = t end
		function d.Heading() error("drew a heading without the data") end
		ns.GatherPage.PartPage(d)
		return d.lines
	end
	T.eq(G.Has(), false, "G.Has: not here")
	T.ok(asked >= 1, "and it asked DataLink.lua to load them")
	T.eq(Draw()[1], "Glowey's Recipes: Gathering Data loads when the fight ends.", "in a fight: loading after it")
	state = "missing"
	T.eq(Draw()[1], "Glowey's Recipes: Gathering Data is missing or turned off.", "not installed or off: missing")
end)

-- ---- the blacklist's section (Ignore.lua), pressed as a player presses it ------------------------------
T.case("Blacklist: picked from the lists or Shift-clicked on a row, taken off with Remove; with no profession too", function()
	local Any
	Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
	local ns = Fresh(WORLD)
	local char = {}
	ns.GatherItems = { [1] = true, [2] = true, [3] = true, [5] = true }
	ns.Get = function() return false end
	ns.Changed = function() end
	ns.NameLess = function(a, b) return tostring(a) < tostring(b) end
	ns.Store = setmetatable({ Slot = function(k) char[k] = char[k] or {} return char[k] end, Char = function() return {} end },
		{ __index = function() return Any end })
	ns.Route = { Needs = function() return {} end, Forget = function() end }
	ns.Doc = setmetatable({ SkillAt = function(s, l) return (type(l) == "number" and l > 1) and ("Skill %d (Minimum Level %d)"):format(s, l) or ("Skill %d"):format(s) end, Color = function() return 1, 1, 1 end, Hex = function() return "" end,
		ItemName = function(id) return "Item " .. id, "icon" end, ItemTip = function() return function() end end },
		{ __index = function() return Any end })
	C_Map = { GetMapInfo = function(id) return { name = "Zone " .. id, mapType = 3, parentMapID = 1 } end, GetBestMapForUnit = function() return 100 end }
	UnitLevel = function() return 5 end
	GetProfessions = function() return 1 end
	GetProfessionInfo = function() return "Herbalism", nil, 30, 75, 0, 0, 182 end
	setmetatable(ns, { __index = function() return Any end })
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Plural = function(n, one, many) return n == 1 and one or many end
	ns.Calc = {}
	ns.ItemNameOf = function(id) return "Item " .. id end
	load("Ignore.lua", ns)
	for _, f in ipairs({ "Ranks.lua", "GatherTips.lua", "Where.lua", "Pages.lua", "GatherLoop.lua", "GatherPage.lua" }) do load(f, ns) end
	local GP, G, I = ns.GatherPage, ns.Gathering, ns.Ignore
	local state = {}
	local function Draw(fn, ...)
		local d = { rows = {}, pickers = {}, lines = {}, state = state, waiting = {} }
		function d:Heading(t) self.lines[#self.lines + 1] = t end
		function d:Line(t) self.lines[#self.lines + 1] = t end
		function d:Row(o) self.rows[#self.rows + 1] = o return { left = { SetTextColor = function() end } } end
		function d:Pickers(list) for _, p in ipairs(list) do self.pickers[p.label] = p end end
		function d:Fold(o)
			self.state.fold = self.state.fold or {}
			self.rows[#self.rows + 1] = { fold = o.key, left = o.title, right = o.count }
			return self.state.fold[o.key] == true
		end
		function d.Buttons() end
		function d.Gap() end
		function d.Bar() end
		fn(d, ...)
		return d
	end
	local function Row(d, left)
		for _, r in ipairs(d.rows) do if r.left == left then return r end end
	end
	local d = Draw(GP.Blacklist)
	T.eq(next(d.pickers), nil, "folded to start")
	local shown
	ns.Window = { ShowGather = function(key) shown = key end, Win = { GATHERING = "gathering" } }
	ns.Win = ns.Window.Win
	GP.OpenBlacklist()
	T.eq(shown, "gathering", "the options' button opens the Gathering page")
	d = Draw(GP.Blacklist)
	T.ok(d.pickers.Zone ~= nil and d.pickers.Material ~= nil and d.pickers["Material Type"] ~= nil, "with its lists open")
	T.eq(d.pickers.Zone.values["100"], "Zone 100", "zones by name")
	d.pickers.Zone.onPick("100")
	T.eq(I.Zones()[100], true, "picked: blacklisted")
	d.pickers.Material.onPick(d.pickers.Material.keys[2])
	local item = tonumber(d.pickers.Material.keys[2])
	T.eq(I.Items()[item], true, "a material too")
	d = Draw(GP.Blacklist)
	T.eq(d.pickers.Zone.values["100"], nil, "no longer offered")
	local row = Row(d, "Zone 100")
	T.eq(row and row.right, "Remove", "its row says Remove")
	row.onClick()
	Row(d, "Item " .. item).onClick()
	T.eq(I.Zones(), nil, "removed")
	T.eq(I.Items(), nil, "both")
	-- A Shift-click on the pages' own rows.
	local z = Draw(function(doc) GP.ZoneRow(doc, 100, 1, "", 0) end).rows[1]
	z.shift.run()
	T.eq(I.Zones() and I.Zones()[100], true, "a zone's row, Shift-clicked")
	GP.Plan(100)
	GetProfessions = function() return nil end
	d = Draw(GP.PartPage)
	T.ok(Row(d, "Blacklist") ~= nil and Row(d, "Zone 100") ~= nil, "no gathering profession: the section is there")
	I.SetZone(100, false)
	T.eq(G.Off(), nil, "empty again")
end)

return T.done()
