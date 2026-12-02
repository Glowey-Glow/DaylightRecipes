-- The gathering pages: Gathering.lua's zone choice for raising a skill (G.LevelZones: the spawns that
-- still give points by color, the guides' bands, your leveling path, the other faction's home, a zone
-- over your level; Fishing by how sure a catch is), a zone's list (G.ZoneList), the zone you're in
-- (G.Here), on a small world made for the rules and on the real data (DaylightRecipes_Data and
-- GatherLanes.lua); and GatherPage.lua's sections drawn on a doc that keeps what was drawn: Leveling,
-- In This Zone with For Your Guides, Plan Another Zone, and their waypoints.
-- luacheck: globals ADDON_ROOT C_Map UiMapPoint C_SuperTrack UnitLevel GetProfessions GetProfessionInfo C_Item TomTom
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
-- Three zones of 2 km² each. Herb node 10 (skill 1, item 1), node 11 (skill 100, item 2), a fishing
-- pool 12 (item 5); creature 20 (level 12: Skinning 20, item 3). Zone 100: 10 of node 10, a guide's
-- pick for Herbalism 1-70 and on the Alliance path at 1-13. Zone 200: 12 of node 10 and the Horde's
-- home (its lanes only). Zone 300: 20 of node 11, levels 40-50. Zone 400: open water, fishing level
-- 50; zone 500: fishing level -70.
local WORLD = {
	GatherLoot = { g1 = { 1, 100, 1 }, g2 = { 2, 100, 1 }, s20 = { 3, 90, 1, 4, 10, 1 }, f1 = { 5, 70, 1, 6, 30, 1 },
		f2 = { 7, 100, 1 } },
	GatherNodes = { [10] = { 1, "g1", 182, "Testbloom" }, [11] = { 100, "g2", 182, "Highweed" },
		[12] = { false, "f1", 356, "Test School" } },
	GatherMobs = { [20] = { 11, 12, 393, "s20" } },
	GatherZones = {
		[100] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, nodes = { [10] = { 10, P(0.2, 0.2) .. P(0.21, 0.2) } },
			mobs = { [20] = { 6, P(0.6, 0.6, 6) } } },
		[200] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, nodes = { [10] = { 12, P(0.5, 0.5) } } },
		[300] = { map = 0, w = 2000, h = 1000, lo = 40, hi = 50, nodes = { [11] = { 20, P(0.5, 0.5) } } },
		[400] = { map = 0, w = 2000, h = 1000, lo = 30, hi = 40, fish = { 50, "f1" }, nodes = { [12] = { 4, P(0.3, 0.3) } } },
		[500] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, fish = { -70, "f2" } },
		[100900] = { map = 900, w = 2000, h = 1000, lo = 1, hi = 10, inst = 900, nodes = { [10] = { 90, P(0.5, 0.5) } } },
	},
	GatherLanes = { A = { { 1, 13, { 100 } } }, H = { { 1, 13, { 200 } } } },
	GatherBands = { [182] = { A = { { 1, 70, { 100 } } }, H = { { 1, 70, { 200 } } } } },
}
local you = function(level, faction) return { level = level, faction = faction or "A" } end

T.case("where to raise a skill: the points still to get there, a guide's pick, your path, the foe's home", function()
	local _, G = Fresh(WORLD)
	local list = G.LevelZones(182, 1, you(5))
	T.eq(#list, 2, "two zones give Herbalism 1 points (zone 300's node asks 100; the instance never counts)")
	T.eq(list[1].zone, 100, "Alliance: zone 100, a guide's pick on your path, beats zone 200's twelve")
	T.eq(list[1].band, true, "a guide's pick")
	T.eq(list[1].lane, true, "on your path")
	T.eq(list[2].foe, true, "zone 200: the Horde's home")
	T.eq(list[1].best.item, 1, "Testbloom's herb gives the points there")
	T.eq(list[1].best.difficulty, 1, "orange at 1")
	-- Each boost as said: twice for a guide's pick, half again for the path, a third for the foe's home.
	T.ok(math.abs(list[1].score - 10 / 2 * 2 * 1.5) < 1e-6, "10 spawns in 2 km², twice, half again")
	T.ok(math.abs(list[2].score - 12 / 2 / 3) < 1e-6, "12 spawns in 2 km², a third")
	local horde = G.LevelZones(182, 1, you(5, "H"))
	T.eq(horde[1].zone, 200, "Horde: zone 200 first")
	-- The colors' shares: yellow at need + 25, green at + 50, gray at + 100 (nothing).
	local _, G2 = Fresh(WORLD)
	local y = G2.LevelZones(182, 30, you(5))
	T.eq(y[1].best.difficulty, 2, "Herbalism 30 on a skill 1 herb: yellow")
	T.ok(math.abs(y[1].score - 10 / 2 * 0.75 * 2 * 1.5) < 1e-6, "yellow counts three quarters")
	local gray = G2.LevelZones(182, 101, you(5))
	T.eq(#gray, 1, "Herbalism 101: only zone 300's herb (skill 1's is gray)")
	T.eq(gray[1].zone, 300, "zone 300")
	T.ok(math.abs(gray[1].score - 20 / 2 * 0.25) < 1e-6, "level 5 in a level 40 zone: a quarter")
	local green = G2.LevelZones(182, 99, you(45))
	T.eq(#green, 2, "Herbalism 99: zones 100 and 200, green; zone 300 not yet (red)")
	T.eq(green[1].best.difficulty, 3, "green")
end)

T.case("creatures: Skinning by their level, only up to a few levels over yours", function()
	local _, G = Fresh(WORLD)
	local list = G.LevelZones(393, 20, you(10))
	T.eq(#list, 1, "Skinning 20: zone 100's level 12 creatures")
	T.eq(list[1].best.item, 3, "their leather, the most they give")
	T.eq(list[1].best.need, 20, "Skinning 20")
	T.eq(#G.LevelZones(393, 20, you(5)), 0, "level 5: level 11 creatures are too far over yours")
end)

T.case("Fishing: by how sure a catch is", function()
	local _, G = Fresh(WORLD)
	local list = G.LevelZones(356, 1, you(5))
	T.eq(#list, 1, "Fishing 1: zone 500 only (zone 400 catches under half)")
	T.eq(list[1].zone, 500, "zone 500")
	T.ok(math.abs(list[1].rate - 0.76) < 1e-6, "76% of casts at 1 in a -70 zone")
	list = G.LevelZones(356, 150, you(35))
	T.eq(list[1].zone, 400, "Fishing 150 at level 35: zone 400 (sure there, and zone 500 is no better)")
	T.eq(G.CatchRate(145, 50), 1, "sure from the zone's level + 95")
end)

T.case("a zone's list: a row a material, by profession then skill, in your skill's color", function()
	local _, G = Fresh(WORLD)
	local list = G.ZoneList(100, { [182] = 30, [393] = 15 })
	T.eq(#list, 2, "the herb and the leather")
	T.eq(list[1].line, 182, "Herbalism first")
	T.eq(list[1].item, 1, "its herb")
	T.eq(list[1].spawns, 10, "10 spawns")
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
	T.eq(#zones, 5, "every zone but the instance, for the picker")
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

T.case("Gather It Yourself: what you can gather now, and bars you can smelt from it", function()
	local world = {}
	for k, v in pairs(WORLD) do world[k] = v end
	-- (Item 8, cloth, dropped in zone 100; recipe 900 smelts bar 50 from 2 of item 2, at Mining 75.)
	world.GatherZones = {}
	for k, v in pairs(WORLD.GatherZones) do world.GatherZones[k] = v end
	world.GatherZones[600] = { map = 0, w = 2000, h = 1000, lo = 1, hi = 10, cloth = { [8] = { { 5, 1, 10, 30, 0.5, P(0.5, 0.5), 7 } } } }
	-- (Item 9: fished only in open water in zone 700, fishing level 50.)
	world.GatherZones[700] = { map = 0, w = 2000, h = 1000, lo = 30, hi = 40, fish = { 50, "f9" } }
	world.GatherLoot = setmetatable({ f9 = { 9, 100, 1 } }, { __index = WORLD.GatherLoot })
	world.GatherNodes = { [10] = WORLD.GatherNodes[10], [11] = { 100, "g2", 186, "Testvein" }, [12] = WORLD.GatherNodes[12] }
	world.Recipes = { [900] = { 186, { 75, 100, 125, 150 }, { 2, 2 }, { 50, 1 }, false, 75 } }
	local _, G = Fresh(world)
	local who = function(skills, level) return { level = level or 30, skills = skills } end
	T.eq(G.Self(1, who({ [182] = 1 })), true, "a herb your Herbalism takes now")
	T.eq(G.Self(1, who({})), false, "without Herbalism: no")
	T.eq(G.Self(2, who({ [186] = 99 })), false, "an ore asking Mining 100, at 99: no")
	T.eq(G.Self(2, who({ [186] = 100 })), true, "at 100: yes")
	T.eq(G.Self(3, who({ [393] = 50 }, 5)), false, "leather from level 11 creatures at level 5: too far over yours")
	T.eq(G.Self(3, who({ [393] = 50 }, 10)), true, "at level 10: yes")
	T.eq(G.Self(5, who({ [356] = 1 })), true, "a fish from a pool")
	T.eq(G.Self(8, who({ [182] = 300, [186] = 300, [393] = 300, [356] = 300 })), false, "cloth: never (any kill drops it)")
	T.eq(G.Self(9, who({ [356] = 1 })), false, "open water at Fishing 1, fishing level 50: one cast in a hundred catches, no")
	T.eq(G.Self(9, who({ [356] = 94 })), false, "at 94: still under half")
	T.eq(G.Self(9, who({ [356] = 95 })), true, "at 95: half the casts catch, yes")
	T.eq(G.Self(50, who({ [186] = 100 })), true, "a bar you can smelt from ore you mine")
	T.eq(G.Self(50, who({ [186] = 60 })), false, "Mining 60: neither the ore nor the smelting")
	T.eq(G.Self(999, who({ [182] = 300 })), false, "something nothing gives")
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
	T.ok(not ({ [1411] = 1, [1412] = 1, [1420] = 1 })[fish[1].zone], "not the Horde's home first")
	-- The ladder: the guides' bands, first to last, each with its zones.
	local ladder = G.Ladder(182, you(30, "A"))
	T.eq(#ladder, 7, "Herbalism: seven bands")
	T.eq(ladder[1].from, 1, "from 1")
	T.eq(ladder[#ladder].to, 300, "to 300")
	for _, b in ipairs(ladder) do T.ok(#b.zones >= 1, ("band %d-%d has a zone"):format(b.from, b.to)) end
	T.eq(#G.Ladder(356, you(30, "A")), 4, "Fishing: four bands, by rank")
end)

-- ---- the page -----------------------------------------------------------------------------------------
T.case("the page: Leveling, In This Zone with For Your Guides, Plan Another Zone, and their waypoints", function()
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
	ns.Doc = setmetatable({ Color = function() return 1, 1, 1 end, Hex = function() return "" end,
		ItemName = function(id) return "Item " .. id, "icon" end,
		ItemTip = function() return function() end end, SpellTip = function() return function() end end,
		Pct = function(v) return tostring(v) end }, { __index = function() return Any end })
	ns.Calc = { ItemInfo = function(id) return "Item " .. id end }
	ns.Plan = { RankName = function(cap) return ({ [150] = "Journeyman", [225] = "Expert" })[cap] end }
	-- Your queue needs 6 of item 1 and 2 of item 9 (no zone gives it); you hold 2 of item 1.
	ns.Queue = { Needs = function() return { [1] = 6, [9] = 2 } end }
	ns.Store = { Char = function() return { plans = { [171] = { need = { [3] = 4 } } } } end,
		Count = function(id) return { mine = id == 1 and 2 or 0 } end }
	ns.Ranks = {}
	ns.PolestarNames = { quest = {} }
	ns.ProfLost = { PlanQuiet = function() return false end }
	local printed = {}
	ns.Print = function(s) printed[#printed + 1] = s end
	setmetatable(ns, { __index = function() return Any end })
	load("GatherTips.lua", ns)
	load("Where.lua", ns)
	load("Pages.lua", ns)
	load("GatherPage.lua", ns)
	local GP = ns.GatherPage
	local function NewDoc()
		local d = { rows = {}, lines = {}, state = {}, waiting = {}, pickers = {} }
		function d:Heading(t) self.lines[#self.lines + 1] = t end
		function d:Line(t) self.lines[#self.lines + 1] = t end
		function d:Row(o)
			self.rows[#self.rows + 1] = o
			local row = { left = { SetTextColor = function(_, r, g, b) o.color = { r, g, b } end } }
			return row
		end
		function d:Pickers(list) for _, p in ipairs(list) do self.pickers[#self.pickers + 1] = p end end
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
	local d = NewDoc()
	GP.Sections(d, p)
	T.ok(has(d.lines, "Leveling"), "a Leveling section")
	T.ok(has(d.lines, "At 75: train Journeyman (level 10)."), "its next train stop")
	T.ok(has(d.lines, "Where to gather now, at skill 30:"), "where to gather now")
	local lw = row(d, "Littlewood")
	T.ok(lw ~= nil, "Littlewood, the guide's pick on your path")
	T.eq(lw.sub, "Item 1 · Herbalism 1 · on your leveling path", "what gives the points there, and why")
	lw.onClick()
	T.ok(C_Map.pin and C_Map.pin.m == 100 and math.abs(C_Map.pin.x - 0.205) < 0.02, "a waypoint on Item 1's busiest spot there")
	T.ok(has(d.lines, "In This Zone"), "In This Zone")
	T.ok(has(d.lines, "Littlewood"), "naming the zone you're in")
	local herb = row(d, "Item 1")
	T.ok(herb ~= nil, "the herb here")
	T.eq(herb.sub, "Herbalism 1 · 10 spawns", "its skill and spawns")
	T.ok(herb.color ~= nil, "in the game's gathering color")
	local skinRow
	for _, r in ipairs(d.rows) do if r.left == "Item 3" and r.right == nil then skinRow = r end end
	T.eq(skinRow, nil, "the Herbalism page: the leather is no row of its own (another profession's)")
	-- For Your Guides: the herb (6 queued, 2 held), the leather your Alchemy guide needs; nothing for item 9.
	T.ok(has(d.lines, "For Leveling Guides"), "For Leveling Guides")
	local guided = {}
	for _, r in ipairs(d.rows) do if type(r.right) == "string" and r.right:find("^need %d+ more$") then guided[#guided + 1] = r end end
	T.eq(#guided, 2, "two of what your guides need are here")
	T.eq(GP.Needs()[1], 4, "6 queued less the 2 you hold")
	T.eq(GP.Needs()[9], 2, "the rest is still needed")
	-- The Leveling Guide: the guides' bands (here one, 1-70: you're in it), its zones, the train stop in it.
	T.ok(has(d.lines, "Leveling Guide"), "a Leveling Guide")
	T.ok(has(d.lines, "Skill 1 to 70 · you're here"), "the band you're in, marked")
	T.ok(has(d.lines, "At 50: train Journeyman (level 10)."), "the train stop that falls in it")
	local stops = GP.Stops(356)
	T.eq(#stops, 3, "Fishing: three stops")
	T.eq(stops[1].at, 50, "Journeyman from a trainer at 50")
	T.eq(stops[2].at, 125, "Expert: the book, at 125")
	T.ok(stops[2].text:find("^At 125: buy and read") ~= nil, "said as a book")
	T.eq(stops[3].at, 225, "Artisan: the quest, at 225")
	ns.Ranks = { [186] = { [150] = { at = 50 }, [225] = { at = 125 }, [300] = { at = 200 } } }
	T.eq(GP.Stops(186)[1].text, "At 50: train Journeyman.", "Mining asks no level (Ranks.lua)")
	ns.Ranks = {}
	-- Plan Another Zone.
	T.ok(has(d.lines, "Plan Another Zone"), "Plan Another Zone")
	T.eq(#d.pickers, 1, "a zone picker")
	local pick = d.pickers[1]
	T.eq(pick.current, "", "nothing picked yet")
	T.eq(pick.keys[1], "", "its first choice: none")
	T.eq(#pick.keys, 6, "and every zone")
	T.eq(pick.values["300"], "Highrock (40 to 50)", "each with its levels")
	pick.onPick("300")
	T.eq(GP.Planned(), 300, "picked")
	local d2 = NewDoc()
	GP.Sections(d2, p)
	T.eq(d2.pickers[1].current, "300", "shown as the choice")
	local high = row(d2, "Item 2")
	T.ok(high ~= nil, "Highrock's herb")
	T.eq(high.sub, "needs Herbalism 100 · 20 spawns", "red: it asks more than your skill")
	-- A zone with nothing for you.
	pick.onPick("500")
	local d3 = NewDoc()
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
	ns.Get, TomTom, C_SuperTrack = getWas, nil, nil
	UnitLevel, GetProfessions, GetProfessionInfo, C_Map, UiMapPoint = nil, nil, nil, nil, nil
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

return T.done()
