-- Farm in Zone: Gathering.lua's scorer (G.Farm) and busiest spot (G.Spot), on a small world made
-- for the rules and on the real data (DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua); and the Materials
-- tab's Farm in line, its zones and its waypoint (Pages.FarmLine / FarmZones / FarmWaypoint) on a
-- doc that keeps what was drawn.
-- luacheck: globals ADDON_ROOT C_Map UiMapPoint C_SuperTrack UnitLevel GetProfessions GetProfessionInfo
-- luacheck: read globals T Fire
local ROOT = rawget(_G, "ADDON_ROOT") or "."
local function load(file, ns)
	local f = assert(io.open(ROOT .. "/" .. file, "rb"))
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. file))("DaylightRecipes", ns)
end
local function Fresh(data)
	local ns = { ok = true }
	for k, v in pairs(data or {}) do ns[k] = v end
	ns.Faction = function() return "A" end
	load("Zone.lua", ns)
	load("Gathering.lua", ns)
	return ns, ns.Gathering
end

-- ---- the rules, on a small world --------------------------------------------------------------------
-- Item 1: a herb (node 10, skill 50) in zone 100 (2 km², 10 spawns) and zone 200 (8 km², 20 spawns:
-- more, but thinner). Item 2: a hide from creature 20 (level 30: Skinning 150) in zone 100, and
-- from creature 21 (level 50) in zone 300. Item 3: cloth in zone 100 only the Horde may take, and in
-- zone 200 for both. Zone 900 is an instance with the most of item 1.
local function P(x, y, n)   -- one point, as the data writes it (base 92)
	local function d(v) local b = v + 33 if b >= 34 then b = b + 1 end if b >= 92 then b = b + 1 end return string.char(b) end
	local X, Y = math.floor(x * 8463), math.floor(y * 8463)
	return d(math.floor(X / 92)) .. d(X % 92) .. d(math.floor(Y / 92)) .. d(Y % 92) .. d(n or 1)
end
local WORLD = {
	GatherLoot = { g1 = { 1, 100, 1 }, s20 = { 2, 50, 1 }, s21 = { 2, 80, 1 } },
	GatherNodes = { [10] = { 50, "g1", 182, "Testbloom" } },
	GatherMobs = { [20] = { 30, 31, 393, "s20" }, [21] = { 50, 51, 393, "s21" } },
	GatherZones = {
		[100] = { map = 0, w = 2000, h = 1000, lo = 10, hi = 20,
			nodes = { [10] = { 10, P(0.1, 0.1) .. P(0.11, 0.1) .. P(0.12, 0.11) .. P(0.9, 0.9) } },
			mobs = { [20] = { 4, P(0.5, 0.5, 4) } },
			cloth = { [3] = { { 10, 8, 12, 100, 0.5, P(0.3, 0.3), 7, "H" } } } },
		[200] = { map = 0, w = 4000, h = 2000, lo = 10, hi = 20, nodes = { [10] = { 20, P(0.5, 0.5) } },
			cloth = { [3] = { { 10, 8, 12, 50, 0.5, P(0.6, 0.6), 7 } } } },
		[300] = { map = 0, w = 2000, h = 1000, lo = 48, hi = 52, mobs = { [21] = { 50, P(0.2, 0.2, 9) } } },
		[100900] = { map = 900, w = 300, h = 300, lo = 10, hi = 20, inst = 900, nodes = { [10] = { 50, P(0.5, 0.5) } } },
	},
}
local you = function(level, skills, faction) return { level = level, skills = skills, faction = faction or "A" } end

T.case("by how thick it is, not how much: only what you can take; no instance, no tiny map", function()
	local _, G = Fresh(WORLD)
	local list = G.Farm(1, you(20, { [182] = 60 }))
	T.ok(list ~= nil and #list == 2, "two zones (the instance is left out)")
	T.eq(list[1].zone, 100, "10 spawns in 2 km² beat 20 in 8 km²")
	T.ok(list[1].score > list[2].score, "best first")
	T.eq(list[1].can, true, "you can gather it")
	T.eq(list[1].best.kind, "node", "from the node")
	T.eq(list[1].need[1], 182, "Herbalism")
	T.eq(list[1].need[2], 50, "at 50")
	-- Short of the skill, or without the profession: nothing you can take; every source counts then.
	list = G.Farm(1, you(20, { [182] = 40 }))
	T.ok(list ~= nil and list[1].can == false, "Herbalism 40: still the zones, marked as not yet")
	list = G.Farm(1, you(20, {}))
	T.ok(list ~= nil and list[1].can == false and list[1].zone == 100, "no Herbalism: the same zones, not yet")
	T.eq(G.Farm(999, you(20, {})), nil, "an item nothing gives: nil")
	T.eq(G.Farmable(1), true, "item 1 is farmable")
	T.eq(G.Farmable(999), false, "999 is not")
	-- A map under 1.5 km² (a capital city's, whose edges hold a few points) is never a place to farm.
	local small = {}
	for k, v in pairs(WORLD) do small[k] = v end
	small.GatherZones = { [400] = { map = 0, w = 1000, h = 700, lo = 1, hi = 60, nodes = { [10] = { 30, P(0.5, 0.5) } } } }
	local _, G2 = Fresh(small)
	T.eq(G2.Farm(1, you(20, { [182] = 60 })), nil, "a city-sized map alone: no zone")
end)

T.case("creatures: the skill their level asks for, and not far over your level", function()
	local _, G = Fresh(WORLD)
	local list = G.Farm(2, you(30, { [393] = 200 }))
	T.eq(#list, 1, "level 30: only the level 30 creatures count (the level 50 ones are too far over)")
	T.eq(list[1].zone, 100, "zone 100")
	T.eq(list[1].need[2], 155, "Skinning 155 for levels 30-31: its highest level's, as its tooltip says")
	list = G.Farm(2, you(50, { [393] = 300 }))
	T.eq(list[1].zone, 300, "level 50, Skinning 300: zone 300's 50 spawns at 80% win")
	-- (Zone 300 is over a level 30's level by more than five: it would count for half.)
	list = G.Farm(2, you(30, { [393] = 140 }))
	T.eq(list[1].can, false, "Skinning 140 at level 30: not yet anywhere")
end)

T.case("the other faction's home zones count for a third, as for leveling", function()
	local data = {}
	for k, v in pairs(WORLD) do data[k] = v end
	-- (Zone 100: the Horde's home, on its lanes only; zone 200 on both.)
	data.GatherLanes = { A = { { 1, 20, { 200 } } }, H = { { 1, 20, { 100, 200 } } } }
	local _, G = Fresh(data)
	local horde = G.Farm(1, you(20, { [182] = 60 }, "H"))
	local ally = G.Farm(1, you(20, { [182] = 60 }, "A"))
	T.eq(horde[1].zone, 100, "the Horde: its own zone 100 first")
	T.eq(ally[1].zone, 200, "the Alliance: zone 100 is the Horde's home, so zone 200 first")
	local h100, a100
	for _, e in ipairs(horde) do if e.zone == 100 then h100 = e.score end end
	for _, e in ipairs(ally) do if e.zone == 100 then a100 = e.score end end
	T.ok(math.abs(a100 - h100 * G.FOE_SHARE) < 1e-9, "by a third")
end)

T.case("cloth: only droppers your faction may fight", function()
	local _, G = Fresh(WORLD)
	local list = G.Farm(3, you(12, {}, "A"))
	T.eq(#list, 1, "Alliance: zone 200 only (zone 100's are the Horde's to kill)")
	T.eq(list[1].zone, 200, "zone 200")
	T.eq(list[1].best.kind, "cloth", "cloth")
	list = G.Farm(3, you(12, {}, "H"))
	T.eq(list[1].zone, 100, "Horde: zone 100's 100 kills in 2 km² win")
end)

T.case("the busiest spot", function()
	local _, G = Fresh(WORLD)
	local x, y = G.Spot(100, 1)
	T.ok(x and math.abs(x - 0.11) < 0.02 and math.abs(y - 0.1) < 0.02, "the three points together, not the one alone")
	T.eq(G.Spot(300, 1), nil, "a zone without it: no spot")
	local pts = G.Points(P(0.25, 0.75, 3))
	T.ok(math.abs(pts[1][1] - 0.25) < 0.001 and math.abs(pts[1][2] - 0.75) < 0.001 and pts[1][3] == 3, "a point read back")
end)

T.case("the busiest spot: weighed by what each spawn gives, only what you can take", function()
	-- Item 5 in zone 500 (2 km): five spawns of a node that gives it one time in ten at one end, two
	-- of a node that always gives it at the other, and ten of a node at skill 300 in the middle.
	local world = {
		GatherLoot = { a = { 5, 10, 1 }, b = { 5, 100, 1 }, c = { 5, 100, 1 } },
		GatherNodes = { [30] = { 1, "a", 182, "A" }, [31] = { 1, "b", 182, "B" }, [32] = { 300, "c", 182, "C" } },
		GatherMobs = {},
		GatherZones = { [500] = { map = 0, w = 2000, h = 1000, lo = 10, hi = 20, nodes = {
			[30] = { 5, P(0.1, 0.1) .. P(0.1, 0.11) .. P(0.11, 0.1) .. P(0.11, 0.11) .. P(0.1, 0.12) },
			[31] = { 2, P(0.9, 0.9) .. P(0.9, 0.91) },
			[32] = { 10, P(0.5, 0.5, 10) } } } },
	}
	local _, G = Fresh(world)
	local x = G.Spot(500, 5, you(20, { [182] = 50 }))
	T.ok(x and x > 0.85, "two sure spawns beat five that give it one time in ten; the skill 300 ones can't be taken")
	x = G.Spot(500, 5, you(20, { [182] = 300 }))
	T.ok(x and math.abs(x - 0.5) < 0.01, "at 300: the ten in the middle")
	x = G.Spot(500, 5, you(20, {}))
	T.ok(x and math.abs(x - 0.5) < 0.01, "none you can take: every source counts")
end)

T.case("kept until your level or skills change", function()
	local ns, G = Fresh(WORLD)
	UnitLevel = function() return 20 end
	GetProfessions = function() return 1 end
	GetProfessionInfo = function() return "Herbalism", nil, 60, 75, 0, 0, 182 end
	local a = G.Farm(1)
	T.ok(a ~= nil and a[1].can, "yours: Herbalism 60 at level 20")
	ns.GatherZones[200].nodes[10][1] = 400
	T.ok(G.Farm(1) == a, "asked again: the same answer, not worked out again")
	Fire("SKILL_LINES_CHANGED")
	a = G.Farm(1)   -- (the first skill change it hears: worked out again, and kept from then on)
	Fire("SKILL_LINES_CHANGED")
	T.ok(G.Farm(1) == a, "another skill line changed (a weapon's): still the same answer")
	GetProfessionInfo = function() return "Herbalism", nil, 61, 75, 0, 0, 182 end
	Fire("SKILL_LINES_CHANGED")
	T.ok(G.Farm(1) ~= a, "Herbalism 61: worked out again")
	GetProfessionInfo = function() return "Herbalism", nil, 60, 75, 0, 0, 182 end
	Fire("SKILL_LINES_CHANGED")
	ns.GatherZones[200].nodes[10][1] = 400
	G.Forget()
	T.eq(G.Farm(1)[1].zone, 200, "after a skill or level change: worked out again")
	ns.GatherZones[200].nodes[10][1] = 20
	UnitLevel, GetProfessions, GetProfessionInfo = nil, nil, nil
end)

-- ---- the real data ----------------------------------------------------------------------------------
T.case("on the real data: herbs, ore, leather and cloth go to zones that make sense", function()
	local data = {}
	load("DaylightRecipes_Data/DaylightRecipes_GatherData/Gather.lua", data)
	data.ok = nil
	local _, G = Fresh(data)
	local function zones(list)
		local out = {}
		for _, z in ipairs(list or {}) do out[z.zone] = z end
		return out
	end
	-- Peacebloom (2447) for a level 10 herbalist at 30: starting zones.
	local list = G.Farm(2447, you(10, { [182] = 30 }))
	T.ok(list and #list >= 3 and #list <= 5, "Peacebloom: three to five zones")
	local start = { [1411] = 1, [1412] = 1, [1420] = 1, [1426] = 1, [1429] = 1, [1438] = 1, [1439] = 1, [1413] = 1, [1437] = 1, [1436] = 1, [1440] = 1, [1441] = 1, [1442] = 1, [1432] = 1, [1433] = 1, [1431] = 1, [1421] = 1, [2521] = 1 }
	for _, z in ipairs(list) do
		T.ok(start[z.zone] ~= nil, "a low zone: " .. z.zone)
		T.eq(z.can, true, "you can gather it there")
		T.ok(data.GatherZones[z.zone].inst == nil, "not an instance")
	end
	for i = 2, #list do T.ok(list[i - 1].score >= list[i].score, "best first") end
	-- Mithril Ore (3858) for a level 40 miner at 175: zones with Mithril Deposits.
	list = G.Farm(3858, you(40, { [186] = 175 }))
	T.ok(list and list[1].can, "Mithril Ore: a zone to mine it")
	for _, z in pairs(zones(list)) do
		local zone = data.GatherZones[z.zone]
		T.ok(zone.nodes and (zone.nodes[2040] or zone.nodes[123310]), z.zone .. " has Mithril Deposits")
	end
	-- At Mining 100 nothing gives it yet: the zones, marked as not yet, with what it asks.
	list = G.Farm(3858, you(40, { [186] = 100 }))
	T.ok(list and list[1].can == false and list[1].need[1] == 186 and list[1].need[2] == 175, "Mining 100: Mithril needs 175")
	-- Light Leather (2318) for a level 20 skinner at 100: creatures it can skin.
	list = G.Farm(2318, you(20, { [393] = 100 }))
	T.ok(list and list[1].can and list[1].best.kind == "mob", "Light Leather: from creatures you can skin")
	T.ok(list[1].need[2] <= 100, "that ask at most your skill")
	-- Linen Cloth (2589) at level 10: low zones.
	list = G.Farm(2589, you(10, {}))
	T.ok(list and list[1].can and list[1].best.kind == "cloth", "Linen Cloth: from droppers")
	T.ok(data.GatherZones[list[1].zone].lo <= 15, "in a low zone")
	-- The busiest spot of the best zone is on its map.
	local x, y = G.Spot(list[1].zone, 2589)
	T.ok(x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1, "a spot on the map")
end)

-- ---- the Materials tab -------------------------------------------------------------------------------
T.case("the Materials tab: a Farm in line, its zones, a waypoint on the busiest spot", function()
	local Any
	Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
	local ns = Fresh(WORLD)
	local settings = { farmTips = true, gatherTips = true }
	ns.Get = function(k) return settings[k] end
	ns.L = setmetatable({}, { __index = function(_, k) return k end })
	ns.Plural = function(_, one) return one end
	ns.state = {}
	ns.Tips = { LineName = function(line) return ({ [182] = "Herbalism", [393] = "Skinning" })[line] end }
	ns.ItemNameOf = function(id) return "Item " .. id end
	ns.API = Any
	ns.me = { On = function() end }
	local names = { [100] = "Littlewood", [200] = "Bigfield", [300] = "Highrock" }
	C_Map = { GetMapInfo = function(id) return names[id] and { name = names[id] } or nil end,
		CanSetUserWaypointOnMap = function() return true end,
		SetUserWaypoint = function(p) C_Map.pin = p end }
	UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end }
	UnitLevel = function() return 20 end
	GetProfessions = function() return 1 end
	GetProfessionInfo = function() return "Herbalism", nil, 60, 75, 0, 0, 182 end
	load("GatherTips.lua", ns)
	local text, can = ns.GatherTips.FarmText(1)
	T.eq(text, "Littlewood", "the tooltip's Farm In: the best zone's name from the game")
	T.eq(can, true, "one you can gather in")
	-- Pages.lua over a doc that keeps its rows.
	ns.Doc = setmetatable({ Color = function() return 1, 1, 1 end, Hex = function() return "" end,
		ItemName = function(id) return "Item " .. id, "icon" end,
		ItemTip = function() return function() end end, SpellTip = function() return function() end end,
		Pct = function(v) return tostring(v) end }, { __index = function() return Any end })
	local printed = {}
	ns.Print = function(s) printed[#printed + 1] = s end
	ns.Calc = Any
	setmetatable(ns, { __index = function() return Any end })
	load("Where.lua", ns)
	load("Pages.lua", ns)
	local Pages = ns.Pages
	local function NewDoc()
		local d = { rows = {}, lines = {}, state = {}, waiting = {} }
		function d:Heading(t) self.lines[#self.lines + 1] = t end
		function d:Line(t) self.lines[#self.lines + 1] = t end
		function d:Row(o) self.rows[#self.rows + 1] = o end
		function d.Gap() end
		return d
	end
	-- With the detail column: a press hands the item to it.
	local d = NewDoc()
	local farmed
	Pages.FarmLine(d, { farm = function(item) farmed = item end }, 1)
	T.eq(#d.rows, 1, "one Farm in line")
	T.eq(d.rows[1].left, "Farm in Littlewood", "naming the best zone")
	T.eq(d.rows[1].leftInk, "ACCENT", "in the accent: a press does something")
	d.rows[1].onClick()
	T.eq(farmed, 1, "a press shows its zones in the detail column")
	-- Without one: a press opens the zones under it.
	d = NewDoc()
	local redraws = 0
	local ctx = { redraw = function() redraws = redraws + 1 end }
	Pages.FarmLine(d, ctx, 1)
	d.rows[1].onClick()
	T.eq(redraws, 1, "drawn again")
	local d2 = NewDoc()
	d2.state = d.state
	Pages.FarmLine(d2, ctx, 1)
	T.eq(#d2.rows, 3, "the line and its two zones under it")
	T.eq(d2.rows[2].left, "Littlewood", "best first")
	T.eq(d2.rows[2].sub, "Herbalism 50", "with what it asks for")
	-- A zone's press: the game's own map pin on its busiest spot.
	d2.rows[2].onClick()
	T.ok(C_Map.pin and C_Map.pin.m == 100 and math.abs(C_Map.pin.x - 0.11) < 0.02, "a map pin in Littlewood's thickest spot")
	-- Pin to Minimap: a right-click on a zone, the game's own pin.
	C_Map.pin = nil
	T.eq(d2.rows[2].rightClick, true, "a zone hears a right-click (a controller's Y)")
	d2.rows[2].onClick("RightButton")
	T.ok(C_Map.pin and C_Map.pin.m == 100, "Pin to Minimap: the game's pin in Littlewood")
	-- The detail column.
	local dd = NewDoc()
	Pages.FarmDetail(dd, 1)
	T.eq(dd.lines[1], "Best Zones to Farm", "its heading")
	T.eq(#dd.rows, 3, "the item and its two zones")
	-- Clear Pin there while the game holds a pin.
	C_Map.HasUserWaypoint = function() return C_Map.pin ~= nil end
	C_Map.ClearUserWaypoint = function() C_Map.pin = nil end
	local dc = NewDoc()
	local buttons = {}
	function dc.Buttons(_, list) for _, b in ipairs(list) do buttons[#buttons + 1] = b end end
	Pages.FarmDetail(dc, 1)
	T.eq(buttons[1] and buttons[1].text, "Clear Pin", "Clear Pin in the detail column")
	buttons[1].onClick()
	T.eq(C_Map.pin, nil, "the pin cleared")
	T.ok(printed[#printed]:find("cleared") ~= nil, "said in chat")
	-- Switched off: nothing on the tab.
	settings.farmTips = false
	local off = NewDoc()
	Pages.FarmLine(off, ctx, 1)
	T.eq(#off.rows, 0, "Farm in Zone off: no line")
	C_Map, UiMapPoint, UnitLevel, GetProfessions, GetProfessionInfo = nil, nil, nil, nil, nil
end)

return T.done()
